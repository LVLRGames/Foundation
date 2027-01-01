extends RefCounted

## What sets the districts and periods of a city apart: which buildings they have, how close these
## stand, and what lies around them. Names are types of the ArtBench kit; a period without a type uses
## its Kit.SWAPS or goes without.

const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")

## Planning treats every district as one of these four.
const COMMERCIAL := &"commercial"
const ADMINISTRATIVE := &"administrative"
const RESIDENTIAL := &"residential"
const INDUSTRIAL := &"industrial"

## "floors", "cover" (share of the plot built on) and "front" (metres of plot along the street) replace
## the zone's own. "low" and "tall" are the kinds of building below and from three floors, with their
## shares. "wall" is what stands all round it. "scene" fills "plots" of the plots, "open" is what becomes of the ground between them, best first
## (Places.USES), and "yard" is what else people keep beside buildings. "rows" are houses wall to wall and "malls" shops behind a car park, see city_rows.gd.
const DISTRICTS := {
	&"commercial": {"open": [&"lot", &"garden", &"market", &"service"], "label": "Commercial district", "rows": {"share": 0.3, "wide": 13.0, "deep": 18.0}, "zone": COMMERCIAL, "scene": &"market", "plots": 1, "yard": ["planter", "market_stall"]},
	&"administrative": {"open": [&"park", &"lot", &"garden"], "label": "Administrative district", "zone": ADMINISTRATIVE, "scene": &"civic", "plots": 1, "yard": ["planter", "topiary", "bollard"]},
	&"residential": {"open": [&"playground", &"garden", &"allotments", &"park", &"court", &"lot"], "label": "Residential district", "malls": 1, "rows": {"share": 0.4, "wide": 8.6, "deep": 11.5, "same": 0.75}, "zone": RESIDENTIAL, "scene": &"churchyard", "plots": 1, "yard": ["patio_set", "washing_line", "barbecue", "water_catcher"]},
	&"industrial": {"open": [&"storage", &"lot", &"service"], "label": "Industrial district", "zone": INDUSTRIAL, "scene": &"works", "plots": 1, "yard": ["barrels", "crane", "tyre_stack"]},
	&"business": {"open": [&"garden", &"lot", &"park", &"service"], "label": "Business district", "zone": COMMERCIAL, "floors": [3, 6], "scene": &"plaza", "plots": 1, "yard": ["planter", "bollard", "garden_tower"],
		"low": {Layout.OFFICE: 1.0}, "tall": {Layout.OFFICE: 0.95, Layout.CLINIC: 0.05}},
	&"historic": {"open": [&"market", &"garden", &"lot", &"park"], "label": "Historic quarter", "rows": {"share": 0.85, "wide": 10.5, "deep": 15.0}, "zone": COMMERCIAL, "floors": [2, 3], "scene": &"old_square", "plots": 1, "yard": ["wagon", "well", "barrels", "topiary"]},
	&"shopping": {"open": [&"lot", &"garden", &"playground", &"service"], "label": "Shopping district", "rows": {"share": 0.65, "wide": 12.5, "deep": 14.0}, "malls": 2, "zone": COMMERCIAL, "floors": [1, 2], "front": 40.0, "scene": &"market", "plots": 2, "yard": ["shopping_trolleys", "planter", "market_stall"],
		"low": {Layout.SHOP: 0.75, Layout.CAFE: 0.25}, "tall": {Layout.SHOP: 1.0}},
	&"entertainment": {"open": [&"lot", &"garden", &"service"], "label": "Entertainment district", "rows": {"share": 0.5, "wide": 13.0, "deep": 17.0}, "zone": COMMERCIAL, "floors": [1, 3], "scene": &"strip", "plots": 1, "yard": ["pylon_sign", "holo_ad", "street_junk"],
		"low": {Layout.SHOP: 0.55, Layout.CAFE: 0.45}, "tall": {Layout.SHOP: 0.4, Layout.CAFE: 0.4, Layout.FLATS_OVER_SHOP: 0.2}},
	&"innercity": {"open": [&"court", &"playground", &"lot", &"allotments", &"garden", &"service"], "label": "Inner city", "rows": {"share": 0.75, "wide": 10.0, "deep": 13.0, "same": 0.6}, "zone": COMMERCIAL, "floors": [2, 4], "scene": &"ruins", "plots": 1, "yard": ["street_junk", "basketball_hoop", "tyre_stack", "shopping_trolleys"],
		"low": {Layout.APARTMENTS: 0.45, Layout.SHOP: 0.35, Layout.CAFE: 0.2}, "tall": {Layout.APARTMENTS: 0.6, Layout.FLATS_OVER_SHOP: 0.4}},
	&"rundown": {"open": [&"ruins", &"lot", &"court", &"allotments", &"service"], "label": "Run-down quarter", "malls": 1, "rows": {"share": 0.5, "wide": 10.5, "deep": 13.0, "same": 0.5}, "zone": COMMERCIAL, "floors": [1, 3], "scene": &"ruins", "plots": 3, "yard": ["street_junk", "rubble", "wreck", "tyre_stack"],
		"low": {Layout.SHOP: 0.45, Layout.APARTMENTS: 0.35, Layout.OFFICE: 0.2}, "tall": {Layout.APARTMENTS: 0.5, Layout.FLATS_OVER_SHOP: 0.35, Layout.OFFICE: 0.15}},
	&"docks": {"open": [&"storage", &"boats", &"lot", &"service"], "label": "Docks", "zone": INDUSTRIAL, "scene": &"harbour", "plots": 3, "yard": ["fishing_gear", "mooring_post", "barrels", "boat", "crane"],
		"low": {Layout.WAREHOUSE: 0.85, Layout.CAFE: 0.15}, "tall": {Layout.WAREHOUSE: 1.0}},
	&"military": {"wall": &"base_fence", "open": [&"motor_pool", &"storage", &"lot"], "label": "Military base", "zone": INDUSTRIAL, "scene": &"base", "plots": 3, "yard": ["military_vehicle", "sandbags", "obstacle", "camo_net", "razor_wire"],
		"low": {Layout.WAREHOUSE: 0.4, Layout.OFFICE: 0.3, Layout.APARTMENTS: 0.3}, "tall": {Layout.OFFICE: 0.5, Layout.APARTMENTS: 0.5}},
	&"condo": {"open": [&"garden", &"playground", &"pool", &"lot", &"park"], "label": "Condominiums", "zone": RESIDENTIAL, "floors": [3, 5], "cover": [0.34, 0.5], "front": 32.0, "scene": &"pool", "plots": 1, "yard": ["topiary", "patio_set", "garden_tower"],
		"low": {Layout.APARTMENTS: 1.0}, "tall": {Layout.APARTMENTS: 1.0}},
	&"projects": {"open": [&"court", &"playground", &"lot", &"allotments", &"garden", &"park"], "label": "Housing projects", "zone": RESIDENTIAL, "floors": [4, 5], "cover": [0.3, 0.42], "front": 34.0, "scene": &"ruins", "plots": 1, "yard": ["basketball_hoop", "washing_line", "street_junk"],
		"low": {Layout.APARTMENTS: 1.0}, "tall": {Layout.APARTMENTS: 1.0}},
	&"wealthy": {"open": [&"garden", &"park"], "label": "Mansion district", "zone": RESIDENTIAL, "floors": [2, 3], "cover": [0.24, 0.36], "front": 34.0, "scene": &"pool", "plots": 1, "yard": ["swimming_pool", "topiary", "topiary", "patio_set", "classic_vehicle"],
		"low": {Layout.HOUSE: 1.0}, "tall": {Layout.HOUSE: 0.7, Layout.APARTMENTS: 0.3}},
	&"gated": {"wall": &"estate_wall", "open": [&"park", &"playground", &"garden"], "label": "Gated community", "zone": RESIDENTIAL, "front": 28.0, "floors": [1, 2], "cover": [0.25, 0.38], "scene": &"pool", "plots": 1, "yard": ["swimming_pool", "topiary", "patio_set", "basketball_hoop", "gatehouse"]},
	&"suburb": {"open": [&"playground", &"park", &"garden", &"court"], "label": "Suburb", "malls": 1, "zone": RESIDENTIAL, "front": 28.0, "floors": [1, 2], "scene": &"sports", "plots": 1, "yard": ["swimming_pool", "barbecue", "patio_set", "basketball_hoop", "washing_line", "topiary"]},
	&"seaside": {"open": [&"boats", &"garden", &"playground", &"park"], "label": "Seaside", "rows": {"share": 0.3, "wide": 9.0, "deep": 11.5, "same": 0.5}, "zone": RESIDENTIAL, "floors": [1, 2], "scene": &"beach", "plots": 4, "yard": ["boat", "beach_set", "patio_set", "fishing_gear"],
		"low": {Layout.HOUSE: 0.7, Layout.CAFE: 0.18, Layout.SHOP: 0.12}, "tall": {Layout.APARTMENTS: 1.0}},
	&"country": {"open": [&"allotments"], "label": "Countryside", "zone": RESIDENTIAL, "floors": [1, 2], "cover": [0.16, 0.26], "front": 38.0, "scene": &"farm", "mix": [&"orchard", &"paddock", &"allotments", &"farm"], "plots": 34, "yard": ["well", "hay", "wagon", "water_catcher", "farm_machine", "trough"]},
	&"trailer": {"open": [&"trailers", &"playground"], "label": "Trailer park", "zone": RESIDENTIAL, "floors": [1, 1], "scene": &"trailers", "plots": 14, "yard": ["barbecue", "washing_line", "street_junk", "patio_set", "swimming_pool"],
		"low": {Layout.HOUSE: 1.0}, "tall": {Layout.HOUSE: 1.0}},
	&"slum": {"open": [&"shanty", &"allotments"], "label": "Shanty town", "zone": RESIDENTIAL, "floors": [1, 2], "cover": [0.4, 0.6], "scene": &"shanty", "plots": 45, "yard": ["street_junk", "water_catcher", "washing_line", "outhouse", "tyre_stack"],
		"low": {Layout.HOUSE: 0.8, Layout.SHOP: 0.2}, "tall": {Layout.APARTMENTS: 1.0}},
}

