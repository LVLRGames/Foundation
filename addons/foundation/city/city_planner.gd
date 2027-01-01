extends RefCounted

## Plans every enterable, furnished building and the street furniture of one world-to-chair area
## as Node-free data.
## Works on a private copy of the world: the area result, its serialization and saved states are
## never changed. Same area in, same plan out.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const ChairPin = preload("res://addons/foundation/world_to_chair/chair_pin.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Furniture = preload("res://addons/foundation/city/city_furniture.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Trim = preload("res://addons/foundation/city/city_trim.gd")
const Plans = preload("res://addons/foundation/city/city_plans.gd")
const Streets = preload("res://addons/foundation/city/city_streets.gd")
const Style = preload("res://addons/foundation/city/city_style.gd")
const Grounds = preload("res://addons/foundation/city/city_grounds.gd")

const DOOR_HEIGHT := 2.4
const NO_ENTRANCE := "neither a ramp nor stairs fit in front of the door"
## Share of the free floor that furniture may not cut off from the door.
const OPEN_SHARE := 0.85
## In a small room the corner behind a tub is already a large share.
const OPEN_SHARE_SMALL := 0.5
## Share of the empty room that a walker must still be able to stand on.
const LEFT_SHARE := 0.15
const DOOR_DEPTH := 1.2
## The clear opening of a garage door, and how far behind it a vehicle needs the floor.
const GATE := Vector2(2.94, 3.0)
## Height and depth of the kit's stoops. The landing is the first metre.
const STOOP := Vector2(0.75, 2.4)
const GATE_DEPTH := 5.0
## Size of a door to the garden, which fits under a back porch.
const BACK_DOOR := Vector2(1.1, 1.95)
## Glass narrower or lower than this is wall.
const PANE := 0.4
## The bays of a tower are the wall itself, with their glass well inside it.
const TOWER_GLASS := 0.165
## Makes of doors by what a building is, the most fitting first, and those for rooms that nobody looks into.
const MAKES := {
	Layout.HOUSE: ["interior_door_panel_door"], Layout.APARTMENTS: ["interior_door_flush_door"], Layout.FLATS_OVER_SHOP: ["interior_door_panel_door"],
	Layout.OFFICE: ["interior_door_glass_door", "interior_door_slide_panel"], Layout.CLINIC: ["interior_door_flush_door", "interior_door_slide_panel"],
	Layout.CAFE: ["swing_door_batwing", "swing_door_shop_glass", "swing_door_banded_door"], Layout.SHOP: ["swing_door_banded_door"], Layout.WAREHOUSE: ["swing_door_banded_door"],
}
const PLAIN_MAKES: Array[String] = ["interior_door_flush_door", "interior_door_panel_door", "interior_door_plank_door", "interior_door_hatch_door", "interior_door_hide_curtain"]
## Rooms whose doors are shut when nobody is there, and those that people see each other through.
const SHUT_ROOMS: Array[StringName] = [&"bathroom", &"ensuite", &"wc", &"laundry", &"storage", &"stock"]
const GLAZED_ROOMS: Array[StringName] = [&"office", &"meeting", &"open_office", &"break_room", &"waiting", &"reception", &"lobby"]
const WINDOW_SIZE := 1.5
## How far a window may slide along its wall to clear an inner wall, and the free width beside it.
const WINDOW_SLIDE := 1.5
const WINDOW_GAP := 0.08
const WALL_GAP := 0.09
## Pieces taller than this stay away from windows.
const TALL := 1.13
const WALK_CELL := 0.15
## The free width kept around repeated groups, and how many places are tried for their rows each way.
const AISLE := 1.1
## From this many square metres on, a room for one person becomes a room for many.
const ROOMY := {&"office": [44.0, &"open_office"], &"exam": [40.0, &"med_bay"], &"meeting": [90.0, &"open_office"]}
## What lies over halls that a house has only once.
const UPSTAIRS := {&"cells": &"meeting", &"bank": &"open_office"}
const SLIDES := 3
## Free floor in front of whatever stands against a wall, in ordinary rooms and in small ones.
const CLEAR := 0.9
const CLEAR_SMALL := 0.55
const SMALL_ROOM := 9.0
const TRIES := 8
const WIDE_ROOM := 150.0
## Rows of seats, or halves of them, that make a room worth a stage.
const AUDIENCE := 6
## Halls larger than this have columns. Deep groups that people use from the front.
const COLUMNS := 90.0
const SERVED: PackedStringArray = ["cell_gate", "toilet_cubicle", "teller_line", "snack_counter"]
const BIG_ROOM := 150.0
## Kitchens and their guests see each other through an opening between these heights.
const HATCH_SILL := 1.0
const HATCH_TOP := 2.1
## Built thickness of outer walls and of partitions; the builder uses the same values.
const WALL := 0.25
const PARTITION := 0.15
## Thickness of a floor, taken off the height of the rooms under it.
const CEILING := 0.2
## Wider than the 0.35 m player capsule, so furniture never leaves a hair-width aisle.
const WALK_RADIUS := 0.5
const WALK_RADIUS_SMALL := 0.4
## In a small room with a back door, which is a way out for everybody.
const WALK_RADIUS_EXIT := 0.45


class RoomPlan:
	extends RefCounted
	var room: FoundationInteriorRoom
	## The room of the floor plan, and what this building or period makes of it.
	var type: StringName
	var theme: StringName
	## Flat number, such as 203, or 0 when the room belongs to the whole building.
	var flat := 0
	## Each entry: {"asset": StringName, "transform": Transform3D, "size": Vector3, "id": StringName}
	var furniture: Array[Dictionary] = []

	func label() -> String:
		var text := Furniture.label(theme)
		return "Flat %d, %s" % [flat, text.to_lower()] if flat > 0 else text


class LevelPlan:
	extends RefCounted
	var index := 0
	var elevation := 0.0
	var rooms: Array[RoomPlan] = []
	## Panelling, cornices, casings and wall lamps from Trim: {"asset", "transform", "scale"}.
	var trim: Array[Dictionary] = []
	## Interior doors. The ids name the two rooms each door joins.
	var portals: Array[FoundationInteriorPortal] = []
	## Interior wall segments (start, end) with door gaps already removed.
	var partitions: Array[PackedVector2Array] = []
	## Spans above interior doors.
	var lintels: Array[PackedVector2Array] = []
	## Serving windows, as wall segments that are open between HATCH_SILL and HATCH_TOP.
	var hatches: Array[PackedVector2Array] = []


class BuildingPlan:
	extends RefCounted
	var building: FoundationBuildingRecord
	## What the building is: one of the kinds in city_layout.gd.
	var kind: StringName
	## What it does for the city, one of Services.NEEDS, or empty.
	var need: StringName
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
	## Shop fronts: {"wall": footprint edge, "asset", "x": its middle from the start of the edge, "scale": width,
	## "shut": {level: stretches of the edge where inner walls meet it}}.
	var fronts: Array[Dictionary] = []
	## Garage doors: {"wall", "x", "asset", "ramp": like the one above}.
	var gates: Array[Dictionary] = []
	## Places for a door to the garden, like gates with "back" set. The rooms decide which of them gets it.
	var backs: Array[Dictionary] = []
	## Every door that opens: {"level", "kind": &"street", &"room" or &"gate", "asset", "frame": where it hangs,
	## "scale", "into": 1 or -1 for the side of the frame its leaves turn to, "open"}. Only "open" changes in play.
	var doors: Array[Dictionary] = []
	## Shared by all levels, empty without: {"corner", "run", "side", "width"} in world XZ.
	var stairs: Dictionary = {}
	## {"center", "out", "half"} in world XZ; `out` points through the elevator door.
	var lift: Dictionary = {}
	## Rooms still without furniture: argument lists for _furnish(). See furnish().
	var pending: Array[Array] = []
	var facades: Array[FoundationFacadeRecord] = []
	## Style.Look: age, materials, roof and everything fixed to the outside.
	var look: RefCounted

	## Height of the ground floor.
	func base() -> float:
		return floor.elevation if floor != null else building.base_elevation

	## Height of the highest point of the roof.
	func roof_top() -> float:
		if not look.stages.is_empty():
			return base() + float(look.stages[-1]["to"])
		return base() + building.height + (0.0 if look.roof == &"flat" else float(Style.roof_shapes(look, building).map(func(shape: Dictionary) -> float: return shape["rise"]).max()))

	## A building without a floor plan has no kind either.
	func label() -> String:
		return look.title if look != null and not look.title.is_empty() else String(Layout.LABELS.get(kind, "Building"))


class CityPlan:
	extends RefCounted
	var buildings: Array[BuildingPlan] = []
	## Everything standing outdoors, in the same form as RoomPlan.furniture plus an optional "scale".
	var street: Array[Dictionary] = []
	## Centre lines of the streets, clipped to nothing; city_roads.gd describes them.
	var lines: Array[Dictionary] = []
	## What is painted on the roads, [polygon, colour, surface], and the dropped kerbs, {"at", "out", "half", "color"}.
	var marks: Array[Array] = []
	var drops: Array[Dictionary] = []
	## Region.flyovers() of a tile.
	var flyovers: Array[Dictionary] = []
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
			parts.append(var_to_str([item.windows, item.fronts, item.gates, item.doors]))
			parts.append(item.look.fingerprint())
			for level in item.levels:
				parts.append(var_to_str([level.partitions, level.hatches]))
				for room in level.rooms:
					parts.append("%s|%s|%d|%s" % [room.room.room_id, room.theme, room.flat, var_to_str(room.furniture)])
		parts.append(var_to_str([street, paint, plots, wires, labels, marks, drops]))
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
	for key: StringName in [&"region", &"streets"]:
		if result.has_meta(key):
			graded.set_meta(key, result.get_meta(key))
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
	if item.look.dressed:
		return
	if item.enterable:
		_plan_levels(result, item, _seed_for(result, item.building), item.building.stable_id == result.selected_building_id)
		_plan_doors(item)
	else:
		_plan_fronts(item, null)
	Style.dress(result, item, walls(item))


