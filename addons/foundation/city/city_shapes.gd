extends RefCounted

## Cuts the plain four-cornered footprints of a tile into L, T, U, E and + shapes, eight-sided towers
## and corner buildings with a cut corner. The front stays where it was, so doors, ramps and gardens
## are placed as before. Runs before the buildings settle on the ground and get their facades.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Services = preload("res://addons/foundation/city/city_services.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")

## Narrowest wing and shallowest notch that are worth having.
const WING := 5.0
const NOTCH := 2.6
## Nobody can use a part of a building narrower than this, nor a whole one smaller than SMALLEST square metres.
const NARROW := 4.6
const SMALLEST := 44.0
## How often each shape occurs; what is missing up to 1 stays a rectangle.
const SHARES := {
	Region.RESIDENTIAL: {&"L": 0.36, &"T": 0.14, &"U": 0.08},
	Region.COMMERCIAL: {&"L": 0.16, &"U": 0.14, &"T": 0.1, &"+": 0.06, &"octagon": 0.12},
	Region.ADMINISTRATIVE: {&"U": 0.22, &"T": 0.18, &"+": 0.18, &"E": 0.2},
	Region.INDUSTRIAL: {&"L": 0.35, &"U": 0.1},
}
## Suburbs repeat four houses all over: [width and depth, shape, floors]. The garage stands on the right of the
## first two and on the left of the others.
const PLANS := [[Vector2(13.0, 9.5), &"L", 1], [Vector2(11.0, 10.0), &"", 2], [Vector2(14.0, 9.5), &"T", 1], [Vector2(12.0, 10.5), &"L", 2]]
const PLANNED: Array[StringName] = [&"suburb", &"gated"]
const GARAGE := Vector2(4.0, 6.8)
## Farms take whole blocks where they can. The house stands in the front corner.
const FARMS := [Vector2(112.0, 108.0), Vector2(96.0, 84.0), Vector2(112.0, 50.0), Vector2(76.0, 60.0), Vector2(84.0, 44.0), Vector2(62.0, 44.0)]
const FARMHOUSE := Rect2(8.0, 10.0, 13.0, 9.5)


static func apply(result: Gen.AreaResult, zone: StringName) -> void:
	_add_halls(result)
	if not _add_cathedral(result):
		_add_church(result, zone)
	for building: FoundationBuildingRecord in result.world.get_buildings().duplicate():
		var parcel := result.world.get_record(building.parent_id) as FoundationParcelRecord
		if not _make_usable(result, building, parcel, zone != Region.COMMERCIAL):
			continue
		if StringName(result.inputs.get("district", "")) in PLANNED and _repeat_plan(result, building, parcel):
			continue
		if building.footprint.size() != 4 or parcel == null or building.has_meta(&"church") or building.has_meta(&"farm") or building.get_meta(&"need", &"") in [&"fuel", &"castle", &"fire"]:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_shape:%s" % building.get_meta(&"row", building.stable_id)))
		var frame := front_frame(building.footprint, building.frontage_direction)
		var local: PackedVector2Array = frame.affine_inverse() * building.footprint
		var size := FoundationBlockRecord._bounds_for_boundary(local).size
		var shape := &""
		var roll := rng.randf()
		for name: StringName in SHARES[zone]:
			roll -= SHARES[zone][name]
			if roll < 0.0:
				shape = name
				break
		if building.has_meta(&"party") and shape in [&"+", &"octagon"]:
			# Its sides belong to the neighbours too.
			shape = &""
		var cut := outline(local, size, shape, rng)
		if zone == Region.COMMERCIAL and cut["wings"].is_empty() and shape != &"octagon" and parcel.frontage_references.size() > 1:
			cut = _cut_corner(local, size, frame, parcel)
		if cut.is_empty() or cut["shape"].size() < 5 or _without_tips(cut["shape"]) != cut["shape"]:
			continue
		building.set_footprint(FoundationBuildingGenerator.canonicalize_boundary(frame * (cut["shape"] as PackedVector2Array), FoundationBuildingGenerationProfile.new()))
		building.refresh_metrics(parcel.area)
		building.refresh_massing()
		building.set_meta(&"shape", shape if not cut["wings"].is_empty() or shape == &"octagon" else &"corner")
		if not cut["wings"].is_empty():
			building.set_meta(&"wings", cut["wings"].map(func(wing: PackedVector2Array) -> PackedVector2Array: return frame * wing))


