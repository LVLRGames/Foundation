class_name MarionetteAnimator3D
extends Node3D

signal motion_pose_updated(intent: MarionetteMotionIntent)
signal rig_validation_failed(errors: PackedStringArray)

@export_group("Rig")
@export var skeleton_path: NodePath
@export var rig_profile: MarionetteRigProfile
@export var locomotion_style: MarionetteLocomotionStyle
@export_group("Integration")
@export var read_parent_character_body: bool = true
@export var animation_enabled: bool = true
## Disable only the built-in humanoid solver when another rig adapter consumes
## `motion_pose_updated`. Motion synthesis, terrain sampling and rules continue.
@export var solve_skeleton: bool = true
@export_group("Environment")
@export var terrain_settings: MarionetteTerrainSettings
@export var rules: Array[MarionetteMotionRule] = []
@export_group("Debug")
@export var debug_enabled: bool = false

var intent := MarionetteMotionIntent.new()
var synthesizer := MarionetteLocomotionSynthesizer.new()
var terrain_sampler := MarionetteTerrainSampler.new()
var solver := MarionetteSolverAdapter.new()
var supplied_velocity := Vector3.ZERO
var supplied_ground_velocity := Vector3.ZERO
var supplied_grounded: bool = true
var supplied_crouch: float = 0.0
var supplied_facing := Vector3.FORWARD
var supplied_move_intent := Vector3.ZERO
var _previous_world_position := Vector3.ZERO
var _skeleton: Skeleton3D


func _ready() -> void:
	locomotion_style = locomotion_style if locomotion_style else MarionetteLocomotionStyle.new()
	terrain_settings = terrain_settings if terrain_settings else MarionetteTerrainSettings.new()
	_previous_world_position = global_position
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	if solve_skeleton and _skeleton and rig_profile:
		var errors := solver.bind(_skeleton, rig_profile)
		if not errors.is_empty():
			rig_validation_failed.emit(errors)


func _physics_process(delta: float) -> void:
	if not animation_enabled:
		return
	var velocity := supplied_velocity
	var grounded := supplied_grounded
	var host := get_parent() as CharacterBody3D
	if read_parent_character_body and host:
		velocity = host.velocity
		grounded = host.is_on_floor()
	var current := global_position
	var movement := current - _previous_world_position
	var ground_distance := Vector2(movement.x, movement.z).length()
	if movement.length() > 10.0:
		ground_distance = 0.0
		terrain_sampler.reset()
	intent.world_anchor = global_transform
	synthesizer.advance(intent, locomotion_style, _metrics(), velocity - supplied_ground_velocity,
		grounded, ground_distance, supplied_crouch, delta)
	if supplied_facing.length_squared() > 0.001 and intent.speed < 0.05:
		intent.facing = supplied_facing.normalized()
	if get_world_3d() and terrain_settings.enabled:
		var excluded: Array[RID] = []
		if host:
			excluded.append(host.get_rid())
		terrain_sampler.apply(intent, _metrics(), terrain_settings, get_world_3d().direct_space_state, excluded)
	intent.active_rules.clear()
	var context := {"owner": self, "metrics": _metrics(), "delta": delta, "terrain": terrain_sampler}
	for rule in rules:
		if rule and rule.enabled:
			rule.modify(intent, context)
			intent.active_rules.append(rule.rule_name())
	if solve_skeleton:
		solver.solve(intent)
	motion_pose_updated.emit(intent)
	_previous_world_position = current


func set_velocity(value: Vector3) -> void:
	supplied_velocity = value if value.is_finite() else Vector3.ZERO


func set_grounded(value: bool, ground_velocity: Vector3 = Vector3.ZERO) -> void:
	supplied_grounded = value
	supplied_ground_velocity = ground_velocity if ground_velocity.is_finite() else Vector3.ZERO


func set_facing_intent(value: Vector3) -> void:
	if value.is_finite() and value.length_squared() > 0.0001:
		supplied_facing = value.normalized()


func set_move_intent(value: Vector3) -> void:
	supplied_move_intent = value if value.is_finite() else Vector3.ZERO


func set_crouch(amount: float) -> void:
	supplied_crouch = clampf(amount, 0.0, 1.0)


func notify_jump() -> void:
	supplied_grounded = false


func reset_motion() -> void:
	synthesizer.reset()
	terrain_sampler.reset()
	_previous_world_position = global_position


func bind_rig(target_skeleton: Skeleton3D, profile: MarionetteRigProfile) -> PackedStringArray:
	_skeleton = target_skeleton
	rig_profile = profile
	var errors := solver.bind(_skeleton, rig_profile) if solve_skeleton else rig_profile.validate(_skeleton)
	if not errors.is_empty():
		rig_validation_failed.emit(errors)
	return errors


func _metrics() -> MarionetteBodyMetrics:
	if rig_profile and rig_profile.metrics:
		return rig_profile.metrics
	return MarionetteBodyMetrics.new()
