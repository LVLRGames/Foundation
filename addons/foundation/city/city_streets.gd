extends RefCounted

## The street scene, planned one stretch at a time: a stretch is one side of a street between two
## junctions. Lamps, poles, trees and signs stand in a strip along the kerb, so the rest of the pavement stays
## free. Signals and signs belong to junctions, bus stops to avenues.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")
const Site = preload("res://addons/foundation/city/city_site.gd")

const PATH_WIDTH := 2.4
## From the kerb: the strip with lamps and signs, the pole line, and the middle of parked cars.
const STRIP := 0.6
const POLES := 0.4
const PARKED := 1.1
## Narrows the crossarms, so the outer wires stay over the pavement and off the plots.
const ARMS := Vector3(0.66, 1.0, 1.0)
const POLE_SPAN := 32.0
const LAMP_SPAN := 28.0
## Along a street, from the kerb line of the one it meets: the zebra crossing behind the round of the corner,
## the stop line behind that, and where the stretch begins.
const ZEBRA := Vector2(3.2, 5.7)
const STOP := 6.5
const CLEAR := 7.2
const CARS: Array[StringName] = [&"car_saloon", &"car_hatch", &"car_estate", &"car_suv", &"car_van", &"car_pickup"]
## Older models that still turn up between the others, and a bus for the bus stops.
const CLASSICS: Array[StringName] = [&"classic_vehicle_tourer", &"classic_vehicle_roadster", &"classic_vehicle_delivery_van", &"classic_vehicle_fifties", &"classic_vehicle_camper"]
const BUS := &"classic_vehicle_city_bus"
const PAINT := Color(0.93, 0.9, 0.76)
const YELLOW := Color("d8a63c")
const SIGN_TEXT := Color("f4f4ee")


## A street from one end to the other, however many bends it has. Distances along it start at its first point.
class Route:
	extends RefCounted
	## What its lines have in common: "name", "kind", "avenue", "half", "walk", "one_way".
	var line: Dictionary
	var points := PackedVector2Array()
	var marks := PackedFloat32Array([0.0])
	var half: float
	var walk: float
	## Stretches under a flyover, and which parts of them its ramps take, as distances along the street.
	var flights: Array[Vector2] = []
	var ramps: Array[Vector2] = []

	func _init(first: Dictionary) -> void:
		line = first
		half = Roads.half(first)
		walk = Roads.walk(first)
		points = PackedVector2Array([first["a"], first["b"]])
		marks.append(points[0].distance_to(points[1]))

	func add(point: Vector2) -> void:
		marks.append(marks[-1] + points[-1].distance_to(point))
		points.append(point)

	func length() -> float:
		return marks[-1]

	func is_under(t: float) -> bool:
		return flights.any(func(flight: Vector2) -> bool: return t > flight.x and t < flight.y)

	func _part(t: float) -> int:
		return clampi(marks.bsearch(t, false) - 1, 0, points.size() - 2)

	func along(t: float) -> Vector2:
		var part := _part(t)
		return (points[part + 1] - points[part]).normalized()

	## A point beside the street, `side` metres to the right of its centre line when looking along it.
	func at(t: float, side := 0.0) -> Vector2:
		var part := _part(t)
		var run := (points[part + 1] - points[part]).normalized()
		return points[part] + run * (t - marks[part]) - run.orthogonal() * side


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


static func routes(streets: Array[Dictionary]) -> Array[Route]:
	var out: Array[Route] = []
	for street in streets:
		if not out.is_empty() and out[-1].line["name"] == street["name"] and out[-1].line.get("kind") == street.get("kind") and out[-1].points[-1].distance_to(street["a"]) < 0.01:
			out[-1].add(street["b"])
		else:
			out.append(Route.new(street))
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
	var ways := routes(city.lines)
	var crossings: Array = []
	for index in ways.size():
		crossings.append(_junctions(ways, index))
	# Crossings are kept free first. Poles, signals and signs have fixed places, and everything else fits around them.
	var motor: bool = District.level()["motor"]
	if region != null:
		city.flyovers = region.flyovers(Region.tile_at(result.rect.get_center()))
		for fly: Dictionary in city.flyovers:
			_flyover(result, site, ways, fly)
	if motor:
		for index in ways.size():
			if ways[index].line.get("kind") == &"highway" and region != null:
				_gantries(result, site, region, ways, index, crossings[index])
			_mark(city, site, ways, index, crossings[index], zone)
	for index in ways.size():
		if zone in [Region.RESIDENTIAL, Region.INDUSTRIAL] and District.level()["wires"]:
			_power_line(result, city, site, region, ways, index, crossings)
	for index in ways.size():
		_junction_signs(result, city, site, ways, index, crossings[index])
	for index in ways.size():
		var way := ways[index]
		if way.line.get("kind") == &"path":
			_close_path(site, way, motor)
			continue
		var stops := _stretches(way, crossings[index])
		for sign: int in [-1, 1]:
			if motor:
				_bus_stop(result, site, way, stops, sign, density)
		if way.line.get("kind") == &"highway":
			_medians(result, site, way, stops)
		for number in stops.size():
			for sign: int in [-1, 1]:
				_furnish_stretch(result, site, way, stops[number], sign, number, zone, density, rng)
	if zone != Region.RESIDENTIAL or region == null:
		_shop_fronts(city, site, rng)


