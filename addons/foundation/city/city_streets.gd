extends RefCounted

## The street scene, planned one stretch at a time: a stretch is one side of a street between two
## junctions. Utility poles stand at both ends of a stretch and between them, so wires run along the
## street and never over a plot. Signals and signs belong to junctions, bus stops to avenues.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Site = preload("res://addons/foundation/city/city_site.gd")

const PATH_WIDTH := 2.4
const SIDEWALK_RISE := 0.09
## From the centre line: middle of the sidewalk, the pole line, parked cars.
const SIDEWALK := 4.18
const POLES := 3.74
## Narrows the crossarms, so the outer wires stay over the pavement and off the plots.
const ARMS := Vector3(0.66, 1.0, 1.0)
const KERB := 2.45
## From a junction to the first pole or lamp, measured along a street that crosses squarely.
const CORNER := 5.6
const POLE_SPAN := 32.0
const LAMP_SPAN := 28.0
const CARS: Array[StringName] = [&"car_saloon", &"car_hatch", &"car_estate", &"car_suv", &"car_van", &"car_pickup"]
## Older models that still turn up between the others, and a bus for the bus stops.
const CLASSICS: Array[StringName] = [&"classic_vehicle_tourer", &"classic_vehicle_roadster", &"classic_vehicle_delivery_van", &"classic_vehicle_fifties", &"classic_vehicle_camper"]
const BUS := &"classic_vehicle_city_bus"
const PAINT := Color(0.93, 0.9, 0.76)
const SIGN_TEXT := Color("f4f4ee")


## Centre lines as {"a", "b", "name", "avenue"}. Streets of a tile come with their city-wide names.
static func lines(result: Gen.AreaResult) -> Array[Dictionary]:
	if result.has_meta(&"streets"):
		return result.get_meta(&"streets")
	var out: Array[Dictionary] = []
	for edge: FoundationRoadEdge in Gen._sorted(result.world.get_road_edges()):
		var names := Region.AVENUES if edge.road_class == FoundationRoadEdge.CLASS_COLLECTOR else Region.STREETS
		var pick := posmod(hash(String(edge.stable_id)), names.size())
		while out.any(func(other: Dictionary) -> bool: return String(other["name"]).begins_with(names[pick])):
			pick = (pick + 1) % names.size()
		var last := edge.route_points[edge.route_points.size() - 1]
		out.append({
			"a": Vector2(edge.route_points[0].x, edge.route_points[0].z), "b": Vector2(last.x, last.z),
			"name": names[pick] + (" Avenue" if names == Region.AVENUES else " Street"), "avenue": names == Region.AVENUES,
		})
	return out


## The street at a point: {"name", "distance", "cross"}. `cross` is the other street at a junction,
## or empty. Returns an empty dictionary more than `reach` metres from any street.
static func street_at(streets: Array[Dictionary], point: Vector2, reach := 40.0) -> Dictionary:
	var name := ""
	var best := reach
	for street in streets:
		var distance := Geometry2D.get_closest_point_to_segment(point, street["a"], street["b"]).distance_to(point)
		if distance < best:
			best = distance
			name = street["name"]
	if name.is_empty():
		return {}
	var cross := ""
	for street in streets:
		if best < 9.0 and street["name"] != name and Geometry2D.get_closest_point_to_segment(point, street["a"], street["b"]).distance_to(point) < 9.0:
			cross = street["name"]
			break
	return {"name": name, "distance": best, "cross": cross}


static func plan(result: Gen.AreaResult, city: RefCounted, site: Site) -> void:
	var region: Region = result.get_meta(&"region") if result.has_meta(&"region") else null
	var zone := StringName(result.inputs.get("zone", String(Region.RESIDENTIAL)))
	var density := float(result.inputs.get("density", 0.5))
	var rng := RandomNumberGenerator.new()
	rng.seed = FoundationSeed.derive(result.world.metadata.seed, &"city_streetscape")
	var crossings: Array = []
	for index in city.lines.size():
		crossings.append(_junctions(city.lines, index))
	# Poles, signals and signs have fixed places, so they go first and everything else fits around them.
	for index in city.lines.size():
		if zone in [Region.RESIDENTIAL, Region.INDUSTRIAL] and District.level()["wires"]:
			_power_line(result, city, site, region, index, crossings[index])
	for index in city.lines.size():
		_junction_signs(result, city, site, index, crossings[index])
	var motor: bool = District.level()["motor"]
	for index in city.lines.size():
		var line: Dictionary = city.lines[index]
		var stops := _stretches(line, crossings[index])
		for sign: int in [-1, 1]:
			if motor:
				_bus_stop(result, site, line, stops, sign, density)
		for number in stops.size():
			for sign: int in [-1, 1]:
				_furnish_stretch(result, site, line, stops[number], sign, number, zone, density, rng)
	if zone != Region.RESIDENTIAL or region == null:
		_shop_fronts(city, site, rng)


