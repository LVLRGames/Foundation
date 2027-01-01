extends RefCounted

## Words and logos on signs, cut from the one sheet that fonts/bake.gd draws. All those of a tile are a single mesh.
## A label is {"text", "face"} or {"logo"}, with "transform" (its middle, +Z to the reader), "height" of a capital or
## of the logo in metres, "color" and how much it "glow"s at night. Words keep within "room" metres where that is given.

const SHEET := "res://addons/foundation/city/pixel/letters.json"
const PLAIN := &"Silkscreen"
## A label is drawn up to this many times its height away.
const REACH := 200.0

static var _sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHEET))


## Width of a line with capitals one metre high.
static func width(face: StringName, text: String) -> float:
	var font: Dictionary = _sheet["faces"][String(face)]
	var at := 0.0
	var wide := 1.0
	for letter in text:
		var glyph: Array = font["glyphs"].get(letter, font["glyphs"]["-"])
		# Some letters have a tail that reaches beyond the next one.
		wide = maxf(wide, at + maxf(glyph[6], glyph[4] + glyph[2]))
		at += glyph[6]
	return wide / float(font["capital"])


static func build(labels: Array, snap: Callable) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var cuts := PackedVector2Array()
	var reach := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var sheet := Vector2(_sheet["size"][0], _sheet["size"][1])
	var add := func(label: Dictionary, x: float, y: float, glyph: Array, scale: float) -> void:
		var size := Vector2(glyph[2], glyph[3])
		var first := points.size()
		var tone: Color = snap.call(label["color"])
		tone.a = label.get("glow", 0.0)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			points.append(label["transform"] * Vector3((x + corner.x * size.x) * scale, (y - corner.y * size.y) * scale, 0.0))
			normals.append((label["transform"].basis.z as Vector3).normalized())
			cuts.append((Vector2(glyph[0], glyph[1]) + corner * size) / sheet)
			reach.append(Vector2(clampf(float(label["height"]) * REACH, 26.0, 600.0), 0.0))
			colors.append(tone)
		indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	for label: Dictionary in labels:
		if label.has("logo"):
			var mark: Array = _sheet["logos"][label["logo"]]
			add.call(label, -0.5 * float(mark[2]), 0.5 * float(mark[3]), mark, float(label["height"]) / float(mark[3]))
			continue
		var face := String(label.get("face", PLAIN))
		var font: Dictionary = _sheet["faces"][face]
		var scale := minf(label["height"], float(label.get("room", INF)) / width(face, label["text"])) / float(font["capital"])
		var x := -0.5 * width(face, label["text"]) * float(font["capital"])
		for letter: String in label["text"]:
			var glyph: Array = font["glyphs"].get(letter, font["glyphs"]["-"])
			if glyph[2] > 0:
				add.call(label, x + float(glyph[4]), -0.5 * float(font["capital"]) - float(glyph[5]), glyph, scale)
			x += float(glyph[6])
	if points.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = cuts
	arrays[Mesh.ARRAY_TEX_UV2] = reach
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
