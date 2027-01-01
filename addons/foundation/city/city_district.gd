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
## shares. "scene" fills "plots" of the plots, and "yard" is what else people keep beside buildings.
const DISTRICTS := {
	&"commercial": {"label": "Commercial district", "zone": COMMERCIAL, "scene": &"market", "plots": 1, "yard": ["planter", "market_stall"]},
	&"administrative": {"label": "Administrative district", "zone": ADMINISTRATIVE, "scene": &"civic", "plots": 1, "yard": ["planter", "topiary", "bollard"]},
	&"residential": {"label": "Residential district", "zone": RESIDENTIAL, "scene": &"churchyard", "plots": 1, "yard": ["patio_set", "washing_line", "barbecue", "water_catcher"]},
	&"industrial": {"label": "Industrial district", "zone": INDUSTRIAL, "scene": &"works", "plots": 1, "yard": ["barrels", "crane", "tyre_stack"]},
	&"business": {"label": "Business district", "zone": COMMERCIAL, "floors": [3, 6], "scene": &"plaza", "plots": 1, "yard": ["planter", "bollard", "garden_tower"],
		"low": {Layout.OFFICE: 1.0}, "tall": {Layout.OFFICE: 0.95, Layout.CLINIC: 0.05}},
	&"historic": {"label": "Historic quarter", "zone": COMMERCIAL, "floors": [2, 3], "scene": &"old_square", "plots": 1, "yard": ["wagon", "well", "barrels", "topiary"]},
	&"shopping": {"label": "Shopping district", "zone": COMMERCIAL, "floors": [1, 2], "front": 40.0, "scene": &"market", "plots": 2, "yard": ["shopping_trolleys", "planter", "market_stall"],
		"low": {Layout.SHOP: 0.75, Layout.CAFE: 0.25}, "tall": {Layout.SHOP: 1.0}},
	&"entertainment": {"label": "Entertainment district", "zone": COMMERCIAL, "floors": [1, 3], "scene": &"strip", "plots": 1, "yard": ["pylon_sign", "holo_ad", "street_junk"],
		"low": {Layout.SHOP: 0.55, Layout.CAFE: 0.45}, "tall": {Layout.SHOP: 0.4, Layout.CAFE: 0.4, Layout.FLATS_OVER_SHOP: 0.2}},
	&"innercity": {"label": "Inner city", "zone": COMMERCIAL, "floors": [2, 4], "scene": &"ruins", "plots": 1, "yard": ["street_junk", "basketball_hoop", "tyre_stack", "shopping_trolleys"],
		"low": {Layout.APARTMENTS: 0.45, Layout.SHOP: 0.35, Layout.CAFE: 0.2}, "tall": {Layout.APARTMENTS: 0.6, Layout.FLATS_OVER_SHOP: 0.4}},
	&"rundown": {"label": "Run-down quarter", "zone": COMMERCIAL, "floors": [1, 3], "scene": &"ruins", "plots": 3, "yard": ["street_junk", "rubble", "wreck", "tyre_stack"],
		"low": {Layout.SHOP: 0.45, Layout.APARTMENTS: 0.35, Layout.OFFICE: 0.2}, "tall": {Layout.APARTMENTS: 0.5, Layout.FLATS_OVER_SHOP: 0.35, Layout.OFFICE: 0.15}},
	&"docks": {"label": "Docks", "zone": INDUSTRIAL, "scene": &"harbour", "plots": 3, "yard": ["fishing_gear", "mooring_post", "barrels", "boat", "crane"],
		"low": {Layout.WAREHOUSE: 0.85, Layout.CAFE: 0.15}, "tall": {Layout.WAREHOUSE: 1.0}},
	&"military": {"label": "Military base", "zone": INDUSTRIAL, "scene": &"base", "plots": 3, "yard": ["military_vehicle", "sandbags", "obstacle", "camo_net", "razor_wire"],
		"low": {Layout.WAREHOUSE: 0.4, Layout.OFFICE: 0.3, Layout.APARTMENTS: 0.3}, "tall": {Layout.OFFICE: 0.5, Layout.APARTMENTS: 0.5}},
	&"condo": {"label": "Condominiums", "zone": RESIDENTIAL, "floors": [3, 5], "cover": [0.34, 0.5], "front": 32.0, "scene": &"pool", "plots": 1, "yard": ["topiary", "patio_set", "garden_tower"],
		"low": {Layout.APARTMENTS: 1.0}, "tall": {Layout.APARTMENTS: 1.0}},
	&"projects": {"label": "Housing projects", "zone": RESIDENTIAL, "floors": [4, 5], "cover": [0.3, 0.42], "front": 34.0, "scene": &"ruins", "plots": 1, "yard": ["basketball_hoop", "washing_line", "street_junk"],
		"low": {Layout.APARTMENTS: 1.0}, "tall": {Layout.APARTMENTS: 1.0}},
	&"wealthy": {"label": "Mansion district", "zone": RESIDENTIAL, "floors": [2, 3], "cover": [0.24, 0.36], "front": 34.0, "scene": &"pool", "plots": 1, "yard": ["swimming_pool", "topiary", "topiary", "patio_set", "classic_vehicle"],
		"low": {Layout.HOUSE: 1.0}, "tall": {Layout.HOUSE: 0.7, Layout.APARTMENTS: 0.3}},
	&"gated": {"label": "Gated community", "zone": RESIDENTIAL, "front": 28.0, "floors": [1, 2], "cover": [0.25, 0.38], "scene": &"pool", "plots": 1, "yard": ["swimming_pool", "topiary", "patio_set", "basketball_hoop", "gatehouse"]},
	&"suburb": {"label": "Suburb", "zone": RESIDENTIAL, "front": 28.0, "floors": [1, 2], "scene": &"sports", "plots": 1, "yard": ["swimming_pool", "barbecue", "patio_set", "basketball_hoop", "washing_line", "topiary"]},
	&"seaside": {"label": "Seaside", "zone": RESIDENTIAL, "floors": [1, 2], "scene": &"beach", "plots": 4, "yard": ["boat", "beach_set", "patio_set", "fishing_gear"],
		"low": {Layout.HOUSE: 0.7, Layout.CAFE: 0.18, Layout.SHOP: 0.12}, "tall": {Layout.APARTMENTS: 1.0}},
	&"country": {"label": "Countryside", "zone": RESIDENTIAL, "floors": [1, 2], "cover": [0.16, 0.26], "front": 38.0, "scene": &"farm", "plots": 34, "yard": ["well", "hay", "wagon", "water_catcher", "farm_machine", "trough"]},
	&"trailer": {"label": "Trailer park", "zone": RESIDENTIAL, "floors": [1, 1], "scene": &"trailers", "plots": 14, "yard": ["barbecue", "washing_line", "street_junk", "patio_set", "swimming_pool"],
		"low": {Layout.HOUSE: 1.0}, "tall": {Layout.HOUSE: 1.0}},
	&"slum": {"label": "Shanty town", "zone": RESIDENTIAL, "floors": [1, 2], "cover": [0.4, 0.6], "scene": &"shanty", "plots": 45, "yard": ["street_junk", "water_catcher", "washing_line", "outhouse", "tyre_stack"],
		"low": {Layout.HOUSE: 0.8, Layout.SHOP: 0.2}, "tall": {Layout.APARTMENTS: 1.0}},
}

