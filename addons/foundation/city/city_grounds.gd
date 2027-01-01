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
const Places = preload("res://addons/foundation/city/city_places.gd")
const Rows = preload("res://addons/foundation/city/city_rows.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")
const Site = preload("res://addons/foundation/city/city_site.gd")
const Streets = preload("res://addons/foundation/city/city_streets.gd")
const Style = preload("res://addons/foundation/city/city_style.gd")

const LOT := &"lot"
## Depth and height of the kit's loading docks.
## Places of work larger than this get their goods through a gate of their own, if another street passes them.
const SERVED := 180.0
const DOCK := Vector2(1.7, 1.12)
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
const Brands = preload("res://addons/foundation/city/city_brands.gd")
const DECK := Vector2(16.2, 28.0)
const RAMP := 4.2
const RAMP_FROM := 5.0
const RAMP_TO := 21.0
const STOREY := 3.2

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
	buildings = buildings.filter(func(building: FoundationBuildingRecord) -> bool: return not building.has_meta(&"need") and not building.has_meta(&"farm") and not building.has_meta(&"party"))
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
		var scene := Services.scene(need)
		if not scene.is_empty():
			take.call(building, SCENE, {"scene": scene, "name": Services.title(need), "need": need})
	# Scenes take the largest plots, but always leave some neighbours.
	var scenes: Array = []
	for index in mini(facts.get("plots", 0), buildings.size() - 5):
		# What is too small for a farm belongs to one.
		scenes.append(facts["mix"][index % facts["mix"].size()] if facts.has("mix") else facts["scene"])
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
		take.call(roomy[index], SCENE, {"scene": scenes[index], "name": District.SCENES[scenes[index]]})
		buildings.erase(roomy[index])
	if zone == Region.RESIDENTIAL and District.level().has("camps"):
		var rng := RandomNumberGenerator.new()
		rng.seed = FoundationSeed.derive(result.world.metadata.seed, &"city_camps")
		for building: FoundationBuildingRecord in buildings.duplicate():
			if building.floor_count < 3 and buildings.size() > 6 and not building.get_meta(&"plot").is_empty() and rng.randf() < District.level()["camps"]:
				take.call(building, SCENE, {"scene": &"camp", "name": District.SCENES[&"camp"]})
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
	# The people who watch a game park beside the stadium.
	var crowds := plots.filter(func(plot: Dictionary) -> bool: return plot.get("scene", &"") in Places.CROWDS)
	if not crowds.is_empty() and District.level()["motor"]:
		var far := func(building: FoundationBuildingRecord) -> float: return building.centroid.distance_to(_at(crowds[0]["front"], crowds[0]["front"]["width"] * 0.5, 0.0))
		buildings.sort_custom(func(a: FoundationBuildingRecord, b: FoundationBuildingRecord) -> bool: return far.call(a) < far.call(b))
		wanted = maxf(wanted, 40.0)
		most = maxi(most, 2)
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
## `gap` is the distance from that side to the edge of the carriageway. `besides` leaves out the side with that "in".
static func _front(boundary: PackedVector2Array, streets: Array[Dictionary], besides := Vector2.ZERO) -> Dictionary:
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
			if inward.dot(besides) > 0.7:
				continue
			var depth := 0.0
			for point in boundary:
				depth = maxf(depth, (point - a).dot(inward))
			best = {"a": a, "along": along, "in": inward, "width": a.distance_to(b), "depth": depth, "gap": minf(Roads.reach(streets, middle, -inward), NO_ROAD)}
	return best


