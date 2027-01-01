extends SceneTree

## Every city has what its people need, in proportion, near where they live and open to visitors.
## godot --headless --path . --script res://tests/run_services_tests.gd -- --seed=42 --period=medieval

const Region = preload("res://addons/foundation/city/city_region.gd")
const Services = preload("res://addons/foundation/city/city_services.gd")
const Tile = preload("res://addons/foundation/city/city_tile.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const CityTests = preload("res://tests/run_city_tests.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Furniture = preload("res://addons/foundation/city/city_furniture.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Brands = preload("res://addons/foundation/city/city_brands.gd")
const Letters = preload("res://addons/foundation/city/city_letters.gd")
const Doors = preload("res://addons/foundation/city/city_doors.gd")
const Plans = preload("res://addons/foundation/city/city_plans.gd")
const Grounds = preload("res://addons/foundation/city/city_grounds.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")

## What one must find inside, where the period has it.
const INSIDE := {&"school": "pupil_desk", &"court": "judge_bench", &"library": "library_shelf", &"police": "evidence_board", &"grocery": "produce_stand", &"bakery": "bakery_case", &"pharmacy": "potion_shelf", &"college": "blackboard", &"town_hall": "public_benches"}

var _failures := PackedStringArray()


func _initialize() -> void:
	var seed := 1337
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			seed = int(argument.get_slice("=", 1))
		elif argument.begins_with("--period="):
			Kit.use(StringName(argument.get_slice("=", 1)))
	_check(Services.NEEDS.values().all(func(facts: Dictionary) -> bool: return facts["names"].size() == Kit.PERIODS.size()), "every service has a name for each period, or none")
	for radius in [1, 2, 4]:
		var other := Region.new(seed, radius)
		var kinds: Dictionary = {}
		for tile in other.city_tiles():
			for need: StringName in other.needs(tile):
				if Services.NEEDS[need].has("per"):
					kinds[need] = true
		_check(kinds.size() == Services.NEEDS.keys().filter(func(need: StringName) -> bool: return Services.NEEDS[need].has("per") and not Services.title(need).is_empty()).size(), "a city of radius %d has all %d services" % [radius, kinds.size()])
	_test_lettering()
	_test_city(Region.new(seed, 3))
	_test_outskirts(Region.new(seed, 3))
	_test_rooms(Region.new(seed, 3))
	_test_skyline(Region.new(seed, 3))
	print("Foundation services assertions: %s" % ("PASS" if _failures.is_empty() else "FAIL (%d)" % _failures.size()))
	quit(0 if _failures.is_empty() else 1)


func _check(condition: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if condition else "FAIL", message])
	if not condition:
		_failures.append(message)


