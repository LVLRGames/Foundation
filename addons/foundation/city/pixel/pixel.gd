class_name Pixel
extends RefCounted
## The "Pixel art" look: 16-bit style patterns with soft lines and highlights in small palettes.
## Every material is one 128 x 128 pattern of tones (0 outline .. 4 highlight) that repeats, plus one palette row.
## All patterns are layers of one texture and all colours one small palette, so any number of models
## draws with one material. The light and dark lines come from the distances to each face's hard edges, kept per corner.
## Stands alone (needs only pixel.gdshader), so the city uses the same file.

const LAYERS := ["wood", "wood_2", "wood_3", "wood_4", "wood_5", "oak", "oak_2", "oak_3", "oak_4", "oak_5", "pine", "pine_2", "pine_3", "pine_4", "pine_5",
	"birch", "birch_2", "birch_3", "birch_4", "birch_5", "walnut", "walnut_2", "walnut_3", "walnut_4", "walnut_5",
	"planks", "planks_2", "planks_3", "planks_4", "planks_5", "smooth", "weave", "leather", "plaid", "brushed", "worn", "stone", "glass",
	"brick", "block", "concrete", "siding", "corrugated", "shingle", "stripe", "leaf", "bark", "asphalt", "paving", "cobble", "gravel", "grass",
	"logs", "thatch", "hide", "rust", "hull", "circuit", "adobe", "zigzag", "marble", "camo", "peeling", "tarp",
	"mudbrick", "rockslab", "ashlar", "fieldstone", "daub", "timbered", "stitched", "stretched", "fur", "mossbrick", "bared", "ivy", "rustplate", "graffiti",
	"cyber", "deco", "tiles", "pantile", "slate", "wet", "oldboards", "cracked",
	"wallpaper", "damask", "panelling", "carpet", "checker", "parquet", "rushes", "furrow", "stalks",     # for rooms and fields
	"facade", "turf", "plain", "pane",     # for distant buildings, open ground, flat paint and distant windows
	"pane_lit", "lamp", "neon", "screen", "neonpanel", "lamp_red", "lamp_amber", "lamp_green"]     # the second colour of these last ones shines
## The first patterns are the woods, each in five versions with the same edges. A face asks for the first version, and every
## 2 m tile of it shows one of the five, never the same as the tile beside it.
const VERSIONS := 5
const VARIED := 30
## The natural colour of each kind of wood.
const WOODS := {oak = "9a624c", pine = "cca96e", birch = "cfaf8e", walnut = "49251c"}
const SHINE := "pane_lit"      # the first that shines
const SIZE := 128
const PER_METRE := 64.0
## Second colour of the patterns that have one.
const ACCENTS := {leather = "f9c22b", plaid = "fdcbb0", stone = "547e64", block = "547e64", cobble = "547e64", stripe = "ffffff", leaf = "e83b3b", grass = "f9c22b", rust = "cd683d",
	circuit = "30e1b9", zigzag = "fbb954", peeling = "ab947a", tarp = "fdcbb0", marble = "fbb954", hull = "f79617", facade = "f9c22b", pane = "4d65b4", pane_lit = "ffbc4e", turf = "d5e04b", hide = "fdcbb0",
	mudbrick = "fbb954", rockslab = "547e64", ashlar = "676633", fieldstone = "ab947a", daub = "9e4539", timbered = "9e4539", stitched = "ab947a", stretched = "6e2727", fur = "fdcbb0", mossbrick = "676633", bared = "9e4539",
	ivy = "239063", rustplate = "9e4539", graffiti = "c32454", cyber = "0b8a8f", deco = "fbb954", tiles = "9e8c79", wet = "3a4568", oldboards = "2e222f", cracked = "547e64",
	wallpaper = "fdcbb0", damask = "fbb954", carpet = "fbb954", checker = "ffffff", furrow = "676633", stalks = "f79617",
	lamp = "fdf786", neon = "f85d80", screen = "00bfa3", neonpanel = "ff7daf", lamp_red = "e45c5f", lamp_amber = "e98627", lamp_green = "55b67d"}
## Rows run level and leaves hang down however long the face is. The grain of the rest follows the piece.
const UPRIGHT := ["brick", "block", "siding", "shingle", "leaf", "stone", "cobble", "thatch", "concrete", "adobe", "hull", "peeling",
	"mudbrick", "rockslab", "ashlar", "fieldstone", "daub", "timbered", "stitched", "stretched", "mossbrick", "bared", "ivy", "rustplate", "graffiti", "cyber", "deco", "tiles", "pantile", "slate", "cracked", "screen", "neonpanel", "wallpaper", "damask", "panelling", "stalks"]
