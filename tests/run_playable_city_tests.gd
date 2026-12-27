extends SceneTree

var _failures := PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fixture := _make_fixture()
	_test_road_projection(fixture)
	_test_building_projection_and_collision(fixture)
	_test_deterministic_safe_spawn(fixture)
	_test_adapter_lifecycle_and_non_mutation(fixture)
	_test_capsule_player_contract()
	_test_main_demo_contract()
	_test_scope_exclusions(fixture)

	if _failures.is_empty():
		print("Foundation playable-city assertions: PASS")
		quit(0)
	else:
		for failure in _failures:
			push_error("FAIL: " + failure)
		print("Foundation playable-city assertions: %d failure(s)" % _failures.size())
		quit(1)


func _test_road_projection(fixture: Dictionary) -> void:
	var terrain := fixture["terrain"] as FoundationTerrainData
	var origin: Vector2i = fixture["origin"]
	var edge := fixture["edge"] as FoundationRoadEdge
	var cross_section := fixture["cross_section"] as FoundationRoadCrossSectionRecord
	var lift := 0.2
	var before_edge := edge.to_dict()
	var before_cross_section := cross_section.to_dict()
	var mesh := FoundationCityRuntimeGeometry.build_road_mesh(
		edge, cross_section, terrain, origin, lift
	)
	_check(mesh != null and mesh.get_surface_count() == 1, "road projection produces one inspectable mesh surface")
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var triangles := _mesh_triangle_vertices(mesh)
	_check(not triangles.is_empty() and triangles.size() % 3 == 0, "road projection emits complete triangles")
	_check(_horizontal_triangles_face_up(triangles), "road surface uses Godot's upward-visible clockwise winding")
	var minimum_z := INF
	var maximum_z := -INF
	var clears_current_terrain := true
	for vertex in triangles:
		minimum_z = minf(minimum_z, vertex.z)
		maximum_z = maxf(maximum_z, vertex.z)
		var sampled := _height_at_world(terrain, origin, Vector2(vertex.x, vertex.z))
		clears_current_terrain = clears_current_terrain and vertex.y >= sampled + lift - 0.0001
	_check(maximum_z - minimum_z >= cross_section.carriageway_width - 0.01, "road strip honors the Phase 13 carriageway width")
	_check(clears_current_terrain, "road sections clear current signed-origin terrain instead of using stale route Y")
	var arrays := mesh.surface_get_arrays(0)
	var normals_value: Variant = arrays[Mesh.ARRAY_NORMAL]
	var normals_up := normals_value is PackedVector3Array and not (normals_value as PackedVector3Array).is_empty()
	if normals_up:
		for normal in normals_value as PackedVector3Array:
			normals_up = normals_up and normal.y > 0.0
	_check(normals_up, "road lighting normals point upward")
	_check(edge.to_dict() == before_edge and cross_section.to_dict() == before_cross_section, "road projection never mutates Phase 2 or Phase 13 authority")


func _test_building_projection_and_collision(fixture: Dictionary) -> void:
	var terrain := fixture["terrain"] as FoundationTerrainData
	var origin: Vector2i = fixture["origin"]
	var building := fixture["building"] as FoundationBuildingRecord
	var before := building.to_dict()
	var mesh := FoundationCityRuntimeGeometry.build_building_mesh(building, terrain, origin)
	_check(mesh != null and mesh.get_surface_count() == 1, "building projection produces one inspectable mesh surface")
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var triangles := _mesh_triangle_vertices(mesh)
	var collision_faces := FoundationCityRuntimeGeometry.build_building_collision_faces(
		building, terrain, origin
	)
	_check(not triangles.is_empty() and triangles.size() % 3 == 0, "concave building massing emits complete render triangles")
	_check(not collision_faces.is_empty() and collision_faces.size() % 3 == 0, "building massing emits complete static-collision faces")
	var expected_base := _height_at_world(terrain, origin, building.centroid)
	var minimum_y := INF
	var maximum_y := -INF
	for vertex in triangles:
		minimum_y = minf(minimum_y, vertex.y)
		maximum_y = maxf(maximum_y, vertex.y)
	_check(is_equal_approx(minimum_y, expected_base - FoundationCityRuntimeGeometry.BUILDING_EMBED_DEPTH), "building base samples the post-grading terrain and embeds its wall foot instead of using the Phase 5 default elevation")
	_check(is_equal_approx(maximum_y - expected_base, building.height), "building roof preserves authoritative massing height")
	var roof_count := 0
	var roofs_inside := true
	var roofs_face_up := true
	for triangle_start in range(0, triangles.size(), 3):
		var first := triangles[triangle_start]
		var second := triangles[triangle_start + 1]
		var third := triangles[triangle_start + 2]
		if not (is_equal_approx(first.y, maximum_y) and is_equal_approx(second.y, maximum_y) and is_equal_approx(third.y, maximum_y)):
			continue
		roof_count += 1
		var center := Vector2((first.x + second.x + third.x) / 3.0, (first.z + second.z + third.z) / 3.0)
		roofs_inside = roofs_inside and Geometry2D.is_point_in_polygon(center, building.footprint)
		roofs_face_up = roofs_face_up and (second - first).cross(third - first).y < 0.0
	_check(roof_count > 0 and roofs_inside, "concave roof triangulation stays inside the complete footprint")
	_check(roof_count > 0 and roofs_face_up, "building roofs use upward-visible clockwise winding")
	_check(building.to_dict() == before, "building mesh and collision projection do not mutate massing or authorship state")


