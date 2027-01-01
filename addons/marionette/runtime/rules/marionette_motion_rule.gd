class_name MarionetteMotionRule
extends Resource

@export var enabled: bool = true
@export_range(0.0, 1.0, 0.01) var influence: float = 1.0


func rule_name() -> StringName:
	return StringName(get_script().resource_path.get_file().get_basename())


func modify(_intent: MarionetteMotionIntent, _context: Dictionary) -> void:
	pass