## Faces with these have no lines along their edges, so pieces of a field run on into each other.
const EDGELESS := ["furrow", "stalks"]
## Palette rows that are always there, right after the second colours: white, floorboards, and the first chair.
const FIXED := ["ffffff", "a87848", "94502f", "415c5e"]
## The look uses only the 256 colours of the palette "Duel": 32 rows of eight, dark to light.
const COLORS := """000000 222323 434549 626871 828b98 a6aeba cdd2da f5f7fa
625d54 857565 9e8c79 aea189 bbafa4 ccc3b1 eadbc9 fff3d6
583126 733d3b 885041 9a624c ad6e51 d58d6b fbaa84 ffce7f
002735 003850 004d5e 0b667f 006f89 328ca7 24aed6 88d6ff
662b29 94363a b64d46 cd5e46 e37840 f99b4e ffbc4e ffe949
282b4a 3a4568 615f84 7a7799 8690b2 96b2d9 c7d6ff c6ecff
002219 003221 174a1b 225918 2f690c 518822 7da42d a6cc34
181f2f 23324d 25466b 366b8a 318eb8 41b2e3 52d2ff 74f5fd
1a332c 2f3f38 385140 325c40 417455 498960 55b67d 91daa1
5e0711 82211d b63c35 e45c5f ff7676 ff9ba8 ffbbc7 ffdbff
2d3136 48474d 5b5c69 73737f 848795 abaebe bac7db ebf0f6
3b303c 5a3c45 8a5258 ae6b60 c7826c d89f75 ecc581 fffaab
31222a 4a353c 5e4646 725a51 7e6c54 9e8a6e c0a588 ddbf9a
2e1026 49283d 663659 975475 b96d91 c178aa db99bf f8c6da
002e49 004051 005162 006b6d 008279 00a087 00bfa3 00deda
453125 614a3c 7e6144 997951 b29062 cca96e e8cb82 fbeaa3
5f0926 6e2434 904647 a76057 bd7d64 ce9770 edb67c edd493
323558 4a5280 64659d 7877c1 8e8ce2 9c9bef b8aeff dcd4ff
431729 712b3b 9f3b52 d94a69 f85d80 ff7daf ffa6c5 ffcdff
49251c 633432 7c4b47 98595a ac6f6e c17e7a d28d7a e59a7c
202900 2f4f08 495d00 617308 7c831e 969a26 b4aa33 d0cc32
622a00 753b09 854f12 9e6520 ba882e d1aa39 e8d24b fff64f
26233d 3b3855 56506f 75686e 917a7b b39783 cfaf8e fedfb1
1d2c43 2e3d47 394d3c 4c5f33 58712c 6b842d 789e24 7fbd39
372423 53393a 784c49 945d4f a96d58 bf7e63 d79374 f4a380
2d4b47 47655a 5b7b69 71957d 87ae8e 8ac196 a9d1c1 e0faeb
001b40 03315f 07487c 105da2 1476c0 4097ea 55b1f1 6dccff
554769 765d73 977488 b98c93 d5a39a ebbd9d ffd59b fdf786
1d1d21 3c3151 584a7f 7964ba 9585f1 a996ec baabf7 d1bdfe
262450 28335d 2d3d72 3d5083 5165ae 5274c5 6c82c4 8393c3
492129 5e414a 77535b 91606a ad7984 b58b94 d4aeaa ffe2cf
721c03 9c3327 bf5a3e e98627 ffb108 ffcf05 fff02b f7f4bf"""
## Vivid colours that the code names lose some of their strength, so that everything is as soft and earthy as an old storybook.
## Quiet colours and those of the palette itself stay as they are.
const QUIET := 0.05
const CALM := 0.65
## The code names many colours from an older palette that had no real browns and olives. These are what they stand for.
const EARTH := {"45293f": "372423", "694f62": "5e4646", "966c6c": "7e6144", "ab947a": "9e8a6e", "6e2727": "583126", "9e4539": "885041", "cd683d": "ad6e51",
	"4c3e24": "453125", "676633": "4c5f33", "a2a947": "969a26", "d5e04b": "b4aa33", "cddf6c": "b4aa33", "fbff86": "fdf786", "165a4c": "394d3c", "239063": "58712c",
	"1ebc73": "6b842d", "91db69": "7da42d", "484a77": "4a5280", "b2ba90": "a9d1c1", "fdcbb0": "eadbc9", "fca790": "d5a39a", "30e1b9": "91daa1", "ffffff": "ebf0f6", "f9c22b": "d1aa39", "f79617": "e98627"}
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
	return base - 1 if r > 925 else (base + 1 if r < 45 else base)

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
		"smooth": return [3 if h(x / 6, y, 2) > 992 else 2, 0]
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
			return [(3 if l[2] % 12 == 0 else 2) + (1 if lit > 0.8 else (-1 if lit < -0.6 else 0)), 1 if l[2] > 880 else 0]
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
		"mudbrick":
			var c := course(x, y, 32, 16, 41)
			var straw := h(x / 4, y, 43) > 965
			if c == 0: return [1 if h(x / 3, y / 3, 44) > 300 else 0, 0]
			if wave(x, y, 7, 45) > 0.74: return [3 if h(x / 3, y / 2, 46) > 900 else 2, 0]   # plaster left over the bricks
			return [c, 1 if straw and c > 1 else 0]
		"rockslab":
			var l := lumps(x, y, 3, 57, 0.8)
			if l[1] < 1.5: return [0, 0]
			if l[1] < 4.0 and l[0].y > 0: return [1, 1 if h(x / 5, y / 5, 58) > 620 else 0]
			var chip := absf(wave(x, y, 9, 59) - 0.5)
			var lit: float = (-l[0].x * 0.4 - l[0].y) / 22.0
			return [clampi((3 if lit > 0.4 else (1 if lit < -0.55 else 2)) - (1 if chip < 0.012 else 0), 1, 4), 0]
		"ashlar":
			var row := y / 16
			var u := posmod(x + h(row, 4) % 64, SIZE)
			var wide := [32, 64, 32][row % 3] as int
			var id := h(u / wide, row, 62)
			u %= wide
			var v := y % 16
			if v == 15 or u == wide - 1: return [0, 1 if id > 700 else 0]
			if v == 0 or u == 0: return [3, 0]
			if v == 14 or u == wide - 2: return [1, 0]
			if v > 9 and wave(x, y, 9, 63) > 0.72: return [2 if h(x / 2, y / 2, 5) > 400 else 3, 1]
			return [3 if id > 780 else (1 if h(x / 5, y / 3, 6) > 955 else 2), 0]
		"fieldstone":
			var l := lumps(x, y, 7, 71, 0.65)
			if l[1] < 2.2: return [1 if h(x / 2, y / 2, 3) > 700 else 2, 1]
			if l[1] < 3.2 and l[0].y > -2: return [0, 0]
			var lit: float = (-l[0].x * 0.6 - l[0].y) / 8.0
			return [clampi((3 if l[2] > 760 else (1 if l[2] < 160 else 2)) + (1 if lit > 0.4 else (-1 if lit < -0.5 else 0)), 1, 4), 0]
		"daub":
			var n := wave(x, y, 5, 81) * 0.7 + wave(x, y, 17, 82) * 0.3
			if n > 0.68:      # the sticks show
				return [(3 if y % 6 == 0 else (0 if y % 6 == 5 else 2)) if (x / 12 + y / 6) % 2 == 0 else 1, 1]
			return [0 if n > 0.655 else (1 if wave(x, y, 11, 83) > 0.84 else (3 if n < 0.26 else 2)), 0]
		"timbered":       # beams every metre, a rail every other one, and braces
			var u := x % 64
			var v := y
			var brace := absi((x - 6) - (y - 68)) if x < 64 else absi((122 - x) - (y - 68))
			if u < 9:
				return [0 if u in [0, 8] else (3 if u == 1 else grain(y, x, 3, 2)), 1]
			if v < 10 or v in range(60, 68):
				var q := v if v < 10 else v - 59
				return [0 if q in [0, 9] or (v >= 60 and q in [1, 8]) else (3 if q in [1, 2] else grain(x, y, 5, 2)), 1]
			if v >= 68 and brace < 5:
				return [0 if brace == 4 else (3 if brace == 0 else 2), 1]
			return [1 if u in [9, 10] or v in [10, 68] else (3 if wave(x, y, 8, 91) < 0.2 else (1 if wave(x, y, 14, 92) > 0.86 else 2)), 0]
		"stitched":       # skins sewn together
			var l := lumps(x, y, 3, 95, 0.8)
			if l[1] < 1.0: return [0, 0]
			if l[1] < 5.0 and (x + y) % 8 < 2: return [0, 0]
			var fold := wave(x, y, 9, 96)
			return [clampi((3 if fold < 0.24 else (1 if fold > 0.76 else 2)), 1, 3), 1 if l[2] > 640 else 0]
		"stretched":      # skins laced into a frame of poles, one a metre
			var u := x % 64
			if u < 7: return [[0, 3, 3, 2, 2, 1, 0][u], 1]
			if y < 7: return [[0, 3, 3, 2, 2, 1, 0][y], 1]
			var edge := mini(mini(u - 7, 63 - u), mini(y - 7, 127 - y))
			var lace := (y if mini(u - 7, 63 - u) <= mini(y - 7, 127 - y) else x) % 12
			if edge < 6: return [2 if lace in [4, 5] else 0, 1 if lace in [4, 5] else 0]
			if edge < 8: return [1 if lace < 7 else 0, 0]
			var pull := wave(x, y, 6, 97) + edge * 0.004
			return [1 if pull > 0.85 else (3 if pull < 0.34 else 2), 0]
		"fur":
			var row := (y + h(x / 3, 98) % 10) / 10
			var tuft := h(x / 3, row, 99)
			var v := (y + h(x / 3, 98) % 10) % 10
			return [0 if v == 9 and tuft > 500 else (3 if v < 2 else (1 if v > 7 or tuft > 860 else 2)), 1 if wave(x, y, 7, 100) > 0.7 else 0]
		"mossbrick":
			var id := h(posmod(x + (y / 8 % 2) * 8, SIZE) / 16, y / 8, 104)
			if id < 70: return [0, 0]
			var c := course(x, y, 16, 8, 3)
			var n := wave(x, y, 6, 101) * 0.65 + wave(x, y, 21, 102) * 0.35 + (0.12 if y % 8 < 3 else 0.0)
			if n > 0.66: return [3 if h(x / 2, y / 2, 103) > 780 else (1 if n < 0.69 else 2), 1]
			return [maxi(c - 1, 0) if id < 170 else c, 0]
		"bared":          # plaster that came off its bricks
			var n := wave(x, y, 4, 111) * 0.7 + wave(x, y, 15, 112) * 0.3
			if n > 0.56: return [course(x, y, 16, 8, 3), 1]
			if n > 0.535: return [0, 0]
			if absf(wave(x, y, 5, 113) - 0.5) < 0.012: return [1, 0]
			return [3 if n > 0.515 or n < 0.2 else (1 if wave(x, y, 12, 114) > 0.85 else 2), 0]
		"ivy":            # leaves over bricks
			var n := wave(x, y, 4, 121) * 0.7 + wave(x, y, 13, 122) * 0.3
			if n > 0.44:
				var l := lumps(x, y, 16, 123, 0.9)
				if l[1] < 0.7: return [0, 1]
				var lit: float = -l[0].y - l[0].x * 0.5
				return [clampi((3 if lit > 1.6 else (1 if lit < -1.6 else 2)) - (1 if n < 0.49 else 0), 1, 4), 1]
			return [course(x, y, 16, 8, 3) if n < 0.42 else 0, 0]
		"rustplate":
			var u := x % 64
			var v := y % 64
			if u == 63 or v == 63: return [0, 0]
			if u in [3, 4, 58, 59] and v % 16 in [3, 4]: return [4 if u in [3, 58] and v % 16 == 3 else 0, 0]
			var run := wave(x, 0, 21, 131) * 60.0
			var n := wave(x, y, 6, 132)
			if v < run - 26 or n > 0.72: return [1 if h(x / 2, y / 3, 133) > 800 else (3 if h(x / 2, y / 3, 134) > 900 else 2), 1]
			return [3 if u == 0 or v == 0 else 2, 0]
		"graffiti":
			var p := Vector2(x, y)
			for i in 3:
				var c := Vector2([34, 92, 66][i], [84, 70, 100][i])
				var q := p - c
				var r := q.length()
				var ring: float = [13.0, 16.0, 9.0][i] + sin(q.angle() * [3, 2, 5][i] + i) * 4.0
				if absf(r - ring) < 2.6: return [3 if q.y < 0 else 2, 1]
				if absf(r - ring) < 3.8: return [0, 1]
			if x % 23 in [4, 5] and y > 100 and y < 104 + h(x / 23, 141) % 20: return [2, 1]
			return _px("concrete", x, y)
		"cyber":          # dark panels with vents, seams and cables
			var u := x % 64
			var v := y % 32
			var id := h(x / 64, y / 32, 151)
			if u == 63 or v == 31: return [0, 0]
			if u == 0 or v == 0: return [3, 0]
			if id > 660 and u in range(8, 40) and v in range(6, 25): return [0 if v % 4 == 0 else (3 if v % 4 == 1 else 1), 0]
			if id < 250 and u in range(44, 56) and v in range(8, 22): return [0 if u in [44, 55] or v in [8, 21] else (3 if (u + v) % 5 == 0 else 2), 1]
			if x in range(100, 105): return [[0, 3, 2, 1, 0][x - 100], 0]
			return [1 if h(x / 7, y, 152) > 950 else 2, 0]
		"deco":           # fans in rows
			var row := y / 32
			var best := [2, 0]
			for j: int in [1, 0]:
				var cy := (row + j) * 32 + 32
				var q := Vector2(posmod(x + ((row + j) % 2) * 32, 64) - 32, y - cy)
				var r := q.length()
				if q.y <= 0 and r < 33.0:
					var ray := int((q.angle() + PI) / (PI / 8.0))
					best = [2 if absf(r - 31.0) < 1.6 else (0 if r > 27.0 else (3 if ray % 2 == 0 else 1)), 1 if absf(r - 31.0) < 1.6 or r < 6.0 else 0]
			return best
		"tiles":
			var u := x % 16
			var v := y % 16
			if u == 15 or v == 15: return [1, 0]
			var id := h(x / 16, y / 16, 161)
			return [4 if u in [2, 3] and v in [2, 3] else (3 if u == 0 or v == 0 else (1 if id < 50 else 2)), 1 if y / 16 == 5 or id > 960 else 0]
		"pantile":
			var u := x % 16
			var v := y % 16
			var id := h(x / 16, y / 16, 171)
			if v == 15: return [0, 0]
			return [clampi([1, 2, 3, 4, 3, 3, 2, 2, 2, 2, 1, 1, 1, 0, 0, 0][u] - (1 if v > 12 or (id < 120 and u < 13) else 0), 0, 4), 0]
		"slate":
			var row := y / 12
			if y >= 120: row = 9
			var u := posmod(x + (row % 2) * 8, SIZE)
			var id := h(u / 16, row, 181)
			var v := y - row * 12
			if v >= 11 or u % 16 == 15: return [0, 0]
			return [3 if v == 0 else (1 if id < 260 else (3 if id > 860 else 2)), 0]
		"wet":
			var n := wave(x, y, 4, 191) * 0.75 + wave(x, y, 11, 192) * 0.25
			if n > 0.6: return [3 if (y + x / 9) % 9 == 0 and n > 0.66 else (0 if n < 0.62 else 2), 1]
			return [3 if h(x / 2, y / 2, 8) > 975 else (1 if n > 0.5 or h(x / 2, y / 2, 9) < 40 else 2), 0]
		"oldboards":
			var row := y / 16
			var v := y % 16
			var id := h(posmod(x + h(row, 3) % 128, SIZE) / 64, row, 201)
			if id > 830 and v > 9 and wave(x, y, 12, 202) > 0.45: return [2, 1]
			if v == 15 or (v == 14 and h(x / 6, row, 203) > 500): return [0, 0]
			return [mini(boards(x, y, 16, 64), 3) - (1 if id < 300 and v > 2 and h(x / 9, row, 5) > 500 else 0), 0]
		"cracked":
			var a := absf(wave(x, y, 4, 211) - 0.5)
			var b := absf(wave(x, y, 7, 212) - 0.42)
			var moss := wave(x, y, 9, 213)
			if a < 0.014 or b < 0.01: return [0, 0]
			if minf(a, b * 1.2) < 0.045 and moss > 0.55: return [3 if h(x / 2, y / 2, 214) > 700 else 2, 1]
			return [3 if a < 0.026 else (1 if wave(x, y, 14, 215) > 0.84 else 2), 0]
		"lamp": return [4 if (x / 2 + y / 2) % 9 == 0 else 3, 1]
		"lamp_red", "lamp_amber", "lamp_green": return [2, 1]      # signals: the light must not wash the colour out
		"neon": return [4 if y % 8 in [2, 3, 4] else 3, 1]
		"screen":
			var bar := h(y / 8, 221) % 90
			if y % 8 in [2, 3, 4] and x % 64 in range(6, 10 + bar % 48): return [3, 1]
			return [0 if y % 2 == 0 else 1, 0]
		"neonpanel":
			if x % 64 in [30, 31, 32] or y in [40, 41, 42]: return [4 if x % 64 == 31 or y == 41 else 2, 1]
			return _px("cyber", x, y)
		"wallpaper":      # stripes with a sprig in every other one
			var u := x % 32
			if u in [0, 15]: return [1, 0]
			var q := Vector2i(absi(u - 23), absi((y + (x / 32 % 2) * 16) % 32 - 16))
			if u > 15 and (q.x + q.y < 3 or (q.x == q.y and q.x < 5) or (q.x == 0 and q.y < 8)): return [2 if q.x + q.y < 6 else 1, 1]
			return [2 if u < 15 else 3, 0]
		"damask":
			var u := posmod(x + (y / 32 % 2) * 16, 32)
			var q := Vector2(absf(u - 15.5), absf(y % 32 - 15.5))
			var r := q.x * 1.5 + q.y
			if r < 3.0 or (r > 7.0 and r < 9.5) or (q.x < 1.0 and q.y > 9.0): return [2, 1]
			return [1 if r >= 9.5 and r < 11.0 else (3 if r > 19.0 and r < 21.0 else 2), 0]
		"panelling":      # panels of 1 x 1 m with a rail between
			var u := x % 32
			var v := y % 64
			if u == 0 or v == 0: return [0, 0]
			if u in [1, 2] or v in [1, 2]: return [3, 0]
			if u in range(6, 28) and v in range(8, 58):
				if u == 6 or v == 8: return [0, 0]
				if u == 27 or v == 57: return [4, 0]
				if u in [9, 10] or v in [11, 12]: return [3, 0]
				return [1 if u > 24 or v > 54 else (1 if h(u / 2, y / 9, x / 32) > 880 else 2), 0]
			return [2, 0]
		"carpet":
			var u := posmod(x + y, 32)
			var v := posmod(x - y, 32)
			if u in [15, 16] and v in [15, 16]: return [3, 1]
			if (u == 0 or v == 0) and (x + y) % 4 < 2: return [2, 1]
			return [1 if h(x, y, 231) > 860 else (3 if h(x, y, 232) > 930 else 2), 0]
		"checker":
			var u := x % 32
			var v := y % 32
			if u == 31 or v == 31: return [1, 0]
			var white := (x / 32 + y / 32) % 2
			return [3 if u + v < 9 or (u + v) in [14, 15] else 2, white]
		"parquet":      # blocks of four boards, turned by turns
			var turned := (x / 32 + y / 32) % 2 == 1
			var u := (y if turned else x) % 32
			var v := (x if turned else y) % 32
			var id := h(x / 32 * 4 + (v / 8 if turned else 0), y / 32 * 4 + (0 if turned else v / 8), 241)
			if v % 8 == 7 or u == 31: return [0 if u == 31 else 1, 0]
			return [clampi((3 if id > 700 else (1 if id < 200 else 2)) + (1 if v % 8 == 0 else 0) - (1 if h(u / 7, v, id) > 900 else 0), 1, 4), 0]
		"rushes":      # woven mats
			var turned := (x / 16 + y / 16) % 2 == 1
			var u := (y if turned else x) % 16
			var v := (x if turned else y) % 16
			if u == 15: return [0, 0]
			return [[3, 2, 1, 2][v % 4] + (1 if u in [6, 7] and v % 4 == 0 else 0), 0]
		"furrow":      # earth with clods; the rows are in the model
			var r := h(x / 3, y / 2, 251)
			if r > 985: return [3, 1]
			return [3 if r > 900 else (1 if r < 170 else (0 if r > 860 and x % 3 == 0 else 2)), 0]
		"stalks":
			var id := h(x / 2, 261)
			var low := h(x / 2, 262) % 12
			if (y + low) % 64 in range(6): return [4 if x % 2 == 0 else 3, 1]
			return [0 if id < 180 else (1 if id < 380 else (3 if x % 2 == 0 and id > 600 else 2)), 0]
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
		return [1, 0]
	var light := (-from.y * 0.95 - from.x * 0.35) / 20.0 + (h(x / 2, y / 2, 5) - 500) * 0.0005
	if deep < 2.4 and light > 0.2:
		return [4, 0]
	return [3 if light > 0.42 else (2 if light > -0.3 else 1), 0]