# --- Junctions

## Crossings of one street, sorted along it: {"t", "other", "clear"}. `clear` is the distance from
## the junction at which the sidewalk corner starts.
static func _junctions(streets: Array[Dictionary], index: int) -> Array[Dictionary]:
	var a: Vector2 = streets[index]["a"]
	var b: Vector2 = streets[index]["b"]
	var along := (b - a).normalized()
	var found: Array[Dictionary] = []
	for other in streets.size():
		# A street that bends goes on as another line with its name.
		if other == index or streets[other]["name"] == streets[index]["name"]:
			continue
		var c: Vector2 = streets[other]["a"]
		var d: Vector2 = streets[other]["b"]
		var across := (d - c).normalized()
		var turn := absf(along.cross(across))
		if turn < 0.2:
			continue
		var near := Geometry2D.get_closest_points_between_segments(a, b, c, d)
		if near[0].distance_to(near[1]) < 0.6:
			var round: bool = streets[index].get("rounds", []).any(func(spot: Vector2) -> bool: return spot.distance_to(near[0]) < 1.0)
			found.append({"t": (near[0] - a).dot(along), "other": other, "round": round, "clear": Region.ROUND + 2.5 if round else CORNER + 4.5 * (1.0 / turn - 1.0) + 4.5 * absf(along.dot(across)) / turn})
	found.sort_custom(func(first: Dictionary, second: Dictionary) -> bool: return first["t"] < second["t"])
	return found


## Usable parts of a street between junctions: {"from", "to"} along it, corners already left out.
static func _stretches(line: Dictionary, junctions: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for index in range(junctions.size() - 1):
		var from: float = junctions[index]["t"] + junctions[index]["clear"]
		var to: float = junctions[index + 1]["t"] - junctions[index + 1]["clear"]
		if to - from > 10.0:
			out.append({"from": from, "to": to})
	return out


static func _junction_signs(result: Gen.AreaResult, city: RefCounted, site: Site, index: int, junctions: Array[Dictionary]) -> void:
	var line: Dictionary = city.lines[index]
	var a: Vector2 = line["a"]
	var length := a.distance_to(line["b"])
	var along: Vector2 = (line["b"] - a) / length
	var light: StringName = {Region.COMMERCIAL: &"traffic_light_mast", Region.INDUSTRIAL: &"traffic_light_twin", Region.RESIDENTIAL: &"traffic_light_post"}.get(StringName(result.inputs.get("zone", "")), &"traffic_light_mast")
	for junction in junctions:
		var other: Dictionary = city.lines[junction["other"]]
		var center := a + along * float(junction["t"])
		# Both directions of traffic arriving on this street, if it continues that way.
		for direction: Vector2 in [along, -along]:
			var arrives: float = junction["t"] if direction == along else length - float(junction["t"])
			if arrives < 20.0:
				continue
			var right := -direction.orthogonal()
			var stop := center - direction * (float(junction["clear"]) + 0.5)
			if not District.level()["motor"]:
				continue
			if other["avenue"] and not junction["round"]:
				if line["avenue"]:
					# The arm reaches from the kerb over the lane.
					site.put(light, stop + right * SIDEWALK, -direction, Vector3.ONE * 1.25, 0.05, SIDEWALK_RISE, 1)
				else:
					site.put(&"road_sign_stop", stop + right * SIDEWALK, -direction, Vector3.ONE, 0.05, SIDEWALK_RISE)
				# Crosswalk: bars along the direction of travel, laid out from the centre line.
				var bars := center - direction * (float(junction["clear"]) - 1.5)
				for step in range(-3, 4):
					var middle := bars + right * float(step)
					var half := right * 0.25
					site.paint(PackedVector2Array([middle - half - direction, middle + half - direction, middle + half + direction, middle - half + direction]), PAINT, 0.1)
			elif not line["avenue"] and index > int(junction["other"]):
				site.put(&"road_sign_yield", stop + right * SIDEWALK, -direction, Vector3.ONE, 0.05, SIDEWALK_RISE)
		if int(junction["other"]) > index:
			_name_sign(result, city, site, line, other, center, along, (other["b"] - other["a"]).normalized())


## One sign per junction, at the first free corner, with both names on both faces.
static func _name_sign(result: Gen.AreaResult, city: RefCounted, site: Site, line: Dictionary, other: Dictionary, center: Vector2, u: Vector2, v: Vector2) -> void:
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		# The corner of the two sidewalks, also when the streets meet at an angle.
		var at := center + (u * corner.x + v * corner.y) * SIDEWALK / absf(u.cross(v))
		if not result.rect.has_point(at) or not site.put(&"road_sign_street_name", at, u.orthogonal(), Vector3(1.0, 1.1, 1.0), 0.05, SIDEWALK_RISE):
			continue
		var base: float = city.street[-1]["transform"].origin.y
		for entry: Array in [[line["name"], u, "name_1"], [other["name"], v, "name_2"]]:
			for side: float in [-1.0, 1.0]:
				var out: Vector2 = entry[1].orthogonal() * side
				city.labels.append({
					"text": entry[0], "height": minf(0.13, 1.5 / float(String(entry[0]).length())), "color": SIGN_TEXT,
					"transform": Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x + out.x * 0.04, base + Kit.anchor(city.street[-1]["asset"], entry[2]).y * 1.1, at.y + out.y * 0.04)),
				})
		return


