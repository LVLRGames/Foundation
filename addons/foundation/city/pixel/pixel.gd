class_name Pixel
extends RefCounted
## The "Pixel art" look: 16-bit style outlines, highlights and five-tone palettes.
## Every material is one 128 x 128 pattern of tones (0 outline .. 4 highlight) that repeats, plus one palette row.
## All patterns are layers of one texture and all colours one small palette, so any number of models
## draws with one material. Outlines come from the distances to each face's hard edges, kept per corner.
## Stands alone (needs only pixel.gdshader), so the city uses the same file.

const LAYERS := ["wood", "planks", "smooth", "weave", "leather", "plaid", "brushed", "worn", "stone", "glass",
	"brick", "block", "concrete", "siding", "corrugated", "shingle", "stripe", "leaf", "bark", "asphalt", "paving", "cobble", "gravel", "grass",
	"logs", "thatch", "hide", "rust", "hull", "circuit", "adobe", "zigzag", "marble", "camo", "peeling", "tarp",
	"facade", "turf", "plain", "pane", "pane_lit"]     # for distant buildings, open ground, flat paint and distant windows
const SIZE := 128
const PER_METRE := 64.0
## Second colour of the patterns that have one.
const ACCENTS := {leather = "d8a838", plaid = "e8d8a8", stone = "5c9440", block = "5c9440", cobble = "5c9440", stripe = "f4ead0", leaf = "d83c44", grass = "e8d458", rust = "e07830",
	circuit = "58e8f0", zigzag = "f0d890", peeling = "b8a898", tarp = "e8d8b0", marble = "d8b050", hull = "f0b040", facade = "f8d878", pane = "58789c", pane_lit = "f0c878", turf = "f0e070", hide = "f0e0c0"}
## Rows run level and leaves hang down however long the face is. The grain of the rest follows the piece.
const UPRIGHT := ["brick", "block", "siding", "shingle", "leaf", "stone", "cobble", "thatch", "concrete", "adobe", "hull", "peeling"]
## Palette rows that are always there, right after the second colours: white, floorboards, and the first chair.
const FIXED := ["ffffff", "a87848", "94502f", "415c5e"]
const NONE := 1000.0            # "no edge near"

static func h(a: int, b := 0, c := 0) -> int:
	return absi((((a * 73856093) ^ (b * 19349663) ^ (c * 83492791)) * 2654435) >> 7) % 1000

static func wave(x: float, y: float, cells: int, salt: int) -> float:   # smooth noise 0..1 that repeats
	var u := x * cells / SIZE
	var v := y * cells / SIZE
	var i := floori(u)
	var j := floori(v)
	var f := Vector2(smoothstep(0, 1, u - i), smoothstep(0, 1, v - j))
	var at := func(a: int, b: int) -> float: return h(posmod(a, cells), posmod(b, cells), salt) / 999.0
	return lerpf(lerpf(at.call(i, j), at.call(i + 1, j), f.x), lerpf(at.call(i, j + 1), at.call(i + 1, j + 1), f.x), f.y)

## Loose lumps on a repeating grid: [offset from the lump's middle, distance to the next lump's border, lump id]
static func lumps(x: int, y: int, cells: int, salt: int, loose := 0.7) -> Array:
	var wide := SIZE / float(cells)
	var p := Vector2(x + 0.5, y + 0.5) / wide
	var g := Vector2i(p.floor())
	var best := INF
	var second := INF
	var off := Vector2.ZERO
	var id := 0
	for j in range(-1, 2):
		for i in range(-1, 2):
			var q := g + Vector2i(i, j)
			var w := Vector2i(posmod(q.x, cells), posmod(q.y, cells))
			var c := Vector2(q) + Vector2.ONE * 0.5 + (Vector2(h(w.x, w.y, salt), h(w.y, w.x, salt + 5)) / 999.0 - Vector2.ONE * 0.5) * loose
			var far := p.distance_to(c)
			if far < best:
				second = best
				best = far
				off = p - c
				id = h(w.x, w.y, salt + 9)
			else:
				second = minf(second, far)
	return [off * wide, (second - best) * wide / 2, id]

static func grain(x: int, y: int, row: int, base: int) -> int:
	var run := posmod(x + h(row, y, 1) % 128, SIZE) / 8
	var r := h(run, y, row)
	return base - 1 if r > 850 else (base + 1 if r < 70 else base)