## Whatever a business is called, its name and logo stay on its board, whatever the shape of that.
func _test_lettering() -> void:
	var over := PackedStringArray()
	var signs := 0
	var faces: Dictionary = {}
	for trade: Array in Brands.TRADES[Kit.period]:
		for name: String in trade[4]:
			for pick in range(0, 400, 23):
				var brand := Brands.named(name.replace("%s", "Featherstone").replace("%p", "Hillside"), trade[1], trade[2], pick)
				faces[brand["face"]] = true
				for size: Vector2 in [Vector2(1.9, 0.5), Vector2(5.8, 0.7), Vector2(0.7, 0.7), Vector2(2.4, 1.2)]:
					var labels: Array[Dictionary] = []
					Brands.write(labels, brand, Transform3D.IDENTITY, size, Color.BLACK)
					signs += 1
					var mesh := Letters.build(labels, func(color: Color) -> Color: return color)
					var drawn := mesh.get_aabb() if mesh != null else AABB(Vector3.ONE * 100.0, Vector3.ZERO)
					if drawn.position.x < -size.x * 0.5 - 0.02 or drawn.end.x > size.x * 0.5 + 0.02 or drawn.position.y < -size.y * 0.5 - 0.02 or drawn.end.y > size.y * 0.5 + 0.02:
						over.append("%s on %s: %s" % [brand["name"], size, drawn])
	_check(over.is_empty(), "%d signs in %d typefaces keep to their board %s" % [signs, faces.size(), over.slice(0, 4)])
	# Everything written on a board of the kit stands off from it, three to one or better.
	var pale := PackedStringArray()
	var boards := 0
	for asset: StringName in Kit.PIECES:
		for board: String in Kit.PIECES[asset].get("boards", {}) if not Kit.PIECES[asset].has("glazed") else {}:
			if not board.begins_with("sign") and not board.begins_with("price"):
				continue
			boards += 1
			if not Kit.PIECES[asset].get("faces", {}).has(board):
				pale.append("%s %s has no colour" % [asset, board])
				continue
			var back := Color(Kit.PIECES[asset]["faces"][board]).srgb_to_linear().get_luminance()
			var extent: Array = Kit.PIECES[asset]["boards"][board]
			var frame := Transform3D(Basis(Vector3.UP, deg_to_rad(extent[2]) if extent.size() > 2 else 0.0), Kit.anchor(asset, board))
			for pick in range(0, 140, 7):
				var labels: Array[Dictionary] = []
				Brands.label(labels, Brands.named("Hillside", "star", "bold", pick), asset, Transform3D.IDENTITY)
				for label in labels:
					# A piece can have several boards: only what is written on this one.
					var at := frame.affine_inverse() * (label["transform"] as Transform3D).origin
					if absf(at.x) > extent[0] * 0.5 or absf(at.y) > extent[1] * 0.5 or absf(at.z) > 0.05:
						continue
					var ink := (label["color"] as Color).srgb_to_linear().get_luminance()
					if (maxf(ink, back) + 0.05) / (minf(ink, back) + 0.05) < 3.0:
						pale.append("%s %s in %s on %s" % [asset, board, label["color"].to_html(false), Kit.PIECES[asset]["faces"][board]])
						break
	_check(pale.is_empty(), "%d boards can be read %s" % [boards, pale.slice(0, 6)])


