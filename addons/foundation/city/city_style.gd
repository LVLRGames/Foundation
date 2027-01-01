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
const Rows = preload("res://addons/foundation/city/city_rows.gd")
const Brands = preload("res://addons/foundation/city/city_brands.gd")
const Plans = preload("res://addons/foundation/city/city_plans.gd")

## Eras of the kit, and the first year after each.
const OLD := &"old"
const MID := &"mid"
const NEW := &"new"
const ERAS := [[OLD, 1940], [MID, 1980], [NEW, 9999]]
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
## How many of a district's five kinds of house stand in one neighbourhood.
const LOOKS := 3
## Periods in which offices have metal letters on the wall in place of a board.
const LETTERED: Array[StringName] = [Kit.MODERN, &"noir", &"future"]
## The dark name board of the false fronts, which is 3.4 m long.
const FALSE_FRONT := Color("4a3728")
## Middle of the name board of each mall front.
const MALL_SIGNS := {"mall_front_arcade_front": 4.3, "mall_front_glass_mall": 3.3, "mall_front_strip_mall": 4.3, "mall_front_market_hall": 3.7}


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
	## What kind of place it is, when that has a floor plan of its own in city_plans.gd.
	var venue := &""
	## Key of the kit's style, "<district>_<era>", and which of its looks this is.
	var style := ""
	var letter := "a"
	## Proper name, or empty for ordinary homes.
	var title := ""
	## Logo and lettering of whoever runs the place, see Brands. Empty for ordinary homes.
	var brand: Dictionary = {}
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
	## Closed floors above the walkable ones, see Shapes.stages(). A building with a `family` is made of the
	## tower pieces of that name from the pavement up; any other goes on in its own walls and windows.
	var stages: Array[Dictionary] = []
	var family := ""
	## Number of this building, for choosing one make of a piece and keeping to it.
	var pick := 0
	## Height of the ground floor.
	var base := 0.0
	## Outer walls of the closed floors, like Planner.walls() with "low" and "high" and the number of "floors".
	var upper: Array[Dictionary] = []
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
		return var_to_str([district, zone, year, style, inside, rooms, title, brand, wall, wall_color, roof, parts, boxes, labels])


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
const TALL_ROOMS: Array[StringName] = [&"theatre", &"cinema", &"warehouse", &"engine_hall"]

## Gives every building its age, materials and name.
static func assign(result: Gen.AreaResult, city: RefCounted) -> void:
	var region: Region = result.get_meta(&"region") if result.has_meta(&"region") else null
	var tile := Region.tile_at(result.rect.get_center())
	Services.move_in(city.buildings, region.needs(tile) if region != null else [])
	var used: Dictionary = {}
	# Every tile takes its names from a share of its own, so that no two businesses of a city have the same.
	var tiles: Array = region.city_tiles() if region != null else [tile]
	var number := maxi(0, tiles.find(tile))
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
		look.district = need.get("look", &"shopping" if item.building.has_meta(&"shop") else district_for(result, item))
		look.zone = District.DISTRICTS[look.district]["zone"]
		look.year = 1880 if item.building.has_meta(&"cathedral") else region.year_for(tile, item.building.stable_id) if region != null else rng.randi_range(1895, 2024)
		var level := District.level()
		if item.building.has_meta(&"plan"):
			# Built all at once, by one builder.
			look.year = region.year_for(tile, &"suburb")
			rng = RandomNumberGenerator.new()
			# The shape repeats, the paint does not.
			rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_paint:%d" % posmod(hash("paint " + item.building.stable_id), PAINTS)))
		elif item.building.has_meta(&"row"):
			look.year = region.year_for(tile, item.building.get_meta(&"row"))
			rng = RandomNumberGenerator.new()
			rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_row:%s" % item.building.get_meta(&"row")))
		look.era = level.get("age", era_for(look.year))
		look.style = "%s_%s" % [look.district, look.era if Kit.period == Kit.MODERN else Kit.period]
		var style: Dictionary = Kit.STYLES[look.style]
		# Every neighbourhood builds in a few of them.
		var makes: Array = style["looks"].keys()
		look.letter = makes[(posmod(hash("%s %s" % [look.district, Vector2i(tile) / 2]), makes.size()) + rng.randi_range(0, mini(LOOKS, makes.size()) - 1)) % makes.size()]
		if item.need == &"castle":
			# Of the same stone as its walls.
			look.letter = "b" if region.castle["make"].begins_with("sandstone") else "c"
		look.inside = style["inside"]
		look.rooms = level.get("rooms", {}).duplicate()
		var chosen: Dictionary = style["looks"][look.letter]
		look.wall = chosen["walls"][rng.randi_range(0, chosen["walls"].size() - 1) if item.need != &"castle" else 0]
		look.cladding = chosen["cladding"]
		if look.wall in Kit.LEAFY:
			# Ivy climbs up the foot and the gable of a house; it does not hold up the floors.
			look.wall = chosen["cladding"]
			look.cladding = chosen["walls"][0]
		if Kit.period != &"future" and look.district != &"entertainment":
			# Purple gables and cyan walls are for places that want to be seen.
			if _loud(look.wall):
				look.wall = chosen["walls"].filter(func(wall: String) -> bool: return not _loud(wall)).reduce(func(_last: String, wall: String) -> String: return wall, look.cladding)
			if _loud(look.cladding):
				look.cladding = look.wall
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
			if look.era == NEW and rng.randf() < 0.35 or look.district in [&"slum", &"trailer"] and rng.randf() < 0.6:
				look.roof = &"shed"
			look.rise = {OLD: rng.randf_range(0.8, 1.0), MID: rng.randf_range(0.45, 0.7), NEW: rng.randf_range(0.6, 0.8)}[look.era]
		look.pick = hash(String(item.building.get_meta(&"row", item.building.stable_id)))
		var sign_pick := hash(String(item.building.stable_id))
		if item.building.has_meta(&"row"):
			# One design, but everyone runs a business of their own.
			rng = _rng(result, item, "look")
		if item.building.has_meta(&"church"):
			look.roof = &"gable"
			look.rise = 1.0
			look.windows = [Kit.one_of(&"church_window_lancet", 0, look.era)]
			look.rooms[&"shop"] = &"nave"
			look.brand = Brands.church(number, tiles.size(), used, sign_pick)
			if item.building.has_meta(&"cathedral"):
				var kinds := ["inner_ashlar", "inner_block"] if Kit.period != &"western" else ["cladding_"]
				_match_tower(look, Kit.one_of(&"cathedral_front", 0, look.era), kinds)
				look.wall_color = Color.WHITE
				look.windows = [Kit.one_of(&"cathedral_window", item.building.world_bounds.position.x, look.era)]
				look.brand["name"] = "Cathedral of " + ["St Mary", "St Peter", "the Holy Trinity", "All Saints"][rng.randi_range(0, 3)]
			look.title = look.brand["name"]
			continue
		if not need.is_empty():
			look.rooms.merge(need["rooms"], true)
			look.venue = item.need if Plans.VENUES.has(item.need) else &""
			look.brand = Brands.serving(item.need, Services.title(item.need), number, tiles.size(), used, sign_pick)
			if item.need == &"fuel" and District.level()["motor"]:
				look.brand = Brands.station(station(item), sign_pick)
			look.title = look.brand["name"]
			continue
		var venue := _venue(look, item, rng, used)
		for room: StringName in venue:
			look.rooms[room] = level.get("rooms", {}).get(venue[room], venue[room])
			if Plans.VENUES.has(venue[room]) and look.rooms[room] == venue[room] and (not Plans.VENUES[venue[room]].has("foyer") or Kit.GROUPS.has(&"ticket_counter")):
				look.venue = venue[room]
		if item.kind == &"" or home or item.kind == Layout.APARTMENTS:
			continue
		if look.zone == Region.ADMINISTRATIVE and item.kind == Layout.OFFICE and Kit.period in [Kit.MODERN, &"noir"]:
			look.brand = Brands.civic(number, tiles.size(), used, sign_pick)
		if look.brand.is_empty() and not venue.is_empty():
			look.brand = Brands.found(item.kind, venue.values()[0], item.building.footprint_area, number, tiles.size(), used, sign_pick)
		if look.brand.is_empty():
			look.brand = Brands.found(item.kind, &"", item.building.footprint_area * (0.5 if item.kind == Layout.FLATS_OVER_SHOP else 1.0), number, tiles.size(), used, sign_pick)
			var main: StringName = &"cafe" if item.kind == Layout.CAFE else &"shop"
			if not StringName(look.brand["room"]).is_empty() and not look.rooms.has(main):
				look.rooms[main] = look.brand["room"]
		look.title = look.brand["name"]
	# The records of a single area are saved as they are, those of a streamed tile are its own.
	for item in (order if region != null else []):
		var building: FoundationBuildingRecord = item.building
		if item.enterable and building.floor_count == 1 and building.footprint_area > HALL_AREA and item.kind in [Layout.SHOP, Layout.CAFE, Layout.WAREHOUSE] and not building.has_meta(&"church"):
			building.floor_height = TALL_HALL if item.look.rooms.get(item.kind, item.kind) in TALL_ROOMS else HALL_HEIGHT
			building.refresh_massing()
		if not building.has_meta(&"church") and not building.has_meta(&"farm") and item.look.roof == &"flat":
			_raise(item, region.density(tile), _rng(result, item, "tower"))
			if District.level().get("crooked", false) and item.look.stages.is_empty() and item.need != &"town_hall" and (building.footprint.size() == 4 or building.has_meta(&"wings")):
				# Straw and shingles only keep the rain out on a slope.
				item.look.roof = &"gable" if item.look.pick % 3 > 0 else &"hip"
				item.look.rise = 0.9