# ---------- Textures ----------
## Patterns with a picture in gen/patterns come from there: red is the tone times 63, green marks the second colour.
static func layer(index: int) -> Image:
	var path := "res://gen/patterns/%s.png" % LAYERS[index]
	if FileAccess.file_exists(path):
		var drawn := Image.new()
		if drawn.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK and drawn.get_size() == Vector2i(SIZE, SIZE):
			drawn.convert(Image.FORMAT_RG8)
			return drawn
		push_error("cannot use " + path)
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RG8)
	for y in SIZE:
		for x in SIZE:
			var p := _px(LAYERS[index], x, y)
			img.set_pixel(x, y, Color8(clampi(p[0], 0, 4) * 63, 255 * p[1], 0))
	return img

## The version of a varied pattern that a tile shows. The same sums as in pixel.gdshader.
static func version(index: int, tile: Vector2i) -> int:
	if index >= VARIED:
		return index
	var a := posmod(tile.x, 32)
	var b := posmod(tile.y, 32)
	var n := a + b * 57 + 11
	var roll := (n * (n * 41 + 289) + 97) % 10007 % 1009 / 5
	return index + (roll % 2 if (a + b) % 2 == 0 else 2 + roll % 3)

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

## Five tones for each colour of the palette: shade, shade, itself, light and light. Each is one small step away.
static var _labs := Array(COLORS.replace("\r", "").replace("\n", " ").split(" ")).map(func(c): return _lab(Color(c)))
static var _ramps := _make_ramps()
static var _near := {}