func _test_city(region: Region) -> void:
	var people := Services.population(region)
	var where: Dictionary = {}
	var missing := PackedStringArray()
	var closed := PackedStringArray()
	var empty := PackedStringArray()
	var lost := PackedStringArray()
	var crowded := PackedStringArray()
	var living := 0.0
	var buildings := 0
	var shut := 0
	var stairs := 0
	var names: Dictionary = {}
	var nameless := PackedStringArray()
	var odd := PackedStringArray()
	var venues: Dictionary = {}
	var garages := 0
	for tile in region.city_tiles():
		var needs := region.needs(tile)
		var result := Tile.generate(region, tile)
		if region.zone(tile) != Region.WILD and result.world.get_blocks().reduce(func(sum: float, block: FoundationBlockRecord) -> float: return sum + block.area, 0.0) < 0.97 * Region.tile_rect(tile).get_area():
			lost.append(str(tile))
		if needs.is_empty() and Kit.period != Kit.MODERN:
			continue
		var plan := Planner.survey(result)
		for item in plan.buildings:
			buildings += 1
			if item.kind in Brands.KINDS and item.look.title.is_empty():
				nameless.append("%s in %s" % [item.kind, tile])
			elif not item.look.title.is_empty() and item.need != &"fuel" and item.look.title != (Services.title(item.need) if not item.need.is_empty() else ""):
				# Gas stations are chains, and a police station is just that.
				names[item.look.title] = names.get(item.look.title, 0) + 1
			if item.enterable and not item.look.venue.is_empty():
				venues[item.look.venue] = venues.get(item.look.venue, 0) + 1
				Planner.outline(result, item)
				Planner.furnish(result, item)
				var problem := _venue_problem(item)
				if not problem.is_empty():
					odd.append("%s in %s %s" % [item.look.title, tile, problem])
			shut += int(item.closed_reason == Planner.NO_ENTRANCE)
			stairs += int(item.enterable and item.ramp.has("steps"))
			var floors: int = item.building.floor_count
			living += {Layout.HOUSE: 1.0, Layout.APARTMENTS: 1.0, Layout.FLATS_OVER_SHOP: 1.0 - 1.0 / floors}.get(item.kind, 0.0) * item.building.gross_floor_area / 40.0
		for plot in plan.plots:
			if plot["kind"] == Grounds.GARAGE:
				garages += 1
				var problem := _deck_problem(result, plot)
				if not problem.is_empty():
					odd.append("the parking garage in %s %s" % [tile, problem])
		if needs.any(func(need: StringName) -> bool: return Services.NEEDS[need].has("site")):
			for problem in CityTests.street_problems(result, plan).slice(0, 3):
				crowded.append("%s: %s" % [tile, problem])
		for need: StringName in needs:
			var first := not where.has(need)
			where.get_or_add(need, []).append(tile)
			if plan.plots.any(func(plot: Dictionary) -> bool: return plot.get("need", &"") == need):
				continue
			var found := plan.buildings.filter(func(item: Planner.BuildingPlan) -> bool: return item.need == need)
			if found.size() != 1:
				missing.append("%s at %s" % [need, tile])
			elif not found[0].enterable:
				closed.append("%s at %s: %s" % [need, tile, found[0].closed_reason])
			elif need == &"fuel":
				Planner.outline(result, found[0])
				Planner.furnish(result, found[0])
				var problem := _station_problem(found[0])
				if not problem.is_empty():
					empty.append("%s at %s: %s" % [need, tile, problem])
			elif first and INSIDE.has(need) and Kit.TYPES.has(INSIDE[need]):
				Planner.outline(result, found[0])
				Planner.furnish(result, found[0])
				var pieces := 0
				for level in found[0].levels:
					for room in level.rooms:
						pieces += room.furniture.filter(func(piece: Dictionary) -> bool: return Kit.type_of(piece["asset"]) == INSIDE[need]).size()
				if pieces == 0:
					empty.append("%s at %s has no %s" % [need, tile, INSIDE[need]])
	var twice := names.keys().filter(func(name: String) -> bool: return names[name] > 1)
	_check(nameless.is_empty() and twice.is_empty(), "%d businesses, no two of one name %s %s" % [names.size(), twice, nameless.slice(0, 4)])
	_check(odd.is_empty(), "%s and %d parking garages are laid out for their visitors %s" % [venues, garages, odd])
	_check(missing.is_empty(), "every service has its building or its place %s" % missing)
	_check(closed.is_empty(), "every service is open %s" % closed)
	_check(shut * 100 <= buildings, "%d of %d buildings have stairs to the door, and %d have no room for them" % [stairs, buildings, shut])
	_check(empty.is_empty(), "they are furnished for what they do %s" % empty)
	_check(lost.is_empty(), "every tile is divided into blocks without a gap %s" % lost)
	_check(crowded.is_empty(), "nothing on their grounds stands in the way of anything else %s" % crowded)
	if Kit.period == Kit.MODERN:
		_check(absf(living / people - 1.0) < 0.25, "about %d people live there, and the plan reckoned with %d" % [living, people])
	for need: StringName in where:
		if not Services.NEEDS[need].has("per"):
			# The castle: there is one, however many live in the town.
			continue
		var wanted := maxi(1, roundi(float(people) / Services.NEEDS[need]["per"]))
		if where[need].size() != wanted:
			_check(false, "%d of %s, %d wanted" % [where[need].size(), need, wanted])
	for rule: Array in [[&"grocery", 1.5], [&"school", 2.3], [&"fire", 3.2]]:
		if not where.has(rule[0]):
			continue
		var far := 0.0
		for tile in region.city_tiles():
			var near: float = where[rule[0]].map(func(at: Vector2i) -> float: return Vector2(at).distance_to(tile)).min()
			far += near * Services.PEOPLE.get(region.district(tile), 0) / float(people)
		_check(far < rule[1], "people live %.1f tiles from a %s on average" % [far, rule[0]])