# --- Junctions

## Crossings of one street, sorted along it: {"t", "other", "along", "round", "edge", "clear"}. `along` is the way
## the other street goes there, `edge` the distance from the junction to the kerb line of the other street, and
## `clear` where the stretch begins.
static func _junctions(ways: Array[Route], index: int) -> Array[Dictionary]:
	var way := ways[index]
	var found: Array[Dictionary] = []
	for other in ways.size():
		# A street that goes on across the river is another one with its name.
		if other == index or ways[other].line["name"] == way.line["name"]:
			continue
		for part in way.points.size() - 1:
			for part_ in ways[other].points.size() - 1:
				var a := way.points[part]
				var b := way.points[part + 1]
				var c := ways[other].points[part_]
				var d := ways[other].points[part_ + 1]
				var along := (b - a).normalized()
				var across := (d - c).normalized()
				var turn := absf(along.cross(across))
				if turn < 0.2:
					continue
				var near := Geometry2D.get_closest_points_between_segments(a, b, c, d)
				var t := way.marks[part] + (near[0] - a).dot(along)
				if near[0].distance_to(near[1]) > 1.1 or found.any(func(junction: Dictionary) -> bool: return junction["other"] == other and absf(junction["t"] - t) < 3.0):
					continue
				var round: bool = way.line.get("rounds", []).any(func(spot: Vector2) -> bool: return spot.distance_to(near[0]) < 1.0)
				var edge := Region.ROUND if round else (ways[other].half + way.half * absf(along.dot(across))) / turn
				found.append({"t": t, "other": other, "along": across, "round": round, "edge": edge, "clear": edge + (CLEAR if ways[other].line.get("kind") != &"path" else 1.5)})
	found.sort_custom(func(first: Dictionary, second: Dictionary) -> bool: return first["t"] < second["t"])
	return found


