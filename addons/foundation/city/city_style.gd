extends RefCounted

## What a building looks like from the street. Its district and year of construction choose one of the
## kit's styles, some in several looks: a 1910 terrace is brick with bay windows under a slate roof, a 1920 town hall is pale stone with a balustrade, a 1995 works is corrugated steel. Its purpose
## adds shop fronts, roller doors, balconies, a hanging sign and what stands on the roof.
## Node-free; the builder turns a Look into meshes.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Services = preload("res://addons/foundation/city/city_services.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Shapes = preload("res://addons/foundation/city/city_shapes.gd")

## Eras of the kit, and the first year after each.
const OLD := &"old"
const MID := &"mid"
const NEW := &"new"
const ERAS := [[OLD, 1940], [MID, 1980], [NEW, 9999]]
const CHURCH_NAMES := ["St Mary", "St Peter", "Holy Trinity", "All Saints", "Grace Chapel", "St Brigid", "Good Shepherd"]
const PURPOSE := {
	Layout.HOUSE: "house", Layout.APARTMENTS: "apartments", Layout.FLATS_OVER_SHOP: "flats_over_shop", Layout.SHOP: "shop",
	Layout.CAFE: "cafe", Layout.OFFICE: "office", Layout.CLINIC: "clinic", Layout.WAREHOUSE: "works",
}
## Share of the walls with something growing on them, or with cables in the far future.
const GROWTH := {&"modern": 0.04, &"western": 0.08, &"primitive": 0.3, &"tribal": 0.25, &"wasteland": 0.65, &"future": 0.35, &"noir": 0.06, &"medieval": 0.3}
const SHABBY: Array[StringName] = [&"slum", &"rundown", &"projects", &"innercity", &"historic", &"country"]
## Height of one kit storey, and the opening its doors and entrances fit.
const KIT_STOREY := 3.2
const KIT_DOOR := Vector2(1.5, 2.4)
## A shop front is one bay wide.
const BAY := 3.1
## Height of the boards of a porch above the ground it stands on.
const PORCH_FLOOR := 0.38
## Middle of the name board of each mall front.
const MALL_SIGNS := {"mall_front_arcade_front": 4.3, "mall_front_glass_mall": 3.3, "mall_front_strip_mall": 4.3, "mall_front_market_hall": 3.7}

const SHOP_NAMES := {
	Layout.SHOP: ["Corner Grocery", "Paper & Ink", "Blue Door Books", "The Shoe Bench", "Lantern Antiques", "Tick Tock Clocks", "Needle & Thread", "Green Thumb", "Sunday Records", "Hardware & Paint", "Little Fox Toys", "Harvest Market"],
	Layout.CAFE: ["Copper Kettle", "Morning Cup", "The Daily Grind", "Café Lumen", "Two Spoons", "Crumb & Co", "The Quiet Bean", "Noon Diner"],
	Layout.CLINIC: ["Family Clinic", "Dental Practice", "Eye Clinic", "Health Centre", "Physiotherapy"],
	Layout.OFFICE: ["Atlas House", "Meridian House", "Beacon Offices", "Quay Chambers", "Juniper House", "Orbit House", "Compass Offices", "Northlight House"],
	Layout.WAREHOUSE: ["Ironworks", "Cold Storage", "Freight Depot", "Timber Yard", "Machine Shop", "Print Works", "Cooperage", "Pump Works", "Packing House", "Tool & Die"],
	Layout.FLATS_OVER_SHOP: ["Corner Shop", "Launderette", "Sweet Shop", "Bakery", "Barber", "Flower Shop", "Second Hand", "Bicycle Shop"],
}
## Outside the modern city people name their houses more plainly.
const PERIOD_NAMES := {
	&"western": {Layout.SHOP: ["General Store", "Saddlery", "Gunsmith", "Dry Goods", "Barber & Bath", "Assay Office", "Undertaker", "Feed & Seed"], Layout.CAFE: ["Silver Spur", "Long Branch", "Red Garter", "Chuck House"], Layout.CLINIC: ["Doctor", "Apothecary"], Layout.OFFICE: ["Stage Line", "Land Office", "Telegraph", "Cattle Company"], Layout.WAREHOUSE: ["Stamp Mill", "Livery", "Freight Barn", "Blacksmith", "Sawmill"], Layout.FLATS_OVER_SHOP: ["Boarding House", "Tailor", "Laundry", "Bakery"]},
	&"primitive": {Layout.SHOP: ["Flint", "Furs", "Shells", "Roots", "Ochre"], Layout.CAFE: ["Big Fire", "Roast", "Bone Broth"], Layout.CLINIC: ["Healer"], Layout.OFFICE: ["Elders", "Star Watchers", "Marks"], Layout.WAREHOUSE: ["Knappers", "Tanners", "Smoke House"], Layout.FLATS_OVER_SHOP: ["Furs", "Flint"]},
	&"tribal": {Layout.SHOP: ["Weavers", "Beads", "Potters", "Spices", "Carvers"], Layout.CAFE: ["Long Table", "Hearth Hall", "Drum House"], Layout.CLINIC: ["Healer's Hut"], Layout.OFFICE: ["Elders' House", "Speakers' House", "Story House"], Layout.WAREHOUSE: ["Boat Builders", "Dye House", "Grain Store"], Layout.FLATS_OVER_SHOP: ["Weavers", "Potters"]},
	&"wasteland": {Layout.SHOP: ["Scrap & Parts", "Ammo", "Clean Water", "Tins", "Last Stop"], Layout.CAFE: ["The Rusty Tap", "Roach Bar", "Stew Pot"], Layout.CLINIC: ["Bone Saw", "Meds"], Layout.OFFICE: ["Ration Board", "Trade Council", "The Overseer"], Layout.WAREHOUSE: ["Smelter", "Fuel Dump", "Chop Shop", "Still House"], Layout.FLATS_OVER_SHOP: ["Traders", "Tinker", "Barter"]},
	&"future": {Layout.SHOP: ["Nano Goods", "Mech & Mod", "Synth Wear", "Holo Hut", "Star Supply"], Layout.CAFE: ["Zero G", "Nebula Bar", "Protein Bar", "Orbit Lounge"], Layout.CLINIC: ["Med Pod", "Gene Clinic"], Layout.OFFICE: ["Helix Corp", "Titan Systems", "Vega Group", "Ion Works"], Layout.WAREHOUSE: ["Drone Works", "Reactor 7", "Cargo Hub", "Fab Plant"], Layout.FLATS_OVER_SHOP: ["Ramen 24", "Data Den", "Chrome Shop"]},
	&"noir": {Layout.SHOP: ["Pawn Broker", "Cigars & News", "Rialto Hats", "Liquor", "Five & Dime", "Ace Tailors", "Camera Exchange"], Layout.CAFE: ["Blue Dahlia", "Joe's Diner", "The Back Room", "Club Onyx", "Nite Owl"], Layout.CLINIC: ["Dr. Lazlo", "City Morgue"], Layout.OFFICE: ["Private Eye", "Daily Star", "Hayes & Marlow", "Harbor Trust", "Insurance"], Layout.WAREHOUSE: ["Pier 9 Storage", "Cold Meats", "Bonded Goods", "Trucking Co", "Foundry"], Layout.FLATS_OVER_SHOP: ["Rooms To Let", "Barber", "All Night Drugs", "Laundry"]},
	&"medieval": {Layout.SHOP: ["Cordwainer", "Candles", "Cloth Hall", "Fletcher", "Spice Merchant", "Cooper", "Bakehouse"], Layout.CAFE: ["The Red Lion", "The Boar's Head", "The Pilgrim", "The Three Crowns"], Layout.CLINIC: ["Barber Surgeon", "Herbalist"], Layout.OFFICE: ["Guild Hall", "Scriptorium", "Counting House", "Toll House"], Layout.WAREHOUSE: ["Smithy", "Tithe Barn", "Mill", "Tannery", "Mason's Yard"], Layout.FLATS_OVER_SHOP: ["Weaver", "Tailor", "Potter", "Butcher"]},
}
## The largest civic building of a tile is the first of these, and so on down.
const CIVIC: PackedStringArray = ["City Offices", "Records Office", "Tax Office", "Planning Office", "Archive", "Museum", "Education Office"]


