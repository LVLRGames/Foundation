extends SceneTree

## Furnished-city acceptance: plans four cities and walks the first. "-- --seed=42" tests only that city;
## "--part=2/4" walks every fourth building starting at the second, to spread a city over processes.
## "--tile=0,-1" walks that tile of the streamed city instead.
## "--period=western" builds it with the pieces of that period.
## Needs an imported project (run Godot once with --import) so the kit meshes exist.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const ChairPin = preload("res://addons/foundation/world_to_chair/chair_pin.gd")
const WorldState = preload("res://addons/foundation/world_to_chair/world_state.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Furniture = preload("res://addons/foundation/city/city_furniture.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Plans = preload("res://addons/foundation/city/city_plans.gd")
const Services = preload("res://addons/foundation/city/city_services.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Grounds = preload("res://addons/foundation/city/city_grounds.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Tile = preload("res://addons/foundation/city/city_tile.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")
const Elevator = preload("res://addons/foundation/city/city_elevator.gd")
const Brands = preload("res://addons/foundation/city/city_brands.gd")

const STATE_PATH := "user://city_tests/area_state.json"

## In the kit, but not placed yet. Take a type out once the city places it.
const WAITING: Array[String] = [
	# Streets.
	"kerb",
	# Places.
	"plank_bridge", "quay_steps",
	# Periods.
	"drawbridge",
	# Rooms. All swing doors but the barred one have their place; cells have gates of their own.
	"swing_door", "tower_lobby",
	# Public rooms.
	"vault_frame", "vault_leaf", "court_rail_post",
]

var _failures := PackedStringArray()
var _part := 1
var _parts := 1
var _tile := ""
var _period := Kit.MODERN


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var walk_seed := 1337
	var plan_seeds: Array[int] = [1337, 1338, 42, 7]
	var homes := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			walk_seed = int(argument.trim_prefix("--seed="))
			plan_seeds = [walk_seed]
		elif argument.begins_with("--tile="):
			_tile = argument.trim_prefix("--tile=")
		elif argument.begins_with("--period="):
			_period = StringName(argument.trim_prefix("--period="))
		elif argument.begins_with("--part="):
			_part = int(argument.trim_prefix("--part=").get_slice("/", 0))
			_parts = int(argument.get_slice("/", 1))
		elif argument.begins_with("--homes="):
			homes = argument.trim_prefix("--homes=")
	Kit.use(_period)
	if not homes.is_empty():
		_test_rooms_of(int(homes.get_slice("-", 0)), int(homes.get_slice("-", 1)))
		_finish()
		return
	# What does not depend on the walked buildings runs once: planning first, saves and keys last.
	if _part == 1 and _tile.is_empty():
		_test_kit()
		_test_layouts()
		_test_plans()
		for seed in plan_seeds:
			_test_plan(seed)
			_test_cathedral(seed)
	if _part == _parts and _tile.is_empty():
		_test_pinned_area()
	await _test_demo(walk_seed)
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("Foundation city assertions: PASS")
		quit(0)
	else:
		for failure in _failures:
			push_error("FAIL: " + failure)
		print("Foundation city assertions: %d failure(s)" % _failures.size())
		quit(1)


## The floor plans of many more cities than the other tests walk through: oddly shaped plots are rare.
func _test_rooms_of(from: int, to: int) -> void:
	for seed in range(from, to + 1):
		var problems := PackedStringArray()
		var open := Planner.plan(Gen.generate(Gen.default_inputs(seed))).enterable()
		for item in open:
			problems.append_array(_household_problems(item))
			problems.append_array(_comfort_problems(item))
			for level in item.levels:
				problems.append_array(_trim_problems(item, level))
		_check(not open.is_empty() and problems.is_empty(), "%s, seed %d: the rooms of %d buildings are complete, well reached and properly finished %s" % [_period, seed, open.size(), problems.slice(0, 4)])


func _test_kit() -> void:
	var kit := Kit.new()
	var exact := true
	for asset: StringName in Kit.SIZES:
		var size: Vector3 = Kit.SIZES[asset]
		var bounds := kit.mesh(asset).get_aabb()
		var ok := bounds.size.distance_to(size) < 0.002
		if Kit.PIECES.has(asset):
			var low: Array = Kit.PIECES[asset]["min"]
			ok = ok and (Kit.PIECES[asset].has("glazed") or kit._library.find_item_by_name(asset) >= 0) and bounds.position.distance_to(Vector3(low[0], low[1], low[2])) < 0.002
		else:
			ok = ok and (load(Kit.FOLDER + "single.res") as MeshLibrary).find_item_by_name(asset) >= 0 and absf(bounds.position.y) < 0.002
		if not ok:
			print("  %s: %s, expected size %s" % [asset, bounds, size])
		exact = exact and ok
	_check(exact, "%s: all %d kit meshes load, sit on their origin and match their planned size" % [_period, Kit.SIZES.size()])
	var inside_out := PackedStringArray()
	for asset: StringName in Kit.SIZES:
		var arrays := kit.mesh(asset).surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array([0, 1, 2])
		var a := points[order[0]]
		if (points[order[2]] - a).cross(points[order[1]] - a).dot(arrays[Mesh.ARRAY_NORMAL][order[0]]) < 0.0:
			inside_out.append(asset)
	_check(inside_out.is_empty(), "%s: no model is inside out (%d are)" % [_period, inside_out.size()])
	# Exports of new kits do not bring the "glass" of a piece, and may move the layer of the pattern.
	var pane := Builder.Pixel.LAYERS.find("glass")
	_check(Builder.Assets.new().glazed.get_shader_parameter(&"glass") == float(pane), "%s: the glass shader knows which pattern is glass" % _period)
	var blind: Array[StringName] = []
	for asset: StringName in Kit.PIECES:
		if Kit.type_of(asset) in ["storefront", "tower_wall"] and not Kit.PIECES[asset].has("glass"):
			var arrays := (kit.mesh(asset) as ArrayMesh).surface_get_arrays(0)
			for index in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
				if roundi(arrays[Mesh.ARRAY_TEX_UV2][index].x) == pane and arrays[Mesh.ARRAY_NORMAL][index].z > 0.9:
					blind.append(asset)
					break
	_check(blind.is_empty(), "%s: every shop front and tower wall says where its glass is %s" % [_period, blind.slice(0, 4)])
	var piece: StringName = Kit.furniture("single_bed", Kit.FURNITURE.keys()[0], 0)
	var fallback := Kit._fallback(piece).get_aabb()
	_check(fallback.size.is_equal_approx(Kit.SIZES[piece]) and is_zero_approx(fallback.position.y), "a missing asset falls back to a box of the same size")
	_test_catalog()


## Every type of piece in the kit has a use, and every group of furniture and district can be furnished.
func _test_catalog() -> void:
	var used: Dictionary = {}
	var known := true
	for theme: Dictionary in Furniture.THEMES.values():
		for entry: Variant in theme.get("wall", []) + theme.get("some", []) + theme.get("near", []) + ([theme["hatch"]] if theme.has("hatch") else []):
			for name: StringName in (entry if entry is Array else [entry]):
				known = known and Furniture.WALL_GROUPS.has(name)
				used[name] = Furniture.WALL_GROUPS.get(name, [])
		var desks: Variant = theme.get("desk", [])
		var middle: Array = theme.get("center", []) + (desks if desks is Array else [desks])
		for zone: Array in theme.get("fill", []):
			middle += zone
		var focus: Dictionary = theme.get("focus", {})
		middle += focus.get("lead", []) + focus.get("rows", []) + ([focus["rail"]] if focus.has("rail") else [])
		for name: StringName in focus.get("stage", []):
			known = known and Furniture.WALL_GROUPS.has(name)
			used[name] = Furniture.WALL_GROUPS.get(name, [])
		for name: StringName in middle:
			known = known and Furniture.CENTER_GROUPS.has(name)
			used[name] = Furniture.CENTER_GROUPS.get(name, [])
	_check(known, "room themes only name existing groups of furniture")
	# Outdoor types are named where they are placed.
	var words: Dictionary = {}
	for group: Array in used.values():
		for piece: Array in group:
			words[piece[0]] = true
	var name := RegEx.create_from_string("\"([a-z_]+)\"")
	for makes: Array in Planner.MAKES.values() + [Planner.PLAIN_MAKES]:
		for make: String in makes:
			words[make] = true
	for file in ["style", "streets", "grounds", "places", "region", "district", "border", "builder", "water", "services", "trim"]:
		for found in name.search_all(FileAccess.get_file_as_string("res://addons/foundation/city/city_%s.gd" % file)):
			words[found.get_string(1)] = true
	# Planner._hang_trusses, _place_columns and _plan_doors and Trim.finish name these.
	for type: String in ["roof_truss", "ceiling_beam", "column", "column_tall", "door_casing", "vault_door"]:
		words[type] = true
	_check(not WAITING.any(func(type: String) -> bool: return words.has(type)), "no type is both placed and waiting")
	for period: StringName in Kit.PERIODS:
		Kit.use(period)
		for use: Dictionary in Kit.PURPOSES.values():
			for asset: String in use["roof"]:
				words[Kit.type_of(Kit.one_of(StringName(asset), 0))] = true
		var idle: Dictionary = {}
		for asset: StringName in Kit.PIECES:
			var type := Kit.type_of(asset)
			if not words.has(type) and not words.has(type.trim_suffix("_leaf") + "_frame") and not words.keys().any(func(word: String) -> bool: return word.begins_with(type + "_") and Kit.GROUPS.has(StringName(word))):
				idle[type] = true
		# The parts of a door are hung with it.
		for type: String in WAITING + Array(Kit.PARTS):
			idle.erase(type)
		_check(idle.is_empty(), "%s: all %d models are of a type the city places or that waits for its place %s" % [period, Kit.PIECES.size(), idle.keys()])
		var bare := PackedStringArray()
		var themes: Dictionary = {}
		for theme: StringName in Furniture.THEMES.keys().slice(0, Furniture.THEMES.keys().find(&"casino")) + District.VENUES.reduce(func(all: Array, venue: Array) -> Array: return all + venue[2].values(), []) \
				+ Brands.TRADES[period].map(func(trade: Array) -> StringName: return trade[3]).filter(func(theme: StringName) -> bool: return not theme.is_empty()):
			themes[District.level().get("rooms", {}).get(theme, theme)] = true
		for style: String in Kit.FURNITURE:
			for theme: StringName in themes:
				var groups: Array = Furniture.THEMES[theme].get("wall", []) + Furniture.THEMES[theme].get("some", [])
				var fitting := groups.filter(func(entry: Variant) -> bool: return (entry if entry is Array else [entry]).any(func(group: StringName) -> bool: return not Furniture.arrange(Furniture.WALL_GROUPS[group], style, 0, 2.9, theme).is_empty()))
				if not groups.is_empty() and fitting.size() < 2:
					bare.append("%s in %s" % [theme, style])
		_check(bare.is_empty(), "%s: every room can be furnished in all %d styles %s" % [period, Kit.FURNITURE.size(), bare])
		var armed := PackedStringArray()
		for theme: StringName in themes:
			for style: String in Kit.FURNITURE:
				for group: Array in [Furniture.WALL_GROUPS[&"case"], Furniture.CENTER_GROUPS[&"shelving"]]:
					for piece: Array in Furniture.arrange(group, style, 0, 2.9, theme):
						var stock: String = Kit.PIECES[piece[0]].get("stock", "") if Kit.PIECES.has(piece[0]) else ""
						if stock in Kit.ARMS and theme != &"armoury" or period == Kit.MODERN and theme == &"toy_shop" and group == Furniture.CENTER_GROUPS[&"shelving"] and stock != "toy":
							armed.append("%s in the %s in %s" % [stock, theme, style])
		_check(armed.is_empty(), "%s: toy shops sell toys and nobody but an armoury shows weapons %s" % [period, armed.slice(0, 5)])
		var missing: Array = District.DISTRICTS.keys().filter(func(district: StringName) -> bool: return not Kit.STYLES.keys().any(func(style: String) -> bool: return style.begins_with(String(district) + "_")))
		_check(missing.is_empty(), "%s: all %d districts have their own style of building %s" % [period, District.DISTRICTS.size(), missing])
	Kit.use(_period)


## Floor-plan rules over made-up footprints: straight, skewed and cut-corner, 5 to 24 m wide.
func _test_layouts() -> void:
	var bend := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 4), Vector2(4, 4), Vector2(4, 10), Vector2(0, 10)])
	_check(Builder._reach(bend, bend[0], bend[1], Vector2.UP).is_zero_approx() and Builder._reach(bend, bend[2], bend[3], Vector2.DOWN).is_equal_approx(Vector2(0.0, Planner.WALL)), "inner walls meet at an inward corner")
	var problems := PackedStringArray()
	var kinds: Array = Layout.LABELS.keys()
	var fallback := 0
	var no_stairs := 0
	var tall := 0
	var distinct: Dictionary = {}
	for seed in range(200):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var wide := rng.randf_range(5.0, 24.0)
		var deep := rng.randf_range(5.0, 22.0)
		var skew := rng.randf_range(-0.2, 0.2) * minf(wide, deep) if seed % 3 == 1 else 0.0
		var footprint := PackedVector2Array([Vector2.ZERO, Vector2(wide, 0.0), Vector2(wide + skew, deep), Vector2(0.0, deep)])
		if seed % 3 == 2:
			footprint[2] = Vector2(wide, deep * 0.75)
			footprint.insert(3, Vector2(wide * 0.75, deep))
		var middle := rng.randf_range(0.25, 0.75) * wide
		var turn := Transform2D(rng.randf_range(0.0, TAU), Vector2(100.0, 50.0))
		var door_start := turn * Vector2(middle - 0.75, 0.0)
		var door_end := turn * Vector2(middle + 0.75, 0.0)
		var floors := 1 + seed % 4
		var kind: StringName = kinds[seed % kinds.size()]
		var layouts: Array[Layout.Layout] = []
		for repeat in range(2):
			layouts.append(Layout.generate(turn * footprint, door_start, door_end, floors, kind, seed, [] as Array[PackedVector2Array], PackedVector2Array()))
		var texts := layouts.map(func(layout: Layout.Layout) -> String: return var_to_str([layout.ground.cells.map(func(cell: Layout.Cell) -> Array: return [cell.type, cell.shape]), layout.ground.doors, layout.stairs, layout.lift]))
		if texts[0] != texts[1]:
			problems.append("%d differs between runs" % seed)
		distinct[texts[0]] = true
		var layout := layouts[0]
		if layout.upper != null:
			for type: StringName in [&"stairs", &"elevator"]:
				var spots := [layout.ground, layout.upper].map(func(level: Layout.Level) -> Array: return level.cells.filter(func(cell: Layout.Cell) -> bool: return cell.type == type).map(func(cell: Layout.Cell) -> Rect2: return cell.rect))
				if spots[0] != spots[1] or (type == &"stairs" and spots[0].size() != 1):
					problems.append("%d %s: %s move between floors" % [seed, kind, type])
		fallback += int(layout.penalty >= Layout.BROKEN)
		tall += int(floors > 1)
		no_stairs += int(floors > 1 and layout.upper == null)
		for level: Layout.Level in [layout.ground, layout.upper]:
			if level == null:
				continue
			var types: Array[StringName] = []
			var shapes: Array[PackedVector2Array] = []
			for cell in level.cells:
				types.append(cell.type)
				shapes.append(cell.shape)
			var links: Array[Vector2i] = []
			for door in level.doors:
				links.append(Vector2i(door["a"], door["b"]))
			problems.append_array(_layout_problems("%d %s" % [seed, kind], types, shapes, links, level.root))
	_check(problems.is_empty(), "200 footprints: rooms never overlap, all connect, and none is reached through a bedroom, bathroom or office %s" % [problems.slice(0, 4)])
	_check(distinct.size() >= 195, "200 footprints give different floor plans (%d)" % distinct.size())
	print("  %d of 200 fell back to one open room, %d of %d tall ones have no room for stairs" % [fallback, no_stairs, tall])
	_check(fallback <= 10 and no_stairs * 4 <= tall, "nearly every footprint gets a real floor plan and stairs")


