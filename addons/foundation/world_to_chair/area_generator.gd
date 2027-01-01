extends RefCounted

## World-to-chair first playable: one deterministic, Node-free data result for an explicit
## bounded hilly city area, down to one furnished room with a chair.
## Reuses the Phase 3-12 generators unchanged. No class_name on purpose: headless --script
## runs may not have a refreshed global class cache, so callers preload this script.

const FurnitureRecord = preload("res://addons/foundation/world_to_chair/furniture_record.gd")

const GENERATOR_VERSION := 3
const METER_GRID_VERSION := 3
const CONTENT_PACK: StringName = &"world-to-chair-1"
const BIOME_ID := "temperate_hills"
const ROCK_ELEVATION := 11.0
const ROAD_HALF_WIDTH := 3.5
const ROAD_VERGE := 1.0
const RING_INSET := 16.0
const STUB_INSET := 8.0
const MAX_INTERIOR_CANDIDATES := 24
const CHAIR_SIZE := Vector3(0.5, 0.9, 0.5)
const CHAIR_YAW_DEGREES := 30.0
const CHAIR_MARGIN := 0.15
const CHAIR_ASSET := "foundation://placeholder/furniture/chair_box"
const RAMP_TARGET_SLOPE_DEGREES := 20.0
const RAMP_MIN_LENGTH := 4.0
const CONTAINMENT_EPSILON := 0.05


class AreaResult:
	extends RefCounted
	var inputs: Dictionary = {}
	var rect := Rect2()
	var terrain_origin := Vector2.ZERO
	var world: FoundationWorldData
	var terrain: FoundationTerrainData
	var sampler: FoundationTerrainSampler
	var authoring := FoundationAuthoringSession.new()
	var selected_building_id: StringName
	var selected_room_id: StringName
	var selected_floor_index := 0
	var room_transform := Transform3D.IDENTITY
	var furniture: Array = []
	var ramp: Dictionary = {}
	var elements: Array[Dictionary] = []
	var custom_data: Dictionary = {}
	var diagnostics := PackedStringArray()


static func default_inputs(seed := 1337, rect := Rect2(0.0, 0.0, 256.0, 256.0)) -> Dictionary:
	return {
		"seed": seed,
		"generator_version": GENERATOR_VERSION,
		"rect": {"x": rect.position.x, "y": rect.position.y, "w": rect.size.x, "h": rect.size.y},
		"terrain_amplitude": 10.0,
		"grid_angle_degrees": 17.0,
		"grid_spacing": 64.0,
		"selected_building_id": "",
	}


static func rect_from_inputs(inputs: Dictionary) -> Rect2:
	var data: Dictionary = inputs.get("rect", {})
	return Rect2(float(data.get("x", 0.0)), float(data.get("y", 0.0)), float(data.get("w", 256.0)), float(data.get("h", 256.0)))


## Keep old saved seeds on their own sample lattice and elevation step.
static func coordinates_for_version(version: int) -> FoundationCoordinateSystem:
	if version < METER_GRID_VERSION:
		return FoundationCoordinateSystem.new(4.0, 1.0, Vector2i(32, 32))
	# Keep the same 128 m chunk footprint. A finer elevation step avoids turning
	# the same broad hills into repeated 45-degree ridges at the denser resolution.
	return FoundationCoordinateSystem.new(1.0, 0.25, Vector2i(128, 128))


static func aligned_rect(rect: Rect2, coordinates: FoundationCoordinateSystem) -> Rect2:
	var size := coordinates.get_chunk_world_size()
	var start := Vector2(floorf(rect.position.x / size.x) * size.x, floorf(rect.position.y / size.y) * size.y)
	var finish := Vector2(ceilf(rect.end.x / size.x) * size.x, ceilf(rect.end.y / size.y) * size.y)
	finish = Vector2(maxf(finish.x, start.x + size.x), maxf(finish.y, start.y + size.y))
	return Rect2(start, finish - start)