## What stands on the walkable floors: the rest of a tower, a few more floors of the same house, or a storey over
## part of it.
static func _raise(item: RefCounted, density: float, rng: RandomNumberGenerator) -> void:
	var look: Look = item.look
	var building: FoundationBuildingRecord = item.building
	var limit: int = District.level().get("rise", 0)
	if limit == 0 or (item.floor == null and building.floor_count > 1):
		return
	var between := func(a: Vector2, b: Vector2) -> PackedFloat32Array: return joints(item, a, b)
	var more := Shapes.closed_floors(building, look.district, density, limit, rng) if item.need.is_empty() else 0
	if more > 0:
		var families := _families(look, building.floor_count + more)
		if not families.is_empty() and not building.has_meta(&"party") and _fits_bays(item) and (building.floor_count + more > 11 or rng.randf() < 0.5):
			look.family = families[rng.randi_range(0, families.size() - 1)]
			_match_tower(look, Kit.member(look.family, "tower_wall"))
			look.pieces["door"] = Kit.one_of(&"double_door", look.pick, look.era)
			_widen_door(item)
			var forms: Array = Shapes.FORMS[0] if more < 5 else Shapes.FORMS[rng.randi_range(0, Shapes.FORMS.size() - 1)]
			look.stages = Shapes.stages(building, more, forms, between, rng)
		if look.stages.is_empty():
			look.family = ""
			# The house itself goes on upwards, as high as houses with walls of their own go.
			more = clampi(more, 1, maxi(1, 12 - building.floor_count))
			look.stages = Shapes.stages(building, more, Shapes.FORMS[[0, 0, 1, 2][rng.randi_range(0, 3)]] if more > 2 else Shapes.FORMS[0], between, rng)
	elif rng.randf() < (0.55 if building.floor_count > 2 else 0.4) and building.footprint_area > 110.0:
		# Half of the house is a storey higher, or a smaller one stands back from the edge of the roof.
		look.stages = Shapes.stages(building, 1, [[1.0, "in" if building.floor_count > 2 and rng.randf() < 0.5 else "cut"]], between, rng)
	if look.family.is_empty() and look.era == OLD and Kit.GROUPS.has(&"mansard") and building.floor_count > 2 and item.kind != Layout.WAREHOUSE and rng.randf() < 0.35:
		var under: PackedVector2Array = look.stages[-1]["outline"] if not look.stages.is_empty() else building.footprint
		var low: float = look.stages[-1]["to"] if not look.stages.is_empty() else building.height
		if under.size() == 4 and range(4).all(func(index: int) -> bool: return absf((under[index] - under[index - 1]).normalized().dot((under[(index + 1) % 4] - under[index]).normalized())) < 0.05):
			look.stages.append({"outline": under, "from": low, "to": low + KIT_STOREY, "floors": 1, "mansard": true})


## Families of tower pieces that suit the age and height of a building.
static func _families(look: Look, floors: int) -> Array[String]:
	var fitting: Array[String] = []
	for family: String in Kit.FAMILIES:
		var parts: Dictionary = Kit.FAMILIES[family]
		if not parts.has("tower_wall") or not parts.has("tower_entrance") or not String(look.era) in Kit.PIECES[parts["tower_wall"][0]].get("ages", [String(look.era)]):
			continue
		if family.begins_with("midrise") != (floors <= 12) and not (floors in range(9, 13)):
			continue
		if (family.begins_with("balcony") and not look.zone == Region.RESIDENTIAL and floors % 3 > 0) or (look.zone == Region.RESIDENTIAL and family.contains("curtain")):
			continue
		fitting.append(family)
	return fitting


const BAYS := 4.0
## Widths the bay with the entrance of a tower may have.
const ENTRANCE_BAYS: Array[float] = [4.0, 3.7, 4.3, 3.4, 4.6]

## Places along a tower wall from a to b where its bays meet, as distances from a. Walls that stand on a wall of
## the ground floor keep to its bays, and those keep clear of the entrance.
static func joints(item: RefCounted, a: Vector2, b: Vector2) -> PackedFloat32Array:
	var footprint: PackedVector2Array = item.building.footprint
	var length := a.distance_to(b)
	var along := (b - a) / length
	for index in footprint.size():
		var from := footprint[index]
		var to := footprint[(index + 1) % footprint.size()]
		if Geometry2D.get_closest_point_to_segment(a, from, to).distance_to(a) > 0.05 or Geometry2D.get_closest_point_to_segment(b, from, to).distance_to(b) > 0.05:
			continue
		var list := PackedFloat32Array([0.0, length])
		for at in _wall_joints(item, from, to):
			var here := (from + (to - from).normalized() * at - a).dot(along)
			if here > 0.9 and here < length - 0.9:
				list.append(here)
		list.sort()
		return list
	return _even(0.0, length)


static func _wall_joints(item: RefCounted, a: Vector2, b: Vector2) -> PackedFloat32Array:
	var length := a.distance_to(b)
	var wide := _entrance_bay(item, a, b)
	if wide <= 0.0:
		return _even(0.0, length)
	var middle: float = ((item.door_start + item.door_end) * 0.5 - a).dot((b - a) / length)
	return _even(0.0, middle - wide * 0.5) + _even(middle + wide * 0.5, length)


static func _even(from: float, to: float) -> PackedFloat32Array:
	var list := PackedFloat32Array([from])
	# What is narrower than a corner piece needs no bay.
	var count := roundi((to - from) / BAYS) if to - from > 0.9 else 0
	for index in range(1, count + 1):
		list.append(lerpf(from, to, float(index) / float(count)))
	if count == 0 and to > from:
		list.append(to)
	return list


## Width of the bay with the front door on the wall from a to b: 0 without the door, -1 when none fits.
static func _entrance_bay(item: RefCounted, a: Vector2, b: Vector2) -> float:
	if not item.enterable or not item.door_start.is_finite():
		return 0.0
	var middle: Vector2 = (item.door_start + item.door_end) * 0.5
	if Geometry2D.get_closest_point_to_segment(middle, a, b).distance_to(middle) > 0.05:
		return 0.0
	var at := middle.distance_to(a)
	var rest := middle.distance_to(b)
	for wide in ENTRANCE_BAYS:
		if [at - wide * 0.5, rest - wide * 0.5].all(func(run: float) -> bool: return (run >= 0.0 and run < 0.75) or run > 2.6):
			return wide
	return -1.0


static func _fits_bays(item: RefCounted) -> bool:
	var footprint: PackedVector2Array = item.building.footprint
	if not item.enterable or Shapes._narrowest(footprint) < 9.0:
		return false
	for index in footprint.size():
		var length := footprint[index].distance_to(footprint[(index + 1) % footprint.size()])
		if _entrance_bay(item, footprint[index], footprint[(index + 1) % footprint.size()]) < 0.0 or length < 1.6:
			return false
	return true


