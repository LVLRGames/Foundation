class_name FoundationCityRuntimeBuildResult
extends RefCounted

## Disposable summary of one renderer-dependent city projection build.

var success := true
var message := ""
var road_count := 0
var building_count := 0
var road_triangle_count := 0
var building_triangle_count := 0
var collision_triangle_count := 0
var terrain_chunk_count := 0
var errors := PackedStringArray()
var road_mesh: ArrayMesh
var building_mesh: ArrayMesh
var building_collision_faces := PackedVector3Array()

var road_record_count: int:
	get:
		return road_count
	set(value):
		road_count = value

var building_record_count: int:
	get:
		return building_count
	set(value):
		building_count = value

var building_collision_triangle_count: int:
	get:
		return collision_triangle_count
	set(value):
		collision_triangle_count = value

var diagnostics: PackedStringArray:
	get:
		return errors


func fail(reason: String) -> FoundationCityRuntimeBuildResult:
	success = false
	message = reason
	errors.append(reason)
	return self


func add_diagnostic(value: String) -> void:
	errors.append(value)
