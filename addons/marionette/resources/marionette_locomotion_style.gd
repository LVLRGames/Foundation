class_name MarionetteLocomotionStyle
extends Resource

@export_group("Speed and stride")
@export_range(0.1, 20.0, 0.1) var walk_speed: float = 2.4
@export_range(0.2, 30.0, 0.1) var run_speed: float = 6.5
@export_range(0.2, 3.0, 0.01) var walk_stride_in_legs: float = 1.05
@export_range(0.2, 3.0, 0.01) var run_stride_in_legs: float = 1.55
@export_group("Pose shape")
@export_range(0.0, 1.0, 0.01) var stance_width: float = 0.55
@export_range(0.0, 1.0, 0.01) var walk_step_height: float = 0.12
@export_range(0.0, 1.0, 0.01) var run_step_height: float = 0.22
@export_range(0.0, 1.0, 0.01) var walk_bounce: float = 0.025
@export_range(0.0, 1.0, 0.01) var run_bounce: float = 0.07
@export_range(0.0, 2.0, 0.01) var arm_swing: float = 0.75
@export_range(0.0, 1.0, 0.01) var planted_fraction: float = 0.58
@export_group("Response")
@export_range(0.1, 20.0, 0.1) var facing_frequency: float = 6.0
@export_range(0.1, 20.0, 0.1) var lean_frequency: float = 4.0
@export_range(0.0, 0.2, 0.001) var acceleration_lean: float = 0.035
@export_range(0.0, 0.8, 0.01) var maximum_lean: float = 0.32
@export_range(0.1, 20.0, 0.1) var crouch_frequency: float = 5.0
@export_range(0.0, 1.0, 0.01) var crouch_depth: float = 0.35
@export_range(0.0, 1.0, 0.01) var landing_compression: float = 0.28
@export_group("Optional authoring poses")
@export var idle_pose: MarionetteMotionPose
@export var reach_pose: MarionetteMotionPose
@export var pass_pose: MarionetteMotionPose
@export var contact_pose: MarionetteMotionPose
@export var airborne_pose: MarionetteMotionPose


func stride_length(speed: float, leg_length: float) -> float:
	var blend := gait_blend(speed)
	return maxf(0.05, lerpf(walk_stride_in_legs, run_stride_in_legs, blend) * maxf(leg_length, 0.05))


func gait_blend(speed: float) -> float:
	return clampf((speed - walk_speed) / maxf(run_speed - walk_speed, 0.01), 0.0, 1.0)

