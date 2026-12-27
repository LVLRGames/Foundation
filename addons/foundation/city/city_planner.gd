extends RefCounted

## Plans every enterable, furnished building and the street furniture of one world-to-chair area
## as Node-free data.
## Works on a private copy of the world: the area result, its serialization and saved states are
## never changed. Same area in, same plan out.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const ChairPin = preload("res://addons/foundation/world_to_chair/chair_pin.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Streets = preload("res://addons/foundation/city/city_streets.gd")
const Style = preload("res://addons/foundation/city/city_style.gd")
const Grounds = preload("res://addons/foundation/city/city_grounds.gd")

const DOOR_HEIGHT := 2.4
## Share of the free floor that furniture may not cut off from the door.
const OPEN_SHARE := 0.75
const DOOR_DEPTH := 1.2
const WINDOW_SIZE := 1.5
## How far a window may slide along its wall to clear an inner wall, and the free width beside it.
const WINDOW_SLIDE := 1.5
const WINDOW_GAP := 0.08
const WALL_GAP := 0.09
## Pieces taller than this stay away from windows.
const TALL := 1.13
const WALK_CELL := 0.15
## Lattice for repeated groups and the free width kept around each.
const FILL_STEP := 0.6
const AISLE := 1.0
## Built thickness of outer walls and of partitions; the builder uses the same values.
const WALL := 0.25
const PARTITION := 0.15
## Wider than the 0.35 m player capsule, so furniture never leaves a hair-width aisle.
const WALK_RADIUS := 0.45

