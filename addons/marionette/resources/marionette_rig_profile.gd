class_name MarionetteRigProfile
extends Resource

@export_group("Identity")
@export var profile_name: String = "Humanoid"
@export var rig_definition: MarionetteRigDefinition
@export_group("Semantic bone mappings")
@export var bones: Dictionary = {}
@export var twist_bones: Dictionary = {}
@export_group("Conventions")
@export var model_forward := Vector3.FORWARD
@export var model_up := Vector3.UP
@export var left_foot_rotation := Quaternion.IDENTITY
@export var right_foot_rotation := Quaternion.IDENTITY
@export var left_knee_pole := Vector3.FORWARD
@export var right_knee_pole := Vector3.FORWARD
@export var left_elbow_pole := Vector3.BACK
@export var right_elbow_pole := Vector3.BACK
@export_group("Measured proportions")
@export var metrics: MarionetteBodyMetrics = MarionetteBodyMetrics.new()


func bone(semantic: StringName) -> StringName:
	return StringName(bones.get(semantic, ""))


## Converts canonical Marionette space (right +X, up +Y, forward -Z) into
## this model's authored local axes. It is identity for a Godot-native rig.
func body_space_basis() -> Basis:
	var up := MarionetteMath.safe_direction(model_up, Vector3.UP)
	var forward := MarionetteMath.safe_direction(model_forward, Vector3.FORWARD)
	forward = MarionetteMath.safe_direction(forward - up * forward.dot(up), Vector3.FORWARD)
	var right := MarionetteMath.safe_direction(forward.cross(up), Vector3.RIGHT)
	return Basis(right, up, -forward).orthonormalized()


func validate(skeleton: Skeleton3D = null) -> PackedStringArray:
	var errors := PackedStringArray()
	var definition := rig_definition
	if definition == null:
		definition = MarionetteRigDefinition.new()
	for semantic in definition.required_semantics:
		var mapped := bone(semantic)
		if mapped.is_empty():
			errors.append("Missing required mapping: %s" % semantic)
		elif skeleton and skeleton.find_bone(mapped) < 0:
			errors.append("Bone '%s' mapped to %s does not exist" % [mapped, semantic])
	if metrics == null:
		errors.append("Body metrics are missing")
	return errors


func measure(skeleton: Skeleton3D) -> bool:
	if skeleton == null:
		return false
	var pelvis := skeleton.find_bone(bone(&"pelvis"))
	var head := skeleton.find_bone(bone(&"head"))
	var left_thigh := skeleton.find_bone(bone(&"left_upper_leg"))
	var left_foot := skeleton.find_bone(bone(&"left_foot"))
	var right_thigh := skeleton.find_bone(bone(&"right_upper_leg"))
	var left_upper_arm := skeleton.find_bone(bone(&"left_upper_arm"))
	var left_hand := skeleton.find_bone(bone(&"left_hand"))
	var right_upper_arm := skeleton.find_bone(bone(&"right_upper_arm"))
	if [pelvis, head, left_thigh, left_foot, right_thigh, left_upper_arm, left_hand, right_upper_arm].has(-1):
		return false
	var pelvis_pos := skeleton.get_bone_global_rest(pelvis).origin
	var head_pos := skeleton.get_bone_global_rest(head).origin
	var l_thigh_pos := skeleton.get_bone_global_rest(left_thigh).origin
	var r_thigh_pos := skeleton.get_bone_global_rest(right_thigh).origin
	var l_arm_pos := skeleton.get_bone_global_rest(left_upper_arm).origin
	var r_arm_pos := skeleton.get_bone_global_rest(right_upper_arm).origin
	metrics = metrics.duplicate() if metrics else MarionetteBodyMetrics.new()
	metrics.hip_height = maxf(absf(pelvis_pos.y), 0.02)
	metrics.height = maxf(head_pos.y + metrics.hip_height * 0.2, metrics.hip_height)
	metrics.leg_length = maxf(l_thigh_pos.distance_to(skeleton.get_bone_global_rest(left_foot).origin), 0.02)
	metrics.arm_length = maxf(l_arm_pos.distance_to(skeleton.get_bone_global_rest(left_hand).origin), 0.02)
	metrics.torso_length = maxf(pelvis_pos.distance_to((l_arm_pos + r_arm_pos) * 0.5), 0.02)
	metrics.hip_width = maxf(l_thigh_pos.distance_to(r_thigh_pos), 0.01)
	metrics.shoulder_width = maxf(l_arm_pos.distance_to(r_arm_pos), 0.01)
	metrics.sanitize()
	return true