static func plan(result: Gen.AreaResult, city: RefCounted) -> void:
	var zone := StringName(result.inputs.get("zone", String(Region.RESIDENTIAL)))
	var site := Site.new(city)
	var tile := Region.tile_at(result.rect.get_center())
	var tiles: Array = result.get_meta(&"region").city_tiles() if result.has_meta(&"region") else [tile]
	var number := maxi(0, tiles.find(tile))
	var named: Dictionary = {}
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
	if result.has_meta(&"region") and result.get_meta(&"region").is_walled(Region.tile_at(result.rect.get_center())):
		Places.enclose(site, District.DISTRICTS[district]["wall"])
	if result.has_meta(&"region"):
		Places.raise_wall(site, result.get_meta(&"region"))
	var first: int = city.street.size()
	for plot in city.plots:
		match plot["kind"]:
			LOT: _lot(site, plot, zone, rng)
			GARAGE: _garage(site, plot, rng)
			_:
				var from: int = city.street.size()
				_scene(site, plot, rng)
				if plot.has("need"):
					var brand := Brands.serving(plot["need"], plot["name"], number, tiles.size(), {}, hash(plot["polygon"][0]))
					plot["name"] = brand["name"]
					named = _name(city, from, brand, named)
		# Only what belongs to the plot may stand on it.
		site.block(plot["polygon"])
	for index in range(first, city.street.size()):
		if Kit.type_of(city.street[index]["asset"]) == "home":
			_furnish_home(city, city.street[index], rng)
	var boundaries: Dictionary = {}
	for parcel in result.world.get_parcels():
		boundaries[parcel.stable_id] = parcel.boundary
	var vacant := boundaries.duplicate()
	for plot in city.plots:
		vacant.erase(boundaries.find_key(plot["polygon"]))
	var yards: Array = []
	var lines: Array[Dictionary] = result.get_meta(&"region").open_streets(Region.tile_at(result.rect.get_center()), city.lines) if result.has_meta(&"region") else city.lines
	for item in city.buildings:
		var boundary: PackedVector2Array = boundaries.get(item.building.parent_id, PackedVector2Array())
		var front := _front(boundary, lines)
		vacant.erase(item.building.parent_id)
		if boundary.is_empty() or front.is_empty():
			continue
		yards.append([item, boundary, front])
		if not item.building.get_meta(&"need", &"") in [&"fuel", &"castle"]:
			_pave(site, item, boundary, front, rng)
			if item.enterable and item.kind != Layout.HOUSE and item.look.family.is_empty() and not item.building.has_meta(&"church"):
				if item.kind in [Layout.SHOP, Layout.CAFE, Layout.OFFICE, Layout.CLINIC] and item.building.footprint_area > SERVED and not item.look.venue in [&"cinema", &"theatre", &"bank"]:
					# Deliveries come from the other street.
					var side := _front(boundary, lines, front["in"])
					if not side.is_empty():
						_gates(site, item, side, true)
				_exits(site, item, boundary, front)
		if item.building.has_meta(&"mall"):
			var mall: Dictionary = item.building.get_meta(&"mall")
			var ground: Transform2D = mall["frame"]
			var park := {"a": ground.origin, "along": ground.x, "in": ground.y, "width": mall["wide"], "depth": Rows.LOT, "gap": front["gap"]}
			_lot(site, {"front": park, "polygon": _quad(park, 0.0, park["width"], 0.0, park["depth"]), "open": true}, zone, rng)
			var brand := Brands.serving(&"mall", "Market", number, tiles.size(), {}, hash(ground.origin))
			var signs := Brands.makes(brand, "pole_sign", site.age)
			site.put(signs[0] if not signs.is_empty() else &"pylon_sign", _at(park, 1.6, 1.2), -park["in"], Vector3.ONE, 0.0)
			named = _name(city, city.street.size() - 1, brand, named)
	Streets.plan(result, city, site)
	var own := [site.age, site.style]
	for yard: Array in yards:
		site.age = yard[0].look.era
		site.style = _street_style(district, site.age)
		if yard[0].building.get_meta(&"need", &"") == &"fuel":
			var from: int = city.street.size()
			if not is_zero_approx(Style.workshop_gate(yard[0])):
				_gates(site, yard[0], yard[2])
			Places.forecourt(site, yard[2], Style.station(yard[0]), rng)
			named = _name(city, from, yard[0].look.brand, named)
			continue
		if yard[0].building.get_meta(&"need", &"") == &"castle":
			Places.castle(site, result.get_meta(&"region"), rng)
			continue
		if yard[0].building.has_meta(&"farm"):
			_farm(site, yard[1], yard[2], rng)
			continue
		match yard[0].look.zone:
			Region.INDUSTRIAL: _yard(site, yard[0], yard[1], yard[2], rng)
			Region.ADMINISTRATIVE: _civic(site, yard[0], yard[1], yard[2], rng)
			Region.COMMERCIAL: _back_lane(site, yard[0], yard[1], yard[2], rng)
			_: _garden(site, yard[0], yard[1], yard[2], rng)
		named = _stand_sign(site, yard[0], yard[2], named)
		var ground := Places.Yard.new(site, yard[2], rng, yard[1])
		var back := _back(yard[0].building.footprint, yard[2])
		_belongings(ground, Services.NEEDS.get(yard[0].need, {}).get("yard", []), back, 1.0, rng)
		_belongings(ground, District.DISTRICTS[yard[0].look.district]["yard"] + District.level()["yard"], back, 0.4, rng)
	site.age = own[0]
	site.style = own[1]
	# What is left are the gates of bases and estates.
	var wide := "Camp %p" if zone != Region.RESIDENTIAL or district == &"military" else "%p Estate"
	_name(city, 0, Brands.serving(&"gate", wide, number, tiles.size(), {}, number), named)
	if result.has_meta(&"region"):
		return
	# A tile of the city has given its open ground a use; an area on its own has not.
	for id: StringName in vacant:
		var front := _front(vacant[id], city.lines)
		if not front.is_empty():
			var roomy: bool = front["width"] > 15.0 and front["depth"] > 14.0
			_scene(site, {"kind": &"storage" if zone == Region.INDUSTRIAL and roomy else &"garden" if zone == Region.COMMERCIAL and front["depth"] > 8.0 else &"grove", "polygon": vacant[id], "front": front}, rng)