static func boards(x: int, y: int, tall: int, joint: int) -> int:
	var row := y / tall
	var v := y % tall
	if v == tall - 1:
		return 0
	var u := posmod(x + h(row, 3) % 128, SIZE) % joint
	if u == 0:
		return 0
	var base := 2 + (1 if h(row, posmod(x + h(row, 3) % 128, SIZE) / joint, 7) > 720 else 0)
	if v == 0:
		return base + 1
	if v == tall - 2:
		return base - 1
	if (u == 3 or u == joint - 3) and v in [2, tall - 4]:
		return 0
	return grain(x, y, row, base)

## Bricks and blocks with a lit top left and a shaded bottom right.
static func course(x: int, y: int, wide: int, tall: int, salt: int) -> int:
	var row := y / tall
	var u := posmod(x + (row % 2) * wide / 2, SIZE)
	var id := h(u / wide, row, salt)
	u %= wide
	var v := y % tall
	if v == tall - 1 or u == wide - 1:
		return 0
	var base := 3 if id > 880 else (1 if id < 90 else 2)
	if v == 0 or u == 0:
		return mini(base + 1, 3) if not (v == 0 and u == wide - 2) else base
	if v == tall - 2 or u == wide - 2:
		return maxi(base - 1, 1)
	if v == 2 and u in [2, 3, 4] and id % 3 == 0 and tall > 8:
		return 4
	return base