## Usable parts of a street between junctions: {"from", "to"} along it, corners already left out. A dead end
## is usable up to its turning circle.
static func _stretches(way: Route, junctions: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var from := Roads.TURN + 2.0
	for junction in junctions + ([{"t": way.length(), "clear": Roads.TURN + 2.0}] as Array[Dictionary]):
		var to: float = junction["t"] - junction["clear"]
		if to - from > 8.0:
			out.append({"from": from, "to": to})
		from = junction["t"] + junction["clear"]
	return out


## Whether a street goes on in a direction from a junction, far enough to matter.
static func _arrives(way: Route, junction: Dictionary, sign: float) -> bool:
	return (junction["t"] if sign > 0.0 else way.length() - float(junction["t"])) > 20.0


## What is painted on the road, and the dropped kerbs at its crossings.
static func _mark(city: RefCounted, site: Site, ways: Array[Route], index: int, junctions: Array[Dictionary], zone: StringName) -> void:
	var way := ways[index]
	if way.line.get("kind") == &"path":
		return
	var one_way: int = way.line.get("one_way", 0)
	var paint := func(from: float, to: float, side: float, width: float, color: Color) -> void:
		var steps := maxi(1, ceili((to - from) / Roads.LONGEST))
		for step in steps:
			var p := lerpf(from, to, float(step) / steps)
			var q := lerpf(from, to, float(step + 1) / steps)
			city.marks.append([PackedVector2Array([way.at(p + 0.001, side - width * 0.5), way.at(q - 0.001, side - width * 0.5), way.at(q - 0.001, side + width * 0.5), way.at(p + 0.001, side + width * 0.5)]), color])
	var ends: Array[float] = [Roads.TURN if not way.line.get("open", false) else 0.0]
	for junction in junctions:
		var other := ways[junction["other"]]
		if other.line.get("kind") == &"path":
			continue
		var edge: float = junction["edge"]
		var walked: bool = not junction["round"] and not way.ramps.any(func(ramp: Vector2) -> bool: return junction["t"] > ramp.x - 6.0 and junction["t"] < ramp.y + 6.0) and (other.line["avenue"] or way.line["avenue"] or zone in [Region.COMMERCIAL, Region.ADMINISTRATIVE])
		for sign: float in [1.0, -1.0]:
			if not _arrives(way, junction, sign):
				continue
			if walked:
				# Bars along the way the cars go.
				var bars := maxi(3, int((way.half * 2.0 - 0.6) / 1.1))
				for bar in bars:
					var side := (bar - (bars - 1) * 0.5) * 1.1
					paint.call(junction["t"] - sign * (edge + (ZEBRA.y if sign > 0.0 else ZEBRA.x)), junction["t"] - sign * (edge + (ZEBRA.x if sign > 0.0 else ZEBRA.y)), side, 0.55, PAINT)
				var middle: float = junction["t"] - sign * (edge + (ZEBRA.x + ZEBRA.y) * 0.5)
				var run := way.along(middle)
				for side: float in [-1.0, 1.0]:
					city.drops.append({"at": way.at(middle, side * way.half), "out": -run.orthogonal() * side, "half": (ZEBRA.y - ZEBRA.x) * 0.5, "color": Color("cca96e") if zone in [Region.COMMERCIAL, Region.ADMINISTRATIVE] else Color(0.72, 0.72, 0.7)})
				# Nothing parks on a crossing or stands in front of it.
				site.block(PackedVector2Array([way.at(middle - 1.6, -way.half - 1.6), way.at(middle + 1.6, -way.half - 1.6), way.at(middle + 1.6, way.half + 1.6), way.at(middle - 1.6, way.half + 1.6)]))
			# Traffic keeps to the right, and stops where the other street goes first.
			if (other.line["avenue"] or index > int(junction["other"])) and not junction["round"] and one_way != -int(sign):
				var stop: float = junction["t"] - sign * (edge + (STOP if walked else 1.2))
				var from := -way.half + 0.25 if one_way != 0 else 0.15 if sign > 0.0 else -way.half + 0.25
				var to := way.half - 0.25 if one_way != 0 or sign > 0.0 else -0.15
				paint.call(stop - 0.2, stop + 0.2, (from + to) * 0.5, to - from, PAINT)
		var clear: float = edge + (STOP if walked else 1.5)
		ends.append(maxf(junction["t"] - clear, 0.0))
		ends.append(junction["t"] + clear)
	ends.append(way.length() - (Roads.TURN if not way.line.get("open", false) else 0.0))
	for number in range(0, ends.size() - 1, 2):
		var from := ends[number]
		var to := ends[number + 1]
		if to - from < 6.0:
			continue
		if one_way != 0:
			# An arrow now and then, and no line in the middle.
			for step in maxi(1, int((to - from) / 40.0)):
				var tip := lerpf(from, to, (step + 0.5) / maxi(1, int((to - from) / 40.0)))
				paint.call(tip - 1.4, tip + 1.4, 0.0, 0.16, PAINT)
				var head := PackedVector2Array([way.at(tip + one_way * 2.6, 0.0), way.at(tip + one_way * 1.2, 0.55), way.at(tip + one_way * 1.2, -0.55)])
				city.marks.append([head, PAINT])
			continue
		if way.line.get("kind") == &"highway":
			pass
		elif way.line["avenue"]:
			for side: float in [-0.13, 0.13]:
				paint.call(from, to, side, 0.11, YELLOW)
		var lanes: Array[float] = [0.0]
		if way.line.get("kind") == &"highway":
			lanes = [-4.2, 4.2]
		elif way.half > 5.0:
			lanes = [-3.1, 3.1]
		elif way.line["avenue"]:
			lanes = []
		var count := int((to - from) / 6.0)
		for step in count:
			var start := from + (to - from) * (step + 0.25) / count
			for side in lanes if not way.is_under(start) else []:
				paint.call(start, start + 3.0, side, 0.13, PAINT)


static func _junction_signs(result: Gen.AreaResult, city: RefCounted, site: Site, ways: Array[Route], index: int, junctions: Array[Dictionary]) -> void:
	var way := ways[index]
	var kind: String = {Region.COMMERCIAL: "traffic_light_mast", Region.INDUSTRIAL: "traffic_light_twin", Region.RESIDENTIAL: "traffic_light_post"}.get(StringName(result.inputs.get("zone", "")), "traffic_light_mast")
	if way.line.get("kind") == &"path":
		return
	for junction in junctions:
		var other := ways[junction["other"]]
		if other.line.get("kind") == &"path":
			continue
		var one_way: int = way.line.get("one_way", 0)
		# Both directions of traffic arriving on this street, if it continues that way.
		for sign: float in [1.0, -1.0]:
			if not _arrives(way, junction, sign) or not District.level()["motor"] or junction["round"]:
				continue
			var near: float = junction["t"] - sign * (float(junction["edge"]) + 1.9)
			var before: float = junction["t"] - sign * (float(junction["edge"]) + STOP + 0.4)
			var run := way.along(near) * sign
			# At the kerb on the right.
			var side := sign * (way.half + STRIP)
			if one_way == -int(sign):
				continue
			if other.line["avenue"] and way.line["avenue"]:
				# One street has green when the other has red. The arm reaches from the kerb over the lane.
				var light := kind + ("_green" if absf(run.x) > absf(run.y) else "")
				site.put(StringName(light), way.at(near, side), -run, Vector3.ONE * 1.25, 0.05, Roads.TOP, 1)
				site.put(&"walk_signal_wait" if light.ends_with("_green") else &"walk_signal_go", way.at(before, -side), run, Vector3.ONE, 0.05, Roads.TOP, 1)
			elif other.line["avenue"]:
				if site.put(&"road_sign_stop", way.at(before, side), -run, Vector3.ONE, 0.05, Roads.TOP):
					var plate: Dictionary = city.street[-1]
					city.labels.append({"text": "STOP", "height": 0.2, "room": 0.56, "color": SIGN_TEXT, "transform": (plate["transform"] as Transform3D).translated_local(Vector3(0.0, 2.19, 0.08))})
			elif not way.line["avenue"] and index > int(junction["other"]):
				site.put(&"road_sign_yield", way.at(before, side), -run, Vector3.ONE, 0.05, Roads.TOP)
		if int(junction["other"]) > index:
			_name_sign(result, city, site, way, other, way.at(junction["t"]), way.along(junction["t"]), junction["along"])


## One sign per junction, at the first free corner, with both names on both faces.
static func _name_sign(result: Gen.AreaResult, city: RefCounted, site: Site, way: Route, other: Route, center: Vector2, u: Vector2, v: Vector2) -> void:
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		# The corner of the two pavements, also when the streets meet at an angle.
		var at := center + (u * corner.x * (other.half + 1.25) + v * corner.y * (way.half + 1.25)) / absf(u.cross(v))
		if not result.rect.has_point(at) or not site.put(&"road_sign_street_name", at, u.orthogonal(), Vector3(1.0, 1.1, 1.0), 0.05, Roads.TOP):
			continue
		var base: float = city.street[-1]["transform"].origin.y
		for entry: Array in [[way.line["name"], u, "name_1"], [other.line["name"], v, "name_2"]]:
			for side: float in [-1.0, 1.0]:
				var out: Vector2 = entry[1].orthogonal() * side
				city.labels.append({
					"text": entry[0], "height": 0.12, "room": 0.98, "color": SIGN_TEXT,
					"transform": Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x + out.x * 0.04, base + Kit.anchor(city.street[-1]["asset"], entry[2]).y * 1.1, at.y + out.y * 0.04)),
				})
		return