class Look:
	extends RefCounted
	## One of the 21 districts, and which of the four zones it is planned as.
	var district: StringName
	var zone: StringName
	var year := 0
	var era: StringName
	## Style of the furniture inside, and rooms that differ from the floor plan's, as {type: theme}.
	var inside := ""
	var rooms: Dictionary = {}
	## Key of the kit's style, "<district>_<era>", and which of its looks this is.
	var style := ""
	var letter := "a"
	## Proper name, or empty for ordinary homes.
	var title := ""
	## Names of the wall, base and roof textures.
	var wall := ""
	var cladding := ""
	var covering := ""
	## Wash over the wall texture, and the colour the wall has with it.
	var wall_color := Color.WHITE
	var tone := Color.WHITE
	var trim := Color.WHITE
	## &"flat", &"gable" or &"hip"
	var roof := &"flat"
	var rise := 0.0
	## Closed floors of a tower above the building, see Shapes.tower().
	var stages: Array[Dictionary] = []
	var tower_wall := &""
	## Kit pieces of this look by type: "window", "door", "cornice" and so on.
	var pieces: Dictionary = {}
	## Fitted pieces for the corners of the trim, such as "cornice_outer".
	var corners: Dictionary = {}
	## The same window with different things on it, to choose from.
	var windows: Array = []
	## Pieces fixed to the building, in the same form as furniture.
	var parts: Array[Dictionary] = []
	## Plain painted boxes: {"frame", "size", "color"}
	var boxes: Array[Dictionary] = []
	var labels: Array[Dictionary] = []
	## Stretches of the front wall behind shop fronts, as [from, to].
	var fronts: Array[Vector2] = []
	var dressed := false

	func fingerprint() -> String:
		return var_to_str([district, zone, year, style, inside, rooms, title, wall, wall_color, roof, parts, boxes, labels])


static func era_for(year: int) -> StringName:
	for entry: Array in ERAS:
		if year < entry[1]:
			return entry[0]
	return NEW


## District of a building: the tile's own, or whatever its land use suggests.
static func district_for(result: Gen.AreaResult, item: RefCounted) -> StringName:
	if result.inputs.has("district"):
		return StringName(result.inputs["district"])
	if item.kind in [Layout.HOUSE, Layout.APARTMENTS, &""]:
		return Region.RESIDENTIAL
	return Region.COMMERCIAL


static func kind_for(district: StringName, building: FoundationBuildingRecord, roll: float) -> StringName:
	var tall := building.floor_count >= 3
	var special := District.kind_for(district, tall, roll)
	if not special.is_empty():
		return special
	var table := []
	match District.DISTRICTS[district]["zone"]:
		Region.COMMERCIAL:
			table = [[Layout.OFFICE, 0.42], [Layout.FLATS_OVER_SHOP, 0.38], [Layout.CLINIC, 0.08], [Layout.SHOP, 0.12]] if tall else [[Layout.SHOP, 0.5], [Layout.CAFE, 0.25], [Layout.OFFICE, 0.13], [Layout.CLINIC, 0.12]]
		Region.ADMINISTRATIVE:
			table = [[Layout.OFFICE, 0.85], [Layout.CLINIC, 0.15]]
		Region.INDUSTRIAL:
			table = [[Layout.WAREHOUSE, 0.85], [Layout.OFFICE, 0.15]]
		_:
			table = [[Layout.APARTMENTS, 0.82], [Layout.FLATS_OVER_SHOP, 0.18]] if tall else [[Layout.HOUSE, 0.92], [Layout.SHOP, 0.03], [Layout.CAFE, 0.03], [Layout.CLINIC, 0.02]]
	for entry: Array in table:
		roll -= entry[1]
		if roll < 0.0:
			return entry[0]
	return table[0][0]


static func purpose(item: RefCounted) -> String:
	if item.building.has_meta(&"church"):
		return "church"
	if item.kind == Layout.OFFICE and item.look.zone == Region.ADMINISTRATIVE:
		return "civic"
	return PURPOSE.get(item.kind, "house")


## Colour schemes the houses of a suburb share.
const PAINTS := 6


## A single large room under its own roof is higher than the floors of a house.
const HALL_AREA := 200.0
const HALL_HEIGHT := 4.6
const TALL_HALL := 6.0
const TALL_ROOMS: Array[StringName] = [&"theatre", &"warehouse", &"engine_hall"]