static func _px(kind: String, x: int, y: int) -> Array:      # [tone, accent]
	match kind:
		"plain": return [2, 0]
		"smooth": return [3 if h(x / 6, y, 2) > 988 else (1 if h(x / 5, y, 3) > 990 else 2), 0]
		"wood": return [(1 if y % 32 == 31 else grain(x, y, y / 32, 2 + (1 if h(y / 4, 8) > 800 else 0))), 0]
		"planks": return [boards(x, y, 16, 64), 0]
		"weave":
			var over := (x / 4 + y / 4) % 2 == 0
			return [(3 if y % 4 == 0 else 2) if over else (1 if x % 4 == 3 else 2), 0]
		"leather":
			var a := posmod(x + y, 32)
			var b := posmod(x - y, 32)
			var du := posmod(x + 8, 16) - 8
			var dv := posmod(y + 8, 16) - 8
			if (roundi(x / 16.0) + roundi(y / 16.0)) % 2 == 0 and absi(du) + absi(dv) <= 2:
				return [0, 0] if absi(du) + absi(dv) == 2 else [3 if du + dv < 0 else 2, 1]
			return [1 if a == 0 or b == 0 else (3 if a > 2 and a < 15 and b > 6 and b < 26 else 2), 0]
		"plaid":
			var p := x % 32
			var q := y % 32
			if p in [24, 25] or q in [24, 25]:
				return [2, 1]
			return [2 + (0 if p < 14 else 1) - (1 if q < 14 else 0) - (1 if p < 14 and q < 14 and (x + y) % 2 == 0 else 0), 0]
		"brushed":
			var r := h(posmod(x + h(y, 4) % 128, SIZE) / 24, y, 6)
			return [3 if r > 900 else (1 if r < 70 else 2), 0]
		"worn":
			var n := wave(x, y, 16, 4)
			return [1 if n > 0.8 else (3 if n < 0.16 else 2), 0]
		"stone":
			var l := lumps(x, y, 6, 21, 0.75)
			if l[1] < 1.0:
				return [0, 0]
			var lit: float = (-l[0].x * 0.6 - l[0].y) / 10.0
			var t := (3 if l[2] % 5 == 0 else 2) + (1 if lit > 0.45 else (-1 if lit < -0.5 else 0))
			return [t, 1 if l[2] > 780 and l[0].y > 1 + h(x / 2, 5) % 3 else 0]
		"glass":
			var s := posmod(x + y, 64)
			return [4 if s in range(8, 14) else (3 if s in [17, 18] or s in range(30, 34) else (1 if s > 50 else 2)), 0]
		"brick": return [course(x, y, 16, 8, 3), 0]
		"block":
			var c := course(x, y, 32, 16, 4)
			return [c, 1 if c > 0 and wave(x, y, 8, 12) > 0.86 else 0]
		"concrete":
			if y % 64 == 63 or x % 64 == 63: return [1, 0]
			if y % 64 == 0 or x % 64 == 0: return [3, 0]
			if x % 64 in [8, 9, 54, 55] and y % 64 in [8, 9, 54, 55]: return [0 if y % 64 in [8, 54] else 3, 0]
			var c := wave(x, y, 16, 9)
			return [1 if c > 0.93 else (3 if c < 0.07 else 2), 0]
		"siding":
			var v := y % 16
			if (x + (y / 16) * 48) % 128 == 0: return [1, 0]
			return [0 if v == 15 else (1 if v == 14 else (4 if v == 0 else (3 if v < 4 else 2))), 0]
		"corrugated": return [[1, 2, 3, 4, 3, 2, 1, 0][x % 8] if y % 64 != 63 else 0, 0]
		"shingle":
			var row := y / 16
			var u := posmod(x + (row % 2) * 8, SIZE)
			var id := h(u / 16, row, 5)
			u %= 16
			var v := y % 16
			var drop: int = [10, 12, 14, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 14, 12, 10][u]
			if v >= drop: return [0, 0]
			if v == drop - 1: return [1, 0]
			if v < 2 or u == 0: return [1 if v < 2 else 0, 0]
			var base := 3 if id > 820 else 2
			return [base + 1 if u in [3, 4] and v in range(5, 11) else (base - 1 if u > 13 else base), 0]
		"stripe":
			var s := x % 32
			return [1 if s in [15, 31] else (3 if s in [0, 1, 16, 17] else 2), 1 if s < 16 else 0]
		"leaf": return _leaf(x, y)
		"bark":
			var ridge := posmod(x + roundi(wave(x, y, 8, 31) * 10), SIZE) % 16
			return [0 if ridge == 0 else (3 if ridge in [2, 3] else (1 if ridge > 12 or h(x / 2, y / 10, 6) > 900 else 2)), 0]
		"asphalt":
			var r := h(x / 2, y / 2, 8)
			return [3 if r > 975 else (1 if r < 40 or wave(x, y, 8, 5) > 0.88 else 2), 0]
		"paving":
			var r := course((x + 16 * (y / 32 % 2)) % SIZE, y, 32, 32, 8)
			return [r, 0]
		"cobble":
			var l := lumps(x, y, 9, 33, 0.5)
			if l[1] < 1.0: return [0, 0]
			var lit: float = (-l[0].x * 0.6 - l[0].y) / 6.5
			return [(3 if l[2] % 6 == 0 else 2) + (1 if lit > 0.5 else (-1 if lit < -0.45 else 0)), 1 if l[2] > 880 else 0]
		"gravel":
			var l := lumps(x, y, 18, 40, 0.9)
			if l[2] < 420: return [1 if h(x / 2, y / 2, 2) > 900 else 2, 0]
			return [1 if l[1] < 0.8 and l[0].y > 0 else (3 if l[0].x + l[0].y < -1 and l[0].length() < 3 else 2), 0]
		"grass", "turf":
			# tufts: little fans of blades on a calm ground
			var cell := 16
			var g := Vector2i(x / cell, y / cell)
			var r := h(g.x, g.y, 14)
			var u := x % cell - 3 - r % 8
			var v := y % cell - 4 - r / 10 % 6
			if r > (560 if kind == "turf" else 300):
				if v in range(0, 5) and (u == 0 or u == -3 + v / 2 or u == 3 - v / 2):
					return [3 if v < 2 else (4 if u == 0 and v == 2 else 3), 0]
				if v == 5 and absi(u) < 3: return [1, 0]
			elif r < (14 if kind == "turf" else 60) and absi(u) + absi(v) < 2:
				return [3 if u == 0 and v == 0 else 2, 1]
			return [1 if wave(x, y, 8, 3) > 0.76 and (x + y) % 2 == 0 else 2, 0]
		"logs":
			var v := y % 16
			var row := y / 16
			var t: int = [1, 3, 4, 3, 3, 3, 2, 2, 2, 2, 2, 2, 1, 1, 1, 0][v]
			return [t if t in [0, 4] else clampi(grain(x, y, row, t), 1, 3), 0]
		"thatch":
			var row := y / 32
			var v := y % 32
			var edge := 28 + h(x / 3, row, 2) % 4
			if v >= edge: return [0, 0]
			var r := h(x, (y + h(x, 7) % 9) / 9, 4)
			return [1 if r > 780 or v > edge - 4 else (3 if r < 260 else (4 if r < 300 else 2)), 0]
		"hide":
			var n := wave(x, y, 5, 17) * 0.75 + wave(x, y, 14, 18) * 0.25
			var hair := h(x / 2, y / 5, 9)
			return [1 if hair > 930 else (3 if hair < 60 else 2), 1 if n > 0.62 else 0]
		"rust":
			var n := wave(x, y, 7, 22) * 0.7 + wave(x, y, 20, 23) * 0.3
			return [1 if n > 0.5 and n < 0.55 else (3 if h(x / 2, y / 2, 6) > 965 else 2), 1 if n > 0.55 else 0]
		"hull":
			var row := y / 32
			var u := posmod(x + (row % 2) * 32, SIZE) % 64
			var v := y % 32
			if v == 31 or u == 63: return [0, 0]
			if v == 0 or u == 0: return [3, 0]
			if u in [4, 5, 58, 59] and v in [4, 5, 26, 27]: return [4 if u in [4, 58] and v in [4, 26] else 1, 0]
			if u in range(40, 54) and v in [14, 15] and row == 1 and x < 64: return [3, 1]
			return [2, 0]
		"circuit":
			if (y % 32 == 13 and x % 64 < 42) or (x % 64 == 42 and y % 32 in range(13, 28)) or (y % 64 == 44 and x % 64 > 20): return [3, 1]
			if x % 64 in [41, 42, 43] and y % 32 in [27, 28, 29]: return [4, 1]
			return [0 if x % 64 == 63 or y % 32 == 31 else (3 if x % 64 == 0 or y % 32 == 0 else 2), 0]
		"adobe":
			var n := wave(x, y, 6, 27)
			var crack := absf(wave(x, y, 5, 28) - 0.5)
			return [1 if crack < 0.012 or n > 0.86 else (3 if n < 0.2 else 2), 0]
		"zigzag":
			var z := (y + absi(x % 16 - 8)) % 32
			return [0 if z in [4, 14] else (2 if z < 4 else (3 if z < 7 else 2)), 1 if z > 4 and z < 14 else 0]
		"marble":
			var n := absf(wave(x, y, 4, 35) + wave(x, y, 9, 36) * 0.4 - 0.7)
			return [1 if n < 0.018 else (3 if n < 0.05 else 2), 0]
		"camo":
			var n := wave(x, y, 5, 41)
			var m := wave(x, y, 6, 42)
			return [1 if n > 0.6 else (3 if m > 0.62 else (0 if n < 0.16 else 2)), 0]
		"peeling":
			var n := wave(x, y, 9, 51) * 0.6 + wave(x, y, 22, 52) * 0.4
			var v := y % 16
			return [0 if v == 15 or (n > 0.6 and n < 0.63) else (3 if v == 0 else 2), 1 if n >= 0.63 else 0]
		"tarp":
			var fold := wave(x, y, 6, 61)
			if x % 64 in [0, 1]: return [2, 1] if y % 8 < 5 else [1, 0]
			return [1 if fold > 0.72 else (3 if fold < 0.27 else 2), 0]
		"facade":     # one storey of 3.2 m and a window bay, seen from far away; tiled at 4 m
			var u := x % 32
			var v := y % 32
			if u in range(9, 23) and v in range(7, 23):
				if u in [9, 22] or v in [7, 22] or u == 16 or v == 14: return [0, 0]
				return [3 if u + v < 27 else 2, 1] if h(x / 32, y / 32, 77) > 700 else [0 if u + v > 30 else 1, 0]
			return [4 if v == 23 and u in range(8, 24) else (1 if v == 31 else 2), 0]
		"pane", "pane_lit":       # one whole window
			if y > 116: return [3 if y < 121 else 1, 0]
			if x < 3 or x > 124 or y < 3 or absi(x - 64) == 5 or absi(y - 50) == 5 or x in [13, 114] or y in [13, 115]: return [0, 0]
			if x < 13 or x > 114 or y < 13 or absi(x - 64) < 5 or absi(y - 50) < 5: return [3 if x < 13 or y < 13 else 2, 0]
			return [3 if (x + y) % 90 < 14 else (0 if y < 24 else 1), 1]
	return [2, 0]

