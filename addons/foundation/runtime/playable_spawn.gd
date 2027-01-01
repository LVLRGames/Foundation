class_name FoundationPlayableSpawn
extends RefCounted

## Deterministic read-only safe-spawn selection for playable Foundation worlds.

const MAXIMUM_SPAWN_SLOPE_DEGREES := 32.0
const BUILDING_CLEARANCE := 0.5
const GROUND_CLEARANCE := 0.08
const EPSILON := 0.000001


static func find_spawn(
	world: FoundationWorldData,
	terrain: FoundationTerrainData,
	terrain_origin_cell: Vector2i,
	capsule_height: float,
	capsule_radius: float
) -> Vector3:
	if world == null or terrain == null or terrain.grid_cells.x <= 0 or terrain.grid_cells.y <= 0:
		return Vector3.ZERO
	var radius := maxf(0.0, capsule_radius)
	var origin := Vector2(terrain_origin_cell) * terrain.cell_size
	var target := _preferred_target(world)
	var candidates: Array[Dictionary] = []
	for cross_section in world.get_road_cross_sections():
		var edge := world.get_record(cross_section.road_edge_id) as FoundationRoadEdge
		if edge != null and bool(edge.grading_requirements.get("bridge_candidate", false)):
			continue
		var lanes: Array[FoundationRoadLane] = []
		lanes.assign(cross_section.lanes)
		lanes.sort_custom(FoundationRoadLane.less)
		for lane in lanes:
			for point_index in range(lane.centerline.size() - 1):
				var point := Vector2(
					(lane.centerline[point_index].x + lane.centerline[point_index + 1].x) * 0.5,
					(lane.centerline[point_index].z + lane.centerline[point_index + 1].z) * 0.5
				)
				candidates.append({
					"point": point,
					"distance_squared": point.distance_squared_to(target),
					"stable_key": "%s|%s|%08d" % [
						cross_section.stable_id, lane.lane_id, point_index,
					],
				})
	candidates.sort_custom(_candidate_less)
	for candidate in candidates:
		var point: Vector2 = candidate["point"]
		if _is_safe(world, terrain, origin, point, radius):
			return _with_ground_height(terrain, origin, point, capsule_height, radius)

	var fallback := _find_grid_fallback(world, terrain, origin, target, radius)
	return _with_ground_height(terrain, origin, fallback, capsule_height, radius)


static func _preferred_target(world: FoundationWorldData) -> Vector2:
	for anchor in world.get_anchors():
		if anchor.anchor_category == FoundationCityAnchor.CATEGORY_CITY_CENTER:
			return Vector2(anchor.world_position.x, anchor.world_position.z)
	return world.metadata.world_bounds.get_center()


static func _find_grid_fallback(
	world: FoundationWorldData,
	terrain: FoundationTerrainData,
	origin: Vector2,
	target: Vector2,
	radius: float
) -> Vector2:
	var local_target := target - origin
	var center_cell := Vector2i(
		clampi(floori(local_target.x / terrain.cell_size), 0, terrain.grid_cells.x - 1),
		clampi(floori(local_target.y / terrain.cell_size), 0, terrain.grid_cells.y - 1)
	)
	var maximum_ring := maxi(terrain.grid_cells.x, terrain.grid_cells.y)
	for ring in range(maximum_ring + 1):
		for offset_y in range(-ring, ring + 1):
			for offset_x in range(-ring, ring + 1):
				if maxi(absi(offset_x), absi(offset_y)) != ring:
					continue
				var cell := center_cell + Vector2i(offset_x, offset_y)
				if not terrain.is_valid_cell(cell):
					continue
				var point := origin + (Vector2(cell) + Vector2(0.5, 0.5)) * terrain.cell_size
				if _is_safe(world, terrain, origin, point, radius):
					return point
	var minimum := origin + Vector2.ONE * radius
	var maximum := origin + Vector2(terrain.grid_cells) * terrain.cell_size - Vector2.ONE * radius
	return Vector2(
		clampf(target.x, minimum.x, maximum.x),
		clampf(target.y, minimum.y, maximum.y)
	)


static func _is_safe(
	world: FoundationWorldData,
	terrain: FoundationTerrainData,
	origin: Vector2,
	point: Vector2,
	radius: float
) -> bool:
	var edge_clearance := radius + GROUND_CLEARANCE
	var local := point - origin
	var terrain_size := Vector2(terrain.grid_cells) * terrain.cell_size
	if (
		local.x < edge_clearance
		or local.y < edge_clearance
		or local.x > terrain_size.x - edge_clearance
		or local.y > terrain_size.y - edge_clearance
	):
		return false
	var sampler := FoundationTerrainSampler.new(terrain)
	if sampler.get_slope_degrees_at_world(local) > MAXIMUM_SPAWN_SLOPE_DEGREES:
		return false
	var cell := Vector2i(
		clampi(floori(local.x / terrain.cell_size), 0, terrain.grid_cells.x - 1),
		clampi(floori(local.y / terrain.cell_size), 0, terrain.grid_cells.y - 1)
	)
	if (terrain.get_cell_flags(cell) & FoundationTerrainData.CellFlag.WATER) != 0:
		return false
	var clearance := radius + BUILDING_CLEARANCE
	var query_bounds := Rect2(point - Vector2.ONE * clearance, Vector2.ONE * clearance * 2.0)
	for record in world.query_bounds(query_bounds, [FoundationWorldData.BUILDING_LAYER]):
		var building := record as FoundationBuildingRecord
		if building == null or building.footprint.size() < 3:
			continue
		if Geometry2D.is_point_in_polygon(point, building.footprint):
			return false
		if _distance_to_polygon(point, building.footprint) < clearance:
			return false
	return true


static func _with_ground_height(
	terrain: FoundationTerrainData,
	origin: Vector2,
	point: Vector2,
	capsule_height: float,
	capsule_radius: float
) -> Vector3:
	var sampler := FoundationTerrainSampler.new(terrain)
	var ground_height := sampler.get_height_at_world(point - origin)
	var center_height := maxf(maxf(0.0, capsule_height) * 0.5, maxf(0.0, capsule_radius))
	return Vector3(point.x, ground_height + center_height + GROUND_CLEARANCE, point.y)


static func _distance_to_polygon(point: Vector2, polygon: PackedVector2Array) -> float:
	var minimum_distance := INF
	for index in range(polygon.size()):
		minimum_distance = minf(
			minimum_distance,
			_distance_to_segment(point, polygon[index], polygon[(index + 1) % polygon.size()])
		)
	return minimum_distance


static func _distance_to_segment(point: Vector2, from: Vector2, to: Vector2) -> float:
	var segment := to - from
	var length_squared := segment.length_squared()
	if length_squared <= EPSILON:
		return point.distance_to(from)
	var ratio := clampf((point - from).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_to(from + segment * ratio)


static func _candidate_less(a: Dictionary, b: Dictionary) -> bool:
	var a_distance := float(a["distance_squared"])
	var b_distance := float(b["distance_squared"])
	if not is_equal_approx(a_distance, b_distance):
		return a_distance < b_distance
	return String(a["stable_key"]) < String(b["stable_key"])