## Who comes in finds the way open, meets the tickets before the seats, and sees a vault door only where there is a vault.
static func _venue_problem(item: Planner.BuildingPlan) -> String:
	var facts: Dictionary = Plans.VENUES[item.look.venue]
	var inward := Planner._inward(item.building.footprint, item.door_start, item.door_end)
	var middle := (item.door_start + item.door_end) * 0.5
	var rooms := item.levels[0].rooms
	var entered := rooms.filter(func(room: Planner.RoomPlan) -> bool: return Geometry2D.is_point_in_polygon(middle + inward, room.room.boundary))
	if entered.is_empty():
		return "opens into a wall"
	if not Plans.suits(item.look.venue, item.building.footprint_area):
		return "has %d square metres" % item.building.footprint_area
	var clear := Planner._door_zone(item.door_start, item.door_end, inward, 1.8, 0.1)
	for piece: Dictionary in entered[0].furniture:
		if piece["transform"].origin.y < item.floor.elevation + 0.3 and piece["size"].y > 0.1 and not Geometry2D.intersect_polygons(Planner.outline_of(piece), clear).is_empty():
			return "has %s behind its door" % piece["asset"]
	var leads := func(theme: StringName) -> Array:
		var inner := rooms.filter(func(room: Planner.RoomPlan) -> bool: return room.theme == theme)
		return [] if inner.is_empty() else item.levels[0].portals.filter(func(portal: RefCounted) -> bool: return inner[0].room.room_id in [portal.room_a_id, portal.room_b_id])
	if facts.has("foyer"):
		if entered[0].theme != facts["foyer"]:
			return "opens into its %s" % entered[0].theme
		if not entered[0].furniture.any(func(piece: Dictionary) -> bool: return Kit.type_of(piece["asset"]) == "ticket_counter"):
			return "sells no tickets"
		var ways: Array = leads.call(item.look.venue)
		if ways.is_empty() or ways.any(func(portal: RefCounted) -> bool: return not entered[0].room.room_id in [portal.room_a_id, portal.room_b_id]):
			return "has %d ways to its seats" % ways.size()
	var vaults := item.doors.filter(func(door: Dictionary) -> bool: return door["kind"] == &"vault")
	if Kit.TYPES.has("vault_door") and &"vault" in facts["ground"] and (vaults.size() != 1 or leads.call(&"vault").size() != 1):
		return "has %d vault doors" % vaults.size()
	for door: Dictionary in vaults:
		var behind: Vector3 = door["frame"] * Vector3(0.0, 0.0, -0.8)
		if not rooms.any(func(room: Planner.RoomPlan) -> bool: return room.theme == &"vault" and Geometry2D.is_point_in_polygon(Vector2(behind.x, behind.z), room.room.boundary)):
			return "has a vault door without a vault"
	return ""


## Nothing anybody can see stands on the ramps of a garage, and there is a panel along every open edge.
static func _deck_problem(result: RefCounted, plot: Dictionary) -> String:
	var context := Builder.Context.new(result, null)
	var parent := Node3D.new()
	Builder._build_garage(context, parent, plot)
	parent.free()
	var frame: Transform3D = plot["frame"]
	var deck := Grounds.DECK
	var wide := deck.x + Grounds.RAMP
	var walls: PackedVector3Array = context.surface("paint").vertices
	var bays: Array[Transform3D] = []
	var size := Vector3.ZERO
	for key: Array in context.instances:
		if Kit.type_of(key[1]).begins_with("garage_bay"):
			size = Kit.SIZES[key[1]]
			bays.assign(context.instances[key])
	for level in int(plot["levels"]) - 1:
		var y := float(level) * Grounds.STOREY
		var from := frame * Vector3(deck.x + Grounds.RAMP * 0.5, y + 0.6, 1.0)
		var to := frame * Vector3(deck.x + Grounds.RAMP * 0.5, y + 0.6, Grounds.RAMP_FROM + 1.0)
		for index in range(0, walls.size(), 3):
			if Geometry3D.segment_intersects_triangle(from, to, walls[index], walls[index + 1], walls[index + 2]) != null:
				return "has something before the ramp on level %d" % level
		var edges: Array[Vector3] = []
		for step in 20:
			var share := (float(step) + 0.5) / 20.0
			edges.append(Vector3(0.1, y + 0.5, share * deck.y))
			edges.append(Vector3(share * wide, y + 0.5, deck.y - 0.1))
			if level > 0:
				edges.append(Vector3(share * wide, y + 0.5, 0.1))
		for edge in edges:
			if not bays.any(func(bay: Transform3D) -> bool:
				var local := bay.affine_inverse() * (frame * edge)
				return absf(local.x) < size.x * 0.5 + 0.05 and local.y > -0.1 and local.y < size.y and local.z > size.z * 0.5 - 0.7 and local.z < size.z * 0.5 + 0.2):
				return "lacks a panel on level %d at %s" % [level, edge]
	return ""