## Round clumps; lower ones overlap the ones above, which leaves rows of lit, scalloped tops.
static func _leaf(x: int, y: int) -> Array:
	var cells := 4
	var wide := SIZE / float(cells)
	var p := Vector2(x + 0.5, y + 0.5)
	var low := -INF
	var from := Vector2.ZERO
	var deep := 0.0
	var id := 0
	for j in range(floori(p.y / wide) - 1, floori(p.y / wide) + 3):
		for i in range(floori(p.x / wide) - 1, floori(p.x / wide) + 2):
			var w := Vector2i(posmod(i, cells), posmod(j, cells))
			var r := h(w.x, w.y, 71)
			var c := Vector2(i + 0.5 + (j % 2) * 0.5 + (r / 999.0 - 0.5) * 0.4, j + 0.4 + (r % 100) * 0.003) * wide
			var v := p - c
			var inside: float = 20.0 + absf(sin(v.angle() * 4.0 + r)) * 3.4 - v.length()
			if inside > 0 and c.y > low:
				low = c.y
				from = v
				deep = inside
				id = r
	if low == -INF:
		return [0, 0]
	if id > 860 and from.length() < 4.6:
		return [0 if from.length() > 3.7 else (4 if from.x < 0 and from.y < -0.5 and from.length() < 2.4 else 2), 1]
	if deep < 1.0:
		return [0, 0]
	var light := (-from.y * 0.95 - from.x * 0.35) / 20.0 + (h(x / 2, y / 2, 5) - 500) * 0.0005
	if deep < 2.4 and light > 0.2:
		return [4, 0]
	return [3 if light > 0.42 else (2 if light > -0.12 else 1), 0]