## Follows the plot only as far as that leaves rooms people can use: a wedge becomes the largest plain
## house that fits on it or, downtown, loses its thin end. False when nothing fits; the plot then stays open ground.
static func _make_usable(result: Gen.AreaResult, building: FoundationBuildingRecord, parcel: FoundationParcelRecord, plain: bool) -> bool:
	if parcel == null or building.has_meta(&"church"):
		return true
	var whole := building.footprint
	var shape := whole
	if plain and _skew(whole) > 0.12:
		var frame := front_frame(whole, building.frontage_direction)
		shape = frame * _largest_box(frame.affine_inverse() * whole)
	shape = _without_tips(shape)
	if shape.size() < 3 or absf(FoundationBlockRecord._signed_area(shape)) < SMALLEST:
		result.world.unregister_record(building.stable_id)
		return false
	if shape != whole:
		building.set_footprint(FoundationBuildingGenerator.canonicalize_boundary(shape, FoundationBuildingGenerationProfile.new()))
		building.refresh_metrics(parcel.area)
		building.refresh_massing()
	return true


## The cosine of the corner that is farthest from square.
static func _skew(outline: PackedVector2Array) -> float:
	var most := 0.0
	for index in outline.size():
		var before := (outline[index - 1] - outline[index]).normalized()
		most = maxf(most, absf(before.dot((outline[(index + 1) % outline.size()] - outline[index]).normalized())))
	return most


## The outline without its parts narrower than NARROW. The same outline when it has none.
static func _without_tips(outline: PackedVector2Array) -> PackedVector2Array:
	var best := PackedVector2Array()
	for core in Geometry2D.offset_polygon(outline, -NARROW * 0.5, Geometry2D.JOIN_MITER):
		for grown in Geometry2D.offset_polygon(core, NARROW * 0.5 + 0.01, Geometry2D.JOIN_MITER):
			for part in Geometry2D.intersect_polygons(grown, outline):
				if absf(FoundationBlockRecord._signed_area(part)) > absf(FoundationBlockRecord._signed_area(best)):
					best = part
	return outline if absf(FoundationBlockRecord._signed_area(best)) > absf(FoundationBlockRecord._signed_area(outline)) * 0.985 else best


## The largest box along the axes inside a convex outline, rather at the street than behind it.
static func _largest_box(outline: PackedVector2Array) -> PackedVector2Array:
	const STEPS := 12
	var bounds := FoundationBlockRecord._bounds_for_boundary(outline)
	var room: PackedVector2Array = Geometry2D.offset_polygon(outline, 0.05, Geometry2D.JOIN_MITER)[0]
	var inside: Dictionary = {}
	for x in STEPS + 1:
		for y in STEPS + 1:
			inside[Vector2i(x, y)] = Geometry2D.is_point_in_polygon(bounds.position + Vector2(x, y) / STEPS * bounds.size, room)
	var best := PackedVector2Array()
	var most := 0.0
	for left in STEPS:
		for right in range(left + 1, STEPS + 1):
			for near in STEPS / 2:
				if not inside[Vector2i(left, near)] or not inside[Vector2i(right, near)]:
					continue
				for far in range(STEPS, near, -1):
					if not inside[Vector2i(left, far)] or not inside[Vector2i(right, far)]:
						continue
					var box := Rect2(bounds.position + Vector2(left, near) / STEPS * bounds.size, Vector2(right - left, far - near) / STEPS * bounds.size)
					# Long thin houses are no better than wedges.
					var worth := box.get_area() * minf(1.0, 3.0 * minf(box.size.x, box.size.y) / maxf(box.size.x, box.size.y)) - box.size.x * (box.position.y - bounds.position.y) * 0.3
					if worth > most:
						most = worth
						best = _box(box)
					break
	return best