## Floor plans of services and of other periods: whatever the building is for is there.
func _test_plans() -> void:
	var period := Kit.period
	var problems := PackedStringArray()
	var fallback := 0
	var count := 0
	for wanted: Array in Plans.NEEDS.keys().map(func(need: StringName) -> Array: return [Kit.MODERN, Services.NEEDS[need]["kind"], need]) \
			+ Plans.PERIODS.keys().reduce(func(all: Array, each: StringName) -> Array: return all + Plans.PERIODS[each].keys().map(func(kind: StringName) -> Array: return [each, kind, &""]), []):
		Kit.period = wanted[0]
		var plan := Plans.of(wanted[1], wanted[2])
		for seed in 24:
			var size := Vector2(24 + seed % 5 * 3, 14 + seed % 4 * 2) if not wanted[2].is_empty() else Vector2(8 + seed % 6 * 2, 8 + seed % 4 * 2)
			var door := size.x * (0.3 + 0.1 * (seed % 5))
			var layout := Layout.generate(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]), Vector2(door - 0.75, 0.0), Vector2(door + 0.75, 0.0), 1 + seed % 2, wanted[1], seed, [] as Array[PackedVector2Array], PackedVector2Array(), false, false, Vector2.INF, plan)
			count += 1
			fallback += int(layout.penalty >= Layout.BROKEN)
			for level: Array in [[layout.ground, "only" if seed % 2 == 0 and plan.has("only") else "ground"], [layout.upper, "upper"]]:
				if level[0] == null or not plan.has(level[1]):
					continue
				var main: StringName = plan[level[1]][0]
				if not level[0].cells.any(func(cell: Layout.Cell) -> bool: return main == (cell.use if not cell.use.is_empty() else cell.type)) and not (main == &"guest_room" and level[0].cells.any(func(cell: Layout.Cell) -> bool: return cell.unit > 0)):
					problems.append("%s %d has no %s on %s: %s" % [wanted, seed, main, level[1], level[0].cells.map(func(cell: Layout.Cell) -> StringName: return cell.type)])
	Kit.period = period
	_check(problems.is_empty() and fallback * 20 <= count, "%d floor plans of services and other periods have the rooms they are for, %d without any plan %s" % [count, fallback, problems.slice(0, 4)])


