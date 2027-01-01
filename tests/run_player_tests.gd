extends SceneTree

## The character in third person: its feet on flat ground and on real stairs, where it faces, and a camera
## that stays out of the walls. godot --headless --path . --script res://tests/run_player_tests.gd

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Player = preload("res://demo/world_to_chair_player.gd")
const Character = preload("res://demo/character/character.gd")

## Level ground far away from the building.
const YARD := Vector3(2000.0, 0.0, 0.0)

var _failures := PackedStringArray()
var _player: Player
var _character: Character
var _bones: Skeleton3D
var _model: Node3D


func _initialize() -> void:
	_add_yard()
	_player = Player.new()
	root.add_child(_player)
	await process_frame
	_player.set_control_enabled(true)
	_test_views()
	if _bones != null:
		await _test_ground()
		await _test_facing()
		await _test_jump()
		await _test_teleport()
		await _test_building()
	print("Foundation player assertions: %s" % ("PASS" if _failures.is_empty() else "FAIL (%d)" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if condition else "FAIL", message])
	if not condition:
		_failures.append(message)


func _test_views() -> void:
	var camera := _player.get_view_camera()
	var head := camera.get_parent() as Node3D
	_put(YARD + Vector3.UP * 0.9, 0.0)
	_check(not _player.has_node("Character") and camera.global_position.is_equal_approx(head.global_position), "without third person there is no character, and the view is from the eyes")
	_player.third_person = true
	_character = _player.get_node("Character")
	_bones = _character.get_node(_character.skeleton_path) as Skeleton3D
	_model = _character.get_child(0) as Node3D
	var errors := _character.rig_profile.validate(_bones)
	_check(errors.is_empty() and _character.solver.skeleton == _bones, "Marionette is bound to the character %s" % errors)
	_check(camera.global_position.distance_to(head.global_position) > 2.5 and camera.to_local(head.global_position).z < 0.0, "the camera is behind the character")
	_player.third_person = false
	_check(camera.global_position.is_equal_approx(head.global_position), "and goes back to the eyes")
	_character._process(0.0)
	_check((_model.find_children("*", "MeshInstance3D", true, false) as Array).all(func(mesh: MeshInstance3D) -> bool: return mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY), "where only the shadow of the character is left")
	_player.third_person = true


func _test_ground() -> void:
	_put(YARD + Vector3.UP * 0.9, 0.0)
	await _ticks(40)
	var feet := _feet()
	_check(absf(feet[0].y) < 0.04 and absf(feet[1].y) < 0.04, "both soles are on the ground of somebody who stands (%.3f, %.3f)" % [feet[0].y, feet[1].y])
	var eyes := (_player.get_node("Head") as Node3D).global_position.y
	_check(absf(_character._bones.head().y - eyes) < 0.15, "the head is where the player's eyes are")
	for pace: Array in [["a run", false], ["a sprint", true]]:
		_put(YARD + Vector3(0.0, 0.9, 150.0), 0.0)
		_key(KEY_SHIFT, pace[1])
		_key(KEY_W, true)
		await _ticks(40)
		var deepest := INF
		var highest := -INF
		var touches := 0
		for tick in 90:
			await _ticks(1)
			feet = _feet()
			var lower := minf(feet[0].y, feet[1].y)
			deepest = minf(deepest, lower)
			highest = maxf(highest, lower)
			touches += int(lower < 0.05)
		_key(KEY_W, false)
		_key(KEY_SHIFT, false)
		_check(deepest > -0.06 and highest < 0.25 and touches > 25, "feet stay at the ground in %s (%.3f to %.3f m, down in %d of 90 ticks)" % [pace[0], deepest, highest, touches])


func _test_facing() -> void:
	for key: Key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		_put(YARD + Vector3.UP * 0.9, 0.7)
		_key(key, true)
		await _ticks(45)
		_key(key, false)
		var way := (_player.velocity * Vector3(1, 0, 1)).normalized()
		# The model looks along +z.
		_check(way.angle_to(_model.global_basis.z.normalized()) < 0.1, "the character faces where it walks with %s" % OS.get_keycode_string(key))
		await _ticks(20)


func _test_jump() -> void:
	_put(YARD + Vector3.UP * 0.9, 0.0)
	await _ticks(20)
	_key(KEY_SPACE, true)
	await _ticks(3)
	_key(KEY_SPACE, false)
	await _ticks(15)
	var feet := _feet()
	_check(minf(feet[0].y, feet[1].y) > 0.5, "the feet leave the ground in a jump (%.2f m)" % minf(feet[0].y, feet[1].y))
	await _ticks(90)
	feet = _feet()
	_check(_player.is_on_floor() and absf(feet[0].y) < 0.04 and absf(feet[1].y) < 0.04, "and stand on it again afterwards")


func _test_teleport() -> void:
	_put(YARD + Vector3(0.0, 0.9, 100.0), 0.0)
	_key(KEY_W, true)
	await _ticks(40)
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(5)
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_put(YARD + Vector3(150.0, 0.9, -80.0), 2.0)
	var farthest := 0.0
	var camera := 0.0
	for tick in 20:
		await _ticks(1)
		_feet()
		for semantic: StringName in [&"neck", &"left_hand", &"right_hand", &"left_foot", &"right_foot"]:
			var bone := _bones.find_bone(_character.rig_profile.bone(semantic))
			farthest = maxf(farthest, (_bones.global_transform * _bones.get_bone_global_pose(bone)).origin.distance_to(_player.global_position))
		camera = maxf(camera, _player.get_view_camera().global_position.distance_to(_player.global_position))
	_key(KEY_W, false)
	_check(farthest < 1.4 and camera < 4.2, "a teleport flings neither limbs nor camera (%.2f and %.2f m away)" % [farthest, camera])


