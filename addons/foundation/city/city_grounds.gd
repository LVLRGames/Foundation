extends RefCounted

## What covers the ground between buildings. The centre is paved wall to wall, civic buildings get
## lawns and plazas, industry gets yards, homes get gardens with a path and often a driveway.
## Plots without a building become parking lots, parking garages, small parks or a scene of their
## district, such as a harbour or a farm.

const District = preload("res://addons/foundation/city/city_district.gd")
const Furniture = preload("res://addons/foundation/city/city_furniture.gd")
const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")
const Site = preload("res://addons/foundation/city/city_site.gd")
const Streets = preload("res://addons/foundation/city/city_streets.gd")
const Style = preload("res://addons/foundation/city/city_style.gd")

const LOT := &"lot"
const GARAGE := &"garage"
const PARK := &"park"
const SCENE := &"scene"
const PLOT_NAMES := {LOT: "Car park", GARAGE: "Parking garage", PARK: "Park"}

const STALL := Vector2(2.6, 5.0)
const AISLE := 6.2
const DRIVE := 5.6
## Garage doors side by side, and the steepest way up to one.
const GATE_STEP := 4.4
const GATE_SLOPE := 0.2
## Garage: decks one parking module wide with a straight ramp beside them.
const Services = preload("res://addons/foundation/city/city_services.gd")
const Shapes = preload("res://addons/foundation/city/city_shapes.gd")
const DECK := Vector2(16.2, 28.0)
const RAMP := 4.2
const RAMP_FROM := 5.0
const RAMP_TO := 21.0
const STOREY := 3.2
## Water stands this far below the lowest edge of its basin; boats ride this far above its floor.
const WATER_DROP := 0.28
const AFLOAT := 0.3

## Ground textures of the kit.
const ASPHALT := "ground_asphalt"
const CONCRETE := "ground_concrete"
const PAVING := "ground_paving"
const BRICK := "ground_brick_paving"
const COBBLE := "ground_cobble"
const GRAVEL := "ground_gravel"
const SOIL := "ground_soil"
const PAINT := Color(0.9, 0.9, 0.86)
const Surface := FoundationTerrainSurface.Type


## Chooses which plots of a tile stay without a building. Counts how many cars the tile's floor
## space brings and gives up the least valuable plots until about half of them can park off-street.
static func choose_plots(result: Gen.AreaResult, streets: Array[Dictionary], zone: StringName, density: float, facts := {}) -> Array[Dictionary]:
	var plots: Array[Dictionary] = []
	var parcels: Dictionary = {}
	for parcel in result.world.get_parcels():
		parcels[parcel.stable_id] = parcel
	var buildings: Array = Gen._sorted(result.world.get_buildings()).filter(func(building: FoundationBuildingRecord) -> bool: return not building.has_meta(&"church"))
	var cars := 0.0
	for building: FoundationBuildingRecord in buildings:
		cars += building.gross_floor_area / {Region.COMMERCIAL: 130.0, Region.ADMINISTRATIVE: 110.0, Region.INDUSTRIAL: 260.0}.get(zone, 700.0)
		building.set_meta(&"plot", _front(parcels[building.parent_id].boundary, streets) if parcels.has(building.parent_id) else {})
	var given := buildings.filter(func(building: FoundationBuildingRecord) -> bool: return building.has_meta(&"need"))
	buildings = buildings.filter(func(building: FoundationBuildingRecord) -> bool: return not building.has_meta(&"need") and not building.has_meta(&"farm"))
	buildings.sort_custom(func(a: FoundationBuildingRecord, b: FoundationBuildingRecord) -> bool:
		return a.gross_floor_area < b.gross_floor_area if a.gross_floor_area != b.gross_floor_area else String(a.stable_id) < String(b.stable_id))
	var wanted := cars * 0.5 if District.level()["motor"] else 0.0
	var most: int = {Region.COMMERCIAL: 3, Region.ADMINISTRATIVE: 2, Region.INDUSTRIAL: 2}.get(zone, 1)
	var take := func(building: FoundationBuildingRecord, kind: StringName, extra := {}) -> void:
		var plot := {"kind": kind, "polygon": parcels[building.parent_id].boundary, "front": building.get_meta(&"plot"), "name": PLOT_NAMES.get(kind, "")}
		plot.merge(extra, true)
		plots.append(plot)
		result.world.unregister_record(building.stable_id)
	for building: FoundationBuildingRecord in given:
		var need: StringName = building.get_meta(&"need")
		if Services.NEEDS[need].has("scene"):
			var scene: StringName = Services.NEEDS[need]["scene"]
			take.call(building, SCENE, {"scene": &"stable" if scene == &"forecourt" and not District.level()["motor"] else scene, "name": Services.title(need), "need": need})
	# Scenes take the largest plots, but always leave some neighbours.
	var scenes: Array = []
	for index in mini(facts.get("plots", 0), buildings.size() - 5):
		scenes.append(facts["scene"])
	for index in mini(District.level().get("scenes", 1), buildings.size() - scenes.size() - 5) if District.level().has("scene") else 0:
		scenes.append(District.level()["scene"])
	var roomy: Array = buildings.filter(func(building: FoundationBuildingRecord) -> bool:
		var front: Dictionary = building.get_meta(&"plot")
		return not front.is_empty() and front["width"] >= 15.0 and front["depth"] >= 15.0)
	roomy.sort_custom(func(a: FoundationBuildingRecord, b: FoundationBuildingRecord) -> bool:
		var first: float = a.get_meta(&"plot")["width"] * a.get_meta(&"plot")["depth"]
		var second: float = b.get_meta(&"plot")["width"] * b.get_meta(&"plot")["depth"]
		return first > second if first != second else String(a.stable_id) < String(b.stable_id))
	for index in mini(scenes.size(), roomy.size()):
		take.call(roomy[index], SCENE, {"scene": scenes[index], "name": District.SCENES[scenes[index]]["name"]})
		buildings.erase(roomy[index])
	if zone == Region.RESIDENTIAL and District.level().has("camps"):
		var rng := RandomNumberGenerator.new()
		rng.seed = FoundationSeed.derive(result.world.metadata.seed, &"city_camps")
		for building: FoundationBuildingRecord in buildings.duplicate():
			if building.floor_count < 3 and buildings.size() > 6 and not building.get_meta(&"plot").is_empty() and rng.randf() < District.level()["camps"]:
				take.call(building, SCENE, {"scene": &"camp", "name": District.SCENES[&"camp"]["name"]})
				buildings.erase(building)
	if zone != Region.INDUSTRIAL and facts.get("plots", 0) < 4:
		for index in range(buildings.size() - 1, -1, -1):
			var front: Dictionary = buildings[index].get_meta(&"plot")
			# The largest plot that is not the tile's best building.
			if index < buildings.size() - 2 and not front.is_empty() and front["width"] >= 17.0 and front["depth"] >= 20.0:
				take.call(buildings[index], PARK)
				buildings.remove_at(index)
				break
	# Land is dear near the centre, so cars are stacked there first.
	if density > 0.5 and wanted > 40.0 and zone != Region.RESIDENTIAL:
		for building: FoundationBuildingRecord in buildings:
			var front: Dictionary = building.get_meta(&"plot")
			if front.is_empty() or front["width"] < DECK.x + RAMP + 1.5 or front["depth"] < DECK.y + 4.5 or not Geometry2D.clip_polygons(_garage_outline(front), parcels[building.parent_id].boundary).is_empty():
				continue
			var levels := clampi(ceili(wanted / 14.0), 2, 4)
			take.call(building, GARAGE, {"levels": levels})
			buildings.erase(building)
			wanted -= 14.0 * float(levels)
			most -= 1
			break
	for building: FoundationBuildingRecord in buildings:
		if wanted <= 0.0 or most <= 0:
			break
		var front: Dictionary = building.get_meta(&"plot")
		if front.is_empty() or front["width"] < 19.0 or front["depth"] < 20.0:
			continue
		if zone != Region.RESIDENTIAL or density > 0.35:
			if _spaces(front, parcels[building.parent_id].boundary).size() < 6:
				continue
			take.call(building, LOT)
			wanted -= front["width"] * front["depth"] / 32.0
		most -= 1
	for building in result.world.get_buildings():
		building.remove_meta(&"plot")
	return plots


## The "gap" of a plot on a footpath.
const NO_ROAD := 12.0


## The longest side of a plot that lies on a street: {"a", "along", "in", "width", "depth", "gap"}.
## `gap` is the distance from that side to the edge of the carriageway.
static func _front(boundary: PackedVector2Array, streets: Array[Dictionary]) -> Dictionary:
	var best := {}
	for index in range(boundary.size()):
		var a := boundary[index]
		var b := boundary[(index + 1) % boundary.size()]
		var middle := (a + b) * 0.5
		var distance := INF
		for street in streets:
			var direction: Vector2 = (street["b"] - street["a"]).normalized()
			if absf(direction.cross((b - a).normalized())) < 0.05:
				distance = minf(distance, Geometry2D.get_closest_point_to_segment(middle, street["a"], street["b"]).distance_to(middle) - Roads.corridor(street))
		if distance < 4.0 and a.distance_to(b) > float(best.get("width", 6.0)):
			var along := (b - a).normalized()
			var inward := along.orthogonal()
			if not Geometry2D.is_point_in_polygon(middle + inward * 0.5, boundary):
				inward = -inward
			var depth := 0.0
			for point in boundary:
				depth = maxf(depth, (point - a).dot(inward))
			best = {"a": a, "along": along, "in": inward, "width": a.distance_to(b), "depth": depth, "gap": minf(Roads.reach(streets, middle, -inward), NO_ROAD)}
	return best