static func _make_ramps() -> Array:
	var all := Array(COLORS.replace("\r", "").replace("\n", " ").split(" ")).map(func(c): return Color(c))
	return range(all.size()).map(func(i):
		var dark: Color = all[_step(i, -1)]
		var light: Color = all[_step(i, 1)]
		return [dark, dark, all[i], light, light])

## The next darker (-1) or lighter (1) colour: from the same row if that is a small step, else the nearest in the whole palette.
static func _step(i: int, way: int) -> int:
	var j := i + way
	while j >= 0 and j / 8 == i / 8 and j < _labs.size():
		var far: float = (_labs[j].x - _labs[i].x) * way
		if far > 0.13:
			break
		if far > 0.045:
			return j
		j += way
	var want: Vector3 = _labs[i] + Vector3(0.08 * way, 0, 0)
	var best := i
	var least := 0.006      # nothing like it: the colour itself
	for k in _labs.size():
		var far: float = (_labs[k].x - _labs[i].x) * way
		if far > 0.045 and far < 0.13:
			var d := _far(_labs[k], want)
			if d < least:
				least = d
				best = k
	return best

static func _far(a: Vector3, b: Vector3) -> float:
	var d := a - b
	return d.x * d.x + (d.y * d.y + d.z * d.z) * 2.2