## The front door of a tower fills the opening in its entrance piece.
static func _widen_door(item: RefCounted) -> void:
	var footprint: PackedVector2Array = item.building.footprint
	for index in footprint.size():
		var wide := _entrance_bay(item, footprint[index], footprint[(index + 1) % footprint.size()])
		if wide > 0.0:
			var middle: Vector2 = (item.door_start + item.door_end) * 0.5
			var half: Vector2 = (item.door_end - item.door_start).normalized() * TOWER_DOOR * wide / BAYS * 0.5
			for portal: FoundationInteriorPortal in item.floor.portals:
				if portal.portal_kind == FoundationInteriorPortal.KIND_EXTERIOR:
					portal.start = middle - half
					portal.end = middle + half
			item.door_start = middle - half
			item.door_end = middle + half
			return


## Width of the doorway in an entrance piece.
const TOWER_DOOR := 2.06

## Clads one floor of a tower that people can walk through: every bay is a front with its own glass.
static func clad(item: RefCounted, wall: Dictionary, level: int, taken: Array[Vector2]) -> void:
	var look: Look = item.look
	var at := joints(item, wall["a"], wall["b"])
	for index in at.size() - 1:
		var wide := at[index + 1] - at[index]
		if wide < 0.9:
			continue
		var asset := _bay_piece(look, level, wall["door"].has_area() and absf(wall["door"].get_center().x - (at[index] + wide * 0.5)) < 0.1, false, index)
		item.fronts.append({"wall": wall["index"], "asset": asset, "x": at[index] + wide * 0.5, "scale": wide / BAYS, "level": level, "y": KIT_STOREY * level, "shut": {level: taken}})


## The piece for one bay of a tower at some floor. A ruin has several kinds of wall, the open ones only where nobody can fall out.
static func _bay_piece(look: Look, level: int, entrance: bool, closed: bool, place: int) -> StringName:
	if level == 0:
		return Kit.member(look.family, "tower_entrance" if entrance else "tower_base", look.pick, look.era)
	var ruined := look.family.ends_with("_ruin")
	var pick := look.pick
	if ruined:
		var roll := posmod(hash(Vector3i(look.pick, level, place)), 10)
		pick = 2 if roll < 2 else 1 if closed and roll < 2 + mini(5, level / 3) else 0
	return Kit.member(look.family, "tower_wall", pick, look.era)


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


## What the rooms of a venue become, see District.VENUES, or nothing for an ordinary building of its kind.
static func _venue(look: Look, item: RefCounted, rng: RandomNumberGenerator, used: Dictionary) -> Dictionary:
	# Width and depth as seen from the front door.
	var size := Vector2.ZERO
	if item.door_start.is_finite():
		size = FoundationBlockRecord._bounds_for_boundary(Transform2D((item.door_end - item.door_start).angle(), Vector2.ZERO).affine_inverse() * (item.building.footprint as PackedVector2Array)).size
	for entry: Array in District.VENUES:
		if not (entry[0] == look.district or entry[0] == &"") or entry[1] != item.kind or rng.randf() >= entry[3]:
			continue
		var place: StringName = entry[2].values()[0]
		if (place in Plans.VENUES or item.kind in [Layout.SHOP, Layout.CAFE]) and not Brands.knows(place):
			continue
		if not Plans.suits(place, item.building.footprint_area):
			continue
		# A floor plan of its own needs its back rooms: no building with a corner cut off.
		if place in Plans.VENUES and item.building.footprint_area < 0.88 * size.x * size.y:
			continue
		if Plans.VENUES.get(place, {}).has("foyer") and (item.building.floor_count > 1 or size.x < Plans.HALL.x or size.y < Plans.HALL.y):
			continue
		if Plans.VENUES.has(place):
			# Two cinemas are enough for one part of town.
			if used.get(place, 0) >= 2:
				continue
			used[place] = used.get(place, 0) + 1
		return entry[2]
	return {}


## Fixes trim, doors, signs, balconies, roof equipment and so on to a building whose windows are final.
static func dress(result: Gen.AreaResult, item: RefCounted, walls: Array[Dictionary]) -> void:
	var look: Look = item.look
	if look.dressed:
		return
	look.dressed = true
	look.base = item.base()
	var rng := _rng(result, item, "dress")
	var base: float = item.floor.elevation if item.floor != null else item.building.base_elevation
	var storey: float = item.building.floor_height
	if item.building.has_meta(&"church"):
		_dress_church(item, look, walls, base)
		return
	if not look.family.is_empty():
		for wall in walls:
			wall["base"] = base
			wall["doors"] = []
			if wall["door"].has_area():
				_dress_lobby(item, look, wall)
		for front: Dictionary in item.fronts:
			var wall: Dictionary = walls.filter(func(each: Dictionary) -> bool: return each["index"] == front["wall"])[0]
			var at: Vector2 = wall["a"] + wall["along"] * front["x"]
			# A little shallower, so that its back does not lie in the face of the wall inside.
			_put(look, Kit.unglazed(front["asset"]), Transform3D(Basis(Vector3.UP, atan2(wall["out"].x, wall["out"].y)), Vector3(at.x, base + front["y"], at.y)), Vector3(front["scale"], 1.0, 0.96))
		_dress_tower(item, look, base)
		_dress_roof(item, look, base, rng)
		return
	for wall in walls:
		wall["party"] = Rows.shared(item.building, (wall["a"] + wall["b"]) * 0.5)
		wall["base"] = base
		wall["doors"] = wall["gates"].map(func(gate: Rect2) -> Vector2: return Vector2(gate.position.x - 0.35, gate.end.x + 0.35))
		for gate: Dictionary in item.gates:
			if gate["wall"] == wall["index"] and gate.has("dock"):
				_hang(look, gate["dock"], wall, gate["x"], -gate["sunk"])
			if gate["wall"] == wall["index"] and (gate.has("exit") or gate.get("service", false)) and gate["x"] > 1.2:
				# A lamp for whoever takes out the rubbish or unloads a van.
				var beside: float = gate["x"] - (0.85 if gate.has("exit") else 1.95)
				if beside > 0.2 and not _blocked(wall, beside, 0.15, 1.7, 2.3):
					_hang(look, &"wall_fitting_lamp", wall, beside, 1.9)
			if gate["wall"] == wall["index"] and not gate.get("porch", &"").is_empty():
				# Its boards are level with the floor.
				_hang(look, gate["porch"], wall, gate["x"], -Kit.anchor(gate["porch"], "door_left").y)
				wall["doors"].append(Vector2(gate["x"] - 2.1, gate["x"] + 2.1))
		if wall["door"].has_area():
			_dress_front(item, look, wall, storey, rng)
		elif not wall.get("party", false):
			_dress_side(item, look, wall, storey, rng)
	_turn_corners(item, look, walls, storey)
	for wall in walls:
		_trim(item, look, wall, storey)
		if not wall.get("party", false):
			_overgrow(item, look, wall, rng)
	look.upper = _upper_walls(item, walls, base)
	for index in look.stages.size():
		var stage: Dictionary = look.stages[index]
		if stage.has("mansard"):
			_dress_mansard(look, stage, base)
			continue
		var own := look.upper.filter(func(wall: Dictionary) -> bool: return wall["stage"] == index)
		_turn_corners(item, look, own, KIT_STOREY)
		for wall: Dictionary in own:
			_trim(item, look, wall, KIT_STOREY)
			if Kit.PURPOSES[purpose(item)]["balconies"]:
				_add_balconies(look, wall, KIT_STOREY)
	if item.kind in [Layout.APARTMENTS, Layout.FLATS_OVER_SHOP] and item.building.floor_count >= 3 and (look.era == OLD or look.district in [&"innercity", &"rundown", &"projects"]):
		_add_fire_escape(item, look, walls, storey)
	_dress_roof(item, look, base, rng)


