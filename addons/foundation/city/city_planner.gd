extends RefCounted

## Plans every enterable, furnished ground floor of one world-to-chair area as Node-free data.
## Works on a private copy of the world: the area result, its serialization and saved states are
## never changed. Same area in, same plan out.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const ChairPin = preload("res://addons/foundation/world_to_chair/chair_pin.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")

const DOOR_HEIGHT := 2.4
## Share of the free floor that furniture may not cut off from the door.
const OPEN_SHARE := 0.75
const DOOR_DEPTH := 1.2
const WINDOW_SIZE := 1.5
const WALL_GAP := 0.09
const TALL := 1.0
const WALK_CELL := 0.15
## Built thickness of outer walls and of partitions; the builder uses the same values.
const WALL := 0.25
const PARTITION := 0.15
## Wider than the 0.35 m player capsule, so furniture never leaves a hair-width aisle.
const WALK_RADIUS := 0.45

## A group is a list of [asset, x, z, yaw in degrees] pieces around a wall point (z = 0 is the wall
## and +z points into the room) or around the room centre.
const WALL_GROUPS := {
	&"bench": [[&"bench_entry", 0.0, 0.22, 0.0]],
	&"sofa": [[&"bench_settle", 0.0, 0.33, 0.0], [&"table_coffee", 0.0, 1.45, 0.0]],
	&"armchair": [[&"chair_lounge", 0.0, 0.35, 0.0]],
	&"library": [[&"shelf_library", 0.0, 0.22, 0.0]],
	&"tower": [[&"shelf_tower", 0.0, 0.19, 0.0]],
	&"low_shelf": [[&"shelf_low", 0.0, 0.18, 0.0]],
	&"dresser": [[&"cabinet_dresser", 0.0, 0.29, 0.0]],
	&"wardrobe": [[&"cabinet_wardrobe", 0.0, 0.35, 0.0]],
	&"bed_single": [[&"bed_single", 0.0, 0.97, 0.0], [&"cabinet_nightstand", 0.8, 0.25, 0.0]],
	&"bed_double": [[&"bed_double", 0.0, 1.04, 0.0], [&"cabinet_nightstand", 1.15, 0.25, 0.0]],
	&"bed_king": [[&"bed_king", 0.0, 1.1, 0.0], [&"cabinet_nightstand", -1.34, 0.25, 0.0], [&"cabinet_nightstand", 1.34, 0.25, 0.0]],
	&"counter": [[&"counter_service", 0.0, 0.35, 0.0]],
	&"desk": [[&"office_writing", 0.0, 0.38, 0.0], [&"chair_dining", 0.0, 1.05, 180.0]],
	&"computer": [[&"office_computer", 0.0, 0.38, 0.0], [&"chair_dining", -0.15, 1.05, 180.0]],
	&"files": [[&"office_storage_files", 0.0, 0.35, 0.0]],
	&"credenza": [[&"office_storage_credenza", 0.0, 0.32, 0.0]],
	&"archive": [[&"office_storage_archive", 0.0, 0.21, 0.0]],
	&"workbench": [[&"lab_workbench", 0.0, 0.41, 0.0]],
	&"sink": [[&"lab_sink", 0.0, 0.41, 0.0]],
	&"cart": [[&"lab_storage_cart", 0.0, 0.26, 0.0]],
	&"locker": [[&"lab_storage_locker", 0.0, 0.29, 0.0]],
	&"display": [[&"lab_storage_display", 0.0, 0.29, 0.0]],
}
const CENTER_GROUPS := {
	&"dining": [
		[&"table_dining", 0.0, 0.0, 0.0],
		[&"chair_dining", -0.5, 0.72, 180.0], [&"chair_dining", 0.5, 0.72, 180.0],
		[&"chair_dining", -0.5, -0.72, 0.0], [&"chair_dining", 0.5, -0.72, 0.0],
	],
	&"bistro": [[&"table_bistro", 0.0, 0.0, 0.0], [&"chair_dining", 0.0, 0.72, 180.0], [&"chair_dining", 0.0, -0.72, 0.0]],
	&"island": [[&"counter_island", 0.0, 0.0, 0.0]],
	&"reception": [[&"office_reception", 0.0, 0.0, 0.0]],
	&"lab_island": [[&"lab_island", 0.0, 0.0, 0.0]],
}
const THEMES := {
	&"hall": {"label": "Hall", "center": [], "wall": [&"bench", &"low_shelf", &"tower"]},
	&"living": {"label": "Living room", "center": [], "wall": [&"sofa", &"library", &"armchair", &"armchair", &"low_shelf"]},
	&"dining": {"label": "Dining room", "center": [&"dining", &"bistro"], "wall": [&"dresser", &"low_shelf"]},
	&"kitchen": {"label": "Kitchen", "center": [&"island"], "wall": [&"counter", &"counter", &"tower"]},
	&"bedroom": {"label": "Bedroom", "center": [], "wall": [&"bed_king", &"wardrobe", &"dresser", &"armchair"]},
	&"small_bedroom": {"label": "Bedroom", "center": [], "wall": [&"bed_double", &"wardrobe", &"desk", &"low_shelf"]},
	&"guest_room": {"label": "Guest room", "center": [], "wall": [&"bed_single", &"dresser", &"tower"]},
	&"study": {"label": "Study", "center": [], "wall": [&"computer", &"library", &"files", &"armchair"]},
	&"reception": {"label": "Reception", "center": [&"reception"], "wall": [&"bench", &"credenza"]},
	&"office": {"label": "Office", "center": [], "wall": [&"computer", &"computer", &"files", &"archive", &"credenza"]},
	&"meeting": {"label": "Meeting room", "center": [&"dining", &"bistro"], "wall": [&"credenza"]},
	&"lab": {"label": "Laboratory", "center": [&"lab_island"], "wall": [&"workbench", &"sink", &"display", &"locker", &"cart"]},
	&"storage": {"label": "Storage", "center": [], "wall": [&"tower"]},
}
const USE_ROOMS := {
	&"home": [&"living", &"kitchen", &"bedroom", &"dining", &"small_bedroom", &"study", &"guest_room"],
	&"work": [&"office", &"meeting", &"office", &"study", &"kitchen"],
	&"lab": [&"lab", &"office", &"lab", &"meeting"],
}


