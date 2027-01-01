extends SceneTree

## Streamed-city acceptance. Without arguments everything runs; "-- --only=streets" or "--only=stream"
## runs one half, "--period=western" with the pieces of that period, and "--part=2/4" every fourth
## district starting at the second. Needs an imported project (run Godot once with --import).

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Shapes = preload("res://addons/foundation/city/city_shapes.gd")
const Tile = preload("res://addons/foundation/city/city_tile.gd")
const Streets = preload("res://addons/foundation/city/city_streets.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")
const Ramparts = preload("res://addons/foundation/city/city_ramparts.gd")
const Rows = preload("res://addons/foundation/city/city_rows.gd")
const Style = preload("res://addons/foundation/city/city_style.gd")
const Grounds = preload("res://addons/foundation/city/city_grounds.gd")
const Streamer = preload("res://addons/foundation/city/city_streamer.gd")
const CityTests = preload("res://tests/run_city_tests.gd")

var _failures := PackedStringArray()
var _part := 1
var _parts := 1
## Houses that share a wall, in the whole city.
var _rows := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Kit.use(Kit.MODERN)
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
		elif argument.begins_with("--period="):
			Kit.use(StringName(argument.trim_prefix("--period=")))
		elif argument.begins_with("--part="):
			_part = int(argument.trim_prefix("--part=").get_slice("/", 0))
			_parts = int(argument.get_slice("/", 1))
	if only in ["", "streets"]:
		_test_region()
		if _part == 1:
			_test_ramparts()
		_test_tiles()
	if only in ["", "stream"]:
		await _test_streaming()
	if only in ["", "periods"]:
		await _test_periods()
	if _failures.is_empty():
		print("Foundation streaming assertions: PASS")
		quit(0)
	else:
		for failure in _failures:
			push_error("FAIL: " + failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + message)
	if not condition:
		_failures.append(message)


# --- Districts, borders and tile seams

func _test_region() -> void:
	var zones_ok := true
	var borders: Dictionary = {}
	for seed in range(40):
		var region := Region.new(seed, 3)
		var zones: Dictionary = {}
		var districts: Dictionary = {}
		borders[region.border] = true
		for tile in region.city_tiles():
			zones[region.zone(tile)] = true
			districts[region.district(tile)] = true
			zones_ok = zones_ok and region.zone(tile) != Region.WILD
		zones_ok = zones_ok and zones.size() == 4 and districts.size() == District.DISTRICTS.size() and region.zone(Vector2i(9, 0)) == Region.WILD
	var salty := 0
	for seed in range(12):
		var region := Region.new(seed, 3)
		for tile in region.city_tiles().filter(func(tile: Vector2i) -> bool: return region.district(tile) == &"country"):
			salty += int([Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT].any(func(side: Vector2i) -> bool: return region.has_sea(tile + side)))
	_check(salty == 0, "the fields of 12 cities lie away from the sea (%d do not)" % salty)
	var kinds_ok := true
	var over := 0
	for seed in range(12):
		var region := Region.new(seed, 3)
		var kinds: Dictionary = {}
		for tile in region.city_tiles():
			for street in region.streets(tile):
				kinds[street["kind"]] = true
			kinds["dead end"] = kinds.get("dead end", false) or not region.streets(tile)[0]["ends"].is_empty()
			kinds["flyover"] = kinds.get("flyover", false) or not region.flyovers(tile).is_empty()
		var expected := Region.WIDTHS.keys().filter(func(kind: StringName) -> bool: return kind != &"main") if District.level()["motor"] else [&"avenue", &"street", &"lane"]
		kinds_ok = kinds_ok and kinds.has_all(expected) and kinds["dead end"]
		over += int(kinds["flyover"])
		if not kinds_ok:
			print("  seed %d: %s" % [seed, kinds])
			break
	_check(kinds_ok and (over >= 9 if District.level()["motor"] else over == 0), "12 cities each have every kind of street of their period and dead ends, %d have flyovers" % over)
	_check(zones_ok, "40 cities each have all 21 districts and end")
	_check(borders.size() == 3, "mountains, cliffs and forest all occur as borders")
	_check(Region.new(5, 0).zone(Vector2i(400, -300)) != Region.WILD, "a city of radius 0 never ends")
	_check(not str(Planner.BuildingPlan.new().label()).trim_prefix("<null>").is_empty(), "a building without a floor plan has a name")


