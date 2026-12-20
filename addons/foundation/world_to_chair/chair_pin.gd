extends RefCounted

## Authoring slice for the furnished building. Phase 11 persists only the building
## override; matching interior and facade records are derived from it on replay.
const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")


static func move_and_pin(result: Gen.AreaResult, building_id: StringName, delta: Vector2) -> FoundationAuthoringResult:
	var rejected := FoundationAuthoringResult.new()
	rejected.target_record_id = building_id
	var preview := proposal(result, building_id, delta)
	if not String(preview["error"]).is_empty():
		return rejected.fail(String(preview["error"]))
	var proposed: FoundationBuildingRecord = preview["building"]
	# Godot's JSON loader normalizes custom numeric metadata. Use the same
	# normalization for the live override so the derived fingerprint matches a reload.
	var durable: Dictionary = JSON.parse_string(FoundationSpatialRecordCodec.canonical_json(proposed.to_dict()))
	var applied := result.authoring.apply_override(result.world, building_id, durable, "Pin chair building within its parcel")
	if applied.success:
		var issue := reconcile(result)
		if not issue.is_empty():
			return applied.fail(issue)
	return applied


## Build a transient placement, using exactly the same rules as pinning it.
static func proposal(result: Gen.AreaResult, building_id: StringName, delta: Vector2) -> Dictionary:
	if building_id == &"" or building_id != result.selected_building_id:
		return {"error": "Select the building that contains the chair."}
	if not delta.is_finite() or delta.length_squared() < 0.000001:
		return {"error": "Enter a nonzero X or Z move."}
	var original := Gen.get_selected_building(result)
	var source := result.world.get_interior_for_building(building_id)
	if original == null or source == null:
		return {"error": "The selected building has no editable interior."}
	var data := FoundationSpatialRecordCodec.translate_record_data(original.to_dict(), delta)
	var proposed := FoundationBuildingRecord.from_dict(data)
	proposed.base_elevation = Gen.ground_elevation_for_building(result, proposed)
	var preview := {"error": _site_error(result, proposed), "building": proposed, "ramp": {}}
	if not String(preview["error"]).is_empty():
		return preview
	var moved := _moved_interior(source, proposed)
	var floor := moved.get_floor(result.selected_floor_index)
	if floor == null or floor.get_room(result.selected_room_id) == null:
		preview["error"] = "The selected room could not be relocated."
		return preview
	var ramp := Gen.entry_ramp_for(result, proposed, floor)
	preview["ramp"] = ramp
	if not Gen.entry_safe_for(result, proposed, ramp):
		preview["error"] = "The moved entrance would have an unsafe or obstructed ramp."
	elif street_point(result, proposed, ramp) == Vector2.INF:
		preview["error"] = "The moved entrance would lose its clear approach from the street."
	return preview



## Keep the chosen building, room and furniture identities and local chair transform.
static func reconcile(result: Gen.AreaResult) -> String:
	var building := Gen.get_selected_building(result)
	if building == null:
		return ""
	var source := result.world.get_interior_for_building(building.stable_id)
	if source == null or result.world.get_override_for_target(building.stable_id) == null:
		return ""
	var delta := _displacement(source, building)
	var height_delta := building.base_elevation - source.source_base_elevation
	var fingerprint := FoundationSpatialRecordCodec.fingerprint(building.to_dict())
	if delta.is_zero_approx() and is_zero_approx(height_delta) and source.source_building_fingerprint == fingerprint:
		return ""
	var moved := _moved_interior(source, building)
	moved.source_building_fingerprint = fingerprint
	_refresh_ownership(result, moved)
	result.world.register_record(moved)
	for facade in result.world.get_facades():
		if facade.parent_id != building.stable_id:
			continue
		var moved_facade := FoundationFacadeRecord.from_dict(FoundationSpatialRecordCodec.translate_record_data(facade.to_dict(), delta))
		moved_facade.base_elevation = building.base_elevation
		_refresh_ownership(result, moved_facade)
		result.world.register_record(moved_facade)
	var floor := moved.get_floor(result.selected_floor_index)
	if floor == null:
		return "Pinned building no longer has the selected floor."
	var room := floor.get_room(result.selected_room_id)
	if room == null:
		return "Pinned building no longer has the selected room."
	result.room_transform = Gen.room_transform(room.label_point, floor.elevation, building.orientation_degrees)
	for chair in result.furniture:
		var frame := Gen.furniture_world_transform(result, chair)
		chair.owning_chunk = result.world.coordinate_system.world_to_chunk(frame.origin)
	result.ramp = Gen.entry_ramp_for(result, building, floor)
	Gen.rebuild_elements(result)
	return ""


