extends Node3D

## World-to-chair first playable: Generate Area -> placeholders + outliner -> Play From Here -> Export.
## Controls: F fly/walk toggle (leaving fly mode drops the walker where the camera is),
## WASD move, Space jump, Shift sprint/boost, RMB look (walk: capture, Esc release; fly: hold),
## Q/E fly down/up, F2 regenerate with next seed, F5 export, F6 reload exported state.

const ChairPin = preload("res://addons/foundation/world_to_chair/chair_pin.gd")
const ViewportPick = preload("res://addons/foundation/world_to_chair/viewport_pick.gd")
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

var authored_state: Dictionary = {}
var result: Gen.AreaResult
var _area: Node3D
var _player: Player
var _fly: FlyCamera
var _tree: Tree
var _status: Label
var _flying := false
var _selection: MeshInstance3D
var _pin_button: Button
var _pin_x: SpinBox
var _pin_z: SpinBox
var _panel: VBoxContainer
var _pin_preview: Node3D
var _preview_status: Label
var _pin_preview_queued := false
var _outliner_rows: Dictionary = {}
var _pending_pick := Vector2.INF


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
	var startup := Gen.generate(Gen.default_inputs(area_seed, area_rect)) if authored_state.is_empty() else WorldState.regenerate(authored_state)
	_show(startup, "Generated seed %d." % area_seed)


func _show(new_result: Gen.AreaResult, message: String, selected_id := &"", preserve_view := false) -> void:
	_pending_pick = Vector2.INF
	_clear_pin_preview()
	if _selection != null:
		_selection.free()
		_selection = null
	result = new_result
	if _area != null:
		_area.free()
	_area = SceneBuilder.build(result)
	add_child(_area)
	if not preserve_view:
		_set_flying(false)
		_player.global_position = SceneBuilder.spawn_point(result)
		_player.velocity = Vector3.ZERO
	elif not _flying and not _walker_pose_safe(_player.global_position):
		_player.global_position = SceneBuilder.spawn_point(result)
		_player.velocity = Vector3.ZERO
		message += " Walking position moved to the ramp; the old spot was obstructed."
	_fill_outliner(selected_id)
	_queue_pin_preview()
	var errors := Gen.validate_chair_path(result)
	var problems := PackedStringArray(result.diagnostics)
	problems.append_array(errors)
	_status.text = "%s\nBuilding %s, room %s, chair path %s.\n%s" % [
		message, result.selected_building_id, result.selected_room_id,
		"VALID" if errors.is_empty() else "INVALID", "\n".join(problems),
	]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.double_click and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _panel.get_global_rect().has_point(event.position):
			_pending_pick = event.position
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	match (event as InputEventKey).keycode:
		KEY_F:
			_set_flying(not _flying)
		KEY_G:
			_focus_selected()
		KEY_F2:
			_pin_x.value = 0
			_pin_z.value = 0
			area_seed = int(result.inputs.get("seed", area_seed)) + 1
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
				_show(reloaded, "Reloaded exported state: data %s." % ("IDENTICAL" if Gen.serialize(reloaded) == before else "DIFFERENT"), reloaded.selected_building_id, reloaded.rect == result.rect and reloaded.inputs.get("seed") == result.inputs.get("seed"))


func _physics_process(_delta: float) -> void:
	if not _pending_pick.is_finite():
		return
	var position := _pending_pick
	_pending_pick = Vector2.INF
	_pick_viewport(position)