## A group is a list of [asset, x, z, yaw in degrees] pieces around a wall point (z = 0 is the wall
## and +z points into the room) or around the room centre.
const WALL_GROUPS := {
	&"bench": [[&"bench_entry", 0.0, 0.22, 0.0]],
	&"sofa": [[&"bench_settle", 0.0, 0.33, 0.0], [&"table_coffee", 0.0, 1.45, 0.0], [&"rug_large", 0.0, 1.2, 0.0]],
	&"small_sofa": [[&"bench_settle", 0.0, 0.33, 0.0]],
	&"armchair": [[&"chair_lounge", 0.0, 0.35, 0.0]],
	&"tv": [[&"tv_set", 0.0, 0.28, 0.0]],
	&"lamp": [[&"floor_lamp", 0.0, 0.26, 0.0]],
	&"plant": [[&"plant_tall", 0.0, 0.28, 0.0]],
	&"library": [[&"shelf_library", 0.0, 0.22, 0.0]],
	&"tower": [[&"shelf_tower", 0.0, 0.19, 0.0]],
	&"low_shelf": [[&"shelf_low", 0.0, 0.18, 0.0]],
	&"dresser": [[&"cabinet_dresser", 0.0, 0.29, 0.0]],
	&"wardrobe": [[&"cabinet_wardrobe", 0.0, 0.35, 0.0]],
	&"bed_single": [[&"bed_single", 0.0, 0.97, 0.0], [&"cabinet_nightstand", 0.8, 0.25, 0.0]],
	&"bed_double": [[&"bed_double", 0.0, 1.04, 0.0], [&"cabinet_nightstand", 1.15, 0.25, 0.0]],
	&"bed_king": [[&"bed_king", 0.0, 1.1, 0.0], [&"cabinet_nightstand", -1.34, 0.25, 0.0], [&"cabinet_nightstand", 1.34, 0.25, 0.0]],
	&"kitchen_long": [[&"kitchen_counter", -1.13, 0.39, 0.0], [&"kitchen_sink", 0.37, 0.38, 0.0], [&"kitchen_stove", 1.5, 0.38, 0.0]],
	&"kitchen_short": [[&"kitchen_sink", -0.45, 0.38, 0.0], [&"kitchen_stove", 0.68, 0.38, 0.0]],
	&"kitchen_counter": [[&"kitchen_counter", 0.0, 0.39, 0.0]],
	&"fridge": [[&"kitchen_fridge", 0.0, 0.38, 0.0]],
	&"toilet": [[&"bath_toilet", 0.0, 0.33, 0.0]],
	&"basin": [[&"bath_basin", 0.0, 0.27, 0.0]],
	&"tub": [[&"bath_tub", 0.0, 0.42, 0.0]],
	&"shower": [[&"bath_shower", 0.0, 0.56, 0.0]],
	&"wash_sink": [[&"kitchen_sink", 0.0, 0.38, 0.0]],
	&"desk": [[&"office_writing", 0.0, 0.38, 0.0], [&"chair_dining", 0.0, 1.05, 180.0]],
	&"computer": [[&"office_computer", 0.0, 0.38, 0.0], [&"office_chair", -0.15, 1.1, 180.0]],
	&"files": [[&"office_storage_files", 0.0, 0.35, 0.0]],
	&"credenza": [[&"office_storage_credenza", 0.0, 0.32, 0.0]],
	&"archive": [[&"office_storage_archive", 0.0, 0.21, 0.0]],
	&"copier": [[&"office_copier", 0.0, 0.42, 0.0]],
	&"cooler": [[&"office_cooler", 0.0, 0.21, 0.0]],
	&"whiteboard": [[&"office_whiteboard", 0.0, 0.24, 0.0]],
	&"waiting_row": [[&"office_waiting", 0.0, 0.31, 0.0]],
	&"workbench": [[&"lab_workbench", 0.0, 0.41, 0.0]],
	&"sink": [[&"lab_sink", 0.0, 0.41, 0.0]],
	&"cart": [[&"lab_storage_cart", 0.0, 0.26, 0.0]],
	&"locker": [[&"lab_storage_locker", 0.0, 0.29, 0.0]],
	&"display": [[&"lab_storage_display", 0.0, 0.29, 0.0]],
	&"exam_bed": [[&"clinic_bed", 0.0, 0.89, 0.0]],
	&"clinic_cart": [[&"clinic_cart", 0.0, 0.25, 0.0]],
	&"clinic_screen": [[&"clinic_screen", 0.0, 0.12, 0.0]],
	&"checkout": [[&"shop_checkout", 0.0, 1.35, 0.0]],
	&"case": [[&"shop_case", 0.0, 0.33, 0.0]],
	&"drinks": [[&"shop_fridge", 0.0, 0.37, 0.0]],
	&"rack": [[&"shop_rack", 0.0, 0.28, 0.0]],
	&"bar": [[&"cafe_bar", 0.0, 1.4, 0.0], [&"shelf_low", 0.0, 0.18, 0.0]],
}
const CENTER_GROUPS := {
	&"dining": [
		[&"table_dining", 0.0, 0.0, 0.0],
		[&"chair_dining", -0.5, 0.72, 180.0], [&"chair_dining", 0.5, 0.72, 180.0],
		[&"chair_dining", -0.5, -0.72, 0.0], [&"chair_dining", 0.5, -0.72, 0.0],
	],
	&"pallets": [[&"pallets_sacks", 0.0, 0.0, 0.0]],
	&"drums": [[&"pallets_drums", 0.0, 0.0, 0.0]],
	&"crates": [[&"pallets_crates", 0.0, 0.0, 0.0]],
	&"conference": [
		[&"table_meeting", 0.0, 0.0, 0.0],
		[&"office_chair", -1.1, 1.0, 180.0], [&"office_chair", 0.0, 1.0, 180.0], [&"office_chair", 1.1, 1.0, 180.0],
		[&"office_chair", -1.1, -1.0, 0.0], [&"office_chair", 0.0, -1.0, 0.0], [&"office_chair", 1.1, -1.0, 0.0],
	],
	&"bistro": [[&"table_bistro", 0.0, 0.0, 0.0], [&"chair_dining", 0.0, 0.72, 180.0], [&"chair_dining", 0.0, -0.72, 0.0]],
	&"booths": [[&"table_bistro", 0.0, 0.0, 0.0], [&"cafe_booth", 0.0, 0.88, 180.0], [&"cafe_booth", 0.0, -0.88, 0.0]],
	&"island": [[&"counter_island", 0.0, 0.0, 0.0]],
	&"reception": [[&"office_reception", 0.0, 0.0, 0.0]],
	&"lab_island": [[&"lab_island", 0.0, 0.0, 0.0]],
	&"desk_pair": [
		[&"office_desk", 0.0, -0.43, 180.0], [&"office_desk", 0.0, 0.43, 0.0],
		[&"office_chair", 0.0, -1.1, 0.0], [&"office_chair", 0.0, 1.1, 180.0],
	],
	&"shelving": [[&"shop_shelving", 0.0, 0.0, 0.0]],
	&"clothes": [[&"shop_rail", 0.0, 0.0, 0.0]],
}
## `center` takes the first group that fits. `wall` places every entry; a list is a choice between
## sizes. `fill` repeats groups over the rest of a large room.
const THEMES := {
	&"hall": {"label": "Hall", "wall": [&"bench", &"low_shelf", &"plant"]},
	&"lobby": {"label": "Lobby", "wall": [&"bench", &"plant", &"low_shelf", &"plant"]},
	&"reception": {"label": "Reception", "center": [&"reception"], "wall": [&"waiting_row", &"plant", &"bench"]},
	&"corridor": {"label": "Corridor"},
	&"passage": {"label": "Passage"},
	&"stairs": {"label": "Stairs"},
	&"elevator": {"label": "Elevator"},
	&"living": {"label": "Living room", "wall": [&"sofa", &"tv", &"library", &"armchair", &"lamp", &"plant", &"low_shelf"]},
	&"living_kitchen": {"label": "Living room and kitchen", "center": [&"bistro"], "wall": [[&"kitchen_long", &"kitchen_short"], &"fridge", [&"sofa", &"small_sofa"], &"tv", &"plant", &"lamp"]},
	&"studio": {"label": "Studio", "wall": [&"bed_double", &"kitchen_short", &"fridge", &"wardrobe", &"armchair", &"tv", &"low_shelf"]},
	&"dining": {"label": "Dining room", "center": [&"dining", &"bistro"], "wall": [&"dresser", &"plant", &"low_shelf"]},
	&"kitchen": {"label": "Kitchen", "center": [&"island"], "wall": [[&"kitchen_long", &"kitchen_short"], &"fridge", &"kitchen_counter", &"tower"]},
	&"bedroom": {"label": "Bedroom", "wall": [[&"bed_king", &"bed_double"], &"wardrobe", &"dresser", &"armchair", &"lamp"]},
	&"small_bedroom": {"label": "Bedroom", "wall": [[&"bed_double", &"bed_single"], &"wardrobe", &"desk", &"low_shelf"]},
	&"guest_room": {"label": "Guest room", "wall": [&"bed_single", &"dresser", &"tower", &"plant"]},
	&"study": {"label": "Study", "wall": [&"computer", &"library", &"files", &"armchair"]},
	&"bathroom": {"label": "Bathroom", "wall": [&"toilet", &"basin", [&"tub", &"shower"]]},
	&"ensuite": {"label": "Bathroom", "wall": [&"toilet", &"basin", &"shower"]},
	&"wc": {"label": "Toilet", "wall": [&"toilet", &"basin"]},
	&"laundry": {"label": "Laundry", "wall": [&"wash_sink", &"low_shelf", &"tower"]},
	&"storage": {"label": "Storage", "wall": [&"tower", &"locker"]},
	&"open_office": {"label": "Open office", "wall": [&"copier", &"whiteboard", &"files", &"plant", &"cooler", &"plant"], "fill": [&"desk_pair"]},
	&"office": {"label": "Office", "wall": [&"computer", &"files", &"archive", &"credenza", &"plant"]},
	&"meeting": {"label": "Meeting room", "center": [&"conference", &"dining", &"bistro"], "wall": [&"whiteboard", &"credenza", &"plant"]},
	&"break_room": {"label": "Break room", "center": [&"dining", &"bistro"], "wall": [&"kitchen_short", &"fridge", &"cooler", &"small_sofa"]},
	&"waiting": {"label": "Waiting room", "wall": [&"waiting_row", &"waiting_row", &"cooler", &"plant", &"waiting_row"]},
	&"exam": {"label": "Examination room", "wall": [&"exam_bed", &"sink", &"desk", &"clinic_cart", &"clinic_screen"]},
	&"lab": {"label": "Laboratory", "center": [&"lab_island"], "wall": [&"workbench", &"sink", &"display", &"locker", &"cart"]},
	&"shop": {"label": "Shop floor", "wall": [&"checkout", &"drinks", &"rack", &"drinks", &"rack", &"case"], "fill": [&"shelving", &"clothes"]},
	&"cafe": {"label": "Café", "wall": [&"bar", &"drinks", &"plant", &"case", &"plant"], "fill": [&"bistro", &"booths"]},
	&"stock": {"label": "Stock room", "wall": [&"rack", &"rack", &"rack", &"locker"]},
	&"warehouse": {"label": "Warehouse floor", "wall": [&"rack", &"workbench", &"rack", &"locker", &"rack"], "fill": [&"pallets", &"drums", &"crates"]},
}