## Puts one of PLANS on a plot, with room for its garage if there is any. The meta "garage" is the middle of that.
static func _repeat_plan(result: Gen.AreaResult, building: FoundationBuildingRecord, parcel: FoundationParcelRecord) -> bool:
	if parcel == null or building.has_meta(&"church") or building.has_meta(&"need"):
		return false
	var index := posmod(hash(String(building.stable_id)), PLANS.size())
	var plan: Array = PLANS[index]
	var size: Vector2 = plan[0]
	var frame := front_frame(building.footprint, building.frontage_direction)
	var plot: PackedVector2Array = frame.affine_inverse() * parcel.boundary
	var bounds := FoundationBlockRecord._bounds_for_boundary(plot)
	var room := Geometry2D.offset_polygon(plot, -0.9)
	if room.is_empty():
		return false
	for beside: float in [GARAGE.x + 0.8, 0.0]:
		var wide := size.x + beside
		var middle := bounds.get_center().x - wide * 0.5
		for x: float in [middle, middle - 2.0, middle + 2.0, middle - 4.0, middle + 4.0]:
			if not Geometry2D.clip_polygons(_box(Rect2(x, 0.0, wide, size.y)), room[0]).is_empty():
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_plan:%d" % index))
			var cut := outline(_box(Rect2(Vector2.ZERO, size)), size, plan[1], rng)
			var house := frame * Transform2D(0.0, Vector2(x + (beside if index > 1 else 0.0), 0.0))
			building.set_footprint(FoundationBuildingGenerator.canonicalize_boundary(house * (cut["shape"] as PackedVector2Array), FoundationBuildingGenerationProfile.new()))
			building.floor_count = mini(plan[2], Services.District.level()["floors"])
			building.refresh_metrics(parcel.area)
			building.refresh_massing()
			building.set_meta(&"plan", index)
			building.set_meta(&"shape", plan[1])
			if not cut["wings"].is_empty():
				building.set_meta(&"wings", cut["wings"].map(func(wing: PackedVector2Array) -> PackedVector2Array: return house * wing))
			if beside > 0.0:
				building.set_meta(&"garage", house * Vector2(-0.8 - GARAGE.x * 0.5 if index > 1 else size.x + 0.8 + GARAGE.x * 0.5, 1.0 + GARAGE.y * 0.5))
			return true
	return false


## Origin at the left front corner seen from inside, x along the front, y into the building.
static func front_frame(footprint: PackedVector2Array, toward_street: Vector2) -> Transform2D:
	var inward := -toward_street.normalized()
	var along := inward.orthogonal()
	var low := Vector2(INF, INF)
	for point in footprint:
		low = low.min(Vector2(point.dot(along), point.dot(inward)))
	return Transform2D(along, inward, along * low.x + inward * low.y)


## `local` with pieces cut out: {"shape", "wings"}. The wings are four-cornered parts of a building
## without cut corners, the main one first; each starts with a side along its ridge.
static func outline(local: PackedVector2Array, size: Vector2, shape: StringName, rng: RandomNumberGenerator) -> Dictionary:
	var w := size.x
	var d := size.y
	var cuts: Array[Rect2] = []
	var wings: Array[Rect2] = []
	# The part along the street, which holds the front door and the stairs.
	var bar := clampf(d * rng.randf_range(0.48, 0.62), WING, 14.0)
	var back := d - bar
	match shape:
		&"L":
			var wing := clampf(w * rng.randf_range(0.42, 0.58), WING, 12.0)
			if back >= NOTCH and w - wing >= NOTCH and w >= 8.5:
				var left := rng.randf() < 0.5
				cuts = [Rect2(wing if left else -1.0, bar, w - wing + 1.0, back + 1.0)]
				wings = [Rect2(0.0, 0.0, w, bar), Rect2(0.0 if left else w - wing, bar * 0.5, wing, d - bar * 0.5)]
		&"T":
			var stem := clampf(w * rng.randf_range(0.38, 0.5), WING, 12.0)
			var side := (w - stem) * 0.5
			if back >= NOTCH and side >= NOTCH * 0.8:
				cuts = [Rect2(-1.0, bar, side + 1.0, back + 1.0), Rect2(w - side, bar, side + 1.0, back + 1.0)]
				wings = [Rect2(0.0, 0.0, w, bar), Rect2(side, bar * 0.5, stem, d - bar * 0.5)]
		&"U":
			var gap := clampf(w * rng.randf_range(0.26, 0.36), 3.6, 12.0)
			var arm := (w - gap) * 0.5
			if back >= NOTCH and arm >= WING:
				cuts = [Rect2(arm, bar, gap, back + 1.0)]
				wings = [Rect2(0.0, 0.0, w, bar), Rect2(0.0, bar * 0.5, arm, d - bar * 0.5), Rect2(w - arm, bar * 0.5, arm, d - bar * 0.5)]
		&"E":
			var gap := clampf(w * 0.15, 3.2, 7.0)
			var arm := (w - gap * 2.0) / 3.0
			if back >= NOTCH and arm >= WING:
				cuts = [Rect2(arm, bar, gap, back + 1.0), Rect2(arm * 2.0 + gap, bar, gap, back + 1.0)]
				wings = [Rect2(0.0, 0.0, w, bar)]
				for index in 3:
					wings.append(Rect2((arm + gap) * index, bar * 0.5, arm, d - bar * 0.5))
		&"+":
			var side := clampf(w * rng.randf_range(0.18, 0.26), NOTCH * 0.8, 9.0)
			var deep := clampf(d * rng.randf_range(0.18, 0.26), NOTCH * 0.8, 9.0)
			if w - side * 2.0 >= WING * 1.4 and d - deep * 2.0 >= WING * 1.4:
				for x: float in [-1.0, w - side]:
					for y: float in [-1.0, d - deep]:
						cuts.append(Rect2(x, y, side + 1.0, deep + 1.0))
				wings = [Rect2(0.0, deep, w, d - deep * 2.0), Rect2(side, 0.0, w - side * 2.0, d)]
		&"octagon":
			var corner := clampf(minf(w, d) * rng.randf_range(0.16, 0.26), 2.0, 6.0)
			if minf(w, d) >= 10.0:
				return {"shape": _trimmed(local, size, corner, [0, 1, 2, 3]), "wings": []}
	var cut := local
	for rect in cuts:
		var pieces := Geometry2D.clip_polygons(cut, _box(rect))
		if pieces.size() != 1:
			return {"shape": local, "wings": []}
		cut = pieces[0]
	var parts: Array = []
	for index in wings.size():
		var pieces := Geometry2D.intersect_polygons(local, _box(wings[index]))
		if pieces.size() != 1 or pieces[0].size() != 4:
			return {"shape": local, "wings": []}
		parts.append(_ridge_first(pieces[0], Vector2.RIGHT if index == 0 else Vector2.DOWN))
	return {"shape": cut, "wings": parts}