## Fills the rooms of an outlined building. Does nothing the second time.
static func furnish(result: Gen.AreaResult, item: BuildingPlan) -> void:
	for arguments in item.pending:
		_furnish.callv([result, item] + arguments)
	if not item.pending.is_empty():
		Trim.finish(item, walls(item), holes, item.building.floor_height - CEILING, WALL, PARTITION * 0.5)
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
	if result.inputs.has("district"):
		item.kind = Style.kind_for(&"shopping" if building.has_meta(&"shop") else StringName(result.inputs["district"]), building, rng.randf())
	else:
		item.kind = Layout.kind_for(building, interior.primary_use, allows_shops, rng.randf())
	if building.has_meta(&"church"):
		item.kind = Layout.SHOP
	for portal in item.floor.portals:
		if portal.portal_kind == FoundationInteriorPortal.KIND_EXTERIOR:
			item.door_start = portal.start
			item.door_end = portal.end
	if (building.has_meta(&"church") or building.get_meta(&"need", &"") == &"fuel") and item.door_start.is_finite():
		_center_door(item)
	item.ramp = result.ramp if selected else Gen.entry_ramp_for(result, building, item.floor)
	item.closed_reason = _entry_problem(result, item)
	for slope: float in [34.0, 38.0]:
		if item.closed_reason != NO_ENTRANCE:
			break
		_climb(result, item, slope)
		item.closed_reason = _entry_problem(result, item)
	if not item.closed_reason.is_empty():
		return item
	if result.inputs.has("tile"):
		_add_stoop(result, item)
	item.enterable = true
	return item


## The door of a church or a gas station is in the middle of its front, and that of a cathedral is wide.
static func _center_door(item: BuildingPlan) -> void:
	var wall := wall_index(item.building.footprint, item.door_start, item.door_end)
	if wall < 0:
		return
	var a := item.building.footprint[wall]
	var b := item.building.footprint[(wall + 1) % item.building.footprint.size()]
	var half := (item.door_end - item.door_start).normalized() * (1.1 if item.building.has_meta(&"cathedral") else item.door_start.distance_to(item.door_end) * 0.5)
	for portal in item.floor.portals:
		if portal.portal_kind == FoundationInteriorPortal.KIND_EXTERIOR:
			portal.start = (a + b) * 0.5 - half
			portal.end = (a + b) * 0.5 + half
			item.door_start = portal.start
			item.door_end = portal.end


static func _seed_for(result: Gen.AreaResult, building: FoundationBuildingRecord) -> int:
	return FoundationSeed.derive(result.world.metadata.seed, StringName("city_building:%s" % (building.get_meta(&"plan") if building.has_meta(&"plan") else building.stable_id)))


## Turns the ramp to the door into stairs, which take about half its length.
static func _climb(result: Gen.AreaResult, item: BuildingPlan, slope: float) -> void:
	var top: Vector3 = item.ramp["top"]
	var out: Vector3 = ((item.ramp["bottom"] - top) * Vector3(1, 0, 1)).normalized()
	var bottom := top
	var length := 1.0
	for pass_index in 6:
		bottom = top + out * length
		bottom.y = Gen.terrain_height(result, Vector2(bottom.x, bottom.z))
		length = maxf(1.0, (top.y - bottom.y) / tan(deg_to_rad(slope)))
	item.ramp = item.ramp.merged({"bottom": bottom, "slope_degrees": slope, "steps": maxi(2, roundi((top.y - bottom.y) / 0.17))}, true)


## A house a few steps above the pavement has a stoop: a landing at its door with the steps down from it.
static func _add_stoop(result: Gen.AreaResult, item: BuildingPlan) -> void:
	var top: Vector3 = item.ramp["top"]
	var rise: float = top.y - item.ramp["bottom"].y
	if rise < 0.3 or rise > 1.2 or not item.kind in [Layout.HOUSE, Layout.APARTMENTS] or not Kit.GROUPS.has(&"stoop") or result.inputs["district"] == "trailer":
		return
	if not item.building.has_meta(&"party") and posmod(hash(String(item.building.stable_id)), 5) < 2:
		return
	var plain := [item.ramp, item.street]
	var length := STOOP.y * clampf(rise / STOOP.x, 0.8, 1.3)
	var out: Vector3 = ((item.ramp["bottom"] - top) * Vector3(1, 0, 1)).normalized()
	var bottom := top + out * length
	bottom.y = Gen.terrain_height(result, Vector2(bottom.x, bottom.z))
	item.ramp = item.ramp.merged({"bottom": bottom, "width": 2.3, "landing": length * 0.42, "steps": 4, "kit": true}, true)
	if not _entry_problem(result, item).is_empty():
		item.ramp = plain[0]
		item.street = plain[1]


static func _entry_problem(result: Gen.AreaResult, item: BuildingPlan) -> String:
	if not item.door_start.is_finite() or wall_index(item.building.footprint, item.door_start, item.door_end) < 0:
		return "no usable front door"
	var way := item.ramp
	if way.has("steps"):
		# Stairs may be steeper than a ramp, and a metre in front of them is enough.
		var back: Vector3 = (way["top"] - way["bottom"]) * Vector3(1, 0, 1)
		way = way.merged({"slope_degrees": 0.0, "bottom": way["bottom"] + back.normalized() * 0.5}, true)
	if not Gen.entry_safe_for(result, item.building, way):
		return NO_ENTRANCE
	item.street = ChairPin.street_point(result, item.building, item.ramp)
	if result.inputs.has("tile"):
		# street_point() does not count an avenue on the east or south edge of the tile as inside it.
		var bottom := Vector2(item.ramp["bottom"].x, item.ramp["bottom"].z)
		var out := (bottom - Vector2(item.ramp["top"].x, item.ramp["top"].z)).normalized()
		var end := result.rect.end
		for point: Vector2 in [Vector2(end.x, bottom.y), Vector2(bottom.x, end.y)]:
			if (point - bottom).normalized().dot(out) > 0.8 and point.distance_to(bottom) < minf(30.0, item.street.distance_to(bottom)) and ChairPin._clear_approach(result, item.building, bottom + out * 1.2, point):
				item.street = point - out * 0.05
	if item.building.get_meta(&"need", &"") == &"castle":
		# Its door opens to the ward, and the road comes up to that.
		item.street = Vector2(item.ramp["bottom"].x, item.ramp["bottom"].z) + item.building.frontage_direction * 3.0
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


## The outer walls: {"index", "a", "b", "along", "out", "length", "openings", "panes", "gates", "door"} per footprint
## edge, for whoever draws, furnishes or walks through them, from either side. Openings are windows, panes the
## glass of shop fronts and gates garage doors, all as Rect2(distance from a, height above the floor, width, height).
## "glass" is how far behind the face of the wall its panes sit, "blank" the glass of a tower that has a wall behind it.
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
			door = Rect2(minf(d0, d1), 0.0, absf(d1 - d0), DOOR_HEIGHT if item.look.family.is_empty() else Kit.SIZES[StringName(item.look.pieces["door"])].y)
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
		if item.building.has_meta(&"church"):
			openings.clear()
			var grand: bool = item.building.has_meta(&"cathedral")
			var count := Style.church_bays(item.building, length)
			for step in count if not (grand and door.has_area()) else 0:
				var middle := length * (step + 0.5) / count
				var rect := Rect2(middle - 0.55, 1.0, 1.1, 3.3) if not grand else Rect2(middle - 1.0, 3.2, 2.0, 5.6)
				var hidden := Geometry2D.offset_polygon(item.building.get_meta(&"church"), 1.0)[0]
				if grand and Geometry2D.is_point_in_polygon(a + along * middle, Geometry2D.offset_polygon(item.building.get_meta(&"cathedral")[1], 1.0)[0]):
					continue
				if not (door.has_area() and rect.intersects(door.grow(0.7))) and not Geometry2D.is_point_in_polygon(a + along * middle, hidden):
					openings.append(rect)
		var panes: Array[Rect2] = []
		var blank: Array[Rect2] = []
		for front in item.fronts:
			if front["wall"] == index:
				var clear := _front_glass(item, front, door)
				panes.append_array(clear)
				if front.has("level"):
					blank.append_array(_blank_glass(front, clear, door))
		var gates: Array[Rect2] = []
		for gate in item.gates:
			if gate["wall"] == index:
				gates.append(gate_rect(item, gate))
		openings = openings.filter(func(rect: Rect2) -> bool: return not _behind_front(item, index, rect))
		list.append({"index": index, "a": a, "b": b, "along": along, "out": -_inward(footprint, a, b), "length": length, "openings": openings, "panes": panes, "blank": blank, "gates": gates, "door": door, "glass": 0.1 if item.look.family.is_empty() else TOWER_GLASS})
	return list


## Garage doors are lowered until the box of their curtain fits under the floor above.
static func gate_scale(item: BuildingPlan, asset: StringName) -> float:
	return minf(1.0, (item.building.floor_height - 0.03) / Kit.SIZES[asset].y)


static func gate_rect(item: BuildingPlan, gate: Dictionary) -> Rect2:
	var size := BACK_DOOR if gate.has("back") else Vector2(GATE.x, GATE.y * gate_scale(item, gate["asset"]))
	return Rect2(gate["x"] - size.x * 0.5, 0.0, size.x, size.y)