static func _nearest(color: Color, calm := false) -> int:
	var key := [color.to_html(false), calm]
	if _near.has(key):
		return _near[key]
	var want := _lab(color)
	var strong := Vector2(want.y, want.z).length()
	if calm and strong > QUIET:
		var less := (QUIET + (strong - QUIET) * CALM) / strong
		want = Vector3(want.x, want.y * less, want.z * less)
	var best := 0
	var least := INF
	for i in _labs.size():
		var d := _far(_labs[i], want)
		if d < least:
			least = d
			best = i
	_near[key] = best
	return best

static func _lab(c: Color) -> Vector3:      # Oklab
	var q := c.srgb_to_linear()
	var l := pow(0.4122 * q.r + 0.5363 * q.g + 0.0515 * q.b, 1 / 3.0)
	var m := pow(0.2119 * q.r + 0.6807 * q.g + 0.1074 * q.b, 1 / 3.0)
	var s := pow(0.0883 * q.r + 0.2817 * q.g + 0.63 * q.b, 1 / 3.0)
	return Vector3(0.2105 * l + 0.7936 * m - 0.0041 * s, 1.978 * l - 2.4286 * m + 0.4506 * s, 0.0259 * l + 0.7828 * m - 0.8087 * s)

## The palette colour nearest to a colour.
static func snap(color: Color) -> Color:
	return _ramps[_nearest(color)][2]