func _pick_viewport(position: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or result == null or _area == null:
		return
	var id := ViewportPick.pick(result, _area, camera.project_ray_origin(position), camera.project_ray_normal(position), _player.get_rid(), camera.far)
	var item: TreeItem = _outliner_rows.get(String(id))
	if item == null:
		return
	var parent := item.get_parent()
	while parent != null:
		parent.collapsed = false
		parent = parent.get_parent()
	item.select(0)
	_on_item_selected()
	_tree.scroll_to_item.call_deferred(item, true)



## Leaving fly mode is "Play From Here": the walker is dropped at the fly camera position.
func _set_flying(flying: bool) -> void:
	if flying and not _flying:
		_fly.global_transform = _player.get_view_camera().global_transform
		_fly.global_position += Vector3.UP * 2.0
	elif not flying and _flying:
		var spot := _fly.global_position
		var ground := Gen.terrain_height(result, Vector2(spot.x, spot.z)) + 1.2
		_player.global_position = Vector3(spot.x, maxf(spot.y, ground), spot.z)
		_player.align_view(_fly.rotation.y, _fly.rotation.x)
		if not _walker_pose_safe(_player.global_position):
			_player.global_position = SceneBuilder.spawn_point(result)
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
	light.rotation_degrees = Vector3(-36.0, 35.0, 0.0)
	light.shadow_enabled = true
	add_child(light)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.58, 0.72, 0.86)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.72, 0.75)
	environment.ambient_light_energy = 0.38
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := VBoxContainer.new()
	_panel = panel
	panel.position = Vector2(8.0, 8.0)
	panel.custom_minimum_size = Vector2(380.0, 560.0)
	layer.add_child(panel)
	var help := Label.new()
	help.text = "F fly/walk (exit fly = play from here) | WASD | Space | Shift | RMB look | Esc\nQ/E fly down/up | F2 new seed | F5 export | F6 reload export\nOutliner double-click/G: focus | Viewport double-click: select\nEnter/Esc: leave offsets or release the pointer"
	panel.add_child(help)
	_tree = Tree.new()
	_tree.custom_minimum_size = Vector2(380.0, 380.0)
	_tree.focus_mode = Control.FOCUS_NONE  # keep F/F2/F5/F6 reaching _unhandled_input
	_tree.item_selected.connect(_on_item_selected)
	_tree.item_activated.connect(_focus_selected)
	panel.add_child(_tree)
	_build_pin_controls(panel)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(380.0, 120.0)
	panel.add_child(_status)


func _build_pin_controls(panel: VBoxContainer) -> void:
	var offsets := HBoxContainer.new()
	panel.add_child(offsets)
	_pin_x = _pin_offset(offsets, "X")
	_pin_z = _pin_offset(offsets, "Z")
	_pin_button = Button.new()
	_pin_button.name = "MoveAndPinButton"
	_pin_button.text = "Move & Pin"
	_pin_button.focus_mode = Control.FOCUS_NONE
	_pin_button.disabled = true
	_pin_button.pressed.connect(_move_selected_and_pin)
	offsets.add_child(_pin_button)
	var actions := HBoxContainer.new()
	panel.add_child(actions)
	var regenerate := Button.new()
	regenerate.name = "RegenerateSameAreaButton"
	regenerate.text = "Regenerate Same Area"
	regenerate.focus_mode = Control.FOCUS_NONE
	regenerate.pressed.connect(_regenerate_same_area)
	actions.add_child(regenerate)
	var street := Button.new()
	street.name = "WalkFromStreetButton"
	street.text = "Walk from Street"
	street.focus_mode = Control.FOCUS_NONE
	street.pressed.connect(_walk_from_street)
	actions.add_child(street)
	_preview_status = Label.new()
	_preview_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_preview_status)


func _pin_offset(parent: HBoxContainer, axis: String) -> SpinBox:
	var label := Label.new()
	label.text = axis
	parent.add_child(label)
	var offset := SpinBox.new()
	offset.name = "PinOffset" + axis
	offset.min_value = -256.0
	offset.max_value = 256.0
	offset.step = 0.25
	offset.suffix = " m"
	offset.custom_minimum_size.x = 99.0
	parent.add_child(offset)
	offset.get_line_edit().text_changed.connect(_offset_text_changed)
	offset.get_line_edit().text_submitted.connect(_offset_text_submitted)
	offset.value_changed.connect(_offset_value_changed)
	return offset


func _move_selected_and_pin() -> void:
	var item := _tree.get_selected()
	if item == null or not item.get_metadata(0) is Dictionary:
		return
	var element: Dictionary = item.get_metadata(0)
	var id := StringName(element["id"])
	_pin_x.apply()
	_pin_z.apply()
	_release_offset_focus()
	var pin := ChairPin.move_and_pin(result, id, Vector2(_pin_x.value, _pin_z.value))
	if not pin.success:
		_status.text = pin.message
		return
	_pin_x.value = 0
	_pin_z.value = 0
	_show(result, "Building moved and pinned. Regenerate Same Area or export to keep it.", id, true)


