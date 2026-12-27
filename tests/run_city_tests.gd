extends SceneTree

## Furnished-city acceptance: plans four cities and walks the first. "-- --seed=42" tests only that city.
## Needs an imported project (run Godot once with --import) so the kit meshes exist.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const ChairPin = preload("res://addons/foundation/world_to_chair/chair_pin.gd")
const WorldState = preload("res://addons/foundation/world_to_chair/world_state.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")

const STATE_PATH := "user://city_tests/area_state.json"

var _failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var walk_seed := 1337
	var plan_seeds: Array[int] = [1337, 1338, 42, 7]
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			walk_seed = int(argument.trim_prefix("--seed="))
			plan_seeds = [walk_seed]
	_test_kit()
	for seed in plan_seeds:
		_test_plan(seed)
	_test_pinned_area()
	await _test_demo(walk_seed)
	if _failures.is_empty():
		print("Foundation city assertions: PASS")
		quit(0)
	else:
		for failure in _failures:
			push_error("FAIL: " + failure)
		print("Foundation city assertions: %d failure(s)" % _failures.size())
		quit(1)


func _test_kit() -> void:
	var kit := Kit.new()
	var exact := true
	for asset: StringName in Kit.SIZES:
		var size: Vector3 = Kit.SIZES[asset]
		var bounds := kit.mesh(asset).get_aabb()
		var ok := ResourceLoader.exists(Kit.FOLDER + String(asset) + ".gltf") and bounds.size.distance_to(size) < 0.002 and absf(bounds.position.y) < 0.002
		if not ok:
			print("  %s: %s, expected size %s" % [asset, bounds, size])
		exact = exact and ok
	_check(exact, "every kit mesh loads, stands on its origin and matches its planned size")
	var fallback := Kit._fallback(&"table_dining").get_aabb()
	_check(fallback.size.is_equal_approx(Kit.SIZES[&"table_dining"]) and is_zero_approx(fallback.position.y), "a missing asset falls back to a box of the same size")
	var known := true
	for groups: Dictionary in [Planner.WALL_GROUPS, Planner.CENTER_GROUPS]:
		for pieces: Array in groups.values():
			for piece: Array in pieces:
				known = known and Kit.SIZES.has(piece[0])
	for theme: Dictionary in Planner.THEMES.values():
		for name: StringName in theme["wall"]:
			known = known and Planner.WALL_GROUPS.has(name)
		for name: StringName in theme["center"]:
			known = known and Planner.CENTER_GROUPS.has(name)
	for rooms: Array in Planner.USE_ROOMS.values():
		for theme: StringName in rooms:
			known = known and Planner.THEMES.has(theme)
	_check(known, "home, work and lab room themes only reference existing groups and assets")


func _test_plan(seed: int) -> void:
	var result := Gen.generate(Gen.default_inputs(seed))
	var data := Gen.serialize(result)
	var state := JSON.stringify(WorldState.capture(result), "", true, true)
	var plan := Planner.plan(result)
	Builder.build(result, plan).free()
	_check(Gen.serialize(result) == data and JSON.stringify(WorldState.capture(result), "", true, true) == state, "seed %d: planning and building leave the area data and save state unchanged" % seed)
	_check(Planner.plan(result).fingerprint() == plan.fingerprint(), "seed %d: the same area gives the same plan" % seed)
	var open := plan.enterable()
	_check(open.size() * 2 >= plan.buildings.size(), "seed %d: at least half the buildings can be entered (%d of %d)" % [seed, open.size(), plan.buildings.size()])
	_check(open.any(func(item: Planner.BuildingPlan) -> bool: return item.building.stable_id == result.selected_building_id), "seed %d: the chair building stays open" % seed)
	var ids: Dictionary = {}
	var duplicate := false
	var problems := PackedStringArray()
	var bare := 0
	var rooms := 0
	for item in open:
		var pieces := 0
		for room in item.rooms:
			rooms += 1
			pieces += room.furniture.size()
			if room.furniture.is_empty() and room.theme != &"storage":
				bare += 1
			var shapes: Array[PackedVector2Array] = []
			for piece in room.furniture:
				duplicate = duplicate or ids.has(piece["id"])
				ids[piece["id"]] = true
				var frame: Transform3D = piece["transform"]
				var shape := Gen.box_corners_2d(frame, piece["size"])
				if absf(frame.origin.y - item.floor.elevation) > 0.001:
					problems.append("%s floats" % piece["id"])
				if _area(Geometry2D.clip_polygons(shape, room.room.boundary)) > 0.001:
					problems.append("%s leaves its room" % piece["id"])
				for other in shapes:
					# Chairs may tuck under the table or desk of their own group.
					if _area(Geometry2D.intersect_polygons(shape, other)) > 0.12:
						problems.append("%s overlaps another piece" % piece["id"])
				shapes.append(shape)
				for portal in item.floor.portals:
					var across := (portal.end - portal.start).orthogonal().normalized() * 0.5
					if (portal.room_a_id == room.room.room_id or portal.room_b_id == room.room.room_id) and _area(Geometry2D.intersect_polygons(shape, PackedVector2Array([portal.start - across, portal.end - across, portal.end + across, portal.start + across]))) > 0.001:
						problems.append("%s blocks a door" % piece["id"])
		if pieces == 0:
			problems.append("%s has no furniture" % item.building.stable_id)
	for item in plan.buildings:
		if not item.enterable and item.closed_reason.is_empty():
			problems.append("%s is closed without a reason" % item.building.stable_id)
	_check(problems.is_empty(), "seed %d: furniture stands inside its room, clear of doors and other pieces %s" % [seed, problems.slice(0, 4)])
	_check(not duplicate, "seed %d: furniture IDs are unique" % seed)
	_check(bare * 10 <= rooms, "seed %d: at most one room in ten is left bare (%d of %d)" % [seed, bare, rooms])


