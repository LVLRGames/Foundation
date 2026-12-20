@tool
extends Node3D

const Demo = preload("res://demo/world_to_chair_demo.tscn")

@export_storage var authored_state: Dictionary = {}


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var demo := Demo.instantiate()
	demo.authored_state = authored_state
	add_child(demo)