func _regenerate_same_area() -> void:
	_release_offset_focus()
	var rebuilt := WorldState.regenerate(WorldState.capture(result))
	if rebuilt != null:
		var pinned := rebuilt.world.get_override_for_target(rebuilt.selected_building_id) != null
		_show(rebuilt, "Regenerated the same seed with the pin." if pinned else "Regenerated the same seed.", rebuilt.selected_building_id, true)


func _walk_from_street() -> void:
	_release_offset_focus()
	var point := ChairPin.street_point(result, Gen.get_selected_building(result), result.ramp)
	if point == Vector2.INF:
		_status.text = "No clear street start was found for this entrance."
		return
	var bottom: Vector3 = result.ramp["bottom"]
	_set_flying(false)
	_player.global_position = Vector3(point.x, Gen.terrain_height(result, point) + 1.2, point.y)
	_player.face_point(bottom)
	_player.velocity = Vector3.ZERO
	_status.text = "Street start. Walk toward the entrance ramp and follow the room outline to the chair."



func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and _panel != null and not _panel.get_global_rect().has_point(event.position):
		_release_offset_focus()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_release_offset_focus()


func _release_offset_focus() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and (_pin_x != null and focus == _pin_x.get_line_edit() or _pin_z != null and focus == _pin_z.get_line_edit()):
		focus.release_focus()


func _offset_text_submitted(_text: String) -> void:
	_release_offset_focus.call_deferred()
	_queue_pin_preview()


func _offset_value_changed(_value: float) -> void:
	# Spin buttons apply a value immediately; don't leave the inner LineEdit focused.
	_release_offset_focus.call_deferred()
	_queue_pin_preview()


func _offset_text_changed(_text: String) -> void:
	_queue_pin_preview()


func _queue_pin_preview() -> void:
	if not _pin_preview_queued:
		_pin_preview_queued = true
		_update_pin_preview.call_deferred()


func _clear_pin_preview() -> void:
	if _pin_preview != null:
		_pin_preview.free()
		_pin_preview = null


func _offset_value(offset: SpinBox) -> float:
	var text := offset.get_line_edit().text.strip_edges().trim_suffix("m").strip_edges()
	if not text.is_valid_float():
		return NAN
	return clampf(snappedf(text.to_float(), offset.step), offset.min_value, offset.max_value)


func _update_pin_preview() -> void:
	_pin_preview_queued = false
	_clear_pin_preview()
	var row := _tree.get_selected()
	if result == null or row == null or _pin_button.disabled:
		_preview_status.text = "Select the chair building to preview an X/Z move."
		return
	var delta := Vector2(_offset_value(_pin_x), _offset_value(_pin_z))
	if not delta.is_finite():
		_preview_status.text = "Enter numeric X and Z offsets."
		return
	if delta.is_zero_approx():
		_preview_status.text = "Yellow = current building. Change X/Z for a placement preview."
		return
	var draft := ChairPin.proposal(result, result.selected_building_id, delta)
	var error := String(draft["error"])
	_preview_status.text = "Cyan = proposed placement; Move & Pin applies it." if error.is_empty() else "Red = blocked: " + error
	if draft.has("building"):
		_pin_preview = SceneBuilder.build_pin_ghost(draft["building"], draft["ramp"], error.is_empty())
		add_child(_pin_preview)


func _walker_pose_safe(pose: Vector3) -> bool:
	var xz := Vector2(pose.x, pose.z)
	if not result.rect.has_point(xz) or pose.y - Player.CAPSULE_HEIGHT * 0.5 < Gen.terrain_height(result, xz) - 0.15:
		return false
	for building in result.world.get_buildings():
		if not building.world_bounds.grow(Player.CAPSULE_RADIUS).has_point(xz):
			continue
		if pose.y - Player.CAPSULE_HEIGHT * 0.5 > building.base_elevation + building.height:
			continue
		if building.stable_id != result.selected_building_id:
			if Geometry2D.is_point_in_polygon(xz, building.footprint):
				return false
			continue
		if pose.y - Player.CAPSULE_HEIGHT * 0.5 < building.base_elevation - 0.10 and Geometry2D.is_point_in_polygon(xz, building.footprint):
			return false
		for i in range(building.footprint.size()):
			var a := building.footprint[i]
			var b := building.footprint[(i + 1) % building.footprint.size()]
			if xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, a, b)) < Player.CAPSULE_RADIUS + SceneBuilder.WALL_THICKNESS * 0.5:
				return false
	return true



