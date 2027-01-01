extends SceneTree

## The river and the sea: real depth in the ground, bridges and piers one can walk on, and a way out of
## the water. godot --headless --path . --script res://tests/run_water_tests.gd

const Region = preload("res://addons/foundation/city/city_region.gd")
const Tile = preload("res://addons/foundation/city/city_tile.gd")
const Water = preload("res://addons/foundation/city/city_water.gd")
const Border = preload("res://addons/foundation/city/city_border.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Player = preload("res://demo/world_to_chair_player.gd")

var _failures := PackedStringArray()


func _initialize() -> void:
	for seed in [1337, 42, 7, 1338, 90210]:
		_test_plan(Region.new(seed, 3))
	_check(Region.new(5, 1).sea == Vector2i.ZERO and Region.new(5, 0).river_side(Vector2.ZERO) == INF, "a city too small for a river, or without end, has none")
	await _test_ground(Region.new(1337, 3))
	print("Foundation water assertions: %s" % ("PASS" if _failures.is_empty() else "FAIL (%d)" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if condition else "FAIL", message])
	if not condition:
		_failures.append(message)


func _test_plan(region: Region) -> void:
	var name := "seed %d" % region.seed
	var end := (region.radius_at_river() + 0.5) * Region.TILE
	var dry := 0
	var steep := 0
	var along := -end - 300.0
	while along < end + 60.0:
		dry += int(region.bed_at(region.river_point(along)) > Region.SEA - 1.0)
		if absf(along) < end:
			for side: float in [-Region.BANK, Region.BANK]:
				steep += int(absf(region.height_at(region.river_point(along, side)) - Region.QUAY) > 0.05)
		along += 7.0
	_check(dry == 0, "%s: the river has depth from the mountains to the sea (%d dry)" % [name, dry])
	_check(steep == 0, "%s: the streets on both banks are level" % name)
	var flooded := 0
	var rng := region.rng_for("water_test")
	for tile in region.city_tiles():
		for index in 60:
			var at := Region.tile_rect(tile).position + Vector2(rng.randf(), rng.randf()) * Region.TILE
			flooded += int(region.height_at(at) < Region.SEA + 0.5)
	_check(flooded == 0, "%s: no street lies below the water" % name)
	var docks := Water.docks(region)
	var short := docks.filter(func(dock: Dictionary) -> bool:
		var tip: Vector2 = dock["at"] + dock["out"] * (Region.FOOT + dock["length"])
		return region.height_at(tip) > Region.SEA - 1.0 or not Geometry2D.is_point_in_polygon(tip, region.limit()) or dock["length"] < 40.0)
	_check(docks.size() >= 3 and short.is_empty(), "%s: %d piers reach out over deep water %s" % [name, docks.size(), short])
	_check(docks.any(func(dock: Dictionary) -> bool: return dock["beach"]) and docks.filter(func(dock: Dictionary) -> bool: return dock["light"]).size() == 1, "%s: there is a beach, and one lighthouse" % name)
	_check(region.district(region.river + region.sea * region.radius_at_river()) == &"docks", "%s: the harbour is at the mouth" % name)
	# Two tiles of the river: nothing stands in it, and whatever street crosses it has a bridge.
	for tile: Vector2i in [region.river, region.river + region.sea]:
		var result := Tile.generate(region, tile)
		var wet := result.world.get_buildings().filter(func(building: FoundationBuildingRecord) -> bool:
			return Array(building.footprint).any(func(point: Vector2) -> bool: return absf(region.river_side(point)) < Region.BANK))
		_check(wet.is_empty(), "%s: no building stands in the river at %s" % [name, tile])
		var bridges := region.bridges(tile)
		var crossing := region.streets(tile).filter(func(street: Dictionary) -> bool: return signf(region.river_side(street["a"])) != signf(region.river_side(street["b"])))
		var missing := crossing.filter(func(street: Dictionary) -> bool:
			return not bridges.any(func(bridge: Dictionary) -> bool: return Geometry2D.get_closest_point_to_segment(bridge["at"], street["a"], street["b"]).distance_to(bridge["at"]) < 1.0))
		_check(missing.is_empty() and crossing.size() == bridges.size() and bridges.size() >= 2, "%s: %d streets cross at %s, all on bridges" % [name, crossing.size(), tile])


func _test_ground(region: Region) -> void:
	var assets := Builder.Assets.new()
	assets.warm()
	var mouth := region.river + region.sea * region.radius_at_river()
	for tile: Vector2i in [mouth, mouth + region.sea]:
		var result := Tile.generate(region, tile)
		var node: Node3D
		if region.is_city(tile):
			var plan := Planner.survey(result)
			for item in plan.buildings:
				Planner.outline(result, item)
			node = Builder.build_outside(result, plan, assets)
		else:
			node = Border.build(region, result, assets)
		root.add_child(node)
	await physics_frame
	await physics_frame
	var space := root.get_world_3d().direct_space_state
	var ground := func(at: Vector2) -> float:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, 7.5, at.y), Vector3(at.x, -20.0, at.y)))
		return hit["position"].y if not hit.is_empty() else -INF
	var holes := 0
	for bridge in region.bridges(mouth):
		for step in range(-20, 21):
			for side: float in [-3.0, 0.5, 3.0]:
				var at: Vector2 = bridge["at"] + bridge["across"] * step + bridge["along"] * side
				if region.river_start(Region.tile_at(at)) >= region.river_start(mouth):
					holes += int(absf(ground.call(at) - Region.QUAY) > 0.4)
	_check(holes == 0, "bridges carry the street from bank to bank (%d holes)" % holes)
	holes = 0
	var pier: Dictionary = Water.docks(region).filter(func(dock: Dictionary) -> bool: return Region.tile_at(dock["at"] + dock["out"] * 12.0) == mouth + region.sea)[0]
	for step in range(5, int(Region.FOOT + pier["length"])):
		holes += int(ground.call(pier["at"] + pier["out"] * step) < Region.QUAY - 0.2)
	_check(holes == 0, "a pier can be walked to its end (%d holes)" % holes)
	var bed: float = ground.call(region.river_point(region.river_start(mouth) + 100.0))
	_check(bed < 1.0, "the river bed is %.1f m below the street" % (Region.QUAY - bed))

	# Someone falls into the river, floats, and climbs the wall.
	Engine.physics_ticks_per_second = 120
	var player := Player.new()
	root.add_child(player)
	player.set_control_enabled(true)
	var start := region.river_start(mouth) + 103.0
	var from := region.river_point(start, Region.RIVER - 5.0)
	var bank := region.river_point(start, Region.RIVER + 3.0)
	player.global_position = Vector3(from.x, 4.5, from.y)
	player.face_point(Vector3(bank.x, 0.0, bank.y))
	var swim := func() -> void:
		player.water_level = Region.SEA if region.is_water(Vector2(player.global_position.x, player.global_position.z)) else -INF
	for tick in 360:
		swim.call()
		await physics_frame
	var eyes := player.get_view_camera().global_position.y
	_check(eyes > Region.SEA and eyes < Region.SEA + 0.8, "swimming keeps the head %.2f m above the water" % (eyes - Region.SEA))
	_key(KEY_W, true)
	for tick in 900:
		swim.call()
		if tick % 120 == 60:
			_key(KEY_SPACE, true)
		elif tick % 120 == 80:
			_key(KEY_SPACE, false)
		await physics_frame
		if player.is_on_floor() and player.global_position.y > Region.QUAY + 0.5:
			break
	_key(KEY_W, false)
	_check(player.global_position.y > Region.QUAY + 0.5, "a jump at the wall leads back to the street")


func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