## Every hole in one of the walls().
static func holes(wall: Dictionary) -> Array[Rect2]:
	var list: Array[Rect2] = []
	list.assign(wall["openings"] + wall["panes"] + wall["gates"])
	if (wall["door"] as Rect2).has_area():
		list.append(wall["door"])
	return list


## The holes behind a shop front: its panes, without the slabs, inner walls and door that cross them. Who looks at a
## wall from outside sees it run from right to left, so what is at +x in a model lies nearer to the wall's start.
static func _front_glass(item: BuildingPlan, front: Dictionary, door: Rect2) -> Array[Rect2]:
	var list: Array[Rect2] = []
	for pane in Kit.panes(front["asset"]):
		var whole := Rect2(front["x"] - pane.end.x * front["scale"], pane.position.y + front.get("y", 0.0), pane.size.x * front["scale"], pane.size.y)
		for level: int in ([front["level"]] if front.has("level") else range(item.building.floor_count)):
			var pieces: Array[Rect2] = [whole.intersection(Rect2(-1000.0, item.building.floor_height * level, 2000.0, item.building.floor_height - CEILING))]
			for span: Vector2 in front["shut"].get(level, []):
				pieces = _without(pieces, Rect2(span.x, -1.0, span.y - span.x, 100.0))
			if door.has_area():
				pieces = _without(pieces, door.grow_individual(0.12, 0.0, 0.12, 0.1))
			list.append_array(pieces.filter(func(piece: Rect2) -> bool: return minf(piece.size.x, piece.size.y) > PANE))
	return list


## The glass of a front that nobody can look through.
static func _blank_glass(front: Dictionary, clear: Array[Rect2], door: Rect2) -> Array[Rect2]:
	var list: Array[Rect2] = []
	for pane in Kit.panes(front["asset"]):
		list.append(Rect2(front["x"] - pane.end.x * front["scale"], pane.position.y + front["y"], pane.size.x * front["scale"], pane.size.y))
	for hole in clear:
		list = _without(list, hole)
	return _without(list, door) if door.has_area() else list


## Rectangles with a hole that starts at or below their foot.
static func _without(pieces: Array[Rect2], hole: Rect2) -> Array[Rect2]:
	var rest: Array[Rect2] = []
	for piece in pieces:
		if not piece.intersects(hole):
			rest.append(piece)
			continue
		rest.append(Rect2(piece.position, Vector2(hole.position.x - piece.position.x, piece.size.y)))
		rest.append(Rect2(hole.end.x, piece.position.y, piece.end.x - hole.end.x, piece.size.y))
		var from := maxf(piece.position.x, hole.position.x)
		rest.append(Rect2(from, hole.end.y, minf(piece.end.x, hole.end.x) - from, piece.end.y - hole.end.y))
	return rest.filter(func(piece: Rect2) -> bool: return piece.size.x > 0.0 and piece.size.y > 0.0)


## Whether a shop front or garage door takes the place of a window of this wall.
static func _behind_front(item: BuildingPlan, wall: int, rect: Rect2) -> bool:
	return _front_spans(item, wall, rect.position.y).any(func(span: Vector2) -> bool: return span.x < rect.end.x and span.y > rect.position.x)


## Stretches of a wall that shop fronts and garage doors take up at some height.
static func _front_spans(item: BuildingPlan, wall: int, height: float) -> Array[Vector2]:
	var spans: Array[Vector2] = []
	for front in item.fronts:
		var half: float = Kit.SIZES[front["asset"]].x * front["scale"] * 0.5
		if front["wall"] == wall and height >= front.get("y", 0.0) and height < front.get("y", 0.0) + Kit.SIZES[front["asset"]].y:
			spans.append(Vector2(front["x"] - half, front["x"] + half))
	for gate in item.gates:
		var hole := gate_rect(item, gate).grow(0.2)
		if gate["wall"] == wall and height < hole.end.y:
			spans.append(Vector2(hole.position.x, hole.end.x))
	return spans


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
	# Inner walls avoid garage doors as they do windows.
	for gate in item.gates:
		var a := item.building.footprint[gate["wall"]]
		var along := (item.building.footprint[(gate["wall"] + 1) % item.building.footprint.size()] - a).normalized()
		for step: float in [-1.0, 0.0, 1.0]:
			window_centers.append(a + along * (gate["x"] + step))
	var pinned: Array[Dictionary] = []
	var obstacles: Array[PackedVector2Array] = []
	if selected:
		for chair in result.furniture:
			var frame := Gen.furniture_world_transform(result, chair)
			pinned.append({"asset": &"chair", "transform": frame, "size": Kit.SIZES[&"chair"], "id": chair.stable_id})
			obstacles.append(Gen.box_corners_2d(frame, Kit.SIZES[&"chair"], 0.1))
	var workshop := Vector2.INF
	if Style.workshop_gate(item) != 0.0 and not item.gates.is_empty():
		var a := item.building.footprint[item.gates[0]["wall"]]
		workshop = a.move_toward(item.building.footprint[(item.gates[0]["wall"] + 1) % item.building.footprint.size()], item.gates[0]["x"])
	var layout := Layout.generate(item.building.footprint, item.door_start, item.door_end, item.building.floor_count, Layout.CHURCH if item.building.has_meta(&"church") else item.kind, seed, obstacles, window_centers, item.look.era == Style.NEW, District.level()["motor"], workshop, Plans.of(item.kind, item.need, item.look.venue))
	if not layout.stairs.is_empty():
		var corner: Vector2 = layout.stairs["corner"]
		item.stairs = {"corner": layout.frame * corner, "run": layout.frame.basis_xform(layout.stairs["run"]), "side": layout.frame.basis_xform(layout.stairs["side"]), "width": layout.stairs["width"]}
	if not layout.lift.is_empty():
		var center: Vector2 = layout.lift["center"]
		item.lift = {"center": layout.frame * center, "out": layout.frame.basis_xform(layout.lift["out"]), "half": layout.lift["half"]}
	for index in range(1 if layout.upper == null else item.building.floor_count):
		_plan_level(result, item, layout, index, facades, pinned)
		pinned = []
	if not item.look.family.is_empty():
		# Without stairs the other floors are only there from outside.
		for index in range(item.levels.size(), item.building.floor_count):
			for wall in walls(item):
				Style.clad(item, wall, index, [Vector2(-1.0, wall["length"] + 1.0)] as Array[Vector2])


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
		plan.type = cell.type
		var type := cell.type
		if ROOMY.has(type) and not item.look.rooms.has(type) and plan.room.area > ROOMY[type][0]:
			type = ROOMY[type][1]
		plan.theme = item.look.rooms.get(type, type)
		if Layout.BUILT_AS.get(cell.use, &"") == cell.type:
			plan.theme = cell.use
		elif plan.theme == &"great_hall" and plan.room.area < 24.0:
			# Too small for a feast.
			plan.theme = type
		if index > 0:
			plan.theme = UPSTAIRS.get(plan.theme, plan.theme)
		if plan.theme == &"wc" and cell.unit == 0 and item.kind != Layout.HOUSE:
			plan.theme = &"washroom"
		plan.flat = (index + 1) * 100 + cell.unit if cell.unit > 0 else 0
		level.rooms.append(plan)
	for door in source.doors:
		var a: Vector2 = door["start"]
		var b: Vector2 = door["end"]
		level.portals.append(FoundationInteriorPortal.new(StringName("%s_f%d_d%d" % [item.building.stable_id, index, level.portals.size()]), index, ids[door["a"]], ids[door["b"]], layout.frame * a, layout.frame * b))
	for hatch in source.hatches:
		level.hatches.append(layout.frame * hatch)
	_plan_partitions(item, level, shapes)
	_plan_fronts(item, level)
	var windows := _fit_windows(item, level, facades)
	var entry_point := Vector2.INF
	if index == 0:
		entry_point = (item.door_start + item.door_end) * 0.5 + _inward(item.building.footprint, item.door_start, item.door_end) * 0.95
	for plan in level.rooms:
		item.pending.append([level, plan, windows, entry_point if Geometry2D.is_point_in_polygon(entry_point, plan.room.boundary) else Vector2.INF, layout.frame.x.angle(), pinned])


# --- Shop fronts, garage doors and all doors that open.

const BLIND_ROOMS: Array[StringName] = [&"bathroom", &"ensuite", &"wc", &"storage", &"laundry", &"stairs", &"elevator", &"void"]
## No way out of a building leads through these.
const NO_EXIT: Array[StringName] = [&"bathroom", &"ensuite", &"wc", &"stairs", &"elevator", &"void"]
## Back rooms that can take deliveries.
const STORES: Array[StringName] = [&"stock", &"storage", &"office", &"laundry", &"break_room", &"meeting", &"study"]
## Nor does a garage door open into these.
const NO_GATE: Array[StringName] = [&"bathroom", &"ensuite", &"wc", &"stairs", &"elevator", &"void", &"bedroom", &"small_bedroom", &"guest_room", &"study", &"office", &"exam", &"lab", &"meeting", &"laundry"]
## Makes of trusses and beams that suit a warehouse as well as a church.
const SOBER: Array[String] = ["steel_glass", "tiled_white", "oak_brass", "iron_bound", "frontier_plank", "hull_panel", "rust_sheet"]
## Nobody looks out of these, and no daylight falls on the screen.
const DARK_ROOMS: Array[StringName] = [&"cinema", &"theatre"]
## The floor that the door of a vault needs to swing: [depth, how much wider than the way through on either side].
const VAULT_SWING := [2.9, 1.0]