func _layout_problems(name: String, types: Array[StringName], shapes: Array[PackedVector2Array], links: Array[Vector2i], entry: int) -> PackedStringArray:
	var problems := PackedStringArray()
	for a in range(shapes.size()):
		for b in range(a + 1, shapes.size()):
			if shapes[a].size() >= 3 and shapes[b].size() >= 3 and _area(Geometry2D.intersect_polygons(shapes[a], shapes[b])) > 0.05:
				problems.append("%s: %s overlaps %s" % [name, types[a], types[b]])
	# Walk the plan from the entrance without passing through private rooms. Only a store room or a
	# bathroom of its own may lie behind one. In a house without hallways the sick lie in the middle of it all.
	var open := [&"stairs"] if types.has(&"corridor") else [&"stairs", &"lab"]
	var seen := {entry: true}
	var queue: Array[int] = [entry]
	while not queue.is_empty():
		var room: int = queue.pop_back()
		for link in links:
			if link.x != room and link.y != room:
				continue
			var other := link.y if link.x == room else link.x
			if seen.has(other) or (room != entry and types[room] in Layout.PRIVATE and not types[room] in open and not types[other] in [&"ensuite", &"storage"]):
				continue
			seen[other] = true
			queue.append(other)
	for index in range(types.size()):
		if types[index] != &"void" and not seen.has(index):
			problems.append("%s: %s cannot be reached properly" % [name, types[index]])
	return problems


## Widths of hallways and doors, where the reception desk looks, and the kitchens of diners.
func _comfort_problems(item: Planner.BuildingPlan) -> PackedStringArray:
	var problems := PackedStringArray()
	for level in item.levels:
		var serves := false
		for portal in level.portals:
			var sides := level.rooms.filter(func(room: Planner.RoomPlan) -> bool: return room.room.room_id in [portal.room_a_id, portal.room_b_id])
			var needed := Layout.SMALL_DOOR if sides.any(func(room: Planner.RoomPlan) -> bool: return room.type in Layout.SMALL_DOORS) else Layout.DOOR
			if portal.width < needed - 0.01 and not sides.any(func(room: Planner.RoomPlan) -> bool: return room.type == &"elevator"):
				problems.append("%s has a door of %.2f m" % [item.building.stable_id, portal.width])
		for room in level.rooms:
			if room.type == &"corridor":
				# As far as it reaches from its longest side. A slanted outer wall may cut one end to a point.
				var long := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
				for index in room.room.boundary.size():
					var side := PackedVector2Array([room.room.boundary[index], room.room.boundary[(index + 1) % room.room.boundary.size()]])
					if side[0].distance_to(side[1]) > long[0].distance_to(long[1]):
						long = side
				var wide := 0.0
				for point in room.room.boundary:
					wide = maxf(wide, absf((point - long[0]).cross((long[1] - long[0]).normalized())))
				if long[0].distance_to(long[1]) > 4.0 and wide < 1.7:
					problems.append("%s has a hallway of %.2f m" % [item.building.stable_id, wide])
			serves = serves or room.type == &"galley"
			for piece in room.furniture:
				if level.index > 0 or room.type != &"reception" or not Kit.type_of(piece["asset"]) == "reception_desk":
					continue
				var at := Vector2(piece["transform"].origin.x, piece["transform"].origin.z)
				var front := Vector2(piece["transform"].basis.z.x, piece["transform"].basis.z.z)
				if front.dot((item.door_start + item.door_end) * 0.5 - at) <= 0.0:
					problems.append("the desk of %s turns its back on the door" % item.building.stable_id)
		if serves and level.hatches.is_empty():
			problems.append("the kitchen of %s has no serving window" % item.building.stable_id)
	return problems


func _test_cathedral(seed: int) -> void:
	if not Kit.GROUPS.has(&"cathedral_front"):
		return
	var region := Region.new(seed, 3)
	var result := Tile.generate(region, region.cathedral_tile())
	var grand: Array = Planner.survey(result).buildings.filter(func(item: Planner.BuildingPlan) -> bool: return item.building.has_meta(&"cathedral"))
	_check(grand.size() == 1 and grand[0].enterable, "seed %d: the city has one cathedral and its doors are open" % seed)
	if grand.is_empty():
		return
	var taken: Array = [grand[0].building.footprint, grand[0].building.get_meta(&"church")] + grand[0].building.get_meta(&"cathedral")
	_check(not result.world.get_buildings().any(func(building: FoundationBuildingRecord) -> bool:
		return building != grand[0].building and taken.any(func(part: PackedVector2Array) -> bool: return not Geometry2D.intersect_polygons(part, building.footprint).is_empty())), "seed %d: nothing stands in its way" % seed)


func _test_plan(seed: int) -> void:
	var result := Gen.generate(Gen.default_inputs(seed))
	var data := Gen.serialize(result)
	var state := JSON.stringify(WorldState.capture(result), "", true, true)
	var plan := Planner.plan(result)
	Builder.build(result, plan).free()
	_check(Gen.serialize(result) == data and JSON.stringify(WorldState.capture(result), "", true, true) == state, "seed %d: planning and building leave the area data and save state unchanged" % seed)
	_check(Planner.plan(result).fingerprint() == plan.fingerprint(), "seed %d: the same area gives the same plan" % seed)
	var open := plan.enterable()
	_check(open.size() * 2 >= plan.buildings.size(), "seed %d: at least half the buildings can be entered (%d of %d)" % [seed, open.size(), plan.buildings.size()])
	_check(open.any(func(item: Planner.BuildingPlan) -> bool: return item.building.stable_id == result.selected_building_id), "seed %d: the chair building stays open" % seed)
	var ids: Dictionary = {}
	var duplicate := false
	var problems := PackedStringArray()
	var bare := 0
	var rooms := 0
	var tall := 0
	var climbable := 0
	var trimmed := 0
	for item in open:
		var pieces := 0
		if item.building.floor_count > 1:
			tall += 1
			climbable += int(item.levels.size() == item.building.floor_count)
		problems.append_array(_household_problems(item))
		problems.append_array(_comfort_problems(item))
		for level in item.levels:
			trimmed += level.trim.size()
			problems.append_array(_trim_problems(item, level))
			for room in level.rooms:
				pieces += room.furniture.size()
				if not room.type in [&"storage", &"corridor", &"passage", &"stairs", &"elevator"]:
					rooms += 1
					bare += int(room.furniture.is_empty())
				var shapes: Array[PackedVector2Array] = []
				for piece in room.furniture:
					duplicate = duplicate or ids.has(piece["id"])
					ids[piece["id"]] = true
					var frame: Transform3D = piece["transform"]
					var shape := Planner.outline_of(piece)
					# A banner hangs down from its rod.
					var raised := frame.origin.y - level.elevation + (float(Kit.PIECES[piece["asset"]]["min"][1]) if Kit.type_of(piece["asset"]) == "tapestry" else 0.0)
					if raised > 0.001 and Kit.type_of(piece["asset"]) not in ["wall_decor", "tapestry", "roof_truss", "ceiling_beam"] and not room.furniture.any(func(below: Dictionary) -> bool: return below["transform"].origin.y < frame.origin.y - 0.001 and below["size"].y >= raised - 0.25 and Geometry2D.is_point_in_polygon(Vector2(frame.origin.x, frame.origin.z), Planner.outline_of(below))):
						problems.append("%s floats" % piece["id"])
					if raised < -0.001 or raised + piece["size"].y > item.building.floor_height - Planner.CEILING + 0.001:
						problems.append("%s sticks through floor or ceiling" % piece["id"])
					# What hangs on an outer wall hangs on its face, just behind the edge of the room.
					var edge: PackedVector2Array = Geometry2D.offset_polygon(room.room.boundary, 0.2, Geometry2D.JOIN_MITER)[0] if Kit.type_of(piece["asset"]) in ["wall_decor", "tapestry"] else room.room.boundary
					if _area(Geometry2D.clip_polygons(shape, edge)) > 0.001:
						problems.append("%s leaves its room" % piece["id"])
					if raised > 0.001 or Kit.FLAT.has(piece["asset"]):
						continue
					for other in shapes:
						# Chairs may tuck under the table or desk of their own group.
						if _area(Geometry2D.intersect_polygons(shape, other)) > 0.2:
							problems.append("%s overlaps another piece" % piece["id"])
					shapes.append(shape)
					for portal in level.portals:
						var across := (portal.end - portal.start).orthogonal().normalized() * 0.5
						if (portal.room_a_id == room.room.room_id or portal.room_b_id == room.room.room_id) and _area(Geometry2D.intersect_polygons(shape, PackedVector2Array([portal.start - across, portal.end - across, portal.end + across, portal.start + across]))) > 0.001:
							problems.append("%s blocks a door" % piece["id"])
		if pieces == 0:
			problems.append("%s has no furniture" % item.building.stable_id)
	for item in plan.buildings:
		if not item.enterable and item.closed_reason.is_empty():
			problems.append("%s is closed without a reason" % item.building.stable_id)
	_check(problems.is_empty(), "seed %d: homes are complete, halls and doors wide, desks face the door; furniture stands inside its room, clear of doors and other pieces %s" % [seed, problems.slice(0, 4)])
	_check(trimmed > open.size() * 10, "seed %d: rooms have panelling, cornices and lamps on their walls (%d pieces)" % [seed, trimmed])
	_check(not duplicate, "seed %d: furniture IDs are unique" % seed)
	_check(bare * 10 <= rooms, "seed %d: at most one room in ten is left bare (%d of %d)" % [seed, bare, rooms])


	_check(climbable * 4 >= tall * 3, "seed %d: at least three in four open multistorey buildings have stairs (%d of %d)" % [seed, climbable, tall])
	_check_windows(result, plan, seed)
	var odd := PackedStringArray()
	for item in plan.buildings:
		odd.append_array(opening_problems(item))
	_check(odd.is_empty(), "seed %d: glass, garage doors and doors are the same inside and outside, and lead somewhere %s" % [seed, odd.slice(0, 4)])
	_check_street(result, plan, seed)