## A medieval town has one castle on a hill, and a wall that only opens at gates and at the water. Nobody else has.
func _test_ramparts() -> void:
	var now := Kit.period
	for period: StringName in Kit.PERIODS:
		Kit.use(period)
		for seed: int in [1337, 42, 7]:
			var region := Region.new(seed)
			if not District.level().get("town_wall", false):
				_check(region.ramparts.is_empty() and region.castle.is_empty(), "%s: seed %d has no castle or town wall" % [period, seed])
				continue
			var at: Vector2 = region.castle["at"]
			var low := INF
			for step in 16:
				var spot := Vector2.from_angle(TAU * step / 16.0)
				low = minf(low, region.height_at(at + spot * 88.0 / maxf(absf(spot.x), absf(spot.y))))
			_check(region.is_city(region.castle["tile"]) and region.height_at(at) > low + 12.0, "%s: seed %d has a castle, %.0f m above the streets round it" % [period, seed, region.height_at(at) - low])
			_check_ring(region, region.castle["pieces"], "%s: the castle of seed %d" % [period, seed])
			_check_ring(region, region.ramparts, "%s: the town of seed %d" % [period, seed])
	Kit.use(now)


func _check_ring(region: Region, pieces: Array[Dictionary], name: String) -> void:
	var solid: Array = pieces.filter(func(piece: Dictionary) -> bool: return piece["type"] != "keep_tower")
	var ends := func(piece: Dictionary) -> Array:
		var half: float = {"castle_gate": Ramparts.GATE, "castle_tower": Ramparts.TOWER}.get(piece["type"], Ramparts.PIECE * piece.get("stretch", 1.0) * 0.5)
		return [piece["at"] - piece["out"].orthogonal() * half, piece["at"] + piece["out"].orthogonal() * half]
	var gaps := PackedStringArray()
	var crossed := PackedStringArray()
	var gates := 0
	for piece: Dictionary in solid:
		gates += int(piece["type"] == "castle_gate")
		for end: Vector2 in ends.call(piece) if piece["type"] != "castle_tower" else []:
			var joined := solid.any(func(other: Dictionary) -> bool: return other != piece and other["at"].distance_to(end) < {"castle_gate": Ramparts.GATE, "castle_tower": Ramparts.TOWER}.get(other["type"], Ramparts.PIECE * 0.7) + 0.2)
			if not joined:
				gaps.append("%s" % end)
		if piece["type"] == "castle_gate":
			continue
		var line: Array = ends.call(piece)
		for street in region.streets(Region.tile_at(piece["at"])):
			if Geometry2D.segment_intersects_segment(line[0], line[1], street["a"], street["b"]) != null:
				crossed.append("%s at %s" % [piece["type"], piece["at"]])
	# Where it stops, there is water.
	var dry := solid.filter(func(piece: Dictionary) -> bool: return piece["type"] == "castle_tower" and solid.filter(func(other: Dictionary) -> bool: return other != piece and other["at"].distance_to(piece["at"]) < 7.0).size() < 2 and absf(region.river_side(piece["at"])) > Region.BANK + 14.0 and not region.has_sea(Region.tile_at(piece["at"])) and not [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT].any(func(step: Vector2i) -> bool: return region.has_sea(Region.tile_at(piece["at"]) + step)))
	_check(gates > 0 and gaps.is_empty() and crossed.is_empty() and dry.is_empty(), "%s has a closed wall of %d pieces with %d gates, open only at the water %s" % [name, solid.size(), gates, [gaps.slice(0, 3), crossed.slice(0, 3), dry.slice(0, 2).map(func(piece: Dictionary) -> Vector2: return piece["at"])]])


