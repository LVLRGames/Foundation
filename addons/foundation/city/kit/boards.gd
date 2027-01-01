extends SceneTree

## Reads what the catalog of the kit does not tell from its models, and keeps it in boards.json: the colour of every
## board a sign is written on (the catalog only has the average of a piece, frame and posts included), which
## walls are nothing but leaves, and what walls, roofs and families of towers look like from afar. Run it for a new pack:
## godot --headless --path . --script res://addons/foundation/city/kit/boards.gd

const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Pixel = preload("res://addons/foundation/city/pixel/pixel.gd")
const REACH := 0.3


func _init() -> void:
	var box: Resource = load("res://addons/foundation/city/pixel/patterns.res")
	var palette: Image = box.get_meta(&"palette")
	Kit.neutralise(palette)
	var out := {}
	var missing := PackedStringArray()
	for period: StringName in Kit.PERIODS:
		Kit.use(period)
		var kit := Kit.new()
		var faces := {}
		for id: StringName in Kit.PIECES:
			var boards: Dictionary = Kit.PIECES[id].get("boards", {})
			if boards.is_empty() or Kit.PIECES[id].has("glazed"):
				continue
			var arrays := kit.mesh(id).surface_get_arrays(0)
			faces[id] = {}
			for board: String in boards:
				var turn := Basis(Vector3.UP, deg_to_rad(boards[board][2]) if (boards[board] as Array).size() > 2 else 0.0)
				var found := _face(arrays, Transform3D(turn, Kit.anchor(id, board)), palette)
				if found.is_empty():
					missing.append("%s %s %s" % [period, id, board])
				else:
					faces[id][board] = found
		kit.mesh(Kit.PIECES.keys()[0])
		var seen := {}
		for name: String in Kit.TONES:
			if name.get_slice("_", 0) in ["wall", "cladding", "roof", "inner"]:
				var look := kit.surface(name)
				seen[name] = _average(box.get_meta(&"images")[int(look.x)], look, palette).to_html(false)
		for family: String in Kit.FAMILIES:
			var wall := Kit.member(family, "tower_wall")
			if not wall.is_empty():
				seen[family] = _front(kit.mesh(wall).surface_get_arrays(0), palette).to_html(false)
		out[period] = {"seen": seen, "faces": faces, "leafy": Kit.TONES.keys().filter(func(wall: String) -> bool: return wall.begins_with("wall_") and Pixel.LAYERS[int(kit.surface(wall).x)] == "ivy")}
	var file := FileAccess.open("res://addons/foundation/city/kit/boards.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(out, "\t", false))
	file.close()
	print("boards without a face: %d %s" % [missing.size(), missing.slice(0, 8)])
	quit()


## What a pattern looks like from so far away that it is one colour.
static func _average(pattern: Image, look: Vector2, palette: Image) -> Color:
	var sum := Color(0, 0, 0)
	for y in pattern.get_height():
		for x in pattern.get_width():
			var cell := pattern.get_pixel(x, y)
			sum += palette.get_pixel(clampi(int(cell.r * 255.0 / 63.0), 0, 4), int(look.x if cell.g > 0.5 else look.y))
	return sum / float(pattern.get_width() * pattern.get_height())


## The colour that covers most of the front of a piece. Glass and what is behind it stand further back.
static func _front(arrays: Array, palette: Image) -> Color:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tints: Variant = arrays[Mesh.ARRAY_COLOR]
	var looks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	var areas := {}
	for first in range(0, order.size(), 3):
		var a := points[order[first]]
		if a.z < -0.05:
			continue
		var area := absf((points[order[first + 1]] - a).cross(points[order[first + 2]] - a).z)
		var color: Color = palette.get_pixel(2, int(looks[order[first]].y + 0.5)) * (tints[order[first]] if tints != null else Color.WHITE)
		areas[color] = areas.get(color, 0.0) + area
	return areas.keys().reduce(func(best: Color, color: Color) -> Color: return color if areas[color] > areas[best] else best)


## The colour of what lies right behind the anchor, a little aside of it, or "".
static func _face(arrays: Array, frame: Transform3D, palette: Image) -> String:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tints: Variant = arrays[Mesh.ARRAY_COLOR]
	var looks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	var from := frame * Vector3(0.11, 0.03, REACH)
	var to := frame * Vector3(0.11, 0.03, -REACH)
	var nearest := INF
	var color := ""
	for first in range(0, order.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(from, to, points[order[first]], points[order[first + 1]], points[order[first + 2]])
		if hit != null and from.distance_to(hit) < nearest:
			nearest = from.distance_to(hit)
			var middle := palette.get_pixel(2, int(looks[order[first]].y + 0.5))
			color = (middle * (tints[order[first]] if tints != null else Color.WHITE)).to_html(false)
	return color
