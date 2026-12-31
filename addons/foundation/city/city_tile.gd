extends RefCounted

## Generates one tile of a streamed city as an ordinary AreaResult, so the city planner and builder
## work on it unchanged. Uses the Foundation generators as they are, with a profile per district.
## Node-free and safe to run on a worker thread.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Grounds = preload("res://addons/foundation/city/city_grounds.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Services = preload("res://addons/foundation/city/city_services.gd")
const Shapes = preload("res://addons/foundation/city/city_shapes.gd")


static func generate(region: Region, tile: Vector2i) -> Gen.AreaResult:
	var result := Gen.AreaResult.new()
	var zone := region.zone(tile)
	var district := region.district(tile)
	var facts: Dictionary = District.DISTRICTS.get(district, {})
	var density := region.density(tile)
	result.rect = Region.tile_rect(tile)
	result.terrain_origin = result.rect.position
	result.inputs = {
		"seed": FoundationSeed.derive(region.seed, StringName("city_tile:%d:%d" % [tile.x, tile.y])),
		"city_seed": region.seed, "tile": [tile.x, tile.y], "zone": String(zone), "district": String(district), "density": density,
	}
	var coordinates := Gen.coordinates_for_version(Gen.GENERATOR_VERSION)
	var metadata := FoundationWorldMetadata.new()
	metadata.seed = result.inputs["seed"]
	metadata.generator_version = Gen.GENERATOR_VERSION
	metadata.content_pack_version = Gen.CONTENT_PACK
	metadata.world_bounds = result.rect
	result.world = FoundationWorldData.new(metadata, coordinates)
	result.world.initialize_default_layers()
	result.world.initialize_partitions()
	result.terrain = _terrain(region, result.rect, coordinates)
	result.sampler = FoundationTerrainSampler.new(result.terrain)
	var streets := region.streets(tile)
	result.set_meta(&"streets", streets)
	result.set_meta(&"region", region)
	for street in streets:
		Gen._add_road(result, street["key"], street["a"], street["b"], FoundationRoadEdge.CLASS_COLLECTOR if street["avenue"] else FoundationRoadEdge.CLASS_LOCAL)
	if zone == Region.WILD:
		return result
	FoundationBlockExtractor.generate(result.world)
	FoundationParcelSubdivider.generate(result.world, _parcels(zone, density, facts))
	if region.has_river(tile):
		# Nobody owns the river.
		for parcel in result.world.get_parcels():
			if absf(region.river_side(parcel.centroid)) < Region.BANK:
				result.world.unregister_record(parcel.stable_id)
	Gen._reserve_parcel_right_of_way(result)
	_clear_roundabouts(result, region.roundabouts(tile))
	if region.radius > 0 and tile == region.cathedral_tile():
		Shapes.claim_cathedral(result, streets)
	for need: StringName in region.needs(tile):
		if Services.NEEDS[need].has("site"):
			Shapes.claim_site(result, streets, need)
	if district == &"country":
		Shapes.claim_farms(result, streets)
	FoundationBuildingGenerator.generate(result.world, _buildings(zone, density, facts))
	Shapes.apply(result, zone)
	Gen._settle_buildings(result)
	result.set_meta(&"plots", Grounds.choose_plots(result, streets, zone, density, facts))
	FoundationFacadeGenerator.generate(result.world, _facades(zone))
	return result


## Cuts the corners of the plots around a roundabout, square to the line from its centre.
static func _clear_roundabouts(result: Gen.AreaResult, rounds: Array[Vector2]) -> void:
	for spot in rounds:
		for parcel in result.world.get_parcels():
			var near := parcel.boundary[0]
			for index in parcel.boundary.size():
				var point := Geometry2D.get_closest_point_to_segment(spot, parcel.boundary[index], parcel.boundary[(index + 1) % parcel.boundary.size()])
				if point.distance_to(spot) < near.distance_to(spot):
					near = point
			if near.distance_to(spot) >= Region.ROUND + Gen.ROAD_VERGE + 0.1:
				continue
			var out := (near - spot).normalized()
			var edge := spot + out * (Region.ROUND + Gen.ROAD_VERGE + 0.3)
			var side := out.orthogonal() * 400.0
			var old := parcel.boundary
			var boundary := PackedVector2Array()
			for part in Geometry2D.intersect_polygons(old, PackedVector2Array([edge - side, edge + side, edge + side + out * 400.0, edge - side + out * 400.0])):
				if FoundationBlockRecord._signed_area(part) > FoundationBlockRecord._signed_area(boundary):
					boundary = part
			result.world.unregister_record(parcel.stable_id)
			if boundary.size() < 3:
				continue
			var mapped: Array[FoundationParcelFrontageReference] = []
			for source in parcel.frontage_references:
				var index := Gen._parallel_frontage_segment(old, boundary, source.parcel_boundary_segment_index)
				if index >= 0:
					var reference := FoundationParcelFrontageReference.from_dict(source.to_dict())
					reference.parcel_boundary_segment_index = index
					reference.frontage_length = minf(source.frontage_length, boundary[index].distance_to(boundary[(index + 1) % boundary.size()]))
					mapped.append(reference)
			parcel.set_boundary(boundary)
			parcel.set_frontage_references(mapped)
			parcel.primary_frontage_index = -1 if mapped.is_empty() else 0
			parcel.buildable = parcel.buildable and not mapped.is_empty()
			result.world.register_record(parcel)