## One tile of every district, and its neighbours for the seams.
func _test_tiles() -> void:
	var region := Region.new(1337, 3)
	var wanted: Array = District.DISTRICTS.keys()
	wanted = range(_part - 1, wanted.size(), _parts).map(func(index: int) -> StringName: return wanted[index])
	var looks: Dictionary = {}
	var kinds: Dictionary = {}
	for tile in region.city_tiles():
		var zone := region.district(tile)
		if not zone in wanted:
			continue
		wanted.erase(zone)
		var result := Tile.generate(region, tile)
		var plan := Planner.survey(result)
		_check(plan.fingerprint() == Planner.survey(Tile.generate(region, tile)).fingerprint(), "%s: the same tile comes back the same" % zone)
		var useless := result.world.get_buildings().filter(func(building: FoundationBuildingRecord) -> bool: return not building.has_meta(&"church") and (building.footprint_area < Shapes.SMALLEST or Shapes._without_tips(building.footprint) != building.footprint))
		_check(useless.is_empty(), "%s: all %d buildings have a shape people can use" % [zone, result.world.get_buildings().size()])
		var problems := CityTests.street_problems(result, plan)
		for plot in plan.plots.filter(func(plot: Dictionary) -> bool: return plot.has("outline")):
			for building in result.world.get_buildings():
				if not Geometry2D.intersect_polygons(plot["outline"], building.footprint).is_empty():
					problems.append("a garage cuts through %s" % building.stable_id)
		_check(problems.is_empty(), "%s: %d outdoor pieces stand clear of roads, buildings, entrances and each other %s" % [zone, plan.street.size(), problems.slice(0, 5)])
		_check_places(result, plan, zone)
		_check_rows(result, plan, zone)
		if region.is_walled(tile):
			_check_wall(plan, zone)
		_check_wires(result, plan, zone, region.zone(tile))
		_check_stops(result, plan, zone)
		_check_names(result, plan, zone)
		_check_streets(result, plan, zone)
		_check_seams(region, tile, result, zone)
		# A school, a fire station or a shopping mall looks like one in every district.
		for item in plan.buildings.filter(func(item: Planner.BuildingPlan) -> bool: return item.need.is_empty() and not item.building.has_meta(&"shop")):
			looks.get_or_add(zone, {})[[item.look.wall, item.look.era, item.look.style]] = true
		for plot in plan.plots:
			kinds[plot["kind"]] = true
			if plot.has("spaces"):
				_check(plot["spaces"] >= 6, "%s: a %s holds %d cars" % [zone, plot["kind"], plot["spaces"]])
	var outside := region.city_tiles()[0] + Vector2i(-1, 0)
	while region.is_city(outside):
		outside += Vector2i.LEFT
	var wild := Planner.survey(Tile.generate(region, outside))
	_check(wild != null and wild.plots.is_empty() and wild.buildings.is_empty(), "the land outside the city is planned without buildings (%d pieces beside its roads)" % wild.street.size() if wild != null else "the land outside the city cannot be planned")
	var own := true
	var aged := true
	for zone: StringName in looks:
		var eras: Dictionary = {}
		for key: Array in looks[zone]:
			eras[key[1]] = true
			own = own and String(key[2]).begins_with(String(zone))
		aged = aged and (eras.size() >= 2 or Kit.period != Kit.MODERN)
	_check(own, "%d districts build in their own styles" % looks.size())
	_check(aged, "a modern district has buildings of different ages")
	_check(_parts > 1 or (_rows > 200 if District.level().get("rows", 1.0) > 0.0 else _rows == 0), "%d houses stand in rows" % _rows)
	_check(_parts > 1 or Kit.period != Kit.MODERN or kinds.size() == 4, "the city has car parks, parking garages, parks and places of their own %s" % [kinds.keys()])