## The walls of the closed floors of an ordinary house. Those above a wall of the floor below keep to its windows.
static func _upper_walls(item: RefCounted, walls: Array[Dictionary], base: float) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var storey: float = item.building.floor_height
	var sill := 0.95
	for wall in walls:
		for rect: Rect2 in wall["openings"]:
			sill = rect.position.y - floorf(rect.position.y / storey) * storey
	for index in item.look.stages.size():
		var stage: Dictionary = item.look.stages[index]
		var outline: PackedVector2Array = stage["outline"]
		var out := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
		for side in outline.size() if not stage.has("mansard") else 0:
			var a := outline[side]
			var b := outline[(side + 1) % outline.size()]
			var length := a.distance_to(b)
			if length < 0.01:
				continue
			var along := (b - a) / length
			var middles: Array[float] = []
			for wall in walls:
				if wall["out"].dot(along.orthogonal() * out) < 0.99 or absf((a - wall["a"]).dot(wall["out"])) > 0.05:
					continue
				for rect: Rect2 in wall["openings"]:
					var x: float = (wall["a"] + wall["along"] * rect.get_center().x - a).dot(along)
					if floori(rect.position.y / storey) == item.building.floor_count - 1 and x > 1.1 and x < length - 1.1:
						middles.append(x)
			if middles.is_empty():
				var count := int((length - 1.0) / 2.9)
				for step in count:
					middles.append(length * (step + 0.5) / count)
			var openings: Array[Rect2] = []
			var party := Rows.shared(item.building, (a + b) * 0.5)
			for level in stage["floors"] if not party else 0:
				for x in middles:
					openings.append(Rect2(x - 0.75, KIT_STOREY * level + sill, 1.5, 1.5))
			list.append({"index": -1, "stage": index, "party": party, "a": a, "b": b, "along": along, "out": along.orthogonal() * out, "length": length, "openings": openings, "panes": [] as Array[Rect2], "gates": [] as Array[Rect2], "doors": [],
				"door": Rect2(), "base": base + float(stage["from"]), "high": float(stage["to"]) - float(stage["from"]), "floors": stage["floors"]})
	return list


## True where a storey stands on a wall at this height, so that no cornice or parapet belongs there. A mansard
## roof stands on the cornice.
static func _covered(look: Look, spot: Vector2, height: float, cornice := false) -> bool:
	return look.stages.any(func(stage: Dictionary) -> bool:
		return absf(look.base + float(stage["from"]) - height) < 0.1 and not (cornice and stage.has("mansard")) and _apart(spot, stage["outline"]) < 0.4)


## Distance from an outline, 0 inside it.
static func _apart(point: Vector2, outline: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(point, outline):
		return 0.0
	var best := INF
	for index in outline.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, outline[index], outline[(index + 1) % outline.size()]).distance_to(point))
	return best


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
			_text(look, wall, wall["length"] * 0.5, 5.05, 0.36, look.tone, 0.12, wall["length"] * 0.45)
			var out: Vector2 = wall["out"]
			_add(look, &"church_tower", Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(middle.x, base - 0.5, middle.y)))
			continue
		var count := floori((wall["length"] - 1.6) / 3.4)
		for step in count + 1:
			var at := clampf(wall["length"] * step / count, 0.5, wall["length"] - 0.5)
			if not Geometry2D.is_point_in_polygon(wall["a"] + wall["along"] * at, near):
				_hang(look, &"buttress", wall, at, 0.0)


## Walls, ledges and a top for the closed floors, with piers up the whole height and bands around them.
static func tower_color(look: Look) -> Color:
	return Color(Kit.PIECES[Kit.member(look.family, "tower_wall")]["color"])


## Hangs the pieces of its family on a tower, from the pavement to the crown.
static func _dress_tower(item: RefCounted, look: Look, base: float) -> void:
	var foot: PackedVector2Array = item.building.footprint
	var shafts: Array[Dictionary] = [{"outline": foot, "from": 0.0, "to": item.building.height}]
	for stage in look.stages:
		if stage["outline"] == shafts[-1]["outline"]:
			shafts[-1]["to"] = stage["to"]
		else:
			shafts.append(stage)
	var tone := Color(Kit.PIECES[Kit.member(look.family, "tower_wall")]["color"]).lightened(0.18)
	var part := func(type: String) -> StringName: return Kit.member(look.family, type, look.pick, look.era)
	for shaft in shafts:
		var outline: PackedVector2Array = shaft["outline"]
		var out := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
		var first := roundi(float(shaft["from"]) / KIT_STOREY)
		var last := roundi(float(shaft["to"]) / KIT_STOREY)
		var belts := range(first + 1 if first == 0 else first + 6, last - 2, 6)
		for side in outline.size():
			var a := outline[side]
			var b := outline[(side + 1) % outline.size()]
			var length := a.distance_to(b)
			if length < 0.3:
				continue
			var along := (b - a) / length
			var facing := along.orthogonal() * out
			var turn := Basis(Vector3.UP, atan2(facing.x, facing.y))
			var at := joints(item, a, b)
			var entrance := _entrance_bay(item, a, b) > 0.0
			for bay in at.size() - 1:
				var wide := at[bay + 1] - at[bay]
				var spot := a + along * (at[bay] + wide * 0.5)
				if wide < 0.9:
					continue
				var scale := Vector3(wide / BAYS, 1.0, 1.0)
				for level in range(first, last):
					if level >= item.building.floor_count:
						_put(look, _bay_piece(look, level, false, true, bay + side * 50), Transform3D(turn, Vector3(spot.x, base + level * KIT_STOREY, spot.y)), scale)
				for level: int in belts:
					_put(look, part.call("tower_band"), Transform3D(turn, Vector3(spot.x, base + level * KIT_STOREY - 0.47, spot.y)), scale)
				if not _covered(look, spot, base + float(shaft["to"])):
					_put(look, part.call("tower_ledge"), Transform3D(turn, Vector3(spot.x, base + float(shaft["to"]), spot.y)), scale)
				if bay > 0 and at[bay] > 0.8 and length - at[bay] > 0.8:
					# Piers between the bays. The entrance has its own.
					var joint := a + along * at[bay]
					for level in range(first, last):
						if level > 0 or not entrance:
							_put(look, part.call("tower_pier"), Transform3D(turn, Vector3(joint.x, base + level * KIT_STOREY, joint.y)))
			# The corner at the end of this wall that is on the right for whoever looks at it.
			var ahead := along.dot(Vector2(facing.y, -facing.x)) > 0.0
			var corner := b if ahead else a
			var beyond := (outline[(side + 2) % outline.size()] - b if ahead else a - outline[side - 1]).normalized().orthogonal() * out
			var kind := ""
			for each: String in TURNS:
				if absf(angle_difference(Vector2(facing.y, -facing.x).angle_to(Vector2(beyond.y, -beyond.x)), TURNS[each])) < 0.12:
					kind = each
			for level in range(first, last):
				if kind.is_empty():
					_box(look, {"a": corner, "along": along, "out": facing, "base": base}, 0.0, level * KIT_STOREY, Vector3(0.9, KIT_STOREY, 0.3), tone)
				else:
					_put(look, part.call("tower_corner_" + kind), Transform3D(turn, Vector3(corner.x, base + level * KIT_STOREY, corner.y)))
			if not kind.is_empty():
				for level: int in belts:
					_put(look, part.call("tower_band_corner_" + kind), Transform3D(turn, Vector3(corner.x, base + level * KIT_STOREY - 0.47, corner.y)))
				if not _covered(look, corner, base + float(shaft["to"])):
					_put(look, part.call("tower_ledge_corner_" + kind), Transform3D(turn, Vector3(corner.x, base + float(shaft["to"]), corner.y)))


## Is this a bright blue, purple or pink?
static func _loud(wall: String) -> bool:
	var color := Color(Kit.TONES.get(wall, "808080"))
	return color.h > 0.36 and color.h < 0.935 and color.s > (0.4 if color.h < 0.62 and color.v < 0.75 else 0.17)


## Name, lamps and sign at the entrance of a tower.
static func _dress_lobby(item: RefCounted, look: Look, wall: Dictionary) -> void:
	var middle: float = wall["door"].get_center().x
	var entrance := Kit.member(look.family, "tower_entrance", look.pick, look.era)
	if not look.title.is_empty():
		var room := 2.0 * minf(middle, wall["length"] - middle)
		var deep: float = Kit.PIECES[entrance]["max"][2]
		var base := Kit.member(look.family, "tower_base", look.pick, look.era)
		var ribs: float = Kit.PIECES[base]["max"][2] if not base.is_empty() else 0.0
		# A name on glass stands on a board in front of the ribs.
		if (purpose(item) == "office" and ribs < deep and Kit.period in LETTERED) or not _fascia(look, wall, Vector2(middle - room * 0.5, middle + room * 0.5), 2.7, maxf(deep, ribs) + 0.02, item.building.height):
			_text(look, wall, middle, 2.95, 0.3, look.tone, maxf(deep, ribs) + 0.03, minf(room, 3.8), 1.0)
		if purpose(item) == "office":
			_crown_name(look, wall)