# ---------- Textures ----------
static func layer(index: int) -> Image:
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RG8)
	for y in SIZE:
		for x in SIZE:
			var p := _px(LAYERS[index], x, y)
			img.set_pixel(x, y, Color8(clampi(p[0], 0, 4) * 63, 255 * p[1], 0))
	return img

static func patterns() -> Texture2DArray:
	var images: Array[Image] = []
	images.resize(LAYERS.size())
	var paint := func(i: int) -> void:
		images[i] = layer(i)
		images[i].generate_mipmaps()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(paint, LAYERS.size()))
	var out := Texture2DArray.new()
	out.create_from_images(images)
	return out

## Five tones of one colour: shadows lean to violet, lights to warm yellow, and all are livelier than the source.
static func ramp(color: Color) -> Array[Color]:
	var s := color.s
	var mid := Color.from_hsv(color.h, clampf(s * 1.3 + (0.03 if s > 0.04 else 0.0), 0, 0.88), clampf(color.v * 1.06 + 0.04, 0.16, 0.97))
	var shade := mid.lerp(Color("2a1c50"), 0.34)
	shade = Color.from_hsv(shade.h, minf(shade.s * 1.12, 1.0), shade.v * 0.88)
	var ink := mid.lerp(Color("1c1030"), 0.78)
	var lit := mid.lerp(Color("ffe9a0"), 0.3)
	lit.v = minf(1.0, lit.v * 1.1)
	return [ink, shade, mid, lit, mid.lerp(Color("fffbe0"), 0.68)]

## One row per colour; the first LAYERS.size() rows hold the second colours of the patterns.
static func palette(colors: Array) -> Image:
	var rows: Array = LAYERS.map(func(n): return ACCENTS.get(n, "808080")) + colors
	var img := Image.create_empty(5, rows.size(), false, Image.FORMAT_RGB8)
	for y in rows.size():
		var tones := ramp(Color(rows[y]))
		for x in 5:
			img.set_pixel(x, y, tones[x])
	return img

static func material(textures: Texture2DArray, colors: Image, shader: Shader) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = shader
	out.set_shader_parameter("patterns", textures)
	out.set_shader_parameter("palette", ImageTexture.create_from_image(colors))
	return out