class RoomPlan:
	extends RefCounted
	var room: FoundationInteriorRoom
	var theme: StringName
	## Flat number, such as 203, or 0 when the room belongs to the whole building.
	var flat := 0
	## Each entry: {"asset": StringName, "transform": Transform3D, "size": Vector3, "id": StringName}
	var furniture: Array[Dictionary] = []

	func label() -> String:
		var text := String(THEMES[theme]["label"])
		return "Flat %d, %s" % [flat, text.to_lower()] if flat > 0 else text


class LevelPlan:
	extends RefCounted
	var index := 0
	var elevation := 0.0
	var rooms: Array[RoomPlan] = []
	## Interior doors. The ids name the two rooms each door joins.
	var portals: Array[FoundationInteriorPortal] = []
	## Interior wall segments (start, end) with door gaps already removed.
	var partitions: Array[PackedVector2Array] = []
	## Spans above interior doors.
	var lintels: Array[PackedVector2Array] = []


class BuildingPlan:
	extends RefCounted
	var building: FoundationBuildingRecord
	## What the building is: one of the kinds in city_layout.gd.
	var kind: StringName
	var enterable := false
	## Why the front door stays shut; empty when enterable.
	var closed_reason := ""
	var floor: FoundationInteriorFloor
	var ramp: Dictionary = {}
	var street := Vector2.INF
	var door_start := Vector2.INF
	var door_end := Vector2.INF
	## Walkable floors, ground first. Fewer than the building's floors when no stairs fit.
	var levels: Array[LevelPlan] = []
	## Window openings by facade ID, as in window_rects(), moved clear of inner walls and stairs.
	var windows: Dictionary = {}
	## Shared by all levels, empty without: {"corner", "run", "side", "width"} in world XZ.
	var stairs: Dictionary = {}
	## {"center", "out", "half"} in world XZ; `out` points through the elevator door.
	var lift: Dictionary = {}
	## Rooms still without furniture: argument lists for _furnish(). See furnish().
	var pending: Array[Array] = []
	var facades: Array[FoundationFacadeRecord] = []
	## Style.Look: age, materials, roof and everything fixed to the outside.
	var look: RefCounted

	func label() -> String:
		return look.title if look != null and not look.title.is_empty() else String(Layout.LABELS[kind])


class CityPlan:
	extends RefCounted
	var buildings: Array[BuildingPlan] = []
	## Everything standing outdoors, in the same form as RoomPlan.furniture plus an optional "scale".
	var street: Array[Dictionary] = []
	## {"a", "b", "name", "avenue"}: centre lines of the streets, clipped to nothing.
	var lines: Array[Dictionary] = []
	## The area with its ground lowered under open buildings. Everything outdoors stands on this.
	var ground: Gen.AreaResult
	## Paved ground: {"polygon", "color", "lift"} draped on the terrain.
	var paint: Array[Dictionary] = []
	## Whole terrain cells with another surface, later entries on top: [polygon or empty for all, type].
	var surfaces: Array[Array] = []
	## Plots without a building: {"kind", "polygon", "name", ...}. Garages also have "frame", "levels".
	var plots: Array[Dictionary] = []
	## Overhead lines as point pairs.
	var wires := PackedVector3Array()
	## {"text", "transform", "height", "color"}
	var labels: Array[Dictionary] = []

	func street_at(point: Vector2, reach := 40.0) -> Dictionary:
		return Streets.street_at(lines, point, reach)

	func enterable() -> Array[BuildingPlan]:
		return buildings.filter(func(item: BuildingPlan) -> bool: return item.enterable)

	## The open building, level and room containing a point, or an empty dictionary outdoors.
	func locate(point: Vector3) -> Dictionary:
		var xz := Vector2(point.x, point.z)
		for item in buildings:
			if item.levels.is_empty() or not item.building.world_bounds.has_point(xz) or not Geometry2D.is_point_in_polygon(xz, item.building.footprint):
				continue
			var storey := floori((point.y - item.floor.elevation + 0.5) / item.building.floor_height)
			if storey < 0 or storey >= item.levels.size():
				continue
			var nearest: RoomPlan
			var best := INF
			for room in item.levels[storey].rooms:
				var distance := 0.0 if Geometry2D.is_point_in_polygon(xz, room.room.boundary) else room.room.label_point.distance_to(xz)
				if distance < best:
					best = distance
					nearest = room
			return {"building": item, "level": item.levels[storey], "room": nearest}
		return {}

	## Stable text form, for determinism checks.
	func fingerprint() -> String:
		var parts := PackedStringArray()
		for item in buildings:
			parts.append("%s|%s|%s|%s|%s|%s" % [item.building.stable_id, item.kind, item.enterable, item.closed_reason, var_to_str(item.stairs), var_to_str(item.lift)])
			parts.append(var_to_str(item.windows))
			parts.append(item.look.fingerprint())
			for level in item.levels:
				parts.append(var_to_str(level.partitions))
				for room in level.rooms:
					parts.append("%s|%s|%d|%s" % [room.room.room_id, room.theme, room.flat, var_to_str(room.furniture)])
		parts.append(var_to_str([street, paint, plots, wires, labels]))
		return "\n".join(parts).sha256_text()