## Writes on the signs, gates and price boards put down since `from`. `named` holds which pieces have been.
static func _name(city: RefCounted, from: int, brand: Dictionary, named: Dictionary) -> Dictionary:
	for index in range(from, city.street.size()):
		var piece: Dictionary = city.street[index]
		if not named.has(index) and Kit.PIECES.has(piece["asset"]) and Kit.PIECES[piece["asset"]].has("boards"):
			named[index] = true
			Brands.label(city.labels, brand, piece["asset"], piece["transform"])
	return named


## Where a house stands back from the street, its name stands on the lawn, or on a pole where cars come by.
static func _stand_sign(site: Site, item: RefCounted, front: Dictionary, named: Dictionary) -> Dictionary:
	if item.look.brand.is_empty() or front["gap"] > NO_ROAD:
		return named
	var back := INF
	for point: Vector2 in item.building.footprint:
		back = minf(back, (point - front["a"]).dot(front["in"]))
	var signs := Brands.makes(item.look.brand, "pole_sign" if back > 9.0 and District.level()["motor"] and item.look.zone != Region.ADMINISTRATIVE else "lawn_sign", site.age)
	# A shop front close to the pavement says it all.
	if back < (4.5 if item.fronts.is_empty() else 8.0) or signs.is_empty():
		return named
	for share: float in [0.36, 0.64, 0.22, 0.78, 0.1, 0.9]:
		var first: int = site.city.street.size()
		# Not behind a fence, where nobody can read it.
		var x: float = front["width"] * share
		if Kit.type_of(signs[0]) == "lawn_sign" and not site.is_free(_quad(front, x - 1.0, x + 1.0, 0.0, 0.5)):
			continue
		if site.put(signs[0], _at(front, x, 1.1), -front["in"], Vector3.ONE, 0.2):
			return _name(site.city, first, item.look.brand, named)
	return named


## Furniture style of the benches and lamps of a district.
static func _street_style(district: StringName, age: StringName) -> String:
	# Roads outside the city have the plain benches and lamps of its homes.
	return Kit.STYLES["%s_%s" % [district if District.DISTRICTS.has(district) else &"residential", age if Kit.period == Kit.MODERN else Kit.period]]["inside"]


## What people keep beside their building: the first thing that has room there in the middle of the yard behind
## it, the others side by side along the back fence or, where there is no yard, along the sides. Vans stand in front.
static func _belongings(y: Places.Yard, types: Array, back: float, share: float, rng: RandomNumberGenerator) -> void:
	var middle := y.d - back > 7.0
	for type: String in types:
		if rng.randf() > share:
			continue
		var size := y.size(StringName(type))
		if size == Vector3.ZERO:
			continue
		var spots: Array = []
		if type.begins_with("service_vehicle"):
			for index in 3:
				spots.append([y.w - size.x * 0.5 - 0.8 - index * (size.x + 0.6), size.z * 0.5 + 0.8, Places.OUT])
		elif middle and size.x > 1.6:
			spots.append([y.w * 0.5, (back + y.d) * 0.5, Places.OUT])
		var step := maxf(size.x + 0.3, 1.2)
		for index in int((y.w - 0.8) / step):
			spots.append([0.5 + step * (index + 0.5), y.d - size.z * 0.5 - 0.5, Places.OUT])
		for index in int(back / step):
			for side: float in [0.0, 1.0]:
				spots.append([lerpf(size.z * 0.5 + 0.5, y.w - size.z * 0.5 - 0.5, side), back - step * (index + 0.5), Places.RIGHT if side == 0.0 else Places.LEFT])
		if y.one(StringName(type), spots, 0.1) and spots[0][0] == y.w * 0.5:
			middle = false