## Gives every building its age, materials and name.
static func assign(result: Gen.AreaResult, city: RefCounted) -> void:
	var region: Region = result.get_meta(&"region") if result.has_meta(&"region") else null
	var tile := Region.tile_at(result.rect.get_center())
	Services.move_in(city.buildings, region.needs(tile) if region != null else [])
	var used: Dictionary = {}
	var order: Array = city.buildings.duplicate()
	order.sort_custom(func(a: RefCounted, b: RefCounted) -> bool:
		var first: float = a.building.world_bounds.get_area()
		var second: float = b.building.world_bounds.get_area()
		return first > second if not is_equal_approx(first, second) else String(a.building.stable_id) < String(b.building.stable_id))
	for item in order:
		var look := Look.new()
		item.look = look
		var rng := _rng(result, item, "look")
		var need: Dictionary = Services.NEEDS.get(item.need, {})
		look.district = need.get("look", district_for(result, item))
		look.zone = District.DISTRICTS[look.district]["zone"]
		look.year = 1880 if item.building.has_meta(&"cathedral") else region.year_for(tile, item.building.stable_id) if region != null else rng.randi_range(1895, 2024)
		var level := District.level()
		if item.building.has_meta(&"plan"):
			# Built all at once, by one builder.
			look.year = region.year_for(tile, &"suburb")
			rng = RandomNumberGenerator.new()
			# The shape repeats, the paint does not.
			rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_paint:%d" % posmod(hash("paint " + item.building.stable_id), PAINTS)))
		look.era = level.get("age", era_for(look.year))
		look.style = "%s_%s" % [look.district, look.era if Kit.period == Kit.MODERN else Kit.period]
		var style: Dictionary = Kit.STYLES[look.style]
		look.letter = style["looks"].keys()[rng.randi_range(0, style["looks"].size() - 1)]
		look.inside = style["inside"]
		look.rooms = level.get("rooms", {}).duplicate()
		var chosen: Dictionary = style["looks"][look.letter]
		look.wall = chosen["walls"][rng.randi_range(0, chosen["walls"].size() - 1)]
		look.cladding = chosen["cladding"]
		look.covering = chosen["roof"]
		look.windows = chosen["windows"]
		look.pieces = chosen["pieces"]
		if item.enterable and Kit.opens(look.pieces["door"]) == "fixed":
			# Nobody goes in and out through a barricade: another house of the street lends its door.
			for other: Dictionary in style["looks"].values():
				if Kit.opens(other["pieces"]["door"]) != "fixed":
					look.pieces = look.pieces.merged({"door": other["pieces"]["door"]}, true)
		look.corners = chosen.get("corners", {})
		look.tone = Color(Kit.TONES[look.wall]) * look.wall_color
		look.trim = Color(Kit.PIECES[StringName(look.pieces.get("cornice", look.pieces["window"]))]["color"])
		var home: bool = item.kind == Layout.HOUSE or (item.kind == Layout.APARTMENTS and look.zone == Region.RESIDENTIAL and item.building.floor_count < 3)
		if home and (item.building.footprint.size() == 4 or item.building.has_meta(&"wings")) and style["pitched"]:
			look.roof = &"hip" if look.era == MID and rng.randf() < 0.5 else &"gable"
			look.rise = {OLD: rng.randf_range(0.8, 1.0), MID: rng.randf_range(0.45, 0.7), NEW: rng.randf_range(0.6, 0.8)}[look.era]
		if look.zone == Region.COMMERCIAL and region != null and look.roof == &"flat" and Kit.GROUPS.has(&"tower_wall"):
			look.stages = Shapes.tower(item.building, region.density(tile), look.era == OLD, _rng(result, item, "tower"))
			look.tower_wall = Kit.one_of(&"tower_wall", rng.randi(), look.era)
			if not look.stages.is_empty() and look.stages[0]["whole"]:
				_match_tower(look, look.tower_wall)
		if item.building.has_meta(&"church"):
			look.roof = &"gable"
			look.rise = 1.0
			look.stages.clear()
			look.windows = [Kit.one_of(&"church_window_lancet", 0, look.era)]
			look.rooms[&"shop"] = &"nave"
			look.title = CHURCH_NAMES[rng.randi_range(0, CHURCH_NAMES.size() - 1)]
			if item.building.has_meta(&"cathedral"):
				var kinds := ["inner_ashlar", "inner_block"] if Kit.period != &"western" else ["cladding_"]
				_match_tower(look, Kit.one_of(&"cathedral_front", 0, look.era), kinds)
				look.wall_color = Color.WHITE
				look.windows = [Kit.one_of(&"cathedral_window", item.building.world_bounds.position.x, look.era)]
				look.title = "Cathedral of " + ["St Mary", "St Peter", "the Holy Trinity", "All Saints"][rng.randi_range(0, 3)]
			continue
		if not need.is_empty():
			look.rooms.merge(need["rooms"], true)
			look.title = Services.title(item.need)
			continue
		var venue := _venue(look, item.kind, rng)
		if not venue.is_empty():
			for room: StringName in venue[3]:
				look.rooms[room] = level.get("rooms", {}).get(venue[3][room], venue[3][room])
		if item.kind == &"" or home or item.kind == Layout.APARTMENTS:
			continue
		var names: Array = Array(CIVIC) if look.zone == Region.ADMINISTRATIVE and item.kind == Layout.OFFICE else PERIOD_NAMES.get(Kit.period, SHOP_NAMES)[item.kind]
		if not venue.is_empty() and Kit.period == Kit.MODERN:
			names = venue[2]
		var first := 0 if look.zone == Region.ADMINISTRATIVE else rng.randi_range(0, names.size() - 1)
		for step in names.size():
			look.title = names[(first + step) % names.size()]
			if not used.has(look.title):
				break
		used[look.title] = true
	# The records of a single area are saved as they are, those of a streamed tile are its own.
	for item in (order if region != null else []):
		var building: FoundationBuildingRecord = item.building
		if item.enterable and building.floor_count == 1 and building.footprint_area > HALL_AREA and item.kind in [Layout.SHOP, Layout.CAFE, Layout.WAREHOUSE] and not building.has_meta(&"church"):
			building.floor_height = TALL_HALL if item.look.rooms.get(item.kind, item.kind) in TALL_ROOMS else HALL_HEIGHT
			building.refresh_massing()


## The lower floors of a tower that rises from the street are faced like the tower itself, and the nave of a
## cathedral like its front.
static func _match_tower(look: Look, like: StringName, kinds := ["inner_smooth", "inner_block", "inner_marble", "inner_concrete", "inner_brick"]) -> void:
	var tower := Color(Kit.PIECES[like]["color"])
	var near := INF
	for wall: String in Kit.TONES:
		var tone := Color(Kit.TONES[wall])
		var far := Vector3(tone.r - tower.r, tone.g - tower.g, tone.b - tower.b).length()
		if far < near and kinds.any(func(name: String) -> bool: return wall.begins_with(name)):
			near = far
			look.wall = wall
	look.cladding = look.wall
	look.tone = Color(Kit.TONES[look.wall])
	look.pieces = look.pieces.duplicate()
	look.pieces.erase("parapet")
	look.pieces.erase("balcony")


## An entry of District.VENUES, or an empty array for an ordinary building of its kind.
static func _venue(look: Look, kind: StringName, rng: RandomNumberGenerator) -> Array:
	for entry: Array in District.VENUES:
		if (entry[0] == look.district or entry[0] == &"") and entry[1] == kind and rng.randf() < entry[4]:
			return entry
	return []


## Fixes trim, doors, signs, balconies, roof equipment and so on to a building whose windows are final.
static func dress(result: Gen.AreaResult, item: RefCounted, walls: Array[Dictionary]) -> void:
	var look: Look = item.look
	if look.dressed:
		return
	look.dressed = true
	var rng := _rng(result, item, "dress")
	var base: float = item.floor.elevation if item.floor != null else item.building.base_elevation
	var storey: float = item.building.floor_height
	if item.building.has_meta(&"church"):
		_dress_church(item, look, walls, base)
		return
	for wall in walls:
		wall["base"] = base
		wall["doors"] = wall["gates"].map(func(gate: Rect2) -> Vector2: return Vector2(gate.position.x - 0.35, gate.end.x + 0.35))
		if wall["door"].has_area():
			_dress_front(item, look, wall, storey, rng)
		else:
			_dress_side(item, look, wall, storey, rng)
	_turn_corners(item, look, walls, storey)
	for wall in walls:
		_trim(item, look, wall, storey)
		_overgrow(item, look, wall, rng)
	if item.kind in [Layout.APARTMENTS, Layout.FLATS_OVER_SHOP] and item.building.floor_count >= 3 and (look.era == OLD or look.district in [&"innercity", &"rundown", &"projects"]):
		_add_fire_escape(item, look, walls, storey)
	_dress_tower(item, look, walls, base)
	_dress_roof(item, look, base + item.building.height, rng)


## How many windows the wall of a church has.
static func church_bays(building: FoundationBuildingRecord, length: float) -> int:
	return floori((length - 1.6) / (3.4 if not building.has_meta(&"cathedral") else 4.6))