## Where each district lies. Beside the centre, in the industrial wedge, and in rings from there on out.
const BESIDE: Array[StringName] = [&"business", &"historic", &"shopping"]
const WORKING: Array[StringName] = [&"industrial", &"military", &"docks"]
const INNER: Array[StringName] = [&"entertainment", &"innercity", &"condo", &"rundown", &"projects", &"residential"]
const OUTER: Array[StringName] = [&"wealthy", &"suburb", &"gated", &"slum", &"seaside", &"trailer", &"country", &"residential"]

## What the map calls an open place. Places.lay() says what stands there.
const SCENES := {
	&"market": "Market place", &"plaza": "Company plaza", &"old_square": "Old square", &"strip": "Funfair", &"works": "Storage yard",
	&"ruins": "Empty lot", &"harbour": "Harbour", &"beach": "Beach", &"base": "Parade ground", &"pool": "Pool club", &"farm": "Farm", &"orchard": "Orchard", &"paddock": "Paddock", &"allotments": "Market garden",
	&"trailers": "Trailer park", &"shanty": "Shacks", &"main_street": "Wagon yard", &"village": "Camp", &"camp": "Homestead", &"wastes": "Wreckage",
	&"stable": "Stables", &"cemetery": "Cemetery", &"civic": "Civic square", &"churchyard": "Churchyard", &"sports": "Sports ground",
	&"castle": "Muster yard", &"back_street": "Back street", &"skyport": "Landing pad",
}