## Shut, the leaves of a garage door fill its opening. Open, there is room to walk through.
static func _garage_problem(door: Dictionary) -> String:
	var frame := Kit.door_part(door["asset"], "_frame")
	var low := Kit.anchor(frame, "door_left")
	var high := Kit.anchor(frame, "door_right")
	for far: float in [0.0, 1.0]:
		var shut := AABB()
		for side: String in Doors.leaves(door):
			var leaf: StringName = Doors.leaves(door)[side][0]
			var least: Array = Kit.PIECES[leaf]["min"]
			var own := AABB(Vector3(least[0], least[1], least[2]), Kit.SIZES[leaf])
			var box: AABB = Transform3D(Basis.IDENTITY, Doors.leaves(door)[side][1]) * Doors.swung(door, far, 1.0 if side.is_empty() else -1.0, own) * own
			shut = box if shut.size == Vector3.ZERO else shut.merge(box)
			if far == 1.0 and box.intersects(AABB(Vector3(low.x + 0.25, 0.1, -2.5), Vector3(high.x - low.x - 0.5, 1.9, 4.0))):
				return "the open leaf is in the way at %s" % box
		if far == 0.0 and (absf(shut.position.x - low.x) > 0.05 or absf(shut.end.x - high.x) > 0.05 or absf(shut.position.y) > 0.05 or absf(shut.end.y - high.y) > 0.05 or absf(shut.get_center().z) > 0.2 or absf(low.z - Kit.anchor(frame, "hinge").z) > 0.05):
			return "the leaf at %s does not fill its opening" % shut
	return ""


## The front of a gas station is one model: its door is the door of the shop, and behind its open bay is a workshop.
static func _station_problem(item: Planner.BuildingPlan) -> String:
	for piece: Dictionary in item.look.parts:
		var asset: StringName = piece["asset"]
		if Kit.type_of(asset) != "station_front":
			continue
		var door: Vector3 = piece["transform"] * Vector3(Kit.doorway(asset).get_center().x, 0.0, 0.0)
		if Vector2(door.x, door.z).distance_to((item.door_start + item.door_end) * 0.5) > 0.15:
			return "the door is beside that of its front"
		if not Kit.PIECES[asset]["anchors"].has("bay_left"):
			return ""
		var bay: Vector3 = piece["transform"] * ((Kit.anchor(asset, "bay_left") + Kit.anchor(asset, "bay_right")) * 0.5)
		if not item.doors.any(func(gate: Dictionary) -> bool: return gate["kind"] == &"gate" and Vector2(gate["frame"].origin.x - bay.x, gate["frame"].origin.z - bay.z).length() < 0.15):
			return "no gate in its bay"
		for room in item.levels[0].rooms:
			if room.theme == &"workshop":
				var types := room.furniture.map(func(each: Dictionary) -> String: return Kit.type_of(each["asset"]))
				return "" if "workbench" in types and ("car" in types or "classic_vehicle" in types) else "a workshop with %s" % [types]
		return "no workshop"
	return "it has no front" if Kit.TYPES.has("station_front") else ""


## Farms are few and large; suburbs repeat a handful of houses with a fenced yard behind each.
func _test_outskirts(region: Region) -> void:
	for tile in region.city_tiles():
		var district := region.district(tile)
		if not district in [&"country", &"suburb", &"gated"] or region.has_river(tile):
			continue
		var result := Tile.generate(region, tile)
		var plan := Planner.survey(result)
		var problems := CityTests.street_problems(result, plan)
		_check(problems.is_empty(), "%s: nothing stands in the way of anything else %s" % [tile, problems.slice(0, 3)])
		var count := func(type: String) -> int: return plan.street.filter(func(piece: Dictionary) -> bool: return Kit.type_of(piece["asset"]) == type).size()
		if district == &"country":
			var farms := plan.buildings.filter(func(item: Planner.BuildingPlan) -> bool: return item.building.has_meta(&"farm"))
			_check(farms.size() >= 2 and plan.buildings.size() <= 15, "%s: %d farms and %d buildings in all" % [tile, farms.size(), plan.buildings.size()])
			_check(farms.all(func(item: Planner.BuildingPlan) -> bool: return item.enterable), "%s: every farmhouse is open" % tile)
			var fields := 0.0
			for piece in plan.street:
				fields += piece["size"].x * piece["size"].z if Kit.type_of(piece["asset"]) == "crop_field" else 0.0
			_check(not Kit.TYPES.has("crop_field") or fields > 7500.0, "%s: %d m² of field, %d rows of trees" % [tile, fields, count.call("tree_line")])
			continue
		var shapes: Dictionary = {}
		for item in plan.buildings.filter(func(item: Planner.BuildingPlan) -> bool: return item.building.has_meta(&"plan")):
			shapes.get_or_add(item.building.get_meta(&"plan"), []).append(snappedf(item.building.footprint_area, 0.5))
		var houses: int = shapes.values().reduce(func(sum: int, areas: Array) -> int: return sum + areas.size(), 0)
		_check(shapes.size() in [3, 4] and shapes.values().all(func(areas: Array) -> bool: return areas.max() - areas.min() <= 1.0), "%s: %d houses of %d plans" % [tile, houses, shapes.size()])
		var garages: int = count.call("garage") + count.call("garage_frame")
		_check(not Kit.TYPES.has("garage") or garages > houses / 10, "%s: %d garages" % [tile, garages])
		var doors: Array[Dictionary] = []
		for item in plan.enterable():
			doors.append_array(item.doors.filter(func(door: Dictionary) -> bool: return door["kind"] == &"garage"))
		var stuck := PackedStringArray()
		for door in doors:
			var problem := _garage_problem(door)
			if not problem.is_empty():
				stuck.append("%s: %s" % [door["asset"], problem])
		_check(doors.size() == count.call("garage_frame") and stuck.is_empty(), "%s: %d garage doors that open and shut %s" % [tile, doors.size(), stuck.slice(0, 3)])
		_check(not Kit.TYPES.has("privacy_fence") or count.call("privacy_fence") > houses * 4, "%s: %d pieces of fence round the yards" % [tile, count.call("privacy_fence")])


