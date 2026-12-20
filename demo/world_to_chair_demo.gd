extends Node3D

## World-to-chair first playable: Generate Area -> placeholders + outliner -> Play From Here -> Export.
## Controls: F fly/walk toggle (leaving fly mode drops the walker where the camera is),
## WASD move, Space jump, Shift sprint/boost, RMB look (walk: capture, Esc release; fly: hold),
## Q/E fly down/up, F2 regenerate with next seed, F5 export, F6 reload exported state.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const WorldState = preload("res://addons/foundation/world_to_chair/world_state.gd")
const SceneBuilder = preload("res://addons/foundation/world_to_chair/area_scene_builder.gd")
const FlyCamera = preload("res://demo/fly_camera.gd")
const Player = preload("res://demo/world_to_chair_player.gd")

@export var area_seed := 1337
@export var area_rect := Rect2(0.0, 0.0, 256.0, 256.0)
## Explicit export selection; defaults to the whole generated area.
@export var export_rect := Rect2(0.0, 0.0, 256.0, 256.0)
@export var export_scene_path := "user://world_to_chair_export/area.tscn"
@export var export_state_path := "user://world_to_chair_export/area_state.json"

var result: Gen.AreaResult
var _area: Node3D
var _player: Player
var _fly: FlyCamera
var _tree: Tree
var _status: Label
var _flying := false


func _ready() -> void:
	_build_environment()
	_build_ui()
	_player = Player.new()
	_player.name = "Player"
	add_child(_player)
	_fly = FlyCamera.new()
	_fly.name = "FlyCamera"
	_fly.far = 2000.0
	add_child(_fly)
	_show(Gen.generate(Gen.default_inputs(area_seed, area_rect)), "Generated seed %d." % area_seed)


func _show(new_result: Gen.AreaResult, message: String) -> void:
	result = new_result
	if _area != null:
		_area.free()
	_area = SceneBuilder.build(result)
	add_child(_area)
	_player.global_position = SceneBuilder.spawn_point(result)
	_player.velocity = Vector3.ZERO
	_set_flying(false)
	_fill_outliner()
	var errors := Gen.validate_chair_path(result)
	var problems := PackedStringArray(result.diagnostics)
	problems.append_array(errors)
	_status.text = "%s\nBuilding %s, room %s, chair path %s.\n%s" % [
		message, result.selected_building_id, result.selected_room_id,
		"VALID" if errors.is_empty() else "INVALID", "\n".join(problems),
	]


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	match (event as InputEventKey).keycode:
		KEY_F:
			_set_flying(not _flying)
		KEY_F2:
			area_seed += 1
			_show(Gen.generate(Gen.default_inputs(area_seed, area_rect)), "Generated seed %d." % area_seed)
		KEY_F5:
			var error := SceneBuilder.export_area(result, export_rect, export_scene_path, export_state_path)
			_status.text = "Export %s -> %s + %s" % [error_string(error), ProjectSettings.globalize_path(export_scene_path), ProjectSettings.globalize_path(export_state_path)]
		KEY_F6:
			var state := WorldState.load_json(export_state_path)
			if state.is_empty():
				_status.text = "No exported state at %s (press F5 first)." % export_state_path
				return
			var before := Gen.serialize(result)
			var reloaded := WorldState.regenerate(state)
			if reloaded != null:
				_show(reloaded, "Reloaded exported state: data %s." % ("IDENTICAL" if Gen.serialize(reloaded) == before else "DIFFERENT"))


## Leaving fly mode is "Play From Here": the walker is dropped at the fly camera position.
func _set_flying(flying: bool) -> void:
	if flying and not _flying:
		_fly.global_transform = _player.get_view_camera().global_transform
		_fly.global_position += Vector3.UP * 2.0
	elif not flying and _flying:
		var spot := _fly.global_position
		var ground := Gen.terrain_height(result, Vector2(spot.x, spot.z)) + 1.2
		_player.global_position = Vector3(spot.x, maxf(spot.y, ground), spot.z)
		_player.rotation.y = _fly.rotation.y
		_player.velocity = Vector3.ZERO
	_flying = flying
	if not flying and _fly.is_look_active():
		_fly.set_look_active(false)
	# fly_camera.gd reacts to RMB even when not current; disable it while walking.
	_fly.process_mode = Node.PROCESS_MODE_INHERIT if flying else Node.PROCESS_MODE_DISABLED
	_fly.current = flying
	_player.set_control_enabled(not flying)


func _build_environment() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	light.shadow_enabled = true
	add_child(light)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.58, 0.72, 0.86)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.72, 0.75)
	environment.ambient_light_energy = 0.6
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := VBoxContainer.new()
	panel.position = Vector2(8.0, 8.0)
	panel.custom_minimum_size = Vector2(380.0, 560.0)
	layer.add_child(panel)
	var help := Label.new()
	help.text = "F fly/walk (exit fly = play from here) | WASD | Space | Shift | RMB look | Esc\nQ/E fly down/up | F2 new seed | F5 export | F6 reload export"
	panel.add_child(help)
	_tree = Tree.new()
	_tree.custom_minimum_size = Vector2(380.0, 380.0)
	_tree.focus_mode = Control.FOCUS_NONE  # keep F/F2/F5/F6 reaching _unhandled_input
	_tree.item_selected.connect(_on_item_selected)
	panel.add_child(_tree)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(380.0, 120.0)
	panel.add_child(_status)


func _fill_outliner() -> void:
	_tree.clear()
	var root := _tree.create_item()
	_tree.hide_root = true
	var items: Dictionary = {}
	for element in result.elements:
		var parent: TreeItem = items.get(element["parent"], root)
		var item := _tree.create_item(parent)
		item.set_text(0, "%s  %s  [%s]" % [element["kind"], element["label"], String(element["id"]).right(8)])
		item.set_metadata(0, element)
		item.collapsed = not (element["kind"] in ["area", "floor", "room"]) and element["id"] != String(result.selected_building_id)
		items[element["id"]] = item
	# Expand the ancestry of the selected building so the chair path is visible on open.
	var cursor: TreeItem = items.get(String(result.selected_building_id))
	while cursor != null:
		cursor.collapsed = false
		cursor = cursor.get_parent()


func _on_item_selected() -> void:
	var item := _tree.get_selected()
	if item == null:
		return
	var element: Dictionary = item.get_metadata(0)
	_status.text = "%s %s\nparent %s\nchunks %s\ncustom data %s" % [element["kind"], element["id"], element["parent"], element["chunks"], element["custom_data"]]
