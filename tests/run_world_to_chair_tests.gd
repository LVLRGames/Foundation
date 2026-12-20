extends SceneTree

## World-to-chair first playable assertions. Scripts are preloaded (no class_name) so this runs
## headless without a refreshed global class cache.

const ViewportPick = preload("res://addons/foundation/world_to_chair/viewport_pick.gd")
const ChairPin = preload("res://addons/foundation/world_to_chair/chair_pin.gd")
const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const WorldState = preload("res://addons/foundation/world_to_chair/world_state.gd")
const SceneBuilder = preload("res://addons/foundation/world_to_chair/area_scene_builder.gd")

const TEST_DIR := "user://world_to_chair_tests"

var _failures := PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var inputs := Gen.default_inputs(1337)
	var first := Gen.generate(inputs)
	_test_area_contents(first)
	_test_grid_resolution(first)
	_test_legacy_grid_restore(first)
	_test_determinism(first, inputs)
	_test_chunk_order_independence(inputs)
	_test_chair_path(first)
	_test_terrain_seams(first)
	_test_ramp_not_beveled(first)
	_test_world_state_round_trip(inputs)
	_test_export_round_trip(first)
	_test_pavement_and_outliner(first)
	await _test_pin_workflow()
	await _test_viewport_pick()
	if _failures.is_empty():
		print("Foundation World-to-Chair assertions: PASS")
		quit(0)
	else:
		for failure in _failures:
			push_error("FAIL: " + failure)
		print("Foundation World-to-Chair assertions: %d failure(s)" % _failures.size())
		quit(1)


func _test_viewport_pick() -> void:
	var demo := load("res://demo/world_to_chair_demo.tscn").instantiate() as Node3D
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.own_world_3d = true
	get_root().add_child(viewport)
	viewport.add_child(demo)
	await physics_frame
	await physics_frame
	var result: Gen.AreaResult = demo.get("result")
	var area := demo.get_node("WorldToChairArea") as Node3D
	var player: CharacterBody3D = demo.get_node("Player")
	var excluded := player.get_rid()
	var chair_world := Gen.furniture_world_transform(result, result.furniture[0]).origin
	var chair_id: StringName = result.furniture[0].stable_id
	var from := chair_world + Vector3.UP * 40.0
	_check(ViewportPick.pick(result, area, from, Vector3.DOWN, excluded, 100.0) == chair_id, "nearest chair mesh takes priority over room floor and terrain")
	var floor := Gen.get_selected_floor(result)
	var room_hit := false
	for room in floor.rooms:
		if room.room_id != result.selected_room_id:
			var point := Vector3(room.label_point.x, floor.elevation + 40.0, room.label_point.y)
			if ViewportPick.pick(result, area, point, Vector3.DOWN, excluded, 100.0) == room.room_id:
				room_hit = true
				break
	_check(room_hit, "furnished floor click maps to its room when not obscured")
	var mass := false
	for building in result.world.get_buildings():
		if building.stable_id == result.selected_building_id:
			continue
		var point := Vector3(building.label_point.x, building.base_elevation + building.height + 25.0, building.label_point.y)
		mass = ViewportPick.pick(result, area, point, Vector3.DOWN, excluded, 60.0) == building.stable_id
		break
	_check(mass, "batched building roof picks its stable building ID")
	var road := result.world.get_road_edges()[0]
	var road_point := road.route_points[0].lerp(road.route_points[1], 0.4)
	_check(ViewportPick.pick(result, area, road_point + Vector3.UP * 40.0, Vector3.DOWN, excluded, 100.0) == road.stable_id, "visible draped pavement triangles win over the terrain behind them")
	var lot_hit := false
	for parcel in result.world.get_parcels():
		for corner in parcel.boundary:
			var point := parcel.label_point.lerp(corner, 0.85)
			var above := Vector3(point.x, 50.0, point.y)
			if ViewportPick.pick(result, area, above, Vector3.DOWN, excluded, 100.0) == parcel.stable_id:
				lot_hit = true
				break
		if lot_hit:
			break
	_check(lot_hit, "an unobstructed parcel can be selected through its ground overlay")
	_check(ViewportPick.pick(result, area, from, Vector3.UP, excluded, 100.0) == &"", "rays pointing into empty sky return no record")

	var building_selected := Gen.get_selected_building(result)
	var ghost := SceneBuilder.build_pin_ghost(building_selected, result.ramp, true)
	demo.add_child(ghost)
	ghost.position.y = 8.0
	demo.call("_set_flying", true)
	var fly: Camera3D = demo.get_node("FlyCamera")
	var tree: Tree = demo.get("_tree")
	var rows: Dictionary = demo.get("_outliner_rows")
	var selected_before: TreeItem = rows["area"]
	selected_before.select(0)
	var chair_row: TreeItem = rows[String(chair_id)]
	var parent := chair_row.get_parent()
	while parent != null and parent != selected_before:
		parent.collapsed = true
		parent = parent.get_parent()
	var pixel := viewport.get_visible_rect().size * Vector2(0.83, 0.5)
	_aim_pick_pixel(fly, pixel, chair_world + Vector3.UP * 0.5)
	var pose := fly.global_transform
	var old_walker := player.global_transform

	_deliver_map_click(demo, pixel, false)
	_deliver_map_click(demo, Vector2(12.0, 12.0), true)
	for tick in range(3):
		await physics_frame
	_check(tree.get_selected() == selected_before, "single clicks and input within the controls panel do not map-pick")
	_deliver_map_click(demo, pixel, true)
	for tick in range(4):
		await physics_frame
	var expanded := true
	parent = chair_row.get_parent()
	while parent != null:
		expanded = expanded and not parent.collapsed
		parent = parent.get_parent()
	_check(tree.get_selected() == chair_row and expanded, "viewport double-click selects the chair, expands all parents, and ignores the raised preview ghost")
	_check(fly.current and fly.global_transform.is_equal_approx(pose) and player.global_transform.is_equal_approx(old_walker), "map selection keeps camera pose, current mode, and parked player")
	_aim_pick_pixel(fly, pixel, road_point)
	_deliver_map_click(demo, pixel, true)
	for tick in range(4):
		await physics_frame
	_check(tree.get_selected() == rows[String(road.stable_id)], "the picked road has its own navigable outliner row")
	fly.look_at(fly.position + Vector3(0.0, 1.0, -0.03))
	_deliver_map_click(demo, pixel, true)
	for tick in range(4):
		await physics_frame
	_check(tree.get_selected() == rows[String(road.stable_id)], "missed viewport double-click leaves selection unchanged")
	viewport.free()