# --- Power: poles at every corner and evenly between, always on the same side of a street.

## The side with the poles, 1 for the right, or 0 when this street has none here. Neighbouring tiles share an
## avenue, so only the tile south or east of it carries the line.
static func _power_side(result: Gen.AreaResult, way: Route) -> int:
	if way.line.get("kind") == &"path":
		return 0
	var right := -(way.points[-1] - way.points[0]).orthogonal()
	var side := 1 if right.x + right.y >= 0.0 else -1
	return side if result.rect.has_point(way.at(way.length() * 0.5, side * (way.half + 1.0))) else 0


static func _power_line(result: Gen.AreaResult, city: RefCounted, site: Site, region: Region, ways: Array[Route], index: int, crossings: Array) -> void:
	var way := ways[index]
	var side := _power_side(result, way)
	if side == 0:
		return
	var away := side * (way.half + POLES)
	var previous := Vector3.INF
	var first := Vector3.INF
	for stretch in _stretches(way, crossings[index]):
		var length: float = stretch["to"] - stretch["from"]
		var count := maxi(1, ceili(length / POLE_SPAN))
		for step in range(count + 1):
			var wanted: float = stretch["from"] + length * float(step) / float(count)
			for shift: float in [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, 3.2, -3.2, 4.8, -4.8, 6.4, -6.4]:
				# Corner poles may only move away from the junction.
				if (step == 0 and shift < 0.0) or (step == count and shift > 0.0):
					continue
				var at := way.at(wanted + shift, away)
				if site.put(&"utility_pole_none" if step == 0 or step == count else (&"utility_pole_transformer" if step == 1 else &"utility_pole_lamp"), at, way.along(wanted), ARMS, 0.05, Roads.TOP, 1):
					var top := Vector3(at.x, site.height(at), at.y)
					if previous.is_finite():
						_string_wires(city, previous, top, -way.along(wanted).orthogonal() * side)
					else:
						first = top
					previous = top
					break
	if region == null or not previous.is_finite():
		return
	# Carry on into the next tile when the same street does.
	var forward := (way.points[-1] - way.points[0]).normalized()
	var ahead := forward.x + forward.y > 0.0 or is_equal_approx(forward.x, -forward.y) and forward.x > 0.0
	var edge := (way.points[-1] if ahead else way.points[0]).clamp(result.rect.position, result.rect.end)
	if not ahead:
		forward = -forward
		previous = first
	if result.rect.grow(-0.1).has_point(edge):
		return
	var next := Region.tile_at(edge + forward * 20.0)
	if not region.zone(next) in [Region.RESIDENTIAL, Region.INDUSTRIAL]:
		return
	for other in routes(region.streets(next)):
		if other.line["name"] != way.line["name"] or other.line.get("kind") == &"path" or absf(other.along(other.length() * 0.5).dot(forward)) < 0.99:
			continue
		# The first pole over there stands as far from the junction as the last one here.
		var last: float = crossings[index][-1 if ahead else 0]["clear"] if not crossings[index].is_empty() else CLEAR
		var out := Vector2(-forward.y, forward.x) if (Vector2(-forward.y, forward.x)).dot(Vector2.ONE) >= 0.0 else Vector2(forward.y, -forward.x)
		var landing := edge + forward * last + out * absf(away)
		_string_wires(city, previous, Vector3(landing.x, region.height_at(landing), landing.y), out)
		return