## A room has what makes it that room, and everybody in the rows can see what they came for.
func _test_rooms(region: Region) -> void:
	var wanted := 0
	var lacking: Dictionary = {}
	var seats := 0
	var turned := PackedStringArray()
	var hidden := PackedStringArray()
	var lifts := 0
	for tile: Vector2i in [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(0, -1)]:
		var result := Tile.generate(region, tile)
		var plan := Planner.survey(result)
		for index in range(0, plan.buildings.size(), 3):
			var item := plan.buildings[index]
			if not item.enterable:
				continue
			Planner.outline(result, item)
			Planner.furnish(result, item)
			lifts += int(not item.lift.is_empty())
			for level in item.levels:
				for room in level.rooms:
					var theme: Dictionary = Furniture.THEMES[room.theme]
					var types: Dictionary = {}
					for piece in room.furniture:
						types[Kit.type_of(piece["asset"])] = true
					for choice: Variant in theme.get("wall", []).slice(0, theme.get("must", 0)):
						var names: Array = (choice if choice is Array else [choice]).filter(func(name: StringName) -> bool: return Furniture.WALL_GROUPS[name].any(func(part: Array) -> bool: return Kit.TYPES.has(part[0])))
						if names.is_empty() or room.theme in [&"wc", &"washroom"] and names[0] == &"basin" and not Kit.TYPES.has("toilet"):
							# Nobody looked for a basin beside a privy.
							continue
						wanted += 1
						# What a period has in its place counts too, such as jars for a fridge.
						if not (choice if choice is Array else [choice]).any(func(name: StringName) -> bool: return Furniture.WALL_GROUPS[name].any(func(part: Array) -> bool: return types.has(part[0]) or types.has(Kit._catalog["swaps"].get(part[0], "")))):
							var what := "%s in %s" % [names[0], room.theme]
							lacking[what] = lacking.get(what, 0) + 1
					if theme.has("focus"):
						var stages: Array = theme["focus"]["stage"].map(func(name: StringName) -> String: return Furniture.WALL_GROUPS[name][0][0])
						var stage := room.furniture.filter(func(piece: Dictionary) -> bool: return Kit.type_of(piece["asset"]) in stages)
						for row: StringName in theme["focus"]["rows"]:
							for piece in room.furniture:
								if stage.is_empty() or Kit.type_of(piece["asset"]) != Furniture.CENTER_GROUPS[row][0][0]:
									continue
								if piece["transform"].origin.distance_to(stage[0]["transform"].origin) < 2.4 and piece["transform"].basis.z.dot(stage[0]["transform"].basis.z) > 0.9:
									# Where teachers have no desk of their own, theirs looks like those of the pupils.
									continue
								seats += 1
								var sight := PackedVector2Array([Vector2(piece["transform"].origin.x, piece["transform"].origin.z), Vector2(stage[0]["transform"].origin.x, stage[0]["transform"].origin.z)])
								for other in room.furniture:
									if Kit.type_of(other["asset"]) not in stages and other["size"].y > 1.5 and other["transform"].origin.y < level.elevation + 0.3 and not Geometry2D.intersect_polyline_with_polygon(sight, Planner.outline_of(other)).is_empty():
										hidden.append("%s behind %s in %s" % [piece["id"], other["asset"], room.theme])
								if piece["transform"].basis.z.normalized().dot((stage[0]["transform"].origin - piece["transform"].origin).normalized()) < 0.5:
									turned.append("%s in %s" % [piece["id"], room.theme])
	var lacks: int = lacking.values().reduce(func(sum: int, count: int) -> int: return sum + count, 0)
	_check(lacks * 25 <= wanted, "at most one essential piece of furniture in 25 has no room: %d of %d %s" % [lacks, wanted, lacking])
	_check(hidden.is_empty(), "nothing stands between %d rows of seats and their stage %s" % [seats, hidden.slice(0, 3)])
	_check(turned.is_empty(), "all %d rows of seats face the stage %s" % [seats, turned.slice(0, 3)])
	_check(District.level()["motor"] or lifts == 0, "%d lifts" % lifts)


