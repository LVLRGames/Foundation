extends CharacterBody3D

## Demo-only capsule, in first person or with a character seen from behind. Ported from
## Foundation-playable-city demo/capsule_player.gd (FoundationCapsulePlayer); builds its own
## collision/head/camera so no extra .tscn is needed.
## Reads input and moves itself; never mutates Foundation world data.

const ViewCamera = preload("res://demo/character/view_camera.gd")
const Character = preload("res://demo/character/character.gd")

@export_range(0.1, 40.0, 0.1) var move_speed := 6.0
@export_range(1.0, 5.0, 0.1) var sprint_multiplier := 1.8
@export_range(0.1, 100.0, 0.1) var ground_acceleration := 28.0
@export_range(0.1, 100.0, 0.1) var air_acceleration := 8.0
@export_range(0.1, 30.0, 0.1) var jump_velocity := 6.0
@export_range(0.0001, 0.02, 0.0001) var look_sensitivity := 0.0025

const CAPSULE_HEIGHT := 1.8
const CAPSULE_RADIUS := 0.35
const PITCH_LIMIT := 1.48

## Level of the water where the player is; they swim when it reaches their waist.
var water_level := -INF
## Shows the character from behind. It is made when it is first needed.
var third_person := false:
	set(value):
		third_person = value
		if value and _character == null:
			_character = Character.new()
			_character.name = "Character"
			add_child(_character)
		_camera.from_behind = value

var _control_enabled := false
var _jump_was_down := false
var _head: Node3D
var _camera: ViewCamera
var _character: Character


func _init() -> void:
	collision_mask = 1
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	var shape := CapsuleShape3D.new()
	shape.radius = CAPSULE_RADIUS
	shape.height = CAPSULE_HEIGHT
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	add_child(collision)
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0.0, 0.58, 0.0)
	add_child(_head)
	_camera = ViewCamera.new()
	_camera.name = "Camera3D"
	_head.add_child(_camera)


func _physics_process(delta: float) -> void:
	var accepts_input := _control_enabled and _camera.current
	var axis := Vector2.ZERO
	if accepts_input:
		axis = Vector2(
			float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		)
	var speed := move_speed * (sprint_multiplier if accepts_input and Input.is_key_pressed(KEY_SHIFT) else 1.0)
	var depth := water_level - global_position.y
	var swimming := depth > -0.25
	if swimming:
		speed *= 0.6
	var target := Vector3.ZERO
	if axis != Vector2.ZERO:
		target = (Basis(Vector3.UP, rotation.y) * Vector3(axis.x, 0.0, axis.y)).normalized() * speed
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(target, (ground_acceleration if is_on_floor() else air_acceleration) * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if swimming and velocity.y <= 2.5:
		# Floats with the head above the water.
		velocity.y = move_toward(velocity.y, clampf((depth - 0.35) * 4.0, -2.0, 2.5), 25.0 * delta)
	elif not is_on_floor():
		velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0
	var jump_down := accepts_input and Input.is_key_pressed(KEY_SPACE)
	if jump_down and not _jump_was_down and (is_on_floor() or swimming):
		# Out of the water that is enough to climb a quay.
		velocity.y = 8.8 if swimming else jump_velocity
	_jump_was_down = jump_down
	if _character != null:
		_character.water_level = water_level
	move_and_slide()


func _unhandled_input(event: InputEvent) -> void:
	if not _control_enabled or not _camera.current:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		rotation.y -= motion.relative.x * look_sensitivity
		_head.rotation.x = clampf(_head.rotation.x - motion.relative.y * look_sensitivity, -PITCH_LIMIT, PITCH_LIMIT)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_set_mouse_captured(true)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		_set_mouse_captured(false)
		get_viewport().set_input_as_handled()


func set_control_enabled(enabled: bool) -> void:
	_control_enabled = enabled
	set_physics_process(enabled)
	_jump_was_down = false
	_camera.current = enabled
	if not enabled:
		velocity = Vector3.ZERO
		_set_mouse_captured(false)


func align_view(yaw: float, pitch: float) -> void:
	rotation.y = yaw
	_head.rotation.x = clampf(pitch, -PITCH_LIMIT, PITCH_LIMIT)


func face_point(point: Vector3) -> void:
	var delta := point - global_position
	if Vector2(delta.x, delta.z).length_squared() > 0.000001:
		rotation.y = atan2(-delta.x, -delta.z)
	_head.rotation.x = 0.0


## Call this after moving the player somewhere else, so that neither limbs nor camera travel there.
func reset_motion() -> void:
	if not is_inside_tree():
		return
	reset_physics_interpolation()
	_camera.jump()
	if _character != null:
		_character.reset_motion()


func get_view_camera() -> Camera3D:
	return _camera


func capture_mouse() -> void:
	_set_mouse_captured(true)


func _set_mouse_captured(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
