extends RefCounted

## What a building looks like from the street. District, purpose and year of construction choose its
## walls, roof, windows and fittings: a 1910 terrace is brick with sash windows and a chimney, a
## 2015 office is glass with a flat roof full of air conditioners, a town hall has a portico.
## Node-free; the builder turns a Look into meshes.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")

const VICTORIAN := &"victorian"
const INTERWAR := &"interwar"
const MIDCENTURY := &"midcentury"
const LATE := &"late"
const MODERN := &"modern"
## Each era and the first year after it.
const ERAS := [[VICTORIAN, 1920], [INTERWAR, 1946], [MIDCENTURY, 1975], [LATE, 2000], [MODERN, 9999]]
const WINDOWS := {VICTORIAN: &"window_sash", INTERWAR: &"window_grid", MIDCENTURY: &"window_casement", LATE: &"window_picture", MODERN: &"window_picture"}

## Wall texture and its possible colours, by district ("house" for homes) and era.
const WALLS := {
	&"house": {
		VICTORIAN: [["siding", ["d9c9a3", "a9bfb4", "c9a39a", "b7b9cf", "e8e2d0"]], ["brick", ["b4644c", "a5533f"]]],
		INTERWAR: [["brick", ["b0654c", "8f5a48"]], ["stucco", ["e9dcc0", "d8c7a4"]]],
		MIDCENTURY: [["siding", ["dfe3dc", "c6d3cf", "d8c9ac", "b9c7a8"]], ["brick", ["c08a68"]]],
		LATE: [["stucco", ["e3d3ba", "d7bfa3", "cfc8bb"]], ["siding", ["cdd3d8", "bfb8a8"]]],
		MODERN: [["siding", ["f1f0ec", "5b646b", "9a7a5a"]], ["stucco", ["f3f2ee", "777d80"]]],
	},
	Region.COMMERCIAL: {
		VICTORIAN: [["brick", ["a5533f", "8d4a3c", "b9765a"]]],
		INTERWAR: [["stone", ["e4d8bd", "d3c8b4", "cdb893"]], ["brick", ["9b5b47"]]],
		MIDCENTURY: [["panel", ["d5d6cf", "c4c9c4", "d9ccb2"]], ["brick", ["c39a78"]]],
		LATE: [["panel", ["c9b8a2", "b3b4b2", "bfa58c"]], ["stucco", ["d9c4a5"]]],
		MODERN: [["glass", ["ffffff", "d6eaf0", "e6efe6"]], ["panel", ["4b5359", "eceeee"]]],
	},
	Region.ADMINISTRATIVE: {
		VICTORIAN: [["stone", ["e9e0ca", "ded6c6"]]],
		INTERWAR: [["stone", ["efe9da", "d9d2c2"]]],
		MIDCENTURY: [["stone", ["dddcd4"]], ["panel", ["d8d8d2"]]],
		LATE: [["panel", ["d6cfc2", "c8ccce"]]],
		MODERN: [["panel", ["f1f2f1"]], ["glass", ["e8f3f5"]]],
	},
	Region.INDUSTRIAL: {
		VICTORIAN: [["brick", ["8d4a3c", "7b4a3e"]]],
		INTERWAR: [["brick", ["94604a", "a56b50"]]],
		MIDCENTURY: [["panel", ["c4c4bc", "b5bab4"]], ["metal", ["9fb0a8"]]],
		LATE: [["metal", ["c9d2d6", "8fa3b3", "b8a88c"]]],
		MODERN: [["metal", ["e4e8ea", "5f7f97", "6d7478"]]],
	},
}
const TRIMS := {
	VICTORIAN: ["e6dcc6", "4a3428", "f0ead8"], INTERWAR: ["e8e0cc", "3f4a44"], MIDCENTURY: ["f0efe8", "5a6b66"],
	LATE: ["8d8478", "5d6468"], MODERN: ["2f3438", "e9ecec"],
}
const ROOFS := {VICTORIAN: ["5a5f66", "7a4a3c"], INTERWAR: ["8a4f3c", "64605a"], MIDCENTURY: ["6d6a62", "4f5b57"], LATE: ["84604c", "5c5f62"], MODERN: ["3f4448", "565c60"]}