## Generates the area. custom_data is target_id -> {"namespace:key": {"version": int, "value": Variant}};
## it is preserved and mirrored onto chunks/elements, never interpreted.
static func generate(inputs: Dictionary, custom_data: Dictionary = {}) -> AreaResult:
	var result := AreaResult.new()
	result.inputs = inputs.duplicate(true)
	var seed := int(inputs.get("seed", 1337))
	var version := int(inputs.get("generator_version", GENERATOR_VERSION))
	var coordinates := coordinates_for_version(version)
	result.rect = aligned_rect(rect_from_inputs(inputs), coordinates)
	result.terrain_origin = result.rect.position

	var metadata := FoundationWorldMetadata.new()
	metadata.seed = seed
	metadata.generator_version = version
	metadata.content_pack_version = CONTENT_PACK
	metadata.world_bounds = result.rect
	metadata.generation_metadata = {"world_to_chair_inputs": result.inputs.duplicate(true), "biome": BIOME_ID}
	var world := FoundationWorldData.new(metadata, coordinates)
	world.initialize_default_layers()
	world.initialize_partitions()
	result.world = world

	result.terrain = create_terrain_data(seed, version, result.rect, coordinates)
	var noise := make_noise(seed)
	var amplitude := float(inputs.get("terrain_amplitude", 10.0))
	for chunk in terrain_chunks(result.terrain):
		generate_terrain_chunk(result.terrain, chunk, result.terrain_origin, noise, amplitude)
	result.sampler = FoundationTerrainSampler.new(result.terrain)

	_register_roads(result)
	if version < 2:
		_paint_roads(result)
	_check_step(result, "blocks", FoundationBlockExtractor.generate(world).success)
	_check_step(result, "parcels", FoundationParcelSubdivider.generate(world).success)
	if version >= 2:
		_reserve_parcel_right_of_way(result)
	_check_step(result, "buildings", FoundationBuildingGenerator.generate(world).success)
	_settle_buildings(result)
	_check_step(result, "facades", FoundationFacadeGenerator.generate(world).success)
	_check_step(result, "districts", FoundationDistrictGenerator.generate(world).success)
	_select_and_furnish(result)
	if version < 2:
		_compute_ramp(result)
	else:
		result.diagnostics.append_array(validate_road_clearance(result))
	result.custom_data = custom_data.duplicate(true)
	rebuild_elements(result)
	return result


static func _check_step(result: AreaResult, step: String, success: bool) -> void:
	if not success:
		result.diagnostics.append("Generator step failed: %s" % step)


# --- Terrain: heights come from world coordinates only, so chunk order cannot matter and
# --- shared chunk-edge vertices are written with identical values by either neighbour.

static func create_terrain_data(seed: int, version: int, rect: Rect2, coordinates: FoundationCoordinateSystem) -> FoundationTerrainData:
	var cells := Vector2i(roundi(rect.size.x / coordinates.cell_size), roundi(rect.size.y / coordinates.cell_size))
	return FoundationTerrainData.new(seed, cells, coordinates.cell_size, coordinates.height_step, coordinates.chunk_cells, version, CONTENT_PACK)