static func plan(result: Gen.AreaResult) -> CityPlan:
	var city := survey(result)
	for item in city.buildings:
		outline(result, item)
		furnish(result, item)
	return city


## Everything outdoors: what each building is, whether and where it opens, and the street furniture.
## Buildings have no rooms yet. outline() and furnish() add them, for one building at a time, in any
## order and on any thread; the outcome is the same as plan().
static func survey(result: Gen.AreaResult) -> CityPlan:
	var city := CityPlan.new()
	# A streamed tile belongs to the city, so it needs no private copy.
	var scratch := result.world
	if result.inputs.has("tile"):
		# One request for all: the generator revalidates every interior on each call.
		var request := FoundationInteriorGenerationRequest.new()
		for building in result.world.get_buildings():
			request.building_ids.append(building.stable_id)
			request.floor_indices_by_building[String(building.stable_id)] = [0]
		var profile := FoundationInteriorGenerationProfile.new()
		profile.maximum_selected_buildings = 1000
		profile.maximum_generation_operations *= 20
		FoundationInteriorGenerator.generate(scratch, request, profile)
	else:
		scratch = FoundationWorldData.from_dict(result.world.to_dict())
	for building: FoundationBuildingRecord in Gen._sorted(result.world.get_buildings()):
		city.buildings.append(_plan_building(result, scratch, building))
	var facades: Dictionary = {}
	for facade in result.world.get_facades():
		facades.get_or_add(facade.parent_id, []).append(facade)
	for item in city.buildings:
		item.facades.assign(facades.get(item.building.stable_id, []))
	Style.assign(result, city)
	city.ground = _graded(result, city)
	city.lines = Streets.lines(result)
	Grounds.plan(result, city)
	return city


## Floor heights come from footprint corners, so a hill can bulge up through a floor between them.
## This lowers a copy of the terrain under open buildings; the area data stays as generated.
static func _graded(result: Gen.AreaResult, plan: CityPlan) -> Gen.AreaResult:
	var source := result.terrain
	var terrain := FoundationTerrainData.new(source.seed, source.grid_cells, source.cell_size, source.height_step, source.chunk_cells, source.generator_version, source.content_pack_version)
	terrain.vertex_heights = source.vertex_heights.duplicate()
	terrain.cell_surfaces = source.cell_surfaces.duplicate()
	terrain.cell_diagonals = source.cell_diagonals.duplicate()
	for item in plan.enterable():
		lower_ground(terrain, result.terrain_origin, item.building.footprint, item.floor.elevation - 0.05)
	var graded := Gen.AreaResult.new()
	graded.world = result.world
	graded.inputs = result.inputs
	graded.rect = result.rect
	graded.terrain_origin = result.terrain_origin
	graded.terrain = terrain
	graded.sampler = FoundationTerrainSampler.new(terrain)
	return graded


static func lower_ground(terrain: FoundationTerrainData, origin: Vector2, footprint: PackedVector2Array, height: float) -> void:
	var limit := floorf(height / terrain.height_step) * terrain.height_step
	# One and a half cells of margin keeps triangles that straddle the wall below the floor too.
	var pad := Geometry2D.offset_polygon(footprint, terrain.cell_size * 1.5, Geometry2D.JOIN_MITER)[0]
	var bounds := FoundationBlockRecord._bounds_for_boundary(pad)
	var first := Vector2i(((bounds.position - origin) / terrain.cell_size).floor()).clamp(Vector2i.ZERO, terrain.grid_cells)
	var last := Vector2i(((bounds.end - origin) / terrain.cell_size).ceil()).clamp(Vector2i.ZERO, terrain.grid_cells)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var vertex := Vector2i(x, y)
			if terrain.get_vertex_height(vertex) > limit and Geometry2D.is_point_in_polygon(origin + Vector2(vertex) * terrain.cell_size, pad):
				terrain.set_vertex_height(vertex, limit, FoundationTerrainData.ModificationSource.NATURAL, false)


## Rooms, doors, stairs and windows of one building.
static func outline(result: Gen.AreaResult, item: BuildingPlan) -> void:
	if item.enterable and item.levels.is_empty():
		_plan_levels(result, item, _seed_for(result, item.building), item.building.stable_id == result.selected_building_id)
	Style.dress(result, item, walls(item))


## Fills the rooms of an outlined building. Does nothing the second time.
static func furnish(result: Gen.AreaResult, item: BuildingPlan) -> void:
	for arguments in item.pending:
		_furnish.callv([result, item] + arguments)
	item.pending.clear()