## Panels, cornices and wall lamps stand before a wall of a room, and none of them across a doorway or a window.
func _trim_problems(item: Planner.BuildingPlan, level: Planner.LevelPlan) -> PackedStringArray:
	var problems := PackedStringArray()
	for piece in level.trim:
		var type := Kit.type_of(piece["asset"])
		var frame: Transform3D = piece["transform"]
		var at := Vector2(frame.origin.x, frame.origin.z)
		var into := Vector2(frame.basis.z.x, frame.basis.z.z).normalized()
		# The face of an outer wall is behind the edge of the room, at a slanted corner up to 35 cm.
		var behind := 0.12
		for index in item.building.footprint.size():
			var outside := Geometry2D.get_closest_point_to_segment(at, item.building.footprint[index - 1], item.building.footprint[index]).distance_to(at)
			behind = 0.36 if absf(outside - Planner.WALL) < 0.03 else behind
		if not level.rooms.any(func(room: Planner.RoomPlan) -> bool: return Geometry2D.is_point_in_polygon(at + into * 0.15, Geometry2D.offset_polygon(room.room.boundary, behind, Geometry2D.JOIN_MITER)[0])):
			problems.append("%s faces no room" % piece["asset"])
		if type in ["door_casing", "room_cornice", "hatch"]:
			continue
		for portal in level.portals:
			var way: Vector2 = (portal.start + portal.end) * 0.5 - at
			# In a hallway the door may be in the wall across.
			if way.length() < portal.width * 0.5 and absf(way.dot(into)) < 0.3:
				problems.append("%s stands in a doorway" % piece["asset"])
		if type == "wall_sconce":
			for wall in Planner.walls(item):
				var spot: Vector2 = at - wall["a"]
				if absf(spot.dot(wall["out"])) > 0.5 or into.dot(wall["out"]) > -0.9:
					continue
				for hole: Rect2 in Planner.holes(wall):
					if hole.has_point(Vector2(spot.dot(wall["along"]), frame.origin.y - item.building.base_elevation)):
						problems.append("%s hangs in a window" % piece["asset"])
	return problems


## Every home needs somewhere to sleep, wash and cook, whether it is a house or one flat.
func _household_problems(item: Planner.BuildingPlan) -> PackedStringArray:
	var problems := PackedStringArray()
	var homes: Dictionary = {}
	for level in item.levels:
		var types: Array[StringName] = []
		var shapes: Array[PackedVector2Array] = []
		var links: Array[Vector2i] = []
		var ids := level.rooms.map(func(room: Planner.RoomPlan) -> StringName: return room.room.room_id)
		var entry := 0
		var inside := (item.door_start + item.door_end) * 0.5 + Planner._inward(item.building.footprint, item.door_start, item.door_end) * 0.95
		for index in range(level.rooms.size()):
			var room := level.rooms[index]
			types.append(room.type)
			shapes.append(room.room.boundary)
			if (level.index == 0 and Geometry2D.is_point_in_polygon(inside, room.room.boundary)) or (level.index > 0 and room.theme == &"stairs"):
				entry = index
			if room.flat > 0 or item.kind == Layout.HOUSE:
				homes.get_or_add(room.flat, []).append(room.type)
		for portal in level.portals:
			links.append(Vector2i(ids.find(portal.room_a_id), ids.find(portal.room_b_id)))
		problems.append_array(_layout_problems("%s floor %d" % [item.building.stable_id, level.index + 1], types, shapes, links, entry))
	for home: int in homes:
		var types: Array = homes[home]
		if types == [&"storage"]:
			continue
		var has := func(options: Array) -> bool: return options.any(func(type: StringName) -> bool: return type in types)
		if Plans.of(item.kind, item.need).has("only"):
			# People slept by the fire, and washed in the river.
			if not has.call([&"living_kitchen", &"studio"]):
				problems.append("%s has no fireside: %s" % [item.building.stable_id, types])
			continue
		if not has.call([&"great_room", &"living", &"living_kitchen", &"studio"]) or not has.call([&"great_room", &"kitchen", &"living_kitchen", &"studio"]) or not has.call([&"bedroom", &"small_bedroom", &"studio"]) or not has.call([&"bathroom", &"ensuite", &"studio"]):
			problems.append("%s home %d lacks a room: %s" % [item.building.stable_id, home, types])
	return problems


## What is wrong with the holes in the walls of a building and with its doors.
static func opening_problems(item: Planner.BuildingPlan) -> PackedStringArray:
	var problems := PackedStringArray()
	var id := item.building.stable_id
	var gates := 0
	for wall in Planner.walls(item):
		var holes := Planner.holes(wall)
		for index in holes.size():
			if holes[index].position.x < -0.01 or holes[index].end.x > wall["length"] + 0.01 or holes[index].end.y > item.building.height + 0.01:
				problems.append("%s has a hole beyond its wall" % id)
			for other in range(index + 1, holes.size()):
				if holes[index].grow(-0.01).intersects(holes[other]):
					problems.append("%s has two holes in one place" % id)
		for pane: Rect2 in wall["panes"]:
			if floori(pane.position.y / item.building.floor_height) != floori((pane.end.y - 0.01) / item.building.floor_height):
				problems.append("%s has a shop window across a floor" % id)
		for gate: Rect2 in wall["gates"]:
			gates += 1
			var opening := Geometry2D.offset_polyline(PackedVector2Array([wall["a"] + wall["along"] * (gate.position.x + 0.05), wall["a"] + wall["along"] * (gate.end.x - 0.05)]), 0.3, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)[0]
			if item.look.parts.any(func(part: Dictionary) -> bool: return Kit.type_of(part["asset"]) == "plinth" and not Geometry2D.intersect_polygons(Planner.outline_of(part), opening).is_empty()):
				problems.append("%s has trim across a garage door" % id)
			if not item.enterable:
				continue
			var middle: Vector2 = wall["a"] + wall["along"] * gate.get_center().x - wall["out"] * 1.2
			var behind := item.levels[0].rooms.filter(func(room: Planner.RoomPlan) -> bool: return Geometry2D.is_point_in_polygon(middle, room.room.boundary))
			var on_foot := item.gates.any(func(each: Dictionary) -> bool: return each["wall"] == wall["index"] and absf(each["x"] - gate.get_center().x) < 0.1 and each.has("back"))
			var half: Vector2 = wall["along"] * (gate.size.x * 0.5 if on_foot else 1.4)
			var sill: Vector2 = middle + wall["out"] * 0.7
			var bay := Planner._door_zone(sill - half, sill + half, -wall["out"], 0.95 if on_foot else 2.2, 0.0)
			var least := Planner.NO_EXIT if on_foot else Planner.NO_GATE
			if behind.is_empty() or behind[0].type in least or not Geometry2D.is_point_in_polygon(sill, behind[0].room.boundary):
				problems.append("%s has a garage door that leads into %s" % [id, "a wall" if behind.is_empty() else behind[0].type])
			elif behind[0].furniture.any(func(piece: Dictionary) -> bool: return piece["transform"].origin.y < item.floor.elevation + 0.3 and not Geometry2D.intersect_polygons(Planner.outline_of(piece), bay).is_empty()):
				problems.append("%s has furniture in the way of a garage door" % id)
	if gates != item.gates.size():
		problems.append("%s shows %d of %d garage doors" % [id, gates, item.gates.size()])
	for gate in item.gates:
		var way: Vector3 = gate["ramp"]["bottom"] - gate["ramp"]["top"]
		if absf(way.y) > (0.8 if gate.has("back") else 0.21) * (Vector2(way.x, way.z).length() - gate["ramp"].get("landing", 0.0)) + 0.02:
			problems.append("%s has a garage door no car can get up to" % id)
	if item.fronts.any(func(front: Dictionary) -> bool: return Kit.panes(front["asset"]).is_empty() and Kit.PIECES[front["asset"]].has("glass")):
		problems.append("%s has a shop front without glass" % id)
	var roof: PackedVector2Array = item.look.stages[-1]["outline"] if not item.look.stages.is_empty() else item.building.footprint
	for part: Dictionary in item.look.parts:
		if Kit.type_of(part["asset"]) in ["tower_crown", "tower_top", "city_dome"] and _area(Geometry2D.clip_polygons(Planner.outline_of(part), roof)) > 0.05:
			problems.append("%s has a %s that sticks out over its roof" % [id, part["asset"]])
	if not item.enterable:
		return problems
	for door in item.doors:
		if Kit.opens(door["asset"]) == "fixed" or Kit.door_part(door["asset"], "_frame").is_empty():
			problems.append("%s has a door that cannot open: %s" % [id, door["asset"]])
	for level in item.levels:
		for portal in level.portals:
			var middle := (portal.start + portal.end) * 0.5
			var hung := item.doors.any(func(door: Dictionary) -> bool: return door["level"] == level.index and Vector2(door["frame"].origin.x, door["frame"].origin.z).distance_to(middle) < 0.1)
			var shut := level.rooms.any(func(room: Planner.RoomPlan) -> bool: return room.type in Planner.SHUT_ROOMS and room.room.room_id in [portal.room_a_id, portal.room_b_id])
			if shut and not hung:
				problems.append("%s has a bathroom or store without a door" % id)
		var gated := 0
		for room in level.rooms:
			gated += room.furniture.filter(func(piece: Dictionary) -> bool: return Kit.type_of(piece["asset"]) in ["cell_gate_frame", "cubicle_frame"]).size()
		if gated != item.doors.filter(func(door: Dictionary) -> bool: return door["level"] == level.index and door["kind"] == &"cell").size():
			problems.append("%s has a cell without a gate" % id)
	return problems