## Two towers, a carved front between them, flying buttresses along the sides and a spire on the ridge.
static func _dress_cathedral(item: RefCounted, look: Look, walls: Array[Dictionary], base: float) -> void:
	var building: FoundationBuildingRecord = item.building
	var towers: Array[PackedVector2Array] = [building.get_meta(&"church"), building.get_meta(&"cathedral")[1]]
	for wall in walls:
		var turn := Basis(Vector3.UP, atan2(wall["out"].x, wall["out"].y))
		if wall["door"].has_area():
			_hang(look, &"cathedral_front", wall, wall["length"] * 0.5, 0.0)
			for tower in towers:
				var middle := FoundationBlockRecord._polygon_centroid(tower)
				_add(look, &"cathedral_tower", Transform3D(turn, Vector3(middle.x, base - 0.5, middle.y)))
			var shape := roof_shape(look, building.footprint)
			var at: Vector2 = shape["ridge"][0].lerp(shape["ridge"][1], 0.5)
			at -= wall["out"] * wall["length"] * 0.35
			_add(look, &"crossing_spire", Transform3D(turn, Vector3(at.x, base + building.height + shape["rise"], at.y)), Vector3.ONE * 1.3)
			continue
		var count := church_bays(building, wall["length"])
		for step in count + 1:
			var at := clampf(wall["length"] * step / count, 0.6, wall["length"] - 0.6)
			if wall["length"] > 20.0 and not towers.any(func(tower: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(wall["a"] + wall["along"] * at, Geometry2D.offset_polygon(tower, 0.7)[0])):
				_hang(look, &"flying_buttress", wall, at, 0.0)


## A steeple beside the door, and buttresses between the windows along the sides.
static func _dress_church(item: RefCounted, look: Look, walls: Array[Dictionary], base: float) -> void:
	var steeple: PackedVector2Array = item.building.get_meta(&"church")
	var middle := FoundationBlockRecord._polygon_centroid(steeple)
	var near := Geometry2D.offset_polygon(steeple, 1.0)[0]
	for wall in walls:
		wall["base"] = base
	if item.building.has_meta(&"cathedral"):
		_dress_cathedral(item, look, walls, base)
		return
	_turn_corners(item, look, walls, item.building.floor_height)
	for wall in walls:
		_trim(item, look, wall, item.building.floor_height)
		var door: Rect2 = wall["door"]
		if door.has_area():
			var portal := &"church_door_deep_portal_open" if look.era == OLD and Kit.SIZES.has(&"church_door_deep_portal_open") else &"church_door_arched_doors_open"
			# Made for a hole of 1.3 m.
			_hang(look, portal, wall, door.get_center().x, 0.0, Vector3(door.size.x / 1.3, 1.0, 1.0))
			_text(look, look.title, wall, wall["length"] * 0.5, 5.05, 0.36, Color("f4f1e6") if look.tone.get_luminance() < 0.42 else Color("2f3438"), 0.12, wall["length"] * 0.3)
			var out: Vector2 = wall["out"]
			_add(look, &"church_tower", Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(middle.x, base - 0.5, middle.y)))
			continue
		var count := floori((wall["length"] - 1.6) / 3.4)
		for step in count + 1:
			var at := clampf(wall["length"] * step / count, 0.5, wall["length"] - 0.5)
			if not Geometry2D.is_point_in_polygon(wall["a"] + wall["along"] * at, near):
				_hang(look, &"buttress", wall, at, 0.0)


## Walls, ledges and a top for the closed floors, with piers up the whole height and bands around them.
static func _dress_tower(item: RefCounted, look: Look, walls: Array[Dictionary], base: float) -> void:
	var pick: int = hash(look.tower_wall) + item.building.floor_count
	for index in look.stages.size():
		var stage: Dictionary = look.stages[index]
		var outline: PackedVector2Array = stage["outline"]
		var tone := Color(Kit.PIECES[look.tower_wall]["color"]).lightened(0.18)
		var out := 1.0 if Geometry2D.is_polygon_clockwise(outline) else -1.0
		for side in outline.size():
			var a := outline[side]
			var b := outline[(side + 1) % outline.size()]
			var length := a.distance_to(b)
			if length < 1.8:
				continue
			var bays := maxi(1, roundi(length / 4.0))
			var facing := (b - a).normalized().orthogonal() * out
			var turn := Basis(Vector3.UP, atan2(facing.x, facing.y))
			var face := {"a": a, "along": (b - a).normalized(), "out": facing, "base": base}
			# Piers between the bays, wider ones at the corners. From the street up where no window is in the way.
			for bay in bays + 1:
				var corner := bay == 0 or bay == bays
				var at := length * bay / bays
				var foot: float = _pier_foot(item, walls, a.lerp(b, float(bay) / bays), facing) if stage["whole"] else stage["from"]
				var asset := &"tower_pier"
				if corner:
					# The piece for a corner belongs to the wall on its left.
					var right: bool = facing.y * face["along"].x - facing.x * face["along"].y > 0.0
					var beyond := outline[(side + 2) % outline.size()] - b if right else a - outline[side - 1]
					var next := beyond.normalized().orthogonal() * out
					var bend := absf(facing.angle_to(next))
					asset = &"tower_corner_outer" if absf(bend - PI * 0.5) < 0.1 else &"tower_corner_wide" if absf(bend - PI * 0.25) < 0.1 else &""
					if not asset.is_empty() and right != (bay == bays):
						asset = &"skip"
				if asset.is_empty() or not Kit.GROUPS.has(&"tower_pier"):
					_box(look, face, at, foot, Vector3(1.0 if corner else 0.5, stage["to"] + (1.2 if corner else 0.5) - foot, 0.42 if corner else 0.34), tone)
					continue
				# A plain core shows from afar, where the carved pieces are left out.
				_box(look, face, at, foot, Vector3(1.2 if corner else 0.4, stage["to"] + 0.4 - foot, 0.16), tone)
				if asset == &"skip":
					continue
				var spot := a.lerp(b, float(bay) / bays)
				var height: float = stage["to"]
				while height > foot + 0.3:
					var tall := minf(Shapes.STOREY, height - foot)
					height -= tall
					_add(look, Kit.one_of(asset, pick, look.era), Transform3D(turn, Vector3(spot.x, base + height, spot.y)), Vector3(1.0, tall / Shapes.STOREY, 1.0))
			for level in range(6, roundi((stage["to"] - stage["from"]) / Shapes.STOREY) - 2, 6):
				_box(look, face, length * 0.5, stage["from"] + level * Shapes.STOREY - 0.35, Vector3(length + 0.1, 0.7, 0.12), tone)
				for bay in bays:
					var spot := a.lerp(b, (bay + 0.5) / bays)
					_add(look, Kit.one_of(&"tower_band", pick, look.era), Transform3D(turn, Vector3(spot.x, base + stage["from"] + level * Shapes.STOREY - 0.47, spot.y)), Vector3(length / bays / 4.0, 1.0, 1.0))
			for bay in bays:
				var at := a.lerp(b, (bay + 0.5) / bays)
				var scale := Vector3(length / bays / 4.0, 1.0, 1.0)
				for storey in roundi((stage["to"] - stage["from"]) / Shapes.STOREY):
					_add(look, look.tower_wall, Transform3D(turn, Vector3(at.x, base + stage["from"] + storey * Shapes.STOREY, at.y)), scale)
				_add(look, &"tower_ledge", Transform3D(turn, Vector3(at.x, base + stage["to"], at.y)), scale)
		if index == look.stages.size() - 1:
			var middle := FoundationBlockRecord._polygon_centroid(outline)
			var stepped := look.stages.size() > 1
			var narrow := Shapes._narrowest(outline)
			# Three in four end in a crown as wide as the tower.
			if narrow > 9.5 and Kit.GROUPS.has(&"tower_crown") and posmod(hash(outline[0]), 4) > 0:
				_add(look, &"tower_crown", Transform3D(Basis(Vector3.UP, -(outline[1] - outline[0]).angle()), Vector3(middle.x, base + stage["to"], middle.y)), Vector3.ONE * clampf(narrow / 11.6, 0.8, 1.6))
				return
			var tops: Array = Kit.GROUPS.get(&"tower_top", []).filter(func(id: StringName) -> bool: return String(look.era) in Kit.PIECES[id].get("ages", [String(look.era)]))
			var fitting := tops.filter(func(id: StringName) -> bool: return (String(id).contains("spire") or String(id).contains("crown") and not String(id).contains("water")) == stepped)
			_add(look, &"tower_top" if fitting.is_empty() else fitting[posmod(hash(outline[0]), fitting.size())], Transform3D(Basis(Vector3.UP, -(outline[1] - outline[0]).angle()), Vector3(middle.x, base + stage["to"], middle.y)), Vector3.ONE * clampf(narrow / 9.0, 1.0, 2.2))