## Where each district lies. Beside the centre, in the industrial wedge, and in rings from there on out.
const BESIDE: Array[StringName] = [&"business", &"historic", &"shopping"]
const WORKING: Array[StringName] = [&"industrial", &"military", &"docks"]
const INNER: Array[StringName] = [&"entertainment", &"innercity", &"condo", &"rundown", &"projects", &"residential"]
const OUTER: Array[StringName] = [&"wealthy", &"suburb", &"gated", &"slum", &"seaside", &"trailer", &"country", &"residential"]

## Open ground with a purpose: "ground" is its texture, "water" a basin along the back, and "items" are
## [type, how many, free space around each], large ones first. Types after "afloat" go into the water.
const SCENES := {
	&"market": {"name": "Market place", "ground": "ground_paving", "items": [["noodle_stall", 1, 0.8], ["clock_tower_street_clock", 1, 0.6], ["banner_pole", 2, 0.4], ["service_vehicle", 1, 0.8], ["pylon_sign", 1, 0.5], ["market_stall", 7, 1.0], ["classic_vehicle", 1, 0.6], ["shopping_trolleys", 3, 0.4], ["planter", 4, 0.6], ["park_bench", 4, 0.6], ["litter_bin", 2, 0.4]]},
	&"plaza": {"name": "Company plaza", "ground": "ground_paving", "items": [["clock_tower", 1, 1.2], ["civic_steps", 1, 1.0], ["garden_tower", 2, 1.5], ["monument", 1, 1.0], ["fountain", 1, 1.0], ["pylon_sign", 1, 0.5], ["drone", 2, 0.5], ["street_tree_box", 5, 1.0], ["planter", 5, 0.8], ["park_bench", 5, 0.6], ["bollard", 6, 0.5]]},
	&"old_square": {"name": "Old square", "ground": "ground_cobble", "items": [["clock_tower", 1, 1.0], ["stocks", 1, 0.8], ["forge", 1, 0.8], ["banner_pole", 3, 0.4], ["monument", 1, 1.5], ["well", 1, 1.0], ["market_stall", 3, 1.0], ["wagon", 2, 0.8], ["classic_vehicle", 2, 0.8], ["megalith", 1, 1.0], ["topiary", 5, 0.8], ["park_bench", 4, 0.6], ["barrels", 2, 0.4]]},
	&"strip": {"name": "Funfair", "ground": "ground_asphalt", "items": [["noodle_stall", 2, 0.8], ["sign_stack", 3, 0.5], ["noir_stand", 2, 0.8], ["scoreboard", 1, 0.6], ["street_steam", 3, 0.4], ["pylon_sign", 3, 0.8], ["market_stall", 5, 1.0], ["classic_vehicle", 2, 0.8], ["holo_ad", 3, 0.8], ["beach_set", 1, 0.8], ["picnic_table", 3, 0.8], ["street_junk", 2, 0.4], ["litter_bin", 3, 0.4]]},
	&"works": {"name": "Storage yard", "ground": "ground_concrete", "edge": &"fence_mesh", "items": [["silo", 2, 0.8], ["station_canopy", 1, 1.0], ["fuel_pump", 2, 0.6], ["service_vehicle", 1, 0.8], ["crane", 1, 1.5], ["container", 4, 0.6], ["storage_tank", 2, 0.8], ["smokestack", 1, 1.0], ["pallets", 5, 0.4], ["barrels", 4, 0.4], ["tyre_stack", 2, 0.3]]},
	&"ruins": {"name": "Empty lot", "ground": "ground_gravel", "edge": &"fence_hoarding", "items": [["ruin", 2, 0.8], ["overgrowth", 5, 0.3], ["ruined_wall", 3, 0.8], ["wreck", 1, 0.6], ["rubble", 4, 0.4], ["basketball_hoop", 1, 1.0], ["fire_pit", 1, 0.8], ["scrap_barricade", 1, 0.5], ["tyre_stack", 3, 0.4], ["street_junk", 5, 0.4], ["shopping_trolleys", 2, 0.4]]},
	&"harbour": {"name": "Harbour", "ground": "ground_concrete", "water": 0.55, "items": [["plank_bridge", 1, 0.4], ["lighthouse", 1, 0.6], ["crane", 1, 0.8], ["container", 1, 0.4], ["fishing_gear", 3, 0.4], ["barrels", 3, 0.4], ["mooring_post", 5, 0.4]], "afloat": [["pier", 2, 0.4], ["boat", 5, 0.6]]},
	&"beach": {"name": "Beach", "ground": "ground_gravel", "water": 0.5, "items": [["lighthouse", 1, 0.6], ["beach_set", 5, 0.8], ["tree_palm", 3, 0.8], ["market_stall", 1, 0.6], ["boat", 1, 0.6], ["picnic_table", 1, 0.6]], "afloat": [["pier", 1, 0.4], ["boat", 3, 0.8]]},
	&"base": {"name": "Parade ground", "ground": "ground_concrete", "edge": &"fence_mesh", "items": [["floodlight", 2, 0.6], ["siege", 1, 0.8], ["banner_pole", 2, 0.4], ["landing_pad", 1, 0.6], ["barracks", 2, 1.2], ["watchtower", 1, 0.8], ["camo_net", 1, 0.6], ["military_vehicle", 3, 0.8], ["gun_emplacement", 2, 0.8], ["flagpole", 1, 0.6], ["sandbags", 3, 0.5], ["obstacle", 4, 0.4], ["razor_wire", 3, 0.3]]},
	&"pool": {"name": "Pool club", "ground": "ground_grass", "edge": &"hedge", "items": [["garden_deck", 2, 0.4], ["privacy_fence", 4, 0.2], ["swimming_pool", 2, 1.2], ["patio_set", 3, 0.8], ["beach_set", 2, 0.6], ["barbecue", 1, 0.6], ["basketball_hoop", 1, 1.0], ["garden_tower", 1, 1.0], ["classic_vehicle", 1, 0.6], ["topiary", 6, 0.6], ["flower_bed", 3, 0.4]]},
	&"farm": {"name": "Farm", "ground": "ground_soil", "edge": &"fence_rail", "items": [["silo", 2, 0.8], ["home", 1, 1.0], ["barn", 1, 1.0], ["windmill", 1, 1.0], ["farm_machine", 2, 0.8], ["wagon", 1, 0.6], ["well", 1, 0.6], ["crops", 9, 0.25], ["scarecrow", 1, 0.5], ["hay", 3, 0.4], ["trough", 2, 0.4], ["log_pile", 1, 0.4], ["hitching_rail", 1, 0.5], ["hut", 1, 0.5], ["outhouse", 1, 0.4]]},
	&"trailers": {"name": "Trailer park", "ground": "ground_gravel", "items": [["mobile_home", 6, 1.6], ["car", 2, 0.6], ["swimming_pool", 1, 0.6], ["patio_set", 3, 0.5], ["washing_line", 2, 0.4], ["barbecue", 2, 0.5], ["tree", 2, 1.0], ["basketball_hoop", 1, 0.6], ["street_junk", 2, 0.4], ["house_mailbox", 2, 0.4]]},
	&"shanty": {"name": "Shacks", "ground": "ground_soil", "items": [["home", 1, 0.8], ["overgrowth", 2, 0.3], ["shack", 5, 0.9], ["hut", 1, 0.6], ["water_catcher", 1, 0.4], ["washing_line", 2, 0.4], ["fire_pit", 1, 0.7], ["outhouse", 1, 0.4], ["tyre_stack", 1, 0.3], ["rubble", 1, 0.3], ["street_junk", 3, 0.3], ["barrels", 1, 0.3]]},
	# One per tile of the periods they belong to.
	&"main_street": {"name": "Wagon yard", "ground": "ground_soil", "items": [["forge", 1, 0.8], ["stocks", 1, 0.8], ["home", 1, 0.8], ["windmill", 1, 1.0], ["shack", 1, 1.0], ["gatehouse", 1, 0.8], ["wagon", 4, 0.8], ["hitching_rail", 3, 0.8], ["trough", 2, 0.5], ["well", 1, 0.8], ["megalith", 1, 0.5], ["outhouse", 1, 0.5], ["bone_pile", 1, 0.5], ["barrels", 3, 0.4], ["hay", 3, 0.4]]},
	&"village": {"name": "Camp", "ground": "ground_soil", "items": [["home", 7, 0.9], ["forge", 1, 0.8], ["banner_pole", 3, 0.5], ["overgrowth", 3, 0.4], ["stands", 1, 0.8], ["goalposts", 1, 0.8], ["hut", 5, 1.0], ["megalith", 2, 1.0], ["gatehouse", 1, 0.8], ["swimming_pool", 1, 0.8], ["camo_net", 1, 0.6], ["fire_pit", 2, 1.0], ["totem", 2, 0.8], ["well", 1, 0.6], ["boat", 1, 0.5], ["wagon", 1, 0.5], ["washing_line", 1, 0.4], ["bone_pile", 2, 0.4], ["crops", 3, 0.3]]},
	# Homes that stand as models, on the plots of houses. LEVELS says how many ("camps").
	&"camp": {"name": "Homestead", "ground": "ground_soil", "items": [["home", 2, 0.9], ["fire_pit", 1, 0.9], ["hut", 1, 0.6], ["drying_rack", 1, 0.5], ["log_pile", 1, 0.4], ["bone_pile", 1, 0.4], ["hay", 1, 0.4], ["vessels", 2, 0.3], ["tree", 1, 1.0], ["overgrowth", 2, 0.3]]},
	&"wastes": {"name": "Wreckage", "ground": "ground_gravel", "items": [["ruin", 4, 0.7], ["home", 2, 0.8], ["overgrowth", 7, 0.3], ["siege", 1, 0.8], ["stocks", 1, 0.6], ["banner_pole", 2, 0.4], ["service_vehicle", 1, 0.8], ["watchtower", 1, 0.8], ["shack", 2, 0.8], ["hut", 1, 0.6], ["scrap_barricade", 3, 0.6], ["wreck", 2, 0.8], ["ruined_wall", 2, 0.6], ["rubble", 2, 0.4], ["bone_pile", 1, 0.4], ["water_catcher", 1, 0.4], ["fire_pit", 1, 0.8], ["tyre_stack", 2, 0.3], ["totem", 1, 0.4]]},
	# Places of Services.NEEDS; the first of their pieces are set out by city_grounds.gd.
	&"forecourt": {"name": "Gas station", "ground": "ground_concrete", "items": [["pylon_sign", 1, 0.4], ["guard_booth", 1, 0.6], ["car", 2, 0.6], ["vending_machine", 1, 0.3], ["phone_booth", 1, 0.4], ["tyre_stack", 1, 0.3], ["litter_bin", 2, 0.4]]},
	&"stable": {"name": "Stables", "ground": "ground_soil", "edge": &"fence_rail", "items": [["barn", 1, 0.8], ["wagon", 2, 0.8], ["hitching_rail", 3, 0.6], ["trough", 2, 0.4], ["hay", 4, 0.4], ["well", 1, 0.6], ["barrels", 1, 0.3]]},
	&"cemetery": {"name": "Cemetery", "ground": "ground_grass", "edge": &"fence_iron", "items": [["crypt", 1, 0.6], ["tree", 3, 0.8], ["park_bench", 2, 0.4]]},
	&"stadium": {"name": "Stadium", "ground": "ground_grass", "items": []},
	&"civic": {"name": "Civic square", "ground": "ground_paving", "items": [["civic_steps", 1, 1.0], ["clock_tower", 1, 1.0], ["monument", 1, 1.0], ["hospital_canopy", 1, 0.8], ["service_vehicle", 3, 0.8], ["flagpole", 2, 0.6], ["street_tree_box", 4, 1.0], ["park_bench", 4, 0.6]]},
	&"churchyard": {"name": "Churchyard", "ground": "ground_grass", "edge": &"fence_iron", "items": [["crypt", 1, 0.8], ["cemetery_gate", 1, 0.8], ["grave", 16, 0.4], ["tree", 3, 1.0], ["overgrowth", 2, 0.4], ["park_bench", 2, 0.6]]},
	&"sports": {"name": "Sports ground", "ground": "ground_grass", "edge": &"fence_chain", "items": [["stands", 2, 0.6], ["scoreboard", 1, 0.6], ["goalposts", 2, 1.0], ["floodlight", 3, 0.5], ["park_bench", 2, 0.6]]},
	&"castle": {"name": "Castle yard", "ground": "ground_cobble", "items": [["home", 2, 0.9], ["gatehouse", 1, 0.8], ["siege", 3, 0.8], ["forge", 1, 0.8], ["stocks", 2, 0.8], ["noodle_stall", 2, 0.6], ["watchtower", 1, 0.8], ["well", 1, 0.8], ["wagon", 2, 0.8], ["banner_pole", 5, 0.4], ["ruin", 1, 0.8], ["barrels", 3, 0.3], ["hay", 3, 0.3]]},
	&"back_street": {"name": "Back street", "ground": "ground_asphalt", "items": [["station_canopy", 1, 0.8], ["fuel_pump", 2, 0.6], ["noir_stand", 3, 0.8], ["service_vehicle", 2, 0.8], ["classic_vehicle", 2, 0.8], ["sign_stack", 2, 0.5], ["street_steam", 5, 0.4], ["phone_booth", 1, 0.4], ["pallets", 3, 0.3], ["barrels", 2, 0.3], ["litter_bin", 2, 0.3]]},
	&"skyport": {"name": "Landing pad", "ground": "ground_concrete", "items": [["home", 1, 1.0], ["noodle_stall", 2, 0.8], ["sign_stack", 4, 0.5], ["street_steam", 3, 0.4], ["service_vehicle", 1, 0.8], ["landing_pad", 1, 0.8], ["pod_home", 2, 1.0], ["transit_pod", 1, 1.0], ["energy_tower", 2, 1.0], ["garden_tower", 1, 1.0], ["hut", 1, 0.6], ["hover_car", 2, 0.8], ["holo_ad", 2, 0.6], ["drone", 3, 0.5], ["megalith", 1, 0.5]]},
}