## A corner shop: the corner between its two streets is cut off.
static func _cut_corner(local: PackedVector2Array, size: Vector2, frame: Transform2D, parcel: FoundationParcelRecord) -> Dictionary:
	if minf(size.x, size.y) < 9.0:
		return {}
	var best := INF
	var corner := 0
	for reference in parcel.frontage_references:
		var index := reference.parcel_boundary_segment_index
		if index == parcel.frontage_references[parcel.primary_frontage_index].parcel_boundary_segment_index:
			continue
		var a := parcel.boundary[index]
		var b := parcel.boundary[(index + 1) % parcel.boundary.size()]
		for side in 2:
			var at := frame * Vector2(size.x * side, 0.0)
			var distance := Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at)
			if distance < best:
				best = distance
				corner = side
	return {"shape": _trimmed(local, size, clampf(minf(size.x, size.y) * 0.22, 2.0, 3.6), [corner]), "wings": []} if best < 8.0 else {}


## Corners: 0 left front, 1 right front, 2 left back, 3 right back.
static func _trimmed(local: PackedVector2Array, size: Vector2, by: float, corners: Array) -> PackedVector2Array:
	var cut := local
	for corner: int in corners:
		var at := Vector2(size.x * (corner % 2), size.y * (corner / 2))
		var x := Vector2(1.0 - 2.0 * (corner % 2), 0.0)
		var y := Vector2(0.0, 1.0 - 2.0 * (corner / 2))
		# Large enough to take a skewed corner with it.
		var wedge := PackedVector2Array([at + x * by, at + y * by, at + y * by - x * 9.0, at - x * 9.0 - y * 9.0, at + x * by - y * 9.0])
		var pieces := Geometry2D.clip_polygons(cut, wedge)
		if pieces.size() != 1:
			return local
		cut = pieces[0]
	return cut