## Which wood a piece in a style's colour is made of, dark to pale. Red-brown stays plain "wood", and so do painted colours.
static func wood_for(color: Color) -> String:
	var c := _lab(ramp(color)[2])
	var strong := Vector2(c.y, c.z).length()
	if strong < 0.03:
		return "birch" if c.x > 0.8 else ("walnut" if c.x < 0.4 and c.z > 0.005 else "wood")
	if strong > 0.12 or c.y < -0.012 or c.y > c.z * 1.6:
		return "wood"
	return "walnut" if c.x < 0.4 else ("wood" if c.x < 0.5 else ("oak" if c.x < 0.62 else ("pine" if c.x < 0.78 else "birch")))

## The colour of a building material: weathered straw for thatch, and no purple in what is meant to be grey.
const THATCH := {"fbb954": "b29062", "a2a947": "ab947a", "e6904e": "9e8c79", "cd683d": "b29062", "676633": "b29062"}
const GREYS := {"615f84": "626871", "7a7799": "828b98", "8690b2": "a6aeba"}
const NOT_GREYED := ["weave", "leather", "plaid", "stripe", "tarp", "hide", "fur", "zigzag", "stitched", "stretched", "wallpaper", "damask",
	"glass", "neon", "screen", "neonpanel", "lamp", "lamp_red", "lamp_amber", "lamp_green"]