static func _string_wires(city: RefCounted, from: Vector3, to: Vector3, out: Vector2) -> void:
	var sag := from.distance_to(to) * 0.018
	for wire: String in ["wire_1", "wire_2", "wire_3", "wire_4"]:
		var tip := Kit.anchor(&"utility_pole_none", wire)
		var side := Vector3(out.x, 0.0, out.y) * tip.x * ARMS.x + Vector3.UP * (tip.y + Roads.TOP)
		var last := from + side
		for step in range(1, 7):
			var t := float(step) / 6.0
			var point := from.lerp(to, t) + side + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
			city.wires.append(last)
			city.wires.append(point)
			last = point


# --- Between the junctions

## At most one stop per side of an avenue and tile; outside the centre only on every second tile.
static func _bus_stop(result: Gen.AreaResult, site: Site, way: Route, stretches: Array[Dictionary], sign: int, density: float) -> void:
	if not way.line["avenue"] or stretches.is_empty():
		return
	var tile := Region.tile_at(result.rect.get_center())
	if density < 0.55 and posmod(tile.x + tile.y, 2) == 1:
		return
	# Just past the junction nearest the middle, so a waiting bus does not block the crossing.
	var stretch := stretches[stretches.size() / 2]
	var spot: float = stretch["from"] + 6.0
	while spot < stretch["to"] - 6.0:
		var run := way.along(spot)
		var out := -run.orthogonal() * sign
		# The shelter looks at the road from the back of the pavement, or stands at the kerb where that is narrow.
		var sheltered := density >= 0.45 and way.walk > 2.4 and site.put(&"bus_shelter", way.at(spot, sign * (way.half + way.walk - 0.85)), -out, Vector3.ONE, 0.05, Roads.TOP)
		if sheltered or site.put(&"park_bench", way.at(spot, sign * (way.half + STRIP)), -out, Vector3.ONE, 0.2, Roads.TOP):
			site.put(&"road_sign_bus_stop", way.at(spot + 3.0, sign * (way.half + STRIP)), run, Vector3.ONE, 0.1, Roads.TOP)
			site.put(&"litter_bin", way.at(spot - 2.8, sign * (way.half + STRIP)), -out, Vector3.ONE, 0.1, Roads.TOP)
			if sign == (1 if posmod(tile.x, 2) == 0 else -1) and Kit.GROUPS.has(BUS):
				site.put(BUS, way.at(spot + 3.0, sign * (way.half - 1.6)), run * float(sign), Vector3.ONE, 0.1, Roads.level(result), 1)
			return
		spot += 4.0


## The strip between the two halves of a highway, planted, with a post at both ends.
static func _medians(result: Gen.AreaResult, site: Site, way: Route, stretches: Array[Dictionary]) -> void:
	for stretch in stretches:
		var parts: Array[Vector2] = [Vector2(stretch["from"], stretch["to"])]
		for flight in way.flights:
			var rest: Array[Vector2] = []
			for part in parts:
				rest.append(Vector2(part.x, minf(part.y, flight.x - 3.0)))
				rest.append(Vector2(maxf(part.x, flight.y + 3.0), part.y))
			parts = rest
		for part in parts:
			var count := int(part.y - part.x)
			for step in count if count >= 6 else 0:
				var spot := (part.x + part.y - count) * 0.5 + step + 0.5
				var across := way.along(spot).orthogonal()
				var end := step == 0 or step == count - 1
				_straddle(result, site, &"median_end" if end else &"median_plain" if step % 12 == 6 else &"median_planted", way.at(spot), across * (-1.0 if step == count - 1 else 1.0), Roads.level(result))


## Stands something on the line between two tiles. Both keep the ground free and one of them has it.
static func _straddle(result: Gen.AreaResult, site: Site, name: StringName, at: Vector2, facing: Vector2, lift: float, scale := Vector3.ONE, whole := true) -> bool:
	var asset := Kit.one_of(name, hash(Vector2i(at)), site.age, site.style)
	if asset.is_empty():
		return false
	var frame := Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(at.x, site.height(at.clamp(result.rect.position, result.rect.end)) + lift, at.y))
	if whole:
		site.block(Gen.box_corners_2d(frame, Kit.SIZES[asset] * scale))
	var own := Region.tile_at(at) == Region.tile_at(result.rect.get_center())
	if own:
		site.city.street.append({"asset": asset, "transform": frame, "scale": scale, "size": Kit.SIZES[asset] * scale, "id": StringName("out_%d_%s" % [site.city.street.size(), asset])})
	return own


