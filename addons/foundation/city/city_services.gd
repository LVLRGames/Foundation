extends RefCounted

## What the people of a city need: schools, a hospital, grocers, a stadium. How many there are follows
## from the population, and each stands where most people have it near. Large ones get a site of their
## own, made of several plots; the others move into a building that suits them.
## ponytail: a city without end has no population to share out, so it has only the random venues.

const District = preload("res://addons/foundation/city/city_district.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")

const TOWN := District.ADMINISTRATIVE
const SHOPS := District.COMMERCIAL
const HOMES := District.RESIDENTIAL
const WORKS := District.INDUSTRIAL

## People living on a tile of each district, measured at 40 m² of housing each.
const PEOPLE := {
	&"commercial": 550, &"historic": 140, &"entertainment": 80, &"innercity": 1000, &"rundown": 560, &"projects": 950, &"condo": 1030,
	&"residential": 340, &"wealthy": 530, &"suburb": 250, &"gated": 210, &"seaside": 215, &"slum": 115, &"trailer": 170, &"country": 35, &"military": 160,
}

## "per" people share one; every city has at least one. "where" are the kinds of districts it may be in.
## "site" is the size of its own plot and "hall" that of the building on it; without them it moves into a
## building of about "area" square metres. "rooms" turns rooms of the floor plan into others. "scene" is
## an open place instead of a building. "look" is the district whose style it is built in, and "yard" what
## stands beside it. "names" are those of each period in the order of Kit.PERIODS; "" where it has none.
const NEEDS := {
	&"town_hall": {"per": 74000, "where": [TOWN], "kind": Layout.OFFICE, "site": Vector2(44, 50), "hall": Vector2(32, 20), "floors": 3, "look": TOWN, "rooms": {&"open_office": &"council_chamber"},
		"names": ["Town Hall", "Town Hall", "House of Elders", "Speakers' House", "The Overseer", "City Core", "City Hall", "Guild Hall"]},
	&"court": {"per": 18500, "where": [TOWN], "kind": Layout.OFFICE, "area": 450.0, "floors": 2, "look": TOWN, "rooms": {&"open_office": &"courtroom", &"meeting": &"cells"},
		"names": ["Court House", "Court House", "", "Judgement House", "The Tribunal", "Justice Core", "Court House", "Assize Court"]},
	&"library": {"per": 8900, "where": [TOWN, SHOPS], "kind": Layout.SHOP, "area": 420.0, "floors": 1, "look": TOWN, "rooms": {&"shop": &"library"},
		"names": ["Public Library", "Reading Room", "", "Story House", "The Archive", "Data Library", "Public Library", "Scriptorium"]},
	&"college": {"per": 14800, "where": [HOMES, SHOPS], "kind": Layout.OFFICE, "site": Vector2(52, 52), "hall": Vector2(40, 20), "floors": 4, "look": TOWN, "rooms": {&"open_office": &"lecture_hall", &"meeting": &"laboratory", &"break_room": &"canteen"},
		"yard": ["park_bench", "park_bench", "tree", "tree", "monument"], "names": ["City College", "", "", "", "", "Neuro Academy", "City College", "Abbey School"]},
	&"school": {"per": 2600, "where": [HOMES, SHOPS], "kind": Layout.OFFICE, "site": Vector2(44, 52), "hall": Vector2(34, 16), "floors": 2, "look": TOWN, "rooms": {&"open_office": &"classroom", &"meeting": &"classroom", &"break_room": &"canteen"},
		"yard": ["basketball_hoop", "goalposts", "service_vehicle_school_bus", "picnic_table", "picnic_table", "park_bench"], "names": ["Elementary School", "School House", "", "Learning House", "The Schoolroom", "Learning Hub", "Public School", "Grammar School"]},
	&"hospital": {"per": 13300, "where": [HOMES, SHOPS], "kind": Layout.CLINIC, "site": Vector2(48, 50), "hall": Vector2(36, 22), "floors": 4, "look": TOWN, "rooms": {&"lab": &"med_bay", &"open_office": &"med_bay"},
		"yard": ["service_vehicle_ambulance", "service_vehicle_ambulance", "park_bench", "tree"], "names": ["City Hospital", "Infirmary", "", "House of Healing", "Field Hospital", "Med Tower", "City Hospital", "Almshouse"]},
	&"clinic": {"per": 2950, "where": [HOMES, SHOPS], "kind": Layout.CLINIC, "area": 220.0, "floors": 1, "rooms": {},
		"names": ["Health Centre", "Doctor", "Healer", "Healer's Hut", "Bone Saw", "Med Pod", "Dr. Lazlo", "Barber Surgeon"]},
	&"police": {"per": 6650, "where": [SHOPS, HOMES, TOWN], "kind": Layout.OFFICE, "area": 380.0, "floors": 2, "rooms": {&"open_office": &"squad_room", &"meeting": &"cells"},
		"yard": ["service_vehicle_police_car", "service_vehicle_police_car"], "names": ["Police Station", "Sheriff", "", "Watch House", "The Wardens", "Peacekeepers", "Police Station", "City Watch"]},
	&"fire": {"per": 4800, "where": [SHOPS, HOMES, WORKS], "kind": Layout.WAREHOUSE, "site": Vector2(34, 36), "hall": Vector2(24, 17), "floors": 1, "rooms": {&"warehouse": &"engine_hall", &"stock": &"bunk_room"},
		"yard": ["service_vehicle_fire_engine", "service_vehicle_fire_engine"], "names": ["Fire Station", "Fire Company", "", "", "Fire Crew", "Fire Station", "Fire Department", "Fire Watch"]},
	&"post": {"per": 6650, "where": [SHOPS, HOMES, TOWN], "kind": Layout.SHOP, "area": 250.0, "floors": 1, "rooms": {&"shop": &"post_office"},
		"names": ["Post Office", "Post & Telegraph", "", "", "Couriers", "Drone Post", "Post Office", "Messengers"]},
	&"grocery": {"per": 1400, "where": [HOMES, SHOPS], "kind": Layout.SHOP, "area": 420.0, "floors": 1, "rooms": {&"shop": &"supermarket"},
		"names": ["Supermarket", "General Store", "Food Store", "Food Hall", "Tins & Water", "Food Mart", "Grocery", "Provisions"]},
	&"bakery": {"per": 2050, "where": [HOMES, SHOPS], "kind": Layout.SHOP, "area": 180.0, "floors": 1, "rooms": {&"shop": &"bakery"},
		"names": ["Bakery", "Bakery", "Flat Bread", "Bread Oven", "Bread Line", "Synth Bakery", "Bakery", "Bakehouse"]},
	&"pharmacy": {"per": 3350, "where": [HOMES, SHOPS], "kind": Layout.SHOP, "area": 200.0, "floors": 1, "rooms": {&"shop": &"pharmacy"},
		"names": ["Pharmacy", "Apothecary", "Roots", "Herbs", "Meds", "Pharma", "Drug Store", "Apothecary"]},
	&"bank": {"per": 4450, "where": [SHOPS, TOWN], "kind": Layout.SHOP, "area": 380.0, "floors": 1, "rooms": {&"shop": &"bank"},
		"names": ["Savings Bank", "Bank", "", "", "", "Credit Exchange", "Savings Bank", "Money Lender"]},
	&"fuel": {"per": 2050, "where": [HOMES, SHOPS, WORKS], "site": Vector2(30, 27), "scene": &"stable", "kind": Layout.SHOP, "hall": Vector2(12, 7.6), "back": true, "floors": 1, "rooms": {},
		"names": ["Gas Station", "Livery Stable", "", "", "Fuel Stop", "Charging Station", "Gas Station", "Stables"]},
	&"cemetery": {"per": 11100, "where": [HOMES], "site": Vector2(44, 44), "scene": &"cemetery",
		"names": ["Cemetery", "Boot Hill", "Burial Ground", "Burial Ground", "Graveyard", "Memorial Garden", "Cemetery", "Graveyard"]},
	&"stadium": {"per": 22200, "where": [HOMES, SHOPS, WORKS], "site": Vector2(82, 66), "scene": &"stadium",
		"names": ["City Stadium", "Rodeo", "Great Ring", "Great Ring", "The Arena", "Mega Arena", "City Stadium", "Tournament Ground"]},
	&"arena": {"per": 22200, "where": [SHOPS, HOMES], "site": Vector2(56, 52), "scene": &"arena",
		"names": ["Sports Arena", "Bull Ring", "Fighting Ring", "Fighting Ring", "Thunder Pit", "Laser Arena", "Boxing Arena", "Jousting Yard"]},
	# Region finds the place for it: one in a city with a town wall.
	&"castle": {"where": [HOMES], "site": Vector2(176, 176), "set": 96.0, "kind": Layout.OFFICE, "hall": Vector2(34, 20), "floors": 3, "look": TOWN, "rooms": {&"open_office": &"great_hall", &"meeting": &"great_hall", &"office": &"den"},
		"names": ["", "", "", "", "", "", "", "Castle"]},
}