## Samples each window's inside face and looks for anything built within reach of it.
func _check_windows(result: Gen.AreaResult, plan: Planner.CityPlan, seed: int) -> void:
	var crossed := 0
	var before := 0
	var after := 0
	var original := 0
	for item in plan.enterable():
		for facade in result.world.get_facades():
			if facade.parent_id != item.building.stable_id:
				continue
			var fitted: Array = item.windows[facade.stable_id]
			var edge := Planner.wall_index(item.building.footprint, facade.start, facade.end)
			var reversed := facade.start.distance_to(item.building.footprint[edge]) > 1.0
			for rect in Planner.window_rects(facade):
				# A shop front or a garage door takes the place of the windows behind it.
				before += int(not Planner._behind_front(item, edge, rect if not reversed else Rect2(facade.start.distance_to(facade.end) - rect.end.x, rect.position.y, rect.size.x, rect.size.y)))
			after += fitted.size()
			for level in item.levels:
				original += Planner.window_rects(facade, level.index).filter(func(rect: Rect2) -> bool: return _window_crossed(item, level, facade, rect)).size()
				for rect: Rect2 in fitted:
					if floori(rect.position.y / item.building.floor_height) == level.index:
						crossed += int(_window_crossed(item, level, facade, rect))
	print("  seed %d: %d windows were crossed, %d of %d remain" % [seed, original, after, before])
	_check(crossed == 0 and after * 10 >= before * 8, "seed %d: no inner wall or stair crosses a window, and at least four in five windows remain" % seed)


func _window_crossed(item: Planner.BuildingPlan, level: Planner.LevelPlan, facade: FoundationFacadeRecord, rect: Rect2) -> bool:
	var along := (facade.end - facade.start).normalized()
	for step in range(16):
		for depth: float in [0.28, 0.4]:
			var point := facade.start + along * (rect.position.x + rect.size.x * float(step) / 15.0) - facade.outward_normal * depth
			for wall: PackedVector2Array in level.partitions + level.lintels + level.hatches:
				if Geometry2D.get_closest_point_to_segment(point, wall[0], wall[1]).distance_to(point) < Builder.PARTITION * 0.5:
					return true
			if not item.stairs.is_empty():
				var local: Vector2 = point - item.stairs["corner"]
				var run := local.dot(item.stairs["run"])
				var side := local.dot(item.stairs["side"])
				if run > Layout.STAIR_LANDING and run < Layout.STAIR_LENGTH and side > 0.0 and side < item.stairs["width"]:
					return true
	return false


func _check_street(result: Gen.AreaResult, plan: Planner.CityPlan, seed: int) -> void:
	var problems := street_problems(result, plan)
	var assets: Dictionary = {}
	for piece in plan.street:
		assets[piece["asset"]] = true
	_check(problems.is_empty() and plan.street.size() > 100 and assets.size() > 15, "seed %d: %d outdoor pieces of %d kinds stand clear of roads, buildings, entrances and each other %s" % [seed, plan.street.size(), assets.size(), problems.slice(0, 4)])


## Outdoor pieces that stand in the way. Judged by what a person would bump into: the trunk of a
## tree or the post of a sign, not its crown or arm.
static func street_problems(result: Gen.AreaResult, plan: Planner.CityPlan) -> PackedStringArray:
	var roads := Roads.carriageways(plan.lines)
	var blocked: Array[PackedVector2Array] = []
	for spot: Vector2 in plan.lines[0].get("rounds", []) if not plan.lines.is_empty() else []:
		blocked.append(Grounds.Region.circle(spot, Grounds.Region.ROUND))
	for item in plan.buildings:
		blocked.append(item.building.footprint)
	for item in plan.enterable():
		blocked.append(Gen.ramp_footprint(item.ramp, 1.0))
		var bottom := Vector2(item.ramp["bottom"].x, item.ramp["bottom"].z)
		blocked.append(Geometry2D.offset_polyline(PackedVector2Array([bottom, item.street]), 0.8)[0])
	var bad := PackedStringArray()
	var names: Dictionary = {}
	var homes: Array[PackedVector2Array] = []
	var grid: Dictionary = {}
	for piece in plan.street:
		# Manhole covers and painted bays lie flat, on the road and under cars.
		# The middle of a roundabout stands where its streets would cross, and medians and flyovers in the road.
		if Kit.PIECES.get(piece["asset"], {}).get("type", "") in ["street_plate", "parking_bays", "roundabout", "median", "overpass", "gantry_sign"]:
			continue
		var scale: Vector3 = piece.get("scale", Vector3.ONE)
		var solid: Array = Kit.SOLID.get(piece["asset"], [Kit.center(piece["asset"]), Kit.SIZES[piece["asset"]]])
		var frame: Transform3D = piece["transform"]
		var shape := Gen.box_corners_2d(frame.translated_local(solid[0] * scale * Vector3(1, 0, 1)), solid[1] * scale, -0.025)
		if piece.has("indoor"):
			# Furniture stands inside a hut or tent, wholly.
			if not homes.any(func(home: PackedVector2Array) -> bool: return Geometry2D.clip_polygons(shape, home).is_empty()):
				bad.append("%s is not inside a home" % piece["id"])
			continue
		if Kit.type_of(piece["asset"]) in Kit.HOLLOW:
			homes.append(Grounds.home_inside(piece).get("outline", PackedVector2Array()))
		var type := Kit.type_of(piece["asset"])
		var others: Array[PackedVector2Array] = blocked.duplicate()
		if type in Kit.SHELTERS:
			# One walks under it.
			others.assign(plan.buildings.map(func(item: Planner.BuildingPlan) -> PackedVector2Array: return item.building.footprint))
		# A town wall stands close to the streets that pass through its gates; the streaming suite checks that no street runs into it.
		if not type.contains("_gate_") and not type.begins_with("castle_") and not Kit.type_of(piece["asset"]) in ["car", "hover_car", "classic_vehicle", "transit_pod", "wagon", "road_works"]:
			others.append_array(roads)
		var cell := Vector2i((Vector2(frame.origin.x, frame.origin.z) / 10.0).floor())
		for y in range(-1, 2):
			for x in range(-1, 2):
				for other: Array in [] if type.contains("_gate_") else grid.get(cell + Vector2i(x, y), []):
					# The pumps stand under the canopy, and the stands of a stadium join and carry each other.
					# The lengths and corners of a wall join too. A corner of the stands is open towards the field.
					if not (type in Kit.SHELTERS and other[1] in ["fuel_pump", "pump_pair", "car", "hover_car", "classic_vehicle", "wagon"] or type == "floodlight" and other[1].begins_with("stands") or ["stands", "stadium_", "estate_", "base_"].any(func(kind: String) -> bool: return type.begins_with(kind) and other[1].begins_with(kind)) \
							or [type, other[1]].all(func(piece_type: String) -> bool: return ["castle_", "drawbridge", "keep_tower"].any(func(kind: String) -> bool: return piece_type.begins_with(kind)))):
						others.append(other[0])
						names[other[0]] = other[2]
		for polygon in others:
			if not Geometry2D.intersect_polygons(shape, polygon).is_empty():
				bad.append("%s at %s%s" % [piece["id"], frame.origin.round(), " in a street" if roads.has(polygon) else " at a building or its door" if blocked.has(polygon) else " in %s" % names.get(polygon, "")])
				break
		grid.get_or_add(cell, []).append([shape, type, piece["id"]])
		if not type.begins_with("stands_upper") and type != "castle_gate_leaf" and absf(frame.origin.y - Gen.terrain_height(plan.ground, Vector2(frame.origin.x, frame.origin.z))) > 0.6:
			bad.append("%s is off the ground" % piece["id"])
	return bad


func _test_pinned_area() -> void:
	var result := Gen.generate(Gen.default_inputs(1337))
	var before := Gen.get_selected_building(result).centroid
	_check(ChairPin.move_and_pin(result, result.selected_building_id, Vector2(0.5, 0.0)).success, "the chair building can still be pinned")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STATE_PATH.get_base_dir()))
	_check(WorldState.save_json(WorldState.capture(result), STATE_PATH) == OK, "the pinned area saves")
	var plan := Planner.plan(WorldState.regenerate(WorldState.load_json(STATE_PATH)))
	var found := false
	for item in plan.enterable():
		if item.building.stable_id == result.selected_building_id:
			found = item.building.centroid.is_equal_approx(before + Vector2(0.5, 0.0))
			var chairs := 0
			for level in item.levels:
				for room in level.rooms:
					for piece in room.furniture:
						found = found and Geometry2D.is_point_in_polygon(Vector2(piece["transform"].origin.x, piece["transform"].origin.z), item.building.footprint)
						chairs += int(piece["id"] == result.furniture[0].stable_id)
			found = found and chairs == 1
	_check(found, "a reloaded pin moves the building together with its rooms, furniture and saved chair")


## Stopping in the air above a street, a sloped roof and inside a solid building.
func _test_drop(demo: Node3D, player: CharacterBody3D) -> void:
	var plan: Planner.CityPlan = demo.get("plan")
	var fly: Camera3D = demo.get_node("FlyCamera")
	var spots := {"a street": [plan.enterable()[0].street, 25.0, null]}
	for item in plan.buildings:
		if item.look.roof != &"flat":
			spots["a sloped roof"] = [item.building.label_point, 25.0, item]
		elif not item.enterable:
			spots["a solid building"] = [item.building.label_point, 1.0, item]
	for name: String in spots:
		var at: Vector2 = spots[name][0]
		var item: Planner.BuildingPlan = spots[name][2]
		_press(demo, KEY_F)
		fly.global_position = Vector3(at.x, demo.call("_ground_height", at) + spots[name][1], at.y)
		_press(demo, KEY_F)
		var above := 0.0
		for tick in 240:
			await physics_frame
			if player.is_on_floor():
				break
		var landed := Vector2(player.global_position.x, player.global_position.z)
		above = player.global_position.y - 0.9 - (item.base() + item.building.height if item != null else float(demo.call("_ground_height", landed)))
		_check(player.is_on_floor() and landed.distance_to(at) < 1.5 and above > -0.1 and above < 4.5, "stopping above or in %s drops the player there (%.1f m aside, %.2f m above it)" % [name, landed.distance_to(at), above])
	var map: Control = demo.get("_map")
	_check(map.at.distance_to(Vector2(player.global_position.x, player.global_position.z)) < 0.5 and map._sheets.size() == 1, "the map follows the player")