static func material_color(pattern: String, color: String) -> String:
	if pattern == "thatch":
		return THATCH.get(color, color)
	return color if pattern in NOT_GREYED else GREYS.get(ramp(Color(color))[2].to_html(false), color)

static func ramp(color: Color) -> Array:
	var id: String = EARTH.get(color.to_html(false), color.to_html(false))
	return _ramps[_nearest(Color(id), not id in COLORS)]

## One row per colour; the first LAYERS.size() rows hold the second colours of the patterns.
static func palette(colors: Array) -> Image:
	var rows: Array = LAYERS.map(func(n): return ACCENTS.get(n, "7f708a")) + colors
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
	out.set_shader_parameter("shine_from", float(LAYERS.find(SHINE)))
	out.set_shader_parameter("varied", float(VARIED))
	return out

# ---------- Workshop ----------
static var _layers := {}

## Material of the flat sprites, Kit's second surface.
static func sprite_material(textures: Texture2DArray, shader: Shader, lit_from: int) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = shader
	out.set_shader_parameter("sprites", textures)
	out.set_shader_parameter("lit_from", float(lit_from))
	return out

static func _layer(i: int) -> Image:
	if not _layers.has(i):
		_layers[i] = layer(i)
	return _layers[i]

## Mesh arrays of a piece: `t` is Kit.triangles(), `mats` its eight patterns. Its palette holds its eight colours.
static func piece(t: Dictionary, mats: Array) -> Array:
	return arrays(t.pos, t.uv, range(8).map(func(i): return [LAYERS.find(mats[i]), LAYERS.size() + i]))