## The name of who owns a tower, in tall letters under the top of its highest wide part, where the street and the other
## side of town see it.
static func _crown_name(look: Look, wall: Dictionary) -> void:
	for index in range(look.stages.size() - 1, -1, -1):
		var stage: Dictionary = look.stages[index]
		var outline: PackedVector2Array = stage["outline"]
		var out := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
		var found := false
		for side in outline.size() if float(stage["to"]) - float(stage["from"]) > 6.0 and not stage.has("mansard") else 0:
			var a := outline[side]
			var b := outline[(side + 1) % outline.size()]
			var facing := (b - a).normalized().orthogonal() * out
			if absf(facing.dot(wall["out"])) > 0.75 and a.distance_to(b) > 7.0:
				found = true
				var at := (a + b) * 0.5 + facing * 0.5
				Brands.write(look.labels, look.brand, Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(at.x, wall["base"] + float(stage["to"]) - 2.6, at.y)), Vector2(minf(a.distance_to(b) * 0.8, 18.0), 3.0), look.tone, 1.0)
		if found:
			return


## A steep roof with windows on the wall head, one storey high.
static func _dress_mansard(look: Look, stage: Dictionary, base: float) -> void:
	var outline: PackedVector2Array = stage["outline"]
	var out := -1.0 if Geometry2D.is_polygon_clockwise(outline) else 1.0
	var torn := &"mansard_torn" if Kit.GROUPS.has(&"mansard_torn") else &"mansard"
	for side in outline.size():
		var a := outline[side]
		var b := outline[(side + 1) % outline.size()]
		var along := (b - a).normalized()
		var facing := along.orthogonal() * out
		var turn := Basis(Vector3.UP, atan2(facing.x, facing.y))
		var high := base + float(stage["from"])
		var length := a.distance_to(b) - 2.0
		var count := maxi(1, roundi(length / BAYS))
		for bay in count:
			var spot := a + along * (1.0 + length * (bay + 0.5) / count)
			_add(look, StringName("%s_%s" % [torn, "slope" if count > 2 and bay % 2 == 1 else "window"]), Transform3D(turn, Vector3(spot.x, high, spot.y)), Vector3(length / count / BAYS, 1.0, 1.0))
		var corner := b if along.dot(Vector2(facing.y, -facing.x)) > 0.0 else a
		_add(look, StringName("%s_corner" % torn), Transform3D(turn, Vector3(corner.x, high, corner.y)))


# --- Walls