static func make_noise(seed: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = FoundationSeed.derive(seed, &"world_to_chair_terrain")
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.006
	noise.fractal_octaves = 3
	return noise


static func height_at_world(noise: FastNoiseLite, world_xz: Vector2, amplitude: float) -> float:
	var n := noise.get_noise_2d(world_xz.x, world_xz.y)
	var ridge := sin(world_xz.x * 0.019) * cos(world_xz.y * 0.023)
	return maxf(0.0, amplitude * (0.55 + 0.6 * n + 0.25 * ridge))


static func terrain_chunks(data: FoundationTerrainData) -> Array[Vector2i]:
	var chunks: Array[Vector2i] = []
	var count := data.get_chunk_count()
	for y in range(count.y):
		for x in range(count.x):
			chunks.append(Vector2i(x, y))
	return chunks


static func generate_terrain_chunk(
	data: FoundationTerrainData,
	chunk: Vector2i,
	origin: Vector2,
	noise: FastNoiseLite,
	amplitude: float
) -> void:
	var rect := data.get_chunk_cell_rect(chunk)
	for y in range(rect.position.y, rect.end.y + 1):
		for x in range(rect.position.x, rect.end.x + 1):
			var vertex := Vector2i(x, y)
			var world_xz := origin + Vector2(vertex) * data.cell_size
			data.set_vertex_height(vertex, height_at_world(noise, world_xz, amplitude), FoundationTerrainData.ModificationSource.NATURAL, false)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			var average := (
				data.get_vertex_height(cell) + data.get_vertex_height(cell + Vector2i.RIGHT)
				+ data.get_vertex_height(cell + Vector2i.DOWN) + data.get_vertex_height(cell + Vector2i.ONE)
			) * 0.25
			var surface := FoundationTerrainSurface.Type.ROCK if average >= ROCK_ELEVATION else FoundationTerrainSurface.Type.GRASS
			if data.generator_version >= 2 and surface == FoundationTerrainSurface.Type.GRASS and average >= 7.0:
				surface = FoundationTerrainSurface.Type.DIRT
			data.set_cell_surface(cell, surface, false)
			data.set_cell_diagonal(cell, data.calculate_preferred_diagonal(cell), false)


static func terrain_height(result: AreaResult, world_xz: Vector2) -> float:
	return result.sampler.get_height_at_world(world_xz - result.terrain_origin)


# --- Streets: a rotated grid plus an axis-aligned ring road, fed to the existing extractors.

static func _register_roads(result: AreaResult) -> void:
	var rect := result.rect
	var ring := rect.grow(-RING_INSET)
	var stub := rect.grow(-STUB_INSET)
	var corners: Array[Vector2] = [ring.position, Vector2(ring.end.x, ring.position.y), ring.end, Vector2(ring.position.x, ring.end.y)]
	for index in range(4):
		_add_road(result, "ring_%d" % index, corners[index], corners[(index + 1) % 4], FoundationRoadEdge.CLASS_COLLECTOR)
	var angle := deg_to_rad(float(result.inputs.get("grid_angle_degrees", 17.0)))
	var spacing := float(result.inputs.get("grid_spacing", 64.0))
	var center := rect.get_center()
	var count := int(ceilf(rect.size.length() / spacing))
	for family in range(2):
		var direction := Vector2.from_angle(angle + float(family) * PI * 0.5)
		var normal := Vector2(-direction.y, direction.x)
		for k in range(-count, count + 1):
			var segment := clip_line(center + normal * (float(k) * spacing), direction, stub)
			if segment.size() != 2 or segment[0].distance_to(segment[1]) < spacing:
				continue
			# Grid lines overshoot the ring into the stub band; the block extractor prunes the stubs.
			_add_road(result, "grid_%d_%d" % [family, k], segment[0], segment[1], FoundationRoadEdge.CLASS_LOCAL)


static func clip_line(origin: Vector2, direction: Vector2, rect: Rect2) -> PackedVector2Array:
	var t0 := -INF
	var t1 := INF
	for axis in range(2):
		var o: float = origin[axis]
		var d: float = direction[axis]
		var lo: float = rect.position[axis]
		var hi: float = rect.end[axis]
		if absf(d) < 0.000000001:
			if o < lo or o > hi:
				return PackedVector2Array()
			continue
		var a := (lo - o) / d
		var b := (hi - o) / d
		t0 = maxf(t0, minf(a, b))
		t1 = minf(t1, maxf(a, b))
	if t1 - t0 <= 0.0:
		return PackedVector2Array()
	return PackedVector2Array([origin + direction * t0, origin + direction * t1])


static func _add_road(result: AreaResult, key: String, a: Vector2, b: Vector2, road_class: StringName) -> void:
	var world := result.world
	var edge_id := FoundationSpatialId.make(world.metadata.seed, world.metadata.generator_version, world.metadata.content_pack_version, FoundationRoadEdge.ENTITY_TYPE, &"", "w2c_" + key)
	var logical_id := FoundationSpatialId.make(world.metadata.seed, world.metadata.generator_version, world.metadata.content_pack_version, &"logical_road", &"", "w2c_" + key)
	var points := PackedVector3Array([
		Vector3(a.x, terrain_height(result, a), a.y),
		Vector3(b.x, terrain_height(result, b), b.y),
	])
	var edge := FoundationRoadEdge.new(edge_id, &"", &"", points, road_class)
	edge.logical_road_id = logical_id
	edge.source_pass = &"world_to_chair"
	world.register_record(edge)
	var edge_ids: Array[StringName] = [edge_id]
	var logical := FoundationLogicalRoad.new(logical_id, edge_ids, road_class, edge.world_bounds)
	logical.source_pass = &"world_to_chair"
	world.register_record(logical)


static func _paint_roads(result: AreaResult) -> void:
	var data := result.terrain
	var edges := result.world.get_road_edges()
	for y in range(data.grid_cells.y):
		for x in range(data.grid_cells.x):
			var cell := Vector2i(x, y)
			var center := result.terrain_origin + (Vector2(cell) + Vector2(0.5, 0.5)) * data.cell_size
			for edge in edges:
				var a := Vector2(edge.route_points[0].x, edge.route_points[0].z)
				var b := Vector2(edge.route_points[edge.route_points.size() - 1].x, edge.route_points[edge.route_points.size() - 1].z)
				if Geometry2D.get_closest_point_to_segment(center, a, b).distance_to(center) <= 5.0:
					data.set_cell_surface(cell, FoundationTerrainSurface.Type.ASPHALT, false)
					break


static func road_polygons(result: AreaResult, half_width := ROAD_HALF_WIDTH) -> Array[PackedVector2Array]:
	var polygons: Array[PackedVector2Array] = []
	for strip in road_strips(result, half_width):
		polygons.append(strip["polygon"])
	return polygons


static func road_strips(result: AreaResult, half_width := ROAD_HALF_WIDTH) -> Array[Dictionary]:
	var strips: Array[Dictionary] = []
	for edge in result.world.get_road_edges():
		for index in range(edge.route_points.size() - 1):
			var start := edge.route_points[index]
			var finish := edge.route_points[index + 1]
			var a := Vector2(start.x, start.z)
			var b := Vector2(finish.x, finish.z)
			if a.distance_squared_to(b) < 0.0001:
				continue
			var along := (b - a).normalized()
			var side := Vector2(-along.y, along.x) * half_width
			a -= along * half_width
			b += along * half_width
			strips.append({"id": edge.stable_id, "polygon": PackedVector2Array([a - side, b - side, b + side, a + side])})
	return strips


static func overlaps_road(polygon: PackedVector2Array, corridors: Array[PackedVector2Array]) -> bool:
	if polygon.size() < 3:
		return false
	var bounds := FoundationBlockRecord._bounds_for_boundary(polygon)
	for road in corridors:
		if not bounds.intersects(FoundationBlockRecord._bounds_for_boundary(road)):
			continue
		for overlap in Geometry2D.intersect_polygons(polygon, road):
			if absf(FoundationBlockRecord._signed_area(overlap)) > 0.005:
				return true
	return false


## Preserve Phase 3's centerline topology; resolve the actual buildable plot before massing.
static func _reserve_parcel_right_of_way(result: AreaResult) -> void:
	var corridors := road_polygons(result, ROAD_HALF_WIDTH + ROAD_VERGE)
	for parcel in result.world.get_parcels():
		if not overlaps_road(parcel.boundary, corridors):
			continue
		var old_boundary := parcel.boundary
		var boundary := old_boundary
		var bounds := parcel.world_bounds
		for road in corridors:
			if not bounds.intersects(FoundationBlockRecord._bounds_for_boundary(road)):
				continue
			var parts := Geometry2D.clip_polygons(boundary, road)
			var largest := PackedVector2Array()
			var largest_area := 0.0
			for part in parts:
				var area := FoundationBlockRecord._signed_area(part)
				if area > largest_area:
					largest_area = area
					largest = part
			boundary = largest
			if boundary.is_empty():
				break
		result.world.unregister_record(parcel.stable_id)
		if boundary.size() < 3 or overlaps_road(boundary, corridors):
			continue
		var mapped: Array[FoundationParcelFrontageReference] = []
		for source in parcel.frontage_references:
			var index := _parallel_frontage_segment(old_boundary, boundary, source.parcel_boundary_segment_index)
			if index < 0:
				continue
			var reference := FoundationParcelFrontageReference.from_dict(source.to_dict())
			reference.parcel_boundary_segment_index = index
			reference.frontage_length = minf(source.frontage_length, boundary[index].distance_to(boundary[(index + 1) % boundary.size()]))
			mapped.append(reference)
		parcel.set_boundary(boundary)
		parcel.set_frontage_references(mapped)
		parcel.primary_frontage_index = -1
		for i in range(mapped.size()):
			if mapped[i].frontage_classification == FoundationParcelFrontageReference.CLASS_PRIMARY:
				parcel.primary_frontage_index = i
				break
		if parcel.primary_frontage_index < 0:
			if mapped.is_empty():
				parcel.buildable = false
				parcel.access_state = FoundationParcelRecord.ACCESS_REQUIRED
			else:
				parcel.primary_frontage_index = 0
				mapped[0].frontage_classification = FoundationParcelFrontageReference.CLASS_PRIMARY
		result.world.register_record(parcel)


static func _parallel_frontage_segment(old_boundary: PackedVector2Array, boundary: PackedVector2Array, old_index: int) -> int:
	if old_index < 0 or old_index >= old_boundary.size():
		return -1
	var a := old_boundary[old_index]
	var b := old_boundary[(old_index + 1) % old_boundary.size()]
	var direction := (b - a).normalized()
	var length := a.distance_to(b)
	var best := -1
	var score := -INF
	for index in range(boundary.size()):
		var p := boundary[index]
		var q := boundary[(index + 1) % boundary.size()]
		if direction.dot((q - p).normalized()) < 0.999:
			continue
		var t0 := (p - a).dot(direction)
		var t1 := (q - a).dot(direction)
		var overlap := minf(length, t1) - maxf(0.0, t0)
		var distance := absf(direction.cross(p - a))
		if overlap <= 0.1 or distance > ROAD_HALF_WIDTH + ROAD_VERGE + 0.1:
			continue
		var value := overlap - distance
		if value > score:
			score = value
			best = index
	return best


static func validate_road_clearance(result: AreaResult) -> PackedStringArray:
	var errors := PackedStringArray()
	var pavement := road_polygons(result)
	for parcel in result.world.get_parcels():
		if overlaps_road(parcel.boundary, pavement):
			errors.append("Parcel %s overlaps pavement." % parcel.stable_id)
	if not result.ramp.is_empty() and overlaps_road(ramp_footprint(result.ramp), pavement):
		errors.append("Chair building ramp overlaps pavement.")
	return errors


static func ramp_footprint(ramp: Dictionary, apron := 0.0) -> PackedVector2Array:
	var top: Vector3 = ramp["top"]
	var bottom: Vector3 = ramp["bottom"]
	var a := Vector2(top.x, top.z)
	var b := Vector2(bottom.x, bottom.z)
	var normal := (b - a).normalized()
	var half := float(ramp["width"]) * 0.5
	var side := Vector2(-normal.y, normal.x) * half
	b += normal * apron
	return PackedVector2Array([a - side, b - side, b + side, a + side])



# --- Buildings sit on the highest terrain under their footprint (plinth fills the gap below).

static func _settle_buildings(result: AreaResult) -> void:
	for building in result.world.get_buildings():
		building.base_elevation = ground_elevation_for_building(result, building)


static func ground_elevation_for_building(result: AreaResult, building: FoundationBuildingRecord) -> float:
	var top := terrain_height(result, building.centroid)
	for point in building.footprint:
		top = maxf(top, terrain_height(result, point))
	return top + 0.2


# --- Interior + chair for exactly one selected building.

static func _select_and_furnish(result: AreaResult) -> void:
	var buildings := result.world.get_buildings()
	var center := result.rect.get_center()
	buildings.sort_custom(func(a: FoundationBuildingRecord, b: FoundationBuildingRecord) -> bool:
		if result.world.metadata.generator_version >= 2:
			var a_rotated := absf(angle_difference(deg_to_rad(a.orientation_degrees), snappedf(deg_to_rad(a.orientation_degrees), PI * 0.5))) > 0.02
			var b_rotated := absf(angle_difference(deg_to_rad(b.orientation_degrees), snappedf(deg_to_rad(b.orientation_degrees), PI * 0.5))) > 0.02
			if a_rotated != b_rotated:
				return a_rotated
		var da := a.centroid.distance_squared_to(center)
		var db := b.centroid.distance_squared_to(center)
		if absf(da - db) > 0.0001:
			return da < db
		return String(a.stable_id) < String(b.stable_id)
	)
	var preferred := StringName(String(result.inputs.get("selected_building_id", "")))
	if not String(preferred).is_empty():
		for index in range(buildings.size()):
			if buildings[index].stable_id == preferred:
				var chosen := buildings[index]
				buildings.remove_at(index)
				buildings.insert(0, chosen)
				break
	var profile := FoundationInteriorGenerationProfile.new()
	for index in range(mini(buildings.size(), MAX_INTERIOR_CANDIDATES)):
		var building := buildings[index]
		var request := FoundationInteriorGenerationRequest.new()
		request.building_ids.append(building.stable_id)
		request.floor_indices_by_building = {String(building.stable_id): [0]}
		var generated := FoundationInteriorGenerator.generate(result.world, request, profile)
		var interior := result.world.get_interior_for_building(building.stable_id)
		if generated.success and interior != null and not interior.floors.is_empty() and _place_chair(result, building, interior):
			if result.world.metadata.generator_version < 2:
				return
			_compute_ramp(result)
			if terrain_safe_entry(result, building):
				return
			result.ramp.clear()
			result.furniture.clear()
			result.selected_building_id = &""
			result.selected_room_id = &""
		var ids: Array[StringName] = [building.stable_id]
		FoundationInteriorGenerator.clear_generated(result.world, ids)
	result.diagnostics.append("No candidate building produced a furnished room with a clear entrance.")


static func room_transform(origin: Vector2, elevation: float, orientation_degrees: float) -> Transform3D:
	# Building tangent is Vector2.from_angle(orientation) in (x, z); a Y rotation of -angle maps local +X onto it.
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(orientation_degrees)), Vector3(origin.x, elevation, origin.y))