func _test_pinned_area() -> void:
	var result := Gen.generate(Gen.default_inputs(1337))
	var before := Gen.get_selected_building(result).centroid
	_check(ChairPin.move_and_pin(result, result.selected_building_id, Vector2(0.5, 0.0)).success, "the chair building can still be pinned")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STATE_PATH.get_base_dir()))
	_check(WorldState.save_json(WorldState.capture(result), STATE_PATH) == OK, "the pinned area saves")
	var plan := Planner.plan(WorldState.regenerate(WorldState.load_json(STATE_PATH)))
	var found := false
	for item in plan.enterable():
		if item.building.stable_id == result.selected_building_id:
			found = item.building.centroid.is_equal_approx(before + Vector2(0.5, 0.0))
			for room in item.rooms:
				for piece in room.furniture:
					found = found and Geometry2D.is_point_in_polygon(Vector2(piece["transform"].origin.x, piece["transform"].origin.z), item.building.footprint)
	_check(found, "a reloaded pin moves the building together with its rooms and furniture")


func _test_demo(seed: int) -> void:
	var demo: Node3D = (load("res://demo/city_demo.tscn") as PackedScene).instantiate()
	demo.set("area_seed", seed)
	demo.set("saved_state_path", STATE_PATH)
	root.add_child(demo)
	var player: CharacterBody3D = demo.get_node("Player")
	var plan: Planner.CityPlan = demo.get("plan")
	# Eight times real time with an unchanged 1/60 s physics step.
	Engine.physics_ticks_per_second = 480
	Engine.time_scale = 8.0
	Engine.max_physics_steps_per_frame = 64
	var open := plan.enterable()
	var walked := 0
	var visited := 0
	for index in range(open.size()):
		demo.call("visit", index)
		for tick in range(30):
			await physics_frame
		var route := _route(open[index])
		var stuck := await _walk(player, route)
		if stuck.is_empty():
			walked += 1
			visited += _room_count(open[index], route)
			var here: Dictionary = plan.locate(player.global_position)
			_check(here.get("building") == open[index] and String(demo.call("place_name", player.global_position)).contains((here["room"] as Planner.RoomPlan).label()), "the HUD names the room the player stands in")
		else:
			_check(false, "building %d (%s): %s" % [index, open[index].building.stable_id, stuck])
	_check(walked == open.size() and walked > 0, "seed %d: a physics capsule walks from the street into every open building (%d buildings, %d rooms)" % [seed, walked, visited])

	var clear := true
	var space := demo.get_world_3d().direct_space_state
	for item in open:
		var bounds := item.building.world_bounds
		for y in range(0, ceili(bounds.size.y), 1):
			for x in range(0, ceili(bounds.size.x), 1):
				var point := bounds.position + Vector2(x, y) + Vector2(0.4, 0.4)
				if not Geometry2D.is_point_in_polygon(point, item.building.footprint):
					continue
				var probe := PhysicsRayQueryParameters3D.create(Vector3(point.x, item.floor.elevation + 0.03, point.y), Vector3(point.x, item.floor.elevation + 2.9, point.y))
				probe.exclude = [player.get_rid()]
				var above := space.intersect_ray(probe)
				clear = clear and (above.is_empty() or above["collider"].get_parent().name.begins_with("Building_"))
	_check(clear, "no terrain pokes through the floor of an open building")

	# A closed building and the edge of the map are both solid.
	var closed := plan.buildings.filter(func(item: Planner.BuildingPlan) -> bool: return not item.enterable)
	if not closed.is_empty():
		var building: FoundationBuildingRecord = closed[0].building
		var ray := PhysicsRayQueryParameters3D.create(Vector3(building.label_point.x, 200.0, building.label_point.y), Vector3(building.label_point.x, -50.0, building.label_point.y))
		var hit := demo.get_world_3d().direct_space_state.intersect_ray(ray)
		_check(not hit.is_empty() and absf(hit["position"].y - building.base_elevation - building.height) < 0.05, "closed buildings are solid up to the roof")
	var result: Gen.AreaResult = demo.get("result")
	var edge := Vector2(result.rect.end.x - 3.0, result.rect.get_center().y)
	demo.call("_put_player", edge, edge + Vector2.RIGHT)
	_key(KEY_W, true)
	for tick in range(180):
		await physics_frame
	_key(KEY_W, false)
	_check(result.rect.has_point(Vector2(player.global_position.x, player.global_position.z)) and player.is_on_floor(), "the map edge stops the player")
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60

	_press(demo, KEY_F)
	_check((demo.get_node("FlyCamera") as Camera3D).current, "F switches to the fly camera")
	_press(demo, KEY_F)
	_check(player.call("get_view_camera").current, "F returns to walking")
	var first: Vector3 = player.global_position
	_press(demo, KEY_N)
	_check(player.global_position.distance_to(first) > 1.0, "N moves to the next open building")
	_press(demo, KEY_F6)
	_check((demo.get("result") as Gen.AreaResult).world.get_overrides().size() == 1, "F6 opens the saved area with its pin")
	demo.set("saved_state_path", "user://city_tests/missing.json")
	var kept: Gen.AreaResult = demo.get("result")
	_press(demo, KEY_F6)
	_check(demo.get("result") == kept and String(demo.get("_help").text).contains("No saved area"), "F6 without a saved area explains itself and keeps the city")
	_press(demo, KEY_F2)
	for frame in range(6):
		await process_frame
	_check(int(demo.get("area_seed")) == 1338 and (demo.get("plan") as Planner.CityPlan).enterable().size() > 0, "F2 generates the next city")
	demo.free()