static func _plan_building(result: Gen.AreaResult, scratch: FoundationWorldData, building: FoundationBuildingRecord) -> BuildingPlan:
	var item := BuildingPlan.new()
	item.building = building
	var selected := building.stable_id == result.selected_building_id
	if not selected and not result.inputs.has("tile"):
		var request := FoundationInteriorGenerationRequest.new()
		request.building_ids.append(building.stable_id)
		request.floor_indices_by_building = {String(building.stable_id): [0]}
		FoundationInteriorGenerator.generate(scratch, request)
	var interior := scratch.get_interior_for_building(building.stable_id)
	item.floor = interior.get_floor(0) if interior != null else null
	if item.floor == null:
		item.closed_reason = "no interior layout"
		return item
	var district := result.world.get_district_for_building(building.stable_id)
	var allows_shops := district != null and (FoundationDistrictRecord.USE_COMMERCIAL in district.allowed_uses or FoundationDistrictRecord.USE_MIXED in district.allowed_uses)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed_for(result, building)
	if result.inputs.has("zone"):
		item.kind = Style.kind_for(StringName(result.inputs["zone"]), building, rng.randf())
	else:
		item.kind = Layout.kind_for(building, interior.primary_use, allows_shops, rng.randf())
	for portal in item.floor.portals:
		if portal.portal_kind == FoundationInteriorPortal.KIND_EXTERIOR:
			item.door_start = portal.start
			item.door_end = portal.end
	item.ramp = result.ramp if selected else Gen.entry_ramp_for(result, building, item.floor)
	item.closed_reason = _entry_problem(result, item)
	if not item.closed_reason.is_empty():
		return item
	item.enterable = true
	return item


static func _seed_for(result: Gen.AreaResult, building: FoundationBuildingRecord) -> int:
	return FoundationSeed.derive(result.world.metadata.seed, StringName("city_building:%s" % building.stable_id))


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


## The outer walls: {"a", "b", "along", "out", "length", "openings", "door"} per footprint edge.
## Openings and the door are Rect2(distance from a, height above the floor, width, height).
static func walls(item: BuildingPlan) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var footprint := item.building.footprint
	for index in range(footprint.size()):
		var a := footprint[index]
		var b := footprint[(index + 1) % footprint.size()]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var along := (b - a) / length
		var facade: FoundationFacadeRecord
		for each in item.facades:
			if (each.start.distance_to(a) < 0.05 and each.end.distance_to(b) < 0.05) or (each.start.distance_to(b) < 0.05 and each.end.distance_to(a) < 0.05):
				facade = each
		# Facade distances run from facade.start, which may be either end of this edge.
		var reversed := facade != null and facade.start.distance_squared_to(a) > facade.start.distance_squared_to(b)
		var door := Rect2()
		if item.enterable and wall_index(PackedVector2Array([a, b]), item.door_start, item.door_end) >= 0:
			var d0 := (item.door_start - a).dot(along)
			var d1 := (item.door_end - a).dot(along)
			door = Rect2(minf(d0, d1), 0.0, absf(d1 - d0), DOOR_HEIGHT)
		elif not item.enterable and facade != null and facade.get_module(facade.entrance_module_id) != null:
			var entrance := facade.get_module(facade.entrance_module_id)
			var center := (entrance.horizontal_start + entrance.horizontal_end) * 0.5
			door = Rect2((length - center if reversed else center) - 0.65, 0.0, 1.3, DOOR_HEIGHT)
		var openings: Array[Rect2] = []
		if facade != null:
			for rect: Rect2 in item.windows.get(facade.stable_id, window_rects(facade)):
				if reversed:
					rect.position.x = length - rect.end.x
				if rect.position.x >= WALL and rect.end.x <= length - WALL and rect.end.y <= item.building.height and not (door.has_area() and rect.intersects(door.grow(0.1))):
					openings.append(rect)
		list.append({"a": a, "b": b, "along": along, "out": -_inward(footprint, a, b), "length": length, "openings": openings, "door": door})
	return list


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


# --- Levels: the building's layout in world space, one LevelPlan per walkable floor.

static func _plan_levels(result: Gen.AreaResult, item: BuildingPlan, seed: int, selected: bool) -> void:
	var facades := item.facades
	var window_centers := PackedVector2Array()
	for facade in facades:
		var direction := (facade.end - facade.start).normalized()
		for rect in window_rects(facade):
			window_centers.append(facade.start + direction * rect.get_center().x)
		item.windows[facade.stable_id] = window_rects(facade)
	var pinned: Array[Dictionary] = []
	var obstacles: Array[PackedVector2Array] = []
	if selected:
		for chair in result.furniture:
			var frame := Gen.furniture_world_transform(result, chair)
			pinned.append({"asset": &"chair", "transform": frame, "size": Kit.SIZES[&"chair"], "id": chair.stable_id})
			obstacles.append(Gen.box_corners_2d(frame, Kit.SIZES[&"chair"], 0.1))
	var layout := Layout.generate(item.building.footprint, item.door_start, item.door_end, item.building.floor_count, item.kind, seed, obstacles, window_centers)
	if not layout.stairs.is_empty():
		var corner: Vector2 = layout.stairs["corner"]
		item.stairs = {"corner": layout.frame * corner, "run": layout.frame.basis_xform(layout.stairs["run"]), "side": layout.frame.basis_xform(layout.stairs["side"]), "width": layout.stairs["width"]}
	if not layout.lift.is_empty():
		var center: Vector2 = layout.lift["center"]
		item.lift = {"center": layout.frame * center, "out": layout.frame.basis_xform(layout.lift["out"]), "half": layout.lift["half"]}
	for index in range(1 if layout.upper == null else item.building.floor_count):
		_plan_level(result, item, layout, index, facades, pinned)
		pinned = []