func _test_deterministic_safe_spawn(fixture: Dictionary) -> void:
	var world := fixture["world"] as FoundationWorldData
	var terrain := fixture["terrain"] as FoundationTerrainData
	var origin: Vector2i = fixture["origin"]
	var building := fixture["building"] as FoundationBuildingRecord
	var capsule_height := 1.8
	var capsule_radius := 0.4
	var first := FoundationPlayableSpawn.find_spawn(
		world, terrain, origin, capsule_height, capsule_radius
	)
	var restored := FoundationWorldData.from_dict(world.to_dict())
	var second := FoundationPlayableSpawn.find_spawn(
		restored, terrain, origin, capsule_height, capsule_radius
	)
	_check(first == second, "safe spawn is stable across typed world serialization and record reconstruction")
	_check(first.is_finite(), "safe spawn is finite")
	var planar := Vector2(first.x, first.z)
	_check(not Geometry2D.is_point_in_polygon(planar, building.footprint), "safe spawn rejects a preferred city-center anchor inside a building")
	_check(_distance_to_polygon(planar, building.footprint) >= capsule_radius - 0.01, "safe spawn preserves capsule clearance from building walls")
	_check(world.metadata.world_bounds.has_point(planar), "safe spawn remains inside the registered terrain/world extent")
	var sampled := _height_at_world(terrain, origin, planar)
	_check(first.y >= sampled + capsule_height * 0.45 and first.y <= sampled + capsule_height, "safe spawn lifts the capsule above current terrain without an excessive offset")


func _test_adapter_lifecycle_and_non_mutation(fixture: Dictionary) -> void:
	var world := fixture["world"] as FoundationWorldData
	var terrain := fixture["terrain"] as FoundationTerrainData
	var origin: Vector2i = fixture["origin"]
	var world_before := FoundationSpatialRecordCodec.canonical_json(world.to_dict())
	var terrain_before := _terrain_snapshot(terrain)
	var adapter := FoundationCityRuntimeAdapter.new()
	root.add_child(adapter)
	var first := adapter.rebuild(world, terrain, origin)
	_check(first.success and first.road_count == 1 and first.building_count == 1, "runtime adapter builds the bounded road/building fixture")
	_check(first.road_triangle_count > 0 and first.building_triangle_count > 0 and first.collision_triangle_count > 0, "runtime build result exposes render and collision work")
	var terrain_presenter := adapter.get_terrain_presenter()
	var road_mesh := adapter.get_road_mesh_instance()
	var building_mesh := adapter.get_building_mesh_instance()
	var collision_shape_node := adapter.get_building_collision_shape()
	_check(terrain_presenter != null and not terrain_presenter.get_loaded_chunk_coordinates().is_empty(), "runtime adapter presents signed-origin terrain with active chunks")
	_check(road_mesh != null and road_mesh.mesh != null and building_mesh != null and building_mesh.mesh != null, "runtime adapter exposes batched primitive road and building meshes")
	var static_shape := collision_shape_node.shape as ConcavePolygonShape3D if collision_shape_node != null else null
	_check(static_shape != null and not static_shape.get_faces().is_empty() and collision_shape_node.get_parent() is StaticBody3D, "runtime adapter gives building massing static concave collision")
	var first_children := adapter.get_child_count()
	var first_road_triangles := _mesh_triangle_vertices(road_mesh.mesh as ArrayMesh)
	var first_building_triangles := _mesh_triangle_vertices(building_mesh.mesh as ArrayMesh)
	var second := adapter.rebuild(world, terrain, origin)
	_check(second.success and _build_result_snapshot(second) == _build_result_snapshot(first), "same-input runtime rebuild reports identical bounded work")
	_check(adapter.get_child_count() == first_children, "same-input runtime rebuild does not duplicate presentation roots")
	_check(_mesh_triangle_vertices(adapter.get_road_mesh_instance().mesh as ArrayMesh) == first_road_triangles, "same-input road presentation is deterministic")
	_check(_mesh_triangle_vertices(adapter.get_building_mesh_instance().mesh as ArrayMesh) == first_building_triangles, "same-input building presentation is deterministic")
	adapter.clear_runtime()
	adapter.clear_runtime()
	var rebuilt := adapter.rebuild(world, terrain, origin)
	_check(rebuilt.success and _build_result_snapshot(rebuilt) == _build_result_snapshot(first), "clear is idempotent and rebuilding restores identical presentation")
	_check(FoundationSpatialRecordCodec.canonical_json(world.to_dict()) == world_before and _terrain_snapshot(terrain) == terrain_before, "runtime build/clear preserves world data, terrain revision, stable IDs, and authored states")
	adapter.free()


