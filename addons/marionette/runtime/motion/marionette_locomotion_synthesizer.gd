class_name MarionetteLocomotionSynthesizer
extends RefCounted

var phase: float = 0.0
var total_distance: float = 0.0
var previous_velocity := Vector3.ZERO
var previous_grounded: bool = true
var landing_energy: float = 0.0
var _lean_spring := MarionetteSpring.new()
var _crouch_spring := MarionetteSpring.new()
var _landing_spring := MarionetteSpring.new()


func reset() -> void:
	phase = 0.0
	total_distance = 0.0
	previous_velocity = Vector3.ZERO
	previous_grounded = true
	landing_energy = 0.0
	_lean_spring.reset()
	_crouch_spring.reset()
	_landing_spring.reset()


func advance(intent: MarionetteMotionIntent, style: MarionetteLocomotionStyle, metrics: MarionetteBodyMetrics,
		velocity: Vector3, grounded: bool, distance_travelled: float, crouch_target: float, delta: float) -> void:
	var dt := clampf(delta, 0.0001, 0.25)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var speed := horizontal.length()
	var acceleration := (velocity - previous_velocity) / dt
	acceleration = MarionetteMath.clamp_vector_length(acceleration, 50.0)
	var gait := style.gait_blend(speed)
	var stride := style.stride_length(speed, metrics.leg_length)
	if grounded and speed > 0.025:
		var phase_delta := maxf(distance_travelled, 0.0) / stride
		phase = MarionetteMath.wrap_phase(phase + phase_delta)
		total_distance += maxf(distance_travelled, 0.0)
	intent.phase = phase
	intent.gait_blend = gait
	intent.stride_scale = stride / maxf(metrics.leg_length, 0.01)
	intent.speed = speed
	intent.velocity = velocity
	intent.acceleration = acceleration
	intent.grounded = grounded
	if horizontal.length_squared() > 0.0025:
		intent.facing = horizontal.normalized()
	var crouch_value := _crouch_spring.step_scalar(clampf(crouch_target, 0.0, 1.0), style.crouch_frequency, dt)
	intent.crouch = clampf(crouch_value, 0.0, 1.15)
	if grounded and not previous_grounded:
		landing_energy = clampf(maxf(-previous_velocity.y, 0.0) / 9.0, 0.0, 1.0)
		_landing_spring.value.x = landing_energy
	landing_energy = maxf(_landing_spring.step_scalar(0.0, 3.2, dt), 0.0)
	var phase_angle := phase * TAU
	var moving_weight := clampf(speed / maxf(style.walk_speed, 0.01), 0.0, 1.0)
	_build_limbs(intent, style, metrics, moving_weight, gait, phase_angle, grounded)
	var bounce_amount := lerpf(style.walk_bounce, style.run_bounce, gait) * moving_weight
	# Two support pulses per stride create contact compression followed by a
	# smaller rebound. This responds to gait/contact rather than arbitrary bob.
	var contact_pulse := pow(absf(cos(phase_angle)), 6.0) if grounded else 0.0
	var supported := maxf(intent.left_contact, intent.right_contact)
	var bounce := lerpf(bounce_amount * 0.28, -bounce_amount, contact_pulse) * supported
	var compression := intent.crouch * style.crouch_depth + landing_energy * style.landing_compression
	# Leave a small knee bend in the neutral pose instead of asking every rig
	# to reach beyond its measured leg length.
	var standing_height := metrics.leg_length * 0.94 / maxf(metrics.hip_height, 0.01)
	var hip_sway := sin(phase_angle) * 0.055 * moving_weight
	intent.pelvis_position = Vector3(hip_sway, standing_height + bounce - compression, 0.0)
	var local_accel := intent.world_anchor.basis.inverse() * acceleration
	var lean_target := Vector3(local_accel.z, 0.0, -local_accel.x) * style.acceleration_lean
	lean_target = MarionetteMath.clamp_vector_length(lean_target, style.maximum_lean)
	var lean := _lean_spring.step(lean_target, style.lean_frequency, dt)
	var gait_twist := sin(phase_angle) * lerpf(0.045, 0.085, gait) * moving_weight
	intent.pelvis_rotation = Quaternion(Vector3.UP, gait_twist) * Quaternion.from_euler(lean)
	intent.chest_rotation = Quaternion(Vector3.UP, -gait_twist * 1.45) * Quaternion.from_euler(lean * 0.45)
	previous_velocity = velocity
	previous_grounded = grounded