## Wires stay over the street's own strip and every stretch with wires has a pole at both corners.
## Houses of a row meet without lying in each other, open to the street, and have nothing but a parapet on a shared wall.
func _check_rows(result: Gen.AreaResult, plan: Planner.CityPlan, zone: StringName) -> void:
	var wrong := PackedStringArray()
	var sharing: Array = plan.buildings.filter(func(item: Planner.BuildingPlan) -> bool: return item.building.has_meta(&"party"))
	for item: Planner.BuildingPlan in sharing:
		_rows += 1
		if not item.enterable:
			wrong.append("%s is shut: %s" % [item.building.stable_id, item.closed_reason])
		for wall: PackedVector2Array in item.building.get_meta(&"party"):
			# The neighbour may be L-shaped and touch only a part of it.
			if not [0.05, 0.5, 0.95].any(func(share: float) -> bool: return plan.buildings.any(func(other: Planner.BuildingPlan) -> bool: return other != item and Style._apart(wall[0].lerp(wall[1], share), other.building.footprint) < 0.1)):
				wrong.append("%s shares a wall with nobody" % item.building.stable_id)
		for other: Planner.BuildingPlan in sharing:
			if other != item and not Geometry2D.intersect_polygons(item.building.footprint, other.building.footprint).is_empty():
				wrong.append("%s lies in %s" % [item.building.stable_id, other.building.stable_id])
		Planner.outline(result, item)
		for wall in Planner.walls(item):
			if Rows.shared(item.building, (wall["a"] + wall["b"]) * 0.5) and not (wall["openings"].is_empty() and wall["panes"].is_empty() and wall["gates"].is_empty() and not wall["door"].has_area()):
				wrong.append("%s has an opening to its neighbour" % item.building.stable_id)
		for part in item.look.parts:
			var at := Vector2(part["transform"].origin.x, part["transform"].origin.z)
			if Rows.shared(item.building, at) and not Kit.type_of(part["asset"]) in ["parapet", "mansard"]:
				wrong.append("%s on a shared wall" % part["asset"])
	_check(wrong.is_empty(), "%s: %d houses share walls %s" % [zone, sharing.size(), wrong.slice(0, 5)])


## Open places keep to the ground that streets, buildings and other places leave, and people can walk into each.
func _check_places(result: Gen.AreaResult, plan: Planner.CityPlan, zone: StringName) -> void:
	var wrong := PackedStringArray()
	var corridors := Roads.corridors(result.get_meta(&"streets"))
	var used: Array[PackedVector2Array] = []
	for plot in plan.plots:
		var name := String(plot.get("scene", plot["kind"]))
		for part in Geometry2D.offset_polygon(plot["polygon"], -0.15):
			for road in corridors:
				if not Geometry2D.intersect_polygons(part, road).is_empty():
					wrong.append("%s in a street" % name)
			for item in plan.buildings:
				if not Geometry2D.intersect_polygons(part, item.building.footprint).is_empty():
					wrong.append("%s under %s" % [name, item.building.stable_id])
			for other in used:
				if not Geometry2D.intersect_polygons(part, other).is_empty():
					wrong.append("%s on another place" % name)
			used.append(part)
		var front: Dictionary = plot["front"]
		if front.get("shut", false):
			continue
		var entry: float = front.get("entry", -1.0)
		var at: Vector2 = front["a"] + front["along"] * (entry if entry >= 0.0 else front["width"] * 0.5)
		for item in plan.buildings:
			if not Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([at - front["in"] * minf(front["gap"], 8.0), at]), item.building.footprint).is_empty():
				wrong.append("the way into %s is built up" % name)
		for piece in plan.street:
			var foot := (piece["transform"] as Transform3D).affine_inverse() * Vector3(at.x + front["in"].x * 0.8, piece["transform"].origin.y + 0.5, at.y + front["in"].y * 0.8)
			var solid: Array = Kit.SOLID.get(piece["asset"], [Kit.center(piece["asset"]), piece["size"]])
			if absf(foot.x - solid[0].x) < solid[1].x * 0.5 and absf(foot.z - solid[0].z) < solid[1].z * 0.5 and not Kit.FLAT.has(piece["asset"]) and not Kit.type_of(piece["asset"]) in Kit.SHELTERS \
					and not Kit.type_of(piece["asset"]).contains("gate") and not Kit.type_of(piece["asset"]) in Kit.HOLLOW:
				wrong.append("%s stands in the way into %s at %s from %s" % [piece["asset"], name, at.round(), -front["in"]])
	_check(wrong.is_empty(), "%s: %d open places lie clear and can be entered %s" % [zone, plan.plots.size(), wrong.slice(0, 5)])