class RoomPlan:
	extends RefCounted
	var room: FoundationInteriorRoom
	var theme: StringName
	## Each entry: {"asset": StringName, "transform": Transform3D, "size": Vector3, "id": StringName}
	var furniture: Array[Dictionary] = []

	func label() -> String:
		return String(THEMES[theme]["label"])


class BuildingPlan:
	extends RefCounted
	var building: FoundationBuildingRecord
	var use: StringName
	var enterable := false
	## Why the front door stays shut; empty when enterable.
	var closed_reason := ""
	var floor: FoundationInteriorFloor
	var ramp: Dictionary = {}
	var street := Vector2.INF
	var door_start := Vector2.INF
	var door_end := Vector2.INF
	## Interior wall segments (start, end) with door gaps already removed.
	var partitions: Array[PackedVector2Array] = []
	## Spans above interior doors.
	var lintels: Array[PackedVector2Array] = []
	var rooms: Array[RoomPlan] = []


class CityPlan:
	extends RefCounted
	var buildings: Array[BuildingPlan] = []

	func enterable() -> Array[BuildingPlan]:
		return buildings.filter(func(item: BuildingPlan) -> bool: return item.enterable)

	## The enterable building and room containing a point, or an empty dictionary outdoors.
	func locate(point: Vector3) -> Dictionary:
		var xz := Vector2(point.x, point.z)
		for item in buildings:
			if not item.enterable or not item.building.world_bounds.has_point(xz):
				continue
			if point.y < item.floor.elevation - 0.5 or point.y > item.floor.elevation + item.building.floor_height:
				continue
			if not Geometry2D.is_point_in_polygon(xz, item.building.footprint):
				continue
			var nearest: RoomPlan
			var best := INF
			for room in item.rooms:
				var distance := 0.0 if Geometry2D.is_point_in_polygon(xz, room.room.boundary) else room.room.label_point.distance_to(xz)
				if distance < best:
					best = distance
					nearest = room
			return {"building": item, "room": nearest}
		return {}

	## Stable text form, for determinism checks.
	func fingerprint() -> String:
		var parts := PackedStringArray()
		for item in buildings:
			parts.append("%s|%s|%s|%s" % [item.building.stable_id, item.enterable, item.closed_reason, var_to_str(item.partitions)])
			for room in item.rooms:
				parts.append("%s|%s|%s" % [room.room.room_id, room.theme, var_to_str(room.furniture)])
		return "\n".join(parts).sha256_text()