## Independent closed-form check of room_transform() * local, used by validation.
static func expected_world_position(origin: Vector2, elevation: float, orientation_degrees: float, local: Vector3) -> Vector3:
	var a := deg_to_rad(orientation_degrees)
	return Vector3(
		origin.x + local.x * cos(a) - local.z * sin(a),
		elevation + local.y,
		origin.y + local.x * sin(a) + local.z * cos(a)
	)


static func to_local_2d(points: PackedVector2Array, frame: Transform3D) -> PackedVector2Array:
	var inverse := frame.affine_inverse()
	var local := PackedVector2Array()
	for point in points:
		var p := inverse * Vector3(point.x, frame.origin.y, point.y)
		local.append(Vector2(p.x, p.z))
	return local


static func box_corners_2d(frame: Transform3D, size: Vector3, margin := 0.0) -> PackedVector2Array:
	var hx := size.x * 0.5 + margin
	var hz := size.z * 0.5 + margin
	var corners := PackedVector2Array()
	for corner in [Vector3(-hx, 0.0, -hz), Vector3(hx, 0.0, -hz), Vector3(hx, 0.0, hz), Vector3(-hx, 0.0, hz)]:
		var p: Vector3 = frame * corner
		corners.append(Vector2(p.x, p.z))
	return corners