## The fence or wall round a district has a gate for every street that leads out, and no other gap.
func _check_wall(plan: Planner.CityPlan, zone: StringName) -> void:
	var gates := 0
	var ends: Array[Vector2] = []
	for piece in plan.street:
		var type := Kit.type_of(piece["asset"])
		if type == "base_gate_frame" or type == "estate_gate_frame":
			gates += 1
		if type in ["base_gate_frame", "estate_gate_frame", "base_fence", "estate_wall"]:
			var frame: Transform3D = piece["transform"]
			for side: float in [-0.5, 0.5]:
				var end: Vector3 = frame.origin + frame.basis.x.normalized() * piece["size"].x * side
				ends.append(Vector2(end.x, end.z))
	var streets := 0
	for line in plan.lines:
		streets += int(not line["avenue"] and not plan.ground.rect.grow(-1.0).has_point(line["a"])) + int(not line["avenue"] and not plan.ground.rect.grow(-1.0).has_point(line["b"]))
	var loose := ends.filter(func(end: Vector2) -> bool: return ends.filter(func(other: Vector2) -> bool: return other.distance_to(end) < 0.6).size() < 2)
	_check(gates > 0 and gates == streets and loose.is_empty(), "%s: a wall of %d lengths with %d gates for %d streets, %d gaps %s" % [zone, ends.size() / 2, gates, streets, loose.size(), loose.slice(0, 3)])


