class_name MarionetteHandOverrideRule
extends MarionetteMotionRule

@export_enum("Left", "Right") var side: int = 0
@export var target_path: NodePath


func modify(intent: MarionetteMotionIntent, context: Dictionary) -> void:
	var owner_node: Node3D = context.get("owner")
	var target := owner_node.get_node_or_null(target_path) as Node3D if owner_node else null
	if target == null:
		return
	var local_target := intent.world_anchor.affine_inverse() * target.global_position
	var metrics: MarionetteBodyMetrics = context.get("metrics")
	var normalized := metrics.metres_to_body(local_target) if metrics else local_target
	if side == 0:
		intent.left_hand_position = intent.left_hand_position.lerp(normalized, influence)
	else:
		intent.right_hand_position = intent.right_hand_position.lerp(normalized, influence)