## Fills a plot with a layout of Places.
static func _scene(site: Site, plot: Dictionary, rng: RandomNumberGenerator) -> void:
	var name: StringName = plot.get("scene", plot["kind"])
	Places.lay(site, plot, &"wagons" if name == &"stable" else name, rng)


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


static func _car(rng: RandomNumberGenerator) -> StringName:
	return Streets.car(rng)


## Lays a ground texture over a plot, up to `inset` from its edge.
static func _cover(site: Site, boundary: PackedVector2Array, inset: float, surface: String) -> void:
	for piece in Geometry2D.offset_polygon(boundary, -inset, Geometry2D.JOIN_MITER) if inset > 0.0 else [boundary]:
		site.paint(piece, Color.WHITE, 0.035, surface)


static func _at(front: Dictionary, x: float, y: float) -> Vector2:
	return front["a"] + front["along"] * x + front["in"] * y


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
	elif item.enterable and item.kind == Layout.HOUSE:
		_back_doors(site, item, boundary, front)
	# Only homes have a drive of their own; everyone else has gates or parks where there is room for that.
	if zone != Region.RESIDENTIAL or item.kind != Layout.HOUSE or item.building.has_meta(&"farm"):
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
				var make: StringName = makes[int(item.building.get_meta(&"plan")) % makes.size()]
				# Its door belongs to the house, which has to be open itself. Without one it stands open.
				var frame := Kit.door_part(make, "_frame") if item.enterable else &""
				if site.put(make if frame.is_empty() else frame, _at(front, x, y), -front["in"]) and not frame.is_empty():
					item.doors.append({"level": 0, "kind": &"garage", "asset": make, "scale": Vector3.ONE, "into": -0.92, "open": hash(String(item.building.stable_id)) % 5 == 0, "frame": (site.city.street[-1]["transform"] as Transform3D).translated_local(Vector3(0.0, 0.0, Kit.anchor(frame, "hinge").z))})
			site.paint(_quad(front, x - 1.6, x + 1.6, Places._mouth(site, front, x, 3.2), y + 2.8), Color.WHITE, 0.1, CONCRETE)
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
			site.paint(_quad(front, x, x + wide, Places._mouth(site, front, x + wide * 0.5, wide), deep), Color.WHITE, 0.1, ASPHALT if zone != Region.RESIDENTIAL else {Style.OLD: GRAVEL, Style.MID: CONCRETE, Style.NEW: BRICK}[item.look.era])
			if zone == Region.RESIDENTIAL and deep > 8.0 and rng.randf() < 0.4:
				# Within its own plot, roof and all.
				var roof: float = Kit.SIZES.get(Kit.one_of(&"carport", 0, site.age), Vector3.ZERO).x * 0.5 + 0.7
				site.put(&"carport", _at(front, clampf(x + wide * 0.5, roof, front["width"] - roof), deep - 3.2), -front["in"], Vector3.ONE, 0.0)
			if zone == Region.RESIDENTIAL and rng.randf() < 0.65:
				site.put(_car(rng), _at(front, x + wide * 0.5, 3.2), front["in"] if rng.randf() < 0.6 else -front["in"], Vector3.ONE, 0.0, 0.1)
			site.block(drive)
			return