static func _displacement(source: FoundationInteriorRecord, building: FoundationBuildingRecord) -> Vector2:
	return building.footprint[0] - source.source_footprint[0]


static func _moved_interior(source: FoundationInteriorRecord, building: FoundationBuildingRecord) -> FoundationInteriorRecord:
	var delta := _displacement(source, building)
	var moved := FoundationInteriorRecord.from_dict(FoundationSpatialRecordCodec.translate_record_data(source.to_dict(), delta))
	var height_delta := building.base_elevation - source.source_base_elevation
	moved.source_base_elevation = building.base_elevation
	for floor in moved.floors:
		floor.elevation += height_delta
	moved.refresh_metrics()
	return moved


static func _refresh_ownership(result: Gen.AreaResult, record: FoundationSpatialRecord) -> void:
	var coordinates := result.world.coordinate_system
	record.set_owning_chunks(coordinates.world_bounds_to_chunks(record.world_bounds))
	var regions: Array[Vector2i] = []
	for chunk in record.owning_chunks:
		var region := coordinates.chunk_to_region(chunk)
		if region not in regions:
			regions.append(region)
	record.set_owning_regions(regions)


static func _site_error(result: Gen.AreaResult, proposed: FoundationBuildingRecord) -> String:
	if Gen.overlaps_road(proposed.footprint, Gen.road_polygons(result)):
		return "The move overlaps road pavement."
	var lot := result.world.get_record(proposed.parent_id) as FoundationParcelRecord
	if lot == null:
		return "The original parcel is missing."
	for outside in Geometry2D.clip_polygons(proposed.footprint, lot.boundary):
		if absf(FoundationBlockRecord._signed_area(outside)) > 0.005:
			return "The building must stay wholly inside its original parcel."
	for other in result.world.get_buildings():
		if other.stable_id == proposed.stable_id or not proposed.world_bounds.intersects(other.world_bounds):
			continue
		for overlap in Geometry2D.intersect_polygons(proposed.footprint, other.footprint):
			if absf(FoundationBlockRecord._signed_area(overlap)) > 0.005:
				return "The move overlaps another building."
	return ""


## Find a pavement start reached from the apron without a building in the way.
static func street_point(result: Gen.AreaResult, building: FoundationBuildingRecord, ramp: Dictionary) -> Vector2:
	if building == null or ramp.is_empty():
		return Vector2.INF
	var top: Vector3 = ramp["top"]
	var bottom: Vector3 = ramp["bottom"]
	var direction := Vector2(bottom.x - top.x, bottom.z - top.z).normalized()
	var apron := Vector2(bottom.x, bottom.z) + direction * 1.2
	var best := Vector2.INF
	var best_distance := INF
	for road in result.world.get_road_edges():
		for i in range(road.route_points.size() - 1):
			var a := Vector2(road.route_points[i].x, road.route_points[i].z)
			var b := Vector2(road.route_points[i + 1].x, road.route_points[i + 1].z)
			var point := Geometry2D.get_closest_point_to_segment(apron, a, b)
			var distance := apron.distance_to(point)
			if distance >= best_distance or distance < 0.5 or (point - apron).dot(direction) < 0.0 or not result.rect.has_point(point):
				continue
			if not _clear_approach(result, building, apron, point):
				continue
			best = point
			best_distance = distance
	return best


static func _clear_approach(result: Gen.AreaResult, proposed: FoundationBuildingRecord, a: Vector2, b: Vector2) -> bool:
	var across := (b - a).normalized().orthogonal() * 0.42
	var corridor := PackedVector2Array([a - across, b - across, b + across, a + across])
	var bounds := FoundationBlockRecord._bounds_for_boundary(corridor)
	if not Geometry2D.intersect_polygons(corridor, proposed.footprint).is_empty():
		return false
	for building in result.world.get_buildings():
		if building.stable_id == proposed.stable_id or not building.world_bounds.intersects(bounds):
			continue
		if not Geometry2D.intersect_polygons(corridor, building.footprint).is_empty():
			return false
	return true