func _test_demo(seed: int) -> void:
	var demo: Node3D = (load("res://demo/city_demo.tscn") as PackedScene).instantiate()
	demo.set("area_seed", seed)
	demo.set("streamed", false)
	demo.set("saved_state_path", STATE_PATH)
	root.add_child(demo)
	var player: CharacterBody3D = demo.get_node("Player")
	if not _tile.is_empty():
		demo.call("show_area", Tile.generate(Region.new(seed), Vector2i(int(_tile.get_slice(",", 0)), int(_tile.get_slice(",", 1)))))
	var plan: Planner.CityPlan = demo.get("plan")
	# The driver steers without slowing down, so it needs a tighter turning circle than a person.
	player.set("ground_acceleration", 400.0)
	# Twenty times real time, if the machine keeps up, with an unchanged 1/60 s physics step.
	Engine.physics_ticks_per_second = 1200
	Engine.time_scale = 20.0
	Engine.max_physics_steps_per_frame = 64
	var open := plan.enterable()
	var walked := 0
	var visited := 0
	var rides := 0
	for index in range(_part - 1, open.size(), _parts):
		demo.call("visit", index)
		for tick in range(30):
			await physics_frame
		var route := _route(open[index])
		if not _tile.is_empty():
			# The street in front may be the seam, where this lone tile ends.
			player.global_position = route[0] + Vector3.UP
			await physics_frame
		var stuck := await _walk(player, route)
		if stuck.is_empty():
			walked += 1
			visited += _room_count(open[index], route)
			var here: Dictionary = plan.locate(player.global_position)
			_check(here.get("building") == open[index] and here.get("level") == open[index].levels[-1] and String(demo.call("place_name", player.global_position)).contains((here["room"] as Planner.RoomPlan).label()), "the walk ends on the top floor and the HUD names the room")
			if not open[index].lift.is_empty():
				rides += int(await _ride(demo, player, open[index]))
		else:
			_check(false, "building %d (%s): %s" % [index, open[index].building.stable_id, stuck])
	var expected := range(_part - 1, open.size(), _parts)
	_check(walked == expected.size() and walked > 0, "seed %d: a physics capsule walks from the street to the top floor of every open building (%d buildings, %d rooms)" % [seed, walked, visited])
	var lifts := expected.filter(func(index: int) -> bool: return not open[index].lift.is_empty()).size()
	_check(rides == lifts, "seed %d: every elevator carries a player up and down (%d of %d)" % [seed, rides, lifts])

	if _part == 1:
		var region := Region.new(seed)
		if not _tile.is_empty() and region.castle.get("tile") == Vector2i(int(_tile.get_slice(",", 0)), int(_tile.get_slice(",", 1))):
			await _test_castle(plan, player, region)
		for plot in plan.plots:
			if plot["kind"] == &"garage":
				var stuck := await _walk_garage(player, plot)
				_check(stuck.is_empty(), "the ramps of a parking garage lead on foot to its top level %s" % stuck)

		await _test_homes(plan, player)

	var clear := true
	var space := demo.get_world_3d().direct_space_state
	for item in open:
		var bounds := item.building.world_bounds
		var shafts := PackedVector2Array()
		for level in item.levels:
			for room in level.rooms:
				if room.theme == &"elevator":
					shafts = room.room.boundary
		for y in range(0, ceili(bounds.size.y), 1):
			for x in range(0, ceili(bounds.size.x), 1):
				var point := bounds.position + Vector2(x, y) + Vector2(0.4, 0.4)
				if not Geometry2D.is_point_in_polygon(point, item.building.footprint) or Geometry2D.is_point_in_polygon(point, shafts):
					continue
				var probe := PhysicsRayQueryParameters3D.create(Vector3(point.x, item.floor.elevation + 0.03, point.y), Vector3(point.x, item.floor.elevation + 2.9, point.y))
				probe.exclude = [player.get_rid()]
				var above := space.intersect_ray(probe)
				clear = clear and (above.is_empty() or not String(above["collider"].get_path()).contains("/Terrain/"))
	_check(clear, "no terrain pokes through the floor of an open building")
	await _test_doors(demo, player, open)
	_test_light(demo, open[0])

	# A closed building and the edge of the map are both solid.
	var closed := plan.buildings.filter(func(item: Planner.BuildingPlan) -> bool: return not item.enterable)
	if not closed.is_empty():
		var building: FoundationBuildingRecord = closed[0].building
		var ray := PhysicsRayQueryParameters3D.create(Vector3(building.label_point.x, 200.0, building.label_point.y), Vector3(building.label_point.x, -50.0, building.label_point.y))
		var hit := demo.get_world_3d().direct_space_state.intersect_ray(ray)
		_check(not hit.is_empty() and hit["position"].y > building.base_elevation + building.height - 0.06 and hit["position"].y < closed[0].roof_top() + 0.05, "closed buildings are solid up to the roof")
	var result: Gen.AreaResult = demo.get("result")
	if _tile.is_empty():
		await _test_map_edge(demo, player, result)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60

	if _part < _parts or not _tile.is_empty():
		demo.free()
		return
	_press(demo, KEY_F)
	_check((demo.get_node("FlyCamera") as Camera3D).current, "F switches to the fly camera")
	_press(demo, KEY_F)
	_check(player.call("get_view_camera").current, "F returns to walking")
	await _test_drop(demo, player)
	var first: Vector3 = player.global_position
	_press(demo, KEY_N)
	_check(player.global_position.distance_to(first) > 1.0, "N moves to the next open building")
	_press(demo, KEY_F6)
	_check((demo.get("result") as Gen.AreaResult).world.get_overrides().size() == 1, "F6 opens the saved area with its pin")
	demo.set("saved_state_path", "user://city_tests/missing.json")
	var kept: Gen.AreaResult = demo.get("result")
	_press(demo, KEY_F6)
	_check(demo.get("result") == kept and String(demo.get("_help").text).contains("No saved area"), "F6 without a saved area explains itself and keeps the city")
	_press(demo, KEY_F2)
	for frame in range(6):
		await process_frame
	_check(int(demo.get("area_seed")) == 1338 and (demo.get("plan") as Planner.CityPlan).enterable().size() > 0, "F2 generates the next city")
	demo.free()


## Lamps near the camera are real lights, by day only indoors, and walls hide what is behind them.
func _test_light(demo: Node3D, item: Planner.BuildingPlan) -> void:
	var lights: Node3D = demo.find_child("Lights", true, false)
	var camera := demo.get_viewport().get_camera_3d()
	var was := camera.global_transform
	for lit: float in [0.0, 1.0]:
		var street := false
		var inside := false
		lights.streets = lit
		for node: Node3D in get_nodes_in_group(lights.LAMPS):
			for lamp: Array in node.get_meta(&"lamps").slice(0, 1):
				camera.global_position = lamp[0] + Vector3(1.0, -1.0, 0.0)
				lights._process(1.0)
				var found := lights.get_children().any(func(light: OmniLight3D) -> bool: return light.visible and light.position == lamp[0])
				street = street or (found and not lamp[4])
				inside = inside or (found and lamp[4])
		_check(inside and street == (lit > 0.0), "lamps nearby are real lights, those in the street only %s" % ("at night" if lit == 0.0 else "after dark"))
	# Past a row of lamps and back, high above the city: they come into reach and leave it again.
	var row := Node3D.new()
	var lamps := range(60).map(func(index: int) -> Array: return [Vector3(index * 4.0, 900.0, 0.0), Color.WHITE, 1.0, 8.0, true])
	row.set_meta(&"lamps", lamps)
	row.set_meta(&"reach", AABB(Vector3(-50.0, 850.0, -50.0), Vector3(340.0, 100.0, 100.0)))
	row.add_to_group(lights.LAMPS)
	demo.add_child(row)
	var wrong := 0
	for step in 240:
		camera.global_position = Vector3(absf(120.0 - step) * 2.0, 900.0, 0.0)
		lights._process(1.0)
		var lit: Dictionary = {}
		var shining := 0
		for light: OmniLight3D in lights.get_children():
			shining += int(light.visible)
			if light.visible:
				lit[light.position] = true
		var near := lamps.filter(func(lamp: Array) -> bool: return absf(lamp[0].x - camera.global_position.x) <= lights.FAR).size()
		wrong += int(lit.size() != shining or shining != mini(near, lights.COUNT))
	row.free()
	_check(wrong == 0, "every lamp in reach has one light of its own")
	camera.global_transform = was
	var hidden: Array = demo.find_children("Occluder", "OccluderInstance3D", true, false)
	_check(not hidden.is_empty() and hidden.any(func(node: Node) -> bool: return String(node.get_path()).contains(String(item.building.stable_id))), "houses hide what is behind them")