# ---------- Shapes ----------
## Turns loose triangles (metres, counter-clockwise outward, 0-1 UVs on the 4 x 2 tile sheet) into mesh arrays.
## `looks` holds [layer, palette row] for each of the eight tiles.
static func arrays(pos: PackedVector3Array, uvs: PackedVector2Array, looks: Array) -> Array:
	var count := pos.size() / 3
	var ids := PackedInt32Array()
	var known := {}
	for q in pos:
		var key := Vector3i((q * 4096.0).round())
		if not known.has(key):
			known[key] = known.size()
		ids.append(known[key])
	var normals := PackedVector3Array()
	var tiles := PackedInt32Array()
	var edges := {}
	for t in count:
		normals.append((pos[t * 3 + 1] - pos[t * 3]).cross(pos[t * 3 + 2] - pos[t * 3]).normalized())
		var mid := (uvs[t * 3] + uvs[t * 3 + 1] + uvs[t * 3 + 2]) / 3.0 * Vector2(4, 2)
		tiles.append(posmod(floori(mid.y), 2) * 4 + posmod(floori(mid.x), 4))
		for k in 3:
			var a := ids[t * 3 + k]
			var b := ids[t * 3 + (k + 1) % 3]
			edges.get_or_add(Vector2i(mini(a, b), maxi(a, b)), []).append(t)
	# Flat pieces of surface that lie in one plane are painted as one.
	var chart_of := PackedInt32Array()
	chart_of.resize(count)
	chart_of.fill(-1)
	var charts := []
	for t in count:
		if chart_of[t] >= 0:
			continue
		var list := [t]
		chart_of[t] = charts.size()
		var at := 0
		while at < list.size():
			var here: int = list[at]
			at += 1
			for k in 3:
				var a := ids[here * 3 + k]
				var b := ids[here * 3 + (k + 1) % 3]
				for other: int in edges[Vector2i(mini(a, b), maxi(a, b))]:
					if chart_of[other] < 0 and tiles[other] == tiles[t] and normals[other].dot(normals[t]) > 0.9995:
						chart_of[other] = charts.size()
						list.append(other)
		charts.append({list = list, n = normals[t], tile = tiles[t], upright = LAYERS[looks[tiles[t]][0]] in UPRIGHT})
	for c in charts:
		_axes(c, pos, uvs)
	_unroll(charts, chart_of, ids, pos, edges)
	var out_pos := PackedVector3Array()
	var out_nor := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var out_look := PackedVector2Array()
	var out_rim := PackedFloat32Array()
	var order := PackedInt32Array()
	for ci in charts.size():
		var c: Dictionary = charts[ci]
		var rims := _rims(c, ci, charts, chart_of, ids, pos, edges)
		var seen := {}
		var look := Vector2(looks[c.tile][0], looks[c.tile][1])
		var shift: Vector2 = -(c.lo / SIZE).floor()
		for t: int in c.list:
			for k: int in [0, 2, 1]:   # Godot front faces are clockwise
				var i := t * 3 + k
				if not seen.has(ids[i]):
					seen[ids[i]] = out_pos.size()
					out_pos.append(pos[i])
					out_nor.append(c.n)
					out_uv.append(Vector2(pos[i].dot(c.u) * PER_METRE + c.at.x, pos[i].dot(c.v) * PER_METRE + c.at.y) / SIZE + shift)
					out_look.append(look)
					for side in 4:
						var e = rims[side]
						out_rim.append(NONE if e == null else (pos[i] - e[0]).dot(e[1]) * PER_METRE)
				order.append(seen[ids[i]])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = out_pos
	out[Mesh.ARRAY_NORMAL] = out_nor
	out[Mesh.ARRAY_TEX_UV] = out_uv
	out[Mesh.ARRAY_TEX_UV2] = out_look
	put_rims(out, out_rim)
	out[Mesh.ARRAY_INDEX] = order
	return out

const FORMAT := Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

## Stores four distances per vertex, two to a number, in half texels up to 32 metres. Not as half floats:
## Godot 4.7's Compatibility renderer hands a shader only every second one of those.
static func put_rims(arrays: Array, rims: PackedFloat32Array) -> void:
	var pairs := PackedFloat32Array()
	pairs.resize(rims.size() / 2)
	for i in pairs.size():
		pairs[i] = clampf(roundf(rims[i * 2] * 2.0), 0.0, 4095.0) * 4096.0 + clampf(roundf(rims[i * 2 + 1] * 2.0), 0.0, 4095.0)
	arrays[Mesh.ARRAY_CUSTOM0] = pairs

static func _axes(c: Dictionary, pos: PackedVector3Array, uvs: PackedVector2Array) -> void:
	var n: Vector3 = c.n
	var down := Vector3.BACK if absf(n.y) > 0.97 else (Vector3.DOWN + n * n.y).normalized()
	c.right = down.cross(n).normalized()
	c.down = n.cross(c.right).normalized()
	c.u = c.right
	c.v = c.down
	# Which way the old texture ran, taken from the largest triangle.
	var best := 0.0
	var run := Vector3.ZERO
	for t: int in c.list:
		var e1 := pos[t * 3 + 1] - pos[t * 3]
		var e2 := pos[t * 3 + 2] - pos[t * 3]
		var d1 := uvs[t * 3 + 1] - uvs[t * 3]
		var d2 := uvs[t * 3 + 2] - uvs[t * 3]
		var det := (d1.x * d2.y - d2.x * d1.y) * 8.0
		var area := e1.cross(e2).length()
		if absf(det) > 1e-9 and area > best:
			best = area
			run = ((e1 * d2.y - e2 * d1.y) / det).normalized()
	c.run = run
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for t: int in c.list:
		for k in 3:
			var q := Vector2(pos[t * 3 + k].dot(c.right), pos[t * 3 + k].dot(c.down))
			lo = lo.min(q)
			hi = hi.max(q)
	c.size = hi - lo

