@tool
extends EditorPlugin

var _dock: Control


func _enter_tree() -> void:
	add_custom_type("MarionetteAnimator3D", "Node3D", preload("res://addons/marionette/runtime/core/marionette_animator_3d.gd"), null)
	_dock = preload("res://addons/marionette/editor/rig_profile_dock.gd").new()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)


func _exit_tree() -> void:
	if _dock:
		remove_control_from_docks(_dock)
		_dock.queue_free()
	remove_custom_type("MarionetteAnimator3D")