## "age" is the age of modern buildings that those of the period resemble most, which decides on chimneys,
## solar panels and so on. "rise" is the most floors a building has with the closed ones on top. "motor" periods have cars, parking and road markings, "wires" have
## utility poles. "streets" are widths other than Region.WIDTHS, and "kerbs" whether roads lie a step below the pavements. "rooms" turns rooms of the floor plans into others.
const LEVELS := {
	Kit.MODERN: {"label": "Modern", "floors": 9, "rise": 36, "motor": true, "wires": true, "yard": []},
	&"western": {"rows": 1.2, "open": [&"wagons", &"garden", &"allotments"], "streets": {&"avenue": Vector2(6.6, 2.4), &"street": Vector2(4.2, 2.2), &"lane": Vector2(2.6, 2.0)}, "label": "Old West", "age": &"old", "floors": 3, "rise": 7, "motor": false, "wires": true, "road": "ground_soil", "walk": "ground_gravel", "scene": &"main_street", "plaster": "ecd3a8",
		"yard": ["hitching_rail", "trough", "wagon", "barrels"], "rooms": {&"living": &"parlour", &"studio": &"homestead", &"living_kitchen": &"homestead", &"laundry": &"tack_room", &"arcade": &"saloon", &"control_room": &"tack_room"}},
	&"primitive": {"rows": 0.0, "open": [&"camp"], "kerbs": false, "streets": {&"avenue": Vector2(2.4, 1.0), &"street": Vector2(1.8, 0.8), &"lane": Vector2(1.4, 0.6)}, "label": "Stone Age", "age": &"old", "floors": 2, "motor": false, "wires": false, "road": "ground_soil", "walk": "ground_gravel", "scene": &"village", "scenes": 5, "camps": 0.6, "plaster": "c2a585", "floor": "ground_soil",
		"yard": ["fire_pit", "bone_pile", "hut", "totem"], "rooms": {&"living": &"cave", &"studio": &"cave", &"living_kitchen": &"homestead", &"bedroom": &"den", &"small_bedroom": &"den", &"meeting": &"great_hall", &"lobby": &"great_hall", &"dining": &"great_hall", &"casino": &"great_hall", &"arcade": &"great_hall", &"control_room": &"great_hall", &"gym": &"great_hall", &"bank": &"great_hall", &"laboratory": &"den", &"med_bay": &"den", &"bunk_room": &"den"}},
	&"tribal": {"rows": 0.0, "open": [&"camp"], "kerbs": false, "streets": {&"avenue": Vector2(2.4, 1.0), &"street": Vector2(1.8, 0.8), &"lane": Vector2(1.4, 0.6)}, "label": "Tribal", "age": &"old", "floors": 2, "motor": false, "wires": false, "road": "ground_soil", "walk": "ground_gravel", "scene": &"village", "scenes": 5, "camps": 0.75, "plaster": "e6b98c", "floor": "ground_soil",
		"yard": ["fire_pit", "totem", "hut", "fishing_gear"], "rooms": {&"living": &"great_hall", &"studio": &"homestead", &"living_kitchen": &"cave", &"small_bedroom": &"den", &"meeting": &"great_hall", &"casino": &"great_hall", &"arcade": &"great_hall", &"control_room": &"great_hall", &"gym": &"great_hall", &"bank": &"great_hall", &"laboratory": &"den", &"med_bay": &"den", &"bunk_room": &"den"}},
	&"wasteland": {"open": [&"ruins", &"shanty", &"lot"], "label": "Wasteland", "age": &"mid", "floors": 5, "rise": 26, "motor": true, "wires": true, "scene": &"wastes", "scenes": 3, "plaster": "b5a48f", "floor": "ground_concrete",
		"yard": ["overgrowth", "overgrowth", "scrap_barricade", "tyre_stack", "wreck", "rubble", "street_junk"], "rooms": {&"studio": &"shelter", &"laundry": &"still", &"storage": &"still", &"guest_room": &"den"}},
	&"future": {"label": "Cyberpunk", "age": &"new", "floors": 9, "rise": 44, "motor": true, "wires": true, "scene": &"skyport", "scenes": 2, "plaster": "9babb2", "floor": "ground_concrete",
		"yard": ["drone", "holo_ad", "energy_tower", "garden_tower", "transit_pod"], "rooms": {&"studio": &"habitat", &"small_bedroom": &"pod_room", &"study": &"holo_room", &"laundry": &"core_room"}},
	&"noir": {"label": "Noir", "age": &"old", "floors": 9, "rise": 30, "motor": true, "wires": true, "scene": &"back_street", "scenes": 2, "plaster": "ffffff",
		"yard": ["street_steam", "noir_stand", "street_junk", "barrels"], "rooms": {&"living": &"parlour", &"arcade": &"saloon", &"control_room": &"tack_room"}},
	&"medieval": {"town_wall": true, "rows": 1.2, "kerbs": false, "streets": {&"avenue": Vector2(3.4, 1.4), &"street": Vector2(2.4, 1.0), &"lane": Vector2(1.7, 0.8)}, "label": "Medieval", "age": &"old", "floors": 3, "rise": 5, "motor": false, "wires": false, "road": "ground_cobble", "walk": "ground_paving", "scene": &"castle", "scenes": 2, "camps": 0.25, "plaster": "ffffff",
		"yard": ["barrels", "hay", "wagon", "banner_pole", "log_pile"], "rooms": {&"living": &"great_hall", &"studio": &"homestead", &"living_kitchen": &"homestead", &"small_bedroom": &"den", &"meeting": &"great_hall", &"lobby": &"great_hall", &"dining": &"great_hall", &"casino": &"saloon", &"arcade": &"saloon", &"control_room": &"great_hall", &"gym": &"great_hall", &"bank": &"great_hall", &"laboratory": &"den", &"med_bay": &"den", &"bunk_room": &"den"}},
}