## Lays neighbouring facets of round things out side by side, so bricks and boards run on around them.
static func _unroll(charts: Array, chart_of: PackedInt32Array, ids: PackedInt32Array, pos: PackedVector3Array, edges: Dictionary) -> void:
	for start in charts.size():
		if charts[start].has("at"):
			continue
		var first: Dictionary = charts[start]
		_turn(first, first.run)
		var lo := _low(first, pos)
		# Start on a whole texel; every body gets boards of its own.
		first.at = Vector2(-fposmod(lo.x, 1.0), -fposmod(lo.y, 1.0)) if first.level else -lo + Vector2(h(start, 1) % 8, h(start, 2) % 8) * 16.0
		var queue := [start]
		while not queue.is_empty():
			var ci: int = queue.pop_front()
			var c: Dictionary = charts[ci]
			for t: int in c.list:
				for k in 3:
					var a := t * 3 + k
					var b := t * 3 + (k + 1) % 3
					for other: int in edges[Vector2i(mini(ids[a], ids[b]), maxi(ids[a], ids[b]))]:
						var o: Dictionary = charts[chart_of[other]]
						if o.has("at") or o.tile != c.tile or o.n.dot(c.n) < 0.55:
							continue
						_turn(o, c.u)
						var mid := (pos[a] + pos[b]) / 2 * PER_METRE
						o.at = Vector2(mid.dot(c.u), mid.dot(c.v)) + c.at - Vector2(mid.dot(o.u), mid.dot(o.v))
						queue.append(chart_of[other])
	for c in charts:
		c.lo = _low(c, pos) + c.at

static func _turn(c: Dictionary, like: Vector3) -> void:
	c.level = c.upright
	if c.level or c.run == Vector3.ZERO:
		return
	var u: Vector3 = c.run
	if u.dot(like) < 0:
		u = -u
	c.u = u
	c.v = c.n.cross(u)

static func _low(c: Dictionary, pos: PackedVector3Array) -> Vector2:
	var lo := Vector2.INF
	for t: int in c.list:
		for k in 3:
			lo = lo.min(Vector2(pos[t * 3 + k].dot(c.u), pos[t * 3 + k].dot(c.v)) * PER_METRE)
	return lo

## The longest hard edge above, below, left and right of a chart: [point, inward direction] or null.
static func _rims(c: Dictionary, ci: int, charts: Array, chart_of: PackedInt32Array, ids: PackedInt32Array, pos: PackedVector3Array, edges: Dictionary) -> Array:
	var out := [null, null, null, null]
	if minf(c.size.x, c.size.y) * PER_METRE < 4.5:      # too thin for lines
		return out
	var longest := [0.0, 0.0, 0.0, 0.0]
	for t: int in c.list:
		for k in 3:
			var a := t * 3 + k
			var b := t * 3 + (k + 1) % 3
			var hard := true
			for other: int in edges[Vector2i(mini(ids[a], ids[b]), maxi(ids[a], ids[b]))]:
				if other != t and (chart_of[other] == ci or charts[chart_of[other]].n.dot(c.n) > 0.55):
					hard = false
			var along := pos[b] - pos[a]
			if not hard or along.length() < 0.001:
				continue
			var inward: Vector3 = c.n.cross(along).normalized()
			var x := inward.dot(c.right)
			var y := inward.dot(c.down)
			var side := (0 if y > 0 else 1) if absf(y) > absf(x) else (2 if x > 0 else 3)
			# The line runs on past the ends of its edge, so nothing of the face may lie beyond it.
			if along.length() > longest[side] and c.list.all(func(o: int) -> bool: return range(3).all(func(q: int) -> bool: return (pos[o * 3 + q] - pos[a]).dot(inward) * PER_METRE > -0.5)):
				longest[side] = along.length()
				out[side] = [pos[a], inward]
	return out