func _check_wires(result: Gen.AreaResult, plan: Planner.CityPlan, zone: StringName, kind: StringName) -> void:
	var poles: Array[Vector2] = []
	for piece in plan.street:
		if String(piece["asset"]).begins_with("utility_pole"):
			poles.append(Vector2(piece["transform"].origin.x, piece["transform"].origin.z))
	var powered: bool = kind in [Region.RESIDENTIAL, Region.INDUSTRIAL] and District.level()["wires"]
	_check((poles.size() >= 8) == powered and plan.wires.is_empty() != powered, "%s: %s" % [zone, "%d utility poles carry wires" % poles.size() if powered else "power lines run underground"])
	var parcels: Array[FoundationParcelRecord] = []
	parcels.assign(result.world.get_parcels())
	var over := 0
	var astray := 0
	for index in range(0, plan.wires.size(), 2):
		var middle := (plan.wires[index] + plan.wires[index + 1]) * 0.5
		var at := Vector2(middle.x, middle.z)
		astray += int(result.rect.has_point(at) and not plan.lines.any(func(street: Dictionary) -> bool: return Geometry2D.get_closest_point_to_segment(at, street["a"], street["b"]).distance_to(at) < Roads.corridor(street) + 0.5))
		for parcel in parcels:
			# Where a street bends, a wire may cut the very edge of the corner plot.
			if parcel.world_bounds.has_point(at) and Geometry2D.offset_polygon(parcel.boundary, -0.6).any(func(core: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(at, core)):
				over += 1
	_check(over == 0 and astray == 0, "%s: no wire crosses a plot (%d over plots, %d away from the street)" % [zone, over, astray])
	if not powered:
		return
	var corners := 0
	var with_pole := 0
	var ways := Streets.routes(plan.lines)
	for index in ways.size():
		if Streets._power_side(result, ways[index]) == 0:
			continue
		for stretch in Streets._stretches(ways[index], Streets._junctions(ways, index)):
			if Region.new(1337, 3).is_water(ways[index].at((stretch["from"] + stretch["to"]) * 0.5)):
				continue
			for t: float in [stretch["from"], stretch["to"]]:
				corners += 1
				with_pole += int(poles.any(func(pole: Vector2) -> bool: return pole.distance_to(ways[index].at(t)) < 11.0))
	_check(with_pole >= corners * 0.95, "%s: %d of %d street corners on the power line have a pole" % [zone, with_pole, corners])


func _check_stops(result: Gen.AreaResult, plan: Planner.CityPlan, zone: StringName) -> void:
	var ok := true
	var stops: Array[Vector2] = []
	var streets: Dictionary = {}
	for piece in plan.street:
		if String(piece["asset"]).begins_with("road_sign_bus_stop"):
			var at := Vector2(piece["transform"].origin.x, piece["transform"].origin.z)
			var line := Streets.street_at(plan.lines, at, 9.5)
			ok = ok and not line.is_empty() and String(line["name"]).get_slice(" ", String(line["name"]).get_slice_count(" ") - 1) in ["Avenue", "Boulevard"]
			stops.append(at)
			streets[line.get("name", "")] = streets.get(line.get("name", ""), 0) + 1
	_check(ok and stops.size() <= 8 and streets.values().all(func(count: int) -> bool: return count <= 2), "%s: %d bus stops, only on avenues, one per direction" % [zone, stops.size()])


## Every plot begins where the pavement ends, every drive and crossing has a dropped kerb at the road, and cars find
## no crossing, lamp or tree in their way.
func _check_streets(result: Gen.AreaResult, plan: Planner.CityPlan, zone: StringName) -> void:
	var corridors := Roads.corridors(plan.lines)
	var inside := 0
	for parcel in result.world.get_parcels():
		for core in Geometry2D.offset_polygon(parcel.boundary, -0.1):
			inside += int(corridors.any(func(corridor: PackedVector2Array) -> bool: return not Geometry2D.intersect_polygons(core, corridor).is_empty()))
	var astray := 0
	for drop in plan.drops:
		var reach := INF
		for road in Roads.carriageways(plan.lines):
			for index in road.size():
				reach = minf(reach, Geometry2D.get_closest_point_to_segment(drop["at"], road[index - 1], road[index]).distance_to(drop["at"]))
		astray += int(reach > 0.1 and result.rect.has_point(drop["at"]))
	_check(inside == 0 and astray == 0, "%s: %d plots leave the streets free and %d dropped kerbs lie at the road (%d, %d do not)" % [zone, result.world.get_parcels().size(), plan.drops.size(), inside, astray])


## The name on the HUD against an independent nearest-line search.
func _check_names(result: Gen.AreaResult, plan: Planner.CityPlan, zone: StringName) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var wrong := 0
	var named := 0
	for sample in 400:
		var at := result.rect.position + Vector2(rng.randf(), rng.randf()) * result.rect.size
		var best := INF
		var name := ""
		for line in plan.lines:
			for step in 201:
				var distance: float = at.distance_to(line["a"].lerp(line["b"], float(step) / 200.0))
				if distance < best:
					best = distance
					name = line["name"]
		var found := plan.street_at(at, 45.0)
		if best < 40.0:
			named += 1
			wrong += int(found.is_empty() or (found["name"] != name and absf(found["distance"] - best) > 0.8))
	var unique: Dictionary = {}
	for line in plan.lines:
		unique[line["name"]] = true
	_check(wrong == 0 and named > 300 and unique.size() == plan.lines.filter(func(line: Dictionary) -> bool: return not String(line["key"]).ends_with("_on")).size(), "%s: the street name is right at %d sampled points, %d streets have their own name" % [zone, named, unique.size()])


func _check_seams(region: Region, tile: Vector2i, result: Gen.AreaResult, zone: StringName) -> void:
	var worst := 0.0
	var roads := true
	for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		var other := Tile.generate(region, tile + step)
		var from := Vector2(result.rect.end.x, result.rect.position.y) if step == Vector2i.RIGHT else Vector2(result.rect.position.x, result.rect.end.y)
		for index in range(0, 257, 4):
			var at := from + Vector2(step.y, step.x) * float(index)
			worst = maxf(worst, absf(Gen.terrain_height(result, at) - Gen.terrain_height(other, at)))
		# The avenue on the seam is the same street with the same name seen from both sides.
		var mine := Streets.street_at(region.streets(tile), from + Vector2(step.y, step.x) * 128.0, 1.0)
		var theirs := Streets.street_at(region.streets(tile + step), from + Vector2(step.y, step.x) * 128.0, 1.0)
		roads = roads and not mine.is_empty() and mine["name"] == theirs.get("name")
	_check(worst < 0.001 and roads, "%s: ground and avenues meet the next tile without a step (%.3f m)" % [zone, worst])


# --- Runtime

func _settle(demo: Node, at: Vector2, limit := 60000) -> bool:
	var start := Time.get_ticks_msec()
	while not demo.streamer.is_ready_at(at) or demo._busy:
		if Time.get_ticks_msec() - start > limit:
			return false
		await process_frame
	return true


## Everything about a tile that does not depend on which rooms are furnished at the moment.
func _shape(plan: Planner.CityPlan) -> String:
	var parts := [plan.street, plan.paint, plan.wires]
	for item in plan.buildings:
		parts.append([item.building.footprint, item.look.title, item.look.parts, item.windows.values()])
		for level in item.levels:
			for room in level.rooms:
				parts.append([room.theme, room.room.boundary])
	return var_to_str(parts).sha256_text()


func _nodes(node: Node) -> int:
	return node.find_children("*", "", true, false).size()


## P and F2 while worker threads are still building: the old city must be gone before the next one starts.
func _test_periods() -> void:
	var demo: Node3D = (load("res://demo/city_demo.tscn") as PackedScene).instantiate()
	demo.set("period", "western")
	root.add_child(demo)
	var home := Vector2(128.0, 128.0)
	_check(await _settle(demo, home), "the demo starts in another period")
	# Stop flying two tiles away, then outside the city.
	var fly: Camera3D = demo.get_node("FlyCamera")
	var player: CharacterBody3D = demo.get_node("Player")
	var goal := Region.tile_rect(Vector2i(2, 0)).position + Vector2(128.0, 0.0)
	for at: Vector2 in [goal, Vector2(3000.0, 0.0)]:
		demo.call("_set_flying", true)
		fly.global_position = Vector3(at.x, demo.streamer.region.height_at(at) + 40.0, at.y)
		for tick in 3:
			await physics_frame
		demo.call("_drop")
		await _settle(demo, goal)
		for tick in 400:
			await physics_frame
			if player.is_on_floor():
				break
		_check(player.is_on_floor() and Vector2(player.global_position.x, player.global_position.z).distance_to(goal) < 1.5, "the player drops where flying stops" if at == goal else "outside the city the player returns to where they took off")
	for tick in 1200:
		await physics_frame
		if demo._map._sheets.size() > 1:
			break
	_check(demo._map._sheets.size() > 1 and demo._map.at.distance_to(goal) < 1.5, "the map shows the tiles around the player")
	for key: Key in [KEY_P, KEY_F2]:
		var old: Streamer = demo.get("streamer")
		while old._tasks.is_empty():
			await process_frame
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		demo.call("_unhandled_input", event)
		var mixed := false
		while is_instance_valid(old) and not old.is_queued_for_deletion() and demo.streamer == old:
			mixed = mixed or (Kit.period != &"western" and key == KEY_P)
			await process_frame
		var arrived := await _settle(demo, home)
		var cities := demo.get_children().filter(func(child: Node) -> bool: return child is Streamer)
		_check(arrived and not mixed and not is_instance_valid(old) and cities.size() == 1 and Kit.period == &"primitive", "%s replaces the city while it is still being built" % OS.get_keycode_string(key))
	demo.queue_free()
	await process_frame


func _test_streaming() -> void:
	var demo: Node3D = (load("res://demo/city_demo.tscn") as PackedScene).instantiate()
	demo.set("city_radius", 1)
	root.add_child(demo)
	var player: CharacterBody3D = demo.get_node("Player")
	var home := Vector2(128.0, 128.0)
	_check(await _settle(demo, home), "the demo starts in a streamed city")
	var streamer: Streamer = demo.get("streamer")
	_check(player.is_inside_tree() and not String(demo.get("_street").text).is_empty(), "the HUD shows a street")
	_check(streamer.plan_at(home).enterable().size() > 0, "the first tile has buildings to enter")
	var first := _shape(streamer.plan_at(home))

	# Cross the city at sprint speed, waiting like the demo does wherever the city is not there yet.
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var missing := 0
	var travelled := 0
	var space := demo.get_world_3d().direct_space_state
	var waited := 0.0
	var x := 128.0
	while x < 500.0:
		x += 10.8 / 20.0
		streamer.focus = Vector3(x, 0.0, 128.0)
		while not streamer.has_ground(Vector2(x, 131.0)) and waited < 60.0:
			await create_timer(0.05).timeout
			waited += 0.05
		player.global_position = Vector3(x, streamer.height_at(Vector2(x, 128.0)) + 1.0, 128.0)
		await create_timer(0.05).timeout
		travelled += 1
		if travelled % 20 == 0:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 300.0, 131.0), Vector3(x, -100.0, 131.0))
			ray.exclude = [player.get_rid()]
			missing += int(space.intersect_ray(ray).is_empty())
	_check(missing == 0, "a sprinting player always has solid ground underneath")
	# Zero on an idle computer; a busy one may be slower than a sprinter, but not by this much.
	_check(waited < 15.0, "the city keeps up with a sprinting player (%.1f s of waiting)" % waited)

	# There and back: old tiles go away, the first tile returns unchanged.
	var region := streamer.region
	var far := Region.tile_rect(Vector2i(-1, -1)).get_center()
	var counts: Array[int] = []
	for round in 2:
		for at: Vector2 in [far, home]:
			demo.call("travel", at)
			await _settle(demo, at)
		# The tiles next door are still being built when this one is ready.
		var quiet := 0
		var start := Time.get_ticks_msec()
		while quiet < 30 and Time.get_ticks_msec() - start < 200000:
			await process_frame
			quiet = quiet + 1 if streamer.is_idle() else 0
		counts.append(_nodes(streamer))
	_check(_shape(streamer.plan_at(home)) == first, "returning to a tile shows the same tile")
	_check(absi(counts[1] - counts[0]) < counts[0] * 0.01, "nothing piles up after travelling to and fro (%d, then %d nodes)" % [counts[0], counts[1]])

	# The way out of the city is closed on foot.
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	var edge := Vector2(Region.tile_rect(Vector2i(1, 0)).end.x + 3.0, 100.0)
	demo.call("travel", Region.tile_rect(Vector2i(1, 0)).get_center())
	await _settle(demo, Region.tile_rect(Vector2i(1, 0)).get_center())
	var wild := Region.tile_at(edge)
	var wait := Time.get_ticks_msec()
	while (not streamer.tiles.has(wild) or streamer.tiles[wild].near == null) and Time.get_ticks_msec() - wait < 30000:
		await process_frame
	demo.call("_put_player", edge, edge + Vector2.RIGHT)
	Input.action_press("ui_up")
	_key(KEY_W, true)
	for tick in range(1500):
		await physics_frame
	_key(KEY_W, false)
	Input.action_release("ui_up")
	var reached := region.beyond(Vector2(player.global_position.x, player.global_position.z))
	_check(reached > 3.5 and reached < Region.WALL + 0.5 and player.is_on_floor(), "the %s stop the player %.1f m past the last street" % [region.border, reached])
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	demo.free()


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