static func _box(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


static func _ridge_first(quad: PackedVector2Array, axis: Vector2) -> PackedVector2Array:
	if absf((quad[1] - quad[0]).normalized().dot(axis)) >= 0.7:
		return quad
	return PackedVector2Array([quad[1], quad[2], quad[3], quad[0]])


# --- Churches

## Share of tiles with a church.
const CHURCHES := {Region.RESIDENTIAL: 0.5, Region.ADMINISTRATIVE: 0.35, Region.COMMERCIAL: 0.2}
## Side of the square a steeple needs beside the nave, and how high the ceiling is.
const STEEPLE := 4.5
const NAVE := 5.6


## Turns a building on a roomy plot into a nave with a steeple beside its front. The meta "church" is
## the outline of the steeple.
static func _add_church(result: Gen.AreaResult, zone: StringName) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FoundationSeed.derive(result.world.metadata.seed, &"city_church")
	if rng.randf() >= CHURCHES.get(zone, 0.0) or not Kit.GROUPS.has(&"church_tower"):
		return
	var buildings: Array = Gen._sorted(result.world.get_buildings())
	var first := rng.randi()
	var left := rng.randf() < 0.5
	for index in buildings.size():
		var building: FoundationBuildingRecord = buildings[(first + index) % buildings.size()]
		var parcel := result.world.get_record(building.parent_id) as FoundationParcelRecord
		if building.footprint.size() != 4 or parcel == null or building.has_meta(&"need") or building.has_meta(&"farm") or building.has_meta(&"party"):
			continue
		var frame := front_frame(building.footprint, building.frontage_direction)
		var plot := Geometry2D.offset_polygon(frame.affine_inverse() * parcel.boundary, -1.2, Geometry2D.JOIN_MITER)
		if plot.size() != 1:
			continue
		var middle := FoundationBlockRecord._bounds_for_boundary(frame.affine_inverse() * building.footprint).get_center().x
		for size: Vector2 in [Vector2(16.0, 24.0), Vector2(15.0, 20.0), Vector2(13.5, 17.0)]:
			for shift: float in [0.0, -1.5, 1.5, -3.0, 3.0]:
				var x := middle + shift - size.x * 0.5
				var whole := _box(Rect2(x, 0.3, size.x, size.y - 0.3))
				if not Geometry2D.clip_polygons(whole, plot[0]).is_empty():
					continue
				var nave := Rect2(x + (STEEPLE if left else 0.0), 0.0, size.x - STEEPLE, size.y)
				var steeple := Rect2(x + (0.1 if left else size.x - STEEPLE + 0.1), 0.4, STEEPLE - 0.2, STEEPLE - 0.2)
				building.set_footprint(FoundationBuildingGenerator.canonicalize_boundary(frame * _box(nave), FoundationBuildingGenerationProfile.new()))
				building.floor_count = 1
				building.floor_height = NAVE
				building.refresh_metrics(parcel.area)
				building.refresh_massing()
				building.set_meta(&"church", frame * _box(steeple))
				return


# --- The cathedral

## Its plot, and the nave within it; the front row of plots and the one behind it make room.
const CLOSE := Vector2(31.0, 48.0)
const CATHEDRAL := Rect2(8.5, 4.0, 14.0, 40.0)
const CATHEDRAL_NAVE := 12.0


## Joins plots into one that is large enough for a cathedral, on an avenue if possible.
static func claim_cathedral(result: Gen.AreaResult, streets: Array[Dictionary]) -> void:
	if not Kit.GROUPS.has(&"cathedral_front"):
		return
	var claim := _claim(result, streets, CLOSE)
	if not claim.is_empty():
		result.set_meta(&"cathedral", claim)


## Room for a school, a stadium and so on, see Services.NEEDS.
static func claim_site(result: Gen.AreaResult, streets: Array[Dictionary], need: StringName) -> void:
	var size: Vector2 = Services.NEEDS[need]["site"]
	var hill: Dictionary = result.get_meta(&"region").castle if need == &"castle" else {}
	var claim := _claim(result, streets, size, front_frame(Roads.box(Rect2(hill["at"] - size * 0.5, size)), hill["out"]) if not hill.is_empty() else Transform2D())
	if not claim.is_empty():
		var sites: Dictionary = result.get_meta(&"sites", {})
		sites[claim["parcel"]] = {"need": need, "frame": claim["frame"]}
		result.set_meta(&"sites", sites)
		if need != &"castle":
			_level(result, streets, claim["frame"], size)


static func claim_farms(result: Gen.AreaResult, streets: Array[Dictionary]) -> void:
	for size: Vector2 in FARMS:
		for attempt in 4:
			var claim := _claim(result, streets, size)
			if claim.is_empty():
				break
			var sites: Dictionary = result.get_meta(&"sites", {})
			sites[claim["parcel"]] = {"need": &"", "frame": claim["frame"], "size": size}
			result.set_meta(&"sites", sites)


## Makes a site as flat as the street in front of it. The ground slopes up or down to that of its neighbours outside
## of it, but to other streets inside.
static func _level(result: Gen.AreaResult, streets: Array[Dictionary], frame: Transform2D, size: Vector2) -> void:
	var terrain := result.terrain
	var height := Gen.terrain_height(result, frame * Vector2(size.x * 0.5, 0.0))
	var into := frame.affine_inverse()
	for y in terrain.grid_cells.y + 1:
		for x in terrain.grid_cells.x + 1:
			var at := into * (result.terrain_origin + Vector2(x, y) * terrain.cell_size)
			var inside := minf(minf(at.x, size.x - at.x), size.y - at.y)
			if inside > -5.0 and at.y > -0.5:
				var index := y * (terrain.grid_cells.x + 1) + x
				var share := smoothstep(-5.0, -0.5, inside)
				var spot := frame * at
				for street in streets if inside < 4.0 else []:
					share = minf(share, smoothstep(0.0, 3.0, Geometry2D.get_closest_point_to_segment(spot, street["a"], street["b"]).distance_to(spot) - Roads.corridor(street)))
				terrain.vertex_heights[index] = roundf(lerpf(terrain.vertex_heights[index], height, share) / terrain.height_step) * terrain.height_step


## Joins plots, and the open middle of their block, into one of the given size: {"parcel", "frame"}, or
## empty where nothing is that large. `fixed` says where it has to be.
static func _claim(result: Gen.AreaResult, streets: Array[Dictionary], close: Vector2, fixed := Transform2D()) -> Dictionary:
	var sites: Dictionary = result.get_meta(&"sites", {})
	var blocks: Dictionary = {}
	for block in result.world.get_blocks():
		for part in Roads.without([block.outer_boundary], Roads.corridors(streets)):
			if not blocks.has(block.stable_id) or FoundationBlockRecord._signed_area(part) > FoundationBlockRecord._signed_area(blocks[block.stable_id]):
				blocks[block.stable_id] = part
	var parcels: Array = Gen._sorted(result.world.get_parcels())
	var corridors := Roads.corridors(streets)
	corridors.append_array(result.get_meta(&"walls", []))
	var best := {}
	for parcel: FoundationParcelRecord in parcels:
		if parcel.frontage_references.is_empty() or sites.has(parcel.stable_id):
			continue
		var side := parcel.frontage_references[0].parcel_boundary_segment_index
		var a := parcel.boundary[side]
		var b := parcel.boundary[(side + 1) % parcel.boundary.size()]
		var middle := (a + b) * 0.5
		var out := (b - a).normalized().orthogonal()
		if Geometry2D.is_point_in_polygon(middle + out * 0.5, parcel.boundary):
			out = -out
		var frame := front_frame(PackedVector2Array([middle]), out)
		frame.origin -= frame.x * close.x * 0.5
		if fixed != Transform2D():
			if out.dot(-fixed.y) < 0.9 or not Rect2(-2.0, -8.0, close.x + 4.0, 16.0).has_point(fixed.affine_inverse() * middle):
				continue
			frame = fixed
		var plot := frame * _box(Rect2(Vector2.ZERO, close))
		var covered := 0.0
		for other: FoundationParcelRecord in parcels:
			for part in Geometry2D.intersect_polygons(plot, other.boundary):
				covered += absf(FoundationBlockRecord._signed_area(part))
		if sites.keys().any(func(id: StringName) -> bool: return not Geometry2D.intersect_polygons(plot, result.world.get_record(id).boundary).is_empty()):
			continue
		var whole: bool = blocks.values().any(func(block: PackedVector2Array) -> bool: return Geometry2D.clip_polygons(plot, Geometry2D.offset_polygon(block, 0.05)[0]).is_empty())
		if (covered < close.x * close.y * 0.998 and not whole) or Gen.overlaps_road(Geometry2D.offset_polygon(plot, -0.05)[0], corridors):
			continue
		var score := middle.distance_to(result.rect.get_center())
		for street in streets:
			if street["avenue"] and Geometry2D.get_closest_point_to_segment(middle, street["a"], street["b"]).distance_to(middle) < Roads.corridor(street) + 2.5:
				score -= 1000.0
		# Level ground counts for more than the avenue when it is a matter of metres.
		var heights: Array = range(25).map(func(index: int) -> float: return Gen.terrain_height(result, frame * (close * Vector2(index % 5, index / 5) / 4.0)))
		score += maxf(0.0, heights.max() - heights.min() - 0.5) * 1000.0
		if best.is_empty() or score < best["score"]:
			best = {"score": score, "parcel": parcel, "plot": plot, "frame": frame}
	if best.is_empty():
		return {}
	var own: FoundationParcelRecord = best["parcel"]
	for other: FoundationParcelRecord in parcels:
		var shared := 0.0
		for part in Geometry2D.intersect_polygons(best["plot"], other.boundary):
			shared += absf(FoundationBlockRecord._signed_area(part))
		if other == own or shared > 1.0:
			result.world.unregister_record(other.stable_id)
	var plot: PackedVector2Array = best["plot"]
	if FoundationBlockRecord._signed_area(plot) * FoundationBlockRecord._signed_area(own.boundary) < 0.0:
		plot.reverse()
	var reference := FoundationParcelFrontageReference.from_dict(own.frontage_references[0].to_dict())
	for index in 4:
		if (plot[index] + plot[(index + 1) % 4]).distance_to(best["frame"] * Vector2(close.x, 0.0) + best["frame"].origin) < 0.01:
			reference.parcel_boundary_segment_index = index
	reference.frontage_length = close.x
	own.set_boundary(plot)
	own.set_frontage_references([reference] as Array[FoundationParcelFrontageReference])
	own.primary_frontage_index = 0
	own.buildable = true
	own.access_state = FoundationParcelRecord.ACCESS_DIRECT
	own.validation_state = FoundationParcelRecord.VALID
	result.world.register_record(own)
	return {"parcel": own.stable_id, "frame": best["frame"]}


## The buildings of Services.NEEDS that have a site, in the middle of its front.
static func _add_halls(result: Gen.AreaResult) -> void:
	var sites: Dictionary = result.get_meta(&"sites", {})
	for building: FoundationBuildingRecord in result.world.get_buildings():
		if not sites.has(building.parent_id):
			continue
		var site: Dictionary = sites[building.parent_id]
		var facts: Dictionary = Services.NEEDS.get(site["need"], {"site": site.get("size"), "hall": FARMHOUSE.size, "floors": 2})
		var at := Vector2((facts["site"].x - facts.get("hall", Vector2.ZERO).x) * 0.5, facts.get("set", 8.0))
		if facts.get("back", false):
			at.y = facts["site"].y - facts["hall"].y - 1.2
		if site["need"] == &"":
			building.set_meta(&"farm", true)
			at = FARMHOUSE.position
		else:
			building.set_meta(&"need", site["need"])
		if not facts.has("hall"):
			continue
		var hall: Vector2 = facts["hall"]
		building.set_footprint(FoundationBuildingGenerator.canonicalize_boundary(site["frame"] * _box(Rect2(at, hall)), FoundationBuildingGenerationProfile.new()))
		building.floor_count = mini(facts["floors"], Services.District.level()["floors"])
		building.validation_state = FoundationBuildingRecord.VALID
		building.refresh_metrics(facts["site"].x * facts["site"].y)
		building.refresh_massing()


## A nave as high as four floors between two towers. The meta "church" is the outline of one tower and
## "cathedral" everything else that stands on the ground: the other tower and the rows of buttresses.
static func _add_cathedral(result: Gen.AreaResult) -> bool:
	if not result.has_meta(&"cathedral"):
		return false
	var claim: Dictionary = result.get_meta(&"cathedral")
	for building: FoundationBuildingRecord in result.world.get_buildings():
		if building.parent_id != claim["parcel"]:
			continue
		var frame: Transform2D = claim["frame"]
		building.set_footprint(FoundationBuildingGenerator.canonicalize_boundary(frame * _box(CATHEDRAL), FoundationBuildingGenerationProfile.new()))
		building.floor_count = 1
		building.floor_height = CATHEDRAL_NAVE
		building.validation_state = FoundationBuildingRecord.VALID
		building.refresh_metrics(CLOSE.x * CLOSE.y)
		building.refresh_massing()
		var rest: Array[PackedVector2Array] = []
		for sign: float in [-1.0, 1.0]:
			var x := CLOSE.x * 0.5 + sign * (CATHEDRAL.size.x * 0.5 + 3.1)
			rest.append(frame * _box(Rect2(x - 3.0, CATHEDRAL.position.y, 6.0, 6.0)))
			rest.append(frame * _box(Rect2(CLOSE.x * 0.5 + sign * (CATHEDRAL.size.x * 0.5 + 2.1) - 2.0, CATHEDRAL.position.y + 6.0, 4.0, CATHEDRAL.size.y - 6.0)))
		building.set_meta(&"church", rest.pop_front())
		building.set_meta(&"cathedral", rest)
		return true
	return false


# --- Towers

const STOREY := 3.2
## Share of the buildings of a district that go on above the floors people can walk through, in the centre
## of town. It falls to a third of that at the edge.
const RISING := {&"business": 0.85, &"commercial": 0.6, &"condo": 0.6, &"projects": 0.55, &"administrative": 0.4, &"innercity": 0.4,
	&"entertainment": 0.35, &"shopping": 0.25, &"seaside": 0.2, &"rundown": 0.2}
## How the floors of a high building are divided from below, as [share of the floors, form]: "same" is as wide
## as what is below it, "in" steps back on all sides and "cut" on one.
const FORMS := [[[1.0, "same"]], [[0.72, "same"], [0.28, "in"]], [[0.6, "same"], [0.4, "cut"]], [[0.5, "same"], [0.3, "in"], [0.2, "in"]], [[1.0, "in"]], [[0.45, "same"], [0.3, "cut"], [0.25, "in"]]]


## How many closed floors stand on top of the ones people can walk through. Many buildings get a few and a few
## get many, the more the nearer to the centre of town, up to `limit` floors in all.
static func closed_floors(building: FoundationBuildingRecord, district: StringName, density: float, limit: int, rng: RandomNumberGenerator) -> int:
	if building.floor_count < mini(3, limit) or rng.randf() > RISING.get(district, 0.0) * (0.33 + 0.67 * density):
		return 0
	# One in ten near the centre is as high as the city allows.
	if density > 0.6 and rng.randf() < 0.1:
		return maxi(0, limit - building.floor_count)
	var least := minf(7.0, limit - 2.0)
	return maxi(0, roundi(lerpf(least, maxf(least + 2.0, limit * pow(density, 1.4)), pow(rng.randf(), 1.6))) - building.floor_count)


## The parts of a building above its walkable floors, each standing on the one before: {"outline", "from", "to",
## "floors"} with heights above the ground floor. `joints` gives the places where a wall can be divided.
static func stages(building: FoundationBuildingRecord, floors: int, forms: Array, joints: Callable, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var outline := building.footprint
	var at := building.height
	for part: Array in forms:
		var next := outline
		if part[1] == "in":
			var pieces := Geometry2D.offset_polygon(outline, -rng.randf_range(1.8, 3.2), Geometry2D.JOIN_MITER)
			next = pieces[0] if pieces.size() == 1 else PackedVector2Array()
		elif part[1] == "cut":
			next = _cut(outline, joints, rng)
		if next.size() < 3 or _narrowest(next) < (8.0 if floors > 2 else 5.0):
			break
		if Geometry2D.is_polygon_clockwise(next) != Geometry2D.is_polygon_clockwise(outline):
			next.reverse()
		var count := maxi(1, roundi(floors * float(part[0])))
		list.append({"outline": next, "from": at, "to": at + count * STOREY, "floors": count})
		at += count * STOREY
		outline = next
	return list


## One side of an outline, divided across its longest edge.
static func _cut(outline: PackedVector2Array, joints: Callable, rng: RandomNumberGenerator) -> PackedVector2Array:
	var longest := 0
	for index in outline.size():
		if outline[index].distance_to(outline[(index + 1) % outline.size()]) > outline[longest].distance_to(outline[(longest + 1) % outline.size()]) + 0.01:
			longest = index
	var a := outline[longest]
	var b := outline[(longest + 1) % outline.size()]
	var along := (b - a).normalized()
	var places: Array = Array(joints.call(a, b)).filter(func(at: float) -> bool: return at > 0.38 * a.distance_to(b) and at < 0.68 * a.distance_to(b))
	if places.is_empty():
		return PackedVector2Array()
	var middle: Vector2 = a + along * places[rng.randi_range(0, places.size() - 1)]
	var side := along * (1.0 if rng.randf() < 0.5 else -1.0) * 500.0
	var across := along.orthogonal() * 500.0
	var pieces := Geometry2D.intersect_polygons(outline, PackedVector2Array([middle - across, middle + across, middle + across + side, middle - across + side]))
	return pieces[0] if pieces.size() == 1 else PackedVector2Array()


static func _narrowest(outline: PackedVector2Array) -> float:
	var narrow := INF
	for index in outline.size():
		var across := (outline[(index + 1) % outline.size()] - outline[index]).normalized().orthogonal()
		var low := INF
		var high := -INF
		for point in outline:
			low = minf(low, point.dot(across))
			high = maxf(high, point.dot(across))
		narrow = minf(narrow, high - low)
	return narrow