# --- Independent route finding: a grid over the finished plan, not the planner's own check.

func _route(item: Planner.BuildingPlan, cell_size := 0.2) -> PackedVector2Array:
	var bounds := item.building.world_bounds
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i((bounds.size / cell_size).ceil()) + Vector2i.ONE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var walls: Array[PackedVector2Array] = item.partitions.duplicate()
	var footprint := item.building.footprint
	var solids: Array[PackedVector2Array] = []
	for room in item.rooms:
		for piece in room.furniture:
			solids.append(Gen.box_corners_2d(piece["transform"], piece["size"], 0.4))
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var point := bounds.position + Vector2(x, y) * cell_size
			var blocked := not Geometry2D.is_point_in_polygon(point, footprint) or Planner._distance_to_outline(point, footprint) < Builder.WALL + 0.38
			for wall in walls:
				blocked = blocked or Geometry2D.get_closest_point_to_segment(point, wall[0], wall[1]).distance_to(point) < Builder.PARTITION * 0.5 + 0.38
			for solid in solids:
				blocked = blocked or Geometry2D.is_point_in_polygon(point, solid)
			grid.set_point_solid(Vector2i(x, y), blocked)
	var bottom := Vector2(item.ramp["bottom"].x, item.ramp["bottom"].z)
	var top := Vector2(item.ramp["top"].x, item.ramp["top"].z)
	var inward := (top - bottom).normalized()
	var route := PackedVector2Array([bottom - inward, bottom, top, top + inward * 0.8])
	var cell := _free_cell(grid, bounds, cell_size, route[3])
	_close_pockets(grid, cell, bounds, cell_size, item)
	# Visit one free spot in every room that is reachable through a full-width door.
	var pending := item.rooms.duplicate()
	while not pending.is_empty():
		var best: Array[Vector2i] = []
		var best_room: Planner.RoomPlan
		for room: Planner.RoomPlan in pending:
			var path := grid.get_id_path(cell, _free_cell(grid, bounds, cell_size, room.room.label_point, room.room.boundary))
			if not path.is_empty() and (best.is_empty() or path.size() < best.size()):
				best = path
				best_room = room
		if best_room == null:
			break
		for step in best:
			route.append(bounds.position + Vector2(step) * cell_size)
		cell = best[-1]
		pending.erase(best_room)
	# A coarse grid can miss a 1.1 m doorway in a rotated building; retry before judging.
	if not pending.is_empty() and cell_size > 0.1:
		return _route(item, 0.1)
	for room: Planner.RoomPlan in pending:
		var has_door := item.floor.portals.any(func(portal: FoundationInteriorPortal) -> bool: return portal.width >= 1.0 and (portal.room_a_id == room.room.room_id or portal.room_b_id == room.room.room_id))
		_check(not has_door or room.room.area < 9.0, "%s in %s can be reached on foot" % [room.label(), item.building.stable_id])
	return route