const SHOP_NAMES := {
	Layout.SHOP: ["Corner Grocery", "Paper & Ink", "Blue Door Books", "The Shoe Bench", "Lantern Antiques", "Tick Tock Clocks", "Needle & Thread", "Green Thumb", "Sunday Records", "Hardware & Paint", "Little Fox Toys", "Harvest Market"],
	Layout.CAFE: ["Copper Kettle", "Morning Cup", "The Daily Grind", "Café Lumen", "Two Spoons", "Crumb & Co", "The Quiet Bean", "Noon Diner"],
	Layout.CLINIC: ["Family Clinic", "Dental Practice", "Eye Clinic", "Health Centre", "Physiotherapy"],
	Layout.OFFICE: ["Atlas House", "Meridian House", "Beacon Offices", "Quay Chambers", "Juniper House", "Orbit House", "Compass Offices", "Northlight House"],
	Layout.WAREHOUSE: ["Ironworks", "Cold Storage", "Freight Depot", "Timber Yard", "Machine Shop", "Print Works", "Cooperage", "Pump Works", "Packing House", "Tool & Die"],
	Layout.FLATS_OVER_SHOP: ["Corner Shop", "Launderette", "Sweet Shop", "Bakery", "Barber", "Flower Shop", "Second Hand", "Bicycle Shop"],
}
## The largest civic building of a tile is the first of these, and so on down.
const CIVIC: PackedStringArray = ["Town Hall", "Court House", "Public Library", "Police Station", "Post Office", "Records Office", "Tax Office", "Fire Department", "Planning Office", "Archive", "Museum", "Education Office"]


class Look:
	extends RefCounted
	var zone: StringName
	var year := 0
	var era: StringName
	## Proper name, or empty for ordinary homes.
	var title := ""
	var wall := "brick"
	var wall_color := Color.WHITE
	var trim := Color.WHITE
	var roof_color := Color.GRAY
	## &"flat", &"gable" or &"hip"
	var roof := &"flat"
	var rise := 0.0
	var parapet := 0.0
	var window := &"window_sash"
	## Pieces fixed to the building, in the same form as furniture.
	var parts: Array[Dictionary] = []
	## Plain painted boxes: {"frame", "size", "color"}
	var boxes: Array[Dictionary] = []
	var labels: Array[Dictionary] = []
	var dressed := false

	func fingerprint() -> String:
		return var_to_str([zone, year, title, wall, wall_color, roof, window, parts, boxes, labels])


static func era_for(year: int) -> StringName:
	for entry: Array in ERAS:
		if year < entry[1]:
			return entry[0]
	return MODERN


## District of a building: the tile's own, or whatever its land use suggests.
static func zone_for(result: Gen.AreaResult, item: RefCounted) -> StringName:
	if result.inputs.has("zone"):
		return StringName(result.inputs["zone"])
	if item.kind in [Layout.HOUSE, Layout.APARTMENTS, &""]:
		return Region.RESIDENTIAL
	return Region.COMMERCIAL


static func kind_for(zone: StringName, building: FoundationBuildingRecord, roll: float) -> StringName:
	var tall := building.floor_count >= 3
	var table := []
	match zone:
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


## Gives every building its age, materials and name.
static func assign(result: Gen.AreaResult, city: RefCounted) -> void:
	var region: Region = result.get_meta(&"region") if result.has_meta(&"region") else null
	var tile := Region.tile_at(result.rect.get_center())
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
		look.zone = zone_for(result, item)
		look.year = region.year_for(tile, item.building.stable_id) if region != null else rng.randi_range(1895, 2024)
		look.era = era_for(look.year)
		var home: bool = item.kind == Layout.HOUSE or (item.kind == Layout.APARTMENTS and look.zone == Region.RESIDENTIAL and item.building.floor_count < 3)
		var choices: Array = WALLS[&"house" if home else (Region.COMMERCIAL if look.zone == Region.RESIDENTIAL else look.zone)][look.era]
		var material: Array = choices[rng.randi_range(0, choices.size() - 1)]
		look.wall = material[0]
		look.wall_color = _pick(rng, material[1])
		look.trim = _pick(rng, TRIMS[look.era])
		look.roof_color = _pick(rng, ROOFS[look.era])
		look.window = WINDOWS[look.era]
		if home and item.building.footprint.size() == 4 and not (look.era == MODERN and rng.randf() < 0.6):
			look.roof = &"hip" if look.era in [INTERWAR, LATE] else &"gable"
			look.rise = {VICTORIAN: 1.0, INTERWAR: 0.75, MIDCENTURY: 0.42, LATE: 0.6, MODERN: 0.5}[look.era]
		else:
			look.parapet = {VICTORIAN: 0.8, INTERWAR: 1.1, MIDCENTURY: 0.35, LATE: 0.6, MODERN: 0.5}[look.era]
		if item.kind == &"" or home or item.kind == Layout.APARTMENTS:
			continue
		var names: Array = Array(CIVIC) if look.zone == Region.ADMINISTRATIVE and item.kind == Layout.OFFICE else SHOP_NAMES[item.kind]
		var first := 0 if look.zone == Region.ADMINISTRATIVE else rng.randi_range(0, names.size() - 1)
		for step in names.size():
			look.title = names[(first + step) % names.size()]
			if not used.has(look.title):
				break
		used[look.title] = true