# --- Power: poles at every corner and evenly between, always on the same side of a street.

## The side with the poles, or zero when this street has none here. Neighbouring tiles share an
## avenue, so only the tile south or east of it carries the line.
static func _power_side(result: Gen.AreaResult, line: Dictionary) -> Vector2:
	var out: Vector2 = (line["b"] - line["a"]).normalized().orthogonal()
	if out.x + out.y < 0.0:
		out = -out
	var middle: Vector2 = (line["a"] + line["b"]) * 0.5 + out * 4.0
	return out if result.rect.has_point(middle) else Vector2.ZERO


static func _power_line(result: Gen.AreaResult, city: RefCounted, site: Site, region: Region, index: int, junctions: Array[Dictionary]) -> void:
	var line: Dictionary = city.lines[index]
	var out := _power_side(result, line)
	if out == Vector2.ZERO:
		return
	var a: Vector2 = line["a"]
	var along: Vector2 = (line["b"] - a).normalized()
	var previous := Vector3.INF
	for stretch in _stretches(line, junctions):
		var length: float = stretch["to"] - stretch["from"]
		var count := maxi(1, ceili(length / POLE_SPAN))
		for step in range(count + 1):
			var wanted: float = stretch["from"] + length * float(step) / float(count)
			for shift: float in [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, 3.2, -3.2, 4.8, -4.8, 6.4, -6.4]:
				# Corner poles may only move away from the junction.
				if (step == 0 and shift < 0.0) or (step == count and shift > 0.0):
					continue
				var at := a + along * (wanted + shift) + out * POLES
				if site.put(&"utility_pole_none" if step == 0 or step == count else (&"utility_pole_transformer" if step == 1 else &"utility_pole_lamp"), at, along, ARMS, 0.05, SIDEWALK_RISE, 1):
					var top := Vector3(at.x, site.height(at), at.y)
					if previous.is_finite():
						_string_wires(city, previous, top, out)
					previous = top
					break
	if region == null or not previous.is_finite():
		return
	# Around a bend to the first pole of the other half.
	for other in city.lines:
		if other["name"] == line["name"] and other["a"] == line["b"]:
			var first := _stretches(other, _junctions(city.lines, city.lines.find(other)))
			var beside := _power_side(result, other)
			if not first.is_empty() and beside != Vector2.ZERO:
				var landing: Vector2 = other["a"] + (other["b"] - other["a"]).normalized() * float(first[0]["from"]) + beside * POLES
				_string_wires(city, previous, Vector3(landing.x, site.height(landing), landing.y), out)
			return
	# Carry on into the next tile when the same street does.
	var forward := along if along.x + along.y > 0.0 or is_equal_approx(along.x, -along.y) and along.x > 0.0 else -along
	var edge: Vector2 = (line["b"] if forward == along else a).clamp(result.rect.position, result.rect.end)
	var inside := result.rect.grow(-0.1)
	if inside.has_point(edge):
		return
	if forward != along:
		var first := _stretches(line, junctions)
		if first.is_empty():
			return
		var start := a + along * float(first[0]["from"]) + out * POLES
		previous = Vector3(start.x, site.height(start), start.y)
	var next := Region.tile_at(edge + forward * 20.0)
	if not region.zone(next) in [Region.RESIDENTIAL, Region.INDUSTRIAL]:
		return
	for street in region.streets(next):
		if street["name"] == line["name"] and absf((street["b"] - street["a"]).normalized().dot(along)) > 0.99:
			var clear: float = Region.ROUND + 2.5 if line.get("rounds", []).any(func(spot: Vector2) -> bool: return spot.distance_to(edge) < 1.0) else CORNER
			var landing := edge + forward * clear + out * POLES
			_string_wires(city, previous, Vector3(landing.x, roundf(region.height_at(landing) * 4.0) / 4.0, landing.y), out)
			return