func _free_cell(grid: AStarGrid2D, bounds: Rect2, cell_size: float, target: Vector2, inside := PackedVector2Array()) -> Vector2i:
	var best := Vector2i.ZERO
	var distance := INF
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var point := bounds.position + Vector2(x, y) * cell_size
			if grid.is_point_solid(Vector2i(x, y)) or point.distance_squared_to(target) >= distance or (not inside.is_empty() and not Geometry2D.is_point_in_polygon(point, inside)):
				continue
			distance = point.distance_squared_to(target)
			best = Vector2i(x, y)
	return best


## Closes every cell that cannot be reached from the door. A room whose floor is mostly closed off
## stays unreachable; a sliver of floor behind a counter is no reason to fail.
func _close_pockets(grid: AStarGrid2D, start: Vector2i, bounds: Rect2, cell_size: float, item: Planner.BuildingPlan) -> void:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if grid.is_in_boundsv(cell + step) and not grid.is_point_solid(cell + step) and not seen.has(cell + step):
				seen[cell + step] = true
				queue.append(cell + step)
	for room in item.rooms:
		var free: Array[Vector2i] = []
		var open := 0
		for y in range(grid.region.size.y):
			for x in range(grid.region.size.x):
				var cell := Vector2i(x, y)
				if not grid.is_point_solid(cell) and Geometry2D.is_point_in_polygon(bounds.position + Vector2(cell) * cell_size, room.room.boundary):
					free.append(cell)
					open += int(seen.has(cell))
		for cell in free:
			if open * 2 < free.size() or not seen.has(cell):
				grid.set_point_solid(cell)


func _room_count(item: Planner.BuildingPlan, route: PackedVector2Array) -> int:
	var count := 0
	for room in item.rooms:
		for point in route:
			if Geometry2D.is_point_in_polygon(point, room.room.boundary):
				count += 1
				break
	return count


## Holds the real W key and steers along the route. Returns "" or a description of where it got stuck.
func _walk(player: CharacterBody3D, route: PackedVector2Array) -> String:
	_key(KEY_W, true)
	var problem := ""
	for index in range(route.size()):
		var target := route[index]
		var ticks := 0
		while Vector2(player.global_position.x, player.global_position.z).distance_to(target) > 0.22:
			player.call("face_point", Vector3(target.x, 0.0, target.y))
			await physics_frame
			ticks += 1
			if ticks > 420:
				problem = "stuck at %s on the way to %s (waypoint %d of %d)" % [player.global_position, target, index, route.size()]
				break
		if not problem.is_empty():
			break
	_key(KEY_W, false)
	return problem


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press(demo: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	demo.call("_unhandled_input", event)


func _area(polygons: Array[PackedVector2Array]) -> float:
	var total := 0.0
	for polygon in polygons:
		total += absf(FoundationBlockRecord._signed_area(polygon))
	return total


func _check(condition: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if condition else "FAIL", message])
	if not condition:
		_failures.append(message)