static func plan(result: Gen.AreaResult, city: RefCounted) -> void:
	var zone := StringName(result.inputs.get("zone", String(Region.RESIDENTIAL)))
	var site := Site.new(city)
	var rng := RandomNumberGenerator.new()
	rng.seed = FoundationSeed.derive(result.world.metadata.seed, &"city_grounds")
	for road in Roads.carriageways(city.lines, 0.1):
		site.block(road, 1)
	for street in city.lines:
		if Roads.half(street) == 0.0:
			site.block(Roads.strip(street, Roads.walk(street)), 1)
	for spot: Vector2 in city.lines[0].get("rounds", []) if not city.lines.is_empty() else []:
		site.block(Region.circle(spot, Region.ROUND + Roads.ROUND_WALK))
		# The tile south-east of a corner has the middle of its roundabout.
		if Region.tile_at(spot) == Region.tile_at(result.rect.get_center()):
			var asset := Kit.one_of(&"roundabout", hash(spot))
			if not asset.is_empty():
				city.street.append({"asset": asset, "transform": Transform3D(Basis.IDENTITY, Vector3(spot.x, site.height(spot) + Roads.level(result), spot.y)), "scale": Vector3.ONE, "size": Kit.SIZES[asset], "id": &"roundabout_%d" % city.street.size()})
	if result.has_meta(&"region"):
		var region: Region = result.get_meta(&"region")
		var from := region.river_start(Region.tile_at(result.rect.get_center()))
		for step in 4 if from != INF else 0:
			var a := from + step * Region.STEP
			var b := a + Region.STEP
			site.block(PackedVector2Array([region.river_point(a, -Region.RIVER - 0.8), region.river_point(b, -Region.RIVER - 0.8), region.river_point(b, Region.RIVER + 0.8), region.river_point(a, Region.RIVER + 0.8)]))
	for item in city.buildings:
		site.block(Geometry2D.offset_polygon(item.building.footprint, 0.3, Geometry2D.JOIN_MITER)[0])
		if item.building.has_meta(&"church"):
			site.block(item.building.get_meta(&"church"))
			for part: PackedVector2Array in item.building.get_meta(&"cathedral", []):
				site.block(part)
	for path in Streets.paths(city):
		site.block(path)
	var district := StringName(result.inputs.get("district", String(Region.RESIDENTIAL)))
	site.age = District.level().get("age", [Style.OLD, Style.MID, Style.NEW][rng.randi_range(0, 2)])
	site.style = _street_style(district, site.age)
	if zone == Region.COMMERCIAL:
		city.surfaces.append([PackedVector2Array(), Surface.CONCRETE if District.level()["motor"] else Surface.GRAVEL])
	elif zone == Region.INDUSTRIAL:
		city.surfaces.append([PackedVector2Array(), Surface.GRAVEL])
	if result.has_meta(&"plots"):
		city.plots = result.get_meta(&"plots").duplicate(true)
	for plot in city.plots:
		match plot["kind"]:
			LOT: _lot(site, plot, zone, rng)
			GARAGE: _garage(site, plot, rng)
			PARK: _park(site, plot, zone, rng)
			SCENE: _scene(site, plot, rng)
		# Only what belongs to the plot may stand on it.
		site.block(plot["polygon"])
	var boundaries: Dictionary = {}
	for parcel in result.world.get_parcels():
		boundaries[parcel.stable_id] = parcel.boundary
	var vacant := boundaries.duplicate()
	for plot in city.plots:
		vacant.erase(boundaries.find_key(plot["polygon"]))
	var yards: Array = []
	for item in city.buildings:
		var boundary: PackedVector2Array = boundaries.get(item.building.parent_id, PackedVector2Array())
		var front := _front(boundary, city.lines)
		vacant.erase(item.building.parent_id)
		if boundary.is_empty() or front.is_empty():
			continue
		yards.append([item, boundary, front])
		_pave(site, item, boundary, front, rng)
	Streets.plan(result, city, site)
	var own := [site.age, site.style]
	for yard: Array in yards:
		site.age = yard[0].look.era
		site.style = _street_style(district, site.age)
		if yard[0].building.has_meta(&"farm"):
			_farm(site, yard[1], yard[2], rng)
			continue
		match yard[0].look.zone:
			Region.INDUSTRIAL: _yard(site, yard[0], yard[1], yard[2], rng)
			Region.ADMINISTRATIVE: _civic(site, yard[0], yard[1], yard[2], rng)
			Region.COMMERCIAL: _back_lane(site, yard[0], yard[1], yard[2], rng)
			_: _garden(site, yard[0], yard[1], yard[2], rng)
		for type: String in Services.NEEDS.get(yard[0].need, {}).get("yard", []):
			_some(site, yard[1], StringName(type), 1, 0.3, [yard[2]["in"], -yard[2]["in"], yard[2]["along"]], 24, rng)
		_belongings(site, yard[1], yard[2], District.DISTRICTS[yard[0].look.district]["yard"] + District.level()["yard"], rng)
	site.age = own[0]
	site.style = own[1]
	for id: StringName in vacant:
		var front := _front(vacant[id], city.lines)
		if District.DISTRICTS[district].has("scene") and not front.is_empty() and front["width"] > 14.0 and front["depth"] > 14.0:
			_scene(site, {"scene": District.DISTRICTS[district]["scene"], "polygon": vacant[id], "front": front}, rng)
			continue
		_vacant(site, vacant[id], zone, rng)


## Furniture style of the benches and lamps of a district.
static func _street_style(district: StringName, age: StringName) -> String:
	# Roads outside the city have the plain benches and lamps of its homes.
	return Kit.STYLES["%s_%s" % [district if District.DISTRICTS.has(district) else &"residential", age if Kit.period == Kit.MODERN else Kit.period]]["inside"]


## Things people keep beside their building, where there is room left for them.
static func _belongings(site: Site, boundary: PackedVector2Array, front: Dictionary, types: Array, rng: RandomNumberGenerator) -> void:
	for type: String in types:
		if rng.randf() < 0.4:
			_some(site, boundary, StringName(type), 1, 0.25, [front["in"], -front["in"], front["along"], -front["along"]], 7, rng)


## Up to `count` pieces at random free spots of a plot.
static func _some(site: Site, polygon: PackedVector2Array, type: StringName, count: int, room: float, facings: Array, tries: int, rng: RandomNumberGenerator, lift := 0.0) -> void:
	var bounds := FoundationBlockRecord._bounds_for_boundary(polygon)
	for attempt in tries:
		var at := bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size
		if count > 0 and Geometry2D.is_point_in_polygon(at, polygon) and site.put(type, at, facings[rng.randi_range(0, facings.size() - 1)], Vector3.ONE, room, lift):
			count -= 1


## Fills a plot with one of District.SCENES.
static func _scene(site: Site, plot: Dictionary, rng: RandomNumberGenerator) -> void:
	var scene: Dictionary = District.SCENES[plot["scene"]]
	var front: Dictionary = plot["front"]
	var wide: float = front["width"]
	var deep: float = front["depth"]
	var inner := Geometry2D.offset_polygon(plot["polygon"], -0.6, Geometry2D.JOIN_MITER)
	if inner.is_empty():
		return
	site.city.surfaces.append([plot["polygon"], Surface.GRASS if scene["ground"] in ["ground_grass", SOIL] else Surface.GRAVEL])
	site.paint(inner[0], Color.WHITE, 0.045, scene["ground"])
	var way := _quad(front, wide * 0.5 - 1.5, wide * 0.5 + 1.5, -0.1, 3.0)
	site.block(way)
	var facings := [-front["in"], -front["in"], front["along"], -front["along"]]
	var size: float = clampf(wide * deep / 750.0, 0.6, 3.0)
	# With a real sea nobody digs ponds, nor on ground left over between buildings.
	if scene.has("water") and plot.has("kind") and (not site.ground.has_meta(&"region") or site.ground.get_meta(&"region").sea == Vector2i.ZERO):
		var basin := Geometry2D.intersect_polygons(_quad(front, 2.5, wide - 2.5, deep * (1.0 - float(scene["water"])), deep - 2.5), Geometry2D.offset_polygon(inner[0], -1.5)[0])
		if not basin.is_empty():
			_basin(site, plot, basin[0])
			# Clear of the banks, which keep the height of the ground around them.
			var before: int = site.city.street.size()
			var deep_part := Geometry2D.offset_polygon(basin[0], -1.3)
			for item: Array in scene["afloat"] if not deep_part.is_empty() else []:
				_some(site, deep_part[0], StringName(item[0]), ceili(item[1] * size), item[2], facings, item[1] * 12, rng, AFLOAT)
			# All at the same height above the water, whatever the bottom is like.
			for piece: Dictionary in site.city.street.slice(before):
				piece["transform"].origin.y = plot["surface"] - 0.17
			site.block(basin[0])
	match plot["scene"]:
		&"forecourt": _forecourt(site, front)
		&"cemetery": _graves(site, front, rng)
		&"stadium": _stadium(site, plot, rng)
	var first: int = site.city.street.size()
	for item: Array in scene["items"]:
		var count := ceili(item[1] * size) if item[1] > 1 else 1
		_some(site, inner[0], StringName(item[0]), count, item[2], facings, count * 14, rng)
	if scene.has("edge"):
		if scene["edge"] == &"fence_mesh":
			site.put(&"gatehouse", _at(front, wide * 0.5 - 5.2, 0.8), -front["in"], Vector3(0.9, 1.0, 1.0), 0.0)
		_edge(site, plot["polygon"], scene["edge"], 0.4, rng, 1.0)


	for piece: Dictionary in site.city.street.slice(first):
		if Kit.type_of(piece["asset"]) == "home":
			_furnish_home(site.city, piece, rng)