static func plan(result: Gen.AreaResult) -> CityPlan:
	var city := CityPlan.new()
	var scratch := FoundationWorldData.from_dict(result.world.to_dict())
	for building: FoundationBuildingRecord in Gen._sorted(result.world.get_buildings()):
		city.buildings.append(_plan_building(result, scratch, building))
	return city


static func _plan_building(result: Gen.AreaResult, scratch: FoundationWorldData, building: FoundationBuildingRecord) -> BuildingPlan:
	var item := BuildingPlan.new()
	item.building = building
	var selected := building.stable_id == result.selected_building_id
	if not selected:
		var request := FoundationInteriorGenerationRequest.new()
		request.building_ids.append(building.stable_id)
		request.floor_indices_by_building = {String(building.stable_id): [0]}
		FoundationInteriorGenerator.generate(scratch, request)
	var interior := scratch.get_interior_for_building(building.stable_id)
	item.floor = interior.get_floor(0) if interior != null else null
	if item.floor == null:
		item.closed_reason = "no interior layout"
		return item
	item.use = interior.primary_use
	for portal in item.floor.portals:
		if portal.portal_kind == FoundationInteriorPortal.KIND_EXTERIOR:
			item.door_start = portal.start
			item.door_end = portal.end
	item.ramp = result.ramp if selected else Gen.entry_ramp_for(result, building, item.floor)
	item.closed_reason = _entry_problem(result, item)
	if not item.closed_reason.is_empty():
		return item
	item.enterable = true
	_plan_partitions(item)
	_plan_rooms(result, item, selected)
	return item


static func _entry_problem(result: Gen.AreaResult, item: BuildingPlan) -> String:
	if not item.door_start.is_finite() or wall_index(item.building.footprint, item.door_start, item.door_end) < 0:
		return "no usable front door"
	if not Gen.entry_safe_for(result, item.building, item.ramp):
		return "entrance ramp is too steep or obstructed"
	item.street = ChairPin.street_point(result, item.building, item.ramp)
	if not item.street.is_finite():
		return "no clear approach from the street"
	return ""


## Index of the footprint edge that contains both points, or -1.
static func wall_index(footprint: PackedVector2Array, start: Vector2, end: Vector2) -> int:
	for index in range(footprint.size()):
		var a := footprint[index]
		var b := footprint[(index + 1) % footprint.size()]
		if Geometry2D.get_closest_point_to_segment(start, a, b).distance_to(start) < 0.05 and Geometry2D.get_closest_point_to_segment(end, a, b).distance_to(end) < 0.05:
			return index
	return -1


## Window openings of one footprint edge as Rect2(distance along edge, height above base, w, h).
static func window_rects(facade: FoundationFacadeRecord, floor_index := -1) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if facade == null:
		return rects
	for module in facade.modules:
		if module.kind != FoundationFacadeModule.KIND_WINDOW or (floor_index >= 0 and module.floor_index != floor_index):
			continue
		var center := (module.horizontal_start + module.horizontal_end) * 0.5
		rects.append(Rect2(center - WINDOW_SIZE * 0.5, module.vertical_start, WINDOW_SIZE, WINDOW_SIZE))
	return rects


# --- Interior walls: the shared edges of neighbouring rooms, minus doors and front-door clearance.

static func _plan_partitions(item: BuildingPlan) -> void:
	var rooms := item.floor.rooms
	var clearance := _door_zone(item.door_start, item.door_end, _inward(item.building.footprint, item.door_start, item.door_end), DOOR_DEPTH + 0.4, 0.25)
	for i in range(rooms.size()):
		for j in range(i + 1, rooms.size()):
			for a in range(rooms[i].boundary.size()):
				for b in range(rooms[j].boundary.size()):
					var shared := FoundationInteriorGenerator._collinear_overlap_segment(
						rooms[i].boundary[a], rooms[i].boundary[(a + 1) % rooms[i].boundary.size()],
						rooms[j].boundary[b], rooms[j].boundary[(b + 1) % rooms[j].boundary.size()], 0.02
					)
					if float(shared["length"]) > 0.05:
						_split_partition(item, shared["start"], shared["end"], clearance)