func _aim_pick_pixel(camera: Camera3D, pixel: Vector2, target: Vector3) -> void:
	camera.global_position = target + Vector3.UP * 25.0
	camera.look_at(target, Vector3.FORWARD)
	var origin := camera.project_ray_origin(pixel)
	var heading := camera.project_ray_normal(pixel)
	var sample := origin + heading * ((target.y - origin.y) / heading.y)
	camera.global_position += target - sample


func _deliver_map_click(demo: Node3D, position: Vector2, double_click: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.double_click = double_click
	demo.call("_unhandled_input", event)



func _test_pin_workflow() -> void:
	var demo := load("res://demo/world_to_chair_demo.tscn").instantiate() as Node3D
	demo.set("export_scene_path", TEST_DIR + "/pinned_area.tscn")
	demo.set("export_state_path", TEST_DIR + "/pinned_area.json")
	get_root().add_child(demo)
	var baseline: Gen.AreaResult = demo.get("result")
	var first := Gen.get_selected_building(baseline)
	var id := first.stable_id
	var lot_id := first.parent_id
	var chair_id: StringName = baseline.furniture[0].stable_id
	var room_id := baseline.selected_room_id
	var original_chair: Vector3 = Gen.furniture_world_transform(baseline, baseline.furniture[0]).origin
	var original_ramp: Vector3 = baseline.ramp["top"]
	var old_center := first.centroid

	var far := ChairPin.move_and_pin(baseline, id, Vector2(700.0, 700.0))
	var street := ChairPin.street_point(baseline, first, baseline.ramp)
	var to_road := ChairPin.move_and_pin(baseline, id, street - old_center)
	_check(not far.success and far.message.contains("parcel"), "pin rejects movement outside the original parcel")
	_check(not to_road.success and to_road.message.contains("road"), "pin rejects movement onto street pavement")
	_check(Gen.get_selected_building(baseline).centroid == old_center and baseline.world.get_overrides().is_empty(), "rejected moves leave geometry and authoring history unchanged")

	var tree: Tree = demo.get("_tree")
	var row := tree.get_root().get_first_child()
	while row != null and StringName((row.get_metadata(0) as Dictionary)["id"]) != id:
		row = row.get_next_in_tree()
	_check(row != null, "the furnished building has a selectable outliner row")
	if row == null:
		demo.free()
		return
	row.select(0)
	tree.item_selected.emit()
	var button := demo.find_child("MoveAndPinButton", true, false) as Button
	var x := demo.find_child("PinOffsetX", true, false) as SpinBox
	_check(button != null and not button.disabled and x != null, "selecting that row enables the move-and-pin controls")
	if button == null or x == null:
		demo.free()
		return
	demo.call("_focus_selected")
	var fly: Camera3D = demo.get_node("FlyCamera")
	var walker: CharacterBody3D = demo.get_node("Player")
	var flight := fly.global_transform
	var stationary := walker.global_transform
	await _test_live_edit_controls(demo, x, baseline)
	button.pressed.emit()
	_check(fly.current and fly.global_transform.is_equal_approx(flight) and walker.global_transform.is_equal_approx(stationary), "Move & Pin preserves the active fly pose, mode and parked player")
	_check(get_root().gui_get_focus_owner() == null, "Move & Pin releases numeric editor focus")
	var forward := -fly.global_basis.z
	var from := fly.global_position
	_set_walk_key(true)
	for tick in range(6):
		await process_frame
	_set_walk_key(false)
	_check((fly.global_position - from).dot(forward) > 0.1, "real W input moves the fly camera after pinning")
	var edited: Gen.AreaResult = demo.get("result")
	var moved := Gen.get_selected_building(edited)
	var new_chair: Vector3 = Gen.furniture_world_transform(edited, edited.furniture[0]).origin
	var new_ramp: Vector3 = edited.ramp["top"]
	var shift := Vector2(0.5, 0.0)
	var edited_ok := moved.centroid.is_equal_approx(old_center + shift) and edited.world.get_override_for_target(id) != null
	_check(edited_ok, "Move & Pin button authoritatively moves the selected building (%s)" % String(demo.get("_status").text).split("\n")[0])
	if not edited_ok:
		demo.free()
		return
	var new_floor := Gen.get_selected_floor(edited)
	var entrance_current := false
	for portal in new_floor.portals:
		if portal.portal_kind != FoundationInteriorPortal.KIND_EXTERIOR:
			continue
		var facade := edited.world.get_record(portal.source_facade_id) as FoundationFacadeRecord
		entrance_current = facade != null and Geometry2D.get_closest_point_to_segment(portal.start, facade.start, facade.end).distance_to(portal.start) < 0.001
		break
	_check(moved.stable_id == id and moved.parent_id == lot_id and edited.selected_room_id == room_id and edited.furniture[0].stable_id == chair_id, "building, parcel, room and chair IDs survive the move")
	_check(Vector2(new_chair.x - original_chair.x, new_chair.z - original_chair.z).is_equal_approx(shift) and Vector2(new_ramp.x - original_ramp.x, new_ramp.z - original_ramp.z).is_equal_approx(shift), "interior chair and ramp threshold move with the building")
	_check(entrance_current and Gen.validate_chair_path(edited).is_empty() and Gen.validate_road_clearance(edited).is_empty(), "facade and portal, moved chair, and road clearance all reconcile")
	var expected := Gen.serialize(edited)
	flight = fly.global_transform
	(demo.find_child("RegenerateSameAreaButton", true, false) as Button).pressed.emit()
	_check(fly.current and fly.global_transform.is_equal_approx(flight) and walker.global_transform.is_equal_approx(stationary), "same-area regeneration also preserves fly mode and pose")
	var regenerated: Gen.AreaResult = demo.get("result")
	var current_fly_point := fly.global_position
	demo.call("_set_flying", false)
	_check(not fly.current and walker.position.distance_to(current_fly_point) < 0.01, "leaving fly mode drops at the current camera, not the stale preview or spawn")
	_check(Gen.serialize(regenerated) == expected, "Regenerate Same Area replays the exact authored move")
	(demo.find_child("WalkFromStreetButton", true, false) as Button).pressed.emit()
	var player: CharacterBody3D = demo.get_node("Player")
	await _walk_pinned_route(player, regenerated, new_chair)
	_press_demo_key(demo, KEY_F5)
	var saved := WorldState.load_json(String(demo.get("export_state_path")))
	_check(not saved.is_empty(), "F5 writes the pinned world state")
	_press_demo_key(demo, KEY_F6)
	var reopened: Gen.AreaResult = demo.get("result")
	_check(not saved.is_empty() and Gen.serialize(reopened) == expected, "F6 reopens the exact pinned building and dependencies")
	var scene := load(String(demo.get("export_scene_path"))) as PackedScene
	_check(scene != null, "F5 writes a reopenable pinned scene")
	if scene != null:
		var exported := scene.instantiate()
		var exported_chair := exported.get_node_or_null("Interior/Furniture_%s" % chair_id) as Node3D
		var exported_ramp := exported.get_node_or_null("Ramp") as StaticBody3D
		var shape: CollisionShape3D = exported_ramp.get_node_or_null("Shape") if exported_ramp != null else null
		_check(exported_chair != null and absf(exported_chair.position.x - new_chair.x) < 0.001 and shape != null and shape.shape is BoxShape3D, "reopened scene retains moved chair placement and ramp collision")
		exported.free()
	demo.free()


func _test_live_edit_controls(demo: Node3D, x: SpinBox, result: Gen.AreaResult) -> void:
	var z := demo.find_child("PinOffsetZ", true, false) as SpinBox
	var original := Gen.get_selected_building(result)
	var model := demo.get_node("WorldToChairArea")
	var baseline := Gen.serialize(result)
	var typed := x.get_line_edit()
	var typed_z := z.get_line_edit()
	typed.grab_focus()
	typed.text = "0.50"
	typed.text_changed.emit(typed.text)
	await process_frame
	await process_frame
	var ghost := demo.get_node_or_null("BuildingPinPreview") as Node3D
	_check(ghost != null and ghost.get_meta("valid", false) and (ghost.get_meta("centroid") as Vector2).is_equal_approx(original.centroid + Vector2(0.5, 0.0)), "typing an offset renders the proposed position before pinning")
	_check(demo.get_node("WorldToChairArea") == model and Gen.serialize(result) == baseline, "typing does not rebuild the world or change its saved data")
	_check(get_root().gui_get_focus_owner() == typed, "typing retains focus until deliberate handoff")
	typed.text = "256"
	typed.text_changed.emit(typed.text)
	typed_z.text = "256"
	typed_z.text_changed.emit(typed_z.text)
	await process_frame
	await process_frame
	ghost = demo.get_node_or_null("BuildingPinPreview") as Node3D
	_check(ghost != null and not ghost.get_meta("valid"), "out-of-bounds draft has invalid preview without committing")
	x.value = 1.0
	await process_frame
	await process_frame
	_check(get_root().gui_get_focus_owner() == null, "using a stepper or range value change hands back flight controls")
	typed.grab_focus()
	typed.text_submitted.emit("1.0")
	await process_frame
	await process_frame
	_check(get_root().gui_get_focus_owner() == null, "Enter releases focus from a number field")
	typed.grab_focus()
	var click := InputEventMouseButton.new()
	click.position = Vector2(1000.0, 400.0)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	demo.call("_input", click)
	_check(get_root().gui_get_focus_owner() == null, "clicking the viewport releases number-field focus")
	z.value = 0.0
	typed_z.text = "0.00"
	typed.grab_focus()
	typed.text = "0.50"
	typed.text_changed.emit(typed.text)



func _walk_pinned_route(player: CharacterBody3D, result: Gen.AreaResult, chair: Vector3) -> void:
	var street := ChairPin.street_point(result, Gen.get_selected_building(result), result.ramp)
	var start := Vector2(player.position.x, player.position.z)
	_check(street.is_finite() and street.distance_to(start) < 0.01, "Walk from Street button starts the capsule on pavement")
	if not street.is_finite() or street.distance_to(start) >= 0.01:
		return
	for tick in range(24):
		await physics_frame
	var bottom: Vector3 = result.ramp["bottom"]
	var top: Vector3 = result.ramp["top"]
	var inbound := Vector3(top.x - bottom.x, 0.0, top.z - bottom.z).normalized()
	var points: Array[Vector3] = [bottom - inbound * 1.2, bottom, top + inbound * 1.0, chair]
	var reached := true
	var failed_mark := -1
	_set_walk_key(true)
	for i in range(points.size()):
		var target := points[i]
		var stop_distance := 0.9 if i == points.size() - 1 else 0.30
		var arrived := false
		for tick in range(240):
			var remaining := Vector2(target.x - player.position.x, target.z - player.position.z)
			if remaining.length() <= stop_distance:
				arrived = true
				break
			player.call("face_point", target)
			await physics_frame
		if not arrived:
			reached = false
			failed_mark = i
			break
	_set_walk_key(false)
	_check(reached and absf(player.position.y - player.get_node("Collision").shape.height * 0.5 - chair.y) < 0.20, "physics capsule walks street → ramp → room → chair; failed waypoint %d; final %s" % [failed_mark, player.position])


func _set_walk_key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.physical_keycode = KEY_W
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press_demo_key(demo: Node3D, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	demo.call("_unhandled_input", event)



func _test_grid_resolution(result: Gen.AreaResult) -> void:
	var coords := result.world.coordinate_system
	var terrain := result.terrain
	_check(terrain.cell_size == 1.0 and coords.cell_size == 1.0, "actual terrain and world coordinate cells are 1 m")
	_check(result.rect.size == Vector2(256, 256) and terrain.grid_cells == Vector2i(256, 256), "the same 256 m area contains 256×256 terrain cells")
	_check(coords.get_chunk_world_size() == Vector2(128, 128) and terrain.chunk_cells == Vector2i(128, 128) and terrain.get_chunk_count() == Vector2i(2, 2), "the four 128 m chunks remain unchanged, with 128×128 cells each")
	var cell_x: Array[float] = []
	var cell_z: Array[float] = []
	var faces := FoundationTerrainMesher.build_collision_faces(terrain, Vector2i.ZERO)
	for index in range(6):
		cell_x.append(faces[index].x)
		cell_z.append(faces[index].z)
	var mesh := FoundationTerrainMesher.build_mesh(terrain, Vector2i.ZERO, false)
	var mesh_vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(mesh_vertices == faces and is_equal_approx(cell_x.max() - cell_x.min(), 1.0) and is_equal_approx(cell_z.max() - cell_z.min(), 1.0), "actual render and collision triangles agree and span 1 m × 1 m")
	var max_rise := 0.0
	for y in range(terrain.grid_cells.y):
		for x in range(terrain.grid_cells.x):
			var index := Vector2i(x, y)
			var base := terrain.get_vertex_height(index)
			max_rise = maxf(max_rise, absf(base - terrain.get_vertex_height(index + Vector2i.RIGHT)))
			max_rise = maxf(max_rise, absf(base - terrain.get_vertex_height(index + Vector2i.DOWN)))
	_check(terrain.height_step == 0.25 and max_rise <= 0.5, "finer elevation preserves traversable broad slopes (maximum default rise %.2f m per meter)" % max_rise)


func _test_legacy_grid_restore(current: Gen.AreaResult) -> void:
	# Pre-change Godot 4.7 data fingerprints of the default seed using 5033ed2.
	var fingerprints := {
		1: "65b01143c75256581c49b1194d1868af2e2f25d46362b7ebfeb2034612f09ff8",
		2: "21679605b1e88631a00070a7360322f4c96756ed40b65189b3a2cc3a223acca6",
	}
	for version: int in fingerprints:
		var old_inputs := Gen.default_inputs(1337)
		old_inputs["generator_version"] = version
		var old := Gen.generate(old_inputs)
		var snapshot: Dictionary = JSON.parse_string(JSON.stringify(WorldState.capture(old), "", true, true))
		var restored := WorldState.regenerate(snapshot)
		_check(restored != null and restored.terrain.cell_size == 4.0 and Gen.serialize(restored).sha256_text() == fingerprints[version], "v%d saved data still regenerates the exact pre-change 4 m world" % version)
		if version == 2 and restored != null:
			var shared_peak_delta := 0.0
			for y in range(restored.terrain.grid_cells.y + 1):
				for x in range(restored.terrain.grid_cells.x + 1):
					var index := Vector2i(x, y)
					shared_peak_delta = maxf(shared_peak_delta, absf(restored.terrain.get_vertex_height(index) - current.terrain.get_vertex_height(index * 4)))
			_check(shared_peak_delta <= 0.50, "the same hills remain at matching old sample positions (max %.2f m elevation difference)" % shared_peak_delta)



func _test_pavement_and_outliner(result: Gen.AreaResult) -> void:
	var roads := Gen.road_polygons(result)
	var parcel_errors := Gen.validate_road_clearance(result)
	_check(not roads.is_empty() and Gen.overlaps_road(roads[0], roads), "pavement overlap check rejects a known overlap")
	_check(parcel_errors.is_empty(), "road footprint is clear of generated parcels and the entry ramp: %s" % "; ".join(parcel_errors))
	_check(not result.ramp.is_empty() and not Gen.overlaps_road(Gen.ramp_footprint(result.ramp, 1.2), roads), "ramp and walking spawn apron stay outside pavement")
	var root := SceneBuilder.build(result)
	var road_mesh: MeshInstance3D = root.get_node("Roads")
	var vertices: PackedVector3Array = road_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if road_mesh.mesh.get_surface_count() else PackedVector3Array()
	var min_lift := INF
	var max_lift := -INF
	for index in range(0, vertices.size(), 3):
		var a := vertices[index]
		var b := vertices[index + 1]
		var c := vertices[index + 2]
		for point: Vector3 in [(a + b + c) / 3.0, (a + b) / 2.0, (b + c) / 2.0, (c + a) / 2.0]:
			var lift := point.y - Gen.terrain_height(result, Vector2(point.x, point.z))
			min_lift = minf(min_lift, lift)
			max_lift = maxf(max_lift, lift)
	_check(vertices.size() > 30 and min_lift >= 0.04 and max_lift < 0.08, "pavement stays within 4–8 cm of actual terrain along edges and triangle interiors (%.3f–%.3f m)" % [min_lift, max_lift])
	var has_detail := false
	for chunk: MeshInstance3D in root.get_node("Terrain").get_children():
		var material := chunk.material_override as StandardMaterial3D
		has_detail = material != null and material.albedo_texture != null and material.albedo_texture.get_width() == 32
		break
	_check(has_detail, "terrain uses the shared pixel detail texture")
	root.free()
	var bad_bounds := 0
	for element in result.elements:
		if not SceneBuilder.element_bounds(result, element).has_volume():
			bad_bounds += 1
	_check(bad_bounds == 0, "every outliner row resolves to nonempty scene-space selection bounds")
	var demo := load("res://demo/world_to_chair_demo.tscn").instantiate() as Node3D
	get_root().add_child(demo)
	var tree: Tree = demo.get("_tree")
	var chair_item := tree.get_root().get_first_child()
	while chair_item != null and (chair_item.get_metadata(0) as Dictionary)["kind"] != "furniture":
		chair_item = chair_item.get_next_in_tree()
	_check(chair_item != null, "chair has its own outliner row")
	if chair_item != null:
		chair_item.select(0)
		demo.call("_on_item_selected")
		var walker_before: Vector3 = demo.get_node("Player").global_position
		demo.call("_focus_selected")
		var camera: Camera3D = demo.get_node("FlyCamera")
		var target := SceneBuilder.element_bounds(demo.get("result"), chair_item.get_metadata(0)).get_center()
		var direction := camera.global_position.direction_to(target)
		_check(demo.get_node("OutlinerHighlight").mesh != null and camera.current and (-camera.global_basis.z).dot(direction) > 0.99, "outliner creates a visible marker and frames the chair in free flight")
		_check(demo.get_node("Player").global_position.is_equal_approx(walker_before), "focus never teleports the walking body")
	demo.free()



func _test_area_contents(result: Gen.AreaResult) -> void:
	_check(result.diagnostics.is_empty(), "generation reports no diagnostics: %s" % ", ".join(result.diagnostics))
	var world := result.world
	_check(world.get_road_edges().size() >= 8, "rotated grid plus ring roads are registered")
	_check(world.get_blocks().size() > 0, "blocks are extracted from the street network")
	_check(world.get_parcels().size() > 0, "parcels are subdivided from blocks")
	_check(world.get_buildings().size() > 0, "buildings with polygon footprints are generated")
	_check(world.get_districts().size() > 0, "districts are generated")
	_check(world.get_interiors().size() == 1, "interior detail exists for exactly the selected building")
	var heights := result.terrain.vertex_heights
	var low := INF
	var high := -INF
	for height in heights:
		low = minf(low, height)
		high = maxf(high, height)
	_check(high - low >= 4.0, "terrain is hilly (relief %.1f m)" % (high - low))
	var surfaces: Dictionary = {}
	for surface in result.terrain.cell_surfaces:
		surfaces[surface] = true
	_check(surfaces.has(FoundationTerrainSurface.Type.GRASS) and surfaces.size() >= 2, "biome surfaces are distinguishable (%d surface types)" % surfaces.size())
	var kinds: Dictionary = {}
	var ids: Dictionary = {}
	var all_owned := true
	for element in result.elements:
		kinds[element["kind"]] = true
		ids[element["id"]] = true
		all_owned = all_owned and not String(element["id"]).is_empty() and not (element["chunks"] as Array).is_empty()
	for kind in ["area", "district", "block", "parcel", "building", "floor", "room", "furniture"]:
		_check(kinds.has(kind), "element index lists %s" % kind)
	_check(ids.size() == result.elements.size(), "element stable IDs are unique")
	_check(all_owned, "every element has a stable ID and owning chunk(s)")
	var spans_chunks := result.world.coordinate_system.world_bounds_to_chunks(result.rect).size()
	_check(spans_chunks >= 4, "area spans multiple chunks so a chunk boundary can be crossed")


func _test_determinism(first: Gen.AreaResult, inputs: Dictionary) -> void:
	var second := Gen.generate(inputs)
	_check(Gen.serialize(first) == Gen.serialize(second), "same seed/version/inputs/rect produce identical serialized data")
	var other_inputs := inputs.duplicate(true)
	other_inputs["seed"] = 4242
	_check(Gen.serialize(Gen.generate(other_inputs)) != Gen.serialize(first), "a different seed changes the serialized data")


func _test_chunk_order_independence(inputs: Dictionary) -> void:
	var coordinates := Gen.coordinates_for_version(int(inputs["generator_version"]))
	var rect := Gen.aligned_rect(Gen.rect_from_inputs(inputs), coordinates)
	var noise := Gen.make_noise(int(inputs["seed"]))
	var amplitude := float(inputs["terrain_amplitude"])
	var forward := Gen.create_terrain_data(int(inputs["seed"]), Gen.GENERATOR_VERSION, rect, coordinates)
	var reverse := Gen.create_terrain_data(int(inputs["seed"]), Gen.GENERATOR_VERSION, rect, coordinates)
	var chunk_a := Vector2i(0, 0)
	var chunk_b := Vector2i(1, 0)
	Gen.generate_terrain_chunk(forward, chunk_a, rect.position, noise, amplitude)
	Gen.generate_terrain_chunk(forward, chunk_b, rect.position, noise, amplitude)
	Gen.generate_terrain_chunk(reverse, chunk_b, rect.position, noise, amplitude)
	Gen.generate_terrain_chunk(reverse, chunk_a, rect.position, noise, amplitude)
	_check(forward.vertex_heights == reverse.vertex_heights, "chunk A then B equals B then A for vertex heights")
	_check(forward.cell_surfaces == reverse.cell_surfaces, "chunk A then B equals B then A for surfaces")
	_check(forward.cell_diagonals == reverse.cell_diagonals, "chunk A then B equals B then A for stored diagonals")


func _test_chair_path(result: Gen.AreaResult) -> void:
	var errors := Gen.validate_chair_path(result)
	_check(errors.is_empty(), "chair path validates (transform, containment, dimensions): %s" % "; ".join(errors))
	var building := Gen.get_selected_building(result)
	_check(building != null and fmod(absf(building.orientation_degrees), 90.0) > 1.0 and fmod(absf(building.orientation_degrees), 90.0) < 89.0,
		"selected building has a genuinely rotated parent frame (%.2f deg)" % (building.orientation_degrees if building != null else 0.0))
	# Synthetic rotated parent through the same composition used by the generator.
	var parent := Gen.room_transform(Vector2(10.0, 5.0), 3.0, 37.0)
	var local := Transform3D(Basis(Vector3.UP, deg_to_rad(30.0)), Vector3(1.2, 0.0, -0.7))
	var expected := Gen.expected_world_position(Vector2(10.0, 5.0), 3.0, 37.0, local.origin)
	_check((parent * local).origin.distance_to(expected) < 0.0001, "composed transform through a 37 deg parent matches the closed form")
	_check(not (parent * local).origin.is_equal_approx(Vector3(11.2, 3.0, 4.3)), "rotation is not silently dropped from the composition")
	if not result.furniture.is_empty():
		var chair = result.furniture[0]
		_check(not String(chair.stable_id).is_empty() and not chair.asset_ref.is_empty(), "furniture has a stable ID and asset reference")
		_check(chair.size.x > 0.0 and chair.size.y > 0.0 and chair.size.z > 0.0, "furniture size is positive")


func _test_terrain_seams(result: Gen.AreaResult) -> void:
	var size := result.world.coordinate_system.get_chunk_world_size()
	_check(_seam_matches(result.terrain, Vector2i(0, 0), Vector2i(1, 0), 0, size.x), "terrain heights are identical across the vertical chunk edge (0,0)|(1,0)")
	_check(_seam_matches(result.terrain, Vector2i(0, 0), Vector2i(0, 1), 2, size.y), "terrain heights are identical across the horizontal chunk edge (0,0)|(0,1)")


func _seam_matches(data: FoundationTerrainData, chunk_a: Vector2i, chunk_b: Vector2i, axis: int, edge: float) -> bool:
	var a_heights := _edge_heights(FoundationTerrainMesher.build_collision_faces(data, chunk_a), axis, edge)
	var b_heights := _edge_heights(FoundationTerrainMesher.build_collision_faces(data, chunk_b), axis, 0.0)
	if a_heights.is_empty() or a_heights.size() != b_heights.size():
		return false
	for key in a_heights:
		if not b_heights.has(key) or not is_equal_approx(float(a_heights[key]), float(b_heights[key])):
			return false
	return true


func _edge_heights(faces: PackedVector3Array, axis: int, edge: float) -> Dictionary:
	var heights: Dictionary = {}
	var other := 2 if axis == 0 else 0
	for vertex in faces:
		if absf(vertex[axis] - edge) < 0.001:
			heights[snappedf(vertex[other], 0.001)] = vertex.y
	return heights


func _test_ramp_not_beveled(result: Gen.AreaResult) -> void:
	print("NOTE: this repository has no cliff/ledge bevel code; the ramp is asserted to be a single planar slab.")
	var ramp := result.ramp
	_check(not ramp.is_empty(), "a ramp is generated at the selected building entrance")
	if ramp.is_empty():
		return
	_check(ramp["beveled"] == false, "ramp is flagged as not beveled")
	_check(float(ramp["slope_degrees"]) < 45.0, "ramp slope %.1f deg is walkable" % float(ramp["slope_degrees"]))
	var root := SceneBuilder.build(result)
	var ramp_node := root.get_node_or_null("Ramp")
	var shapes := 0
	var box_shapes := 0
	if ramp_node != null:
		for child in ramp_node.get_children():
			if child is CollisionShape3D:
				shapes += 1
				if (child as CollisionShape3D).shape is BoxShape3D:
					box_shapes += 1
	_check(shapes == 1 and box_shapes == 1, "ramp collision is exactly one box (no bevel geometry)")
	var frame := SceneBuilder.ramp_transform(ramp)
	var size := SceneBuilder.ramp_size(ramp)
	var top_end := frame * Vector3(-size.x * 0.5, size.y * 0.5, 0.0)
	var bottom_end := frame * Vector3(size.x * 0.5, size.y * 0.5, 0.0)
	_check(top_end.distance_to(ramp["top"]) < 0.01 and bottom_end.distance_to(ramp["bottom"]) < 0.01, "ramp top face is one plane from door threshold to outside ground")
	root.free()


func _test_world_state_round_trip(inputs: Dictionary) -> void:
	var result := Gen.generate(inputs)
	var pinned_id: StringName
	for building in result.world.get_buildings():
		if building.stable_id != result.selected_building_id:
			pinned_id = building.stable_id
			break
	var delta := Vector2(1.5, -0.75)
	var original := result.world.get_record(pinned_id) as FoundationBuildingRecord
	var original_centroid := original.centroid if original != null else Vector2.ZERO
	var pin := result.authoring.translate_record(result.world, pinned_id, delta, "test pin")
	_check(pin.success, "one authored pin is applied through FoundationAuthoringSession: %s" % pin.message)
	Gen.set_custom_data(result.custom_data, "chunk_0_0", "test_ns:visits", 3, 7)
	Gen.rebuild_elements(result)
	var before := Gen.serialize(result)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	var path := TEST_DIR + "/state.json"
	_check(WorldState.save_json(WorldState.capture(result), path) == OK, "world state saves as JSON")
	var loaded := WorldState.load_json(path)
	_check(not loaded.is_empty(), "world state JSON loads")
	var restored := WorldState.regenerate(loaded)
	_check(restored != null, "world state regenerates an area")
	if restored == null:
		return
	_check(restored.diagnostics.is_empty(), "regeneration reconciles overrides cleanly: %s" % ", ".join(restored.diagnostics))
	var pinned := restored.world.get_record(pinned_id) as FoundationBuildingRecord
	_check(pinned != null and pinned.centroid.is_equal_approx(original_centroid + delta), "authored pin survives save -> load -> regenerate")
	_check(restored.world.get_override_for_target(pinned_id) != null, "override record is restored")
	var entry: Dictionary = restored.custom_data.get("chunk_0_0", {}).get("test_ns:visits", {})
	_check(typeof(entry.get("value")) == TYPE_INT and int(entry.get("value")) == 7, "custom data value keeps int type through JSON")
	_check(int(entry.get("version", 0)) == 3, "custom data version survives")
	var chunk := restored.world.get_chunk(Vector2i(0, 0))
	var mirrored: Dictionary = chunk.metadata.get("custom_data", {}) if chunk != null else {}
	_check(mirrored.has("test_ns:visits") and typeof(mirrored["test_ns:visits"]["value"]) == TYPE_INT, "custom data is mirrored onto the owning chunk")
	_check(Gen.serialize(restored) == before, "reload regenerates identical data (including the pin and custom data)")


func _test_export_round_trip(result: Gen.AreaResult) -> void:
	var built := SceneBuilder.build(result)
	var expected_count := SceneBuilder.count_nodes(built)
	var chair_name := ""
	var chair_transform := Transform3D.IDENTITY
	if not result.furniture.is_empty():
		chair_name = "Interior/Furniture_%s" % result.furniture[0].stable_id
		var chair_node := built.get_node_or_null(chair_name) as Node3D
		_check(chair_node != null, "built scene contains the chair placeholder")
		if chair_node != null:
			chair_transform = chair_node.transform
	var terrain_children := built.get_node("Terrain").get_child_count()
	built.free()
	_check(terrain_children == 4, "full build has one terrain node per chunk")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	var scene_path := TEST_DIR + "/area.tscn"
	var state_path := TEST_DIR + "/area_state.json"
	_check(SceneBuilder.export_area(result, result.rect, scene_path, state_path) == OK, "export writes .tscn and world-state JSON")
	var packed := ResourceLoader.load(scene_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	_check(packed != null, "exported scene re-opens")
	if packed != null:
		var instance := packed.instantiate()
		_check(SceneBuilder.count_nodes(instance) == expected_count, "re-opened scene has the same node count (%d)" % expected_count)
		var reopened_chair := instance.get_node_or_null(chair_name) as Node3D
		_check(reopened_chair != null and reopened_chair.transform.is_equal_approx(chair_transform), "re-opened chair keeps its placement")
		instance.free()
	var state := WorldState.load_json(state_path)
	var regenerated := WorldState.regenerate(state)
	_check(regenerated != null and Gen.serialize(regenerated) == Gen.serialize(result), "exported world state regenerates identical data")

	var partial := SceneBuilder.build(result, Rect2(result.rect.position, Vector2(64.0, 64.0)))
	_check(partial.get_node("Terrain").get_child_count() == 1, "export of an explicit sub-rect only includes intersecting chunks")
	partial.free()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		_failures.append(message)