static func _string_wires(city: RefCounted, from: Vector3, to: Vector3, out: Vector2) -> void:
	var sag := from.distance_to(to) * 0.018
	for wire: String in ["wire_1", "wire_2", "wire_3", "wire_4"]:
		var tip := Kit.anchor(&"utility_pole_none", wire)
		var side := Vector3(out.x, 0.0, out.y) * tip.x * ARMS.x + Vector3.UP * (tip.y + SIDEWALK_RISE)
		var last := from + side
		for step in range(1, 7):
			var t := float(step) / 6.0
			var point := from.lerp(to, t) + side + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
			city.wires.append(last)
			city.wires.append(point)
			last = point


# --- Between the junctions

## At most one stop per side of an avenue and tile; outside the centre only on every second tile.
static func _bus_stop(result: Gen.AreaResult, site: Site, line: Dictionary, stretches: Array[Dictionary], sign: int, density: float) -> void:
	if not line["avenue"] or stretches.is_empty():
		return
	var a: Vector2 = line["a"]
	var along: Vector2 = (line["b"] - a).normalized()
	var out := along.orthogonal() * float(sign)
	var tile := Region.tile_at(result.rect.get_center())
	if density < 0.55 and posmod(tile.x + tile.y, 2) == 1:
		return
	# Just past the junction nearest the middle, so a waiting bus does not block the crossing.
	var stretch := stretches[stretches.size() / 2]
	var spot: float = stretch["from"] + 9.0
	while spot < stretch["to"] - 6.0:
		var at := a + along * spot
		var sheltered := density >= 0.45 and site.put(&"bus_shelter", at + out * 5.35, -out, Vector3.ONE, 0.3)
		if (sheltered or site.put(&"park_bench", at + out * SIDEWALK, -out, Vector3.ONE, 0.2, SIDEWALK_RISE)):
			site.put(&"road_sign_bus_stop", at + along * 3.0 + out * SIDEWALK, along, Vector3.ONE, 0.1, SIDEWALK_RISE)
			site.put(&"litter_bin", at - along * 2.6 + out * SIDEWALK, -out, Vector3.ONE, 0.1, SIDEWALK_RISE)
			if sign == (1 if posmod(tile.x, 2) == 0 else -1) and Kit.GROUPS.has(BUS):
				site.put(BUS, at + along * 3.0 + out * (KERB - 0.5), -along * float(sign), Vector3.ONE, 0.1, 0.06, 1)
			return
		spot += 4.0


