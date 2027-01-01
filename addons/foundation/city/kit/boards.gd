extends SceneTree

## Reads the colour of the board a sign is written on from every model with boards, and keeps them in boards.json.
## The kit itself only tells the average of a whole piece, its frame and posts included. Run it for a new pack:
## godot --headless --path . --script res://addons/foundation/city/kit/boards.gd

const Kit = preload("res://addons/foundation/city/city_kit.gd")
const REACH := 0.3


func _init() -> void:
	var palette: Image = load("res://addons/foundation/city/pixel/patterns.res").get_meta(&"palette")
	var out := {}
	var missing := PackedStringArray()
	for period: StringName in Kit.PERIODS:
		Kit.use(period)
		var kit := Kit.new()
		out[period] = {}
		for id: StringName in Kit.PIECES:
			var boards: Dictionary = Kit.PIECES[id].get("boards", {})
			if boards.is_empty() or Kit.PIECES[id].has("glazed"):
				continue
			var arrays := kit.mesh(id).surface_get_arrays(0)
			out[period][id] = {}
			for board: String in boards:
				var turn := Basis(Vector3.UP, deg_to_rad(boards[board][2]) if (boards[board] as Array).size() > 2 else 0.0)
				var found := _face(arrays, Transform3D(turn, Kit.anchor(id, board)), palette)
				if found.is_empty():
					missing.append("%s %s %s" % [period, id, board])
				else:
					out[period][id][board] = found
	var file := FileAccess.open("res://addons/foundation/city/kit/boards.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(out, "\t", false))
	file.close()
	print("boards without a face: %d %s" % [missing.size(), missing.slice(0, 8)])
	quit()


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
