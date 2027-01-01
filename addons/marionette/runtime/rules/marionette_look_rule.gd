class_name MarionetteLookRule
extends MarionetteMotionRule

@export var target_path: NodePath
@export_range(0.0, 90.0, 1.0) var maximum_yaw_degrees: float = 75.0
@export_range(0.0, 80.0, 1.0) var maximum_pitch_degrees: float = 55.0


func modify(intent: MarionetteMotionIntent, context: Dictionary) -> void:
	var owner_node: Node3D = context.get("owner")
	if owner_node == null:
		return
	var target := owner_node.get_node_or_null(target_path) as Node3D
	if target:
		intent.look_target = target.global_position

