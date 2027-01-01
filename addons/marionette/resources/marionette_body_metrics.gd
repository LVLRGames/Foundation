class_name MarionetteBodyMetrics
extends Resource

@export var height: float = 1.8
@export var hip_height: float = 0.95
@export var leg_length: float = 0.9
@export var arm_length: float = 0.72
@export var torso_length: float = 0.55
@export var hip_width: float = 0.32
@export var shoulder_width: float = 0.42


func sanitize() -> void:
	height = maxf(height, 0.05)
	hip_height = maxf(hip_height, 0.02)
	leg_length = maxf(leg_length, 0.02)
	arm_length = maxf(arm_length, 0.02)
	torso_length = maxf(torso_length, 0.02)
	hip_width = maxf(hip_width, 0.01)
	shoulder_width = maxf(shoulder_width, 0.01)


func body_to_metres(normalized: Vector3) -> Vector3:
	return Vector3(normalized.x * hip_width, normalized.y * hip_height, normalized.z * leg_length)


func metres_to_body(metres: Vector3) -> Vector3:
	return Vector3(metres.x / maxf(hip_width, 0.001), metres.y / maxf(hip_height, 0.001), metres.z / maxf(leg_length, 0.001))


func limb_to_metres(normalized: Vector3, is_arm: bool) -> Vector3:
	var length := arm_length if is_arm else leg_length
	var width := shoulder_width if is_arm else hip_width
	return Vector3(normalized.x * width, normalized.y * length, normalized.z * length)