## Pumps under a roof beside the street.
static func _forecourt(site: Site, front: Dictionary) -> void:
	var middle := _at(front, front["width"] * 0.5, 8.0)
	for x: float in [-2.6, 2.6]:
		site.put(&"fuel_pump", middle + front["along"] * x, front["along"], Vector3.ONE, 0.0)
	_stand(site, Kit.one_of(&"station_canopy", 0, site.age), middle, -front["in"], site.height(middle))
	site.block(_quad(front, front["width"] * 0.5 - 7.0, front["width"] * 0.5 + 7.0, 0.0, 12.5))


static func _graves(site: Site, front: Dictionary, rng: RandomNumberGenerator) -> void:
	site.put(&"cemetery_gate", _at(front, front["width"] * 0.5, 1.2), -front["in"], Vector3.ONE, 0.2)
	site.block(_quad(front, front["width"] * 0.5 - 1.4, front["width"] * 0.5 + 1.4, 0.0, front["depth"] - 8.0))
	var y := 7.0
	while y < front["depth"] - 9.0:
		var x := 3.0
		while x < front["width"] - 2.5:
			if rng.randf() < 0.86:
				site.put(&"grave", _at(front, x, y), -front["in"], Vector3.ONE, 0.1)
			x += 1.9
		y += 3.2


## Two tiers of stands round a field, open in the middle of the front.
static func _stadium(site: Site, plot: Dictionary, rng: RandomNumberGenerator) -> void:
	var front: Dictionary = plot["front"]
	var look := String(Kit.one_of(&"stands", rng.randi(), site.age)).get_slice("@", 0).trim_suffix("_corner").trim_suffix("_upper")
	# All four pieces of the same make.
	var parts := [&"stands", &"stands_corner", &"stands_upper", &"stands_upper_corner"].map(func(type: StringName) -> StringName: return StringName(String(type).replace("stands", look)))
	var low: StringName = Kit.one_of(parts[0], 0, site.age)
	var end: Vector3 = Kit.anchor(parts[1], "join_right")
	var turn: Vector3 = Kit.anchor(parts[1], "join_left")
	var bevel := end.x - turn.x
	var field: Vector2 = Vector2(6.0, 3.0) * Kit.SIZES[low].x + Vector2.ONE * bevel * 2.0
	var tiers := [[parts[0], Kit.anchor(low, "join_right"), parts[1], 0.0], [parts[2], Kit.anchor(parts[2], "join_right"), parts[3], Kit.SIZES[low].z]]
	var center := _at(front, front["width"] * 0.5, front["depth"] * 0.5)
	var base := site.height(center)
	for side in 4:
		# Out of the field towards this side; 0 is the street. The pieces look into the field.
		var out: Vector2 = [-front["in"], front["along"], front["in"], -front["along"]][side]
		var wide: float = field.x if side % 2 == 0 else field.y
		var deep: float = (field.y if side % 2 == 0 else field.x) * 0.5
		var frame := Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.y)), Vector3(center.x + out.x * deep, base, center.y + out.y * deep))
		var count := roundi((wide - bevel * 2.0) / Kit.SIZES[low].x)
		for tier: Array in tiers:
			var join: Vector3 = tier[1]
			for index in count:
				if side == 0 and (index == count / 2 or index == count / 2 - 1):
					continue
				_stand_at(site, Kit.one_of(tier[0], 0, site.age), frame.translated_local(Vector3((index - (count - 1) * 0.5) * Kit.SIZES[low].x, 0.0, -tier[3] - join.z)))
			var corner: Vector3 = Kit.anchor(tier[2], "join_left")
			_stand_at(site, Kit.one_of(tier[2], 0, site.age), frame.translated_local(Vector3(count * 0.5 * Kit.SIZES[low].x - corner.x, 0.0, -tier[3] - corner.z)))
	for line: Rect2 in [Rect2(-0.47, -0.45, 0.94, 0.012), Rect2(-0.47, 0.438, 0.94, 0.012), Rect2(-0.47, -0.45, 0.006, 0.9), Rect2(0.464, -0.45, 0.006, 0.9), Rect2(-0.003, -0.45, 0.006, 0.9)]:
		var corners := PackedVector2Array()
		for corner: Vector2 in [line.position, Vector2(line.end.x, line.position.y), line.end, Vector2(line.position.x, line.end.y)]:
			corners.append(center + front["along"] * corner.x * field.x + front["in"] * corner.y * field.y)
		site.paint(corners, PAINT, 0.06)
	for side: float in [-1.0, 1.0]:
		site.put(&"goalposts", center + front["along"] * side * field.x * 0.44, front["along"] * -side)
		site.put(&"flagpole", _at(front, front["width"] * 0.5 + side * 5.5, 2.5), -front["in"])
	site.block(_quad(front, 1.0, front["width"] - 1.0, 0.0, front["depth"] - 1.0))


static func _stand(site: Site, asset: StringName, at: Vector2, facing: Vector2, height: float) -> void:
	if not asset.is_empty():
		_stand_at(site, asset, Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(at.x, height, at.y)))


## Puts a piece exactly where it belongs, whatever the ground is like.
static func _stand_at(site: Site, asset: StringName, frame: Transform3D) -> void:
	site.city.street.append({"asset": asset, "transform": frame, "scale": Vector3.ONE, "size": Kit.SIZES[asset], "id": StringName("out_%d_%s" % [site.city.street.size(), asset])})
	site.block(Gen.box_corners_2d(frame, Kit.SIZES[asset]))


## The outline and height of the space inside a home, and its doorway:
## {"outline", "height", "door": [left, right], "in"} or empty for a model that is closed.
static func home_inside(piece: Dictionary) -> Dictionary:
	var asset: StringName = piece["asset"]
	var anchors: Dictionary = Kit.PIECES[asset]["anchors"]
	if not anchors.has("inner_0"):
		return {}
	var frame: Transform3D = piece["transform"]
	var outline := PackedVector2Array()
	while anchors.has("inner_%d" % outline.size()):
		var corner := frame * Vector3(Kit.anchor(asset, "inner_%d" % outline.size()))
		outline.append(Vector2(corner.x, corner.z))
	var left := frame * Vector3(Kit.anchor(asset, "door_left"))
	var right := frame * Vector3(Kit.anchor(asset, "door_right"))
	return {"outline": outline, "height": Kit.anchor(asset, "inner_0").y, "door": [Vector2(left.x, left.z), Vector2(right.x, right.z)], "in": -Vector2(frame.basis.z.x, frame.basis.z.z).normalized()}


## A fire in the middle and beds and stores along the wall, clear of the way in.
static func _furnish_home(city: RefCounted, piece: Dictionary, rng: RandomNumberGenerator) -> void:
	var home := home_inside(piece)
	if home.is_empty():
		return
	var planner: GDScript = load("res://addons/foundation/city/city_planner.gd")
	var outline: PackedVector2Array = home["outline"]
	var base: float = piece["transform"].origin.y + 0.03
	var style: String = Kit.FURNITURE.keys()[rng.randi_range(0, Kit.FURNITURE.size() - 1)]
	var pick := rng.randi()
	var way: Vector2 = home["in"]
	var door: Array = home["door"]
	var doors: Array[PackedVector2Array] = [planner._door_zone(door[0], door[1], way, 2.6, 0.0)]
	var groups: Array[Dictionary] = []
	var middle := FoundationBlockRecord._polygon_centroid(outline)
	if absf(FoundationBlockRecord._signed_area(outline)) > 14.0:
		var hearth: Dictionary = planner._make_group(Furniture.arrange([["fire_pit", "mid"]], style, pick, home["height"]), Transform3D(Basis.IDENTITY, Vector3(middle.x, base, middle.y) + Vector3(way.x, 0.0, way.y) * 0.5))
		if planner._fits(hearth, outline, doors, groups, 0.5):
			groups.append(hearth)
	for name: StringName in [&"bedroll", &"bedroll", &"chest", &"drying", &"bedroll", &"craft"]:
		planner._place_on_wall(Furniture.arrange(Furniture.WALL_GROUPS[name], style, pick, home["height"]), outline, base, doors, [] as Array[PackedVector2Array], groups, rng, 0.35, (door[0] + door[1]) * 0.5, 0.0)
	for group in groups:
		for each: Dictionary in group["pieces"]:
			each["id"] = StringName("home_%d_%s" % [city.street.size(), each["asset"]])
			each["indoor"] = true
			city.street.append(each)