## Buildings are as high as their time could build, every floor stands on the one below, and a tower is one
## building from the pavement to its top.
func _test_skyline(region: Region) -> void:
	var limit: int = District.level().get("rise", District.level()["floors"])
	var highest := 0
	var wrong := PackedStringArray()
	var towers := 0
	var makes: Dictionary = {}
	var street := Vector2.ZERO
	for tile in region.city_tiles():
		var result := Tile.generate(region, tile)
		var plan := Planner.survey(result)
		for item in plan.buildings:
			var floors: int = item.building.floor_count
			var below := item.building.footprint
			var at := item.building.height
			for stage: Dictionary in item.look.stages:
				floors += stage["floors"]
				if absf(stage["from"] - at) > 0.01 or Geometry2D.offset_polygon(below, 0.05).is_empty() or not Geometry2D.clip_polygons(stage["outline"], Geometry2D.offset_polygon(below, 0.05)[0]).is_empty():
					wrong.append("%s: a floor hangs in the air" % item.building.stable_id)
				below = stage["outline"]
				at = stage["to"]
			highest = maxi(highest, floors)
			if item.look.family.is_empty():
				if floors > 13 and not item.building.has_meta(&"church"):
					wrong.append("%s: %d floors, but no tower" % [item.building.stable_id, floors])
				continue
			towers += 1
			makes[item.look.family] = true
			Planner.outline(result, item)
			for wall in Planner.walls(item):
				for level in item.building.floor_count:
					var bays: Array = item.fronts.filter(func(front: Dictionary) -> bool: return front["wall"] == wall["index"] and front["level"] == level)
					var covered: float = bays.reduce(func(sum: float, front: Dictionary) -> float: return sum + 4.0 * front["scale"], 0.0)
					if covered < wall["length"] - 0.9 or bays.any(func(front: Dictionary) -> bool: return not String(front["asset"]).contains(item.look.family.trim_suffix("_ruin")) and Kit.PIECES[front["asset"]].get("family", "") != item.look.family):
						wrong.append("%s: floor %d is not part of the tower" % [item.building.stable_id, level])
				for pane: Rect2 in wall["panes"]:
					street.x += pane.get_area() if pane.position.y < 3.0 else 0.0
				for pane: Rect2 in wall["blank"]:
					street.y += pane.get_area() if pane.position.y < 3.0 else 0.0
			for wall: Dictionary in item.look.upper:
				if wall["out"].dot(Planner._inward(item.look.stages[wall["stage"]]["outline"], wall["a"], wall["b"])) > -0.9:
					wrong.append("%s: an upper wall faces inwards" % item.building.stable_id)
	_check(wrong.is_empty(), "every storey stands on the one below, and every tower is one building %s" % [wrong.slice(0, 4)])
	_check(highest <= limit, "the highest of all buildings has %d floors, %d are possible" % [highest, limit])
	if limit > 12:
		_check(highest > limit / 2 and towers > 20, "%d towers in %d styles" % [towers, makes.size()])
		_check(street.x > street.y * 2.0, "%.0f of %.0f square metres of glass at street level have a room behind them" % [street.x, street.x + street.y])
