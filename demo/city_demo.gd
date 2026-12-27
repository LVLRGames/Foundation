extends Node3D

## The unified playable city: walk a generated neighbourhood and enter its furnished buildings.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const WorldState = preload("res://addons/foundation/world_to_chair/world_state.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")
const Elevator = preload("res://addons/foundation/city/city_elevator.gd")
const Player = preload("res://demo/world_to_chair_player.gd")
const FlyCamera = preload("res://demo/fly_camera.gd")

const HELP := "WASD walk   Shift sprint   Space jump   Mouse look (click to capture, Esc to release)\nN next open building   F fly / walk   F2 new city   F6 load saved area   H hide help\nElevator: E call or go up   1-9 choose floor"

@export var area_seed := 1337
## Written by the World-to-Chair demo's F5 export; F6 opens it here with its pinned building.
@export var saved_state_path := "user://world_to_chair_export/area_state.json"

var result: Gen.AreaResult
var plan: Planner.CityPlan
var _city: Node3D
var _player: Player
var _fly: FlyCamera
var _flying := false
var _visit := 0
var _place: Label
var _help: Label
var _busy := false


func _ready() -> void:
	_build_environment()
	_build_hud()
	_player = Player.new()
	_player.name = "Player"
	add_child(_player)
	_fly = FlyCamera.new()
	_fly.name = "FlyCamera"
	_fly.far = 2000.0
	add_child(_fly)
	show_area(Gen.generate(Gen.default_inputs(area_seed)))


## Generation takes a few seconds on the main thread, so say so before the frame freezes.
func _generate_later(seed: int) -> void:
	if _busy:
		return
	_busy = true
	_place.text = "Generating seed %d..." % seed
	await get_tree().process_frame
	await get_tree().process_frame
	show_area(Gen.generate(Gen.default_inputs(seed)))
	_busy = false


func show_area(area: Gen.AreaResult) -> void:
	result = area
	area_seed = int(result.inputs.get("seed", area_seed))
	if _city != null:
		_city.free()
	plan = Planner.plan(result)
	_city = Builder.build(result, plan)
	add_child(_city)
	_visit = 0
	for index in range(plan.enterable().size()):
		if plan.enterable()[index].building.stable_id == result.selected_building_id:
			_visit = index
	_set_flying(false)
	visit(_visit)


## Stand on the street facing the front door of the given enterable building.
func visit(index: int) -> void:
	var open := plan.enterable()
	if open.is_empty():
		var center := result.rect.get_center()
		_put_player(center, center + Vector2.UP)
		return
	_visit = posmod(index, open.size())
	var door: Vector3 = open[_visit].ramp["bottom"]
	_put_player(open[_visit].street, Vector2(door.x, door.z))


func _put_player(at: Vector2, facing: Vector2) -> void:
	_player.global_position = Vector3(at.x, Gen.terrain_height(result, at) + 1.0, at.y)
	_player.velocity = Vector3.ZERO
	_player.face_point(Vector3(facing.x, 0.0, facing.y))
	_player.reset_physics_interpolation()


func _physics_process(_delta: float) -> void:
	if _busy or result == null:
		return
	if not _flying and _player.global_position.y < Gen.terrain_height(result, Vector2(_player.global_position.x, _player.global_position.z)) - 5.0:
		visit(_visit)
	_place.text = place_name(_player.global_position if not _flying else _fly.global_position)
	var elevator := elevator_here() if not _flying else null
	if elevator != null:
		_place.text += "\n" + ("E next floor, or press 1-%d" % elevator.heights.size() if elevator.is_inside(_player.global_position) else "E call elevator")


func place_name(point: Vector3) -> String:
	var found := plan.locate(point)
	if found.is_empty() or found["room"] == null:
		return "Seed %d   Outside   %d of %d buildings open" % [area_seed, plan.enterable().size(), plan.buildings.size()]
	return "Seed %d   %s   Floor %d of %d   %s" % [
		area_seed, (found["building"] as Planner.BuildingPlan).label(), (found["level"] as Planner.LevelPlan).index + 1,
		(found["building"] as Planner.BuildingPlan).building.floor_count, (found["room"] as Planner.RoomPlan).label(),
	]


## The elevator the player stands in or in front of, or null.
func elevator_here() -> Elevator:
	for node in get_tree().get_nodes_in_group(&"foundation_elevators"):
		var elevator := node as Elevator
		if _city.is_ancestor_of(elevator) and (elevator.is_inside(_player.global_position) or elevator.level_at_door(_player.global_position) >= 0):
			return elevator
	return null


## E calls the car or rides one floor up; a number rides to that floor.
func use_elevator(floor_number := 0) -> void:
	var elevator := elevator_here()
	if elevator == null or _flying:
		return
	if not elevator.is_inside(_player.global_position):
		elevator.call_to(elevator.level_at_door(_player.global_position))
	elif floor_number > 0:
		elevator.call_to(floor_number - 1)
	else:
		elevator.call_to((elevator.target + 1) % elevator.heights.size())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _flying:
		_player.capture_mouse()
		return
	if _busy or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_9:
		use_elevator(event.keycode - KEY_0)
		return
	match event.keycode:
		KEY_E:
			use_elevator()
		KEY_F:
			_set_flying(not _flying)
		KEY_N:
			_set_flying(false)
			visit(_visit + 1)
		KEY_H:
			_help.visible = not _help.visible
		KEY_F2:
			_generate_later(area_seed + 1)
		KEY_F6:
			var state := WorldState.load_json(saved_state_path)
			var area: Gen.AreaResult = WorldState.regenerate(state) if not state.is_empty() else null
			if area == null:
				_help.text = "No saved area yet. Export one with F5 in demo/world_to_chair_demo.tscn.\n" + HELP
				_help.visible = true
			else:
				_help.text = HELP
				show_area(area)


func _set_flying(flying: bool) -> void:
	if flying and not _flying:
		_fly.global_transform = _player.get_view_camera().global_transform
	elif not flying and _flying:
		visit(_visit)
	_flying = flying
	if not flying and _fly.is_look_active():
		_fly.set_look_active(false)
	_fly.process_mode = Node.PROCESS_MODE_INHERIT if flying else Node.PROCESS_MODE_DISABLED
	_fly.current = flying
	_player.set_control_enabled(not flying)


func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.25, 0.46, 0.75)
	sky_material.sky_horizon_color = Color(0.72, 0.81, 0.89)
	sky_material.ground_horizon_color = Color(0.72, 0.81, 0.89)
	sky_material.ground_bottom_color = Color(0.66, 0.75, 0.83)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.84, 0.9)
	environment.ambient_light_energy = 0.55
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.72, 0.81, 0.89)
	environment.fog_density = 0.0012
	environment.fog_sky_affect = 0.0
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	_place = _hud_label(box, 20)
	_help = _hud_label(box, 14)
	_help.text = HELP


func _hud_label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.1))
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