static func _furnish_stretch(
	result: Gen.AreaResult, site: Site, line: Dictionary, stretch: Dictionary, sign: int, number: int, zone: StringName, density: float, rng: RandomNumberGenerator
) -> void:
	var a: Vector2 = line["a"]
	var along: Vector2 = (line["b"] - a).normalized()
	var out := along.orthogonal() * float(sign)
	var from: float = stretch["from"]
	var to: float = stretch["to"]
	var length := to - from
	var urban := zone in [Region.COMMERCIAL, Region.ADMINISTRATIVE]
	var walk := func(asset: StringName, along_at: float, facing := -out) -> bool:
		return site.put(asset, a + along * along_at + out * SIDEWALK, facing, Vector3.ONE, 0.1, SIDEWALK_RISE)
	# Lamps light the side without poles, or both sides in the centre, starting at the corners.
	if urban or _power_side(result, line).dot(out) < 0.5:
		var count := maxi(1, roundi(length / LAMP_SPAN))
		for step in range(count + 1):
			var at := from + length * float(step) / float(count)
			for shift: float in [0.0, 1.0, -1.0, 2.0, -2.0]:
				# The lamp's arm reaches along its own +x, over the road.
				if site.put(&"street_lamp", a + along * clampf(at + shift, from, to) + out * (SIDEWALK - 0.1), Vector2(-out.y, out.x), Vector3.ONE * (1.35 if District.level()["motor"] else 1.0), 0.05, SIDEWALK_RISE, 1):
					break
	if number % 2 == int(sign > 0) and length > 35.0:
		walk.call(&"fire_hydrant", from + 3.0)
	if urban and number % 3 == 0 and sign > 0:
		walk.call(&"post_box", to - 3.0)
		walk.call(&"news_box", to - 4.0)
	if line["avenue"] and number == 0 and length > 30.0 and District.level()["motor"]:
		# Speed limit for the traffic keeping right on this side.
		if walk.call(&"road_sign_round", from + 7.0 if sign > 0 else to - 7.0, along * -float(sign)):
			var sign_piece: Dictionary = site.city.street[-1]
			site.city.labels.append({"text": "50", "height": 0.3, "color": Color("22262a"), "transform": (sign_piece["transform"] as Transform3D).translated_local(Kit.anchor(&"road_sign_round", "sign_text") + Vector3(0.0, 0.0, 0.012))})
	if not urban and number % 2 == 0 and sign < 0:
		site.put(&"utility_box", a + along * (from + 5.0) + out * 5.4, -out, Vector3.ONE * 0.8, 0.1)
	# Trees, set back so their crowns clear the poles and wires.
	var trees: Array = {
		Region.COMMERCIAL: [[&"street_tree_grate", &"street_tree_box", &"street_tree_guard", &"street_tree_kerb"][posmod(int(result.world.metadata.seed), 4)], 14.0, 5.7, 0.95],
		Region.ADMINISTRATIVE: [[&"tree_columnar", &"tree_columnar", &"tree_palm"][posmod(int(result.world.metadata.seed), 3)], 11.0, 6.0, 0.95],
		Region.RESIDENTIAL: [[&"tree_round", &"tree_spreading"][posmod(int(result.world.metadata.seed), 2)], 17.0, 6.5, 0.95],
	}.get(zone, [])
	if not trees.is_empty():
		var at := from + 6.0
		while at < to - 5.0:
			site.put(trees[0], a + along * at + out * trees[2], out, Vector3.ONE * trees[3] * rng.randf_range(0.88, 1.12), 0.15)
			at += trees[1]
	# Parked cars keep to one side of local streets, so there is always a lane to drive.
	if not line["avenue"] and sign < 0 and length > 40.0 and rng.randf() < 0.06 and District.level()["motor"]:
		_road_works(site, a + along * (from + 14.0), along, out)
	if not line["avenue"] and sign > 0:
		var at := from + 7.0
		var share := 0.5 if urban else 0.16
		while at < to - 7.0:
			if urban:
				walk.call(&"parking_gear_meter", at + 2.6)
			if rng.randf() < share:
				site.put(car(rng), a + along * at + out * KERB, along, Vector3.ONE, 0.1, 0.06, 1)
			at += 6.0
	# Covers in the road, and drains at the kerb. They come last: cars may stand on neither.
	if sign > 0:
		for step in range(1, int(length / 34.0) + 1):
			site.put(&"street_plate_manhole", a + along * (from + 34.0 * float(step) - 9.0), along, Vector3.ONE, 0.0, 0.05, 1)
	for spot: float in [from + 1.0, to - 1.0]:
		site.put(&"street_plate_drain", a + along * spot + out * (Gen.ROAD_HALF_WIDTH - 0.5), out, Vector3.ONE, 0.0, 0.05, 1)
	if length > 24.0:
		site.put(&"street_plate_service", a + along * (from + length * 0.5) + out * SIDEWALK, along, Vector3.ONE, 0.0, SIDEWALK_RISE)