static func _split_partition(item: BuildingPlan, start: Vector2, end: Vector2, clearance: PackedVector2Array) -> void:
	var direction := (end - start).normalized()
	# Rooms stop slightly short of the outer walls; close that slot.
	if _distance_to_outline(start, item.building.footprint) < 0.45:
		start -= direction * 0.12
	if _distance_to_outline(end, item.building.footprint) < 0.45:
		end += direction * 0.12
	var length := start.distance_to(end)
	var cursor := 0.0
	var gaps: Array[Vector2] = []
	for portal in item.floor.portals:
		if portal.portal_kind != FoundationInteriorPortal.KIND_INTERIOR:
			continue
		var middle := (portal.start + portal.end) * 0.5
		if Geometry2D.get_closest_point_to_segment(middle, start, end).distance_to(middle) > 0.05 or absf(direction.cross((portal.end - portal.start).normalized())) > 0.05:
			continue
		var center := (middle - start).dot(direction)
		gaps.append(Vector2(maxf(0.0, center - portal.width * 0.5), minf(length, center + portal.width * 0.5)))
	gaps.sort()
	for gap in gaps:
		_add_wall_piece(item.partitions, start + direction * cursor, start + direction * gap.x, clearance)
		_add_wall_piece(item.lintels, start + direction * gap.x, start + direction * gap.y, clearance)
		cursor = maxf(cursor, gap.y)
	_add_wall_piece(item.partitions, start + direction * cursor, end, clearance)


static func _add_wall_piece(target: Array[PackedVector2Array], start: Vector2, end: Vector2, clearance: PackedVector2Array) -> void:
	if start.distance_to(end) < 0.05:
		return
	for piece in Geometry2D.clip_polyline_with_polygon(PackedVector2Array([start, end]), clearance):
		if piece[0].distance_to(piece[piece.size() - 1]) >= 0.05:
			target.append(PackedVector2Array([piece[0], piece[piece.size() - 1]]))


static func _distance_to_outline(point: Vector2, polygon: PackedVector2Array) -> float:
	var best := INF
	for index in range(polygon.size()):
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index + 1) % polygon.size()]).distance_to(point))
	return best


static func _inward(polygon: PackedVector2Array, start: Vector2, end: Vector2) -> Vector2:
	var normal := (end - start).normalized().orthogonal()
	return normal if Geometry2D.is_point_in_polygon((start + end) * 0.5 + normal * 0.1, polygon) else -normal


static func _door_zone(start: Vector2, end: Vector2, inward: Vector2, depth: float, side: float) -> PackedVector2Array:
	var along := (end - start).normalized() * side
	return PackedVector2Array([start - along - inward * 0.4, end + along - inward * 0.4, end + along + inward * depth, start - along + inward * depth])


# --- Rooms: a theme per room, then wall and centre groups that keep doors and paths clear.

static func _plan_rooms(result: Gen.AreaResult, item: BuildingPlan, selected: bool) -> void:
	var facades := result.world.get_facades().filter(func(facade: FoundationFacadeRecord) -> bool: return facade.parent_id == item.building.stable_id)
	var windows: Array[PackedVector2Array] = []
	for facade: FoundationFacadeRecord in facades:
		var direction := (facade.end - facade.start).normalized()
		for rect in window_rects(facade, 0):
			windows.append(_door_zone(facade.start + direction * rect.position.x, facade.start + direction * rect.end.x, -facade.outward_normal, 0.6, 0.0))
	var entry_room: FoundationInteriorRoom
	var entry_point := (item.door_start + item.door_end) * 0.5 + _inward(item.building.footprint, item.door_start, item.door_end) * 0.7
	for room in item.floor.rooms:
		if Geometry2D.is_point_in_polygon(entry_point, room.boundary):
			entry_room = room
	var family := &"home"
	if item.use in [FoundationDistrictRecord.USE_COMMERCIAL, FoundationDistrictRecord.USE_MIXED]:
		family = &"work"
	elif item.use in [FoundationDistrictRecord.USE_INDUSTRIAL, FoundationDistrictRecord.USE_CIVIC, FoundationDistrictRecord.USE_INSTITUTIONAL]:
		family = &"lab"
	var sequence: Array = USE_ROOMS[family]
	var next := 0
	for room in item.floor.rooms:
		var plan := RoomPlan.new()
		plan.room = room
		if room.area < 9.0:
			plan.theme = &"storage"
		elif room == entry_room:
			plan.theme = &"hall" if family == &"home" else &"reception"
		else:
			plan.theme = sequence[next % sequence.size()]
			next += 1
		_furnish(result, item, plan, windows, entry_point if room == entry_room else Vector2.INF, selected)
		item.rooms.append(plan)