## Hangs a wall piece on a wall by its own origin. `height` is above the ground floor.
static func _hang(look: Look, asset: StringName, wall: Dictionary, distance: float, height: float, scale := Vector3.ONE) -> void:
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * distance
	_add(look, asset, Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"] + height, at.y)), scale)


static func _add(look: Look, asset: StringName, frame: Transform3D, scale := Vector3.ONE) -> void:
	_put(look, Kit.one_of(asset, hash(Vector3i(frame.origin)), look.era), frame, scale)


static func _put(look: Look, asset: StringName, frame: Transform3D, scale := Vector3.ONE) -> void:
	if asset.is_empty():
		return
	look.parts.append({"asset": asset, "transform": frame, "scale": scale, "size": Kit.SIZES[asset] * scale, "id": StringName("part_%d" % look.parts.size())})


## The name of the business straight on the wall, in letters up to `letter` high and no wider than `room`. `back` is
## the colour of what it stands on.
static func _text(look: Look, wall: Dictionary, distance: float, height: float, letter: float, back: Color, gap: float, room: float, glow := 0.4) -> void:
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * distance + out * gap
	Brands.write(look.labels, look.brand, Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"] + height, at.y)), Vector2(room, letter / 0.62), back, glow)


## Hangs a blank sign on a wall and writes the business on every board of it. What is behind it stands `gap` off the wall.
static func _board(look: Look, asset: StringName, wall: Dictionary, distance: float, height: float, gap := 0.0) -> void:
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * distance + out * gap
	var frame := Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"] + height, at.y))
	_put(look, asset, frame)
	Brands.label(look.labels, look.brand, asset, frame)


## The sign over a shop front or a door: the shortest of its make that takes the name in large letters. False when
## there is no room for one between `low` and the `top` of the wall.
static func _fascia(look: Look, wall: Dictionary, run: Vector2, low: float, gap: float, top: float) -> bool:
	var best := &""
	for asset: StringName in Brands.makes(look.brand, "fascia_sign", look.era):
		var size: Vector3 = Kit.SIZES[asset]
		var middle := (run.x + run.y) * 0.5
		if size.x > run.y - run.x + 0.1 or low + size.y > top or _blocked(wall, middle, size.x * 0.5, low, low + size.y):
			continue
		best = asset
		var board: Array = Kit.PIECES[asset]["boards"]["sign_text"]
		if Brands.fits(look.brand, Vector2(board[0], board[1])):
			break
	if best.is_empty():
		return false
	_board(look, best, wall, (run.x + run.y) * 0.5, low, gap)
	if gap > 0.05:
		# What holds it.
		_box(look, wall, (run.x + run.y) * 0.5, low + 0.02, Vector3(Kit.SIZES[best].x - 0.1, 0.66, gap), look.tone.darkened(0.25))
	return true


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
	elif look.era == NEW and share < 0.1:
		# A new house that is looked after has clean walls.
		return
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
		var at := from + (float(index) + 0.5) * wide
		if not _covered(look, wall["a"] + wall["along"] * at, wall["base"] + height, Kit.type_of(asset) == "cornice"):
			_hang(look, asset, wall, at, height, Vector3(wide, 1.0, 1.0))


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
			if wall.get("party", false) or other.get("party", false):
				# The trim of the front ends where the neighbour's begins.
				(other if wall.get("party", false) else wall)["flush"] = true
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
							if gaps.any(func(gap: Vector2) -> bool: return gap.x < span.y and gap.y > span.x) or (kind == "pilaster" and _blocked(side[0], (span.x + span.y) * 0.5, arm * 0.5, 0.0, _high(item, wall))):
								free = false
					if not free:
						continue
					for side: Array in [[wall, ahead], [other, not same]]:
						var cut: Vector2 = side[0]["cut"].get(kind, Vector2.ZERO)
						cut[int(side[1])] = arm
						side[0]["cut"][kind] = cut
					var floors: int = wall.get("floors", item.building.floor_count)
					var levels: Array = {"plinth": [0.0] if not wall.has("stage") else [], "band": range(0 if wall.has("stage") else 1, floors).map(func(level: int) -> float: return storey * level), "pilaster": range(floors).map(func(level: int) -> float: return storey * level)}.get(kind, [_high(item, wall)])
					for height: float in levels:
						if kind in ["cornice", "parapet"] and _covered(look, corner, wall["base"] + height, kind == "cornice"):
							continue
						_add(look, asset, Transform3D(Basis(Vector3.UP, atan2(wall["out"].x, wall["out"].y)), Vector3(corner.x, wall["base"] + height, corner.y)), Vector3(1.0, storey / KIT_STOREY if kind == "pilaster" else 1.0, 1.0))


## Height of a wall above its own foot.
static func _high(item: RefCounted, wall: Dictionary) -> float:
	return wall.get("high", item.building.height)


## Plinth, storey bands, cornice and parapet between the corners.
static func _trim(item: RefCounted, look: Look, wall: Dictionary, storey: float) -> void:
	var length: float = wall["length"]
	var top := _high(item, wall)
	var door: Rect2 = wall["door"]
	var cut := func(kind: String) -> Vector2: return wall["cut"].get(kind, Vector2.ZERO)
	if length < 1.0:
		return
	if wall.get("party", false):
		if look.pieces.has("parapet") and look.roof == &"flat":
			_row(look, StringName(look.pieces["parapet"]), wall, 0.0, length, top)
		return
	if look.pieces.has("plinth") and not wall.has("stage"):
		var plinth := StringName(look.pieces["plinth"])
		var clear: Array[Vector2] = [Vector2(cut.call("plinth").x, length - cut.call("plinth").y)]
		var gaps: Array = wall.get("fronts", []).duplicate()
		for gate: Rect2 in wall["gates"]:
			gaps.append(Vector2(gate.position.x - 0.1, gate.end.x + 0.1))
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
		for level in range(0 if wall.has("stage") else 1, wall.get("floors", item.building.floor_count)):
			var ends: Vector2 = cut.call("band")
			_hang(look, StringName(look.pieces["band"]), wall, (length + ends.x - ends.y) * 0.5, storey * float(level), Vector3(length - ends.x - ends.y, 1.0, 1.0))
	if look.roof != &"flat":
		return
	# At corners without a fitted piece one wall runs on past it, so the two meet without lying in each other.
	if look.pieces.has("cornice"):
		var cornice := StringName(look.pieces["cornice"])
		var ends: Vector2 = cut.call("cornice")
		_row(look, cornice, wall, ends.x, length - ends.y if ends.y > 0.0 else length + (0.0 if wall.has("flush") else maxf(0.0, Kit.PIECES[cornice]["max"][2])), top)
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
	var mall: bool = item.fronts.any(func(front: Dictionary) -> bool: return Kit.type_of(front["asset"]) in Kit.WIDE_FRONTS)
	if use == "civic" and look.era == OLD and room > 5.4 and Kit.period == Kit.MODERN:
		_portico(item, look, wall, middle)
	elif mall:
		_mall_front(item, look, wall)
		return
	else:
		_hang(look, entrance, wall, middle, 0.0, fit)
	var porch := Kit.one_of(&"porch", rng.randi(), look.era)
	if item.ramp.has("landing"):
		var rise: float = item.ramp["top"].y - item.ramp["bottom"].y
		var stoop := Kit.one_of(&"stoop", look.pick, look.era)
		var size: Vector3 = Kit.SIZES[stoop]
		var high := maxf(rise, 0.5) / 0.75
		_hang(look, stoop, wall, middle, -0.75 * high, Vector3(2.35 / size.x, high, Vector2(item.ramp["bottom"].x - item.ramp["top"].x, item.ramp["bottom"].z - item.ramp["top"].z).length() / size.z))
	elif use == "house" and look.district != &"trailer" and room > Kit.SIZES[porch].x + 0.4 and rng.randf() < 0.45:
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
	var facade := Kit.one_of(&"false_front", look.pick, look.era) if use in ["shop", "cafe", "flats_over_shop"] and look.roof == &"flat" and item.building.floor_count < 3 else &""
	if not facade.is_empty() and room > Kit.SIZES[facade].x + 0.1 and not _covered(look, wall["a"] + wall["along"] * middle, wall["base"] + top):
		# A front that is higher than the house behind it, with the name across it.
		_hang(look, facade, wall, middle, top)
		var board := Kit.anchor(facade, "sign_text")
		_text(look, wall, middle, top + board.y, 0.36, FALSE_FRONT, board.z + 0.02, 3.3)
	elif crowned:
		var pediment := StringName(look.pieces["pediment"])
		var wide: float = minf(length * 0.55, 4.8) / Kit.SIZES[pediment].x
		_hang(look, pediment, wall, length * 0.5, top + (0.7 if look.pieces.has("parapet") else 0.0), Vector3(wide, minf(wide, 1.0), 1.0))
	if not look.title.is_empty() and use not in ["shop", "cafe", "flats_over_shop", "civic"] or (use == "civic" and look.era != OLD):
		# Offices and town halls have letters on the wall, the rest a board.
		var over := storey + 0.14 if item.building.floor_count > 1 else minf(top - 0.85, 3.3)
		if (use in ["office", "civic"] and Kit.period in LETTERED) or not _fascia(look, wall, Vector2(middle - room * 0.5, middle + room * 0.5), over, 0.0, top + 0.3):
			_text(look, wall, middle, over + 0.36, 0.36, look.tone, 0.09, room - 0.6)
		half = maxf(half, minf(3.0, room * 0.5))
	_add_sign(item, look, wall, storey, middle, half, String(Kit.PURPOSES[use]["icon"]))
	# Places people look for from far off have their name on the roof.
	var roof_signs := Brands.makes(look.brand, "roof_sign", look.era)
	if not roof_signs.is_empty() and use in ["shop", "cafe", "works"] and look.brand["logo"] not in ["cross", "moon"] and facade.is_empty() and not crowned and look.roof == &"flat" and look.stages.is_empty() and item.building.floor_count < 4 \
			and length > Kit.SIZES[roof_signs[0]].x + 1.6 and (not look.rooms.is_empty() or look.pick % 3 == 0):
		_board(look, roof_signs[0], wall, clampf(middle, 3.3, length - 3.3), top, -1.1)


## The sign that tells the purpose of a building from down the street.
static func _add_sign(item: RefCounted, look: Look, wall: Dictionary, storey: float, middle: float, half: float, icon: String) -> void:
	if icon == "house":
		return
	var level: float = storey if item.building.floor_count > 1 else item.building.height - 1.0
	# Most have a sign of their own, the others that of their trade.
	var blades := Brands.makes(look.brand, "blade_sign", look.era) if look.pick % 5 > 0 else []
	# A district without this icon borrows it from another of the same age.
	var age := look.style.trim_prefix(look.district)
	var sign := ""
	for district: String in [String(look.district), "commercial", "administrative", "industrial", "residential"]:
		for look_of: Dictionary in Kit.STYLES[district + age]["looks"].values():
			sign = look_of["signs"].get(icon, sign) if sign.is_empty() else sign
	if sign.is_empty() and blades.is_empty():
		return
	for reach: float in [half + 0.45, half + 1.2, half + 2.2]:
		for side: float in [1.0, -1.0]:
			var spot := middle + side * reach
			if spot > 0.6 and spot < wall["length"] - 0.6 and not _blocked(wall, spot, 0.45, level, level + 0.9):
				if blades.is_empty():
					_hang(look, StringName(sign), wall, spot, level + 0.02)
				else:
					_board(look, blades[0], wall, spot, level + 0.02)
				return


## How far the surround of the front door is stretched to fit door and wall.
static func _entrance_fit(item: RefCounted, wall: Dictionary) -> Vector3:
	var door: Rect2 = wall["door"]
	var room := 2.0 * minf(door.get_center().x, wall["length"] - door.get_center().x)
	var size: Vector3 = Kit.SIZES[StringName(item.look.pieces["entrance"])]
	return Vector3(clampf(door.size.x / KIT_DOOR.x, 0.6, minf(1.2, room / size.x)), minf(1.0, (item.building.height - 0.1) / size.y), 1.0)


## The front of a gas station, whose family its pumps, roof, sign and name share.
static func station(item: RefCounted) -> StringName:
	return Kit.one_of(&"station_front", hash(String(item.building.stable_id)), item.look.era)


## How far along the wall the gate of a gas station's workshop is from the middle of its front door, or 0 for a
## station without one.
static func workshop_gate(item: RefCounted) -> float:
	if item.need != &"fuel" or not District.level()["motor"]:
		return 0.0
	var front := station(item)
	if not Kit.PIECES.has(front) or not Kit.PIECES[front]["anchors"].has("bay_left"):
		return 0.0
	return Kit.doorway(front).get_center().x - (Kit.anchor(front, "bay_left").x + Kit.anchor(front, "bay_right").x) * 0.5


## Chooses the shop fronts of the wall with the street door, which `private` keeps away from back rooms:
## one wide front in a shopping centre, or else a row of bays on both sides of the door.
static func open_front(item: RefCounted, wall: Dictionary, private: Callable) -> void:
	var look: Look = item.look
	var use := purpose(item)
	var middle: float = wall["door"].get_center().x
	var fuel: bool = item.building.get_meta(&"need", &"") == &"fuel"
	if fuel or (look.district == &"shopping" and use in ["shop", "cafe"]):
		var mall := station(item) if fuel else Kit.one_of(&"mall_front", hash(String(item.building.stable_id)), look.era)
		var at := middle + Kit.doorway(mall).get_center().x if not mall.is_empty() else 0.0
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
	if Kit.type_of(asset) == "station_front":
		var board := Kit.anchor(asset, "sign_text")
		_text(look, wall, middle - board.x, board.y, 0.34, Color(Kit.PIECES[asset]["color"]), board.z + 0.02, 3.5, 1.0)
		return
	_text(look, wall, middle, MALL_SIGNS.get(String(asset).get_slice("@", 0), 4.2), 0.5, Color(Kit.PIECES[asset]["color"]), float(Kit.PIECES[asset]["max"][2]) + 0.03, 4.6, 1.0)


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
	_text(look, wall, middle, size.y * 0.79, 0.34 * scale, Color("e8e0cc"), size.z + 0.06, size.x * 0.8)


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
	var top: float = item.building.height + 0.3
	if best == Vector2.ZERO:
		if not _fascia(look, wall, Vector2(0.0, 2.0 * middle), 3.3, 0.0, top):
			_text(look, wall, middle, 3.62, 0.3, look.tone, 0.09, 2.0 * middle - 0.4)
	elif not _fascia(look, wall, best, text.y - 0.22, text.z + 0.01, top):
		_text(look, wall, (best.x + best.y) * 0.5, text.y, 0.3, Color(Kit.PIECES[asset]["color"]), text.z + 0.02, best.y - best.x - 0.4)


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
static func roof_shape(look: Look, footprint: PackedVector2Array, fixed := false, party: Array = []) -> Dictionary:
	var corners := Geometry2D.offset_polygon(footprint, 0.45, Geometry2D.JOIN_MITER)[0]
	if corners.size() != 4:
		corners = footprint.duplicate()
	for wall: PackedVector2Array in party:
		# No eaves over the neighbour.
		var out := (wall[1] - wall[0]).normalized().orthogonal()
		out *= signf(out.dot(wall[0] - FoundationBlockRecord._polygon_centroid(footprint)))
		for index in corners.size():
			corners[index] -= out * maxf(0.0, (corners[index] - wall[0]).dot(out))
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
	if look.roof == &"shed":
		# One slope, up to the first side.
		return {"corners": corners, "ridge": [corners[0], corners[1]], "rise": minf(short * 0.4 * look.rise, 3.4)}
	return {"corners": corners, "ridge": [from + inset, to - inset], "rise": minf(short * 0.5 * look.rise, 4.2)}


## One roof for each wing, the main one first.
static func roof_shapes(look: Look, building: FoundationBuildingRecord) -> Array:
	if not building.has_meta(&"wings"):
		return [roof_shape(look, building.footprint, false, building.get_meta(&"party", []))]
	return building.get_meta(&"wings").map(func(wing: PackedVector2Array) -> Dictionary: return roof_shape(look, wing, true, building.get_meta(&"party", [])))


static func _dress_roof(item: RefCounted, look: Look, base: float, rng: RandomNumberGenerator) -> void:
	var building: FoundationBuildingRecord = item.building
	var footprint := building.footprint
	var top := base + building.height
	var yaw := -(footprint[1] - footprint[0]).angle()
	if look.roof != &"flat":
		var shape: Dictionary = roof_shapes(look, building)[0]
		var at: Vector2 = shape["ridge"][0].lerp(shape["ridge"][1], 0.2 if rng.randf() < 0.5 else 0.8)
		if look.roof == &"shed":
			# Its ridge is the top of a wall, perhaps the neighbour's too.
			at = at.move_toward((shape["corners"][0] + shape["corners"][1] + shape["corners"][2] + shape["corners"][3]) * 0.25, 0.9)
		_add(look, &"chimney_pair", Transform3D(Basis.IDENTITY, Vector3(at.x, top + shape["rise"] - 0.75, at.y)))
		if look.roof == &"gable":
			_add_dormers(item, look, shape, top, rng)
		return
	if item.need == &"town_hall" and Kit.GROUPS.has(&"city_dome"):
		_seat(look, Kit.one_of(&"city_dome", building.floor_count, look.era), look.stages[-1]["outline"] if not look.stages.is_empty() else footprint, top - 0.1, 1.0, 0.5)
	# Every roof from the lowest up, each with the next storeys standing on it.
	for index in look.stages.size() + 1:
		var outline: PackedVector2Array = footprint if index == 0 else look.stages[index - 1]["outline"]
		var height: float = top if index == 0 else base + float(look.stages[index - 1]["to"])
		if index > 0 and look.stages[index - 1].has("mansard"):
			outline = Geometry2D.offset_polygon(outline, -0.9, Geometry2D.JOIN_MITER)[0]
		var taken: Array[PackedVector2Array] = []
		for part: Dictionary in look.parts if index == 0 else []:
			if Kit.type_of(part["asset"]) == "roof_sign":
				taken.append(Gen.box_corners_2d(part["transform"], Kit.SIZES[part["asset"]], 0.3))
		if index < look.stages.size():
			if look.stages[index]["outline"] == outline:
				continue
			taken.append(look.stages[index]["outline"])
			_furnish_roof(look, outline, height, taken, _terrace(item, look), yaw, rng)
		elif look.family.is_empty() or not _crown(look, outline, height):
			if purpose(item) == "works" and look.stages.is_empty():
				_light_roof(look, outline, height, taken)
			_furnish_roof(look, outline, height, taken, _equipment(item, look, rng), yaw, rng, _ways_up(item))


## Where the lift and the stairs come out on the roof: [place, yaw] by type of piece.
static func _ways_up(item: RefCounted) -> Dictionary:
	var ways := {}
	if not item.lift.is_empty():
		ways["lift_house"] = [item.lift["center"], atan2(item.lift["out"].x, item.lift["out"].y)]
	if not item.stairs.is_empty():
		var run: Vector2 = item.stairs["run"]
		ways["stair_head"] = [item.stairs["corner"] + run * 2.4 + item.stairs["side"] * item.stairs["width"] * 0.5, atan2(run.x, run.y)]
	return ways


## What stands on the part of a roof that people can step out on.
static func _terrace(item: RefCounted, look: Look) -> Array[StringName]:
	if purpose(item) in ["apartments", "flats_over_shop", "office", "cafe"] and Kit.GROUPS.has(&"roof_deck"):
		return [&"roof_deck", &"roof_pergola", &"planter", &"greenhouse", &"planter"]
	if look.era == OLD:
		return [&"roof_pipes", &"chimney_pair"]
	return [&"rooftop_unit_fans", &"roof_pipes", &"skylight_flat"]


static func _equipment(item: RefCounted, look: Look, rng: RandomNumberGenerator) -> Array[StringName]:
	var use := purpose(item)
	var floors: int = item.building.floor_count
	var wanted: Array[StringName] = []
	for piece: String in Kit.PURPOSES[use]["roof"]:
		wanted.append(StringName(piece))
	if use == "works":
		wanted.erase(&"smokestack")
		wanted.erase(&"skylight_saw")
		if look.era == OLD or rng.randf() < 0.35:
			wanted.push_front(&"smokestack_brick" if look.era == OLD else &"smokestack_steel")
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
	if use in ["apartments", "flats_over_shop"] and floors > 2 and rng.randf() < 0.5:
		wanted.append_array([&"roof_deck", &"greenhouse"])
	# The stairs and the lift come out on the roof.
	wanted.erase(&"stair_head_flat")
	if floors > 2 and Kit.GROUPS.has(&"stair_head"):
		wanted.push_front(&"stair_head")
	if floors > 2 and Kit.GROUPS.has(&"lift_house") and (item.stairs.is_empty() or not item.lift.is_empty()):
		wanted.push_front(&"lift_house")
	return wanted


## Puts pieces where they fit on a roof, those in `ways` as near to their place as they can be.
static func _furnish_roof(look: Look, outline: PackedVector2Array, height: float, taken: Array[PackedVector2Array], wanted: Array[StringName], yaw: float, rng: RandomNumberGenerator, ways := {}) -> void:
	var inner := Geometry2D.offset_polygon(outline, -0.7)
	if inner.is_empty():
		return
	var close := Geometry2D.offset_polygon(outline, -0.4)
	var bounds := FoundationBlockRecord._bounds_for_boundary(outline)
	for name in wanted:
		var asset := Kit.one_of(name, rng.randi(), look.era)
		if asset.is_empty():
			continue
		var way: Array = ways.get(Kit.type_of(asset), [])
		for attempt in 10:
			var at := bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size
			if not way.is_empty():
				at = (way[0] as Vector2).move_toward(bounds.get_center(), attempt * 0.3)
			var frame := Transform3D(Basis(Vector3.UP, yaw if way.is_empty() else way[1]), Vector3(at.x, height, at.y))
			# A way up may stand close to the parapet and to the other one.
			var shape := Gen.box_corners_2d(frame, Kit.SIZES[asset], 0.2 if way.is_empty() else 0.0)
			if not Geometry2D.clip_polygons(shape, inner[0] if way.is_empty() else close[0]).is_empty() or taken.any(func(other: PackedVector2Array) -> bool: return not Geometry2D.intersect_polygons(shape, other).is_empty()):
				continue
			taken.append(shape)
			_add(look, asset, frame)
			if Kit.type_of(asset) == "billboard":
				billboard_text(look.labels, asset, frame, rng)
			break


## The top of a tower. False when it has none and needs what other roofs have.
static func _crown(look: Look, outline: PackedVector2Array, height: float) -> bool:
	var narrow := Shapes._narrowest(outline)
	if posmod(look.pick, 4) > 0 and _seat(look, Kit.member(look.family, "tower_crown", look.pick, look.era), outline, height, minf(1.6, narrow / 11.6), 0.8):
		return true
	return _seat(look, Kit.member(look.family, "tower_top", look.pick, look.era), outline, height, clampf(narrow / 9.0, 1.0, 2.2), 0.9)


## Puts a piece on a roof with the whole of its foot on it: in the middle, or else where the roof is widest, and
## as large as `wanted` or smaller. False when it sticks out even at the `least` scale.
static func _seat(look: Look, asset: StringName, outline: PackedVector2Array, height: float, wanted: float, least: float) -> bool:
	if asset.is_empty():
		return false
	var spots: Array[Vector2] = [FoundationBlockRecord._polygon_centroid(outline)]
	var core := outline
	while not core.is_empty():
		spots.append(FoundationBlockRecord._polygon_centroid(core))
		var rest := Geometry2D.offset_polygon(outline, -0.5 * spots.size(), Geometry2D.JOIN_MITER)
		core = rest[0] if not rest.is_empty() else PackedVector2Array()
	spots = [spots[0], spots[-1]]
	for step in 9:
		var scale := lerpf(maxf(wanted, least), least, step / 8.0)
		for spot in spots:
			var frame := Transform3D(Basis(Vector3.UP, -(outline[1] - outline[0]).angle()), Vector3(spot.x, height, spot.y))
			var foot := Gen.box_corners_2d(frame.translated_local(Kit.middle(asset) * scale), Kit.SIZES[asset] * scale)
			if Geometry2D.clip_polygons(foot, outline).is_empty():
				_put(look, asset, frame, Vector3.ONE * scale)
				return true
	return false


## Daylight for a workshop: saw teeth over the whole roof with their glass to the north, or a row of lanterns.
static func _light_roof(look: Look, outline: PackedVector2Array, height: float, taken: Array[PackedVector2Array]) -> void:
	if outline.size() != 4 or not Kit.GROUPS.has(&"sawtooth"):
		return
	var along := (outline[1] - outline[0]).normalized()
	var across := along.orthogonal()
	if (outline[2] - outline[1]).dot(across) < 0.0:
		across = -across
	var size := Vector2(outline[0].distance_to(outline[1]), (outline[2] - outline[1]).dot(across))
	var saw := posmod(look.pick, 5) < 3 and minf(size.x, size.y) > 10.0
	var north := across if across.y < 0.0 else -across
	var asset := Kit.one_of(&"sawtooth" if saw else &"roof_lantern", look.pick, look.era)
	var middle := outline[0] + along * size.x * 0.5 + across * size.y * 0.5
	var count := Vector2i(((size - Vector2.ONE * 1.6) / 4.0).floor())
	if not saw:
		if size.x < size.y:
			along = across
			count = Vector2i(count.y, 1)
		count = Vector2i(count.x - 1, 1)
		north = along.orthogonal()
	for x in count.x:
		for y in count.y:
			if saw and x == 0 and y == 0:
				# Room for the chimney.
				continue
			var at := middle + along * (x - (count.x - 1) * 0.5) * 4.0 + north.abs() * north.sign() * (y - (count.y - 1) * 0.5) * 4.0
			var frame := Transform3D(Basis(Vector3.UP, atan2(north.x, north.y)), Vector3(at.x, height, at.y))
			_put(look, asset, frame)
			taken.append(Gen.box_corners_2d(frame, Vector3(4.0, 1.0, 4.0 if saw else 2.6)))


## Windows in the slope of a steep roof that faces the street.
static func _add_dormers(item: RefCounted, look: Look, shape: Dictionary, top: float, rng: RandomNumberGenerator) -> void:
	var corners: PackedVector2Array = shape["corners"]
	var deep := (corners[0].distance_to(corners[3]) + corners[1].distance_to(corners[2])) * 0.25
	if not Kit.GROUPS.has(&"roof_dormer") or shape["rise"] < 2.6 or shape["rise"] / deep < 0.66 or rng.randf() > 0.55:
		return
	var middle: Vector2 = (shape["ridge"][0] + shape["ridge"][1]) * 0.5
	var door: Vector2 = (item.door_start + item.door_end) * 0.5 if item.door_start.is_finite() else corners[0]
	var side: Array = [corners[0], corners[1]] if door.distance_to((corners[0] + corners[1]) * 0.5) < door.distance_to((corners[2] + corners[3]) * 0.5) else [corners[3], corners[2]]
	var out: Vector2 = ((side[0] + side[1]) * 0.5 - middle).normalized()
	var length: float = side[0].distance_to(side[1])
	var count := clampi(int((length - 2.0) / 3.6), 1, 3)
	var wings: Array = item.building.get_meta(&"wings") if item.building.has_meta(&"wings") else []
	for index in count:
		var at: Vector2 = side[0].lerp(side[1], (index + 0.5) / count).lerp(shape["ridge"][0].lerp(shape["ridge"][1], (index + 0.5) / count), 0.16)
		if wings.slice(1).any(func(wing: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(at, wing)):
			continue
		_add(look, &"roof_dormer", Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, top + shape["rise"] * 0.16, at.y)))


## What hoardings say, and the picture beside it.
const SLOGANS := {
	Kit.MODERN: {"Fresh every day": "apple", "Open late": "moon", "City Radio 98.4": "note", "Summer sale": "sun", "Ride the bus": "wheel", "New flats": "key", "Good coffee": "cup", "See the coast": "ship", "Fly tonight": "plane"},
	&"western": {"Feed and seed": "wheat", "Baths 5 cents": "drop", "Hats and boots": "hat", "Stage at noon": "horseshoe"},
	&"wasteland": {"Clean water": "drop", "We buy scrap": "gear", "No raiders": "shield", "Fuel ahead": "pump", "Safe beds": "bed"},
	&"future": {"Fly today": "plane", "New bodies": "heart", "Orbit homes": "house", "Dream more": "moon", "Mars is open": "mountain"},
	&"noir": {"Smoke Lucky": "flame", "Fight tonight": "barbell", "War bonds": "star", "No vacancy": "bed", "Hotel Royal": "crown"},
}


static func billboard_text(labels: Array[Dictionary], asset: StringName, frame: Transform3D, rng: RandomNumberGenerator) -> void:
	var slogans: Dictionary = SLOGANS.get(Kit.period, SLOGANS[Kit.MODERN])
	var slogan: String = slogans.keys()[rng.randi_range(0, slogans.size() - 1)]
	Brands.write(labels, Brands.named(slogan, slogans[slogan], ["fun", "bold", "deco", "script"][rng.randi_range(0, 3)], rng.randi() & 0xffffff), frame.translated_local(Kit.anchor(asset, "sign_text") + Vector3(0.0, 0.0, 0.03)), Vector2(5.4, 1.5), Color("20303c"), 0.6)


static func _rng(result: Gen.AreaResult, item: RefCounted, key: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_%s:%s" % [key, item.building.stable_id]))
	return rng