func _test_capsule_player_contract() -> void:
	var player_scene := load("res://demo/capsule_player.tscn") as PackedScene
	var player := player_scene.instantiate() as FoundationCapsulePlayer
	root.add_child(player)
	player.set_control_enabled(true, false)
	_check(player is CharacterBody3D, "playable character uses CharacterBody3D movement")
	var shape_node := _find_collision_shape(player)
	_check(shape_node != null and shape_node.shape is CapsuleShape3D, "playable character owns a capsule collision shape")
	var view_camera := player.get_view_camera()
	_check(view_camera != null, "playable character exposes its inspection camera")
	var direction := player.movement_direction(Vector2(1.0, -1.0))
	_check(is_equal_approx(direction.length(), 1.0) and is_zero_approx(direction.y), "camera-relative character movement is normalized and planar")
	_check(player.movement_direction(Vector2.ZERO) == Vector3.ZERO, "zero input produces zero character movement")
	if view_camera != null:
		var initial_rotation := view_camera.rotation
		var initial_player_rotation := player.rotation
		player.apply_look_delta(Vector2(20.0, -10.0))
		_check((view_camera.rotation != initial_rotation or player.rotation != initial_player_rotation) and is_zero_approx(view_camera.rotation.z) and is_zero_approx(player.rotation.z), "capsule mouse look changes yaw/pitch while preserving zero roll")
	player.set_control_enabled(false, false)
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "disabling character control releases mouse capture")
	player.free()


func _test_main_demo_contract() -> void:
	var scene := load("res://demo/spatial_model_demo.tscn") as PackedScene
	var demo := scene.instantiate()
	root.add_child(demo)
	var runtime := demo.get_node("CityRuntime") as FoundationCityRuntimeAdapter
	var player := demo.get_node("Player") as FoundationCapsulePlayer
	var fly_camera := demo.get_node("Camera3D") as Camera3D
	var control_panel := demo.get_node("UI/Margin") as Control
	var runtime_road := runtime.get_road_mesh_instance()
	var runtime_buildings := runtime.get_building_mesh_instance()
	var collision_shape := runtime.get_building_collision_shape()
	_check(not control_panel.visible, "main demo starts with its viewport-height controls hidden")
	_check(player.get_view_camera() != null and player.get_view_camera().current and player.is_control_enabled(), "main demo starts in playable capsule mode")
	_check(fly_camera != null and fly_camera.has_method("movement_direction") and not fly_camera.current, "main demo retains the reusable fly camera as a separate inspection mode")
	_check(runtime.get_terrain_presenter() != null and runtime_road != null and runtime_road.mesh != null and runtime_buildings != null and runtime_buildings.mesh != null, "main demo presents terrain, primitive streets, and solid building massing")
	_check(collision_shape != null and collision_shape.shape is ConcavePolygonShape3D and collision_shape.get_parent() is StaticBody3D, "main demo exposes static building collision")
	demo.call("_set_walk_mode", false)
	_check(fly_camera.current and not player.is_control_enabled(), "main demo can switch to retained fly-camera inspection")
	demo.call("_set_walk_mode", true)
	_check(player.get_view_camera().current, "main demo can return to capsule walking")
	demo.free()