func _test_building() -> void:
	var result := Gen.generate(Gen.default_inputs(1337))
	var item: Planner.BuildingPlan
	for one in Planner.plan(result).enterable():
		if not one.stairs.is_empty() and (item == null or one.levels.size() < item.levels.size()):
			item = one
	root.add_child(Builder.build_inside(result, item, Builder.Assets.new()))
	await _ticks(3)
	await _test_stairs(item)
	await _test_rooms(item)


## Up both flights and down again, along the middle of each.
func _test_stairs(item: Planner.BuildingPlan) -> void:
	var space := root.get_world_3d().direct_space_state
	var base := item.levels[0].elevation
	var at := func(along: float, across: float) -> Vector3:
		var point: Vector2 = item.stairs["corner"] + item.stairs["run"] * along + item.stairs["side"] * item.stairs["width"] * across
		return Vector3(point.x, base, point.y)
	var half := Layout.STAIR_LANDING + Layout.STAIR_RUN + 0.6
	for way: Array in [["up", [at.call(0.7, 0.25), at.call(half, 0.25), at.call(half, 0.75), at.call(0.7, 0.75)], 0.9],
			["down", [at.call(0.7, 0.75), at.call(half, 0.75), at.call(half, 0.25), at.call(0.7, 0.25)], item.levels[1].elevation - base + 0.9]]:
		var route: Array = way[1]
		var start: Vector3 = route[0]
		_put(start + Vector3.UP * (way[2] + 0.05), 0.0)
		await _ticks(20)
		var deepest := INF
		var highest := -INF
		var sunk := 0
		var ticks := 0
		for index in range(1, 4):
			var goal: Vector3 = route[index]
			while ticks < 400 and Vector2(goal.x - _player.global_position.x, goal.z - _player.global_position.z).length() > 0.25:
				_player.face_point(goal)
				_key(KEY_W, true)
				await _ticks(1)
				ticks += 1
				var lower := INF
				for foot in _feet():
					var query := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.5, foot + Vector3.DOWN * 0.8, Builder.TREADS | 1, [_player.get_rid()])
					var hit := space.intersect_ray(query)
					if not hit.is_empty():
						lower = minf(lower, foot.y - (hit["position"] as Vector3).y)
				if lower < INF:
					deepest = minf(deepest, lower)
					highest = maxf(highest, lower)
					sunk += int(lower < -0.05)
			_key(KEY_W, false)
		_check(ticks < 400 and sunk < 5 and highest < 0.35, "feet stay at the steps on the way %s (%.3f to %.3f m, in a step in %d of %d ticks)" % [way[0], deepest, highest, sunk, ticks])


## The camera looks all around in the smallest rooms of a building.
func _test_rooms(item: Planner.BuildingPlan) -> void:
	var space := root.get_world_3d().direct_space_state
	var rooms := item.levels[0].rooms.filter(func(room: Planner.RoomPlan) -> bool: return not room.theme in [&"stairs", &"elevator"])
	rooms.sort_custom(func(a: Planner.RoomPlan, b: Planner.RoomPlan) -> bool: return _area(a.room.boundary) < _area(b.room.boundary))
	var ball := SphereShape3D.new()
	ball.radius = 0.1
	var around := PhysicsShapeQueryParameters3D.new()
	around.shape = ball
	around.collision_mask = 1
	around.exclude = [_player.get_rid()]
	for room: Planner.RoomPlan in rooms.slice(0, 3):
		var middle := Vector2.ZERO
		for point in room.room.boundary:
			middle += point / room.room.boundary.size()
		_put(Vector3(middle.x, item.levels[0].elevation + 0.95, middle.y), 0.0)
		await _ticks(20)
		var inside := 0
		for step in 72:
			_player.align_view(step * 0.35, sin(step * 0.9) * 1.3)
			await _ticks(1)
			var view := _player.get_view_camera().global_position
			around.transform.origin = view
			var sight := PhysicsRayQueryParameters3D.create((_player.get_node("Head") as Node3D).global_position, view, 1, [_player.get_rid()])
			inside += int(not space.intersect_shape(around, 1).is_empty() or not space.intersect_ray(sight).is_empty())
		_check(inside == 0, "the camera stays in a %s of %.1f square metres (%d of 72 views in a wall)" % [room.theme, _area(room.room.boundary), inside])


func _area(polygon: PackedVector2Array) -> float:
	var twice := 0.0
	for index in polygon.size():
		twice += polygon[index].cross(polygon[(index + 1) % polygon.size()])
	return absf(twice) * 0.5


## The middle of both soles as they are drawn; the boots hang on the shins.
func _feet() -> PackedVector3Array:
	_character._bones.show(_model, 1.0)
	var feet := PackedVector3Array()
	for side: StringName in [&"left", &"right"]:
		var shin := _bones.find_bone(_character.rig_profile.bone(StringName(side + "_lower_leg")))
		var ankle := _bones.get_bone_global_rest(_bones.find_bone(_character.rig_profile.bone(StringName(side + "_foot")))).origin
		feet.append(_bones.global_transform * _bones.get_bone_global_pose(shin) * _bones.get_bone_global_rest(shin).affine_inverse() * Vector3(ankle.x, 0.0, ankle.z))
	return feet


func _put(at: Vector3, yaw: float) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.align_view(yaw, -0.1)
	_player.reset_motion()


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame
		await process_frame


func _add_yard() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600.0, 1.0, 600.0)
	shape.shape = box
	var body := StaticBody3D.new()
	body.position = YARD + Vector3.DOWN * 0.5
	body.add_child(shape)
	root.add_child(body)


func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