func _fill_outliner(selected_id := &"") -> void:
	_tree.clear()
	_pin_button.disabled = true
	var root := _tree.create_item()
	_tree.hide_root = true
	_outliner_rows.clear()
	var items := _outliner_rows
	for element in result.elements:
		var parent: TreeItem = items.get(element["parent"], root)
		var item := _tree.create_item(parent)
		item.set_text(0, "%s  %s  [%s]" % [element["kind"], element["label"], String(element["id"]).right(8)])
		item.set_metadata(0, element)
		if element["kind"] == "building" and StringName(element["id"]) == result.selected_building_id and result.world.get_override_for_target(result.selected_building_id) != null:
			item.set_text(0, item.get_text(0) + "  (pinned)")
		item.collapsed = not (element["kind"] in ["area", "floor", "room"]) and element["id"] != String(result.selected_building_id)
		items[element["id"]] = item
	# Road edges are outliner-only entries; the generated/save format is unchanged.
	var area_row: TreeItem = items.get("area", root)
	for road in result.world.get_road_edges():
		var row := _tree.create_item(area_row)
		var id := String(road.stable_id)
		row.set_text(0, "road  %s  [%s]" % [road.road_class, id.right(8)])
		var chunks: Array = []
		for chunk in road.owning_chunks:
			chunks.append({"x": chunk.x, "y": chunk.y})
		row.set_metadata(0, {"id": id, "kind": "road", "parent": "area", "chunks": chunks, "custom_data": result.custom_data.get(id, {})})
		items[id] = row
	# Expand the ancestry of the selected building so the chair path is visible on open.
	var cursor: TreeItem = items.get(String(result.selected_building_id))
	while cursor != null:
		cursor.collapsed = false
		cursor = cursor.get_parent()
	var keep_selected: TreeItem = items.get(String(selected_id))
	if keep_selected != null:
		keep_selected.select(0)
		_on_item_selected()


func _on_item_selected() -> void:
	_release_offset_focus()
	_queue_pin_preview()
	var item := _tree.get_selected()
	if item == null or not item.get_metadata(0) is Dictionary:
		return
	var element: Dictionary = item.get_metadata(0)
	_pin_button.disabled = element["kind"] != "building" or StringName(element["id"]) != result.selected_building_id
	_highlight_bounds(SceneBuilder.element_bounds(result, element))
	_status.text = "%s %s\nparent %s\nchunks %s\ncustom data %s" % [element["kind"], element["id"], element["parent"], element["chunks"], element["custom_data"]]


func _highlight_bounds(bounds: AABB) -> void:
	if _selection != null:
		_selection.free()
	_selection = MeshInstance3D.new()
	_selection.name = "OutlinerHighlight"
	_selection.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_selection)
	if not bounds.has_volume():
		return
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.albedo_color = Color(1.0, 0.86, 0.13)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	var box := bounds.grow(0.08)
	for i in range(8):
		for axis in [1, 2, 4]:
			if (i & int(axis)) == 0:
				mesh.surface_add_vertex(box.get_endpoint(i))
				mesh.surface_add_vertex(box.get_endpoint(i | int(axis)))
	mesh.surface_end()
	_selection.mesh = mesh


## Look down from free space; never teleport the active walking body into geometry.
func _focus_selected() -> void:
	var item := _tree.get_selected()
	if item == null or not item.get_metadata(0) is Dictionary:
		return
	var element: Dictionary = item.get_metadata(0)
	var bounds := SceneBuilder.element_bounds(result, element)
	if not bounds.has_volume():
		return
	_highlight_bounds(bounds)
	_set_flying(true)
	var target := bounds.get_center()
	var span := maxf(bounds.size.x, maxf(bounds.size.z, bounds.size.y))
	var retreat := clampf(span * 1.3, 2.8, 750.0)
	var position_xz := Vector2(target.x, target.z) + Vector2(0.56, 0.83) * retreat
	var altitude := Gen.terrain_height(result, position_xz) + 2.0
	for building in result.world.get_buildings():
		if building.world_bounds.grow(1.0).has_point(position_xz):
			altitude = maxf(altitude, building.base_elevation + building.height + 2.0)
	_fly.global_position = Vector3(position_xz.x, maxf(target.y + retreat, altitude), position_xz.y)
	_fly.look_at(target)