func _build_limbs(intent: MarionetteMotionIntent, style: MarionetteLocomotionStyle, metrics: MarionetteBodyMetrics,
		moving: float, gait: float, _angle: float, grounded: bool) -> void:
	# The stance foot must travel backward by exactly the root distance covered
	# during the planted fraction. Matching those distances keeps contact and
	# swing endpoints continuous when the world-space lock releases.
	var cycle_length_norm := lerpf(style.walk_stride_in_legs, style.run_stride_in_legs, gait)
	var stride_norm := cycle_length_norm * style.planted_fraction
	var lift_norm := lerpf(style.walk_step_height, style.run_step_height, gait)
	var width := style.stance_width
	var left_trajectory := _foot_trajectory(intent.phase, style.planted_fraction, stride_norm, lift_norm, moving)
	var right_trajectory := _foot_trajectory(intent.phase + 0.5, style.planted_fraction, stride_norm, lift_norm, moving)
	intent.left_foot_position = Vector3(-width, left_trajectory.y, left_trajectory.z)
	intent.right_foot_position = Vector3(width, right_trajectory.y, right_trajectory.z)
	intent.left_contact = 1.0 if left_trajectory.x > 0.5 else 0.0
	intent.right_contact = 1.0 if right_trajectory.x > 0.5 else 0.0
	intent.left_foot_rotation = _swing_foot_rotation(intent.phase, style.planted_fraction, moving)
	intent.right_foot_rotation = _swing_foot_rotation(intent.phase + 0.5, style.planted_fraction, moving)
	if not grounded:
		intent.left_contact = 0.0
		intent.right_contact = 0.0
		var air_tuck := clampf(absf(intent.velocity.y) / 8.0, 0.0, 1.0)
		intent.left_foot_position.y = 0.2 + 0.22 * air_tuck
		intent.right_foot_position.y = 0.2 + 0.22 * air_tuck
	intent.left_hand_position = _hand_pose(intent.phase, style, true, moving)
	intent.right_hand_position = _hand_pose(intent.phase + 0.5, style, false, moving)
	intent.left_hand_position.y -= intent.crouch * 0.18
	intent.right_hand_position.y -= intent.crouch * 0.18


## Returns (contact_weight, lift, local_z). Local forward is Godot -Z.
func _foot_trajectory(raw_phase: float, planted_fraction: float, stride: float, lift: float, moving: float) -> Vector3:
	var foot_phase := MarionetteMath.wrap_phase(raw_phase)
	var duty := clampf(planted_fraction, 0.2, 0.85)
	var half_stride := stride * 0.5 * moving
	if foot_phase < duty:
		var stance_t := foot_phase / duty
		var smooth_t := stance_t * stance_t * (3.0 - 2.0 * stance_t)
		# A planted world foot appears to travel from front (-Z) to back (+Z)
		# relative to the moving body.
		return Vector3(1.0, 0.0, lerpf(-half_stride, half_stride, smooth_t))
	var swing_t := (foot_phase - duty) / maxf(1.0 - duty, 0.001)
	var smooth_swing := swing_t * swing_t * (3.0 - 2.0 * swing_t)
	var local_z := lerpf(half_stride, -half_stride, smooth_swing)
	var height := sin(swing_t * PI) * lift * moving
	return Vector3(0.0, maxf(height, 0.0), local_z)


func _hand_pose(raw_phase: float, style: MarionetteLocomotionStyle, is_left: bool, moving: float) -> Vector3:
	var side := -1.0 if is_left else 1.0
	# Keep the arm mostly extended at the pass instead of folding the hand up
	# against the chest. Reach keys rise slightly to describe a pendulum arc.
	var pass_position := Vector3(side * 0.72, 1.05, 0.0)
	if style.pass_pose:
		pass_position = style.pass_pose.left_hand_position if is_left else style.pass_pose.right_hand_position
	var authored_reach := 0.55
	var reach_y := pass_position.y + 0.035
	if style.reach_pose:
		var authored := style.reach_pose.left_hand_position if is_left else style.reach_pose.right_hand_position
		authored_reach = maxf(absf(authored.z), 0.3)
		reach_y = maxf(authored.y, pass_position.y + 0.06)
	var amplitude := authored_reach * style.arm_swing
	# Four semantic keys per arm: back reach -> pass -> forward reach -> pass.
	# The opposite arm samples half a cycle later.
	var back_reach := Vector3(pass_position.x, reach_y, amplitude)
	var forward_reach := Vector3(pass_position.x, reach_y, -amplitude)
	var sampled := _sample_four_pose(back_reach, pass_position, forward_reach, pass_position, raw_phase)
	return pass_position.lerp(sampled, moving)


func _sample_four_pose(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, raw_phase: float) -> Vector3:
	var keys: Array[Vector3] = [p0, p1, p2, p3]
	var scaled := MarionetteMath.wrap_phase(raw_phase) * 4.0
	var index := int(floorf(scaled)) % 4
	var t: float = scaled - floorf(scaled)
	return MarionetteMath.catmull_rom(keys[posmod(index - 1, 4)], keys[index], keys[(index + 1) % 4], keys[(index + 2) % 4], t)


func _swing_foot_rotation(raw_phase: float, planted_fraction: float, moving: float) -> Quaternion:
	var foot_phase := MarionetteMath.wrap_phase(raw_phase)
	var duty := clampf(planted_fraction, 0.2, 0.85)
	if foot_phase < duty:
		return Quaternion.IDENTITY
	var swing_t := (foot_phase - duty) / maxf(1.0 - duty, 0.001)
	var toe_lift := sin(swing_t * PI) * deg_to_rad(12.0) * moving
	return Quaternion(Vector3.RIGHT, toe_lift)
