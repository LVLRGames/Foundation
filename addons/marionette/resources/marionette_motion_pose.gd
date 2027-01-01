class_name MarionetteMotionPose
extends Resource

@export var pose_name: StringName = &"pose"
@export var pelvis_position := Vector3(0.0, 1.0, 0.0)
@export var pelvis_rotation := Quaternion.IDENTITY
@export var chest_rotation := Quaternion.IDENTITY
@export var head_rotation := Quaternion.IDENTITY
@export var left_foot_position := Vector3(-0.5, 0.0, 0.0)
@export var right_foot_position := Vector3(0.5, 0.0, 0.0)
@export var left_foot_rotation := Quaternion.IDENTITY
@export var right_foot_rotation := Quaternion.IDENTITY
@export var left_hand_position := Vector3(-0.7, 1.05, 0.0)
@export var right_hand_position := Vector3(0.7, 1.05, 0.0)
@export_range(0.0, 1.0) var crouch: float = 0.0


func blend_to(other: MarionetteMotionPose, weight: float) -> MarionetteMotionPose:
	var output := duplicate() as MarionetteMotionPose
	if other == null:
		return output
	var t := clampf(weight, 0.0, 1.0)
	output.pelvis_position = pelvis_position.lerp(other.pelvis_position, t)
	output.left_foot_position = left_foot_position.lerp(other.left_foot_position, t)
	output.right_foot_position = right_foot_position.lerp(other.right_foot_position, t)
	output.left_hand_position = left_hand_position.lerp(other.left_hand_position, t)
	output.right_hand_position = right_hand_position.lerp(other.right_hand_position, t)
	output.pelvis_rotation = MarionetteMath.shortest_slerp(pelvis_rotation, other.pelvis_rotation, t)
	output.chest_rotation = MarionetteMath.shortest_slerp(chest_rotation, other.chest_rotation, t)
	output.head_rotation = MarionetteMath.shortest_slerp(head_rotation, other.head_rotation, t)
	output.left_foot_rotation = MarionetteMath.shortest_slerp(left_foot_rotation, other.left_foot_rotation, t)
	output.right_foot_rotation = MarionetteMath.shortest_slerp(right_foot_rotation, other.right_foot_rotation, t)
	output.crouch = lerpf(crouch, other.crouch, t)
	return output