## Where the back wall of a house has room for a door to the garden, with a porch or a few steps.
static func _back_doors(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary) -> void:
	var footprint: PackedVector2Array = item.building.footprint
	var inward: Vector2 = front["in"]
	# A suburban house has a deck there.
	var porch := &"" if item.building.has_meta(&"plan") else Kit.one_of(&"back_porch", hash(item.building.get_meta(&"row", String(item.building.stable_id))), item.look.era)
	var landing := 0.0 if porch.is_empty() else 2.2
	var back := _back(footprint, front)
	for index in footprint.size():
		var a := footprint[index]
		var b := footprint[(index + 1) % footprint.size()]
		var along := (b - a).normalized()
		var length := a.distance_to(b)
		if length < 4.4 or absf(along.dot(front["along"])) < 0.99 or Geometry2D.is_point_in_polygon((a + b) * 0.5 + inward * 0.2, footprint):
			continue
		# Behind the fence across its garden.
		if porch.is_empty() and (a - front["a"]).dot(inward) < back - 0.1:
			continue
		for share: float in [0.5, 0.25, 0.75]:
			var x := clampf(length * share, 2.2, length - 2.2)
			var at := a + along * x
			var drop: float = item.base() - site.height(at + inward * (landing + 0.8))
			var run := maxf(0.6, drop * 1.5)
			var claim := PackedVector2Array([at - along * 2.05 + inward * 0.35, at + along * 2.05 + inward * 0.35, at + along * 2.05 + inward * (landing + run + 0.9), at - along * 2.05 + inward * (landing + run + 0.9)])
			if drop < 0.0 or drop > 1.2 or not site.is_free(claim) or not Geometry2D.clip_polygons(claim, boundary).is_empty():
				continue
			var foot := at + inward * (landing + run)
			var ramp := {"top": Vector3(at.x, item.base(), at.y), "bottom": Vector3(foot.x, site.height(foot), foot.y), "width": 1.6, "thickness": 0.3, "slope_degrees": 34.0, "beveled": false}
			if landing > 0.0:
				ramp["landing"] = landing
			if drop > 0.2:
				ramp["steps"] = maxi(2, roundi(drop / 0.17))
			item.backs.append({"wall": index, "x": x, "asset": &"", "back": run, "porch": porch, "ramp": ramp})
			if landing > 0.0:
				site.block(claim)


## Where a place of work has room for a door at the back or else beside it: up to three, of which its rooms decide.
static func _exits(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary) -> void:
	var footprint: PackedVector2Array = item.building.footprint
	var door: Vector2 = (item.door_start + item.door_end) * 0.5
	for rear: bool in [true, false]:
		for index in footprint.size():
			var a := footprint[index]
			var b := footprint[(index + 1) % footprint.size()]
			var along := (b - a).normalized()
			var length := a.distance_to(b)
			var out := along.orthogonal()
			if Geometry2D.is_point_in_polygon((a + b) * 0.5 + out * 0.2, footprint):
				out = -out
			var facing := out.dot(front["in"])
			if (facing > 0.7) != rear or facing < -0.3 or Rows.shared(item.building, (a + b) * 0.5) or Geometry2D.get_closest_point_to_segment(door, a, b).distance_to(door) < 0.1:
				continue
			var x := 1.3
			while x < length - 1.3 and item.backs.size() < 3:
				var at := a + along * x
				var drop: float = item.base() - site.height(at + out * 1.2)
				var run := maxf(0.6, drop * 1.5)
				var claim := PackedVector2Array([at - along * 0.85 + out * 0.35, at + along * 0.85 + out * 0.35, at + along * 0.85 + out * (run + 1.1), at - along * 0.85 + out * (run + 1.1)])
				if drop < 0.0 or drop > 1.2 or not site.is_free(claim) or not Geometry2D.clip_polygons(claim, boundary).is_empty():
					x += 0.6
					continue
				var foot := at + out * run
				var ramp := {"top": Vector3(at.x, item.base(), at.y), "bottom": Vector3(foot.x, site.height(foot), foot.y), "width": 1.6, "thickness": 0.3, "slope_degrees": 34.0, "beveled": false}
				if drop > 0.2:
					ramp["steps"] = maxi(2, roundi(drop / 0.17))
				item.backs.append({"wall": index, "x": x, "asset": &"", "back": run, "porch": &"", "exit": true, "ramp": ramp})
				site.block(claim)
				x += 4.2