## Height above the ground floor from which a pier of a tower can run up the building below it.
static func _pier_foot(item: RefCounted, walls: Array[Dictionary], at: Vector2, facing: Vector2) -> float:
	var top: float = item.building.height
	for wall in walls:
		var x: float = (at - wall["a"]).dot(wall["along"])
		if wall["out"].dot(facing) < 0.99 or absf((at - wall["a"]).dot(wall["out"])) > 0.1 or x < -0.1 or x > wall["length"] + 0.1:
			continue
		# Shop fronts, signs and entrances need the first storeys of the front.
		for foot: float in [0.0, item.building.floor_height * 1.6] if not wall["door"].has_area() else [item.building.floor_height * 1.6]:
			if not _blocked(wall, x, 0.55, foot, top):
				return foot
	return top


# --- Walls

## Hangs a wall piece on a wall by its own origin. `height` is above the ground floor.
static func _hang(look: Look, asset: StringName, wall: Dictionary, distance: float, height: float, scale := Vector3.ONE) -> void:
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * distance
	_add(look, asset, Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"] + height, at.y)), scale)


static func _add(look: Look, asset: StringName, frame: Transform3D, scale := Vector3.ONE) -> void:
	asset = Kit.one_of(asset, hash(Vector3i(frame.origin)), look.era)
	if asset.is_empty():
		return
	look.parts.append({"asset": asset, "transform": frame, "scale": scale, "size": Kit.SIZES[asset] * scale, "id": StringName("part_%d" % look.parts.size())})


## A line of letters no wider than `room`.
static func _text(look: Look, text: String, wall: Dictionary, distance: float, height: float, letter: float, color: Color, gap: float, room := INF) -> void:
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * distance + out * gap
	letter = minf(letter, room / (float(text.length()) * 0.66))
	look.labels.append({"text": text, "transform": Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"] + height, at.y)), "height": letter, "color": color})


static func _box(look: Look, wall: Dictionary, distance: float, height: float, size: Vector3, color: Color) -> void:
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * distance + out * size.z * 0.5
	look.boxes.append({"frame": Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"] + height + size.y * 0.5, at.y)), "size": size, "color": color})


## Vines, moss and cables, the older and poorer the more.
static func _overgrow(item: RefCounted, look: Look, wall: Dictionary, rng: RandomNumberGenerator) -> void:
	var type := &"cable_tangle" if Kit.period == &"future" else &"wall_growth"
	var share: float = GROWTH.get(Kit.period, 0.0)
	if look.district in SHABBY:
		share += 0.25
	var options: Array = Kit.GROUPS.get(type, [])
	if options.is_empty() or wall["length"] < 3.5:
		return
	for slot in clampi(int(wall["length"] / 5.0), 1, 4):
		if rng.randf() > share:
			continue
		var asset: StringName = options[rng.randi_range(0, options.size() - 1)]
		var size: Vector3 = Vector3.ONE * minf(1.0, (item.building.height - 0.1) / Kit.SIZES[asset].y)
		size.x *= rng.randf_range(0.6, 1.0)
		var half: float = Kit.SIZES[asset].x * size.x * 0.5
		var spot := rng.randf_range(half + 0.1, maxf(half + 0.1, wall["length"] - half - 0.1))
		# In the wasteland nobody keeps the windows free.
		var hidden: bool = _blocked(wall, spot, half, 0.0, Kit.SIZES[asset].y) if share < 0.6 else false
		var door: Rect2 = wall["door"]
		var front: bool = door.has_area() and door.position.x < spot + half + 0.3 and door.end.x > spot - half - 0.3
		if not hidden and not front and not _taken(look, wall, spot, half) and not wall.get("fronts", []).any(func(shop: Vector2) -> bool: return shop.x < spot + half and shop.y > spot - half):
			_hang(look, asset, wall, spot, 0.0, size)


## Repeats a one-metre piece along a wall, stretched slightly to fill it exactly.
static func _row(look: Look, asset: StringName, wall: Dictionary, from: float, to: float, height: float) -> void:
	var count := maxi(1, roundi(to - from))
	var wide := (to - from) / float(count)
	for index in count:
		_hang(look, asset, wall, from + (float(index) + 0.5) * wide, height, Vector3(wide, 1.0, 1.0))


## Turns of a corner, seen from outside, that the kit has fitted pieces for.
const TURNS := {"outer": -PI * 0.5, "wide": -PI * 0.25, "inner": PI * 0.5}


## Fits the trim around the corners. wall["cut"] tells _trim() how much of each end is taken, by kind of trim.
static func _turn_corners(item: RefCounted, look: Look, walls: Array[Dictionary], storey: float) -> void:
	for wall in walls:
		wall["cut"] = {}
	for wall in walls:
		var right := Vector2(wall["out"].y, -wall["out"].x)
		var ahead: bool = wall["along"].dot(right) > 0.0
		var corner: Vector2 = wall["b"] if ahead else wall["a"]
		for other in walls:
			var onward := Vector2(other["out"].y, -other["out"].x)
			var same: bool = other["along"].dot(onward) > 0.0
			if other == wall or corner.distance_to(other["a"] if same else other["b"]) > 0.02:
				continue
			for turn: String in TURNS:
				if absf(angle_difference(right.angle_to(onward), TURNS[turn])) > 0.09 or minf(wall["length"], other["length"]) < 1.7:
					continue
				for kind: String in ["plinth", "band", "pilaster", "cornice", "parapet"]:
					var asset := StringName(look.corners.get("%s_%s" % [kind, turn], ""))
					if asset.is_empty() or not look.pieces.has(kind) or (kind in ["cornice", "parapet"] and look.roof != &"flat"):
						continue
					var arm: float = -Kit.PIECES[asset]["min"][0]
					# Doors, windows and shop fronts keep their place.
					var free := true
					if kind in ["plinth", "pilaster"]:
						for side: Array in [[wall, wall["length"] - arm if ahead else 0.0], [other, 0.0 if same else other["length"] - arm]]:
							var span := Vector2(side[1], side[1] + arm)
							var door: Rect2 = side[0]["door"]
							var gaps: Array = side[0].get("fronts", []) + side[0].get("doors", []) + ([Vector2(door.position.x - 0.35, door.end.x + 0.35)] if door.has_area() else [])
							if gaps.any(func(gap: Vector2) -> bool: return gap.x < span.y and gap.y > span.x) or (kind == "pilaster" and _blocked(side[0], (span.x + span.y) * 0.5, arm * 0.5, 0.0, item.building.height)):
								free = false
					if not free:
						continue
					for side: Array in [[wall, ahead], [other, not same]]:
						var cut: Vector2 = side[0]["cut"].get(kind, Vector2.ZERO)
						cut[int(side[1])] = arm
						side[0]["cut"][kind] = cut
					var levels: Array = {"plinth": [0.0], "band": range(1, item.building.floor_count).map(func(level: int) -> float: return storey * level), "pilaster": range(item.building.floor_count).map(func(level: int) -> float: return storey * level)}.get(kind, [item.building.height])
					for height: float in levels:
						_add(look, asset, Transform3D(Basis(Vector3.UP, atan2(wall["out"].x, wall["out"].y)), Vector3(corner.x, wall["base"] + height, corner.y)), Vector3(1.0, storey / KIT_STOREY if kind == "pilaster" else 1.0, 1.0))


## Plinth, storey bands, cornice and parapet between the corners.
static func _trim(item: RefCounted, look: Look, wall: Dictionary, storey: float) -> void:
	var length: float = wall["length"]
	var top: float = item.building.height
	var door: Rect2 = wall["door"]
	var cut := func(kind: String) -> Vector2: return wall["cut"].get(kind, Vector2.ZERO)
	if length < 1.0:
		return
	if look.pieces.has("plinth"):
		var plinth := StringName(look.pieces["plinth"])
		var clear: Array[Vector2] = [Vector2(cut.call("plinth").x, length - cut.call("plinth").y)]
		var gaps: Array = wall.get("fronts", []).duplicate()
		if door.has_area():
			gaps.append(Vector2(door.position.x - 0.35, door.end.x + 0.35))
		for gap: Vector2 in gaps:
			var rest: Array[Vector2] = []
			for span in clear:
				rest.append(Vector2(span.x, minf(span.y, gap.x)))
				rest.append(Vector2(maxf(span.x, gap.y), span.y))
			clear = rest.filter(func(span: Vector2) -> bool: return span.y - span.x > 0.6)
		for span in clear:
			_hang(look, plinth, wall, (span.x + span.y) * 0.5, 0.0, Vector3(span.y - span.x, 1.0, 1.0))
	if look.pieces.has("band"):
		for level in range(1, item.building.floor_count):
			var ends: Vector2 = cut.call("band")
			_hang(look, StringName(look.pieces["band"]), wall, (length + ends.x - ends.y) * 0.5, storey * float(level), Vector3(length - ends.x - ends.y, 1.0, 1.0))
	if look.roof != &"flat":
		return
	# At corners without a fitted piece one wall runs on past it, so the two meet without lying in each other.
	if look.pieces.has("cornice"):
		var cornice := StringName(look.pieces["cornice"])
		var ends: Vector2 = cut.call("cornice")
		_row(look, cornice, wall, ends.x, length - ends.y if ends.y > 0.0 else length + maxf(0.0, Kit.PIECES[cornice]["max"][2]), top)
	if look.pieces.has("parapet"):
		var ends: Vector2 = cut.call("parapet")
		_row(look, StringName(look.pieces["parapet"]), wall, ends.x if ends.x > 0.0 else minf(0.23, length * 0.2), length - ends.y, top)


static func _dress_front(item: RefCounted, look: Look, wall: Dictionary, storey: float, rng: RandomNumberGenerator) -> void:
	var door: Rect2 = wall["door"]
	var middle := door.get_center().x
	var length: float = wall["length"]
	var top: float = item.building.height
	# Everything over the door has to fit on the wall it hangs on.
	var room := 2.0 * minf(middle, length - middle)
	var use := purpose(item)
	var entrance := StringName(look.pieces["entrance"])
	var fit := _entrance_fit(item, wall)
	var mall: bool = item.fronts.any(func(front: Dictionary) -> bool: return Kit.type_of(front["asset"]) == "mall_front")
	if use == "civic" and look.era == OLD and room > 5.4 and Kit.period == Kit.MODERN:
		_portico(item, look, wall, middle)
	elif mall:
		_mall_front(item, look, wall)
		return
	else:
		_hang(look, entrance, wall, middle, 0.0, fit)
	var porch := Kit.one_of(&"porch", rng.randi(), look.era)
	if use == "house" and look.district != &"trailer" and room > Kit.SIZES[porch].x + 0.4 and rng.randf() < 0.45:
		_hang(look, porch, wall, middle, -PORCH_FLOOR)
	if look.district == &"entertainment" and use in ["shop", "cafe"] and room > 5.2 and not _blocked(wall, middle, 2.4, 3.0, 5.9):
		var marquee := Kit.one_of(&"marquee", rng.randi(), look.era)
		_hang(look, marquee, wall, middle, 3.05 - minf(0.0, Kit.PIECES[marquee]["min"][1]))
	if use in ["house", "apartments", "works", "clinic"]:
		_add_lamps(look, wall, middle, Kit.SIZES[entrance].x * fit.x * 0.5 + 0.25)
	var half: float = Kit.SIZES[entrance].x * fit.x * 0.5 + 0.12
	match String(Kit.PURPOSES[use]["ground"]):
		"storefront":
			_add_shop_fronts(item, look, wall, middle)
	if Kit.PURPOSES[use]["balconies"] or (use == "flats_over_shop" and rng.randf() < 0.5):
		_add_balconies(look, wall, storey)
	# The proper name goes over the door unless a shop front already carries it.
	var crowned := use in ["shop", "cafe", "works", "civic"] and look.roof == &"flat" and look.pieces.has("pediment") and length > 5.0 and rng.randf() < 0.5
	if crowned:
		var pediment := StringName(look.pieces["pediment"])
		var wide: float = minf(length * 0.55, 4.8) / Kit.SIZES[pediment].x
		_hang(look, pediment, wall, length * 0.5, top + (0.7 if look.pieces.has("parapet") else 0.0), Vector3(wide, minf(wide, 1.0), 1.0))
	if not look.title.is_empty() and use not in ["shop", "cafe", "flats_over_shop", "civic"] or (use == "civic" and look.era != OLD):
		var ink := Color("f4f1e6") if look.tone.get_luminance() < 0.42 else Color("2f3438")
		var high := storey + 0.5 if item.building.floor_count > 1 else minf(top - 0.45, 3.65)
		_text(look, look.title.to_upper() if use == "works" else look.title, wall, middle, high, 0.34, ink, 0.09, room - 0.6)
		half = maxf(half, minf(0.34 * (0.44 if use == "works" else 0.35) * float(look.title.length()), (room - 0.6) * 0.5))
	_add_sign(item, look, wall, storey, middle, half, String(Kit.PURPOSES[use]["icon"]))


## The sign that tells the purpose of a building from down the street.
static func _add_sign(item: RefCounted, look: Look, wall: Dictionary, storey: float, middle: float, half: float, icon: String) -> void:
	if icon == "house":
		return
	# A district without this icon borrows it from another of the same age.
	var age := look.style.trim_prefix(look.district)
	var sign := ""
	for district: String in [String(look.district), "commercial", "administrative", "industrial", "residential"]:
		for look_of: Dictionary in Kit.STYLES[district + age]["looks"].values():
			sign = look_of["signs"].get(icon, sign) if sign.is_empty() else sign
	if sign.is_empty():
		return
	var level: float = storey if item.building.floor_count > 1 else item.building.height - 1.0
	for reach: float in [half + 0.45, half + 1.2, half + 2.2]:
		for side: float in [1.0, -1.0]:
			var spot := middle + side * reach
			if spot > 0.6 and spot < wall["length"] - 0.6 and not _blocked(wall, spot, 0.45, level, level + 0.9):
				_hang(look, StringName(sign), wall, spot, level + 0.02)
				return


## How far the surround of the front door is stretched to fit door and wall.
static func _entrance_fit(item: RefCounted, wall: Dictionary) -> Vector3:
	var door: Rect2 = wall["door"]
	var room := 2.0 * minf(door.get_center().x, wall["length"] - door.get_center().x)
	var size: Vector3 = Kit.SIZES[StringName(item.look.pieces["entrance"])]
	return Vector3(clampf(door.size.x / KIT_DOOR.x, 0.6, minf(1.2, room / size.x)), minf(1.0, (item.building.height - 0.1) / size.y), 1.0)


## Chooses the shop fronts of the wall with the street door, which `private` keeps away from back rooms:
## one wide front in a shopping centre, or else a row of bays on both sides of the door.
static func open_front(item: RefCounted, wall: Dictionary, private: Callable) -> void:
	var look: Look = item.look
	var use := purpose(item)
	var middle: float = wall["door"].get_center().x
	if look.district == &"shopping" and use in ["shop", "cafe"]:
		var mall := Kit.one_of(&"mall_front", hash(String(item.building.stable_id)), look.era)
		var at := middle - Kit.doorway(mall).get_center().x if not mall.is_empty() else 0.0
		if not mall.is_empty() and minf(at, wall["length"] - at) > Kit.SIZES[mall].x * 0.5 + 0.1:
			item.fronts.append({"wall": wall["index"], "asset": mall, "x": at, "scale": 1.0, "shut": {}})
			return
	if String(Kit.PURPOSES[use]["ground"]) != "storefront":
		return
	var asset := StringName(look.pieces["storefront"])
	var half: float = Kit.SIZES[StringName(look.pieces["entrance"])].x * _entrance_fit(item, wall).x * 0.5 + 0.12
	for run: Vector2 in [Vector2(0.1, middle - half), Vector2(middle + half, wall["length"] - 0.1)]:
		var count := int((run.y - run.x) / (BAY * 0.7))
		if count < 1:
			continue
		count = clampi(roundi((run.y - run.x) / BAY), 1, count)
		var wide := minf((run.y - run.x) / float(count), BAY * 1.25)
		# A short run hugs the door.
		var from := run.x if run.x > middle else run.y - wide * float(count)
		for index in count:
			var x := from + (float(index) + 0.5) * wide
			if not private.call(x - wide * 0.3) and not private.call(x + wide * 0.3):
				item.fronts.append({"wall": wall["index"], "asset": asset, "x": x, "scale": wide / Kit.SIZES[asset].x, "shut": {}})


static func _mall_front(item: RefCounted, look: Look, wall: Dictionary) -> void:
	var asset: StringName = item.fronts[0]["asset"]
	var middle: float = item.fronts[0]["x"]
	var half: float = Kit.SIZES[asset].x * 0.5
	_hang(look, asset, wall, middle, 0.0)
	wall["fronts"] = [Vector2(middle - half, middle + half)]
	look.fronts.assign(wall["fronts"])
	_text(look, look.title, wall, middle, MALL_SIGNS.get(String(asset).get_slice("@", 0), 4.2), 0.42, Color("f7edd4"), float(Kit.PIECES[asset]["max"][2]) + 0.03, 4.4)


static func _portico(item: RefCounted, look: Look, wall: Dictionary, middle: float) -> void:
	var scale := 1.35 if item.building.floor_count > 1 else 0.95
	var size: Vector3 = Kit.SIZES[&"portico"] * scale
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * middle + out * (size.z * 0.5 + 0.02)
	_add(look, &"portico", Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"], at.y)), Vector3.ONE * scale)
	# Columns stand on blocks that reach the ground.
	for side: float in [-1.0, 1.0]:
		for share: float in [0.27, 0.5]:
			_box(look, wall, middle + side * share * 2.0 * (size.x * 0.5 - 0.23 * scale), -1.6, Vector3(0.36 * scale, 1.6, 0.4), look.tone.darkened(0.1))
			look.boxes[-1]["frame"].origin += Vector3(out.x, 0.0, out.y) * (size.z - 0.42 * scale)
	_text(look, look.title, wall, middle, size.y * 0.79, 0.34 * scale, Color("4a4438"), size.z + 0.06)


## The shop fronts chosen by open_front(); the longest run of them carries the name.
static func _add_shop_fronts(item: RefCounted, look: Look, wall: Dictionary, middle: float) -> void:
	var asset := StringName(look.pieces["storefront"])
	var text := Kit.anchor(asset, "sign_text")
	var fronts: Array[Vector2] = []
	var best := Vector2.ZERO
	for front: Dictionary in item.fronts:
		var wide: float = Kit.SIZES[asset].x * front["scale"] * 0.5
		_hang(look, asset, wall, front["x"], 0.0, Vector3(front["scale"], 1.0, 1.0))
		if fronts.is_empty() or fronts[-1].y < front["x"] - wide - 0.05:
			fronts.append(Vector2(front["x"] - wide, front["x"] + wide))
		else:
			fronts[-1].y = front["x"] + wide
	for run in fronts:
		best = run if run.y - run.x > best.y - best.x else best
	wall["fronts"] = fronts
	look.fronts = fronts
	var ink := Color("f7edd4") if Color(Kit.PIECES[asset]["color"]).get_luminance() < 0.62 else Color("2f3438")
	if best != Vector2.ZERO:
		_text(look, look.title, wall, (best.x + best.y) * 0.5, text.y, 0.3, ink, text.z + 0.02, best.y - best.x - 0.4)
	else:
		_text(look, look.title, wall, middle, 3.62, 0.3, Color("f4f1e6") if look.tone.get_luminance() < 0.42 else Color("2f3438"), 0.09, 2.0 * middle - 0.4)


static func _dress_side(item: RefCounted, look: Look, wall: Dictionary, storey: float, rng: RandomNumberGenerator) -> void:
	var use := purpose(item)
	var length: float = wall["length"]
	if use in ["shop", "cafe", "clinic"]:
		for rect: Rect2 in wall["openings"]:
			if rect.position.y < storey and rect.end.y + 0.45 < storey and rng.randf() < 0.6:
				_hang(look, StringName(look.pieces["awning"]), wall, rect.get_center().x, rect.end.y + 0.42)
	elif look.era != OLD and use in ["apartments", "flats_over_shop", "office"]:
		# Air conditioners somebody hung under the windows later.
		for rect: Rect2 in wall["openings"]:
			if rect.position.y > storey and rng.randf() < 0.18:
				_hang(look, &"wall_fitting_ac_unit", wall, rect.get_center().x, rect.position.y - 0.62)
	if length > 4.0 and rng.randf() < 0.5:
		for fitting: Array in [[&"wall_fitting_meter", 0.75, 0.9], [&"wall_fitting_vent" if use != "house" else &"wall_fitting_meter", length - 0.9, 2.3], [&"wall_fitting_alarm", 1.6, 2.7]]:
			if (fitting[0] != &"wall_fitting_alarm" or use in ["shop", "works", "office"]) and not _blocked(wall, fitting[1], 0.4, fitting[2] - 0.1, fitting[2] + 0.8) and not _taken(look, wall, fitting[1], 0.4):
				_hang(look, fitting[0], wall, fitting[1], fitting[2])


## True where there is a garage door in this wall.
static func _taken(look: Look, wall: Dictionary, x: float, half: float) -> bool:
	return wall.get("doors", []).any(func(door: Vector2) -> bool: return door.x < x + half and door.y > x - half)


static func _add_lamps(look: Look, wall: Dictionary, middle: float, reach: float) -> void:
	for side: float in [-1.0, 1.0]:
		var spot := middle + side * reach
		if spot > 0.2 and spot < wall["length"] - 0.2 and not _blocked(wall, spot, 0.15, 1.7, 2.3):
			_hang(look, &"wall_fitting_lamp", wall, spot, 1.8)


static func _blocked(wall: Dictionary, x: float, half: float, low: float, high: float) -> bool:
	return wall["openings"].any(func(rect: Rect2) -> bool: return rect.position.x < x + half and rect.end.x > x - half and rect.position.y < high and rect.end.y > low)


static func _add_balconies(look: Look, wall: Dictionary, storey: float) -> void:
	if not look.pieces.has("balcony"):
		return
	var asset := StringName(look.pieces["balcony"])
	var half: float = Kit.SIZES[asset].x * 0.5
	var taken: Array[Vector2] = []
	for rect: Rect2 in wall["openings"]:
		var level := floorf(rect.position.y / storey)
		var x := rect.get_center().x
		if level < 1.0 or x < half or x > wall["length"] - half or taken.any(func(other: Vector2) -> bool: return other.y == level and absf(other.x - x) < half * 2.0 + 0.1):
			continue
		# The entrance and the sign beside it reach a little above the first storey line.
		if level == 1.0 and absf(x - wall["door"].get_center().x) < half + 2.6:
			continue
		taken.append(Vector2(x, level))
		_hang(look, asset, wall, x, level * storey + 0.12)


## The make of garage door that suits a building.
static func gate_for(item: RefCounted) -> StringName:
	return Kit.one_of({OLD: &"roller_door_boards", MID: &"roller_door_roller", NEW: &"roller_door_sectional"}[item.look.era] if Kit.period == Kit.MODERN else &"roller_door", hash(String(item.building.stable_id)), item.look.era)


static func _add_fire_escape(item: RefCounted, look: Look, walls: Array[Dictionary], storey: float) -> void:
	var stair := Kit.one_of(&"fire_escape_stair", 0, look.era)
	if stair.is_empty():
		return
	var wide: float = Kit.SIZES[stair].x * 0.5 + 0.1
	for wall in walls:
		if wall["door"].has_area():
			continue
		for rect: Rect2 in wall["openings"]:
			var x := rect.get_center().x
			if rect.position.y < storey or rect.position.y > storey * 2.0 or x < wide or x > wall["length"] - wide:
				continue
			for level in range(1, item.building.floor_count):
				_hang(look, &"fire_escape_stair" if level < item.building.floor_count - 1 else &"fire_escape_ladder", wall, x, storey * float(level), Vector3(1.0, storey / KIT_STOREY, 1.0))
			return


# --- Roofs

## Ridge ends and the matching corner order of a four-cornered pitched roof:
## {"corners": p0..p3 with p0-p1 and p2-p3 the long sides, "ridge": [near p0/p3, near p1/p2], "rise"}
## With `fixed` the ridge follows the first side, however short that is.
static func roof_shape(look: Look, footprint: PackedVector2Array, fixed := false) -> Dictionary:
	var corners := Geometry2D.offset_polygon(footprint, 0.45, Geometry2D.JOIN_MITER)[0]
	if corners.size() != 4:
		corners = footprint.duplicate()
	if fixed:
		# The offset may start at another corner.
		while absf((corners[1] - corners[0]).normalized().dot((footprint[1] - footprint[0]).normalized())) < 0.7:
			corners = PackedVector2Array([corners[1], corners[2], corners[3], corners[0]])
	elif corners[0].distance_to(corners[1]) + corners[2].distance_to(corners[3]) < corners[1].distance_to(corners[2]) + corners[3].distance_to(corners[0]):
		corners = PackedVector2Array([corners[1], corners[2], corners[3], corners[0]])
	var from := (corners[0] + corners[3]) * 0.5
	var to := (corners[1] + corners[2]) * 0.5
	var short := (corners[0].distance_to(corners[3]) + corners[1].distance_to(corners[2])) * 0.5
	var inset := (to - from).normalized() * minf(short * 0.5, from.distance_to(to) * 0.42) if look.roof == &"hip" else Vector2.ZERO
	return {"corners": corners, "ridge": [from + inset, to - inset], "rise": minf(short * 0.5 * look.rise, 4.2)}


## One roof for each wing, the main one first.
static func roof_shapes(look: Look, building: FoundationBuildingRecord) -> Array:
	if not building.has_meta(&"wings"):
		return [roof_shape(look, building.footprint)]
	return building.get_meta(&"wings").map(func(wing: PackedVector2Array) -> Dictionary: return roof_shape(look, wing, true))


static func _dress_roof(item: RefCounted, look: Look, top: float, rng: RandomNumberGenerator) -> void:
	var footprint: PackedVector2Array = item.building.footprint
	if look.roof != &"flat":
		var shape: Dictionary = roof_shapes(look, item.building)[0]
		var at: Vector2 = shape["ridge"][0].lerp(shape["ridge"][1], 0.2 if rng.randf() < 0.5 else 0.8)
		_add(look, &"chimney_pair", Transform3D(Basis.IDENTITY, Vector3(at.x, top + shape["rise"] - 0.75, at.y)))
		return
	if item.need == &"town_hall" and Kit.GROUPS.has(&"city_dome"):
		var middle := FoundationBlockRecord._polygon_centroid(footprint)
		_add(look, Kit.one_of(&"city_dome", item.building.floor_count, look.era), Transform3D(Basis.IDENTITY, Vector3(middle.x, top - 0.1, middle.y)))
	var use := purpose(item)
	var floors: int = item.building.floor_count
	var wanted: Array[StringName] = []
	for piece: String in Kit.PURPOSES[use]["roof"]:
		wanted.append(StringName(piece))
	if use == "works":
		wanted.erase(&"smokestack")
		if look.era == OLD or rng.randf() < 0.35:
			wanted.push_front(&"smokestack_brick" if look.era == OLD else &"smokestack_steel")
		if look.era != OLD:
			wanted.erase(&"skylight_saw")
			wanted.append_array([&"skylight_ridge", &"skylight_ridge"])
		else:
			wanted.append_array([&"skylight_saw", &"skylight_saw"])
		wanted.append_array([&"roof_vent", &"rooftop_unit_duct"])
	elif look.era == OLD:
		wanted.append_array([&"water_tank_timber", &"chimney_pair", &"roof_pipes"] if floors >= 4 else [&"chimney_pair", &"roof_pipes"])
	else:
		wanted.append(&"roof_pipes")
		if floors >= 3:
			wanted.append_array([&"rooftop_unit_fans", &"skylight_flat", &"water_tank_steel" if look.era == MID else &"solar_panels_low"])
	if look.era == NEW or Kit.period == &"wasteland":
		wanted.append_array([&"solar_panels_low", &"solar_panels_low"])
	if look.zone == Region.COMMERCIAL and look.era != OLD and floors in [2, 3] and rng.randf() < 0.3:
		wanted.push_front(&"billboard_posts")
	var taken: Array[PackedVector2Array] = []
	if not look.stages.is_empty():
		taken.append(look.stages[0]["outline"])
	var bounds: Rect2 = item.building.world_bounds
	var inner := Geometry2D.offset_polygon(footprint, -0.7)
	if inner.is_empty():
		return
	var yaw: float = -(footprint[1] - footprint[0]).angle()
	for name in wanted:
		var asset := Kit.one_of(name, rng.randi(), look.era)
		if asset.is_empty():
			continue
		for attempt in 10:
			var at := bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size
			var frame := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, top, at.y))
			var outline := Gen.box_corners_2d(frame, Kit.SIZES[asset], 0.2)
			if not Geometry2D.clip_polygons(outline, inner[0]).is_empty() or taken.any(func(other: PackedVector2Array) -> bool: return not Geometry2D.intersect_polygons(outline, other).is_empty()):
				continue
			taken.append(outline)
			_add(look, asset, frame)
			if Kit.type_of(asset) == "billboard":
				billboard_text(look.labels, asset, frame, rng)
			break


const SLOGANS := {
	Kit.MODERN: ["FRESH EVERY DAY", "OPEN LATE", "CITY RADIO 98.4", "SUMMER SALE", "RIDE THE BUS", "NEW FLATS", "GOOD COFFEE", "SEE THE COAST"],
	&"western": ["FEED AND SEED", "BATHS 5 CENTS", "HATS AND BOOTS", "STAGE AT NOON"],
	&"wasteland": ["CLEAN WATER", "WE BUY SCRAP", "NO RAIDERS", "FUEL AHEAD", "SAFE BEDS"],
	&"future": ["FLY TODAY", "NEW BODIES", "ORBIT HOMES", "DREAM MORE", "MARS IS OPEN"],
	&"noir": ["SMOKE LUCKY", "FIGHT TONIGHT", "WAR BONDS", "NO VACANCY", "HOTEL ROYAL"],
}


static func billboard_text(labels: Array[Dictionary], asset: StringName, frame: Transform3D, rng: RandomNumberGenerator) -> void:
	var slogans: Array = SLOGANS.get(Kit.period, SLOGANS[Kit.MODERN])
	labels.append({"text": slogans[rng.randi_range(0, slogans.size() - 1)], "height": 0.52, "color": Color("fbf7ea"), "transform": frame.translated_local(Kit.anchor(asset, "sign_text") + Vector3(0.0, 0.0, 0.03))})


static func _rng(result: Gen.AreaResult, item: RefCounted, key: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_%s:%s" % [key, item.building.stable_id]))
	return rng