static func _furnish(
	result: Gen.AreaResult, item: BuildingPlan, plan: RoomPlan, windows: Array[PackedVector2Array], entry_point: Vector2, selected: bool
) -> void:
	var room := plan.room
	var elevation := item.floor.elevation
	var rng := RandomNumberGenerator.new()
	rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_furniture:%s" % room.room_id))
	var doors: Array[PackedVector2Array] = []
	var stops: Array[Vector2] = []
	if entry_point.is_finite():
		stops.append(entry_point)
	doors.append(_door_zone(item.door_start, item.door_end, _inward(item.building.footprint, item.door_start, item.door_end), DOOR_DEPTH + 0.4, 0.25))
	for portal in item.floor.portals:
		if portal.portal_kind != FoundationInteriorPortal.KIND_INTERIOR or not (portal.room_a_id == room.room_id or portal.room_b_id == room.room_id):
			continue
		var inward := _inward(room.boundary, portal.start, portal.end)
		doors.append(_door_zone(portal.start, portal.end, inward, DOOR_DEPTH, 0.15))
		if portal.width >= WALK_RADIUS * 2.0:
			stops.append((portal.start + portal.end) * 0.5 + inward * 0.6)
	# Every entry of `groups` is {"pieces": Array[Dictionary], "shapes": Array[PackedVector2Array]}.
	var groups: Array[Dictionary] = []
	if selected and room.room_id == result.selected_room_id:
		for chair in result.furniture:
			var frame := Gen.furniture_world_transform(result, chair)
			groups.append({
				"pieces": [{"asset": &"chair", "transform": frame, "size": Kit.SIZES[&"chair"], "id": chair.stable_id}],
				"shapes": [Gen.box_corners_2d(frame, Kit.SIZES[&"chair"])],
				"keep": true,
			})
	var theme: Dictionary = THEMES[plan.theme]
	var tangent := deg_to_rad(item.building.orientation_degrees)
	for name: StringName in theme["center"]:
		var placed := false
		for turn in [0.0, PI * 0.5]:
			var frame := Transform3D(Basis(Vector3.UP, -tangent + turn), Vector3(room.label_point.x, elevation, room.label_point.y))
			var group := _make_group(CENTER_GROUPS[name], frame)
			if _fits(group, room.boundary, doors, groups, 0.7):
				groups.append(group)
				placed = true
				break
		if placed:
			break
	for name: StringName in theme["wall"]:
		_place_on_wall(WALL_GROUPS[name], room.boundary, elevation, doors, windows, groups, rng)
	# Take furniture away until a walker can use the room. A room too tight for that stays empty.
	if not stops.is_empty():
		var grid := _walk_grid(item, room.boundary)
		var kept := groups.filter(func(group: Dictionary) -> bool: return group.has("keep"))
		while groups.size() > kept.size() and not _connected(grid, stops, groups):
			groups.pop_back()
	for group in groups:
		for piece: Dictionary in group["pieces"]:
			if String(piece["id"]).is_empty():
				piece["id"] = StringName("%s_%s_%d" % [room.room_id, piece["asset"], plan.furniture.size()])
			plan.furniture.append(piece)


static func _make_group(pieces: Array, frame: Transform3D) -> Dictionary:
	var group := {"pieces": [], "shapes": []}
	for piece: Array in pieces:
		var size: Vector3 = Kit.SIZES[piece[0]]
		var transform := frame * Transform3D(Basis(Vector3.UP, deg_to_rad(piece[3])), Vector3(piece[1], 0.0, piece[2]))
		group["pieces"].append({"asset": piece[0], "transform": transform, "size": size, "id": &""})
		group["shapes"].append(Gen.box_corners_2d(transform, size))
	return group


static func _place_on_wall(
	pieces: Array, boundary: PackedVector2Array, elevation: float, doors: Array[PackedVector2Array],
	windows: Array[PackedVector2Array], groups: Array[Dictionary], rng: RandomNumberGenerator
) -> void:
	var blocked := doors.duplicate()
	for piece: Array in pieces:
		if (Kit.SIZES[piece[0]] as Vector3).y > TALL:
			blocked.append_array(windows)
			break
	var count := boundary.size()
	var first := rng.randi_range(0, count - 1)
	for step in range(count):
		var a := boundary[(first + step) % count]
		var b := boundary[(first + step + 1) % count]
		var length := a.distance_to(b)
		var inward := _inward(boundary, a, b)
		var basis := Basis(Vector3.UP, atan2(inward.x, inward.y))
		var slots := floori(length / 0.4)
		var offset := rng.randi_range(0, maxi(0, slots - 1))
		for slot in range(slots):
			var point := a.lerp(b, (float((slot + offset) % slots) + 0.5) / float(slots)) + inward * WALL_GAP
			var group := _make_group(pieces, Transform3D(basis, Vector3(point.x, elevation, point.y)))
			if _fits(group, boundary, blocked, groups, 0.0):
				groups.append(group)
				return