static func _place_chair(result: AreaResult, building: FoundationBuildingRecord, interior: FoundationInteriorRecord) -> bool:
	var floor := interior.floors[0]
	var rooms := floor.rooms.duplicate()
	rooms.sort_custom(func(a: FoundationInteriorRoom, b: FoundationInteriorRoom) -> bool:
		if absf(a.area - b.area) > 0.0001:
			return a.area > b.area
		return String(a.room_id) < String(b.room_id)
	)
	var chair_basis := Basis(Vector3.UP, deg_to_rad(CHAIR_YAW_DEGREES))
	var offsets: Array[Vector2] = [
		Vector2.ZERO, Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0),
		Vector2(1.5, 1.5), Vector2(-1.5, -1.5), Vector2(1.5, -1.5), Vector2(-1.5, 1.5),
	]
	for room: FoundationInteriorRoom in rooms:
		if room.room_kind != FoundationInteriorRoom.KIND_STANDARD:
			continue
		var frame := room_transform(room.label_point, floor.elevation, building.orientation_degrees)
		var local_polygon := to_local_2d(room.boundary, frame)
		for offset in offsets:
			var local := Transform3D(chair_basis, Vector3(offset.x, 0.0, offset.y))
			# ponytail: corner-in-polygon only; fine for the clipped-rectangle rooms Phase 12 emits.
			if not _all_inside(box_corners_2d(local, CHAIR_SIZE, CHAIR_MARGIN), local_polygon):
				continue
			var chair = FurnitureRecord.new()
			chair.stable_id = FoundationSpatialId.make(result.world.metadata.seed, result.world.metadata.generator_version, result.world.metadata.content_pack_version, &"furniture", room.room_id, "chair_0")
			chair.kind = &"chair"
			chair.parent_room_id = room.room_id
			chair.parent_building_id = building.stable_id
			chair.floor_index = floor.floor_index
			chair.local_transform = local
			chair.size = CHAIR_SIZE
			chair.asset_ref = CHAIR_ASSET
			chair.owning_chunk = result.world.coordinate_system.world_to_chunk((frame * local).origin)
			result.furniture.append(chair)
			result.selected_building_id = building.stable_id
			result.selected_room_id = room.room_id
			result.selected_floor_index = floor.floor_index
			result.room_transform = frame
			return true
	return false