static func car(rng: RandomNumberGenerator) -> StringName:
	var classic := rng.randf() < 0.12 and Kit.GROUPS.has(CLASSICS[0])
	return CLASSICS[rng.randi_range(0, CLASSICS.size() - 1)] if classic else CARS[rng.randi_range(0, CARS.size() - 1)]


## A hole in the kerb lane, fenced off, with a warning sign before it.
static func _road_works(site: Site, start: Vector2, along: Vector2, out: Vector2) -> void:
	# Traffic on this side comes from the far end.
	var lane := start + out * (KERB - 0.1)
	if not site.is_free(PackedVector2Array([lane - out, lane + out * 0.8, lane + along * 11.0 + out * 0.8, lane + along * 11.0 - out]), 1):
		return
	if site.put(&"road_sign_diamond", start + along * 17.0 + out * SIDEWALK, along, Vector3.ONE, 0.05, SIDEWALK_RISE):
		site.city.labels.append({"text": "!", "height": 0.42, "color": Color("22262a"), "transform": (site.city.street[-1]["transform"] as Transform3D).translated_local(Kit.anchor(&"road_sign_diamond", "sign_text") + Vector3(0.0, 0.0, 0.012))})
	site.put(&"road_works_barricade", lane + along * 10.6, along, Vector3.ONE, 0.0, 0.06, 1)
	site.put(&"road_works_jersey", lane + along * 0.4, -along, Vector3.ONE, 0.0, 0.06, 1)
	for step in 5:
		site.put(&"road_works_cone" if step % 2 == 0 else &"road_works_drum", lane + along * (1.8 + 1.8 * float(step)) - out * 0.75, along, Vector3.ONE, 0.0, 0.06, 1)
	site.paint(PackedVector2Array([lane + along * 3.0 - out * 0.3, lane + along * 8.0 - out * 0.3, lane + along * 8.0 + out * 0.6, lane + along * 3.0 + out * 0.6]), Color.WHITE, 0.09, "ground_soil")


## Benches, planters and bicycle racks stand where people stop: beside doors open to the public.
static func _shop_fronts(city: RefCounted, site: Site, rng: RandomNumberGenerator) -> void:
	for item in city.enterable():
		if item.kind in [Layout.HOUSE, Layout.APARTMENTS, Layout.WAREHOUSE]:
			continue
		var door: Vector2 = (item.door_start + item.door_end) * 0.5
		var out: Vector2 = (item.street - door).normalized()
		var side := out.orthogonal()
		var kerb: Vector2 = item.street - out * SIDEWALK
		for sign: float in [-1.0, 1.0]:
			site.put(&"planter", door + out * 0.75 + side * sign * 2.1, out, Vector3.ONE, 0.05)
		if rng.randf() < 0.4:
			var sign := 1.0 if rng.randf() < 0.5 else -1.0
			site.put(&"park_bench", kerb + side * sign * 2.6, -out, Vector3.ONE, 0.1, SIDEWALK_RISE)
			site.put(&"litter_bin", kerb + side * sign * 4.1, -out, Vector3.ONE, 0.1, SIDEWALK_RISE)
		if rng.randf() < 0.3:
			site.put(&"bike_rack", door + out * 1.0 + side * 4.2, out, Vector3.ONE, 0.1)


## Ground that has to stay free: every open building's ramp and its walk from the street.
static func paths(city: RefCounted) -> Array[PackedVector2Array]:
	var polygons: Array[PackedVector2Array] = []
	for item in city.enterable():
		polygons.append(Gen.ramp_footprint(item.ramp, 1.5))
		var bottom := Vector2(item.ramp["bottom"].x, item.ramp["bottom"].z)
		var side: Vector2 = (item.street - bottom).normalized().orthogonal() * PATH_WIDTH * 0.5
		# A step beyond, so nothing parks where it meets the road.
		var end: Vector2 = item.street + (item.street - bottom).normalized()
		polygons.append(PackedVector2Array([bottom - side, end - side, end + side, bottom + side]))
	return polygons