## The open place that serves a need instead of a building. With cars, stables are gas stations, which have a shop.
static func scene(need: StringName) -> StringName:
	return &"" if NEEDS[need].has("hall") and District.level()["motor"] else NEEDS[need].get("scene", &"")


static func title(need: StringName) -> String:
	return NEEDS[need]["names"][Kit.PERIODS.find(Kit.period)]


static func population(region: RefCounted) -> int:
	var total := 0
	for tile: Vector2i in region.city_tiles():
		total += PEOPLE.get(region.district(tile), 0)
	return total


## Which needs each tile of a region serves, as {tile: [need, ...]}, sites first.
static func share_out(region: RefCounted) -> Dictionary:
	var out: Dictionary = {}
	var tiles: Array[Vector2i] = region.city_tiles()
	var homes := tiles.filter(func(tile: Vector2i) -> bool: return PEOPLE.has(region.district(tile)))
	var total := population(region)
	# The largest site first, since not every tile has room for it.
	var order := NEEDS.keys()
	order.erase(&"castle")
	order.sort_custom(func(a: StringName, b: StringName) -> bool: return NEEDS[a].get("site", Vector2.ZERO).x > NEEDS[b].get("site", Vector2.ZERO).x)
	var sites: Dictionary = {}
	for need: StringName in order:
		var facts: Dictionary = NEEDS[need]
		var site: Vector2 = facts.get("site", Vector2.ZERO)
		var wanted := maxi(1, roundi(float(total) / facts["per"]))
		var fitting: Array[Vector2i] = []
		# Tiles with a diagonal or a roundabout have odd blocks, so they come second.
		for plain: bool in [true, false]:
			if fitting.size() < wanted:
				fitting = tiles.filter(func(tile: Vector2i) -> bool:
					return not (site.x > 0.0 and tile == region.castle.get("tile")) and region.zone(tile) in facts["where"] and region.district(tile) != &"military" and not (site.x > 0.0 and site.x < 40.0 and District.DISTRICTS[region.district(tile)].has("wall")) and (site == Vector2.ZERO or sites.get(tile, 0.0) + site.x < 90.0 and region.has_room(tile, plain)))
		if fitting.is_empty():
			fitting = tiles.filter(func(tile: Vector2i) -> bool: return region.zone(tile) in facts["where"])
		if fitting.is_empty():
			fitting = tiles.duplicate()
		var near: Dictionary = {}
		for count in mini(wanted, fitting.size()):
			var best := Vector2i.ZERO
			var least := INF
			for tile: Vector2i in fitting:
				var cost := 0.0
				for home: Vector2i in homes:
					cost += PEOPLE[region.district(home)] * minf(near.get(home, 99.0), Vector2(home).distance_to(tile))
				# Better a few streets further than everything in one place.
				cost *= 1.0 + 0.06 * out.get(tile, []).size()
				if cost < least:
					least = cost
					best = tile
			fitting.erase(best)
			for home: Vector2i in homes:
				near[home] = minf(near.get(home, 99.0), Vector2(home).distance_to(best))
			out.get_or_add(best, []).append(need)
			sites[best] = sites.get(best, 0.0) + site.x
	return out


## Gives every need of a tile that has no site of its own the building that suits it best.
static func move_in(buildings: Array, needs: Array) -> void:
	for item: RefCounted in buildings:
		if item.building.has_meta(&"need"):
			_take(item, item.building.get_meta(&"need"))
	for need: StringName in needs:
		if not scene(need).is_empty() or buildings.any(func(item: RefCounted) -> bool: return item.need == need):
			continue
		var facts: Dictionary = NEEDS[need]
		var best: RefCounted
		var least := INF
		for item: RefCounted in buildings:
			if not item.enterable or not item.need.is_empty() or item.building.has_meta(&"church"):
				continue
			var area: float = facts["area"] if facts.has("area") else facts["hall"].x * facts["hall"].y
			var cost := absf(item.building.footprint_area - area) + 90.0 * absi(item.building.floor_count - facts["floors"])
			if cost < least:
				least = cost
				best = item
		if best != null:
			_take(best, need)


static func _take(item: RefCounted, need: StringName) -> void:
	item.need = need
	if item.enterable:
		item.kind = NEEDS[need]["kind"]
