extends RefCounted

## Houses that share their side walls: terraces, and rows of shops with or without a car park in front. `plan`
## picks stretches of a street and cuts their plots to the width of such houses, `build` gives the houses one
## front line and lets them meet, `blind` takes the windows out of the walls between them.
## A district says how in "rows": the "share" of its streets, how "wide" and "deep" a house is, how often a row is
## of one design ("same"). "malls" is how many rows of shops behind a car park a tile has.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Shapes = preload("res://addons/foundation/city/city_shapes.gd")

## Behind every row stays this much yard, and a mall has this much car park before its pavement.
const YARD := 4.0
const LOT := 16.5
const MALL_WALK := 3.6
const SHALLOW := 8.5
## Ground for a mall with its car park.
const MALLS := [Vector2(50.0, 38.0), Vector2(38.0, 38.0), Vector2(38.0, 33.0)]
const SHOP := Vector2(12.5, 14.0)


## The rows of a tile: {"units": [[plot, frame, width]], "deep", "same", "mall", "key"}. The frame has its origin at
## the left end of the plot's front, x along the street and y into the plot.
static func plan(result: Gen.AreaResult, streets: Array[Dictionary], facts: Dictionary) -> Array[Dictionary]:
	var rows := _malls(result, streets, facts.get("malls", 0) if District.level()["motor"] else 0)
	var spec: Dictionary = facts.get("rows", {})
	var share: float = spec.get("share", 0.0) * District.level().get("rows", 1.0)
	if share <= 0.0:
		return rows
	var taken: Dictionary = result.get_meta(&"sites", {}).duplicate()
	taken[result.get_meta(&"cathedral", {}).get("parcel", &"")] = true
	for row in rows:
		for unit: Array in row["units"]:
			taken[unit[0].stable_id] = true
	var plots: Array[Array] = []
	for parcel: FoundationParcelRecord in Gen._sorted(result.world.get_parcels()):
		if taken.has(parcel.stable_id) or not parcel.buildable or parcel.primary_frontage_index < 0:
			continue
		var side := parcel.frontage_references[parcel.primary_frontage_index].parcel_boundary_segment_index
		var a := parcel.boundary[side]
		var b := parcel.boundary[(side + 1) % parcel.boundary.size()]
		if not Geometry2D.is_point_in_polygon((a + b) * 0.5 - (b - a).normalized().orthogonal() * 0.3, parcel.boundary):
			var swap := a
			a = b
			b = swap
		var along := (b - a).normalized()
		plots.append([parcel, Transform2D(along, -along.orthogonal(), a), a.distance_to(b)])
	for head in plots:
		if plots.any(func(other: Array) -> bool: return _follows(other, head)):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_rows:%s" % head[0].stable_id))
		if rng.randf() >= share:
			continue
		var chain: Array[Array] = [head]
		while true:
			var next := plots.find_custom(func(other: Array) -> bool: return _follows(chain[-1], other))
			if next < 0 or chain.size() > 12:
				break
			chain.append(plots[next])
		var room := INF
		for plot in chain:
			room = minf(room, _depth(plot))
		if room < SHALLOW + YARD + 3.5:
			continue
		var units: Array[Array] = []
		for plot in chain:
			units.append_array(_cut(result, plot, spec["wide"]))
		if units.size() > 1:
			rows.append({"units": units, "deep": minf(spec["deep"], room - YARD - 3.5), "same": rng.randf() < spec.get("same", 0.0), "mall": false, "key": head[0].stable_id})
	return rows