static func _all_inside(points: PackedVector2Array, polygon: PackedVector2Array) -> bool:
	for point in points:
		if not Geometry2D.is_point_in_polygon(point, polygon):
			return false
	return true


static func point_in_or_on(point: Vector2, polygon: PackedVector2Array, epsilon := CONTAINMENT_EPSILON) -> bool:
	if Geometry2D.is_point_in_polygon(point, polygon):
		return true
	for index in range(polygon.size()):
		var a := polygon[index]
		var b := polygon[(index + 1) % polygon.size()]
		if Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point) <= epsilon:
			return true
	return false


static func get_selected_building(result: AreaResult) -> FoundationBuildingRecord:
	return result.world.get_record(result.selected_building_id) as FoundationBuildingRecord


static func get_selected_floor(result: AreaResult) -> FoundationInteriorFloor:
	var interior := result.world.get_interior_for_building(result.selected_building_id)
	if interior == null:
		return null
	for floor in interior.floors:
		if floor.floor_index == result.selected_floor_index:
			return floor
	return null


static func furniture_world_transform(result: AreaResult, chair) -> Transform3D:
	return result.room_transform * chair.local_transform


# --- Ramp from the exterior entrance down/up to the outside terrain. Plain planar slab; no bevels exist.

static func _compute_ramp(result: AreaResult) -> void:
	result.ramp = entry_ramp_for(result, get_selected_building(result), get_selected_floor(result))


static func entry_ramp_for(result: AreaResult, building: FoundationBuildingRecord, floor: FoundationInteriorFloor) -> Dictionary:
	if building == null or floor == null:
		return {}
	var start := building.footprint[0]
	var finish := building.footprint[1 % building.footprint.size()]
	var width := 1.6
	for portal in floor.portals:
		if portal.portal_kind == FoundationInteriorPortal.KIND_EXTERIOR:
			start = portal.start
			finish = portal.end
			width = maxf(portal.width, 1.2)
			break
	var middle := (start + finish) * 0.5
	var along := (finish - start).normalized()
	var outward := Vector2(-along.y, along.x)
	if (middle + outward).distance_to(building.centroid) < (middle - outward).distance_to(building.centroid):
		outward = -outward
	var minimum := 2.0 if result.world.metadata.generator_version >= 2 else RAMP_MIN_LENGTH
	var length := minimum
	var ground := terrain_height(result, middle + outward * length)
	for _iteration in range(3):
		length = maxf(minimum, absf(floor.elevation - ground) / tan(deg_to_rad(RAMP_TARGET_SLOPE_DEGREES)))
		ground = terrain_height(result, middle + outward * length)
	var bottom := middle + outward * length
	return {
		"top": Vector3(middle.x, floor.elevation, middle.y),
		"bottom": Vector3(bottom.x, ground, bottom.y),
		"door_start": start,
		"door_end": finish,
		"width": width + 0.4,
		"thickness": 0.3,
		"slope_degrees": rad_to_deg(atan2(absf(floor.elevation - ground), length)),
		"beveled": false,
	}


static func terrain_safe_entry(result: AreaResult, building: FoundationBuildingRecord) -> bool:
	return entry_safe_for(result, building, result.ramp)


static func entry_safe_for(result: AreaResult, building: FoundationBuildingRecord, ramp: Dictionary) -> bool:
	if building == null or ramp.is_empty() or float(ramp["slope_degrees"]) > 28.0:
		return false
	var route := ramp_footprint(ramp, 1.5)
	for point in route:
		if not result.rect.has_point(point):
			return false
	if overlaps_road(route, road_polygons(result, ROAD_HALF_WIDTH + 0.30)):
		return false
	var bounds := FoundationBlockRecord._bounds_for_boundary(route)
	for other in result.world.get_buildings():
		if other.stable_id == building.stable_id or not bounds.intersects(other.world_bounds):
			continue
		for overlap in Geometry2D.intersect_polygons(route, other.footprint):
			if absf(FoundationBlockRecord._signed_area(overlap)) > 0.005:
				return false
	return true