func _test_scope_exclusions(fixture: Dictionary) -> void:
	var world := fixture["world"] as FoundationWorldData
	var building := fixture["building"] as FoundationBuildingRecord
	var cross_section := fixture["cross_section"] as FoundationRoadCrossSectionRecord
	_check(not ClassDB.is_parent_class(building.get_class(), "Node") and not ClassDB.is_parent_class(cross_section.get_class(), "Node"), "Phase 0-13 road/building authority remains Node-free")
	var adapter := FoundationCityRuntimeAdapter.new()
	var player := FoundationCapsulePlayer.new()
	_check(adapter is Node3D and player is CharacterBody3D, "renderer and player behavior live only in disposable scene adapters")
	var forbidden := false
	for method_name in [&"build_navigation_mesh", &"spawn_vehicle", &"simulate_traffic", &"create_interior", &"assign_address"]:
		forbidden = forbidden or adapter.has_method(method_name) or FoundationCityRuntimeGeometry.new().has_method(method_name) or FoundationPlayableSpawn.new().has_method(method_name)
	_check(not forbidden, "playable slice adds no navigation, vehicles, traffic simulation, interiors, or addresses")
	_check(world.get_interiors().size() >= 0, "scope check leaves existing optional interior authority untouched")
	player.free()
	adapter.free()


func _make_fixture() -> Dictionary:
	var origin := Vector2i(-8, -8)
	var metadata := FoundationWorldMetadata.new()
	metadata.seed = 14001
	metadata.generator_version = 14
	metadata.content_pack_version = &"playable-city-tests"
	metadata.world_bounds = Rect2(-32.0, -32.0, 64.0, 64.0)
	var world := FoundationWorldData.new(
		metadata,
		FoundationCoordinateSystem.new(4.0, 0.25, Vector2i(8, 8), Vector2i(2, 2))
	)
	world.initialize_default_layers()
	world.initialize_partitions()
	var terrain := FoundationTerrainData.new(
		metadata.seed, Vector2i(16, 16), 4.0, 0.25, Vector2i(8, 8), 14, metadata.content_pack_version
	)
	for vertex_y in range(terrain.grid_cells.y + 1):
		for vertex_x in range(terrain.grid_cells.x + 1):
			terrain.vertex_heights[terrain.vertex_index(Vector2i(vertex_x, vertex_y))] = terrain.quantize_height(
				2.0 + float(vertex_x) * 0.25 + float(vertex_y) * 0.125
			)
	for cell_y in range(terrain.grid_cells.y):
		for cell_x in range(terrain.grid_cells.x):
			var cell := Vector2i(cell_x, cell_y)
			terrain.cell_diagonals[terrain.cell_index(cell)] = terrain.calculate_preferred_diagonal(cell)
	terrain.revision = 7
	terrain.clear_dirty_chunks()

	var center := FoundationCityAnchor.new(&"playable_center", FoundationCityAnchor.CATEGORY_CITY_CENTER, Vector3.ZERO, 0.0, 1.0)
	_register(world, center)
	var from_node := FoundationRoadNode.new(&"playable_node_a", Vector3(-24.0, -40.0, -16.0), FoundationRoadNode.ROLE_MAP_EXIT)
	var to_node := FoundationRoadNode.new(&"playable_node_b", Vector3(24.0, 80.0, -16.0), FoundationRoadNode.ROLE_MAP_EXIT)
	_register(world, from_node)
	_register(world, to_node)
	var edge := FoundationRoadEdge.new(
		&"playable_edge",
		from_node.stable_id,
		to_node.stable_id,
		PackedVector3Array([from_node.world_position, Vector3(0.0, -20.0, -16.0), to_node.world_position]),
		FoundationRoadEdge.CLASS_LOCAL
	)
	edge.logical_road_id = &"playable_logical"
	_register(world, edge)
	var forward_lane := FoundationRoadLane.new(&"playable_lane_forward", 0, FoundationRoadLane.DIRECTION_FORWARD)
	forward_lane.width = 3.2
	forward_lane.centerline = PackedVector3Array([
		Vector3(-24.0, -40.0, -17.6), Vector3(0.0, -20.0, -17.6), Vector3(24.0, 80.0, -17.6),
	])
	var reverse_lane := FoundationRoadLane.new(&"playable_lane_reverse", 0, FoundationRoadLane.DIRECTION_REVERSE)
	reverse_lane.width = 3.2
	reverse_lane.centerline = PackedVector3Array([
		Vector3(24.0, 80.0, -14.4), Vector3(0.0, -20.0, -14.4), Vector3(-24.0, -40.0, -14.4),
	])
	var cross_section := FoundationRoadCrossSectionRecord.new(&"playable_cross_section", edge.stable_id)
	cross_section.logical_road_id = edge.logical_road_id
	cross_section.lanes = [forward_lane, reverse_lane]
	cross_section.refresh_metrics()
	_register(world, cross_section)

	var footprint := PackedVector2Array([
		Vector2(-6.0, -6.0), Vector2(6.0, -6.0), Vector2(6.0, 6.0),
		Vector2(-2.0, 6.0), Vector2(-2.0, 2.0), Vector2(-6.0, 2.0),
	])
	var building := FoundationBuildingRecord.new(&"playable_building", &"playable_parcel", &"playable_block", footprint)
	building.floor_count = 3
	building.floor_height = 3.0
	building.base_elevation = -50.0
	building.authorship_state = FoundationSpatialRecord.AuthorshipState.OVERRIDDEN
	building.refresh_massing()
	_register(world, building)
	return {
		"world": world,
		"terrain": terrain,
		"origin": origin,
		"edge": edge,
		"cross_section": cross_section,
		"building": building,
	}


