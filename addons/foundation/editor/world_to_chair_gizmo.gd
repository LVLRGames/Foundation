@tool
extends EditorNode3DGizmoPlugin


func _init() -> void:
	create_material("bounds", Color(0.17, 0.9, 0.96))


func _get_gizmo_name() -> String:
	return "Foundation Building"


func _has_gizmo(node: Node3D) -> bool:
	return node.has_meta("foundation_native_building")


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var draft := gizmo.get_node_3d().get_node_or_null("DraftBounds") as MeshInstance3D
	var box := draft.mesh as BoxMesh if draft != null else null
	if box == null:
		return
	var bounds := box.get_aabb()
	var lines := PackedVector3Array()
	for index in range(8):
		for bit in [1, 2, 4]:
			if (index & bit) == 0:
				lines.append(bounds.get_endpoint(index))
				lines.append(bounds.get_endpoint(index | bit))
	gizmo.add_lines(lines, get_material("bounds", gizmo), false)
	gizmo.add_collision_triangles(box.generate_triangle_mesh())