## Digs a shallow pool with banks to walk up, and fills it.
static func _basin(site: Site, plot: Dictionary, polygon: PackedVector2Array) -> void:
	var base := INF
	for point in polygon:
		base = minf(base, site.height(point))
	for step in 3:
		for part in Geometry2D.offset_polygon(polygon, -1.3 * float(step + 1)):
			load("res://addons/foundation/city/city_planner.gd").lower_ground(site.ground.terrain, site.ground.terrain_origin, part, base - 0.25 * float(step + 1))
	plot["water"] = polygon
	plot["surface"] = base - WATER_DROP


static func _car(rng: RandomNumberGenerator) -> StringName:
	return Streets.car(rng)


## Lays a ground texture over a plot, up to `inset` from its edge.
static func _cover(site: Site, boundary: PackedVector2Array, inset: float, surface: String) -> void:
	for piece in Geometry2D.offset_polygon(boundary, -inset, Geometry2D.JOIN_MITER) if inset > 0.0 else [boundary]:
		site.paint(piece, Color.WHITE, 0.035, surface)


static func _at(front: Dictionary, x: float, y: float) -> Vector2:
	return front["a"] + front["along"] * x + front["in"] * y


## Where a drive over the pavement starts at the back of its dropped kerb, which it gets here.
static func _mouth(site: Site, front: Dictionary, x: float, wide: float) -> float:
	var gap := minf(Roads.reach(site.city.lines, _at(front, x, 0.0), -front["in"]), front["gap"] + 4.0)
	site.city.drops.append({"at": _at(front, x, -gap), "out": front["in"], "half": wide * 0.5})
	return -gap + (Roads.KERB + Roads.SLOPE if Roads.step(site.ground) > 0.0 else 0.05)


## Whether a drive meets a road, and far enough from the next corner, where people cross and cars stop.
static func _clear_of_corner(site: Site, front: Dictionary, x: float) -> bool:
	var mouth := _at(front, x, -front["gap"])
	return front["gap"] < NO_ROAD and not site.city.lines.any(func(street: Dictionary) -> bool:
		return absf((street["b"] - street["a"] as Vector2).normalized().cross(front["along"])) > 0.2 and Geometry2D.get_closest_point_to_segment(mouth, street["a"], street["b"]).distance_to(mouth) < Roads.half(street) + Streets.STOP + 2.0)