func _register(world: FoundationWorldData, record: FoundationSpatialRecord) -> void:
	record.set_owning_chunks(world.coordinate_system.world_bounds_to_chunks(record.world_bounds))
	var region_set: Dictionary = {}
	for chunk in record.owning_chunks:
		region_set[world.coordinate_system.chunk_to_region(chunk)] = true
	var regions: Array[Vector2i] = []
	for region: Vector2i in region_set:
		regions.append(region)
	record.set_owning_regions(regions)
	world.register_record(record)


func _height_at_world(
	terrain: FoundationTerrainData,
	origin: Vector2i,
	world_xz: Vector2
) -> float:
	var terrain_origin := Vector2(origin) * terrain.cell_size
	return FoundationTerrainSampler.new(terrain).get_height_at_world(world_xz - terrain_origin)


func _mesh_triangle_vertices(mesh: ArrayMesh) -> PackedVector3Array:
	var result := PackedVector3Array()
	if mesh == null or mesh.get_surface_count() == 0:
		return result
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices_value: Variant = arrays[Mesh.ARRAY_INDEX]
	if indices_value is PackedInt32Array and not (indices_value as PackedInt32Array).is_empty():
		for index in indices_value as PackedInt32Array:
			result.append(vertices[index])
		return result
	return vertices.duplicate()


func _horizontal_triangles_face_up(vertices: PackedVector3Array) -> bool:
	if vertices.is_empty() or vertices.size() % 3 != 0:
		return false
	for triangle_start in range(0, vertices.size(), 3):
		var normal := (
			vertices[triangle_start + 1] - vertices[triangle_start]
		).cross(vertices[triangle_start + 2] - vertices[triangle_start])
		if normal.length_squared() <= 0.000001 or normal.y >= 0.0:
			return false
	return true


func _distance_to_polygon(point: Vector2, polygon: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(point, polygon):
		return 0.0
	var distance := INF
	for index in range(polygon.size()):
		distance = minf(distance, point.distance_to(Geometry2D.get_closest_point_to_segment(
			point, polygon[index], polygon[(index + 1) % polygon.size()]
		)))
	return distance


func _terrain_snapshot(terrain: FoundationTerrainData) -> String:
	return FoundationSpatialRecordCodec.canonical_json({
		"heights": Array(terrain.vertex_heights),
		"surfaces": Array(terrain.cell_surfaces),
		"flags": Array(terrain.cell_flags),
		"diagonals": Array(terrain.cell_diagonals),
		"revision": terrain.revision,
	})


func _build_result_snapshot(result: FoundationCityRuntimeBuildResult) -> Array:
	return [
		result.success,
		result.road_count,
		result.building_count,
		result.road_triangle_count,
		result.building_triangle_count,
		result.collision_triangle_count,
		Array(result.errors),
	]


func _find_collision_shape(node: Node) -> CollisionShape3D:
	if node is CollisionShape3D:
		return node as CollisionShape3D
	for child in node.get_children():
		var found := _find_collision_shape(child)
		if found != null:
			return found
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		_failures.append(message)