## Garage doors go where lorries can drive straight in from the street: in a row on the longest wall that faces
## it, as far from the front door as they can. Each has a ramp up to the floor and a drive to the road. A gas
## station has one, where its front leaves it open, and so does the stockroom of a shop, for which this is `service`.
static func _gates(site: Site, item: RefCounted, front: Dictionary, service := false) -> void:
	var asset := Style.gate_for(item)
	if asset.is_empty():
		return
	var footprint: PackedVector2Array = item.building.footprint
	var floor_height: float = item.base()
	var door: Vector2 = (item.door_start + item.door_end) * 0.5
	var best: Array[Dictionary] = []
	var at_door := false
	var bay := Style.workshop_gate(item)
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
		var last := length - GATE_STEP * 0.5
		if bay != 0.0:
			if Geometry2D.get_closest_point_to_segment(door, a, b).distance_to(door) > 0.1:
				continue
			from_start = true
			x = a.distance_to(door) + bay
			last = x + 0.1
		if service and door.is_finite() and Geometry2D.get_closest_point_to_segment(door, a, b).distance_to(door) < 0.1:
			continue
		while x < last and row.size() < (1 if service else clampi(floori(length / 8.0), 1, 3)):
			var at := a + along * (x if from_start else length - x)
			var deep: float = (at - front["a"]).dot(front["in"]) + front["gap"]
			if bay != 0.0:
				# From there on it is the forecourt.
				deep = minf(deep, 6.0)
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
		# A floor high above the yard has a dock that vans back up to. One gate keeps a ramp.
		var head := Vector2(gate["ramp"]["top"].x, gate["ramp"]["top"].z)
		var rise := floor_height - site.height(head - front["in"] * 2.0)
		gate["service"] = service
		if (service or gate != best[0]) and rise > 0.55 and rise < DOCK.y and Kit.GROUPS.has(&"loading_dock"):
			var edge: Vector2 = head - front["in"] * DOCK.x
			gate["dock"] = Kit.one_of(&"loading_dock", item.look.pick, item.look.era)
			gate["sunk"] = DOCK.y
			gate["drive"] = [edge, gate["drive"][1], gate["drive"][2] + head.distance_to(gate["drive"][0]) - DOCK.x]
			gate["ramp"].merge({"bottom": Vector3(edge.x, floor_height, edge.y), "thickness": rise, "kit": true}, true)
			if gate["drive"][2] > 6.0:
				site.put(&"car_van", edge - front["in"] * 2.9, -front["in"], Vector3.ONE, 0.0, 0.1)
		var bottom: Vector2 = gate["drive"][0]
		var side: Vector2 = gate["drive"][1] * 1.7
		var end: Vector2 = bottom - front["in"] * (gate["drive"][2] - 0.05)
		if gate["drive"][2] > 0.3 and bay == 0.0:
			var x: float = (bottom - front["a"]).dot(front["along"])
			var mouth := _at(front, x, Places._mouth(site, front, x, 3.4))
			if (bottom - mouth).dot(front["in"]) > 0.1:
				site.paint(PackedVector2Array([bottom - side, bottom + side, mouth + side, mouth - side]), Color.WHITE, 0.1, CONCRETE)
		var up := Vector2(gate["ramp"]["top"].x, gate["ramp"]["top"].z)
		site.block(PackedVector2Array([up - side, up + side, end + side, end - side]))
		gate.erase("drive")
	item.gates.assign(best)


## How far a footprint reaches from the street.
static func _back(footprint: PackedVector2Array, front: Dictionary) -> float:
	var out := 0.0
	for point in footprint:
		out = maxf(out, (point - front["a"] as Vector2).dot(front["in"]))
	return out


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
	for stall in stalls(front["width"] - margin * 2.0, front["depth"] - margin * 2.0, front.get("entry", front["width"] * 0.5) - margin, DRIVE * 0.5):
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
	var drive: float = front.get("entry", front["width"] * 0.5)
	var entry := _quad(front, drive - DRIVE * 0.5, drive + DRIVE * 0.5, -front["gap"] + 0.05, 1.2)
	site.paint(_quad(front, drive - DRIVE * 0.5, drive + DRIVE * 0.5, Places._mouth(site, front, drive, DRIVE) if front["gap"] > 0.05 else -0.5, 1.2), Color.WHITE, 0.1, ASPHALT)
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
	_edge(site, plot["polygon"], &"fence_mesh" if zone == Region.INDUSTRIAL else (&"garden_wall_coping" if zone == Region.COMMERCIAL else &"hedge"), 0.42, rng, 1.0, func(a: Vector2, b: Vector2) -> bool: return not plot.has("open") or ((a + b) * 0.5 - front["a"]).dot(front["in"]) < front["depth"] - 1.0)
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
	site.paint(_quad(front, x0 + DECK.x * 0.5 - 3.0, x0 + DECK.x * 0.5 + 3.0, Places._mouth(site, front, x0 + DECK.x * 0.5, 6.0), y0 + 0.1), Color.WHITE, 0.11, ASPHALT)
	site.block(drive)
	site.block(outline)
	site.put(&"road_sign_parking", _at(front, x0 + DECK.x * 0.5 + 3.7, 1.0), -front["in"], Vector3.ONE * 1.1, 0.0)
	# The barrier closes the way in and leaves the way out open.
	site.put(&"parking_gear_barrier", _at(front, x0 + DECK.x * 0.5 + 1.4, 1.9), -front["in"], Vector3(0.8, 1.0, 1.0), -0.3, 0.1, 0)
	site.put(&"parking_gear_ticket", _at(front, x0 + DECK.x * 0.5 + 3.4, 2.4), front["along"], Vector3.ONE, 0.0)
	for x: float in [1.2, front["width"] - 1.2]:
		site.put(&"shrub_ball", _at(front, x, 1.4), front["in"])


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