## What lies outside the wall of a town that has one, where it is at the edge.
const OUTSIDE: Array[StringName] = [&"country", &"slum", &"trailer"]

## Fences of districts that do not have the usual garden ones.
const FENCES := {
	&"slum": [&"fence_scrap", &"fence_wattle", &"fence_hoarding"], &"rundown": [&"fence_chain", &"fence_board"], &"projects": [&"fence_chain", &"hedge"],
	&"innercity": [&"fence_chain", &"fence_iron"], &"trailer": [&"fence_chain", &"fence_picket"], &"country": [&"fence_wattle", &"fence_rail", &"fence_picket"],
	&"military": [&"fence_barbed", &"fence_concrete"], &"docks": [&"fence_mesh", &"fence_concrete"], &"industrial": [&"fence_mesh", &"fence_concrete", &"fence_barbed"],
}

## Places of their own kind that take over the main room of some buildings of a district.
## [district or "" for any, kind of building, names, {room of the floor plan: room it becomes}, share]
const VENUES := [
	[&"entertainment", Layout.SHOP, ["Lucky Star Casino", "The Golden Dice", "Silver Spade"], {&"shop": &"casino"}, 0.34],
	[&"entertainment", Layout.SHOP, ["Pixel Palace", "Joystick Hall"], {&"shop": &"arcade"}, 0.33],
	[&"entertainment", Layout.SHOP, ["The Orpheum", "Grand Theatre", "Playhouse"], {&"shop": &"theatre"}, 1.0],
	[&"entertainment", Layout.CAFE, ["The Velvet Room", "Blue Note", "Last Call"], {&"cafe": &"saloon"}, 0.8],
	[&"innercity", Layout.CAFE, ["The Corner Tap", "Rosie's Bar"], {&"cafe": &"saloon"}, 0.6],
	[&"docks", Layout.CAFE, ["The Anchor", "The Old Mooring"], {&"cafe": &"saloon"}, 1.0],
	[&"business", Layout.OFFICE, ["First City Bank", "Merchants Bank", "Trust & Savings"], {&"reception": &"bank", &"lobby": &"bank"}, 0.35],
	[&"business", Layout.OFFICE, ["Iron Gym", "Pulse Fitness"], {&"open_office": &"gym"}, 0.15],
	[&"commercial", Layout.SHOP, ["Savings Bank", "City Bank"], {&"shop": &"bank"}, 0.15],
	[&"commercial", Layout.SHOP, ["Uptown Gym", "The Boxing Club"], {&"shop": &"gym"}, 0.15],
	[&"shopping", Layout.SHOP, ["Fitness Barn", "Game Station"], {&"shop": &"gym"}, 0.12],
	[&"historic", Layout.SHOP, ["St Anne's Chapel", "The Old Shrine"], {&"shop": &"shrine"}, 0.3],
	[&"historic", Layout.SHOP, ["The Little Theatre", "Opera House"], {&"shop": &"theatre"}, 0.3],
	[&"rundown", Layout.SHOP, ["Mission Chapel", "Pawn & Loan"], {&"shop": &"shrine"}, 0.3],
	[&"seaside", Layout.SHOP, ["Pier Amusements", "Seaside Arcade"], {&"shop": &"arcade"}, 0.5],
	[&"military", Layout.WAREHOUSE, ["Command Post", "Signals Hall"], {&"warehouse": &"control_room"}, 0.5],
	[&"military", Layout.APARTMENTS, ["Barracks"], {&"living": &"bunk_room", &"living_kitchen": &"mess", &"studio": &"bunk_room", &"bedroom": &"bunk_room", &"small_bedroom": &"bunk_room"}, 1.0],
	[&"industrial", Layout.OFFICE, ["Research Laboratory", "Testing House"], {&"open_office": &"laboratory", &"office": &"laboratory"}, 0.5],
	[&"industrial", Layout.WAREHOUSE, ["Power House", "Control Works"], {&"warehouse": &"control_room"}, 0.2],
	[&"", Layout.CLINIC, ["City Hospital", "Medical Centre"], {&"lab": &"med_bay"}, 0.5],
]


static func level() -> Dictionary:
	return LEVELS[Kit.period]


## The name a district has in this period, such as "Saloon row".
static func label(district: StringName) -> String:
	if Kit.period == Kit.MODERN:
		return DISTRICTS[district]["label"]
	return String(Kit.STYLES["%s_%s" % [district, Kit.period]]["name"]).get_slice(",", 0)


static func kind_for(district: StringName, tall: bool, roll: float) -> StringName:
	var table: Dictionary = DISTRICTS[district].get("tall" if tall else "low", {})
	for kind: StringName in table:
		roll -= table[kind]
		if roll < 0.0:
			return kind
	return table.keys()[0] if not table.is_empty() else &""