## Fixes doors, signs, balconies, roof equipment and so on to a building whose windows are final.
static func dress(result: Gen.AreaResult, item: RefCounted, walls: Array[Dictionary]) -> void:
	var look: Look = item.look
	if look.dressed:
		return
	look.dressed = true
	var rng := _rng(result, item, "dress")
	var base: float = item.floor.elevation if item.floor != null else item.building.base_elevation
	var storey: float = item.building.floor_height
	for wall in walls:
		wall["base"] = base
		if wall["door"].has_area():
			_dress_front(item, look, wall, storey, rng)
		elif item.kind == Layout.WAREHOUSE:
			_add_roller_doors(look, wall, rng)
	if item.kind in [Layout.APARTMENTS, Layout.FLATS_OVER_SHOP] and item.building.floor_count >= 3 and look.era in [VICTORIAN, INTERWAR]:
		_add_fire_escape(item, look, walls, storey)
	if look.era in [VICTORIAN, INTERWAR] and look.roof == &"flat":
		_add_cornice(item, look, walls)
	if look.era in [MODERN, LATE, MIDCENTURY] and item.building.floor_count >= 3 and look.wall != "glass":
		_add_piers(item, look, walls)
	_dress_roof(item, look, base + item.building.height, rng)


# --- Walls

## Adds a kit piece with its back to the wall. `height` is above the ground floor.
static func _fix(look: Look, asset: StringName, wall: Dictionary, distance: float, height: float, scale := Vector3.ONE, gap := 0.02) -> void:
	var size: Vector3 = Kit.SIZES[asset] * scale
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * distance + out * (size.z * 0.5 + gap)
	_add(look, asset, Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"] + height, at.y)), scale)


static func _add(look: Look, asset: StringName, frame: Transform3D, scale := Vector3.ONE) -> void:
	look.parts.append({"asset": asset, "transform": frame, "scale": scale, "size": Kit.SIZES[asset] * scale, "id": StringName("part_%d" % look.parts.size())})


static func _text(look: Look, text: String, wall: Dictionary, distance: float, height: float, letter: float, color: Color, gap: float) -> void:
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * distance + out * gap
	look.labels.append({"text": text, "transform": Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"] + height, at.y)), "height": letter, "color": color})


static func _box(look: Look, wall: Dictionary, distance: float, height: float, size: Vector3, color: Color) -> void:
	var out: Vector2 = wall["out"]
	var at: Vector2 = wall["a"] + wall["along"] * distance + out * size.z * 0.5
	look.boxes.append({"frame": Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, wall["base"] + height + size.y * 0.5, at.y)), "size": size, "color": color})


static func _dress_front(item: RefCounted, look: Look, wall: Dictionary, storey: float, rng: RandomNumberGenerator) -> void:
	var door: Rect2 = wall["door"]
	var middle := door.get_center().x
	var length: float = wall["length"]
	var old := look.era in [VICTORIAN, INTERWAR]
	# Everything over the door has to fit on the wall it hangs on.
	var room := 2.0 * minf(middle, length - middle)
	match item.kind:
		Layout.HOUSE, &"":
			var cover := &"canopy_gable" if old else (&"canopy_glass" if look.era == MODERN else &"canopy_slab")
			_fix(look, cover, wall, middle, 2.5, Vector3(clampf(room / Kit.SIZES[cover].x, 0.6, 1.0), 1.0, 1.0))
			_add_lamps(look, wall, middle, door.size.x * 0.5 + 0.35, &"wall_lantern" if old else &"wall_cage")
		Layout.APARTMENTS:
			var cover := &"canopy_arched" if old else (&"canopy_glass" if look.era == MODERN else &"canopy_slab")
			_fix(look, cover, wall, middle, 2.5)
			_add_lamps(look, wall, middle, door.size.x * 0.5 + 0.5, &"wall_lantern" if old else &"wall_cage")
			_add_balconies(look, wall, storey, &"balcony_bars" if look.era in [VICTORIAN, INTERWAR, MIDCENTURY] else &"balcony_glass")
		Layout.SHOP, Layout.CAFE, Layout.FLATS_OVER_SHOP:
			var board := &"sign_framed" if look.era == VICTORIAN else (&"sign_lamps" if look.era in [INTERWAR, MIDCENTURY] else &"sign_plain")
			var wide := minf(room, 5.2)
			_fix(look, board, wall, middle, 2.5, Vector3(wide / Kit.SIZES[board].x, 0.95, 1.0))
			_text(look, look.title, wall, middle, 2.77, 0.36 * clampf(wide / (float(look.title.length()) * 0.24), 0.3, 1.0), Color("f7edd4"), 0.24 if board == &"sign_framed" else 0.17)
			for rect: Rect2 in wall["openings"]:
				if rect.position.y < storey and absf(rect.get_center().x - middle) > wide * 0.5 + 1.0:
					_fix(look, &"awning_sloped" if old else &"awning_scalloped", wall, rect.get_center().x, 2.36, Vector3(0.72, 1.0, 1.0))
			var symbol := &"blade_cup" if item.kind == Layout.CAFE else (&"blade_bag" if item.kind == Layout.SHOP else &"blade_plate")
			for side: float in [1.0, -1.0]:
				var spot := middle + side * (wide * 0.5 + 0.25)
				if spot > 0.3 and spot < length - 0.3 and not _blocked(wall, spot, 0.2, 3.3, 4.2):
					_fix(look, symbol, wall, spot, 3.3)
					break
			if item.kind == Layout.FLATS_OVER_SHOP:
				_add_balconies(look, wall, storey, &"balcony_bars")
		Layout.CLINIC:
			_fix(look, &"canopy_slab", wall, middle, 2.5)
			_fix(look, &"blade_cross", wall, clampf(middle + 1.7, 0.4, length - 0.4), 2.6)
			_text(look, look.title, wall, middle, 3.3, 0.3, look.trim, 0.06)
		Layout.WAREHOUSE:
			_fix(look, &"canopy_slab", wall, middle, 2.5)
			_add_lamps(look, wall, middle, door.size.x * 0.5 + 0.5, &"wall_cage")
			_text(look, look.title.to_upper(), wall, length * 0.5, item.building.height - 0.42, 0.5, look.trim, 0.06)
			_add_roller_doors(look, wall, rng)
		_:
			if look.zone == Region.ADMINISTRATIVE and room > 5.4 and look.era != MODERN:
				var porch := &"portico" if old else &"portico_square"
				var scale := 1.35 if item.building.floor_count > 1 else 0.95
				_fix(look, porch, wall, middle, 0.0, Vector3.ONE * scale)
				# Columns stand on blocks that reach the ground.
				var size: Vector3 = Kit.SIZES[porch] * scale
				for side: float in [-1.0, 1.0]:
					for share: float in [0.27, 0.5]:
						_box(look, wall, middle + side * share * 2.0 * (size.x * 0.5 - 0.23 * scale), -1.6, Vector3(0.36 * scale, 1.6, 0.4), look.wall_color.darkened(0.1))
						look.boxes[-1]["frame"].origin += Vector3(wall["out"].x, 0.0, wall["out"].y) * (size.z - 0.42 * scale)
				_text(look, look.title, wall, middle, size.y * 0.79, 0.34 * scale, Color("4a4438"), size.z + 0.06)
			elif look.era == MODERN:
				_fix(look, &"canopy_glass", wall, middle, 2.5, Vector3(minf(room / 2.1, 1.5), 1.0, 1.3))
				_text(look, look.title, wall, middle, 3.35, 0.34, look.trim, 0.06)
			else:
				_fix(look, &"canopy_arched" if old else &"canopy_slab", wall, middle, 2.5)
				_text(look, look.title, wall, middle, 3.3, 0.32, look.trim, 0.06)


static func _add_lamps(look: Look, wall: Dictionary, middle: float, reach: float, asset: StringName) -> void:
	for side: float in [-1.0, 1.0]:
		var spot := middle + side * reach
		if spot > 0.2 and spot < wall["length"] - 0.2 and not _blocked(wall, spot, 0.15, 1.7, 2.2):
			_fix(look, asset, wall, spot, 1.75)


static func _blocked(wall: Dictionary, x: float, half: float, low: float, high: float) -> bool:
	return wall["openings"].any(func(rect: Rect2) -> bool: return rect.position.x < x + half and rect.end.x > x - half and rect.position.y < high and rect.end.y > low)


static func _add_balconies(look: Look, wall: Dictionary, storey: float, asset: StringName) -> void:
	var taken: Array[Vector2] = []
	for rect: Rect2 in wall["openings"]:
		var level := floorf(rect.position.y / storey)
		var x := rect.get_center().x
		# Shop signs take the wall under the first upper windows.
		if level < 1.0 or x < 1.15 or x > wall["length"] - 1.15 or taken.any(func(other: Vector2) -> bool: return other.y == level and absf(other.x - x) < 2.4):
			continue
		taken.append(Vector2(x, level))
		_fix(look, asset, wall, x, level * storey + 0.02)


static func _add_roller_doors(look: Look, wall: Dictionary, rng: RandomNumberGenerator) -> void:
	var size: Vector3 = Kit.SIZES[&"roller_door"]
	var x := size.x * 0.5 + 0.8
	var placed := 0
	while x < wall["length"] - size.x * 0.5 - 0.8 and placed < 3:
		var door: Rect2 = wall["door"]
		if _blocked(wall, x, size.x * 0.5 + 0.1, 0.0, size.y) or (door.has_area() and absf(door.get_center().x - x) < size.x * 0.5 + 1.9):
			x += 0.5
			continue
		_fix(look, &"roller_door", wall, x, -0.15)
		placed += 1
		x += size.x + rng.randf_range(1.2, 4.0)


static func _add_fire_escape(item: RefCounted, look: Look, walls: Array[Dictionary], storey: float) -> void:
	for wall in walls:
		if wall["door"].has_area():
			continue
		for rect: Rect2 in wall["openings"]:
			var x := rect.get_center().x
			if rect.position.y < storey or rect.position.y > storey * 2.0 or x < 1.6 or x > wall["length"] - 1.6:
				continue
			for level in range(1, item.building.floor_count):
				_fix(look, &"fire_escape", wall, x, storey * float(level), Vector3(1.0, storey / 3.05, 1.0))
			return


static func _add_cornice(item: RefCounted, look: Look, walls: Array[Dictionary]) -> void:
	for wall in walls:
		var count := int(wall["length"] / 1.1)
		for index in count:
			_box(look, wall, (float(index) + 0.5) * wall["length"] / float(count), item.building.height - 0.5, Vector3(0.18, 0.36, 0.26), look.trim)


## Vertical ribs between window columns, over the full height.
static func _add_piers(item: RefCounted, look: Look, walls: Array[Dictionary]) -> void:
	for wall in walls:
		var count := int(wall["length"] / 4.0)
		for index in range(count + 1):
			var x: float = clampf(float(index) * wall["length"] / float(maxi(count, 1)), 0.15, wall["length"] - 0.15)
			if not _blocked(wall, x, 0.2, 0.0, item.building.height) and not (wall["door"].has_area() and absf(wall["door"].get_center().x - x) < 2.8):
				_box(look, wall, x, -0.1, Vector3(0.28, item.building.height + 0.1, 0.16), look.wall_color.darkened(0.12) if look.wall != "panel" else look.trim)


# --- Roofs

## Ridge ends and the matching corner order of a four-cornered pitched roof:
## {"corners": p0..p3 with p0-p1 and p2-p3 the long sides, "ridge": [near p0/p3, near p1/p2], "rise"}
static func roof_shape(look: Look, footprint: PackedVector2Array) -> Dictionary:
	var corners := Geometry2D.offset_polygon(footprint, 0.45, Geometry2D.JOIN_MITER)[0]
	if corners.size() != 4:
		corners = footprint.duplicate()
	if corners[0].distance_to(corners[1]) + corners[2].distance_to(corners[3]) < corners[1].distance_to(corners[2]) + corners[3].distance_to(corners[0]):
		corners = PackedVector2Array([corners[1], corners[2], corners[3], corners[0]])
	var from := (corners[0] + corners[3]) * 0.5
	var to := (corners[1] + corners[2]) * 0.5
	var short := (corners[0].distance_to(corners[3]) + corners[1].distance_to(corners[2])) * 0.5
	var inset := (to - from).normalized() * minf(short * 0.5, from.distance_to(to) * 0.42) if look.roof == &"hip" else Vector2.ZERO
	return {"corners": corners, "ridge": [from + inset, to - inset], "rise": minf(short * 0.5 * look.rise, 4.2)}


static func _dress_roof(item: RefCounted, look: Look, top: float, rng: RandomNumberGenerator) -> void:
	var footprint: PackedVector2Array = item.building.footprint
	if look.roof != &"flat":
		if look.era in [VICTORIAN, INTERWAR, MIDCENTURY]:
			var shape := roof_shape(look, footprint)
			var at: Vector2 = shape["ridge"][0].lerp(shape["ridge"][1], 0.2 if rng.randf() < 0.5 else 0.8)
			_add(look, &"chimney", Transform3D(Basis.IDENTITY, Vector3(at.x, top + shape["rise"] - 0.7, at.y)))
		return
	var wanted: Array[StringName] = []
	var floors: int = item.building.floor_count
	var old := look.era in [VICTORIAN, INTERWAR]
	if look.zone == Region.INDUSTRIAL:
		wanted.append_array([&"skylight_saw", &"skylight_saw", &"skylight_saw", &"roof_vent", &"roof_vent"] if old else [&"roof_vent", &"roof_vent", &"skylight", &"skylight", &"roof_unit_duct"])
		if old:
			wanted.push_front(&"smokestack")
		elif rng.randf() < 0.35:
			wanted.push_front(&"smokestack_steel")
	elif old:
		wanted.append_array([&"water_tank", &"chimney", &"roof_pipes", &"antenna"] if floors >= 4 else [&"chimney", &"roof_pipes"])
	else:
		wanted.append_array([&"roof_unit", &"roof_unit_duct", &"roof_pipes"])
		if floors >= 3:
			wanted.append_array([&"roof_unit", &"antenna_cell" if look.era == MODERN else &"antenna", &"skylight"])
	var scales := {&"smokestack": Vector3(1.5, 2.6, 1.5), &"smokestack_steel": Vector3(0.9, 1.8, 0.9), &"skylight_saw": Vector3(2.0, 1.8, 1.8), &"water_tank": Vector3.ONE * 1.1}
	var taken: Array[PackedVector2Array] = []
	var bounds: Rect2 = item.building.world_bounds
	var inner := Geometry2D.offset_polygon(footprint, -0.7)
	if inner.is_empty():
		return
	var yaw: float = -(footprint[1] - footprint[0]).angle()
	for asset in wanted:
		var scale: Vector3 = scales.get(asset, Vector3.ONE)
		for attempt in 10:
			var at := bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size
			var frame := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, top, at.y))
			var outline := Gen.box_corners_2d(frame, Kit.SIZES[asset] * scale, 0.2)
			if not Geometry2D.clip_polygons(outline, inner[0]).is_empty() or taken.any(func(other: PackedVector2Array) -> bool: return not Geometry2D.intersect_polygons(outline, other).is_empty()):
				continue
			taken.append(outline)
			_add(look, asset, frame, scale)
			break


static func _pick(rng: RandomNumberGenerator, colors: Array) -> Color:
	return Color(colors[rng.randi_range(0, colors.size() - 1)])


static func _rng(result: Gen.AreaResult, item: RefCounted, key: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_%s:%s" % [key, item.building.stable_id]))
	return rng