## The look as an ordinary texture, for programs without the shader. Returns {pos, nor, uv, image};
## the triangles are counter-clockwise, as in glTF.
static func bake(t: Dictionary, mats: Array, colors: Array) -> Dictionary:
	var a := piece(t, mats)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var paint := palette(colors)
	# Every flat piece of surface has vertices of its own, one after another.
	var charts := []
	var last := -1
	for i in range(0, order.size(), 3):
		if mini(order[i], mini(order[i + 1], order[i + 2])) > last:
			charts.append({tris = [], box = Rect2(uv[order[i]] * SIZE, Vector2.ZERO)})
		for k in 3:
			last = maxi(last, order[i + k])
			charts[-1].box = charts[-1].box.expand(uv[order[i + k]] * SIZE)
		charts[-1].tris.append(i)
	charts.sort_custom(func(p, q): return p.box.size.y > q.box.size.y)
	# ponytail: rows of falling height; big pieces drop to half the detail until they fit 2048 x 2048.
	var zoom := 1.0
	var wide := 64
	var high := 0
	while true:
		var at := Vector2i.ZERO
		var row := 0
		var fits := true
		for c in charts:
			c.lo = Vector2i((c.box.position * zoom).floor()) - Vector2i.ONE
			c.size = Vector2i((c.box.end * zoom).ceil()) + Vector2i.ONE - c.lo
			if at.x + c.size.x > wide:
				at = Vector2i(0, at.y + row)
				row = 0
			fits = fits and c.size.x <= wide
			c.at = at
			at.x += c.size.x
			row = maxi(row, c.size.y)
		high = (at.y + row + 3) / 4 * 4
		if fits and high <= wide:
			break
		if wide < 2048:
			wide *= 2
		else:
			zoom /= 2
	var image := Image.create_empty(wide, high, false, Image.FORMAT_RGB8)
	image.fill(paint.get_pixel(2, LAYERS.size()))      # gaps in the piece's own colour, so nothing dark shows from afar
	var out := {pos = PackedVector3Array(), nor = PackedVector3Array(), uv = PackedVector2Array(), image = image}
	for c in charts:
		# Position in the pattern and distance to the edges change evenly over a flat piece.
		var best := -1
		var most := 0.0
		for i: int in c.tris:
			var area := absf((uv[order[i + 1]] - uv[order[i]]).cross(uv[order[i + 2]] - uv[order[i]]))
			if area > most:
				most = area
				best = i
			for k in [0, 2, 1]:
				var v := order[i + k]
				out.pos.append(pos[v])
				out.nor.append(a[Mesh.ARRAY_NORMAL][v])
				out.uv.append((uv[v] * SIZE * zoom - Vector2(c.lo) + Vector2(c.at)) / Vector2(wide, high))
		if best < 0:
			continue
		var p := uv[order[best]] * SIZE
		var e := uv[order[best + 1]] * SIZE - p
		var f := uv[order[best + 2]] * SIZE - p
		var rim := []
		for k in 3:
			var pair := Vector2(a[Mesh.ARRAY_CUSTOM0][order[best + k] * 2], a[Mesh.ARRAY_CUSTOM0][order[best + k] * 2 + 1])
			rim.append(Vector4(floorf(pair.x / 4096.0), fmod(pair.x, 4096.0), floorf(pair.y / 4096.0), fmod(pair.y, 4096.0)) * 0.5)
		var look: Vector2 = a[Mesh.ARRAY_TEX_UV2][order[best]]
		var pattern := _layer(int(look.x))
		for y in c.size.y:
			for x in c.size.x:
				var q := (Vector2(c.lo + Vector2i(x, y)) + Vector2(0.5, 0.5)) / zoom
				var s := (q - p).cross(f) / e.cross(f)
				var r := e.cross(q - p) / e.cross(f)
				var far: Vector4 = rim[0] + (rim[1] - rim[0]) * s + (rim[2] - rim[0]) * r
				if look.x < VARIED:
					pattern = _layer(version(int(look.x), Vector2i((q / SIZE).floor())))
				var dot := pattern.get_pixel(posmod(floori(q.x), SIZE), posmod(floori(q.y), SIZE))
				# The same steps as in pixel.gdshader.
				var light := minf(far.x, far.z)
				var dark := minf(far.y, far.w)
				var tone := roundi(dot.r8 / 63.0)
				if light <= 1.0:
					tone += 1
				elif dark <= 1.0:
					tone -= 1
				image.set_pixelv(c.at + Vector2i(x, y), paint.get_pixel(clampi(tone, 0, 4), int(look.x if dot.g > 0.5 else look.y)))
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
		charts.append({list = list, n = normals[t], tile = tiles[t], upright = LAYERS[looks[tiles[t]][0]] in UPRIGHT, edgeless = LAYERS[looks[tiles[t]][0]] in EDGELESS})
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
		if look.x < VARIED:      # one start for the whole model, so the grain runs on round corners; other models start elsewhere
			shift = Vector2(h(count, 1) % 8, h(count, 2) % 8)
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

## Adds the mesh arrays of another piece, moved to its place.
static func join(to: Array, more: Array, at: Transform3D) -> void:
	var first: int = to[Mesh.ARRAY_VERTEX].size()
	to[Mesh.ARRAY_VERTEX].append_array(at * (more[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	to[Mesh.ARRAY_NORMAL].append_array(Transform3D(at.basis, Vector3.ZERO) * (more[Mesh.ARRAY_NORMAL] as PackedVector3Array))
	for i in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_CUSTOM0]:
		to[i].append_array(more[i])
	var order: PackedInt32Array = more[Mesh.ARRAY_INDEX]
	for i in order.size():
		order[i] += first
	to[Mesh.ARRAY_INDEX].append_array(order)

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
	if minf(c.size.x, c.size.y) * PER_METRE < 4.5 or c.edgeless:      # too thin for lines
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