## Piers and parapets of a flyover, and the ground it takes.
static func _flyover(result: Gen.AreaResult, site: Site, ways: Array[Route], fly: Dictionary) -> void:
	var along: Vector2 = fly["along"]
	var flat: float = fly["half"] + Roads.FLY_FLAT
	var far := flat + Roads.FLY_RAMP
	for way in ways:
		var t := (fly["at"] - way.points[0] as Vector2).dot(way.along(0.0))
		if way.line.get("kind") == &"highway" and absf(way.along(0.0).dot(along)) > 0.99 and way.at(t).distance_to(fly["at"]) < 1.0:
			way.flights.append(Vector2(t - far, t + far))
			way.ramps.append(Vector2(t - far, t - flat))
			way.ramps.append(Vector2(t + flat, t + far))
	for end: float in [-1.0, 1.0]:
		var side := along.orthogonal() * Roads.FLY
		var near: Vector2 = fly["at"] + along * end * flat
		var foot: Vector2 = fly["at"] + along * end * far
		site.block(PackedVector2Array([near - side, foot - side, foot + side, near + side]))
		if not result.rect.grow(0.5).has_point(fly["at"] + along * end * 10.0):
			continue
		var pier: float = fly["half"] + 1.4
		var high := Roads.fly_height(result, fly, end, 0.0) - Roads.FLY_SLAB
		var under: Vector2 = fly["at"] + along * end * pier
		var deep := high - site.height(under.clamp(result.rect.position, result.rect.end)) + 0.3
		if _straddle(result, site, &"overpass_pier", under, -along.orthogonal(), 0.0, Vector3(1.0, deep / 6.0, 1.0)):
			site.city.street[-1]["transform"].origin.y = high
		for sign: float in [-1.0, 1.0]:
			var out := along.orthogonal() * sign
			var lengths := roundi(far / 4.0)
			for index in lengths:
				var a := far * index / lengths
				var b := far * (index + 1) / lengths
				var middle: Vector2 = fly["at"] + along * end * (a + b) * 0.5 + out * Roads.FLY
				if not result.rect.has_point(middle):
					continue
				var drop := Roads.fly_height(result, fly, end, b) - Roads.fly_height(result, fly, end, a)
				var asset := Kit.one_of(&"overpass_side", index)
				if asset.is_empty():
					continue
				var front := Vector3(out.x, 0.0, out.y)
				var right := Vector3.UP.cross(front)
				var way := Vector3(along.x, 0.0, along.y) * end
				var run := (right + Vector3.UP * (drop / (b - a)) * right.dot(way)).normalized()
				var scale := Vector3(Vector2(b - a, drop).length() / 4.0, 1.0, 1.0)
				site.city.street.append({"asset": asset, "transform": Transform3D(Basis(run, front.cross(run), front), Vector3(middle.x, (Roads.fly_height(result, fly, end, a) + Roads.fly_height(result, fly, end, b)) * 0.5, middle.y)),
					"scale": scale, "size": Kit.SIZES[asset] * scale, "id": StringName("out_%d_%s" % [site.city.street.size(), asset])})


## A sign over the whole highway before each great crossing: the street that comes, and the district behind it.
static func _gantries(result: Gen.AreaResult, site: Site, region: Region, ways: Array[Route], index: int, junctions: Array[Dictionary]) -> void:
	var way := ways[index]
	for junction in junctions:
		var other := ways[junction["other"]]
		if not other.line["avenue"]:
			continue
		for sign: float in [1.0, -1.0]:
			var t: float = junction["t"] - sign * 76.0
			if t < 20.0 or t > way.length() - 20.0 or region.is_water(way.at(t)):
				continue
			var run := way.along(t) * sign
			var wide := (way.half + 0.5) / 7.3
			for side: float in [-1.0, 1.0]:
				site.block(PackedVector2Array([way.at(t - 0.5, side * (way.half + 0.1)), way.at(t + 0.5, side * (way.half + 0.1)), way.at(t + 0.5, side * (way.half + 1.0)), way.at(t - 0.5, side * (way.half + 1.0))]))
			if not _straddle(result, site, &"gantry_sign", way.at(t), -run, Roads.TOP, Vector3(wide, 1.0, 1.0), false):
				continue
			var piece: Dictionary = site.city.street[-1]
			var beyond := Region.tile_at(way.at(junction["t"]) + run * 40.0 - run.orthogonal() * 40.0)
			var words := [String(other.line["name"]), String(District.DISTRICTS.get(region.district(beyond), {}).get("label", "City limit"))]
			for number in 2:
				var tip := Kit.anchor(piece["asset"], "name_%d" % (number + 1))
				site.city.labels.append({"text": words[number], "height": 0.5, "room": 5.8 * wide, "color": SIGN_TEXT, "transform": (piece["transform"] as Transform3D).translated_local(Vector3(tip.x * wide, tip.y, tip.z + 0.02))})