## Shop fronts come with the ground floor, or without one for a closed building. Each floor then says where its
## inner walls meet them, and a garage door that an inner wall would cut in two is bricked up.
static func _plan_fronts(item: BuildingPlan, level: LevelPlan) -> void:
	if item.building.has_meta(&"church"):
		return
	for wall in walls(item):
		var a: Vector2 = wall["a"]
		if wall["door"].has_area() and item.look.family.is_empty() and (level == null or level.index == 0):
			Style.open_front(item, wall, func(x: float) -> bool:
				var point: Vector2 = a + wall["along"] * x - wall["out"] * 0.7
				return level != null and level.rooms.any(func(plan: RoomPlan) -> bool: return plan.type in Layout.PRIVATE and Geometry2D.is_point_in_polygon(point, plan.room.boundary)))
		if level == null:
			continue
		var taken := _taken_wall(item, level, a, wall["b"], false)
		if not item.look.family.is_empty():
			Style.clad(item, wall, level.index, taken + _blind_wall(level, wall))
			continue
		for front in item.fronts:
			if front["wall"] == wall["index"]:
				front["shut"][level.index] = taken + _spans_of(level, wall, func(plan: RoomPlan) -> bool: return plan.theme in DARK_ROOMS)
		if level.index == 0:
			var private := taken + _spans_of(level, wall, func(plan: RoomPlan) -> bool: return plan.type in NO_EXIT or plan.theme == &"vault" or plan.flat != 0)
			private.append_array([Vector2(-1.0, 0.7), Vector2(wall["length"] - 0.7, wall["length"] + 1.0)])
			var opens := func(gate: Dictionary, half: float, never: Array[StringName]) -> bool:
				var inside: Vector2 = a + wall["along"] * gate["x"] - wall["out"] * 1.2
				return not private.any(func(span: Vector2) -> bool: return span.x < gate["x"] + half and span.y > gate["x"] - half) and level.rooms.any(func(plan: RoomPlan) -> bool:
					# All of it, not half of it next door, and with nothing between the wall and the room.
					return not plan.type in never and [-half, 0.0, half].all(func(aside: float) -> bool: return [0.0, 0.7].all(func(back: float) -> bool: return Geometry2D.is_point_in_polygon(inside + wall["along"] * aside + wall["out"] * back, plan.room.boundary))))
			item.gates = item.gates.filter(func(gate: Dictionary) -> bool:
				if gate["wall"] != wall["index"] or not gate.get("service", false):
					return gate["wall"] != wall["index"] or opens.call(gate, GATE.x * 0.5, NO_GATE)
				# Goods come in by a room at the back, whatever that was meant to be.
				var inside: Vector2 = a + wall["along"] * gate["x"] - wall["out"] * 1.2
				for plan in level.rooms:
					if plan.type in STORES and Geometry2D.is_point_in_polygon(inside, plan.room.boundary) and opens.call(gate, GATE.x * 0.5, NO_EXIT):
						plan.type = &"stock"
						plan.theme = item.look.rooms.get(&"stock", &"stock")
						return true
				return false)
			var solid := taken + _blind_wall(level, wall)
			# From a room for everyone, or else from a bedroom with a deck in front of it.
			for gate in item.backs:
				if gate.has("exit") and gate["wall"] == wall["index"] and not item.gates.any(func(other: Dictionary) -> bool: return other.has("back")) and opens.call(gate, 0.8, NO_EXIT):
					item.gates.append(gate)
			for asleep: bool in [false, true]:
				for gate in item.backs if item.kind == Layout.HOUSE else []:
					var spot: Vector2 = a + wall["along"] * gate["x"] - wall["out"] * 1.2
					if gate["wall"] == wall["index"] and item.gates.is_empty() and not solid.any(func(span: Vector2) -> bool: return span.x < gate["x"] + BACK_DOOR.x and span.y > gate["x"] - BACK_DOOR.x) \
							and level.rooms.any(func(plan: RoomPlan) -> bool: return Geometry2D.is_point_in_polygon(spot, plan.room.boundary) and (not plan.type in Layout.PRIVATE or asleep and gate["porch"].is_empty() and not plan.type in NO_EXIT)):
						item.gates.append(gate)


## The ends of a tower wall, and what lies in front of bathrooms and stores: solid, seen from both sides.
static func _blind_wall(level: LevelPlan, wall: Dictionary) -> Array[Vector2]:
	var spans: Array[Vector2] = [Vector2(-1.0, 0.7), Vector2(wall["length"] - 0.7, wall["length"] + 1.0)]
	return spans + _spans_of(level, wall, func(plan: RoomPlan) -> bool: return plan.type in BLIND_ROOMS or plan.theme in DARK_ROOMS)


## Which stretches of an outer wall belong to some of the rooms behind it.
static func _spans_of(level: LevelPlan, wall: Dictionary, wanted: Callable) -> Array[Vector2]:
	var spans: Array[Vector2] = []
	var strip := _door_zone(wall["a"], wall["b"], -wall["out"], 0.6, 0.0)
	for plan in level.rooms:
		if not wanted.call(plan):
			continue
		for piece in Geometry2D.intersect_polygons(plan.room.boundary, strip):
			var span := Vector2(INF, -INF)
			for point in piece:
				var at: float = (point - wall["a"]).dot(wall["along"])
				span = Vector2(minf(span.x, at), maxf(span.y, at))
			spans.append(span)
	return spans


static func _plan_doors(item: BuildingPlan) -> void:
	var inward := _inward(item.building.footprint, item.door_start, item.door_end)
	var middle := (item.door_start + item.door_end) * 0.5
	item.doors.append({
		"level": 0, "kind": &"street", "asset": StringName(item.look.pieces["door"]), "scale": Vector3(item.door_start.distance_to(item.door_end) / (Style.KIT_DOOR.x if item.look.family.is_empty() else Kit.SIZES[StringName(item.look.pieces["door"])].x), 1.0, 1.0), "into": -1.0, "open": false,
		"frame": Transform3D(Basis(Vector3.UP, atan2(-inward.x, -inward.y)), Vector3(middle.x, item.floor.elevation, middle.y)),
	})
	for wall in walls(item):
		for gate in item.gates:
			if gate["wall"] == wall["index"]:
				var at: Vector2 = wall["a"] + wall["along"] * gate["x"]
				var hung := Transform3D(Basis(Vector3.UP, atan2(wall["out"].x, wall["out"].y)), Vector3(at.x, item.floor.elevation, at.y))
				if gate.has("back"):
					item.doors.append({"level": 0, "kind": &"street", "asset": StringName(item.look.pieces["door"]), "scale": Vector3(BACK_DOOR.x / Style.KIT_DOOR.x, BACK_DOOR.y / Style.KIT_DOOR.y, 1.0), "into": -1.0, "open": false, "frame": hung})
					continue
				# Work goes on behind the first one.
				item.doors.append({"level": 0, "kind": &"gate", "asset": gate["asset"], "scale": Vector3(1.0, gate_scale(item, gate["asset"]), 1.0), "into": 1.0, "open": gate == item.gates[0] and (not gate.get("service", false) or hash(item.building.stable_id) % 4 == 0), "frame": hung})
	for level in item.levels:
		var rooms: Dictionary = {}
		for plan in level.rooms:
			rooms[plan.room.room_id] = plan
		for portal in level.portals:
			if rooms.has(portal.room_a_id) and rooms.has(portal.room_b_id):
				_plan_room_door(item, level, portal, rooms[portal.room_a_id], rooms[portal.room_b_id])


## Doors between rooms. Halls and open kitchens run into each other without one.
static func _plan_room_door(item: BuildingPlan, level: LevelPlan, portal: FoundationInteriorPortal, a: RoomPlan, b: RoomPlan) -> void:
	var rank := func(plan: RoomPlan) -> int: return 0 if plan.type in Layout.CIRCULATION else 2 if plan.type in Layout.PRIVATE else 1
	var private: int = maxi(rank.call(a), rank.call(b))
	if portal.width > Layout.WIDE_DOOR + 0.1 or &"elevator" in [a.type, b.type]:
		return
	var home := item.kind == Layout.HOUSE
	var stairs := &"stairs" in [a.type, b.type]
	if a.flat == b.flat and (private == 0 or stairs) and (home or not stairs):
		return
	if home and private == 1 and item.look.era == Style.NEW:
		return
	# It turns into the room it closes, against the nearer wall.
	var inner: RoomPlan = a if rank.call(a) > rank.call(b) or (rank.call(a) == rank.call(b) and a.room.area < b.room.area) else b
	var double := portal.width > Layout.DOOR + 0.5
	var names: Array = MAKES.get(item.kind, [])
	if inner.type in SHUT_ROOMS or stairs or (item.kind == Layout.OFFICE and not inner.type in GLAZED_ROOMS):
		names = PLAIN_MAKES
	var asset := _door_make(names, double, item.look.era, hash(String(item.building.stable_id)))
	var into := _inward(inner.room.boundary, portal.start, portal.end)
	var vault := Kit.one_of(&"vault_door", hash(String(item.building.stable_id)), item.look.era)
	if inner.theme == &"vault" and not vault.is_empty():
		# It stands on the wall of the hall and swings out into that.
		var at := (portal.start + portal.end) * 0.5 - into * PARTITION * 0.5
		item.doors.append({
			"level": level.index, "kind": &"vault", "asset": vault, "scale": Vector3(portal.width / 1.125, 1.0, 1.0), "into": 1.0, "open": hash(item.building.stable_id) % 3 == 0,
			"frame": Transform3D(Basis(Vector3.UP, atan2(-into.x, -into.y)), Vector3(at.x, level.elevation, at.y)),
		})
		return
	if asset.is_empty():
		return
	var facing := into
	var hinge := portal.start if _corner_near(portal.start, inner.room.boundary) < _corner_near(portal.end, inner.room.boundary) else portal.end
	var middle := (portal.start + portal.end) * 0.5
	# Leaves hang on the left of their frame.
	if Vector2(-facing.y, facing.x).dot(hinge - middle) < 0.0:
		facing = -facing
	var open := not (inner.type in SHUT_ROOMS or a.flat != b.flat or a.theme in DARK_ROOMS or b.theme in DARK_ROOMS)
	if open and private == 2 and not stairs:
		open = posmod(hash(String(portal.portal_id)), 5) < 2
	item.doors.append({
		"level": level.index, "kind": &"room", "asset": asset, "scale": Vector3(portal.width / (Layout.WIDE_DOOR if double else Layout.DOOR), 1.0, 1.0), "into": signf(into.dot(facing)), "open": open,
		"frame": Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(middle.x, level.elevation, middle.y)),
	})