## "age" is the age of modern buildings that those of the period resemble most, which decides on chimneys,
## solar panels and so on. "rise" is the most floors a building has with the closed ones on top. "motor" periods have cars, parking and road markings, "wires" have
## utility poles. "streets" are widths other than Region.WIDTHS, and "kerbs" whether roads lie a step below the pavements. "rooms" turns rooms of the floor plans into others.
const LEVELS := {
	Kit.MODERN: {"label": "Modern", "floors": 9, "rise": 36, "motor": true, "wires": true, "yard": []},
	&"western": {"streets": {&"avenue": Vector2(6.6, 2.4), &"street": Vector2(4.2, 2.2), &"lane": Vector2(2.6, 2.0)}, "label": "Old West", "age": &"old", "floors": 3, "rise": 7, "motor": false, "wires": true, "road": "ground_soil", "walk": "ground_gravel", "scene": &"main_street", "plaster": "ecd3a8",
		"yard": ["hitching_rail", "trough", "wagon", "barrels"], "rooms": {&"living": &"parlour", &"studio": &"homestead", &"living_kitchen": &"homestead", &"laundry": &"tack_room", &"arcade": &"saloon", &"control_room": &"tack_room"}},
	&"primitive": {"kerbs": false, "streets": {&"avenue": Vector2(2.4, 1.0), &"street": Vector2(1.8, 0.8), &"lane": Vector2(1.4, 0.6)}, "label": "Stone Age", "age": &"old", "floors": 2, "motor": false, "wires": false, "road": "ground_soil", "walk": "ground_gravel", "scene": &"village", "scenes": 5, "camps": 0.6, "plaster": "c2a585", "floor": "ground_soil",
		"yard": ["fire_pit", "bone_pile", "hut", "totem"], "rooms": {&"living": &"cave", &"studio": &"cave", &"living_kitchen": &"homestead", &"bedroom": &"den", &"small_bedroom": &"den", &"meeting": &"great_hall", &"lobby": &"great_hall", &"dining": &"great_hall", &"casino": &"great_hall", &"arcade": &"great_hall", &"control_room": &"great_hall", &"gym": &"great_hall", &"bank": &"great_hall", &"laboratory": &"den", &"med_bay": &"den", &"bunk_room": &"den"}},
	&"tribal": {"kerbs": false, "streets": {&"avenue": Vector2(2.4, 1.0), &"street": Vector2(1.8, 0.8), &"lane": Vector2(1.4, 0.6)}, "label": "Tribal", "age": &"old", "floors": 2, "motor": false, "wires": false, "road": "ground_soil", "walk": "ground_gravel", "scene": &"village", "scenes": 5, "camps": 0.75, "plaster": "e6b98c", "floor": "ground_soil",
		"yard": ["fire_pit", "totem", "hut", "fishing_gear"], "rooms": {&"living": &"great_hall", &"studio": &"homestead", &"living_kitchen": &"cave", &"small_bedroom": &"den", &"meeting": &"great_hall", &"casino": &"great_hall", &"arcade": &"great_hall", &"control_room": &"great_hall", &"gym": &"great_hall", &"bank": &"great_hall", &"laboratory": &"den", &"med_bay": &"den", &"bunk_room": &"den"}},
	&"wasteland": {"label": "Wasteland", "age": &"mid", "floors": 5, "rise": 26, "motor": true, "wires": true, "scene": &"wastes", "scenes": 3, "plaster": "b5a48f", "floor": "ground_concrete",
		"yard": ["overgrowth", "overgrowth", "scrap_barricade", "tyre_stack", "wreck", "rubble", "street_junk"], "rooms": {&"studio": &"shelter", &"laundry": &"still", &"storage": &"still", &"guest_room": &"den"}},
	&"future": {"label": "Cyberpunk", "age": &"new", "floors": 9, "rise": 44, "motor": true, "wires": true, "scene": &"skyport", "scenes": 2, "plaster": "9babb2", "floor": "ground_concrete",
		"yard": ["drone", "holo_ad", "energy_tower", "garden_tower", "transit_pod"], "rooms": {&"studio": &"habitat", &"small_bedroom": &"pod_room", &"study": &"holo_room", &"laundry": &"core_room"}},
	&"noir": {"label": "Noir", "age": &"old", "floors": 9, "rise": 30, "motor": true, "wires": true, "scene": &"back_street", "scenes": 2, "plaster": "ffffff",
		"yard": ["street_steam", "noir_stand", "street_junk", "barrels"], "rooms": {&"living": &"parlour", &"arcade": &"saloon", &"control_room": &"tack_room"}},
	&"medieval": {"kerbs": false, "streets": {&"avenue": Vector2(3.4, 1.4), &"street": Vector2(2.4, 1.0), &"lane": Vector2(1.7, 0.8)}, "label": "Medieval", "age": &"old", "floors": 3, "rise": 5, "motor": false, "wires": false, "road": "ground_cobble", "walk": "ground_paving", "scene": &"castle", "scenes": 2, "camps": 0.25, "plaster": "ffffff",
		"yard": ["barrels", "hay", "wagon", "banner_pole", "log_pile"], "rooms": {&"living": &"great_hall", &"studio": &"homestead", &"living_kitchen": &"homestead", &"small_bedroom": &"den", &"meeting": &"great_hall", &"lobby": &"great_hall", &"dining": &"great_hall", &"casino": &"saloon", &"arcade": &"saloon", &"control_room": &"great_hall", &"gym": &"great_hall", &"bank": &"great_hall", &"laboratory": &"den", &"med_bay": &"den", &"bunk_room": &"den"}},
}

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