static func _furnish_stretch(
	result: Gen.AreaResult, site: Site, way: Route, stretch: Dictionary, sign: int, number: int, zone: StringName, density: float, rng: RandomNumberGenerator
) -> void:
	var from: float = stretch["from"]
	var to: float = stretch["to"]
	var length := to - from
	var level: Dictionary = District.level()
	var urban := zone in [Region.COMMERCIAL, Region.ADMINISTRATIVE]
	var kerb := sign * (way.half + minf(STRIP, way.walk * 0.5))
	var out := func(at: float) -> Vector2: return -way.along(at).orthogonal() * float(sign)
	# Only what lies inside this tile: the other half of an avenue belongs to the neighbour.
	if not result.rect.has_point(way.at((from + to) * 0.5, kerb)):
		return
	var walk := func(asset: StringName, at: float, facing := Vector2.ZERO) -> bool:
		return site.put(asset, way.at(at, kerb), facing if facing != Vector2.ZERO else -out.call(at), Vector3.ONE, 0.1, Roads.TOP)
	# Lamps light the side without poles, or both sides in the centre, starting at the corners. Narrow streets
	# have them on one side.
	if (urban and way.half > 3.0) or _power_side(result, way) != sign:
		var count := maxi(1, roundi(length / LAMP_SPAN))
		for step in range(count + 1):
			var at := from + length * float(step) / float(count)
			for shift: float in [0.0, 1.0, -1.0, 2.0, -2.0]:
				# The lamp's arm reaches along its own +x, over the road.
				var spot := clampf(at + shift, from, to)
				var over: Vector2 = -out.call(spot)
				if site.put(&"street_lamp", way.at(spot, kerb), Vector2(-over.y, over.x) * -1.0, Vector3.ONE * (1.35 if level["motor"] else 1.0), 0.05, Roads.TOP, 1):
					break
	if number % 2 == int(sign > 0) and length > 30.0:
		walk.call(&"fire_hydrant", from + 2.0)
	if urban and number % 3 == 0 and sign > 0:
		walk.call(&"post_box", to - 3.0)
		walk.call(&"news_box", to - 4.0)
	if way.line["avenue"] and number == 0 and length > 30.0 and level["motor"]:
		# Speed limit for the traffic keeping right on this side.
		var at := from + 5.0 if sign > 0 else to - 5.0
		if walk.call(&"road_sign_round", at, way.along(at) * -float(sign)):
			var sign_piece: Dictionary = site.city.street[-1]
			site.city.labels.append({"text": "70" if way.line.get("kind") == &"highway" else "50", "height": 0.3, "room": 0.46, "color": Color("22262a"), "transform": (sign_piece["transform"] as Transform3D).translated_local(Kit.anchor(&"road_sign_round", "sign_text") + Vector3(0.0, 0.0, 0.012))})
	if not urban and number % 2 == 0 and sign < 0:
		site.put(&"utility_box", way.at(from + 5.0, sign * (way.half + way.walk + 0.9)), -out.call(from + 5.0), Vector3.ONE * 0.8, 0.1)
	# Street trees in the strip along the kerb where the pavement is wide, garden trees behind it elsewhere.
	var trees: Array = {
		Region.COMMERCIAL: [[&"street_tree_grate", &"street_tree_box", &"street_tree_guard", &"street_tree_kerb"][posmod(int(result.world.metadata.seed), 4)], 14.0, way.half + 0.95, 0.95],
		Region.ADMINISTRATIVE: [[&"street_tree_grate", &"street_tree_box", &"street_tree_kerb"][posmod(int(result.world.metadata.seed), 3)], 11.0, way.half + 0.95, 0.95],
		Region.RESIDENTIAL: [[&"tree_round", &"tree_spreading"][posmod(int(result.world.metadata.seed), 2)], 17.0, way.half + way.walk + 1.6, 0.95],
	}.get(zone, [])
	if not trees.is_empty() and (not urban or way.walk > 2.4):
		var at := from + 6.0
		while at < to - 5.0:
			site.put(trees[0], way.at(at, sign * trees[2]), out.call(at), Vector3.ONE * trees[3] * rng.randf_range(0.88, 1.12), 0.15, Roads.TOP if urban else 0.0)
			at += trees[1]
	# Parked cars keep to one side of local streets, so there is always a lane to drive.
	if not way.line["avenue"] and sign < 0 and length > 40.0 and rng.randf() < 0.06 and level["motor"] and way.half > 3.0:
		_road_works(result, site, way, from + 14.0, sign)
	if not way.line["avenue"] and sign > 0:
		var at := from + 4.0
		var share := 0.5 if urban else 0.16
		while at < to - 3.0:
			if urban:
				walk.call(&"parking_gear_meter", at + 2.6)
				if level["motor"]:
					for edge: float in [at - 3.0, at + 3.0]:
						site.city.marks.append([PackedVector2Array([way.at(edge - 0.06, sign * (way.half - 2.1)), way.at(edge + 0.06, sign * (way.half - 2.1)), way.at(edge + 0.06, sign * way.half), way.at(edge - 0.06, sign * way.half)]), PAINT])
			if rng.randf() < share:
				site.put(car(rng), way.at(at, sign * (way.half - PARKED)), way.along(at), Vector3.ONE, 0.1, Roads.level(result), 1)
			at += 6.0
	# Covers in the road, and drains at the kerb. They come last: cars may stand on neither.
	if sign > 0:
		for step in range(1, int(length / 34.0) + 1):
			var at := from + 34.0 * float(step) - 9.0
			site.put(&"street_plate_manhole", way.at(at, way.half * 0.4), way.along(at), Vector3.ONE, 0.0, Roads.level(result), 1)
	for spot: float in [from + 1.0, to - 1.0]:
		site.put(&"street_plate_drain", way.at(spot, sign * (way.half - 0.35)), out.call(spot), Vector3.ONE, 0.0, Roads.level(result), 1)
	if length > 24.0 and way.walk > 1.5:
		site.put(&"street_plate_service", way.at(from + length * 0.5, sign * (way.half + way.walk * 0.6)), way.along(from), Vector3.ONE, 0.0, Roads.TOP)