static func _door_make(names: Array, double: bool, era: StringName, pick: int) -> StringName:
	for name: String in names + PLAIN_MAKES:
		var asset := StringName(name + ("_double" if double else ""))
		if Kit.PIECES.has(asset):
			return Kit.one_of(asset, pick, era)
	return &""


static func _corner_near(point: Vector2, polygon: PackedVector2Array) -> float:
	var best := INF
	for corner in polygon:
		best = minf(best, corner.distance_to(point))
	return best


# --- Windows: slid along the facade until no inner wall or stair crosses them, or left out.

## Updates `item.windows` for one level and returns the floor zones in front of its windows.
static func _fit_windows(item: BuildingPlan, level: LevelPlan, facades: Array[FoundationFacadeRecord]) -> Array[PackedVector2Array]:
	var zones: Array[PackedVector2Array] = []
	var storey_height := item.building.floor_height
	for facade in facades:
		var length := facade.start.distance_to(facade.end)
		var along := (facade.end - facade.start) / length
		var taken := _taken_wall(item, level, facade.start, facade.end)
		taken.append_array(_spans_of(level, {"a": facade.start, "b": facade.end, "along": along, "out": facade.outward_normal}, func(plan: RoomPlan) -> bool: return plan.theme in DARK_ROOMS))
		var edge := wall_index(item.building.footprint, facade.start, facade.end)
		var reversed := edge >= 0 and facade.start.distance_squared_to(item.building.footprint[edge]) > 1.0
		var shown_through: Array[Vector2] = []
		for span in _front_spans(item, edge, storey_height * level.index + 1.0):
			var shown := Vector2(length - span.y, length - span.x) if reversed else span
			shown_through.append(shown)
			taken.append(shown)
			zones.append(_door_zone(facade.start + along * shown.x, facade.start + along * shown.y, -facade.outward_normal, 0.6, 0.0))
		var kept: Array[Rect2] = []
		var blocked: Array[Rect2] = []
		for rect: Rect2 in item.windows[facade.stable_id]:
			if floori(rect.position.y / storey_height) != level.index:
				kept.append(rect)
			elif shown_through.any(func(span: Vector2) -> bool: return span.x < rect.end.x and span.y > rect.position.x):
				# The shop front is its window.
				continue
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
static func _taken_wall(item: BuildingPlan, level: LevelPlan, start: Vector2, end: Vector2, with_door := true) -> Array[Vector2]:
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
	if with_door and level.index == 0 and wall_index(PackedVector2Array([start, end]), item.door_start, item.door_end) >= 0:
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
	var hatched: Array[Vector2] = []
	for portal in level.portals:
		var middle := (portal.start + portal.end) * 0.5
		if Geometry2D.get_closest_point_to_segment(middle, start, end).distance_to(middle) > 0.05 or absf(direction.cross((portal.end - portal.start).normalized())) > 0.05:
			continue
		var center := (middle - start).dot(direction)
		gaps.append(Vector2(maxf(0.0, center - portal.width * 0.5), minf(length, center + portal.width * 0.5)))
	for hatch in level.hatches:
		var middle := (hatch[0] + hatch[1]) * 0.5
		if Geometry2D.get_closest_point_to_segment(middle, start, end).distance_to(middle) < 0.05 and absf(direction.cross((hatch[1] - hatch[0]).normalized())) < 0.05:
			var half := hatch[0].distance_to(hatch[1]) * 0.5
			gaps.append(Vector2((middle - start).dot(direction) - half, (middle - start).dot(direction) + half))
			hatched.append(gaps[-1])
	gaps.sort()
	for gap in gaps:
		_add_wall_piece(level.partitions, start + direction * cursor, start + direction * gap.x, clearance)
		if gap in hatched:
			cursor = gap.y
			continue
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