static func _plan_level(result: Gen.AreaResult, item: BuildingPlan, layout: Layout.Layout, index: int, facades: Array[FoundationFacadeRecord], pinned: Array[Dictionary]) -> void:
	var source := layout.ground if index == 0 else layout.upper
	var level := LevelPlan.new()
	level.index = index
	level.elevation = item.floor.elevation + item.building.floor_height * float(index)
	item.levels.append(level)
	var ids: Array[StringName] = []
	var shapes: Array[PackedVector2Array] = []
	for number in range(source.cells.size()):
		var cell := source.cells[number]
		ids.append(StringName("%s_f%d_r%d" % [item.building.stable_id, index, number]))
		shapes.append(layout.frame * cell.shape)
		if cell.type == &"void" or cell.shape.size() < 3:
			continue
		var plan := RoomPlan.new()
		plan.room = FoundationInteriorRoom.new(ids[number], index, shapes[number])
		plan.theme = cell.type
		plan.flat = (index + 1) * 100 + cell.unit if cell.unit > 0 else 0
		level.rooms.append(plan)
	for door in source.doors:
		var a: Vector2 = door["start"]
		var b: Vector2 = door["end"]
		level.portals.append(FoundationInteriorPortal.new(StringName("%s_f%d_d%d" % [item.building.stable_id, index, level.portals.size()]), index, ids[door["a"]], ids[door["b"]], layout.frame * a, layout.frame * b))
	_plan_partitions(item, level, shapes)
	var windows := _fit_windows(item, level, facades)
	var entry_point := Vector2.INF
	if index == 0:
		entry_point = (item.door_start + item.door_end) * 0.5 + _inward(item.building.footprint, item.door_start, item.door_end) * 0.95
	for plan in level.rooms:
		item.pending.append([level, plan, windows, entry_point if Geometry2D.is_point_in_polygon(entry_point, plan.room.boundary) else Vector2.INF, layout.frame.x.angle(), pinned])


# --- Windows: slid along the facade until no inner wall or stair crosses them, or left out.

## Updates `item.windows` for one level and returns the floor zones in front of its windows.
static func _fit_windows(item: BuildingPlan, level: LevelPlan, facades: Array[FoundationFacadeRecord]) -> Array[PackedVector2Array]:
	var zones: Array[PackedVector2Array] = []
	var storey_height := item.building.floor_height
	for facade in facades:
		var length := facade.start.distance_to(facade.end)
		var along := (facade.end - facade.start) / length
		var taken := _taken_wall(item, level, facade.start, facade.end)
		var kept: Array[Rect2] = []
		var blocked: Array[Rect2] = []
		for rect: Rect2 in item.windows[facade.stable_id]:
			if floori(rect.position.y / storey_height) != level.index:
				kept.append(rect)
			elif _window_fits(rect.position.x, length, taken):
				kept.append(rect)
				taken.append(Vector2(rect.position.x, rect.end.x))
			else:
				blocked.append(rect)
		for rect in blocked:
			for step in range(1, roundi(WINDOW_SLIDE / 0.05) * 2 + 1):
				# Nearest first, both ways: 0.05, -0.05, 0.1, -0.1, ...
				var x := rect.position.x + 0.05 * float((step + 1) / 2) * (1.0 if step % 2 == 1 else -1.0)
				if _window_fits(x, length, taken):
					kept.append(Rect2(Vector2(x, rect.position.y), rect.size))
					taken.append(Vector2(x, x + rect.size.x))
					break
		item.windows[facade.stable_id] = kept
		for rect in kept:
			if floori(rect.position.y / storey_height) == level.index:
				zones.append(_door_zone(facade.start + along * rect.position.x, facade.start + along * rect.end.x, -facade.outward_normal, 0.6, 0.0))
	return zones


static func _window_fits(x: float, length: float, taken: Array[Vector2]) -> bool:
	if x < WALL or x + WINDOW_SIZE > length - WALL:
		return false
	for span in taken:
		if x < span.y + WINDOW_GAP and x + WINDOW_SIZE > span.x - WINDOW_GAP:
			return false
	return true


## Stretches of an outer wall, as distances from `start`, where inner walls, stairs or the front door meet it.
static func _taken_wall(item: BuildingPlan, level: LevelPlan, start: Vector2, end: Vector2) -> Array[Vector2]:
	var along := (end - start).normalized()
	var solids: Array[PackedVector2Array] = []
	for wall: PackedVector2Array in level.partitions + level.lintels:
		solids.append(Geometry2D.offset_polyline(wall, PARTITION * 0.5, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)[0])
	if not item.stairs.is_empty():
		var corner: Vector2 = item.stairs["corner"] + item.stairs["run"] * Layout.STAIR_LANDING
		var run: Vector2 = item.stairs["run"] * (Layout.STAIR_LENGTH - Layout.STAIR_LANDING)
		var side: Vector2 = item.stairs["side"] * item.stairs["width"]
		solids.append(PackedVector2Array([corner, corner + run, corner + run + side, corner + side]))
	var strip := _door_zone(start, end, _inward(item.building.footprint, start, end), 0.45, 0.0)
	var taken: Array[Vector2] = []
	for solid in solids:
		for piece in Geometry2D.intersect_polygons(solid, strip):
			var span := Vector2(INF, -INF)
			for point in piece:
				var distance := (point - start).dot(along)
				span = Vector2(minf(span.x, distance), maxf(span.y, distance))
			taken.append(span)
	if level.index == 0 and wall_index(PackedVector2Array([start, end]), item.door_start, item.door_end) >= 0:
		var a := (item.door_start - start).dot(along)
		var b := (item.door_end - start).dot(along)
		taken.append(Vector2(minf(a, b), maxf(a, b)))
	return taken


# --- Interior walls: the shared edges of neighbouring cells, minus doors and front-door clearance.

