class_name FoundationCapsulePlayer
extends CharacterBody3D

## Demo-only first-person capsule controller. It reads input and moves its own
## CharacterBody3D; it never mutates authoritative Foundation world data.

@export_range(0.1, 40.0, 0.1) var move_speed := 7.5
@export_range(1.0, 5.0, 0.1) var sprint_multiplier := 1.8
@export_range(0.2, 4.0, 0.05) var capsule_height := 1.8
@export_range(0.1, 1.0, 0.05) var capsule_radius := 0.35
@export_range(0.1, 100.0, 0.1) var ground_acceleration := 28.0
@export_range(0.1, 100.0, 0.1) var air_acceleration := 8.0
@export_range(0.1, 30.0, 0.1) var jump_velocity := 7.0
@export_range(0.0, 10.0, 0.1) var gravity_scale := 1.0
@export_range(0.0001, 0.02, 0.0001) var look_sensitivity := 0.0025
@export_range(0.1, 1.55, 0.01) var pitch_limit := 1.48

var _control_enabled := false
var _jump_was_down := false


func _physics_process(delta: float) -> void:
	var view_camera := get_view_camera()
	var accepts_input := (
		_control_enabled
		and view_camera != null
		and view_camera.current
		and not _text_input_has_focus()
	)
	var input_axis := Vector2.ZERO
	if accepts_input:
		input_axis = Vector2(
			float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		)
	var target_speed := move_speed
	if accepts_input and Input.is_key_pressed(KEY_SHIFT):
		target_speed *= sprint_multiplier
	var target_velocity := movement_direction(input_axis) * target_speed
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var acceleration := ground_acceleration if is_on_floor() else air_acceleration
	horizontal_velocity = horizontal_velocity.move_toward(target_velocity, acceleration * delta)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z

	var gravity_setting: Variant = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var gravity := float(gravity_setting) * gravity_scale
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	var jump_down := accepts_input and Input.is_key_pressed(KEY_SPACE)
	if jump_down and not _jump_was_down and is_on_floor():
		velocity.y = jump_velocity
	_jump_was_down = jump_down
	move_and_slide()


func _unhandled_input(event: InputEvent) -> void:
	if not _control_enabled:
		return
	var view_camera := get_view_camera()
	if view_camera == null or not view_camera.current or _text_input_has_focus():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		apply_look_delta((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.pressed and mouse_button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_set_mouse_captured(true)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			_set_mouse_captured(false)
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _control_enabled:
		_set_mouse_captured(false)


func movement_direction(input_axis: Vector2) -> Vector3:
	if input_axis == Vector2.ZERO:
		return Vector3.ZERO
	var planar_basis := Basis(Vector3.UP, rotation.y)
	return (planar_basis * Vector3(input_axis.x, 0.0, input_axis.y)).normalized()


func apply_look_delta(mouse_delta: Vector2) -> void:
	rotation.y -= mouse_delta.x * look_sensitivity
	rotation.x = 0.0
	rotation.z = 0.0
	var head := get_node_or_null("Head") as Node3D
	if head != null:
		head.rotation.x = clampf(
			head.rotation.x - mouse_delta.y * look_sensitivity,
			-pitch_limit,
			pitch_limit
		)
		head.rotation.y = 0.0
		head.rotation.z = 0.0


func set_control_enabled(enabled: bool, capture_mouse := true) -> void:
	_control_enabled = enabled
	_jump_was_down = false
	if not enabled:
		velocity.x = 0.0
		velocity.z = 0.0
		_set_mouse_captured(false)
	elif capture_mouse:
		_set_mouse_captured(true)


func get_view_camera() -> Camera3D:
	return get_node_or_null("Head/Camera3D") as Camera3D


func is_control_enabled() -> bool:
	return _control_enabled


func _set_mouse_captured(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _text_input_has_focus() -> bool:
	if not is_inside_tree():
		return false
	var focus_owner := get_viewport().gui_get_focus_owner()
	return focus_owner is LineEdit or focus_owner is TextEdit