## Key E opens the street door for whoever stands in front of it, and shuts it behind them.
func _test_doors(demo: Node3D, player: CharacterBody3D, open: Array[Planner.BuildingPlan]) -> void:
	var item := open[0]
	var door := item.doors[0]
	var frame: Transform3D = door["frame"]
	var out := frame.basis.z
	var space := demo.get_world_3d().direct_space_state
	var free := func() -> bool:
		var probe := PhysicsRayQueryParameters3D.create(frame.origin + Vector3.UP + out, frame.origin + Vector3.UP - out)
		probe.exclude = [player.get_rid()]
		return space.intersect_ray(probe).is_empty()
	var seen := []
	door["open"] = true
	for step in 3:
		# From outside, then from inside; the first press shuts what the walk through the house left open.
		player.global_position = frame.origin + Vector3.UP + out * (1.4 if step < 2 else -1.4)
		player.call("face_point", frame.origin)
		await physics_frame
		await process_frame
		_press(demo, KEY_E)
		for tick in 240:
			await physics_frame
		seen.append(free.call())
	_check(seen == [false, true, false], "E opens and shuts the street door %s" % [seen])
	var all: Array = []
	for each in open:
		all.append_array(each.doors.filter(func(one: Dictionary) -> bool: return one["kind"] == &"room"))
	_check(all.size() > open.size(), "there are doors between rooms (%d)" % all.size())


## Opens the shut doors around the player, as key E does.
func _open_doors(player: CharacterBody3D) -> void:
	for doors in get_nodes_in_group(&"foundation_doors"):
		for index in doors.doors.size():
			var way: Vector3 = doors.doors[index]["frame"].origin - player.global_position
			if not doors.doors[index]["open"] and absf(way.y + 0.9) < 0.6 and Vector2(way.x, way.z).length() < 1.6:
				doors.use(index)


## Tents and huts are single models: walk from in front of the door to just inside it.
func _test_homes(plan: Planner.CityPlan, player: CharacterBody3D) -> void:
	var homes := 0
	var entered := 0
	for piece in plan.street:
		if not Kit.type_of(piece["asset"]) in Kit.HOLLOW:
			continue
		var home := Grounds.home_inside(piece)
		if home.is_empty():
			continue
		homes += 1
		var way := Vector3(home["in"].x, 0.0, home["in"].y)
		var door: Vector2 = (home["door"][0] + home["door"][1]) * 0.5
		var step := Vector3(door.x, piece["transform"].origin.y, door.y)
		player.global_position = step - way * 0.6 + Vector3.UP * 1.3
		player.velocity = Vector3.ZERO
		for tick in range(30):
			await physics_frame
		var stuck := await _walk(player, PackedVector3Array([step, step + way * 2.0]))
		_check(stuck.is_empty(), "%s can be entered: %s" % [piece["asset"], stuck])
		entered += int(stuck.is_empty())
	print("Homes entered: %d of %d" % [entered, homes])


func _test_map_edge(demo: Node, player: CharacterBody3D, result: Gen.AreaResult) -> void:
	var edge := Vector2(result.rect.end.x - 3.0, result.rect.get_center().y)
	demo.call("_put_player", edge, edge + Vector2.RIGHT)
	_key(KEY_W, true)
	for tick in range(180):
		await physics_frame
	_key(KEY_W, false)
	_check(result.rect.has_point(Vector2(player.global_position.x, player.global_position.z)) and player.is_on_floor(), "the map edge stops the player")


func _walk_garage(player: CharacterBody3D, plot: Dictionary) -> String:
	var frame: Transform3D = plot["frame"]
	var aisle := Grounds.DECK.x * 0.5
	var ramp := Grounds.DECK.x + Grounds.RAMP * 0.5
	var route := PackedVector3Array([frame * Vector3(aisle, 0.0, -1.5), frame * Vector3(aisle, 0.0, 1.0), frame * Vector3(aisle, 0.0, 3.0)])
	for level in range(1, int(plot["levels"])):
		var y := Grounds.STOREY * float(level)
		for step: Vector3 in [Vector3(ramp, y - Grounds.STOREY, 3.0), Vector3(ramp, y - Grounds.STOREY, Grounds.RAMP_FROM), Vector3(ramp, y, Grounds.RAMP_TO), Vector3(ramp, y, Grounds.RAMP_TO + 1.5), Vector3(aisle, y, Grounds.RAMP_TO + 1.5), Vector3(aisle, y, 3.0)]:
			route.append(frame * step)
	player.global_position = route[0] + Vector3.UP * 1.5
	player.velocity = Vector3.ZERO
	for tick in range(40):
		await physics_frame
	return await _walk(player, route)


# --- Independent route finding: a grid over the finished plan, not the planner's own check.

## From the street through every room of the ground floor, up the stairs, and so on to the top.
func _route(item: Planner.BuildingPlan) -> PackedVector3Array:
	var bottom: Vector3 = item.ramp["bottom"]
	var top: Vector3 = item.ramp["top"]
	var inward := Vector3(top.x - bottom.x, 0.0, top.z - bottom.z).normalized()
	var route := PackedVector3Array([bottom - inward, bottom, top])
	var from := top + inward * 0.95
	for level in item.levels:
		route.append(from)
		var leave := Vector2.INF
		if level != item.levels[-1]:
			leave = _stair_point(item, 0.62, 0.25)
		_route_level(item, level, Vector2(from.x, from.z), leave, route)
		if level != item.levels[-1]:
			var rise := item.building.floor_height
			for step: Array in [[0.62, 0.25, 0.0], [Layout.STAIR_LANDING, 0.25, 0.0], [Layout.STAIR_LENGTH - 0.58, 0.25, 0.5], [Layout.STAIR_LENGTH - 0.58, 0.75, 0.5], [Layout.STAIR_LANDING, 0.75, 1.0], [0.62, 0.75, 1.0]]:
				var point := _stair_point(item, step[0], step[1])
				from = Vector3(point.x, level.elevation + rise * step[2], point.y)
				route.append(from)
	return route


func _stair_point(item: Planner.BuildingPlan, along: float, across: float) -> Vector2:
	return item.stairs["corner"] + item.stairs["run"] * along + item.stairs["side"] * item.stairs["width"] * across


func _route_level(item: Planner.BuildingPlan, level: Planner.LevelPlan, from: Vector2, leave: Vector2, route: PackedVector3Array, cell_size := 0.2) -> void:
	var start_size := route.size()
	var bounds := item.building.world_bounds
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i((bounds.size / cell_size).ceil()) + Vector2i.ONE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var within := Geometry2D.offset_polygon(item.building.footprint, -Builder.WALL - 0.385, Geometry2D.JOIN_MITER)
	var solids: Array[PackedVector2Array] = []
	for wall: PackedVector2Array in level.partitions + level.hatches:
		solids.append(Geometry2D.offset_polyline(wall, Builder.PARTITION * 0.5 + 0.385, Geometry2D.JOIN_MITER, Geometry2D.END_SQUARE)[0])
	for room in level.rooms:
		for piece in room.furniture:
			if not Kit.FLAT.has(piece["asset"]) and piece["transform"].origin.y < level.elevation + 0.3:
				solids.append(Geometry2D.offset_polygon(Planner.outline_of(piece), 0.4, Geometry2D.JOIN_MITER)[0])
	if not item.stairs.is_empty():
		# The flights are walked separately; here only the landing counts as floor.
		solids.append(PackedVector2Array([_stair_point(item, 1.2, 0.0), _stair_point(item, 1.2, 1.0), _stair_point(item, Layout.STAIR_LENGTH, 1.0), _stair_point(item, Layout.STAIR_LENGTH, 0.0)]))
	if not item.lift.is_empty():
		for room in level.rooms:
			if room.theme == &"elevator":
				solids.append(room.room.boundary)
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var point := bounds.position + Vector2(x, y) * cell_size
			grid.set_point_solid(Vector2i(x, y), not within.any(func(part: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(point, part)))
	for solid in solids:
		var box := FoundationBlockRecord._bounds_for_boundary(solid)
		var first := Vector2i(((box.position - bounds.position) / cell_size).floor()).clamp(Vector2i.ZERO, grid.region.size - Vector2i.ONE)
		var last := Vector2i(((box.end - bounds.position) / cell_size).ceil()).clamp(Vector2i.ZERO, grid.region.size - Vector2i.ONE)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				if Geometry2D.is_point_in_polygon(bounds.position + Vector2(x, y) * cell_size, solid):
					grid.set_point_solid(Vector2i(x, y))
	var landing := PackedVector2Array()
	for room in level.rooms:
		if room.theme == &"stairs":
			landing = room.room.boundary
	var cell := _free_cell(grid, bounds, cell_size, from, landing if level.index > 0 else PackedVector2Array())
	if cell.x < 0 and cell_size > 0.1:
		_route_level(item, level, from, leave, route, 0.1)
		return
	_close_pockets(grid, cell, bounds, cell_size, level)
	# Visit one free spot in every room that is reachable through a full-width door.
	var pending := level.rooms.filter(func(room: Planner.RoomPlan) -> bool: return not room.theme in [&"elevator", &"stairs"])
	while not pending.is_empty():
		var best: Array[Vector2i] = []
		var best_room: Planner.RoomPlan
		for room: Planner.RoomPlan in pending:
			var goal := _free_cell(grid, bounds, cell_size, room.room.label_point, room.room.boundary)
			var path: Array[Vector2i] = []
			if goal.x >= 0:
				path = grid.get_id_path(cell, goal)
			if not path.is_empty() and (best.is_empty() or path.size() < best.size()):
				best = path
				best_room = room
		if best_room == null:
			break
		_append_path(route, best, bounds, cell_size, level.elevation)
		cell = best[-1]
		pending.erase(best_room)
	var way_out: Array[Vector2i] = []
	if leave.is_finite():
		var foot := _free_cell(grid, bounds, cell_size, leave, landing)
		if foot.x >= 0:
			way_out = grid.get_id_path(cell, foot)
		_append_path(route, way_out, bounds, cell_size, level.elevation)
	# A coarse grid can miss a 1.1 m doorway in a rotated building; retry before judging.
	if (not pending.is_empty() or (leave.is_finite() and way_out.is_empty())) and cell_size > 0.1:
		route.resize(start_size)
		_route_level(item, level, from, leave, route, 0.1)
		return
	_check(not leave.is_finite() or not way_out.is_empty(), "the stairs of %s can be reached on floor %d" % [item.building.stable_id, level.index + 1])
	for room: Planner.RoomPlan in pending:
		_check(room.room.area < 4.0, "%s on floor %d of %s can be reached on foot" % [room.label(), level.index + 1, item.building.stable_id])


func _append_path(route: PackedVector3Array, path: Array[Vector2i], bounds: Rect2, cell_size: float, elevation: float) -> void:
	for step in path:
		var point := bounds.position + Vector2(step) * cell_size
		route.append(Vector3(point.x, elevation, point.y))


func _free_cell(grid: AStarGrid2D, bounds: Rect2, cell_size: float, target: Vector2, inside := PackedVector2Array()) -> Vector2i:
	var best := Vector2i(-1, -1)
	var distance := INF
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var point := bounds.position + Vector2(x, y) * cell_size
			if grid.is_point_solid(Vector2i(x, y)) or point.distance_squared_to(target) >= distance or (not inside.is_empty() and not Geometry2D.is_point_in_polygon(point, inside)):
				continue
			distance = point.distance_squared_to(target)
			best = Vector2i(x, y)
	return best


## Closes every cell that cannot be reached from the door. A room whose floor is mostly closed off
## stays unreachable; a sliver of floor behind a counter is no reason to fail.
func _close_pockets(grid: AStarGrid2D, start: Vector2i, bounds: Rect2, cell_size: float, level: Planner.LevelPlan) -> void:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if grid.is_in_boundsv(cell + step) and not grid.is_point_solid(cell + step) and not seen.has(cell + step):
				seen[cell + step] = true
				queue.append(cell + step)
	for room in level.rooms:
		var free: Array[Vector2i] = []
		var open := 0
		for y in range(grid.region.size.y):
			for x in range(grid.region.size.x):
				var cell := Vector2i(x, y)
				if not grid.is_point_solid(cell) and Geometry2D.is_point_in_polygon(bounds.position + Vector2(cell) * cell_size, room.room.boundary):
					free.append(cell)
					open += int(seen.has(cell))
		for cell in free:
			if open * 2 < free.size() or not seen.has(cell):
				grid.set_point_solid(cell)


func _room_count(item: Planner.BuildingPlan, route: PackedVector3Array) -> int:
	var count := 0
	for level in item.levels:
		for room in level.rooms:
			for point in route:
				if absf(point.y - level.elevation) < 0.1 and Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), room.room.boundary):
					count += 1
					break
	return count