## The car that is being mended in a workshop: one that fits into it.
static func _car_for(item: BuildingPlan) -> StringName:
	for turn in 8:
		var car := Kit.one_of(&"car", hash(String(item.building.stable_id)) + turn, item.look.era)
		if Kit.SIZES.has(car) and Kit.SIZES[car].x < 2.3 and Kit.SIZES[car].z < 4.9:
			return car
	return &""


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
	# Where people come in, and which way they look then.
	var entry := entry_point
	var ahead := Vector2.ZERO
	if entry_point.is_finite():
		stops.append(entry_point)
		# Whoever comes in sees the room before they meet the first thing in it.
		var hall: bool = item.kind != Layout.HOUSE and room.area > SMALL_ROOM * 4.0
		doors.append(_door_zone(item.door_start, item.door_end, _inward(item.building.footprint, item.door_start, item.door_end), clampf(sqrt(room.area) * 0.32, DOOR_DEPTH + 0.4, 3.4) if hall else DOOR_DEPTH + 0.4, 0.6 if hall else 0.25))
		ahead = _inward(item.building.footprint, item.door_start, item.door_end)
	for portal in level.portals:
		if not (portal.room_a_id == room.room_id or portal.room_b_id == room.room_id):
			continue
		var inward := _inward(room.boundary, portal.start, portal.end)
		if plan.theme != &"vault" and level.rooms.any(func(other: RoomPlan) -> bool: return other.theme == &"vault" and other.room.room_id in [portal.room_a_id, portal.room_b_id]):
			doors.append(_door_zone(portal.start, portal.end, inward, VAULT_SWING[0], VAULT_SWING[1]))
		else:
			doors.append(_door_zone(portal.start, portal.end, inward, DOOR_DEPTH if room.area > SMALL_ROOM * 0.7 else 1.0, 0.0))
		stops.append((portal.start + portal.end) * 0.5 + inward * 0.6)
		if ahead == Vector2.ZERO:
			entry = stops[-1]
			ahead = inward
	var in_bay: Array[Dictionary] = pinned.duplicate()
	var leads_out := false
	for gate in item.gates if level.index == 0 else []:
		var a := item.building.footprint[gate["wall"]]
		var b := item.building.footprint[(gate["wall"] + 1) % item.building.footprint.size()]
		var along := (b - a).normalized()
		var inward := _inward(item.building.footprint, a, b)
		var middle: Vector2 = a + along * gate["x"] + inward * 0.95
		if Geometry2D.is_point_in_polygon(middle, room.boundary):
			# Room for a vehicle to come in.
			var half := gate_rect(item, gate).size.x * 0.5
			if plan.theme == &"workshop":
				var car := _car_for(item)
				if not car.is_empty():
					var at: Vector2 = a + along * gate["x"] + inward * (0.75 + Kit.SIZES[car].z * 0.5)
					var frame := Transform3D(Basis(Vector3.UP, atan2(inward.x, inward.y)), Vector3(at.x, elevation, at.y))
					in_bay.append({"asset": car, "transform": frame, "size": Kit.SIZES[car], "id": StringName("%s_car" % room.room_id)})
					continue
			# From the wall on, or a shallow cupboard ends up against the door.
			var sill := middle - inward * 0.95
			leads_out = leads_out or gate.has("back")
			doors.append(_door_zone(sill - along * half, sill + along * half, inward, 0.95 + (0.6 if gate.has("back") else minf(GATE_DEPTH, sqrt(room.area) * 0.5)), 0.0))
			stops.append(middle)
	# Every entry of `groups` is {"pieces": Array[Dictionary], "shapes": Array[PackedVector2Array]}.
	var groups: Array[Dictionary] = []
	for piece in in_bay:
		var at: Vector3 = piece["transform"].origin
		if Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), room.boundary):
			groups.append({"pieces": [piece], "shapes": [Gen.box_corners_2d(piece["transform"], piece["size"])], "flat": [], "keep": true})
	var theme: Dictionary = Furniture.THEMES[plan.theme]
	var style: String = item.look.inside
	# One number for the whole building, so that its pieces match.
	var pick := hash(String(item.building.stable_id))
	var room_height := item.building.floor_height - CEILING - 0.03
	var wall_group := func(name: StringName) -> Array[Array]: return Furniture.arrange(Furniture.WALL_GROUPS[name], style, pick, room_height, plan.theme)
	var center_group := func(name: StringName) -> Array[Array]: return Furniture.arrange(Furniture.CENTER_GROUPS[name], style, pick, room_height, plan.theme)
	var grid: AStarGrid2D
	if not stops.is_empty() and (theme.has("center") or theme.has("wall")):
		grid = _walk_grid(room.boundary, WALK_RADIUS if room.area >= SMALL_ROOM * 1.5 and plan.theme != &"workshop" else WALK_RADIUS_EXIT if leads_out else WALK_RADIUS_SMALL)
		for index in range(stops.size()):
			stops[index] = _standing_room(grid, stops[index])
	var small := room.area < SMALL_ROOM
	var skipped: Array = []
	for hatch in level.hatches:
		var middle := (hatch[0] + hatch[1]) * 0.5
		if _distance_to_outline(middle, room.boundary) > 0.05:
			continue
		var inward := _inward(room.boundary, hatch[0], hatch[1])
		if not theme.has("hatch"):
			# Guests fetch their food here.
			doors.append(_door_zone(hatch[0], hatch[1], inward, 0.8, 0.0))
			continue
		windows = windows + ([_door_zone(hatch[0], hatch[1], inward, 0.6, 0.0)] as Array[PackedVector2Array])
		var at := middle + inward * WALL_GAP
		var group := _make_group(wall_group.call(theme["hatch"]), Transform3D(Basis(Vector3.UP, atan2(inward.x, inward.y)), Vector3(at.x, elevation, at.y)))
		if not group["pieces"].is_empty() and _fits(group, room.boundary, doors, groups, 0.0):
			groups.append(group)
			skipped = theme.get("instead", [])
	for name: StringName in (theme["desk"] if theme.get("desk") is Array else [theme["desk"]]) if theme.has("desk") else []:
		if name == &"nurses" and item.kind != Layout.CLINIC:
			continue
		if _place_desk(center_group.call(name), room.boundary, elevation, entry, ahead, doors, groups, grid, stops):
			break
	if theme.has("focus"):
		_place_focus(theme["focus"], wall_group, center_group, room.boundary, elevation, ahead, doors, groups)
	var along_walls: Array = theme.get("wall", []).duplicate()
	var must: Array = along_walls.slice(0, theme.get("must", 0))
	along_walls = along_walls.slice(must.size())
	var before := groups.duplicate()
	var most := -1
	# A small room often has just one arrangement that holds everything.
	for attempt in (TRIES if room.area < SMALL_ROOM * 3.0 else 1):
		var tried := before.duplicate()
		var order: Array = must.duplicate()
		var score := 0
		if attempt > TRIES / 2 and attempt % 2 == 1:
			# The tub takes the only wall: first what a bathroom cannot do without.
			order.reverse()
		for choice: Variant in order:
			var names: Array = choice.duplicate() if choice is Array else [choice]
			if attempt >= TRIES / 2:
				# A shower instead of a tub, a narrower bed.
				names.reverse()
			var stands: bool = names.any(func(name: StringName) -> bool: return name in skipped)
			var free := windows
			for clear: float in ([CLEAR_SMALL, 0.3] if small or attempt % 2 == 1 else [CLEAR, CLEAR_SMALL]):
				for name: StringName in names:
					# Rather in front of a window than nowhere. The way through a big room is checked once, at the end.
					stands = stands or _place_on_wall(wall_group.call(name), room.boundary, elevation, doors, free, tried, rng, clear, entry, _pull(theme, name) if attempt < 2 else 0.0, grid if room.area < WIDE_ROOM else null, stops)
				free = []
			score += int(stands and &"toilet" in names)
		score += tried.size() * 2
		if score > most:
			most = score
			groups = tried
		if tried.size() >= before.size() + must.size():
			break
	if theme.has("columns") and room.area > COLUMNS:
		_place_columns(wall_group.call(&"column_tall" if room_height > 3.4 else &"column"), room.boundary, elevation, doors + windows, groups)
	for name: StringName in theme.get("center", []):
		var placed := false
		var pieces: Array[Array] = center_group.call(name)
		for turn in ([0.0, PI * 0.5] if not pieces.is_empty() else []):
			var frame := Transform3D(Basis(Vector3.UP, -angle + turn), Vector3(room.label_point.x, elevation, room.label_point.y))
			var group := _make_group(pieces, frame)
			if _fits(group, room.boundary, doors, groups, CLEAR):
				groups.append(group)
				placed = grid == null or _connected(grid, stops, groups)
				if placed:
					break
				groups.pop_back()
		if placed:
			break
	var some: Array = theme.get("some", []).duplicate()
	for count in mini(3, some.size()):
		along_walls.append(some.pop_at(rng.randi_range(0, some.size() - 1)))
	if room.area > BIG_ROOM and theme.has("fill"):
		# A second round of everything but the bar or the stage.
		along_walls.append_array(theme.get("wall", []).filter(func(choice: Variant) -> bool: return not (choice[0] if choice is Array else choice) in theme.get("far", [])))
	for choice: Variant in along_walls:
		for name: StringName in (choice if choice is Array else [choice]):
			if name in skipped or _place_on_wall(wall_group.call(name), room.boundary, elevation, doors, windows, groups, rng, CLEAR_SMALL if small else CLEAR, entry, _pull(theme, name)):
				break
	if theme.has("fill"):
		var zones: Array[Array] = []
		for zone: Array in theme["fill"]:
			var choices: Array = zone.map(func(name: StringName) -> Array: return [center_group.call(name), Furniture.RUNS.get(name, 1)]).filter(func(choice: Array) -> bool: return not choice[0].is_empty())
			if not choices.is_empty():
				zones.append(choices)
		_fill(zones, room.boundary, elevation, ahead, entry, doors, groups, maxi(theme.get("most", 1000), int(room.area / 30.0)))
	# When a walker cannot use the furnished room, put the groups back one at a time and leave out
	# those in the way. A room too tight for any of them stays empty.
	if grid != null and not _connected(grid, stops, groups):
		var kept: Array[Dictionary] = []
		var share := maxi(1, groups.size() / 8)
		for first in range(0, groups.size(), share):
			var part := groups.slice(first, first + share)
			if share > 1 and _connected(grid, stops, kept + part):
				kept.append_array(part)
				continue
			for group in part:
				kept.append(group)
				if not group.has("keep") and not _connected(grid, stops, kept):
					kept.pop_back()
		groups = kept
	if theme.has("trusses") and not item.building.has_meta(&"cathedral"):
		_hang_trusses(room, elevation, elevation + room_height, pick, item.look.era, groups)
	for group in groups:
		for piece: Dictionary in group["pieces"]:
			if Kit.type_of(piece["asset"]) in Kit.GATED:
				item.doors.append({
					"level": level.index, "kind": &"cell", "asset": piece["asset"], "scale": piece["scale"], "into": -1.0, "slide": -signf(piece["x"]),
					"open": hash("%s%.1f" % [room.room_id, piece["x"]]) % 3 == 0, "frame": piece["transform"],
				})
				piece["asset"] = Kit.door_part(piece["asset"], "_frame")
			if String(piece["id"]).is_empty():
				piece["id"] = StringName("%s_%s_%d" % [room.room_id, piece["asset"], plan.furniture.size()])
			plan.furniture.append(piece)


## Columns every four metres along the walls, where neither a door nor a window is.
static func _place_columns(pieces: Array[Array], boundary: PackedVector2Array, elevation: float, blocked: Array[PackedVector2Array], groups: Array[Dictionary]) -> void:
	for index in boundary.size() if not pieces.is_empty() else 0:
		var a := boundary[index]
		var b := boundary[(index + 1) % boundary.size()]
		var inward := _inward(boundary, a, b)
		var count := floori(a.distance_to(b) / 4.0)
		for number in count:
			var foot := a.lerp(b, (number + 0.5) / count) + inward * WALL_GAP
			var group := _make_group(pieces, Transform3D(Basis(Vector3.UP, atan2(inward.x, inward.y)), Vector3(foot.x, elevation, foot.y)))
			if _fits(group, boundary, blocked, groups, 0.0):
				groups.append(group)


## Trusses across a hall every five metres, where its walls are parallel and near enough to each other.
static func _hang_trusses(room: FoundationInteriorRoom, ground: float, ceiling: float, pick: int, era: StringName, groups: Array[Dictionary]) -> void:
	var corners := room.boundary
	if corners.size() != 4:
		return
	var long := 0 if corners[0].distance_to(corners[1]) > corners[1].distance_to(corners[2]) else 1
	var a := corners[long]
	var along := (corners[long + 1] - a).normalized()
	var across := corners[long + 1].direction_to(corners[(long + 2) % 4])
	var wide := corners[long + 1].distance_to(corners[(long + 2) % 4])
	if absf(along.dot(across)) > 0.01 or not is_equal_approx(wide, a.distance_to(corners[(long + 3) % 4])):
		return
	# The one that fits the width, high enough that nobody knocks their head; else beams.
	var joined := 1
	var truss := _sober(&"roof_truss", pick, era, func(id: StringName) -> bool: return absf(wide / Kit.SIZES[id].x - 1.0) < 0.25 and ceiling - Kit.SIZES[id].y > ground + 2.5)
	if truss.is_empty() or not SOBER.any(func(make: String) -> bool: return String(truss).contains(make)):
		truss = _sober(&"ceiling_beam", pick, era, func(_id: StringName) -> bool: return wide < 16.0)
		if truss.is_empty():
			return
		joined = maxi(1, roundi(wide / 4.0))
	var deep := a.distance_to(corners[long + 1])
	var scale := Vector3((wide - 0.1) / joined / Kit.SIZES[truss].x, 1.0, 1.0)
	var pieces: Array[Dictionary] = []
	for number in floori(deep / 5.0) * joined:
		var at := a + along * deep * (number / joined + 0.5) / floorf(deep / 5.0) + across * (0.05 + (wide - 0.1) * (number % joined + 0.5) / joined)
		pieces.append({"asset": truss, "transform": Transform3D(Basis(Vector3.UP, -across.angle()), Vector3(at.x, ceiling - Kit.SIZES[truss].y, at.y)), "scale": scale, "size": Kit.SIZES[truss] * scale, "id": &""})
	groups.append({"pieces": pieces, "shapes": [], "flat": []})