static func _plan_partitions(item: BuildingPlan, level: LevelPlan, shapes: Array[PackedVector2Array]) -> void:
	if level.index >= 2:
		# Upper floors share one layout.
		level.partitions = item.levels[1].partitions.duplicate()
		level.lintels = item.levels[1].lintels.duplicate()
		return
	var bounds: Array[Rect2] = []
	for shape in shapes:
		bounds.append(FoundationBlockRecord._bounds_for_boundary(shape).grow(0.05))
	var clearance := PackedVector2Array()
	if level.index == 0:
		clearance = _door_zone(item.door_start, item.door_end, _inward(item.building.footprint, item.door_start, item.door_end), DOOR_DEPTH + 0.4, 0.0)
	for i in range(shapes.size()):
		for j in range(i + 1, shapes.size()):
			if not bounds[i].intersects(bounds[j]):
				continue
			for a in range(shapes[i].size()):
				for b in range(shapes[j].size()):
					var shared := FoundationInteriorGenerator._collinear_overlap_segment(
						shapes[i][a], shapes[i][(a + 1) % shapes[i].size()], shapes[j][b], shapes[j][(b + 1) % shapes[j].size()], 0.02
					)
					if float(shared["length"]) > 0.05:
						_split_partition(item, level, shared["start"], shared["end"], clearance)


static func _split_partition(item: BuildingPlan, level: LevelPlan, start: Vector2, end: Vector2, clearance: PackedVector2Array) -> void:
	var direction := (end - start).normalized()
	# Rooms stop slightly short of the outer walls; close that slot.
	if _distance_to_outline(start, item.building.footprint) < 0.45:
		start -= direction * 0.12
	if _distance_to_outline(end, item.building.footprint) < 0.45:
		end += direction * 0.12
	var length := start.distance_to(end)
	var cursor := 0.0
	var gaps: Array[Vector2] = []
	for portal in level.portals:
		var middle := (portal.start + portal.end) * 0.5
		if Geometry2D.get_closest_point_to_segment(middle, start, end).distance_to(middle) > 0.05 or absf(direction.cross((portal.end - portal.start).normalized())) > 0.05:
			continue
		var center := (middle - start).dot(direction)
		gaps.append(Vector2(maxf(0.0, center - portal.width * 0.5), minf(length, center + portal.width * 0.5)))
	gaps.sort()
	for gap in gaps:
		_add_wall_piece(level.partitions, start + direction * cursor, start + direction * gap.x, clearance)
		_add_wall_piece(level.lintels, start + direction * gap.x, start + direction * gap.y, clearance)
		cursor = maxf(cursor, gap.y)
	_add_wall_piece(level.partitions, start + direction * cursor, end, clearance)


static func _add_wall_piece(target: Array[PackedVector2Array], start: Vector2, end: Vector2, clearance: PackedVector2Array) -> void:
	if start.distance_to(end) < 0.05:
		return
	var pieces: Array[PackedVector2Array] = [PackedVector2Array([start, end])]
	if not clearance.is_empty():
		pieces = Geometry2D.clip_polyline_with_polygon(pieces[0], clearance)
	for piece in pieces:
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


# --- Rooms: wall, centre and repeated groups that keep doors and paths clear.

static func _furnish(
	result: Gen.AreaResult, item: BuildingPlan, level: LevelPlan, plan: RoomPlan, windows: Array[PackedVector2Array], entry_point: Vector2,
	angle: float, pinned: Array[Dictionary]
) -> void:
	var room := plan.room
	var elevation := level.elevation
	var rng := RandomNumberGenerator.new()
	rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_furniture:%s" % room.room_id))
	var doors: Array[PackedVector2Array] = []
	var stops: Array[Vector2] = []
	if entry_point.is_finite():
		stops.append(entry_point)
		doors.append(_door_zone(item.door_start, item.door_end, _inward(item.building.footprint, item.door_start, item.door_end), DOOR_DEPTH + 0.4, 0.25))
	for portal in level.portals:
		if not (portal.room_a_id == room.room_id or portal.room_b_id == room.room_id):
			continue
		var inward := _inward(room.boundary, portal.start, portal.end)
		doors.append(_door_zone(portal.start, portal.end, inward, DOOR_DEPTH, 0.0))
		stops.append((portal.start + portal.end) * 0.5 + inward * 0.6)
	# Every entry of `groups` is {"pieces": Array[Dictionary], "shapes": Array[PackedVector2Array]}.
	var groups: Array[Dictionary] = []
	for piece in pinned:
		var at: Vector3 = piece["transform"].origin
		if Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), room.boundary):
			groups.append({"pieces": [piece], "shapes": [Gen.box_corners_2d(piece["transform"], piece["size"])], "flat": [], "keep": true})
	var theme: Dictionary = THEMES[plan.theme]
	var grid: AStarGrid2D
	if not stops.is_empty() and (theme.has("center") or theme.has("wall")):
		grid = _walk_grid(room.boundary)
		for index in range(stops.size()):
			stops[index] = _standing_room(grid, stops[index])
	for name: StringName in theme.get("center", []):
		var placed := false
		for turn in [0.0, PI * 0.5]:
			var frame := Transform3D(Basis(Vector3.UP, -angle + turn), Vector3(room.label_point.x, elevation, room.label_point.y))
			var group := _make_group(CENTER_GROUPS[name], frame)
			if _fits(group, room.boundary, doors, groups, 0.7):
				groups.append(group)
				placed = grid == null or _connected(grid, stops, groups)
				if placed:
					break
				groups.pop_back()
		if placed:
			break
	for entry: Variant in theme.get("wall", []):
		for name: StringName in (entry if entry is Array else [entry]):
			if _place_on_wall(WALL_GROUPS[name], room.boundary, elevation, doors, windows, groups, rng):
				break
	if theme.has("fill"):
		_fill(theme["fill"], room.boundary, Transform3D(Basis(Vector3.UP, -angle), Vector3(room.label_point.x, elevation, room.label_point.y)), doors, groups)
	# When a walker cannot use the furnished room, put the groups back one at a time and leave out
	# those in the way. A room too tight for any of them stays empty.
	if grid != null and not _connected(grid, stops, groups):
		var kept: Array[Dictionary] = []
		for group in groups:
			kept.append(group)
			if not group.has("keep") and not _connected(grid, stops, kept):
				kept.pop_back()
		groups = kept
	for group in groups:
		for piece: Dictionary in group["pieces"]:
			if String(piece["id"]).is_empty():
				piece["id"] = StringName("%s_%s_%d" % [room.room_id, piece["asset"], plan.furniture.size()])
			plan.furniture.append(piece)


