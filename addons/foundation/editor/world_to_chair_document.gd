@tool
extends Node3D

## Optional: the addon also ships without the repository's demo folder, so never preload this.
const DEMO_PATH := "res://demo/world_to_chair_demo.tscn"
const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const State = preload("res://addons/foundation/world_to_chair/world_state.gd")
const Builder = preload("res://addons/foundation/world_to_chair/area_scene_builder.gd")

@export_storage var authored_state: Dictionary = {}


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if ResourceLoader.exists(DEMO_PATH):
		var demo: Node = (load(DEMO_PATH) as PackedScene).instantiate()
		demo.set("authored_state", authored_state)
		add_child(demo)
		return
	var result: Gen.AreaResult = Gen.generate(Gen.default_inputs()) if authored_state.is_empty() else State.regenerate(authored_state)
	if result != null:
		add_child(Builder.build(result))