## A piece that suits a place of work: one of a sober make where there is one, and of the age of the house if it can be.
static func _sober(type: StringName, pick: int, era: StringName, fits: Callable) -> StringName:
	var found: Array = Kit.GROUPS.get(type, []).filter(fits)
	for wanted: Callable in [func(id: StringName) -> bool: return SOBER.any(func(make: String) -> bool: return String(id).contains(make)), func(id: StringName) -> bool: return String(era) in Kit.PIECES[id].get("ages", [String(era)])]:
		var better := found.filter(wanted)
		found = found if better.is_empty() else better
	return &"" if found.is_empty() else found[posmod(pick, found.size())]


## The floor beneath a piece of furniture.
static func outline_of(piece: Dictionary) -> PackedVector2Array:
	return Gen.box_corners_2d((piece["transform"] as Transform3D).translated_local(Kit.middle(piece["asset"]) * piece.get("scale", 1.0)), piece["size"])


## `pieces` come from Furniture.arrange(). What hangs, lies flat or stands on something else is no obstacle.
static func _make_group(pieces: Array[Array], frame: Transform3D) -> Dictionary:
	var group := {"pieces": [], "shapes": [], "flat": []}
	for piece in pieces:
		var size: Vector3 = Kit.SIZES[piece[0]] * piece[5]
		var transform := frame * Transform3D(Basis(Vector3.UP, deg_to_rad(piece[3])), Vector3(piece[1], piece[4], piece[2]))
		group["pieces"].append({"asset": piece[0], "transform": transform, "scale": Vector3.ONE * piece[5], "size": size, "id": &"", "x": piece[1]})
		group["shapes" if piece[6] else "flat"].append(outline_of(group["pieces"][-1]))
	if not group["shapes"].is_empty():
		var box := Rect2(group["shapes"][0][0], Vector2.ZERO)
		for shape: PackedVector2Array in group["shapes"]:
			for point in shape:
				box = box.expand(point)
		group["box"] = box
	return group


static func _place_on_wall(
	pieces: Array[Array], boundary: PackedVector2Array, elevation: float, doors: Array[PackedVector2Array],
	windows: Array[PackedVector2Array], groups: Array[Dictionary], rng: RandomNumberGenerator, clear: float, entry: Vector2, pull: float,
	grid: AStarGrid2D = null, stops: Array[Vector2] = []
) -> bool:
	if pieces.is_empty():
		return false
	var blocked := doors.duplicate()
	for piece in pieces:
		if Kit.SIZES[piece[0]].y * piece[5] + piece[4] > TALL:
			blocked.append_array(windows)
			break
	var width := _extent(pieces).x
	var count := boundary.size()
	var first := rng.randi_range(0, count - 1)
	var chosen: Dictionary = {}
	var nearest := INF
	for step in range(count):
		var a := boundary[(first + step) % count]
		var b := boundary[(first + step + 1) % count]
		var length := a.distance_to(b)
		var inward := _inward(boundary, a, b)
		var basis := Basis(Vector3.UP, atan2(inward.x, inward.y))
		var slots := floori(length / 0.4)
		var offset := rng.randi_range(0, maxi(0, slots - 1))
		# Snug in a corner first, where it leaves the most room.
		var corner := width * 0.5 + WALL_GAP + 0.005
		var spots: Array[float] = [length * 0.5]
		if length > corner * 2.0:
			spots = [corner, length - corner]
		if rng.randf() < 0.5:
			spots.reverse()
		for slot in range(slots):
			spots.append((float((slot + offset) % slots) + 0.5) / float(slots) * length)
		for spot in spots:
			var point := a.lerp(b, spot / length) + inward * WALL_GAP
			var group := _make_group(pieces, Transform3D(basis, Vector3(point.x, elevation, point.y)))
			var hangs: bool = pieces[0][4] > 1.0
			if not hangs:
				group["clear"] = _front_of(group, point, inward, clear, pieces.any(func(piece: Array) -> bool: return Kit.type_of(piece[0]) in SERVED))
			var distance := point.distance_to(entry) * pull
			if distance >= nearest or not _fits(group, boundary, blocked, groups, 0.0):
				continue
			if grid != null and not hangs:
				groups.append(group)
				var passable := _connected(grid, stops, groups)
				groups.pop_back()
				if not passable:
					continue
			if hangs:
				# Pictures hang clear of the furniture, and nobody walks into them.
				group["shapes"] = []
			chosen = group
			nearest = distance
			if pull == 0.0:
				groups.append(group)
				return true
	if chosen.is_empty():
		return false
	groups.append(chosen)
	return true


## The floor someone needs to use a group that stands with its back to a wall. Empty for beds and
## other deep pieces that are reached from the side.
static func _front_of(group: Dictionary, foot: Vector2, inward: Vector2, clear: float, served: bool) -> PackedVector2Array:
	var along := inward.orthogonal()
	var span := Vector2(INF, -INF)
	var depth := 0.0
	for shape: PackedVector2Array in group["shapes"]:
		for point in shape:
			span = Vector2(minf(span.x, (point - foot).dot(along)), maxf(span.y, (point - foot).dot(along)))
			depth = maxf(depth, (point - foot).dot(inward))
	if depth <= 0.0 or (depth > 1.5 and not served):
		return PackedVector2Array()
	var a := foot + along * span.x + inward * depth
	var b := foot + along * span.y + inward * depth
	return PackedVector2Array([a, b, b + inward * clear, a + inward * clear])


## A desk that receives people: across the room from the door, its front towards whoever comes in,
## with room to walk around it.
static func _place_desk(
	pieces: Array[Array], boundary: PackedVector2Array, elevation: float, entry: Vector2, ahead: Vector2, doors: Array[PackedVector2Array],
	groups: Array[Dictionary], grid: AStarGrid2D, stops: Array[Vector2]
) -> bool:
	if pieces.is_empty() or ahead == Vector2.ZERO:
		return false
	var basis := Basis(Vector3.UP, atan2(-ahead.x, -ahead.y))
	for margin: float in [CLEAR, 0.6]:
		for distance: float in [3.4, 3.0, 3.8, 2.6, 4.4, 5.0, 2.2, 5.8]:
			for aside: float in [0.0, 0.7, -0.7, 1.4, -1.4, 2.1, -2.1, 2.8, -2.8]:
				var at := entry + ahead * distance + ahead.orthogonal() * aside
				var group := _make_group(pieces, Transform3D(basis, Vector3(at.x, elevation, at.y)))
				if not _fits(group, boundary, doors, groups, margin):
					continue
				groups.append(group)
				if grid == null or _connected(grid, stops, groups):
					return true
				groups.pop_back()
	return false


## Tills stand by the door, bars at the far end.
static func _pull(theme: Dictionary, name: StringName) -> float:
	return 1.0 if name in theme.get("near", []) else -1.0 if name in theme.get("far", []) else 0.0


## What a room looks at, in the middle of the wall across from the entrance if it fits there, and the
## seats in rows before it, with an aisle between them, along the sides and at the back.
static func _place_focus(
	focus: Dictionary, wall_group: Callable, center_group: Callable, boundary: PackedVector2Array, elevation: float, ahead: Vector2,
	doors: Array[PackedVector2Array], groups: Array[Dictionary]
) -> void:
	var edges: Array[Vector3] = []
	for index in boundary.size():
		var a := boundary[index]
		var b := boundary[(index + 1) % boundary.size()]
		edges.append(Vector3(_inward(boundary, a, b).dot(ahead) - a.distance_to(b) * 0.01, index, 0.0))
	edges.sort()
	var before := groups.duplicate()
	# The first wall that leaves room for a good audience, else the one with the largest.
	var best: Array[Dictionary] = []
	for name: StringName in focus["stage"]:
		var pieces: Array[Array] = wall_group.call(name)
		for edge in edges if not pieces.is_empty() else []:
			var a := boundary[int(edge.y)]
			var b := boundary[(int(edge.y) + 1) % boundary.size()]
			var inward := _inward(boundary, a, b)
			var along := (b - a).normalized()
			for shift in range(0, floori(a.distance_to(b) / 1.2)):
				var foot := (a + b) * 0.5 + along * 0.6 * (ceilf(shift * 0.5) * (1.0 if shift % 2 == 0 else -1.0)) + inward * WALL_GAP
				var stage := _make_group(pieces, Transform3D(Basis(Vector3.UP, atan2(inward.x, inward.y)), Vector3(foot.x, elevation, foot.y)))
				if not _fits(stage, boundary, doors, groups, 0.0):
					continue
				groups.append(stage)
				_place_rows(focus, center_group, boundary, elevation, foot, along, inward, doors, groups)
				if groups.size() > best.size():
					best = groups.duplicate()
				groups.assign(before)
				break
			if best.size() > before.size() + AUDIENCE:
				break
		if best.size() > before.size() + AUDIENCE:
			break
	if not best.is_empty():
		groups.assign(best)