static func _garden(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var inward: Vector2 = front["in"]
	var y := Places.Yard.new(site, front, rng, boundary)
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
		y.row(&"dumpster_wheelie", Vector2(y.w - 3.4, y.d - 0.9), Vector2(y.w - 1.0, y.d - 0.9), 1.1)
	# Trees where the fences meet, and one in front; something that flowers between those at the back.
	var tree: StringName = [&"tree_round", &"tree_spreading", &"tree_columnar", &"tree_conifer"][rng.randi_range(0, 3)]
	for spot in [Vector2(2.2, y.d - 2.2), Vector2(y.w - 2.2, y.d - 2.2), Vector2(2.0 if rng.randf() < 0.5 else y.w - 2.0, 2.2)]:
		y.put(tree, spot.x, spot.y, Places.OUT, 0.2, rng.randf_range(0.75, 1.05))
	if rng.randf() < 0.6:
		y.row([&"shrub_loose", &"shrub_flowering", &"flower_bed_open", &"flower_bed_timber", &"shrub_ball"][rng.randi_range(0, 4)], Vector2(5.0, y.d - 1.2), Vector2(y.w - 5.0, y.d - 1.2), 2.7, Places.OUT)
	if not item.building.has_meta(&"plan") and rng.randf() < 0.3:
		_belongings(y, [["pergola", "picnic_table", "play_equipment_swings", "play_equipment_slide"][rng.randi_range(0, 3)]], _back(item.building.footprint, front), 1.0, rng)


## Behind a suburban house: a high fence all round with a way in beside the house, a deck, and what fits of a pool,
## a shed and a grill.
static func _back_yard(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var span := _span(item.building.footprint, front)
	var back := _back(item.building.footprint, front)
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
		# In front of the door to the garden.
		var door: Vector3 = item.backs[0]["ramp"]["top"] if not item.backs.is_empty() else Vector3.INF
		var middle_x: float = (Vector2(door.x, door.z) - front["a"]).dot(front["along"]) if door.is_finite() else (span.x + span.y) * 0.5
		site.put(deck, _at(front, middle_x, back + Kit.SIZES[deck].z * 0.5 + (0.35 if item.backs.is_empty() else item.backs[0]["back"])), front["in"], Vector3.ONE, 0.0)
	var y := Places.Yard.new(site, front, rng, boundary)
	var side := 1.0 if garage > span.x else -1.0
	var center := (span.x + span.y) * 0.5
	y.put(&"barbecue", center - side * 3.6, back + 1.6, Places.RIGHT if side > 0.0 else Places.LEFT)
	# A shed in the corner by the gate, a tree house in the other.
	if rng.randf() < 0.6:
		y.put(&"shed", 2.0 if side > 0.0 else y.w - 2.0, y.d - 1.8, Places.OUT, 0.1)
	if rng.randf() < 0.55:
		y.put(&"swimming_pool", center, (back + 5.4 + y.d) * 0.5, Places.OUT, 0.3)
	elif rng.randf() < 0.6:
		y.put(&"tree_house", y.w - 3.4 if side > 0.0 else 3.4, y.d - 3.4, Places.OUT, 0.0, 0.9)


## A farm: house and barn in the front corner, a track past them, and fields up to the trees on its edge.
static func _farm(site: Site, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var wide: float = front["width"]
	var deep: float = front["depth"]
	var yard := Vector2(42.0, 34.0)
	for track: PackedVector2Array in [_quad(front, yard.x, yard.x + 3.4, Places._mouth(site, front, yard.x + 1.7, 3.4), deep - 6.0), _quad(front, 26.0, yard.x, yard.y - 13.0, yard.y - 9.6)]:
		site.paint(track, Color.WHITE, 0.06, SOIL)
		site.block(track)
	site.put(&"barn", _at(front, 33.0, 13.0), front["in"], Vector3.ONE, 0.5)
	# Machines and stores stand along the track, what the house needs behind it.
	for piece: Array in [["silo", 25.0, 28.5, 0], ["silo", 30.0, 28.5, 0], ["windmill", 6.0, 28.0, 0], ["farm_machine", 35.0, 28.5, 0], ["farm_machine", 39.6, 28.5, 0], ["wagon", 24.4, 6.0, 1], ["trough", 28.0, 3.0, 0], ["trough", 32.0, 3.0, 0],
			["hay", 14.0, 31.0, 0], ["hay", 17.0, 31.0, 0], ["hay", 20.0, 31.0, 0], ["well", 15.0, 24.0, 0], ["log_pile", 10.0, 21.4, 0], ["outhouse", 4.0, 21.0, 1], ["tree", 4.0, 4.4, 0], ["tree", 4.0, 14.0, 0]]:
		site.put(StringName(piece[0]), _at(front, piece[1], piece[2]), [-front["in"], front["along"]][piece[3]], Vector3.ONE, 0.2)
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
	if item.building.get_meta(&"need", &"") == &"hospital":
		var roof := Kit.one_of(&"hospital_canopy", 0, site.age)
		if not roof.is_empty():
			# Ambulances stop under it, so nothing else stands there.
			Places._stand(Places.Yard.new(site, front, rng), roof, door, span.z - 1.9, Places.OUT)
			site.block(_quad(front, door - Kit.SIZES[roof].x * 0.5, door + Kit.SIZES[roof].x * 0.5, span.z - 1.9 - Kit.SIZES[roof].z * 0.5, span.z))
	site.put(&"flagpole", _at(front, door + 3.4, span.z * 0.45), -inward, Vector3.ONE, 0.2)
	for side: float in [-1.0, 1.0]:
		site.put([&"monument", &"fountain"][rng.randi_range(0, 1)] if rng.randf() < 0.35 else &"flower_bed_kerb", _at(front, door + side * 6.2, span.z * 0.45), -inward, Vector3.ONE, 0.3)
		site.put(&"park_bench", _at(front, door + side * 2.6, span.z * 0.7), front["along"] * -side, Vector3.ONE, 0.2)
	var x := span.x + 1.1
	while x < span.y - 1.0:
		site.put(&"hedge_square", _at(front, x, span.z - 0.75), -inward, Vector3(1.0, 0.75, 0.9), 0.0)
		x += 1.0
	_edge(site, boundary, &"fence_iron", 0.4, rng, 0.6 if item.look.era == Style.OLD else 0.0)
	var y := Places.Yard.new(site, front, rng, boundary)
	for x_at: float in [2.0, y.w - 2.0]:
		y.row(&"tree_columnar" if item.look.era != Style.MID else &"tree_round", Vector2(x_at, 3.0), Vector2(x_at, y.d - 2.6), 5.8, Places.OUT, 0.2)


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
	# Containers along the back fence, goods along the side, lorries nose to the street.
	var y := Places.Yard.new(site, front, rng, inner[0])
	var back := _back(item.building.footprint, front)
	var box := y.size(&"container_one")
	if y.d - back > box.x + 1.2:
		y.row(&"container", Vector2(box.z * 0.5 + 1.2, y.d - box.x * 0.5 - 1.1), Vector2(y.w - box.z * 0.5 - 5.0, y.d - box.x * 0.5 - 1.1), box.z + 0.5, Places.RIGHT)
	y.put(&"storage_tank", y.w - 2.8, y.d - 2.8)
	y.row(&"pallets", Vector2(1.9, back * 0.5), Vector2(1.9, back), 1.7, Places.RIGHT)
	y.row([&"yard_reel", &"dumpster_skip", &"dumpster_dumpster"][rng.randi_range(0, 2)], Vector2(y.w - 1.9, back * 0.6), Vector2(y.w - 1.9, back), 3.2, Places.LEFT)
	for index in 3:
		y.put(Streets.CARS[3 + index], 3.0 + index * 3.0, 3.6, Places.OUT, 0.2)


## Behind downtown buildings: bins, crates and switchgear in a row against the wall.
static func _back_lane(site: Site, item: RefCounted, boundary: PackedVector2Array, front: Dictionary, rng: RandomNumberGenerator) -> void:
	var y := Places.Yard.new(site, front, rng, boundary)
	var span := _span(item.building.footprint, front)
	var back := _back(item.building.footprint, front)
	if y.d - back < 1.7:
		return
	var x := span.x + 1.4
	for type: StringName in [&"utility_box", &"dumpster_dumpster", &"dumpster_wheelie", &"dumpster_wheelie", &"pallets"]:
		var size := y.size(type)
		# Beside the back doors, not before them.
		while x < span.y - size.x and not y.put(type, x + size.x * 0.5, back + size.z * 0.5 + 0.25, Places.IN, 0.0):
			x += 0.6
		x += size.x + 0.3