static func _quad(front: Dictionary, x0: float, x1: float, y0: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([_at(front, x0, y0), _at(front, x1, y0), _at(front, x1, y1), _at(front, x0, y1)])


# --- Paving and driveways

static func _pave(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var zone: StringName = item.look.zone
	match zone:
		Region.INDUSTRIAL:
			site.city.surfaces.append([boundary, Surface.GRAVEL if item.look.era == Style.OLD else Surface.ASPHALT])
			_cover(site, boundary, 0.0, {Style.OLD: GRAVEL, Style.MID: CONCRETE, Style.NEW: ASPHALT}[item.look.era])
		Region.COMMERCIAL:
			_cover(site, boundary, 0.0, {Style.OLD: COBBLE, Style.MID: BRICK if item.look.letter == "a" else PAVING, Style.NEW: PAVING}[item.look.era])
		Region.ADMINISTRATIVE:
			# A paved forecourt as wide as the building, lawns around it.
			var span := _span(item.building.footprint, front)
			site.paint(_quad(front, span.x, span.y, -0.1, span.z + 0.2), Color.WHITE, 0.05, BRICK if item.look.era == Style.OLD else PAVING)
	if item.enterable and zone != Region.COMMERCIAL:
		var door := Vector2(item.ramp["bottom"].x, item.ramp["bottom"].z)
		var out: Vector2 = (item.street - door).normalized()
		var side := out.orthogonal() * (1.2 if zone == Region.RESIDENTIAL else 1.9) * 0.5
		var end: Vector2 = item.street - out * (Roads.corridor(Roads.nearest(site.city.lines, item.street)) - 0.1)
		if (end - door).dot(out) > 0.0:
			site.paint(PackedVector2Array([door - side - out * 0.3, end - side, end + side, door + side - out * 0.3]), Color.WHITE, 0.07, {Style.OLD: BRICK, Style.MID: CONCRETE, Style.NEW: PAVING}[item.look.era])
	if item.kind == Layout.WAREHOUSE:
		_gates(site, item, front)
	if not item.gates.is_empty() or zone == Region.COMMERCIAL or (zone == Region.RESIDENTIAL and item.kind != Layout.HOUSE) or item.building.has_meta(&"farm"):
		return
	if item.building.has_meta(&"garage"):
		var local: Vector2 = item.building.get_meta(&"garage") - front["a"]
		var x: float = local.dot(front["along"])
		var y: float = local.dot(front["in"])
		site.age = item.look.era
		var drive := _quad(front, x - 1.6, x + 1.6, -front["gap"] + 0.05, y - Shapes.GARAGE.y * 0.5)
		if site.is_free(drive, 1) and _clear_of_corner(site, front, x):
			# Houses of one plan share a make of garage. It has no floor of its own.
			var makes: Array = Kit.GROUPS.get(&"garage", []).filter(func(id: StringName) -> bool: return String(id).ends_with("_single") and String(site.age) in Kit.PIECES[id].get("ages", [String(site.age)]))
			if not makes.is_empty():
				site.put(makes[int(item.building.get_meta(&"plan")) % makes.size()], _at(front, x, y), -front["in"])
			site.paint(_quad(front, x - 1.6, x + 1.6, _mouth(site, front, x, 3.2), y + 2.8), Color.WHITE, 0.1, CONCRETE)
			if rng.randf() < 0.6:
				site.put(_car(rng), _at(front, x, 3.2), front["in"], Vector3.ONE, 0.0, 0.1)
			site.block(drive)
			return
	var wide := 3.0 if zone == Region.RESIDENTIAL else 5.0
	for x: float in ([front["width"] - wide - 0.5, 0.5] if rng.randf() < 0.5 else [0.5, front["width"] - wide - 0.5]):
		for deep: float in [13.0, 9.0, 6.0]:
			var drive := _quad(front, x, x + wide, -front["gap"] + 0.05, deep)
			if x < 0.0 or not site.is_free(drive, 1) or not _clear_of_corner(site, front, x + wide * 0.5) or not Geometry2D.clip_polygons(_quad(front, x, x + wide, 0.0, deep), boundary).is_empty():
				continue
			site.paint(_quad(front, x, x + wide, _mouth(site, front, x + wide * 0.5, wide), deep), Color.WHITE, 0.1, ASPHALT if zone != Region.RESIDENTIAL else {Style.OLD: GRAVEL, Style.MID: CONCRETE, Style.NEW: BRICK}[item.look.era])
			if zone == Region.RESIDENTIAL and rng.randf() < 0.65:
				site.put(_car(rng), _at(front, x + wide * 0.5, 3.2), front["in"] if rng.randf() < 0.6 else -front["in"], Vector3.ONE, 0.0, 0.1)
			site.block(drive)
			return


## Garage doors go where lorries can drive straight in from the street: in a row on the longest wall that faces
## it, as far from the front door as they can. Each has a ramp up to the floor and a drive to the road.
static func _gates(site: Site, item: RefCounted, front: Dictionary) -> void:
	var asset := Style.gate_for(item)
	if asset.is_empty():
		return
	var footprint: PackedVector2Array = item.building.footprint
	var floor_height: float = item.base()
	var door: Vector2 = (item.door_start + item.door_end) * 0.5
	var best: Array[Dictionary] = []
	var at_door := false
	for index in footprint.size():
		var a := footprint[index]
		var b := footprint[(index + 1) % footprint.size()]
		var length := a.distance_to(b)
		var along := (b - a) / maxf(length, 0.01)
		# Walls that face the street run along it with the building behind them.
		if length < GATE_STEP + 0.6 or absf(along.dot(front["along"])) < 0.99 or not Geometry2D.is_point_in_polygon((a + b) * 0.5 + front["in"] * 0.2, footprint):
			continue
		var row: Array[Dictionary] = []
		var from_start := not door.is_finite() or a.distance_to(door) > b.distance_to(door)
		var x := GATE_STEP * 0.5 + 0.3
		while x < length - GATE_STEP * 0.5 and row.size() < clampi(floori(length / 8.0), 1, 3):
			var at := a + along * (x if from_start else length - x)
			var deep: float = (at - front["a"]).dot(front["in"]) + front["gap"]
			var top := Vector3(at.x, floor_height, at.y)
			var reach := deep - 0.3
			for step in range(1, 12):
				var foot: Vector2 = at - front["in"] * minf(step * 0.75, reach)
				var drop := floor_height - site.height(foot)
				if absf(drop) <= GATE_SLOPE * at.distance_to(foot):
					reach = at.distance_to(foot)
					break
			var bottom: Vector2 = at - front["in"] * reach
			var drive := PackedVector2Array([at - along * 1.7 - front["in"] * 0.35, at + along * 1.7 - front["in"] * 0.35, at + along * 1.7 - front["in"] * (deep - 0.05), at - along * 1.7 - front["in"] * (deep - 0.05)])
			var clear := not door.is_finite() or Geometry2D.get_closest_point_to_segment(door, a, b).distance_to(door) > 0.1 or at.distance_to(door) > 3.2
			if clear and absf(floor_height - site.height(bottom)) <= GATE_SLOPE * reach + 0.02 and site.is_free(drive, 1):
				row.append({"wall": index, "x": (at - a).dot(along), "asset": asset, "drive": [bottom, along, deep - reach], "ramp": {"top": top, "bottom": Vector3(bottom.x, site.height(bottom), bottom.y), "width": 3.4, "thickness": 0.3}})
			x += GATE_STEP if not row.is_empty() else 0.5
		# The hall is behind the wall with the front door, so that wall comes first.
		if row.size() > best.size() and not at_door:
			best = row
			at_door = door.is_finite() and Geometry2D.get_closest_point_to_segment(door, a, b).distance_to(door) < 0.1
		elif not row.is_empty() and door.is_finite() and Geometry2D.get_closest_point_to_segment(door, a, b).distance_to(door) < 0.1:
			best = row
			at_door = true
	for gate in best:
		var bottom: Vector2 = gate["drive"][0]
		var side: Vector2 = gate["drive"][1] * 1.7
		var end: Vector2 = bottom - front["in"] * (gate["drive"][2] - 0.05)
		if gate["drive"][2] > 0.3:
			var x: float = (bottom - front["a"]).dot(front["along"])
			var mouth := _at(front, x, _mouth(site, front, x, 3.4))
			if (bottom - mouth).dot(front["in"]) > 0.1:
				site.paint(PackedVector2Array([bottom - side, bottom + side, mouth + side, mouth - side]), Color.WHITE, 0.1, CONCRETE)
		var up := Vector2(gate["ramp"]["top"].x, gate["ramp"]["top"].z)
		site.block(PackedVector2Array([up - side, up + side, end + side, end - side]))
		gate.erase("drive")
	item.gates.assign(best)


## A footprint seen from the street: (first x, last x, distance of the nearest wall).
static func _span(footprint: PackedVector2Array, front: Dictionary) -> Vector3:
	var span := Vector3(INF, -INF, INF)
	for point in footprint:
		var local: Vector2 = point - front["a"]
		span = Vector3(minf(span.x, local.dot(front["along"])), maxf(span.y, local.dot(front["along"])), minf(span.z, local.dot(front["in"])))
	return span


# --- Parking

## Rows of stalls with an aisle beside each, joined by one drive from the street. Returns stall
## centres and directions in plot coordinates: [x, y, +1 when the nose points into the plot].
static func stalls(width: float, depth: float, drive: float, half_drive: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var y := 0.0
	var count := int(width / STALL.x)
	var margin := (width - float(count) * STALL.x) * 0.5
	var last := floorf((depth + 0.01) / (STALL.y * 2.0 + AISLE)) * (STALL.y * 2.0 + AISLE)
	while y + STALL.y + AISLE <= depth + 0.01:
		for row: Array in [[y + STALL.y * 0.5, 1.0], [y + STALL.y * 1.5 + AISLE, -1.0]]:
			if row[0] + STALL.y * 0.5 > depth + 0.01:
				continue
			for index in count:
				var x := margin + (float(index) + 0.5) * STALL.x
				# The drive passes through every row but the last.
				if row[0] < last - STALL.y and absf(x - drive) < half_drive + STALL.x * 0.5:
					continue
				out.append(Vector3(x, row[0], row[1]))
		y += STALL.y * 2.0 + AISLE
	return out


## The bays of a car park that lie wholly on its plot: x and y from the front corner, and which way the nose points.
static func _spaces(front: Dictionary, polygon: PackedVector2Array) -> Array[Vector3]:
	var margin := 1.3
	var inner := Geometry2D.offset_polygon(polygon, -0.9, Geometry2D.JOIN_MITER)
	var out: Array[Vector3] = []
	for stall in stalls(front["width"] - margin * 2.0, front["depth"] - margin * 2.0, front["width"] * 0.5 - margin, DRIVE * 0.5):
		var x := stall.x + margin
		var y := stall.y + margin
		var bay := _quad(front, x - STALL.x * 0.5, x + STALL.x * 0.5, y - STALL.y * 0.5, y + STALL.y * 0.5)
		if not inner.is_empty() and Geometry2D.clip_polygons(bay, inner[0]).is_empty():
			out.append(Vector3(x, y, stall.z))
	return out


static func _lot(site: Site, plot: Dictionary, zone: StringName, rng: RandomNumberGenerator) -> void:
	var front: Dictionary = plot["front"]
	var inner := Geometry2D.offset_polygon(plot["polygon"], -0.9, Geometry2D.JOIN_MITER)
	if inner.is_empty():
		return
	site.paint(inner[0], Color.WHITE, 0.05, ASPHALT)
	var drive: float = front["width"] * 0.5
	var entry := _quad(front, drive - DRIVE * 0.5, drive + DRIVE * 0.5, -front["gap"] + 0.05, 1.2)
	site.paint(_quad(front, drive - DRIVE * 0.5, drive + DRIVE * 0.5, _mouth(site, front, drive, DRIVE), 1.2), Color.WHITE, 0.1, ASPHALT)
	site.block(entry)
	var spaces := 0
	var row: Array[Vector2] = []
	for stall in _spaces(front, plot["polygon"]):
		var x := stall.x
		var y := stall.y
		spaces += 1
		# Three in a row take a piece of the kit; the lines are painted anyway, for slopes and odd ends.
		if not row.is_empty() and (absf(row[-1].y - y) > 0.1 or absf(absf(row[-1].x - x) - STALL.x) > 0.1):
			row.clear()
		row.append(Vector2(x, y))
		if row.size() == 3:
			_bays(site, &"parking_bays_accessible" if spaces == 3 else (&"parking_bays_arrow" if spaces % 4 == 0 else &"parking_bays_none"), _at(front, row[1].x, y), front["in"] * stall.z)
			row.clear()
		for edge: float in [-0.5, 0.5]:
			site.paint(_quad(front, x + edge * STALL.x - 0.05, x + edge * STALL.x + 0.05, y - STALL.y * 0.5, y + STALL.y * 0.5), PAINT, 0.08)
		if rng.randf() < 0.55:
			site.put(_car(rng), _at(front, x, y), front["in"] * stall.z * (1.0 if rng.randf() < 0.7 else -1.0), Vector3.ONE, 0.0, 0.06)
	plot["spaces"] = spaces
	site.put(&"road_sign_parking", _at(front, drive + DRIVE * 0.5 + 0.6, 0.35), -front["in"], Vector3.ONE * 1.1, 0.0)
	site.put(&"parking_gear_ticket", _at(front, drive - DRIVE * 0.5 - 0.7, 0.4), front["along"], Vector3.ONE, 0.0)
	_edge(site, plot["polygon"], &"fence_mesh" if zone == Region.INDUSTRIAL else (&"garden_wall_coping" if zone == Region.COMMERCIAL else &"hedge"), 0.42, rng, 1.0)
	for index in 3:
		site.put(&"parking_gear_charger", _at(front, drive + DRIVE * 0.5 + 3.0 + STALL.x * float(index), 0.75), front["in"], Vector3.ONE, 0.0)
	for corner: float in [0.06, 0.94]:
		site.put(&"parking_gear_lamp", _at(front, front["width"] * corner, front["depth"] * 0.5), front["along"] * (1.0 if corner < 0.5 else -1.0), Vector3.ONE, 0.0)


## Lies flat on level ground, so it claims nothing and cars can stand on it.
static func _bays(site: Site, asset: StringName, at: Vector2, facing: Vector2) -> void:
	var scale := Vector3(STALL.x * 3.0 / Kit.SIZES[asset].x, 1.0, 1.0)
	var frame := Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(at.x, site.height(at) + 0.02, at.y))
	for point in Gen.box_corners_2d(frame, Kit.SIZES[asset] * scale):
		if absf(site.height(point) - site.height(at)) > 0.05:
			return
	var foot := Kit.anchor(asset, "foot")
	frame = frame.translated_local(-Vector3(foot.x, 0.0, foot.z))
	site.city.street.append({"asset": asset, "transform": frame, "scale": scale, "size": Kit.SIZES[asset] * scale, "id": StringName("out_%d_%s" % [site.city.street.size(), asset])})


static func _garage_outline(front: Dictionary) -> PackedVector2Array:
	var x0: float = (front["width"] - DECK.x - RAMP) * 0.5
	return _quad(front, x0, x0 + DECK.x + RAMP, 3.0, 3.0 + DECK.y)


static func _garage(site: Site, plot: Dictionary, rng: RandomNumberGenerator) -> void:
	var front: Dictionary = plot["front"]
	var size := Vector2(DECK.x + RAMP, DECK.y)
	var x0: float = (front["width"] - size.x) * 0.5
	var y0 := 3.0
	var outline := _garage_outline(front)
	var entry := _at(front, x0 + DECK.x * 0.5, y0)
	var base := site.height(entry) + 0.12
	# Lower the ground under the decks and find out how far down the walls must reach.
	load("res://addons/foundation/city/city_planner.gd").lower_ground(site.ground.terrain, site.ground.terrain_origin, outline, base - 0.05)
	var low := base
	for point in outline:
		low = minf(low, site.height(point))
	var x_axis := Vector3(front["along"].x, 0.0, front["along"].y)
	var z_axis := Vector3(front["in"].x, 0.0, front["in"].y)
	var origin := _at(front, x0, y0)
	# The axes may form a left-handed frame; the builder only uses it to map points.
	plot["frame"] = Transform3D(Basis(x_axis, Vector3.UP, z_axis), Vector3(origin.x, base, origin.y))
	plot["low"] = low - 0.5
	# From the ground before the way in up to the floor.
	var foot := _at(front, x0 + DECK.x * 0.5, y0 - 2.4)
	plot["ramp"] = {"top": Vector3(entry.x, base, entry.y), "bottom": Vector3(foot.x, site.height(foot) + 0.02, foot.y), "width": 6.0}
	plot["outline"] = outline
	var spaces := 0
	var cars: Array[Dictionary] = []
	for level in range(int(plot["levels"])):
		for side: float in [0.0, 1.0]:
			for index in int((DECK.y - 1.0) / STALL.x):
				var z := 0.8 + (float(index) + 0.5) * STALL.x
				var x := STALL.y * 0.5 + 0.1 if side == 0.0 else DECK.x - STALL.y * 0.5 - 0.1
				# The ramp starts and lands beside the far row, which has to stay open there.
				if side == 1.0 and (z < RAMP_FROM + 0.2 or z > RAMP_TO - 1.0):
					continue
				spaces += 1
				if rng.randf() < 0.5 - 0.08 * float(level):
					var nose: Vector2 = front["along"] * (1.0 if side == 1.0 else -1.0) * (1.0 if rng.randf() < 0.75 else -1.0)
					var at := _at(front, x0 + x, y0 + z)
					var asset := Kit.one_of(_car(rng), rng.randi(), site.age)
					cars.append({"asset": asset, "transform": Transform3D(Basis(Vector3.UP, atan2(nose.x, nose.y)), Vector3(at.x, base + float(level) * STOREY, at.y)), "scale": Vector3.ONE, "size": Kit.SIZES[asset], "id": StringName("garage_%d" % cars.size())})
	plot["cars"] = cars
	plot["spaces"] = spaces
	var drive := _quad(front, x0 + DECK.x * 0.5 - 3.0, x0 + DECK.x * 0.5 + 3.0, -front["gap"] + 0.05, y0 + 0.1)
	site.paint(_quad(front, x0 + DECK.x * 0.5 - 3.0, x0 + DECK.x * 0.5 + 3.0, _mouth(site, front, x0 + DECK.x * 0.5, 6.0), y0 + 0.1), Color.WHITE, 0.11, ASPHALT)
	site.block(drive)
	site.block(outline)
	site.put(&"road_sign_parking", _at(front, x0 + DECK.x * 0.5 + 3.7, 1.0), -front["in"], Vector3.ONE * 1.1, 0.0)
	# The barrier closes the way in and leaves the way out open.
	site.put(&"parking_gear_barrier", _at(front, x0 + DECK.x * 0.5 + 1.4, 1.9), -front["in"], Vector3(0.8, 1.0, 1.0), -0.3, 0.1, 0)
	site.put(&"parking_gear_ticket", _at(front, x0 + DECK.x * 0.5 + 3.4, 2.4), front["along"], Vector3.ONE, 0.0)
	for x: float in [1.2, front["width"] - 1.2]:
		site.put(&"shrub_ball", _at(front, x, 1.4), front["in"])


# --- Parks

static func _park(site: Site, plot: Dictionary, zone: StringName, rng: RandomNumberGenerator) -> void:
	var front: Dictionary = plot["front"]
	var w: float = front["width"]
	var d: float = front["depth"]
	var polygon: PackedVector2Array = plot["polygon"]
	plot["name"] = ["Memorial Gardens", "Fountain Square", "Lime Tree Park", "Jubilee Gardens", "Rose Garden", "Orchard Green"][rng.randi_range(0, 5)]
	site.city.surfaces.append([Geometry2D.offset_polygon(polygon, 1.0)[0], Surface.GRASS])
	var path: String = [GRAVEL, BRICK, PAVING][rng.randi_range(0, 2)]
	var middle := _at(front, w * 0.5, d * 0.5)
	for strip: PackedVector2Array in [_quad(front, w * 0.5 - 1.1, w * 0.5 + 1.1, -0.1, d - 1.5), _quad(front, 1.5, w - 1.5, d * 0.5 - 0.9, d * 0.5 + 0.9)]:
		site.paint(Geometry2D.intersect_polygons(strip, Geometry2D.offset_polygon(polygon, 1.0)[0])[0], Color.WHITE, 0.05, path)
	var circle := PackedVector2Array()
	for step in 16:
		circle.append(middle + Vector2.from_angle(TAU * float(step) / 16.0) * minf(w, d) * 0.21)
	site.paint(circle, Color.WHITE, 0.06, path)
	var play := zone == Region.RESIDENTIAL
	site.put([&"monument", &"fountain"][rng.randi_range(0, 1)], middle, -front["in"], Vector3.ONE * (1.2 if not play else 0.9), 0.6)
	for step in 4:
		var out := Vector2.from_angle(TAU * (float(step) + 0.5) / 4.0).rotated(front["along"].angle())
		site.put(&"park_bench", middle + out * minf(w, d) * 0.2, -out, Vector3.ONE, 0.2)
	site.put(&"litter_bin", _at(front, w * 0.5 + 1.8, 2.0), -front["in"])
	site.put(&"phone_booth", _at(front, w * 0.5 - 2.2, 1.6), front["along"])
	for x: float in [w * 0.5 - 1.7, w * 0.5 + 1.7]:
		site.put(&"street_lamp", _at(front, x, d * 0.27), Vector2(-front["in"].y, front["in"].x), Vector3.ONE * 1.1)
	# Keep the paths clear for what follows.
	site.block(_quad(front, w * 0.5 - 1.1, w * 0.5 + 1.1, 0.0, d))
	site.block(_quad(front, 0.0, w, d * 0.5 - 0.9, d * 0.5 + 0.9))
	if play:
		var rides: Array[StringName] = [&"play_equipment_swings", &"play_equipment_slide", &"play_equipment_climber", &"play_equipment_seesaw"]
		for index in 4:
			var spot := Vector2(w * (0.17 if index % 2 == 0 else 0.34), d * (0.66 if index < 2 else 0.86))
			site.put(rides[index], _at(front, spot.x, spot.y), -front["in"], Vector3.ONE, 0.7)
	else:
		site.put(&"pergola", _at(front, w * 0.22, d * 0.78), -front["in"], Vector3.ONE, 0.4)
	for index in 2:
		site.put(&"picnic_table", _at(front, w * (0.7 + 0.16 * float(index)), d * 0.75), front["along"], Vector3.ONE, 0.6)
		site.put(&"flower_bed", _at(front, w * (0.24 + 0.52 * float(index)), d * 0.5 - 1.8), front["in"], Vector3.ONE, 0.1)
	for attempt in 26:
		var at := _at(front, rng.randf_range(1.8, w - 1.8), rng.randf_range(1.8, d - 1.8))
		if Geometry2D.is_point_in_polygon(at, polygon):
			site.put([&"tree_round", &"tree_spreading", &"tree_columnar", &"shrub_flowering", &"shrub_cone", &"rock_slab"][rng.randi_range(0, 5)], at, front["in"], Vector3.ONE * rng.randf_range(0.8, 1.15), 0.5)
	_scatter(site, polygon, [&"grass_tuft_wildflowers", &"grass_tuft_grass"], 16, Vector2(0.9, 1.3), 0.0, rng)
	_edge(site, polygon, [&"fence_iron", &"garden_wall_railing"][rng.randi_range(0, 1)] if zone != Region.RESIDENTIAL else &"hedge", 0.45, rng, 1.0)


# --- Yards

## Lines the inside of a plot with fence or hedge pieces; doors, drives and paths leave gaps.
static func _edge(site: Site, polygon: PackedVector2Array, asset: StringName, inset: float, rng: RandomNumberGenerator, share: float, only := Callable()) -> void:
	var line := Geometry2D.offset_polygon(polygon, -inset, Geometry2D.JOIN_MITER)
	if line.is_empty():
		return
	asset = Kit.one_of(asset, rng.randi(), site.age)
	if asset.is_empty():
		return
	var wide: float = Kit.SIZES[asset].x
	for index in range(line[0].size()):
		var a: Vector2 = line[0][index]
		var b: Vector2 = line[0][(index + 1) % line[0].size()]
		var along := (b - a).normalized()
		var count := int((a.distance_to(b) - 0.3) / wide)
		if count < 1 or rng.randf() > share or (only.is_valid() and not only.call(a, b)):
			continue
		var stretch := (a.distance_to(b) - 0.2) / (float(count) * wide)
		for step in count:
			site.put(asset, a + along * (0.1 + (float(step) + 0.5) * wide * stretch), along.orthogonal(), Vector3(stretch, 1.0, 1.0), -0.02)


static func _scatter(site: Site, polygon: PackedVector2Array, assets: Array, tries: int, scale: Vector2, room: float, rng: RandomNumberGenerator, facing := Vector2.ZERO) -> void:
	var bounds := FoundationBlockRecord._bounds_for_boundary(polygon)
	for attempt in tries:
		var at := bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size
		if Geometry2D.is_point_in_polygon(at, polygon):
			site.put(assets[rng.randi_range(0, assets.size() - 1)], at, Vector2.from_angle(rng.randf() * TAU) if facing == Vector2.ZERO else facing, Vector3.ONE * rng.randf_range(scale.x, scale.y), room)


static func _garden(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var inward: Vector2 = front["in"]
	var span := _span(item.building.footprint, front)
	var line: float = span.z
	# Planting under the front windows.
	var x := span.x + 0.9
	var bushes: StringName = [&"shrub_flowering", &"shrub_ball", &"shrub_loose", &"shrub_cone", &"shrub_spiky"][rng.randi_range(0, 4)]
	if item.kind == Layout.HOUSE or rng.randf() < 0.5:
		while x < span.y - 0.6:
			site.put(bushes, _at(front, x, line - 0.95), -inward, Vector3.ONE * rng.randf_range(0.85, 1.1), 0.05)
			x += 1.7
	var fronts: Array = {Style.OLD: [&"fence_iron", &"hedge", &"garden_wall_railing", &"garden_wall_ridge"], Style.MID: [&"fence_picket", &"hedge", &"garden_wall_coping"], Style.NEW: [&"hedge", &"fence_rail", &"garden_wall_coping"]}[item.look.era]
	fronts = District.FENCES.get(item.look.district, fronts)
	var middle: Vector2 = _at(front, front["width"] * 0.5, front["depth"] * 0.5)
	if item.building.has_meta(&"plan"):
		_back_yard(site, item, boundary, front, rng)
	elif rng.randf() < 0.55:
		var kind := Kit.one_of(fronts[rng.randi_range(0, fronts.size() - 1)], rng.randi())
		# A gate stands open beside the path wherever the fence has one to match.
		if item.enterable and Kit.SIZES.has(StringName(String(kind).replace("fence", "gate"))) and String(kind).begins_with("fence"):
			var path: float = (item.door_start.lerp(item.door_end, 0.5) - front["a"]).dot(front["along"])
			site.put(StringName(String(kind).replace("fence", "gate")), _at(front, path + 2.2, 0.55), front["along"], Vector3(0.9, 1.0, 1.0), 0.0)
		_edge(site, boundary, kind, 0.4, rng, 1.0, func(a: Vector2, b: Vector2) -> bool: return ((a + b) * 0.5 - front["a"]).dot(inward) < 1.0 and absf((b - a).normalized().dot(inward)) < 0.3)
	# Neighbours share a fence: each plot builds only the ones on two of its sides.
	if not item.building.has_meta(&"plan") and rng.randf() < 0.7:
		_edge(site, boundary, &"fence_board", 0.12, rng, 1.0, func(a: Vector2, b: Vector2) -> bool: return _own_side(a, b, middle) and ((a + b) * 0.5 - front["a"]).dot(inward) > minf(line, front["depth"] * 0.3))
	if item.enterable and item.kind in [Layout.HOUSE, Layout.APARTMENTS]:
		var path: float = (item.door_start.lerp(item.door_end, 0.5) - front["a"]).dot(front["along"])
		site.put(&"house_mailbox", _at(front, path - 1.75, 0.35), -inward, Vector3.ONE, 0.15)
	if item.kind == Layout.HOUSE and not item.building.has_meta(&"plan") and rng.randf() < 0.35:
		# A shed at the back, against the fence.
		for x_share: float in [0.14, 0.86]:
			if site.put(&"shed", _at(front, front["width"] * x_share, front["depth"] - 2.0), -inward, Vector3.ONE, 0.15):
				site.put(&"log_pile_stack", _at(front, front["width"] * x_share + (2.9 if x_share < 0.5 else -2.9), front["depth"] - 1.4), -inward, Vector3.ONE, 0.1)
				break
	elif item.kind == Layout.APARTMENTS:
		_scatter(site, boundary, [&"dumpster_wheelie"], 3, Vector2.ONE, 0.2, rng, -inward)
	_scatter(site, boundary, [&"tree_round", &"tree_spreading", &"tree_columnar", &"tree_conifer"], 3, Vector2(0.75, 1.1), 0.6, rng)
	_scatter(site, boundary, [&"shrub_loose", &"shrub_flowering", &"flower_bed_open", &"flower_bed_timber", &"shrub_ball", &"rock_group", &"grass_tuft_grass"], 4, Vector2(0.8, 1.1), 0.2, rng)
	if rng.randf() < 0.18:
		_scatter(site, boundary, [&"play_equipment_swings", &"play_equipment_slide", &"picnic_table", &"pergola"], 2, Vector2.ONE, 0.5, rng)


## Behind a suburban house: a high fence all round with a way in beside the house, a deck, and what fits of a pool,
## a shed and a grill.
static func _back_yard(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var span := _span(item.building.footprint, front)
	var back := 0.0
	for point: Vector2 in item.building.footprint:
		back = maxf(back, (point - front["a"]).dot(front["in"]))
	var from := span.z + 7.6
	var yard := Geometry2D.intersect_polygons(boundary, _quad(front, -40.0, front["width"] + 40.0, from, front["depth"] + 1.0))
	if yard.is_empty():
		return
	var garage: float = (item.building.get_meta(&"garage") - front["a"]).dot(front["along"]) if item.building.has_meta(&"garage") else span.x
	var gate := span.x - 1.0 if garage > span.x else span.y + 1.0
	site.block(_quad(front, gate - 0.6, gate + 0.6, from - 0.8, from + 1.6))
	var middle := _at(front, front["width"] * 0.5, front["depth"] * 0.5)
	_edge(site, yard[0], &"privacy_fence", 0.12, rng, 1.0, func(a: Vector2, b: Vector2) -> bool: return ((a + b) * 0.5 - front["a"]).dot(front["in"]) < from + 0.5 or _own_side(a, b, middle))
	var deck := Kit.one_of(&"garden_deck", rng.randi(), site.age)
	if not deck.is_empty():
		site.put(deck, _at(front, (span.x + span.y) * 0.5, back + Kit.SIZES[deck].z * 0.5 + 0.35), front["in"], Vector3.ONE, 0.0)
	var facings := [front["in"], -front["in"], front["along"], -front["along"]]
	if rng.randf() < 0.55:
		_some(site, yard[0], &"swimming_pool", 1, 0.5, facings, 40, rng)
	if rng.randf() < 0.6:
		for x: float in [2.2, front["width"] - 2.2]:
			if site.put(&"shed", _at(front, x, front["depth"] - 2.0), -front["in"], Vector3.ONE, 0.15):
				break
	_some(site, yard[0], &"barbecue", 1, 0.3, facings, 12, rng)


## A farm: house and barn in the front corner, a track past them, and fields up to the trees on its edge.
static func _farm(site: Site, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var wide: float = front["width"]
	var deep: float = front["depth"]
	var yard := Vector2(42.0, 34.0)
	for track: PackedVector2Array in [_quad(front, yard.x, yard.x + 3.4, _mouth(site, front, yard.x + 1.7, 3.4), deep - 6.0), _quad(front, 26.0, yard.x, yard.y - 13.0, yard.y - 9.6)]:
		site.paint(track, Color.WHITE, 0.06, SOIL)
		site.block(track)
	var facings := [-front["in"], front["along"], -front["along"]]
	site.put(&"barn", _at(front, 33.0, 13.0), front["in"], Vector3.ONE, 0.5)
	for piece: Array in [["silo", 25.0, 28.5], ["silo", 30.0, 28.5], ["windmill", 6.0, 28.0]]:
		site.put(StringName(piece[0]), _at(front, piece[1], piece[2]), -front["in"], Vector3.ONE, 0.3)
	var court := _quad(front, 2.5, yard.x - 1.0, 2.0, yard.y - 1.0)
	for piece: Array in [["farm_machine", 2], ["wagon", 1], ["trough", 2], ["hay", 3], ["well", 1], ["log_pile", 1], ["outhouse", 1], ["tree", 2]]:
		_some(site, court, StringName(piece[0]), piece[1], 0.4, facings, 16, rng)
	var fields: Array[Rect2] = [
		Rect2(yard.x + 5.0, 4.0, wide - yard.x - 9.5, deep * 0.5 - 6.0), Rect2(yard.x + 5.0, deep * 0.5 + 1.0, wide - yard.x - 9.5, deep * 0.5 - 6.5),
		Rect2(4.5, yard.y + 3.0, yard.x - 6.0, deep - yard.y - 8.5)]
	for field in fields:
		var crop := Kit.one_of(&"crop_field", rng.randi(), site.age)
		if crop.is_empty() or field.size.x < 6.0 or field.size.y < 6.0:
			continue
		site.paint(_quad(front, field.position.x, field.end.x, field.position.y, field.end.y), Color("f0b541") if String(crop).contains("wheat") else Color("3f8a57") if String(crop).contains("corn") else Color(Kit.PIECES[crop]["color"]) if Kit.PIECES.has(crop) else Color("5e4a46"), 0.03)
		site.city.paint[-1]["far"] = true
		var piece: Vector3 = Kit.SIZES[crop]
		var count := (field.size / Vector2(piece.x, piece.z)).round().max(Vector2.ONE)
		var step := field.size / count
		for y in int(count.y):
			for x in int(count.x):
				var at := _at(front, field.position.x + (x + 0.5) * step.x, field.position.y + (y + 0.5) * step.y)
				var scale := Vector3(step.x / piece.x, 1.0, step.y / piece.z)
				var frame := Transform3D(Basis(Vector3.UP, atan2(-front["in"].x, -front["in"].y)), Vector3(at.x, 0.0, at.y))
				var claim := Gen.box_corners_2d(frame, piece * scale, -0.02)
				if not site.is_free(claim):
					continue
				# Fields follow the slope: a shear, not a turn, so the pieces keep meeting each other.
				var ends: Array = [frame.basis.x, frame.basis.z].map(func(axis: Vector3) -> Vector2: return Vector2(axis.x, axis.z) * 3.0)
				var rise := Vector2(site.height(at + ends[0]) - site.height(at - ends[0]), site.height(at + ends[1]) - site.height(at - ends[1])) / 6.0
				frame.basis.x.y = rise.x
				frame.basis.z.y = rise.y
				frame.origin.y = (site.height(at) + (site.height(at + ends[0]) + site.height(at - ends[0]) + site.height(at + ends[1]) + site.height(at - ends[1])) * 0.25) * 0.5 + 0.08
				site.city.street.append({"asset": crop, "transform": frame, "scale": scale, "size": piece * scale, "id": StringName("out_%d_%s" % [site.city.street.size(), crop])})
				site.block(claim)
		if rng.randf() < 0.7:
			site.put(&"scarecrow", _at(front, field.position.x - 1.0, field.get_center().y), -front["along"])
	_edge(site, boundary, &"tree_line", 1.9, rng, 1.0, func(a: Vector2, b: Vector2) -> bool: return ((a + b) * 0.5 - front["a"]).dot(front["in"]) > 4.0)
	_edge(site, boundary, District.FENCES[&"country"][rng.randi_range(0, 2)], 0.3, rng, 1.0)


## True for the sides of a plot whose shared fence this plot builds, rather than its neighbour.
static func _own_side(a: Vector2, b: Vector2, middle: Vector2) -> bool:
	var side := (b - a).normalized().orthogonal()
	if side.dot((a + b) * 0.5 - middle) < 0.0:
		side = -side
	return side.dot(Vector2(1.0, 0.31)) > 0.0


static func _civic(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var inward: Vector2 = front["in"]
	var span := _span(item.building.footprint, front)
	var door: float = (item.door_start - front["a"]).dot(front["along"]) if item.door_start.is_finite() else (span.x + span.y) * 0.5
	site.put(&"flagpole", _at(front, door + 3.4, span.z * 0.45), -inward, Vector3.ONE, 0.2)
	for side: float in [-1.0, 1.0]:
		site.put([&"monument", &"fountain"][rng.randi_range(0, 1)] if rng.randf() < 0.35 else &"flower_bed_kerb", _at(front, door + side * 6.2, span.z * 0.45), -inward, Vector3.ONE, 0.3)
		site.put(&"park_bench", _at(front, door + side * 2.6, span.z * 0.7), front["along"] * -side, Vector3.ONE, 0.2)
	var x := span.x + 1.1
	while x < span.y - 1.0:
		site.put(&"hedge_square", _at(front, x, span.z - 0.75), -inward, Vector3(1.0, 0.75, 0.9), 0.0)
		x += 1.0
	_edge(site, boundary, &"fence_iron", 0.4, rng, 0.6 if item.look.era == Style.OLD else 0.0)
	_scatter(site, boundary, [&"tree_columnar", &"tree_round", &"shrub_cone"], 7, Vector2(0.9, 1.15), 0.5, rng)


static func _yard(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var middle := _at(front, front["width"] * 0.5, front["depth"] * 0.5)
	_edge(site, boundary, District.FENCES[&"industrial"][rng.randi_range(0, 2)] if item.look.era != Style.NEW else &"fence_rail", 0.3, rng, 1.0, func(a: Vector2, b: Vector2) -> bool: return ((a + b) * 0.5 - front["a"]).dot(front["in"]) < 1.0 or _own_side(a, b, middle))
	var inner := Geometry2D.offset_polygon(boundary, -1.0)
	if inner.is_empty():
		return
	if item.enterable:
		# The gatehouse watches the way in.
		var path: float = (item.door_start.lerp(item.door_end, 0.5) - front["a"]).dot(front["along"])
		site.put(&"guard_booth", _at(front, path + 3.6, 2.0), -front["in"], Vector3.ONE, 0.2)
	_scatter(site, inner[0], [&"container", &"container", &"storage_tank"], 6, Vector2.ONE, 0.4, rng, front["in"] if rng.randf() < 0.5 else front["along"])
	_scatter(site, inner[0], [&"pallets", &"pallets", &"pallets", &"yard_reel", &"dumpster_skip", &"dumpster_dumpster"], 9, Vector2(1.0, 1.1), 0.3, rng)
	for index in 3:
		site.put(Streets.CARS[rng.randi_range(3, 5)], _at(front, rng.randf_range(4.0, front["width"] - 4.0), 3.6), front["in"], Vector3.ONE, 0.4)


## Plots nobody has built on: storage in industry, a paved corner downtown, trees elsewhere.
static func _vacant(site: Site, boundary: PackedVector2Array, zone: StringName, rng: RandomNumberGenerator) -> void:
	match zone:
		Region.INDUSTRIAL:
			_edge(site, boundary, &"fence_mesh" if rng.randf() < 0.6 else &"fence_hoarding", 0.3, rng, 1.0)
			_billboard(site, boundary, rng)
			_scatter(site, boundary, [&"container", &"storage_tank", &"yard_reel", &"pallets", &"pallets", &"log_pile"], 16, Vector2(1.0, 1.1), 0.5, rng, (boundary[1] - boundary[0]).normalized())
		Region.COMMERCIAL:
			_cover(site, boundary, 0.0, PAVING)
			if rng.randf() < 0.4:
				_billboard(site, boundary, rng)
			_scatter(site, boundary, [&"park_bench", &"street_tree_box", &"planter"], 8, Vector2(0.9, 1.0), 0.8, rng, (boundary[1] - boundary[0]).normalized())
		_:
			_scatter(site, boundary, [&"tree_round", &"tree_spreading", &"tree_bare", &"tree_conifer", &"shrub_loose", &"rock", &"log_pile_fallen", &"log_pile_stump", &"grass_tuft_grass"], 14, Vector2(0.8, 1.15), 0.5, rng)


## An advertising board near the edge of an empty plot, facing out.
static func _billboard(site: Site, boundary: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	var center := Vector2.ZERO
	for point in boundary:
		center += point / float(boundary.size())
	for index in boundary.size():
		var middle := (boundary[index] + boundary[(index + 1) % boundary.size()]) * 0.5
		var street: Dictionary = site.city.street_at(middle, 7.0)
		if not street.is_empty() and site.put(&"billboard", middle.move_toward(center, 2.2), (middle - center).normalized(), Vector3.ONE, 0.2):
			var piece: Dictionary = site.city.street[-1]
			Style.billboard_text(site.city.labels, piece["asset"], piece["transform"], rng)
			return


## Behind downtown buildings: bins, crates and switchgear.
static func _back_lane(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var inner := Geometry2D.intersect_polygons(boundary, _quad(front, 0.3, front["width"] - 0.3, _span(item.building.footprint, front).z + 1.5, front["depth"] - 0.3))
	if not inner.is_empty():
		_scatter(site, inner[0], [&"dumpster_dumpster", &"dumpster_wheelie", &"pallets", &"utility_box"], 7, Vector2(0.9, 1.0), 0.1, rng, front["in"])