static func _make_group(pieces: Array, frame: Transform3D) -> Dictionary:
	var group := {"pieces": [], "shapes": [], "flat": []}
	for piece: Array in pieces:
		var size: Vector3 = Kit.SIZES[piece[0]]
		var transform := frame * Transform3D(Basis(Vector3.UP, deg_to_rad(piece[3])), Vector3(piece[1], 0.0, piece[2]))
		group["pieces"].append({"asset": piece[0], "transform": transform, "size": size, "id": &""})
		group["flat" if piece[0] in Kit.FLAT else "shapes"].append(Gen.box_corners_2d(transform, size))
	return group


static func _place_on_wall(
	pieces: Array, boundary: PackedVector2Array, elevation: float, doors: Array[PackedVector2Array],
	windows: Array[PackedVector2Array], groups: Array[Dictionary], rng: RandomNumberGenerator
) -> bool:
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
				return true
	return false


## Repeats groups over a lattice, with an aisle all round each of them.
static func _fill(names: Array, boundary: PackedVector2Array, frame: Transform3D, doors: Array[PackedVector2Array], groups: Array[Dictionary]) -> void:
	var bounds := FoundationBlockRecord._bounds_for_boundary(boundary)
	var reach := ceili(bounds.size.length() * 0.5 / FILL_STEP)
	var placed := 0
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			for option in range(names.size()):
				var group := _make_group(CENTER_GROUPS[names[(placed + option) % names.size()]], frame.translated_local(Vector3(x, 0.0, z) * FILL_STEP))
				if _fits(group, boundary, doors, groups, AISLE):
					groups.append(group)
					placed += 1
					break


static func _fits(group: Dictionary, boundary: PackedVector2Array, blocked: Array[PackedVector2Array], groups: Array[Dictionary], margin: float) -> bool:
	for shape: PackedVector2Array in group["flat"]:
		if not Geometry2D.clip_polygons(shape, boundary).is_empty():
			return false
	for shape: PackedVector2Array in group["shapes"]:
		# Most candidates fail on a corner outside the room, which is cheap to see.
		for corner in shape:
			if not Geometry2D.is_point_in_polygon(corner, boundary):
				return false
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


## Walking grid of one empty room: open wherever the middle of a walker fits between the walls.
static func _walk_grid(boundary: PackedVector2Array) -> AStarGrid2D:
	var bounds := FoundationBlockRecord._bounds_for_boundary(boundary)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i((bounds.size / WALK_CELL).ceil()) + Vector2i.ONE)
	grid.offset = bounds.position
	grid.cell_size = Vector2.ONE * WALK_CELL
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	grid.fill_solid_region(grid.region)
	var count := 0
	for open in Geometry2D.offset_polygon(boundary, -PARTITION * 0.5 - WALK_RADIUS, Geometry2D.JOIN_MITER):
		for cell in _cells_in(grid, open):
			grid.set_point_solid(cell, false)
			count += 1
	grid.set_meta(&"open", count)
	return grid


static func _cells_in(grid: AStarGrid2D, polygon: PackedVector2Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var bounds := FoundationBlockRecord._bounds_for_boundary(polygon)
	var first := Vector2i(((bounds.position - grid.offset) / WALK_CELL).floor()).clamp(Vector2i.ZERO, grid.region.size - Vector2i.ONE)
	var last := Vector2i(((bounds.end - grid.offset) / WALK_CELL).ceil()).clamp(Vector2i.ZERO, grid.region.size - Vector2i.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if Geometry2D.is_point_in_polygon(grid.offset + Vector2(x, y) * WALK_CELL, polygon):
				cells.append(Vector2i(x, y))
	return cells


## True when a walker gets from the first door to every other door and to most of the free floor.
static func _connected(grid: AStarGrid2D, stops: Array[Vector2], groups: Array[Dictionary]) -> bool:
	var filled: Array[Vector2i] = []
	for group in groups:
		for shape: PackedVector2Array in group["shapes"]:
			for cell in _cells_in(grid, Geometry2D.offset_polygon(shape, WALK_RADIUS, Geometry2D.JOIN_MITER)[0]):
				if not grid.is_point_solid(cell):
					grid.set_point_solid(cell)
					filled.append(cell)
	var free: int = grid.get_meta(&"open") - filled.size()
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


## A door in a tight corner opens onto a spot too narrow to stand on; use the closest one that is not.
static func _standing_room(grid: AStarGrid2D, stop: Vector2) -> Vector2:
	if _open_cell(grid, stop).x >= 0:
		return stop
	var best := stop
	var distance := 1.2
	for y in range(grid.region.size.y):
		for x in range(grid.region.size.x):
			var point := grid.get_point_position(Vector2i(x, y))
			if not grid.is_point_solid(Vector2i(x, y)) and point.distance_to(stop) < distance:
				best = point
				distance = point.distance_to(stop)
	return best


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
