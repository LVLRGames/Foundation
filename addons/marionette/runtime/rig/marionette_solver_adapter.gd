class_name MarionetteSolverAdapter
extends RefCounted

var skeleton: Skeleton3D
var profile: MarionetteRigProfile
var bone_indices: Dictionary = {}
var targets: Dictionary = {}
var modifiers: Array[SkeletonModifier3D] = []


func bind(target_skeleton: Skeleton3D, target_profile: MarionetteRigProfile) -> PackedStringArray:
	_clear_runtime_nodes()
	skeleton = target_skeleton
	profile = target_profile
	bone_indices.clear()
	if skeleton == null or profile == null:
		return PackedStringArray(["A Skeleton3D and RigProfile are required"])
	var errors := profile.validate(skeleton)
	if not errors.is_empty():
		return errors
	for semantic in profile.bones:
		bone_indices[semantic] = skeleton.find_bone(profile.bone(semantic))
	_create_limb(&"left_leg", &"left_upper_leg", &"left_lower_leg", &"left_foot")
	_create_limb(&"right_leg", &"right_upper_leg", &"right_lower_leg", &"right_foot")
	_create_limb(&"left_arm", &"left_upper_arm", &"left_lower_arm", &"left_hand")
	_create_limb(&"right_arm", &"right_upper_arm", &"right_lower_arm", &"right_hand")
	return errors


func solve(intent: MarionetteMotionIntent) -> void:
	if skeleton == null or profile == null:
		return
	# Core body rotations remain rest-relative and intentionally conservative;
	# limb effectors are exposed through target transforms for native IK nodes.
	_set_rotation(&"pelvis", intent.pelvis_rotation)
	_set_rotation(&"chest", intent.chest_rotation)
	var metrics := profile.metrics
	_set_target(&"left_leg", metrics.limb_to_metres(intent.left_foot_position, false), intent.left_foot_rotation,
		intent.left_knee_pole, metrics.leg_length)
	_set_target(&"right_leg", metrics.limb_to_metres(intent.right_foot_position, false), intent.right_foot_rotation,
		intent.right_knee_pole, metrics.leg_length)
	_set_target(&"left_arm", metrics.limb_to_metres(intent.left_hand_position, true), Quaternion.IDENTITY,
		intent.left_elbow_pole, metrics.arm_length)
	_set_target(&"right_arm", metrics.limb_to_metres(intent.right_hand_position, true), Quaternion.IDENTITY,
		intent.right_elbow_pole, metrics.arm_length)


func _set_rotation(semantic: StringName, rotation: Quaternion) -> void:
	var index: int = int(bone_indices.get(semantic, -1))
	if index >= 0 and rotation.is_finite():
		skeleton.set_bone_pose_rotation(index, rotation)


func _create_limb(chain_name: StringName, root_semantic: StringName, middle_semantic: StringName, end_semantic: StringName) -> void:
	if [root_semantic, middle_semantic, end_semantic].any(func(key: StringName) -> bool: return int(bone_indices.get(key, -1)) < 0):
		return
	var target := Marker3D.new()
	target.name = "Marionette_%s_Target" % chain_name
	skeleton.add_child(target)
	var pole := Marker3D.new()
	pole.name = "Marionette_%s_Pole" % chain_name
	skeleton.add_child(pole)
	var ik := TwoBoneIK3D.new()
	ik.name = "Marionette_%s_IK" % chain_name
	skeleton.add_child(ik)
	ik.set_setting_count(1)
	ik.set_root_bone_name(0, profile.bone(root_semantic))
	ik.set_middle_bone_name(0, profile.bone(middle_semantic))
	ik.set_end_bone_name(0, profile.bone(end_semantic))
	ik.set_target_node(0, ik.get_path_to(target))
	ik.set_pole_node(0, ik.get_path_to(pole))
	targets[chain_name] = {"target": target, "pole": pole}
	modifiers.append(ik)


func _set_target(chain_name: StringName, position: Vector3, rotation: Quaternion, pole_direction: Vector3, chain_length: float) -> void:
	if not targets.has(chain_name):
		return
	var nodes: Dictionary = targets[chain_name]
	var target: Marker3D = nodes.target
	var pole: Marker3D = nodes.pole
	target.transform = Transform3D(Basis(rotation), position)
	pole.position = position + MarionetteMath.safe_direction(pole_direction, Vector3.FORWARD) * maxf(chain_length * 0.6, 0.1)


func _clear_runtime_nodes() -> void:
	for data in targets.values():
		if data is Dictionary:
			var target: Node = data.get("target")
			var pole: Node = data.get("pole")
			if is_instance_valid(target):
				target.queue_free()
			if is_instance_valid(pole):
				pole.queue_free()
	for modifier in modifiers:
		if is_instance_valid(modifier):
			modifier.queue_free()
	targets.clear()
	modifiers.clear()


static func clamp_effector(root: Vector3, target: Vector3, chain_length: float, maximum_extension: float = 0.985) -> Vector3:
	var direction := target - root
	var maximum := maxf(chain_length * clampf(maximum_extension, 0.01, 1.0), 0.001)
	if direction.length_squared() <= maximum * maximum:
		return target
	return root + MarionetteMath.safe_direction(direction) * maximum
