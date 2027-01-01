extends RefCounted

## Minimal Node-free furniture placement nested under an interior room.
## No class_name on purpose: headless --script runs may not have a refreshed global class cache.

const FORMAT_VERSION := 1

var stable_id: StringName
var kind: StringName = &"chair"
var parent_room_id: StringName
var parent_building_id: StringName
var floor_index := 0
## Transform relative to the parent room frame (see area_generator.gd room_transform()).
var local_transform := Transform3D.IDENTITY
var size := Vector3.ONE
var asset_ref := ""
var owning_chunk := Vector2i.ZERO


func to_dict() -> Dictionary:
	return {
		"format_version": FORMAT_VERSION,
		"stable_id": String(stable_id),
		"kind": String(kind),
		"parent_room_id": String(parent_room_id),
		"parent_building_id": String(parent_building_id),
		"floor_index": floor_index,
		"local_transform": var_to_str(local_transform),
		"size": {"x": size.x, "y": size.y, "z": size.z},
		"asset_ref": asset_ref,
		"owning_chunk": {"x": owning_chunk.x, "y": owning_chunk.y},
	}
# ponytail: no from_dict; furniture is regenerated from the world state, never loaded.