static func _place_rows(
	focus: Dictionary, center_group: Callable, boundary: PackedVector2Array, elevation: float, foot: Vector2, along: Vector2, inward: Vector2,
	doors: Array[PackedVector2Array], groups: Array[Dictionary]
) -> void:
	var depth := 0.0
	for shape: PackedVector2Array in groups[-1]["shapes"]:
		for point in shape:
			depth = maxf(depth, (point - foot).dot(inward))
	var low := INF
	var high := -INF
	var end := 0.0
	for point in boundary:
		low = minf(low, (point - foot).dot(along))
		high = maxf(high, (point - foot).dot(along))
		end = maxf(end, (point - foot).dot(inward))
	var at := func(x: float, z: float, towards: Vector2) -> Transform3D:
		var point := foot + along * x + inward * z
		return Transform3D(Basis(Vector3.UP, atan2(towards.x, towards.y)), Vector3(point.x, elevation, point.y))
	var z: float = depth + focus.get("front", 1.6)
	var row := _extent(center_group.call(focus["rows"][0]))
	for name: StringName in focus.get("lead", []):
		var pieces: Array[Array] = center_group.call(name)
		if pieces.is_empty():
			continue
		var size := _extent(pieces)
		# Rather a place for the public than a table that leaves none.
		if z + size.y + AISLE * 2.0 + row.y > end:
			continue
		var stood := false
		for x: float in ([-size.x * 0.75, size.x * 0.75] if size.x < 2.2 else [0.0]):
			var group := _make_group(pieces, at.call(x, z + size.y * 0.5, inward))
			if _fits(group, boundary, doors, groups, 0.3):
				groups.append(group)
				stood = true
		if stood:
			z += size.y + AISLE
			break
	var rail: Array[Array] = []
	if focus.has("rail"):
		rail = center_group.call(focus["rail"])
	if not rail.is_empty() and z + 0.7 + row.y < end - AISLE:
		# The public sits behind it, with a way through in the middle.
		var size := _extent(rail)
		for number in floori(((high - low) * 0.5 - 0.65) / size.x):
			for side: float in [-1.0, 1.0]:
				var group := _make_group(rail, at.call((low + high) * 0.5 + side * (0.65 + size.x * (number + 0.5)), z, inward))
				if _fits(group, boundary, doors, groups, 0.0):
					groups.append(group)
		z += 0.7
	for name: StringName in focus["rows"]:
		var pieces: Array[Array] = center_group.call(name)
		if pieces.is_empty():
			continue
		var size := _extent(pieces)
		var step: float = size.x + focus.get("gap", Furniture.GAP)
		var room := high - low - 2.0 * AISLE
		var middle := (low + high) * 0.5
		var places: Array[float] = []
		var half := floori((room - 1.3) * 0.5 / step)
		if half > 0:
			for number in half:
				places.append_array([middle - 0.65 - step * (number + 0.5), middle + 0.65 + step * (number + 0.5)])
		else:
			for number in floori(room / step):
				places.append(middle + step * (number - (floori(room / step) - 1) * 0.5))
		# Nothing else stands between them and what they came for.
		var wide := _extent_of(groups[-1], along) * 0.5
		groups.append({"pieces": [], "shapes": [], "flat": [], "clear": PackedVector2Array([foot - along * wide + inward * (depth + 0.02), foot + along * wide + inward * (depth + 0.02), foot + along * wide + inward * (z - 0.02), foot - along * wide + inward * (z - 0.02)])})
		z += size.y * 0.5
		var near := depth * 0.5
		while z + size.y * 0.5 < end - maxf(AISLE, focus.get("back", 0.0)):
			for x in places:
				# Nobody watches from the side.
				if absf(x) > (z - near) * 1.4:
					continue
				var group := _make_group(pieces, at.call(x, z, -inward))
				if _fits(group, boundary, doors, groups, 0.0):
					groups.append(group)
			z += size.y + focus["legroom"]
		return


static func _extent_of(group: Dictionary, along: Vector2) -> float:
	var span := Vector2(INF, -INF)
	for shape: PackedVector2Array in group["shapes"]:
		for point in shape:
			span = Vector2(minf(span.x, point.dot(along)), maxf(span.y, point.dot(along)))
	return span.y - span.x


## Width and depth of a group from Furniture.arrange() on the floor.
static func _extent(pieces: Array[Array]) -> Vector2:
	var low := Vector2(INF, INF)
	var high := -low
	var group := _make_group(pieces, Transform3D.IDENTITY)
	for shape: PackedVector2Array in group["shapes"] + group["flat"]:
		for point in shape:
			low = low.min(point)
			high = high.max(point)
	return high - low


## Repeats groups in straight rows that lead from the entrance into the room, with an aisle all round
## each row. `zones` divide the room from the entrance to the far end; each has choices of
## [pieces, how many stand end to end]. Rows are slid to where most of them fit.
static func _fill(zones: Array[Array], boundary: PackedVector2Array, elevation: float, ahead: Vector2, entry: Vector2, doors: Array[PackedVector2Array], groups: Array[Dictionary], most: int) -> void:
	var along := ahead.orthogonal()
	var low := Vector2(INF, INF)
	var high := -low
	for point in boundary:
		low = low.min(Vector2(point.dot(ahead), point.dot(along)))
		high = high.max(Vector2(point.dot(ahead), point.dot(along)))
	var basis := Basis(Vector3.UP, atan2(-ahead.y, ahead.x))
	var placed := 0
	# In a room much wider than deep the zones lie side by side, the first where the entrance is.
	var wide := high.y - low.y > (high.x - low.x) * 1.4
	if wide and entry.is_finite() and entry.dot(along) > (low.y + high.y) * 0.5:
		zones.reverse()
	for zone in zones.size():
		var from := low
		var to := high
		var axis := 1 if wide else 0
		from[axis] = lerpf(low[axis], high[axis], float(zone) / zones.size())
		to[axis] = lerpf(low[axis], high[axis], (zone + 1.0) / zones.size())
		var runs: Array[Array] = []
		var cell := Vector2.ZERO
		for choice: Array in zones[zone]:
			var lengths: Array[Array] = []
			for count in range(choice[1], 0, -1):
				var pieces: Array[Array] = []
				var step := _extent(choice[0]).x + Furniture.GAP
				for number in count:
					for piece: Array in choice[0]:
						var copy := piece.duplicate()
						copy[1] += step * (number - (count - 1) * 0.5)
						pieces.append(copy)
				lengths.append(pieces)
			runs.append(lengths)
			cell = cell.max(_extent(lengths[0]) + Vector2(AISLE, AISLE))
		var best: Array[Dictionary] = []
		for slide in SLIDES * SLIDES:
			var found: Array[Dictionary] = []
			var x := from.x + cell.x * (0.5 + float(slide % SLIDES) / SLIDES)
			while x < to.x and placed + found.size() < most:
				var y := (from.y + to.y) * 0.5 + cell.y * (float(slide / SLIDES) / SLIDES - floorf((to.y - from.y) * 0.5 / cell.y))
				while y < to.y and placed + found.size() < most:
					var spot := ahead * x + along * y
					var lengths: Array = runs[(placed + found.size()) % runs.size()]
					for pieces: Array[Array] in lengths:
						var group := _make_group(pieces, Transform3D(basis, Vector3(spot.x, elevation, spot.y)))
						if _fits(group, boundary, doors, groups, AISLE):
							found.append(group)
							break
					y += cell.y
				x += cell.x
			if _pieces_in(found) > _pieces_in(best):
				best = found
		groups.append_array(best)
		placed += best.size()


static func _pieces_in(groups: Array[Dictionary]) -> int:
	return groups.reduce(func(count: int, group: Dictionary) -> int: return count + group["shapes"].size(), 0)


static func _fits(group: Dictionary, boundary: PackedVector2Array, blocked: Array[PackedVector2Array], groups: Array[Dictionary], margin: float) -> bool:
	for shape: PackedVector2Array in group["flat"]:
		if not Geometry2D.clip_polygons(shape, boundary).is_empty():
			return false
	var clear: PackedVector2Array = group.get("clear", PackedVector2Array())
	if not clear.is_empty() and not Geometry2D.clip_polygons(clear, boundary).is_empty():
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
			# Too far apart for a margin or the floor in front of either.
			if other.has("box") and group.has("box") and not other["box"].grow(CLEAR + 0.3).intersects(group["box"]):
				continue
			if other.has("clear") and not other["clear"].is_empty() and not Geometry2D.intersect_polygons(shape, other["clear"]).is_empty():
				return false
			for taken: PackedVector2Array in other["shapes"]:
				if not Geometry2D.intersect_polygons(padded, taken).is_empty() or (not clear.is_empty() and not Geometry2D.intersect_polygons(clear, taken).is_empty()):
					return false
	return true


## Walking grid of one empty room: open wherever the middle of a walker fits between the walls.
static func _walk_grid(boundary: PackedVector2Array, radius: float) -> AStarGrid2D:
	var bounds := FoundationBlockRecord._bounds_for_boundary(boundary)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i((bounds.size / WALK_CELL).ceil()) + Vector2i.ONE)
	grid.offset = bounds.position
	grid.cell_size = Vector2.ONE * WALK_CELL
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	grid.fill_solid_region(grid.region)
	var count := 0
	for open in Geometry2D.offset_polygon(boundary, -PARTITION * 0.5 - radius, Geometry2D.JOIN_MITER):
		for cell in _cells_in(grid, open):
			grid.set_point_solid(cell, false)
			count += 1
	grid.set_meta(&"open", count)
	grid.set_meta(&"radius", radius)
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
			for cell in _cells_in(grid, Geometry2D.offset_polygon(shape, grid.get_meta(&"radius"), Geometry2D.JOIN_MITER)[0]):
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
	var connected := origin.x >= 0 and float(seen.size()) >= maxf(float(free) * (OPEN_SHARE if grid.get_meta(&"radius") == WALK_RADIUS else OPEN_SHARE_SMALL), float(grid.get_meta(&"open")) * LEFT_SHARE)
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
