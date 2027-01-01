class_name MarionetteRigDefinition
extends Resource

@export var definition_id: StringName = &"humanoid_biped"
@export var required_semantics: Array[StringName] = [
	&"pelvis", &"chest", &"head",
	&"left_upper_leg", &"left_lower_leg", &"left_foot",
	&"right_upper_leg", &"right_lower_leg", &"right_foot",
	&"left_upper_arm", &"left_lower_arm", &"left_hand",
	&"right_upper_arm", &"right_lower_arm", &"right_hand",
]
@export var optional_semantics: Array[StringName] = [&"root", &"upper_chest", &"neck", &"left_toes", &"right_toes"]

