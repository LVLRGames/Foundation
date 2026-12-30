extends RefCounted

## Free ground of one area. Everything outdoors is placed through it, so nothing stands on a road,
## in a doorway or inside something else, and placing thousands of pieces stays quick.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")

const CELL := 8.0
const STEEPEST := 0.3
## Ground of periods that never paved a road.
const UNPAVED := {"ground_asphalt": "ground_soil", "ground_concrete": "ground_gravel", "ground_paving": "ground_gravel", "ground_brick_paving": "ground_cobble"}

var city: RefCounted
var ground: Gen.AreaResult
## Age of the pieces to choose, and the style of benches, lamps and other street furniture.
var age := &""
var style := ""
var _cells: Dictionary = {}


func _init(p_city: RefCounted) -> void:
	city = p_city
	ground = city.ground


func height(at: Vector2) -> float:
	return Gen.terrain_height(ground, at)


## `layer` 1 is the carriageway, which only parked cars may use.
func block(polygon: PackedVector2Array, layer := 0) -> void:
	var entry := [polygon, layer]
	for cell in _covered(polygon):
		_cells.get_or_add(cell, []).append(entry)


func is_free(polygon: PackedVector2Array, layer := 0) -> bool:
	for cell in _covered(polygon):
		for entry: Array in _cells.get(cell, []):
			if (layer == 0 or entry[1] != layer) and not Geometry2D.intersect_polygons(polygon, entry[0]).is_empty():
				return false
	return true


static func _covered(polygon: PackedVector2Array) -> Array[Vector2i]:
	var bounds := FoundationBlockRecord._bounds_for_boundary(polygon)
	var first := Vector2i((bounds.position / CELL).floor())
	var last := Vector2i((bounds.end / CELL).floor())
	var cells: Array[Vector2i] = []
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			cells.append(Vector2i(x, y))
	return cells


## Stands a kit piece on the ground when the spot is free, level and inside the area. `facing` is
## where its front looks. `room` is extra space claimed all around it. The name of a group, such as
## "tree_round", stands for one of its pieces; false when the period has none. Poles, signs and trees stand with their foot at `at`.
func put(name: StringName, at: Vector2, facing: Vector2, scale := Vector3.ONE, room := 0.1, lift := 0.0, layer := 0) -> bool:
	var asset := Kit.one_of(name, hash(Vector2i((at * 8.0).round())), age, style)
	if asset.is_empty():
		return false
	var type := Kit.type_of(asset)
	if type == "street_lamp" and Kit.anchor(asset, "foot").x > 0.05:
		# Lamps reach over the road along +x, whichever way the kit has their arm.
		facing = -facing
	elif layer == 1 and String(name).begins_with("street_lamp"):
		# What stands in for a lamp has no slender post to put at the kerb.
		layer = 0
	var size: Vector3 = Kit.SIZES[asset] * scale
	var frame := Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(at.x, 0.0, at.y))
	var claim := size
	var base := frame
	if Kit.POSTS.has(type):
		# People walk beneath crowns, arms and boards. A tree still keeps others at some distance.
		var post: Array = Kit.SOLID[asset]
		frame = frame.translated_local(-Vector3(post[0].x, 0.0, post[0].z) * scale)
		claim = Vector3(size.x * 0.5, size.y, size.z * 0.5) if type in ["tree", "street_tree"] else post[1] * scale
	# A sliver of ground would slip through the comparison: two fences on one boundary.
	var outline := Gen.box_corners_2d(base, Vector3(claim.x, claim.y, maxf(claim.z, 0.1)), room)
	var low := INF
	var high := -INF
	for point in Gen.box_corners_2d(base, claim):
		if not ground.rect.has_point(point):
			return false
		var here := height(point)
		low = minf(low, here)
		high = maxf(high, here)
	if high - low > minf(STEEPEST * maxf(1.0, maxf(claim.x, claim.z) * 0.5), 0.9) or not is_free(outline, layer):
		return false
	# Nor may the ground rise through the middle of a long piece.
	if height(at) - low > 0.55 + lift:
		return false
	# An arm or a crown may reach over the road, but the post itself stands beside it.
	if layer == 1 and Kit.SOLID.has(asset):
		var post: Array = Kit.SOLID[asset]
		if not is_free(Gen.box_corners_2d(frame.translated_local(post[0] * scale * Vector3(1.0, 0.0, 1.0)), post[1] * scale)):
			return false
	frame.origin.y = low + lift
	city.street.append({"asset": asset, "transform": frame, "scale": scale, "size": size, "id": StringName("out_%d_%s" % [city.street.size(), asset])})
	block(outline)
	return true


## `surface` is a ground texture of the kit, or plain paint.
func paint(polygon: PackedVector2Array, color: Color, lift := 0.05, surface := "ground") -> void:
	if polygon.size() >= 3:
		surface = surface if District.level()["motor"] else UNPAVED.get(surface, surface)
		city.paint.append({"polygon": polygon, "color": color, "lift": lift, "surface": surface})