## Bollards keep cars off a footpath, at both ends.
static func _close_path(site: Site, way: Route, motor: bool) -> void:
	for at: float in [Roads.TURN + 0.6, way.length() - Roads.TURN - 0.6] if motor else []:
		for side: float in [-0.75, 0.75]:
			site.put(&"bollard", way.at(at, side), way.along(at), Vector3.ONE, 0.0, Roads.TOP, 1)


static func car(rng: RandomNumberGenerator) -> StringName:
	var classic := rng.randf() < 0.12 and Kit.GROUPS.has(CLASSICS[0])
	return CLASSICS[rng.randi_range(0, CLASSICS.size() - 1)] if classic else CARS[rng.randi_range(0, CARS.size() - 1)]


## A hole in the kerb lane, fenced off, with a warning sign before it.
static func _road_works(result: Gen.AreaResult, site: Site, way: Route, start: float, sign: int) -> void:
	# Traffic on this side comes from the far end.
	var lane := way.half - PARKED - 0.1
	var low := Roads.level(result)
	if not site.is_free(PackedVector2Array([way.at(start, sign * (lane - 1.0)), way.at(start, sign * (lane + 0.8)), way.at(start + 11.0, sign * (lane + 0.8)), way.at(start + 11.0, sign * (lane - 1.0))]), 1):
		return
	var along := way.along(start)
	if site.put(&"road_sign_diamond", way.at(start + 17.0, sign * (way.half + STRIP)), along, Vector3.ONE, 0.05, Roads.TOP):
		site.city.labels.append({"text": "!", "height": 0.42, "color": Color("22262a"), "transform": (site.city.street[-1]["transform"] as Transform3D).translated_local(Kit.anchor(&"road_sign_diamond", "sign_text") + Vector3(0.0, 0.0, 0.012))})
	site.put(&"road_works_barricade", way.at(start + 10.6, sign * lane), along, Vector3.ONE, 0.0, low, 1)
	site.put(&"road_works_jersey", way.at(start + 0.4, sign * lane), -along, Vector3.ONE, 0.0, low, 1)
	for step in 5:
		site.put(&"road_works_cone" if step % 2 == 0 else &"road_works_drum", way.at(start + 1.8 + 1.8 * float(step), sign * (lane - 0.75)), along, Vector3.ONE, 0.0, low, 1)
	site.city.marks.append([PackedVector2Array([way.at(start + 3.0, sign * (lane - 0.3)), way.at(start + 6.5, sign * (lane - 0.3)), way.at(start + 6.5, sign * (lane + 0.6)), way.at(start + 3.0, sign * (lane + 0.6))]), Color.WHITE, "ground_soil"])


## Benches, planters and bicycle racks stand where people stop: beside doors open to the public.
static func _shop_fronts(city: RefCounted, site: Site, rng: RandomNumberGenerator) -> void:
	for item in city.enterable():
		# Ambulances stop at the door of a hospital, and cars drive into a gas station.
		if item.kind in [Layout.HOUSE, Layout.APARTMENTS, Layout.WAREHOUSE] or item.building.get_meta(&"need", &"") in [&"hospital", &"fuel"]:
			continue
		var door: Vector2 = (item.door_start + item.door_end) * 0.5
		var out: Vector2 = (item.street - door).normalized()
		var side := out.orthogonal()
		var street := Roads.nearest(city.lines, item.street)
		var kerb: Vector2 = item.street - out * (Roads.half(street) + STRIP)
		for sign: float in [-1.0, 1.0]:
			site.put(&"planter", door + out * 0.75 + side * sign * 2.1, out, Vector3.ONE, 0.05)
		if rng.randf() < 0.4:
			var sign := 1.0 if rng.randf() < 0.5 else -1.0
			site.put(&"park_bench", kerb + side * sign * 2.6, -out, Vector3.ONE, 0.1, Roads.TOP)
			site.put(&"litter_bin", kerb + side * sign * 4.1, -out, Vector3.ONE, 0.1, Roads.TOP)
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