## Holds the real W key and steers along the route. Returns "" or a description of where it got stuck.
func _walk(player: CharacterBody3D, route: PackedVector3Array) -> String:
	_key(KEY_W, true)
	var problem := ""
	for index in range(route.size()):
		var target := route[index]
		var from := player.global_position
		var limit := 240 + int(Vector2(from.x - target.x, from.z - target.z).length() * 30.0)
		var ticks := 0
		while Vector2(player.global_position.x - target.x, player.global_position.z - target.z).length() > 0.15:
			player.call("face_point", target)
			_open_doors(player)
			await physics_frame
			ticks += 1
			if ticks > limit:
				problem = "stuck at %s on the way to %s (waypoint %d of %d)" % [player.global_position, target, index, route.size()]
				for hit in player.get_slide_collision_count():
					var contact := player.get_slide_collision(hit)
					problem += ", against %s at %s" % [contact.get_collider_shape(), contact.get_position()]
				break
		# The ramp's ends are on the slope; from the front door on, height has to match the floor.
		if problem.is_empty() and index > 2 and absf(player.global_position.y - 0.9 - target.y) > 0.35:
			problem = "at height %.2f instead of %.2f at waypoint %d" % [player.global_position.y - 0.9, target.y, index]
		if not problem.is_empty():
			break
	_key(KEY_W, false)
	return problem


## On foot from the street up the hill, over the bridge and through both gates to the hall, and up onto the wall and
## round its corner.
func _test_castle(plan: Planner.CityPlan, player: CharacterBody3D, region: Region) -> void:
	var at: Vector2 = region.castle["at"]
	var out: Vector2 = region.castle["out"]
	var side := (-out).orthogonal()
	var route := PackedVector3Array()
	for spot: Vector2 in [Vector2(-79, 91), Vector2(-79, 70), Vector2(-40, 70), Vector2(0, 70), Vector2(0, 56), Vector2(0, 44), Vector2(0, 20), Vector2(0, 2), Vector2(0, -4)]:
		var point := at + side * spot.x + out * spot.y
		route.append(Vector3(point.x, maxf(region.height_at(point), region.height_at(at) if spot.y < 57.0 else -INF), point.y))
	player.global_position = route[0] + Vector3.UP
	await physics_frame
	var stuck := await _walk(player, route)
	_check(stuck.is_empty() and route[-1].y > route[0].y + 10.0, "a road leads %.0f m up to the castle and through its gates %s" % [route[-1].y - route[0].y, stuck])
	# The stairs nearest to the gate, on the inside of the front.
	var steps: Dictionary = plan.street.filter(func(piece: Dictionary) -> bool: return Kit.type_of(piece["asset"]) == "castle_wall_stair" and (Vector2(piece["transform"].origin.x, piece["transform"].origin.z) - at).dot(out) > 40.0)[0]
	var frame: Transform3D = steps["transform"]
	var stretch: float = steps["scale"].x
	# To the corner of the castle, through the tower there and out along the next wall.
	var half := signf((Vector2(frame.origin.x, frame.origin.z) - at).dot(side))
	var climb := PackedVector3Array()
	for spot: Vector3 in [Vector3(-3.4, 0, -2.1), Vector3(-2.6, 0, -2.1), Vector3(1.2, 3.1, -2.1), Vector3(1.5, 3.1, -1.36), Vector3(-1.9, 6.2, -1.36), Vector3(-1.9, 6.2, 0.0)]:
		climb.append(frame * Vector3(spot.x * stretch, spot.y, spot.z))
	for spot: Vector2 in [Vector2(44, 44), Vector2(44, 30)]:
		var point := at + side * spot.x * half + out * spot.y
		climb.append(Vector3(point.x, climb[-1].y, point.y))
	player.global_position = climb[0] + Vector3.UP
	await physics_frame
	stuck = await _walk(player, climb)
	_check(stuck.is_empty(), "stairs lead up to the walk on the castle wall, and round the corner through a tower %s" % stuck)


## Puts the player at the top floor's elevator, rides to the ground, steps out, and rides up again.
func _ride(demo: Node, player: CharacterBody3D, item: Planner.BuildingPlan) -> bool:
	var top := item.levels.size() - 1
	var center: Vector2 = item.lift["center"]
	var out: Vector2 = item.lift["out"]
	var outside: Vector2 = center + out * (item.lift["half"].y + 0.75)
	player.global_position = Vector3(outside.x, item.levels[top].elevation + 1.0, outside.y)
	player.velocity = Vector3.ZERO
	await physics_frame
	var elevator: Elevator = demo.call("elevator_here")
	if elevator == null:
		_check(false, "%s has no elevator at its shaft" % item.building.stable_id)
		return false
	for trip: Array in [[top, 0], [0, top]]:
		var from: int = trip[0]
		var to: int = trip[1]
		# Until the car is there, its door has to hold.
		if not elevator.is_ready_at(from):
			_key(KEY_W, true)
			for tick in range(30):
				player.call("face_point", Vector3(center.x, 0.0, center.y))
				await physics_frame
			_key(KEY_W, false)
			if elevator.is_inside(player.global_position) or absf(player.global_position.y - 0.9 - item.levels[from].elevation) > 0.3:
				_check(false, "%s: a shaft door is open without the car" % item.building.stable_id)
				return false
			_press(demo, KEY_E)
		if not await _wait_for(elevator, from):
			_check(false, "%s: the car does not come to floor %d" % [item.building.stable_id, from + 1])
			return false
		var stuck := await _walk(player, PackedVector3Array([Vector3(center.x, item.levels[from].elevation, center.y)]))
		_press(demo, (KEY_1 + to) as Key)
		if not stuck.is_empty() or not await _wait_for(elevator, to):
			_check(false, "%s: the ride to floor %d fails %s" % [item.building.stable_id, to + 1, stuck])
			return false
		stuck = await _walk(player, PackedVector3Array([Vector3(outside.x, item.levels[to].elevation, outside.y)]))
		if not stuck.is_empty() or absf(player.global_position.y - 0.9 - item.levels[to].elevation) > 0.3:
			_check(false, "%s: the player does not get out at floor %d %s" % [item.building.stable_id, to + 1, stuck])
			return false
	return true


func _wait_for(elevator: Elevator, level: int) -> bool:
	for tick in range(1200):
		if elevator.is_ready_at(level):
			return true
		await physics_frame
	return false


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press(demo: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	demo.call("_unhandled_input", event)


static func _area(polygons: Array[PackedVector2Array]) -> float:
	var total := 0.0
	for polygon in polygons:
		total += absf(FoundationBlockRecord._signed_area(polygon))
	return total


func _check(condition: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if condition else "FAIL", message])
	if not condition:
		_failures.append(message)