static func _fits(group: Dictionary, boundary: PackedVector2Array, blocked: Array[PackedVector2Array], groups: Array[Dictionary], margin: float) -> bool:
	for shape: PackedVector2Array in group["shapes"]:
		var padded := shape
		if margin > 0.0:
			padded = Geometry2D.offset_polygon(shape, margin, Geometry2D.JOIN_MITER)[0]
		if not Geometry2D.clip_polygons(padded, boundary).is_empty():
			return false
		for zone in blocked:
			if not Geometry2D.intersect_polygons(shape, zone).is_empty():
				return false
		for other in groups:
			for taken: PackedVector2Array in other["shapes"]:
				if not Geometry2D.intersect_polygons(padded, taken).is_empty():
					return false
	return true


## Walking grid of one empty room, with walls grown by the walker's radius.
static func _walk_grid(item: BuildingPlan, boundary: PackedVector2Array) -> AStarGrid2D:
	var bounds := FoundationBlockRecord._bounds_for_boundary(boundary)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i((bounds.size / WALK_CELL).ceil()) + Vector2i.ONE)
	grid.offset = bounds.position
	grid.cell_size = Vector2.ONE * WALK_CELL
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	var reach := bounds.grow(1.0)
	var walls := item.partitions.filter(func(wall: PackedVector2Array) -> bool: return reach.intersects(Rect2(wall[0], Vector2.ZERO).expand(wall[1]).grow(0.01)))
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var cell := Vector2i(x, y)
			var point := grid.get_point_position(cell)
			var solid := not Geometry2D.is_point_in_polygon(point, boundary) or _distance_to_outline(point, item.building.footprint) < WALL + WALK_RADIUS
			for wall: PackedVector2Array in walls:
				solid = solid or Geometry2D.get_closest_point_to_segment(point, wall[0], wall[1]).distance_to(point) < PARTITION * 0.5 + WALK_RADIUS
			grid.set_point_solid(cell, solid)
	return grid


## True when a walker gets from the first door to every other door and to most of the free floor.
static func _connected(grid: AStarGrid2D, stops: Array[Vector2], groups: Array[Dictionary]) -> bool:
	var obstacles: Array[PackedVector2Array] = []
	for group in groups:
		for shape: PackedVector2Array in group["shapes"]:
			obstacles.append(Geometry2D.offset_polygon(shape, WALK_RADIUS, Geometry2D.JOIN_MITER)[0])
	var filled: Array[Vector2i] = []
	var free := 0
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var cell := Vector2i(x, y)
			if grid.is_point_solid(cell):
				continue
			free += 1
			for obstacle in obstacles:
				if Geometry2D.is_point_in_polygon(grid.get_point_position(cell), obstacle):
					grid.set_point_solid(cell)
					filled.append(cell)
					free -= 1
					break
	var origin := _open_cell(grid, stops[0])
	var seen := {origin: true}
	var queue: Array[Vector2i] = [origin]
	while origin.x >= 0 and not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + step
			if not seen.has(next) and grid.is_in_boundsv(next) and not grid.is_point_solid(next):
				seen[next] = true
				queue.append(next)
	var connected := origin.x >= 0 and float(seen.size()) >= float(free) * OPEN_SHARE
	for stop in stops:
		connected = connected and seen.has(_open_cell(grid, stop))
	for cell in filled:
		grid.set_point_solid(cell, false)
	return connected


## The free cell nearest to a point, at most one and a half cells away, or (-1, -1).
static func _open_cell(grid: AStarGrid2D, point: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var distance := WALK_CELL * 1.5
	var middle := Vector2i(((point - grid.offset) / WALK_CELL).round())
	for y in range(middle.y - 1, middle.y + 2):
		for x in range(middle.x - 1, middle.x + 2):
			var cell := Vector2i(x, y)
			if grid.is_in_boundsv(cell) and not grid.is_point_solid(cell) and grid.get_point_position(cell).distance_to(point) < distance:
				best = cell
				distance = grid.get_point_position(cell).distance_to(point)
	return best
