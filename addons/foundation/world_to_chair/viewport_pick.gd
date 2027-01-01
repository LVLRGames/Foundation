extends RefCounted

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")


## Resolve visible scene geometry, then map a ground hit to its most specific overlay.
static func pick(result: Gen.AreaResult, area: Node3D, origin: Vector3, direction: Vector3, excluded: RID, far: float) -> StringName:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * far, 1, [excluded])
	var hit := area.get_world_3d().direct_space_state.intersect_ray(query)
	var limit: Vector3 = hit.get("position", query.to)
	var road_id := _road_pick(area.get_node_or_null("Roads") as MeshInstance3D, origin, limit)
	if road_id != &"":
		return road_id
	if hit.is_empty():
		return &""
	var collider: Node = hit["collider"]
	if collider.has_meta("w2c_pick_face_ids"):
		var face_ids: PackedStringArray = collider.get_meta("w2c_pick_face_ids")
		var face := int(hit.get("face_index", -1))
		if face >= 0 and face < face_ids.size():
			return StringName(face_ids[face])
		# Some physics backends omit the original concave face index.
		return _massing_pick(result, limit)
	var id := StringName(collider.get_meta("w2c_id", ""))
	if id != &"":
		return id
	if collider.has_meta("w2c_pick_surface"):
		match String(collider.get_meta("w2c_pick_surface")):
			"terrain":
				return _land_pick(result, Vector2(limit.x, limit.z))
			"furnished_floor":
				var normal: Vector3 = hit["normal"]
				var floor := Gen.get_selected_floor(result)
				if floor != null and normal.y > 0.5 and absf(floor.elevation - limit.y) < 0.10:
					for room in floor.rooms:
						if Geometry2D.is_point_in_polygon(Vector2(limit.x, limit.z), room.boundary):
							return room.room_id
					return Gen.floor_element_id(result)
	var parent := collider
	while parent != null and parent != area:
		if parent.has_meta("w2c_building_id"):
			return StringName(parent.get_meta("w2c_building_id"))
		parent = parent.get_parent()
	return &""


static func _road_pick(roads: MeshInstance3D, origin: Vector3, limit: Vector3) -> StringName:
	if roads == null or roads.mesh == null or roads.mesh.get_surface_count() == 0:
		return &""
	var from_xz := Vector2(origin.x, origin.z)
	var to_xz := Vector2(limit.x, limit.z)
	var spans: Array = roads.get_meta("w2c_pick_spans", [])
	var candidates: Array[Dictionary] = []
	for span: Dictionary in spans:
		var polygon: PackedVector2Array = span["polygon"]
		if _segment_reaches_polygon(from_xz, to_xz, polygon):
			candidates.append(span)
	if candidates.is_empty():
		return &""
	var vertices: PackedVector3Array = roads.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var nearest := INF
	var selected: StringName
	for span in candidates:
		var start: int = span["first"]
		var end := start + int(span["count"])
		for index in range(start, end, 3):
			var intersection: Variant = Geometry3D.segment_intersects_triangle(origin, limit, vertices[index], vertices[index + 1], vertices[index + 2])
			if intersection == null:
				continue
			var distance := origin.distance_squared_to(intersection)
			if distance < nearest:
				nearest = distance
				selected = StringName(span["id"])
	return selected


static func _segment_reaches_polygon(a: Vector2, b: Vector2, points: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(a, points) or Geometry2D.is_point_in_polygon(b, points):
		return true
	for i in range(points.size()):
		if Geometry2D.segment_intersects_segment(a, b, points[i], points[(i + 1) % points.size()]) != null:
			return true
	return false


static func _massing_pick(result: Gen.AreaResult, point: Vector3) -> StringName:
	var xz := Vector2(point.x, point.z)
	for building in result.world.get_buildings():
		if building.stable_id == result.selected_building_id or point.y > building.base_elevation + building.height + 0.02:
			continue
		if building.world_bounds.grow(0.04).has_point(xz) and Gen.point_in_or_on(xz, building.footprint, 0.04):
			return building.stable_id
	return &""


static func _land_pick(result: Gen.AreaResult, point: Vector2) -> StringName:
	for parcel in result.world.get_parcels():
		if parcel.world_bounds.has_point(point) and Geometry2D.is_point_in_polygon(point, parcel.boundary):
			return parcel.stable_id
	for block in result.world.get_blocks():
		if block.world_bounds.has_point(point) and Geometry2D.is_point_in_polygon(point, block.outer_boundary):
			return block.stable_id
	for district in result.world.get_districts():
		for polygon in district.boundary_components:
			if Geometry2D.is_point_in_polygon(point, polygon):
				return district.stable_id
	return &"area" if result.rect.has_point(point) else &""