static func _terrain(region: Region, rect: Rect2, coordinates: FoundationCoordinateSystem) -> FoundationTerrainData:
	var data := Gen.create_terrain_data(region.seed, Gen.GENERATOR_VERSION, rect, coordinates)
	var size := data.grid_cells + Vector2i.ONE
	var heights := PackedFloat32Array()
	heights.resize(size.x * size.y)
	var index := 0
	for y in range(size.y):
		for x in range(size.x):
			heights[index] = roundf(region.height_at(rect.position + Vector2(x, y) * data.cell_size) / data.height_step) * data.height_step
			index += 1
	data.vertex_heights = heights
	var wild := not region.is_city(Region.tile_at(rect.get_center()))
	index = 0
	for y in range(data.grid_cells.y):
		for x in range(data.grid_cells.x):
			var at := y * size.x + x
			var nw := heights[at]
			var ne := heights[at + 1]
			var sw := heights[at + size.x]
			var se := heights[at + size.x + 1]
			# The flatter diagonal folds the cell least.
			data.cell_diagonals[index] = FoundationTerrainData.TriangleDiagonal.NORTHWEST_SOUTHEAST if absf(nw - se) <= absf(ne - sw) else FoundationTerrainData.TriangleDiagonal.NORTHEAST_SOUTHWEST
			if wild and maxf(maxf(nw, ne), maxf(sw, se)) - minf(minf(nw, ne), minf(sw, se)) > 1.1 * data.cell_size:
				data.cell_surfaces[index] = FoundationTerrainSurface.Type.ROCK
			index += 1
	return data


static func _parcels(zone: StringName, density: float, facts: Dictionary) -> FoundationParcelGenerationProfile:
	var profile := FoundationParcelGenerationProfile.new()
	# Finer points and a wider tolerance than the defaults, or plots on slanted streets lose their
	# street front to rounding and stay empty.
	profile.point_quantization = 0.001
	profile.geometric_epsilon = 0.02
	match zone:
		Region.RESIDENTIAL:
			profile.preferred_frontage = lerpf(26.0, 19.0, density)
			profile.target_parcel_area = 640.0
		Region.COMMERCIAL:
			profile.preferred_frontage = 30.0
			profile.preferred_depth = 38.0
			profile.target_parcel_area = 1250.0
			profile.maximum_parcel_area = 3000.0
		Region.INDUSTRIAL:
			profile.preferred_frontage = 48.0
			profile.maximum_frontage = 72.0
			profile.preferred_depth = 48.0
			profile.maximum_depth = 64.0
			profile.target_parcel_area = 2300.0
			profile.maximum_parcel_area = 4600.0
		Region.ADMINISTRATIVE:
			profile.preferred_frontage = 38.0
			profile.preferred_depth = 40.0
			profile.maximum_depth = 60.0
			profile.target_parcel_area = 1500.0
			profile.maximum_parcel_area = 3600.0
	if facts.has("front"):
		profile.target_parcel_area *= facts["front"] / profile.preferred_frontage
		profile.maximum_parcel_area = maxf(profile.maximum_parcel_area, profile.target_parcel_area * 2.0)
		profile.preferred_frontage = facts["front"]
		profile.maximum_frontage = maxf(profile.maximum_frontage, facts["front"] * 1.4)
	return profile


static func _buildings(zone: StringName, density: float, facts: Dictionary) -> FoundationBuildingGenerationProfile:
	var profile := FoundationBuildingGenerationProfile.new()
	match zone:
		Region.RESIDENTIAL:
			profile.front_setback = 5.0
			profile.minimum_coverage_ratio = 0.24
			profile.maximum_coverage_ratio = 0.42
			profile.maximum_floor_count = 2 if density < 0.35 else 3
		Region.COMMERCIAL:
			# Room for the entrance and nothing more; the rest of the plot is built on.
			profile.front_setback = 3.2
			profile.corner_side_setback = 2.4
			profile.side_setback = 1.0
			profile.minimum_coverage_ratio = 0.62
			profile.maximum_coverage_ratio = 0.88
			profile.minimum_floor_count = 2 if density > 0.6 else 1
			profile.maximum_floor_count = 6 if density > 0.8 else 4
		Region.INDUSTRIAL:
			profile.front_setback = 9.0
			profile.minimum_coverage_ratio = 0.4
			profile.maximum_coverage_ratio = 0.6
			profile.maximum_floor_count = 2
		Region.ADMINISTRATIVE:
			profile.front_setback = 8.0
			profile.minimum_coverage_ratio = 0.35
			profile.maximum_coverage_ratio = 0.55
			profile.minimum_floor_count = 2
	if facts.has("cover"):
		profile.minimum_coverage_ratio = facts["cover"][0]
		profile.maximum_coverage_ratio = facts["cover"][1]
	if facts.has("floors"):
		profile.minimum_floor_count = facts["floors"][0]
		profile.maximum_floor_count = facts["floors"][1]
	profile.maximum_floor_count = mini(profile.maximum_floor_count, District.level()["floors"])
	# Where three floors are high, not every house has them.
	profile.minimum_floor_count = mini(profile.minimum_floor_count, maxi(1, profile.maximum_floor_count - int(District.level()["floors"] < 4)))
	return profile


static func _facades(zone: StringName) -> FoundationFacadeGenerationProfile:
	var profile := FoundationFacadeGenerationProfile.new()
	if zone in [Region.COMMERCIAL, Region.ADMINISTRATIVE]:
		profile.side_window_probability = 0.75
		profile.rear_window_probability = 0.6
	return profile