## Shops in one long house behind a car park, on an avenue if possible.
static func _malls(result: Gen.AreaResult, streets: Array[Dictionary], count: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var sites: Dictionary = result.get_meta(&"sites", {})
	# So that a second one keeps off the first.
	var busy := sites.duplicate()
	result.set_meta(&"sites", busy)
	for index in count:
		for size: Vector2 in MALLS:
			var claim := Shapes._claim(result, streets, size)
			if claim.is_empty():
				continue
			busy[claim["parcel"]] = {}
			rows.append({"units": [[result.world.get_record(claim["parcel"]), claim["frame"], size.x]], "deep": minf(SHOP.y, size.y - LOT - MALL_WALK - YARD), "same": true, "mall": true, "key": claim["parcel"]})
			break
	result.set_meta(&"sites", sites)
	for row in rows:
		row["units"] = _cut(result, row["units"][0], SHOP.x)
	return rows


static func _follows(plot: Array, next: Array) -> bool:
	return plot[0] != next[0] and (plot[1] * Vector2(plot[2], 0.0)).distance_to(next[1].origin) < 0.3 and plot[1].x.dot(next[1].x) > 0.9999


## How far a plot goes back in its full width; 0 for one with slanting sides.
static func _depth(plot: Array) -> float:
	var outline: PackedVector2Array = Geometry2D.offset_polygon(plot[0].boundary, 0.12, Geometry2D.JOIN_MITER)[0]
	var deep := 0.0
	while deep < 60.0 and Geometry2D.is_point_in_polygon(plot[1] * Vector2(0.0, deep + 1.0), outline) and Geometry2D.is_point_in_polygon(plot[1] * Vector2(plot[2], deep + 1.0), outline):
		deep += 1.0
	return deep


## Cuts a plot into narrow ones. One on a corner keeps both its streets, and its width.
static func _cut(result: Gen.AreaResult, plot: Array, wide: float) -> Array[Array]:
	var parcel: FoundationParcelRecord = plot[0]
	var count := maxi(1, roundi(plot[2] / wide))
	if count == 1 or parcel.frontage_references.size() > 1:
		return [plot]
	var each: float = plot[2] / count
	var units: Array[Array] = []
	for index in count:
		var frame: Transform2D = plot[1].translated_local(Vector2(each * index, 0.0))
		var parts := Geometry2D.intersect_polygons(parcel.boundary, frame * PackedVector2Array([Vector2(0.0, -1.0), Vector2(each, -1.0), Vector2(each, 300.0), Vector2(0.0, 300.0)]))
		if parts.size() != 1:
			return [plot]
		var boundary := parts[0]
		if FoundationBlockRecord._signed_area(boundary) * FoundationBlockRecord._signed_area(parcel.boundary) < 0.0:
			boundary.reverse()
		var unit := FoundationParcelRecord.from_dict(parcel.to_dict())
		unit.stable_id = StringName("%s_u%d" % [parcel.stable_id, index])
		var reference := FoundationParcelFrontageReference.from_dict(parcel.frontage_references[0].to_dict())
		for side in boundary.size():
			if absf((frame.affine_inverse() * boundary[side]).y) < 0.05 and absf((frame.affine_inverse() * boundary[(side + 1) % boundary.size()]).y) < 0.05:
				reference.parcel_boundary_segment_index = side
		reference.frontage_length = each
		unit.set_boundary(boundary)
		unit.set_frontage_references([reference] as Array[FoundationParcelFrontageReference])
		unit.primary_frontage_index = 0
		units.append([unit, frame, each])
	result.world.unregister_record(parcel.stable_id)
	for unit in units:
		result.world.register_record(unit[0])
	return units


## The metas: "party" holds the shared walls of a house, as pairs of points, "row" the name of a row of one design,
## and "mall" on the first shop of a mall {"frame", "wide"} of its car park.
static func build(result: Gen.AreaResult, rows: Array[Dictionary]) -> void:
	var houses: Dictionary = {}
	for building in result.world.get_buildings():
		houses[building.parent_id] = building
	for row in rows:
		var units: Array = row["units"]
		var front := LOT + MALL_WALK if row["mall"] else 0.0
		for unit: Array in units:
			var house: FoundationBuildingRecord = houses.get(unit[0].stable_id)
			if house != null and not row["mall"]:
				front = maxf(front, FoundationBlockRecord._bounds_for_boundary(unit[1].affine_inverse() * house.footprint).position.y)
		for index in units.size():
			var house: FoundationBuildingRecord = houses.get(units[index][0].stable_id)
			if house == null:
				continue
			var frame: Transform2D = units[index][1]
			var wide: float = units[index][2]
			var own := FoundationBlockRecord._bounds_for_boundary(frame.affine_inverse() * house.footprint)
			var party: Array[PackedVector2Array] = []
			var ends := [clampf(own.position.x, 1.2, 3.0), wide - clampf(wide - own.end.x, 1.2, 3.0)]
			for side in 2:
				var next := index + side * 2 - 1
				if next >= 0 and next < units.size() and houses.has(units[next][0].stable_id):
					ends[side] = wide * side + 0.02 * (1 - side * 2)
					party.append(frame * PackedVector2Array([Vector2(ends[side], front), Vector2(ends[side], front + row["deep"])]))
					# A plot with a street on two sides may look at the one its neighbour hides.
					if house.frontage_direction.dot(frame.x) * (side * 2 - 1) > 0.7:
						house.frontage_direction = -frame.y
			house.set_footprint(FoundationBuildingGenerator.canonicalize_boundary(frame * PackedVector2Array([Vector2(ends[0], front), Vector2(ends[1], front), Vector2(ends[1], front + row["deep"]), Vector2(ends[0], front + row["deep"])]), FoundationBuildingGenerationProfile.new()))
			# It was judged as the narrow box that left room on both sides.
			house.validation_state = FoundationBuildingRecord.VALID
			house.validation_messages.clear()
			if row["same"]:
				house.floor_count = 1 if row["mall"] else houses.get(units[0][0].stable_id, house).floor_count
				house.set_meta(&"row", row["key"])
			house.refresh_metrics(units[index][0].area)
			house.refresh_massing()
			house.set_meta(&"party", party)
			if row["mall"]:
				house.set_meta(&"shop", true)
		if row["mall"] and houses.has(units[0][0].stable_id):
			houses[units[0][0].stable_id].set_meta(&"mall", {"frame": units[0][1], "wide": (units[-1][1].origin - units[0][1].origin).length() + float(units[-1][2])})


## True for a wall, or a place on one, that a building shares with its neighbour.
static func shared(building: FoundationBuildingRecord, at: Vector2) -> bool:
	return building.get_meta(&"party", []).any(func(wall: PackedVector2Array) -> bool: return Geometry2D.get_closest_point_to_segment(at, wall[0], wall[1]).distance_to(at) < 0.12)


static func blind(result: Gen.AreaResult) -> void:
	for facade in result.world.get_facades():
		var building := result.world.get_record(facade.parent_id) as FoundationBuildingRecord
		if building == null or not building.has_meta(&"party"):
			continue
		var along := (facade.end - facade.start).normalized()
		facade.modules.assign(facade.modules.filter(func(module: FoundationFacadeModule) -> bool:
			return module.kind != FoundationFacadeModule.KIND_WINDOW or not shared(building, facade.start + along * (module.horizontal_start + module.horizontal_end) * 0.5)))