# --- Validation of the chair path: composed transform, containment chain, sane dimensions.

static func validate_chair_path(result: AreaResult) -> PackedStringArray:
	var errors := PackedStringArray()
	if result.furniture.is_empty():
		errors.append("No furniture was placed.")
		return errors
	var chair = result.furniture[0]
	var building := result.world.get_record(chair.parent_building_id) as FoundationBuildingRecord
	if building == null:
		errors.append("Chair parent building is missing.")
		return errors
	var parcel := result.world.get_record(building.parent_id) as FoundationParcelRecord
	var floor := get_selected_floor(result)
	var room: FoundationInteriorRoom = null
	if floor != null:
		room = floor.get_room(chair.parent_room_id)
	if parcel == null or floor == null or room == null:
		errors.append("Chair ancestry (parcel/floor/room) is incomplete.")
		return errors
	var frame := room_transform(room.label_point, floor.elevation, building.orientation_degrees)
	if not frame.is_equal_approx(result.room_transform):
		errors.append("Stored room transform differs from the recomputed room frame.")
	var world_transform: Transform3D = frame * chair.local_transform
	var expected := expected_world_position(room.label_point, floor.elevation, building.orientation_degrees, chair.local_transform.origin)
	if world_transform.origin.distance_to(expected) > 0.001:
		errors.append("Composed chair world position %s != closed-form %s." % [world_transform.origin, expected])
	if not world_transform.basis.y.is_equal_approx(Vector3.UP):
		errors.append("Chair is not upright in world space.")
	var expected_yaw := wrapf(-deg_to_rad(building.orientation_degrees) + deg_to_rad(CHAIR_YAW_DEGREES), -PI, PI)
	var actual_yaw := wrapf(world_transform.basis.get_euler().y, -PI, PI)
	if absf(angle_difference(expected_yaw, actual_yaw)) > 0.001:
		errors.append("Chair world yaw %f != parent yaw + local yaw %f." % [actual_yaw, expected_yaw])
	if absf(world_transform.origin.y - floor.elevation) > 0.001:
		errors.append("Chair does not rest on its floor elevation.")
	for corner in box_corners_2d(world_transform, chair.size):
		if not Geometry2D.is_point_in_polygon(corner, room.boundary):
			errors.append("Chair corner %s lies outside its room." % corner)
	for point in room.boundary:
		if not point_in_or_on(point, building.footprint):
			errors.append("Room vertex %s lies outside the building footprint." % point)
	for point in building.footprint:
		if not point_in_or_on(point, parcel.boundary):
			errors.append("Footprint vertex %s lies outside the parcel." % point)
	var size: Vector3 = chair.size
	if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0 or size.x > 3.0 or size.y > 3.0 or size.z > 3.0:
		errors.append("Chair size %s is not sane." % size)
	if room.area < 1.0 or building.footprint_area < room.area or parcel.area < building.footprint_area:
		errors.append("Room/footprint/parcel areas are not sane.")
	if floor.clear_height < 1.8 or floor.clear_height > 10.0 or building.floor_height < 2.0 or building.floor_height > 10.0:
		errors.append("Floor heights are not sane.")
	if chair.owning_chunk != result.world.coordinate_system.world_to_chunk(world_transform.origin):
		errors.append("Chair owning chunk does not match its world position.")
	return errors


# --- Element index (outliner source) and deterministic serialization.

static func rebuild_elements(result: AreaResult) -> void:
	var world := result.world
	var coordinates := world.coordinate_system
	var elements: Array[Dictionary] = []
	elements.append(_element(&"area", &"area", &"", coordinates.world_bounds_to_chunks(result.rect), "Area %s" % BIOME_ID, result))
	for district in _sorted(world.get_districts()):
		elements.append(_element(district.stable_id, &"district", &"area", district.owning_chunks, String(district.character_key), result))
	for block in _sorted(world.get_blocks()):
		var block_district := world.get_district_for_block(block.stable_id)
		var block_parent: StringName = &"area"
		if block_district != null:
			block_parent = block_district.stable_id
		elements.append(_element(block.stable_id, &"block", block_parent, block.owning_chunks, "block", result))
	for parcel in _sorted(world.get_parcels()):
		elements.append(_element(parcel.stable_id, &"parcel", parcel.parent_id, parcel.owning_chunks, String(parcel.parcel_kind), result))
	for building_record in _sorted(world.get_buildings()):
		elements.append(_element(building_record.stable_id, &"building", building_record.parent_id, building_record.owning_chunks, "%d floors" % building_record.floor_count, result))
	var selected := get_selected_building(result)
	var selected_floor := get_selected_floor(result)
	if selected != null and selected_floor != null:
		var floor_id := floor_element_id(result)
		elements.append(_element(floor_id, &"floor", selected.stable_id, selected.owning_chunks, "floor %d @ %.1f m" % [selected_floor.floor_index, selected_floor.elevation], result))
		for room in selected_floor.rooms:
			var bounds := FoundationBlockRecord._bounds_for_boundary(room.boundary)
			elements.append(_element(room.room_id, &"room", floor_id, coordinates.world_bounds_to_chunks(bounds), "%s %.1f m2" % [room.room_kind, room.area], result))
		for chair in result.furniture:
			var chunks: Array[Vector2i] = [chair.owning_chunk]
			elements.append(_element(chair.stable_id, &"furniture", chair.parent_room_id, chunks, String(chair.kind), result))
	result.elements = elements
	for chunk: FoundationChunkData in world.chunks.values():
		if result.custom_data.has(String(chunk.stable_id)):
			chunk.metadata["custom_data"] = result.custom_data[String(chunk.stable_id)].duplicate(true)
		else:
			chunk.metadata.erase("custom_data")


