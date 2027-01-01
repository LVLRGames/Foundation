extends MarionetteAnimator3D

## The player's body: a character moved by the Marionette add-on. It watches the CharacterBody3D it is a
## child of and follows with its own limbs; it decides nothing about the motion.
## Tune the gait in style.tres, and the run, the jump and the swim strokes in character_motion.gd.

const Solver = preload("res://demo/character/character_solver.gd")
const Motion = preload("res://demo/character/character_motion.gd")

## From the middle of the player's capsule down to its soles.
const SOLES := 0.9
## How fast the body turns to where it walks.
const TURN := 11.0
## Seconds without ground before the character counts as falling: kerbs and stairs are no jumps.
const LEAVE := 0.1
## A foot can stand still under the body over this much ground, in metres.
const STANCE := 0.62
## The camera sees nothing of a head nearer than the first, and all of it from the second.
const HIDE := Vector2(1.05, 1.35)

## Level of the water around the player, or -INF.
var water_level := -INF

var _bones: Solver
var _motion: Motion
var _model: Node3D
var _meshes: Array[Node]
var _material: ShaderMaterial
var _yaw := 0.0
var _off_ground := 0.0


func _ready() -> void:
	_model = (load("res://demo/character/character_base_procedural.glb") as PackedScene).instantiate()
	_model.top_level = true
	add_child(_model)
	_meshes = _model.find_children("*", "MeshInstance3D", true, false)
	_material = ShaderMaterial.new()
	_material.shader = preload("res://demo/character/character.gdshader")
	_material.set_shader_parameter("picture", preload("res://demo/character/character_base_procedural_base_texture.png"))
	for mesh: MeshInstance3D in _meshes:
		mesh.material_override = _material
	var bones := _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	rig_profile = (load("res://demo/character/rig_profile.tres") as MarionetteRigProfile).duplicate()
	rig_profile.measure(bones)
	locomotion_style = (load("res://demo/character/style.tres") as MarionetteLocomotionStyle).duplicate()
	terrain_settings = preload("res://demo/character/terrain.tres")
	_motion = Motion.new()
	rules = [_motion]
	_bones = Solver.new()
	solver = _bones
	read_parent_character_body = false
	skeleton_path = get_path_to(bones)
	rig_validation_failed.connect(func(errors: PackedStringArray) -> void: push_error("; ".join(errors)))
	super()
	reset_motion()


func _physics_process(delta: float) -> void:
	var body := get_parent() as CharacterBody3D
	var velocity := body.velocity
	var ahead := Vector2(velocity.x, velocity.z)
	if ahead.length() > 0.6:
		_yaw = lerp_angle(_yaw, atan2(-ahead.x, -ahead.y), 1.0 - exp(-TURN * delta))
	_stand_on(body)
	_off_ground = 0.0 if body.is_on_floor() else _off_ground + delta
	_motion.water = water_level - global_position.y if water_level - body.global_position.y > -0.25 else -INF
	set_velocity(Vector3(velocity.x, body.velocity.y, velocity.z))
	set_grounded(_off_ground < LEAVE and body.velocity.y < 1.0 and _motion.water < 0.0)
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var look := -camera.global_basis.z
		_motion.gaze = Vector2(angle_difference(_yaw, atan2(-look.x, -look.z)), asin(clampf(look.y, -1.0, 1.0)))
	var stride := locomotion_style.stride_length(ahead.length(), rig_profile.metrics.leg_length)
	locomotion_style.planted_fraction = clampf(STANCE / stride, 0.2, 0.58)
	super(delta)


func _process(_delta: float) -> void:
	var body := get_parent() as CharacterBody3D
	# An elevator moves by the tick, so whoever stands in it does too.
	_bones.show(_model, 1.0 if body.get_platform_velocity().y != 0.0 else Engine.get_physics_interpolation_fraction())
	var camera := get_viewport().get_camera_3d()
	var shown := smoothstep(HIDE.x, HIDE.y, camera.global_position.distance_to(_bones.head())) if camera != null else 1.0
	_material.set_shader_parameter("shown", shown)
	for mesh: MeshInstance3D in _meshes:
		# Who looks through its eyes still has a shadow.
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shown <= 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Call this after the player was put somewhere else. They look where the player does.
func reset_motion() -> void:
	super()
	_yaw = (get_parent() as Node3D).global_rotation.y
	_stand_on(get_parent() as Node3D)
	_previous_world_position = global_position
	_motion.reset()
	_bones.jump()
	_off_ground = 0.0
	# The pose of the new place is there at once, also while the player is paused.
	_physics_process(get_physics_process_delta_time())
	_process(0.0)


func _stand_on(body: Node3D) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, _yaw), body.global_position + Vector3.DOWN * SOLES)