static func floor_element_id(result: AreaResult) -> StringName:
	return StringName("%s_floor_%d" % [result.selected_building_id, result.selected_floor_index])


static func _element(id: StringName, kind: StringName, parent: StringName, chunks: Array[Vector2i], label: String, result: AreaResult) -> Dictionary:
	var chunk_list: Array = []
	for chunk in chunks:
		chunk_list.append([chunk.x, chunk.y])
	return {
		"id": String(id),
		"kind": String(kind),
		"parent": String(parent),
		"chunks": chunk_list,
		"label": label,
		"custom_data": result.custom_data.get(String(id), {}).duplicate(true),
	}


static func _sorted(records: Array) -> Array:
	var copy := records.duplicate()
	copy.sort_custom(func(a, b) -> bool: return String(a.stable_id) < String(b.stable_id))
	return copy


static func _sorted_dicts(records: Array) -> Array:
	var out: Array = []
	for record in _sorted(records):
		out.append(record.to_dict())
	return out


static func set_custom_data(custom_data: Dictionary, target_id: String, key: String, version: int, value: Variant) -> void:
	assert(key.contains(":"), "Custom data keys are namespaced as 'namespace:key'.")
	if not custom_data.has(target_id):
		custom_data[target_id] = {}
	custom_data[target_id][key] = {"version": version, "value": value}


## Canonical text of everything generated (excluding override bookkeeping records).
static func serialize(result: AreaResult) -> String:
	var world := result.world
	var furniture: Array = []
	for chair in result.furniture:
		furniture.append(chair.to_dict())
	var ramp: Dictionary = {}
	for key in result.ramp:
		ramp[key] = var_to_str(result.ramp[key])
	var data := {
		"inputs": result.inputs,
		"rect": var_to_str(result.rect),
		"biome": BIOME_ID,
		"terrain_heights_sha256": str(result.terrain.vertex_heights).sha256_text(),
		"terrain_surfaces_sha256": str(result.terrain.cell_surfaces).sha256_text(),
		"terrain_diagonals_sha256": str(result.terrain.cell_diagonals).sha256_text(),
		"road_edges": _sorted_dicts(world.get_road_edges()),
		"blocks": _sorted_dicts(world.get_blocks()),
		"parcels": _sorted_dicts(world.get_parcels()),
		"buildings": _sorted_dicts(world.get_buildings()),
		"facades": _sorted_dicts(world.get_facades()),
		"districts": _sorted_dicts(world.get_districts()),
		"interiors": _sorted_dicts(world.get_interiors()),
		"selected_building_id": String(result.selected_building_id),
		"selected_room_id": String(result.selected_room_id),
		"room_transform": var_to_str(result.room_transform),
		"furniture": furniture,
		"ramp": ramp,
		"elements": result.elements,
		"custom_data": encode_custom_data(result.custom_data),
	}
	return FoundationSpatialRecordCodec.canonical_json(data)


## JSON-safe typed encoding: values go through var_to_str so int/float/Vector3/etc. survive JSON.
static func encode_custom_data(custom_data: Dictionary) -> Dictionary:
	var encoded: Dictionary = {}
	for target_id in custom_data:
		var entries: Dictionary = {}
		for key in custom_data[target_id]:
			var entry: Dictionary = custom_data[target_id][key]
			entries[String(key)] = {"version": int(entry.get("version", 1)), "value_text": var_to_str(entry.get("value"))}
		encoded[String(target_id)] = entries
	return encoded


static func decode_custom_data(encoded: Dictionary) -> Dictionary:
	var custom_data: Dictionary = {}
	var target_ids := encoded.keys()
	target_ids.sort()
	for target_id in target_ids:
		var entries: Dictionary = encoded[target_id]
		var keys := entries.keys()
		keys.sort()
		for key in keys:
			var entry: Dictionary = entries[key]
			set_custom_data(custom_data, String(target_id), String(key), int(entry.get("version", 1)), str_to_var(String(entry.get("value_text", "null"))))
	return custom_data
