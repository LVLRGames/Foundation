extends RefCounted

## Floor plans that follow a building's purpose. Rooms hang off a hallway that starts at the front
## door; flats get their own rooms; stairs and elevator share one core on every floor.
## Several seeded layouts are tried per building and the one that breaks the fewest rules wins.
##
## Works in a local frame: origin at the front door, +x along the front wall, +y into the building.
## A band layout has a hallway along `s` with rooms on both sides along `t`.

const HOUSE := &"house"
const APARTMENTS := &"apartments"
const FLATS_OVER_SHOP := &"flats_over_shop"
const OFFICE := &"office"
const CLINIC := &"clinic"
const SHOP := &"shop"
const CAFE := &"cafe"
const WAREHOUSE := &"warehouse"
const LABELS := {
	HOUSE: "House", APARTMENTS: "Apartments", FLATS_OVER_SHOP: "Shop and flats", OFFICE: "Offices",
	CLINIC: "Clinic", SHOP: "Shop", CAFE: "Café", WAREHOUSE: "Warehouse",
}

## One large room behind the front door, everything else at the back.
const FRONT_ROOM: Array[StringName] = [SHOP, CAFE, WAREHOUSE]

const INSET := 0.35
const DOOR := 1.3
const WIDE_DOOR := 2.4
## Doorway between rooms that are meant as one space.
const OPENING := 4.0
const LIFT_DOOR := 1.1
## Washrooms and stores need the wall more than the way in.
const SMALL_DOOR := 1.1
const SMALL_DOORS: Array[StringName] = [&"bathroom", &"ensuite", &"wc", &"storage", &"laundry"]
## Width of the hallway: two people pass each other at home, a trolley and a person at work.
const HALLS := {HOUSE: 1.8, APARTMENTS: 2.1, FLATS_OVER_SHOP: 2.0, OFFICE: 2.3, CLINIC: 2.5}
const HALL := 2.0
const PASSAGE := 1.6
## Smallest depth of a row of rooms beside a hallway.
const BAND := 3.2
## A room behind the front door for visitors: [depth, width].
const FOYERS := {APARTMENTS: [4.2, 5.4], FLATS_OVER_SHOP: [6.0, 4.4], OFFICE: [5.4, 7.6], CLINIC: [5.6, 7.6]}
## Offices this deep get an anteroom.
const SUITE := 6.4
## From the middle of a workshop's gate to the wall between it and the shop.
const WORKSHOP := 2.2
## A building of one tall room. Its rooms are those of a shop everywhere else.
const CHURCH := &"church"
## Narrowest part of a room.
const NECK := 1.3
const HATCH := 2.6
const STAIR_WIDTH := 2.5
const STAIR_LANDING := 1.45
const STAIR_RUN := 2.6
const STAIR_LENGTH := 5.2
const LIFT_WIDTH := 2.0
const LIFT_DEPTH := 2.1
const ATTEMPTS := 28
## Good enough to stop looking.
const GOOD := 4.0
## Penalty from which a layout is unusable rather than merely awkward.
const BROKEN := 400.0

## Room length along the hallway: [smallest, preferred].
const LENGTHS := {
	&"living": [3.6, 6.0], &"living_kitchen": [4.0, 7.0], &"kitchen": [2.8, 4.2], &"dining": [3.0, 4.2], &"bedroom": [3.0, 4.2],
	&"small_bedroom": [2.8, 3.6], &"guest_room": [2.8, 3.6], &"study": [2.6, 3.4], &"bathroom": [2.0, 2.4],
	&"wc": [1.9, 2.1], &"laundry": [2.0, 2.4], &"storage": [1.9, 2.3], &"great_room": [6.0, 11.0], &"galley": [3.6, 5.4], &"open_office": [5.0, 9.0],
	&"office": [3.0, 3.8], &"meeting": [3.8, 5.0], &"break_room": [3.2, 4.4], &"waiting": [3.4, 5.5],
	&"exam": [2.8, 3.4], &"lab": [3.8, 5.0], &"shop": [4.0, 9.0], &"cafe": [4.0, 8.0], &"warehouse": [5.0, 12.0], &"stock": [2.6, 4.0],
	&"classroom": [5.6, 8.0], &"lecture_hall": [8.0, 12.0], &"council_chamber": [7.5, 12.0], &"courtroom": [7.5, 12.0], &"squad_room": [5.5, 9.0],
	&"library": [5.0, 8.0], &"canteen": [5.0, 9.0], &"mess": [3.4, 5.5], &"laboratory": [5.0, 7.5], &"med_bay": [5.0, 7.5], &"surgery": [4.4, 5.6],
	&"cells": [3.6, 6.5], &"bunk_room": [3.4, 5.5], &"armoury": [3.0, 4.5], &"engine_hall": [6.0, 16.0], &"great_hall": [8.0, 15.0], &"shrine": [4.4, 7.0],
	&"bank": [6.0, 12.0], &"gym": [6.0, 12.0], &"casino": [6.0, 12.0], &"vault": [3.3, 3.8], &"changing": [2.4, 3.4], &"hearth_hall": [4.4, 7.0], &"cave": [4.0, 7.0], &"solar": [3.8, 6.0], &"parlour": [4.4, 6.5], &"den": [2.6, 3.8],
}
## So many of these are enough for one floor; after that the rooms grow.
const MOST := {&"bedroom": 4, &"small_bedroom": 3, &"den": 3, &"bunk_room": 2, &"stock": 3, &"office": 6}
## Rooms that city_plans.gd asks for, and the ordinary room that each has the walls and doors of.
const BUILT_AS := {
	&"classroom": &"open_office", &"lecture_hall": &"open_office", &"council_chamber": &"open_office", &"courtroom": &"open_office", &"squad_room": &"open_office",
	&"library": &"open_office", &"canteen": &"break_room", &"mess": &"break_room", &"laboratory": &"lab", &"med_bay": &"lab", &"surgery": &"lab", &"cells": &"meeting",
	&"bunk_room": &"guest_room", &"armoury": &"stock", &"great_hall": &"open_office", &"shrine": &"meeting", &"engine_hall": &"warehouse",
	&"bank": &"shop", &"gym": &"shop", &"casino": &"shop", &"cinema": &"warehouse", &"theatre": &"warehouse", &"cinema_foyer": &"shop", &"theatre_foyer": &"shop",
	&"vault": &"storage", &"changing": &"laundry", &"hearth_hall": &"living_kitchen", &"cave": &"living_kitchen", &"solar": &"living", &"parlour": &"living", &"den": &"small_bedroom",
}
## A floor with bedrooms deeper than this is divided into flats.
const LODGING := 8.0
## Rooms that people stay in, so they need an outside wall.
const HABITABLE: Array[StringName] = [
	&"great_room", &"living", &"living_kitchen", &"studio", &"kitchen", &"dining", &"bedroom", &"small_bedroom", &"guest_room", &"study",
	&"open_office", &"office", &"meeting", &"break_room", &"waiting", &"exam", &"lab", &"shop", &"cafe",
]
## Rooms nobody should have to walk through to reach another room.
const PRIVATE: Array[StringName] = [
	&"bedroom", &"small_bedroom", &"guest_room", &"bathroom", &"ensuite", &"wc", &"laundry", &"storage", &"stock",
	&"study", &"office", &"exam", &"lab", &"meeting", &"void", &"stairs", &"elevator",
]
## Rooms worth having more than once along a hallway.
const REPEATS: Array[StringName] = [&"small_bedroom", &"guest_room", &"study", &"office", &"exam", &"lab", &"meeting", &"stock"]
const CIRCULATION: Array[StringName] = [&"hall", &"lobby", &"reception", &"corridor", &"passage", &"stairs", &"elevator"]
## Neighbours that open onto each other in addition to the hallway.
## Private rooms that may have a store room or bathroom of their own.
const STORAGE_HOSTS: Array[StringName] = [&"bedroom", &"small_bedroom", &"guest_room", &"study", &"office", &"exam", &"lab", &"meeting", &"stock"]
const OPEN_PAIRS := [[&"hall", &"great_room"], [&"living", &"dining"], [&"dining", &"kitchen"], [&"living", &"kitchen"], [&"shop", &"stock"], [&"waiting", &"reception"]]


class Cell:
	extends RefCounted
	var type: StringName
	## What it is for, when city_plans.gd says so.
	var use := &""
	var rect: Rect2
	var shape := PackedVector2Array()
	## Cells this one should get its door from, best first.
	var links: Array[int] = []
	## Number of the flat it belongs to, 0 for none.
	var unit := 0
	## Made from ground that no room wanted; it may go back to that.
	var spare := false
	## Only this part of the outline may hold the door (stair landing).
	var door_rect := Rect2()


class Level:
	extends RefCounted
	var cells: Array[Cell] = []
	## Each: {"a": int, "b": int, "start": Vector2, "end": Vector2}
	var doors: Array[Dictionary] = []
	var root := 0
	## Serving windows between a kitchen and the room it serves, as [start, end].
	var hatches: Array[PackedVector2Array] = []
	## How many room programmes have been handed out.
	var programs := 0
	## Rooms of city_plans.gd that still need a place, and those that fill the rest of the floor.
	var todo: Array[StringName] = []
	var again: Array[StringName] = []
	var main := &""
	var penalty := 0.0


class Layout:
	extends RefCounted
	var kind: StringName
	var ground: Level
	var upper: Level
	## {"corner", "run", "side", "width"} in local space: walk `run` from the corner to climb.
	var stairs: Dictionary = {}
	## {"center", "out", "half"}: `out` points through the door.
	var lift: Dictionary = {}
	var frame: Transform2D
	var penalty := INF


class Draft:
	extends RefCounted
	var kind: StringName
	## One of city_plans.gd, or empty.
	var plan: Dictionary = {}
	var usable: PackedVector2Array
	var bounds: Rect2
	var turned := false
	## A small house: living room and kitchen share one room.
	var compact := false
	## Living, eating and cooking in one large room, as in newer houses.
	var open := false
	## Depth of the visitors' room at the front of a hallway that runs straight in, and its span along t.
	var foyer := 0.0
	var foyer_span := Vector2.ZERO
	var rng: RandomNumberGenerator
	var floors := 1
	var s0 := 0.0
	var s1 := 0.0
	var t0 := 0.0
	var t1 := 0.0
	var hall0 := 0.0
	var hall1 := 0.0
	var lobby := Vector2.ZERO
	## Core interval along s, its side of the hallway (-1 or 1) and how the stairs lie.
	var core := Vector2.ZERO
	var core_side := 1
	var core_deep := true
	var core_flip := false
	## Whether this age has lifts, and whether this building has one.
	var lifts := true
	var has_lift := false
	## Where the gate of a workshop is, as far along as from the front door. 0 without one.
	var gate := 0.0
	var stairs: Dictionary = {}
	var lift: Dictionary = {}
	## In a narrow building, whether the stairs lie at the far end; the same on every floor.
	var stairs_last := true


## What stands here. Decided once from the building's size and what the district allows.
static func kind_for(building: FoundationBuildingRecord, use: StringName, allows_shops: bool, roll: float) -> StringName:
	var narrow := building.footprint_area < 75.0
	var table: Array
	if use in [FoundationDistrictRecord.USE_INDUSTRIAL, FoundationDistrictRecord.USE_CIVIC, FoundationDistrictRecord.USE_INSTITUTIONAL]:
		table = [[OFFICE, 0.5], [CLINIC, 0.5]]
	elif use in [FoundationDistrictRecord.USE_COMMERCIAL, FoundationDistrictRecord.USE_MIXED]:
		table = [[OFFICE, 0.4], [SHOP, 0.35], [CAFE, 0.25]] if building.floor_count < 3 else [[OFFICE, 0.5], [FLATS_OVER_SHOP, 0.5]]
	elif narrow or not allows_shops:
		table = [[HOUSE, 1.0]] if narrow or building.floor_count < 3 else [[APARTMENTS, 1.0]]
	elif building.floor_count >= 3:
		table = [[APARTMENTS, 0.5], [FLATS_OVER_SHOP, 0.25], [OFFICE, 0.25]]
	elif building.floor_count == 2:
		table = [[HOUSE, 0.6], [OFFICE, 0.15], [CLINIC, 0.15], [FLATS_OVER_SHOP, 0.1]]
	else:
		table = [[HOUSE, 0.45], [SHOP, 0.25], [CAFE, 0.18], [CLINIC, 0.12]]
	for entry: Array in table:
		roll -= entry[1]
		if roll <= 0.0:
			return entry[0]
	return table[0][0]


## `obstacles` are world outlines that walls, doors and stairs must miss; `windows` are world centres. `gate` is the
## middle of the gate of a workshop beside the shop.
static func generate(
	footprint: PackedVector2Array, door_start: Vector2, door_end: Vector2, floor_count: int, kind: StringName, seed: int,
	obstacles: Array[PackedVector2Array], windows: PackedVector2Array, open := false, lifts := true, gate := Vector2.INF, plan := {}
) -> Layout:
	var along := (door_end - door_start).normalized()
	var middle := (door_start + door_end) * 0.5
	var inward := along.orthogonal()
	if not Geometry2D.is_point_in_polygon(middle + inward * 0.1, footprint):
		inward = -inward
	var frame := Transform2D(along, inward, middle)
	var to_local := frame.affine_inverse()
	var usable := PackedVector2Array()
	for piece in Geometry2D.offset_polygon(footprint, -INSET, Geometry2D.JOIN_MITER):
		if usable.is_empty() or _area(piece) > _area(usable):
			usable = piece
	if usable.size() < 3:
		return null
	usable = to_local * usable
	var local_windows := to_local * windows
	var local_obstacles: Array[PackedVector2Array] = []
	for obstacle in obstacles:
		local_obstacles.append(to_local * obstacle)
	if kind == CHURCH:
		var hall := _open_plan(usable, SHOP)
		hall.penalty = 0.0
		hall.frame = frame
		return hall
	var best: Layout
	# When no plan with stairs fits, try again with the ground floor alone.
	for floors: int in ([floor_count, 1] if floor_count > 1 else [1]):
		best = null
		for attempt in range(ATTEMPTS):
			var rng := RandomNumberGenerator.new()
			rng.seed = FoundationSeed.derive(seed, StringName("city_layout:%d" % attempt))
			var layout := _attempt(usable, floors, kind, rng, attempt, local_obstacles, local_windows, open, lifts, (to_local * gate).x if gate.is_finite() else 0.0, plan)
			if layout != null and (best == null or layout.penalty < best.penalty - 0.001):
				best = layout
				if best.penalty < GOOD:
					break
		if best != null and best.penalty < BROKEN:
			break
	if best == null or best.penalty >= BROKEN:
		best = _open_plan(usable, kind)
		if not plan.get("ground", []).is_empty():
			_furnish_as(best.ground.cells[0], plan["ground"][0])
	var levels: Array[Level] = [best.ground]
	if best.upper != null:
		levels.append(best.upper)
	for level in levels:
		_make_beds(level, kind, best.upper == null, plan)
	# The fire burns upstairs where there was only room for stores below.
	if kind == HOUSE and plan.has("only") and best.upper != null and not levels.any(func(level: Level) -> bool: return level.cells.any(func(cell: Cell) -> bool: return cell.type in [&"living_kitchen", &"studio"])):
		for cell in best.upper.cells:
			if cell.type == &"living":
				_furnish_as(cell, plan["ground"][0])
				break
	best.frame = frame
	return best


## A home too small for a bedroom is a studio: one room to cook, live and sleep in.
static func _make_beds(level: Level, kind: StringName, alone: bool, plan: Dictionary) -> void:
	if plan.has("only") or not (alone and kind == HOUSE or kind == APARTMENTS):
		return
	for cell in level.cells:
		if cell.type == &"living_kitchen" and not level.cells.any(func(other: Cell) -> bool: return other.unit == cell.unit and other.type in [&"bedroom", &"small_bedroom"]):
			cell.type = &"studio"


## Last resort for a footprint no layout fits: one room.
static func _open_plan(usable: PackedVector2Array, kind: StringName) -> Layout:
	var level := Level.new()
	var cell := Cell.new()
	cell.type = {SHOP: &"shop", CAFE: &"cafe", WAREHOUSE: &"warehouse", FLATS_OVER_SHOP: &"shop", OFFICE: &"open_office", CLINIC: &"waiting"}.get(kind, &"studio")
	cell.shape = usable
	level.cells.append(cell)
	var layout := Layout.new()
	layout.kind = kind
	layout.ground = level
	layout.penalty = BROKEN
	return layout


static func _attempt(
	usable: PackedVector2Array, floors: int, kind: StringName, rng: RandomNumberGenerator, attempt: int,
	obstacles: Array[PackedVector2Array], windows: PackedVector2Array, open: bool, lifts: bool, gate: float, plan: Dictionary
) -> Layout:
	var draft := Draft.new()
	draft.kind = kind
	# Where nothing else fits, an old house may have a hallway after all.
	draft.plan = plan.merged({"hall": true}, true) if plan.has("hall") and attempt * 3 > ATTEMPTS * 2 else plan
	draft.usable = usable
	draft.bounds = FoundationBlockRecord._bounds_for_boundary(usable)
	draft.rng = rng
	draft.floors = floors
	draft.compact = kind == HOUSE and floors == 1 and plan.is_empty() and rng.randf() < 0.35
	draft.lifts = lifts
	draft.gate = gate
	draft.open = open and kind == HOUSE and plan.is_empty() and not draft.compact and attempt % 3 != 2 and _area(usable) > 90.0
	var size := draft.bounds.size
	var layout := Layout.new()
	layout.kind = kind
	var row := is_zero_approx(gate) and (minf(size.x, size.y) < 6.0 or (attempt % 4 >= 2 and minf(size.x, size.y) < 8.6))
	if row:
		draft.turned = size.y > size.x
	else:
		# A shop fills the front, so its hallway has to run across the building.
		draft.turned = attempt % 2 == 1 and not kind in FRONT_ROOM and draft.plan.get("hall", true)
	draft.s0 = draft.bounds.position.y if draft.turned else draft.bounds.position.x
	draft.s1 = draft.bounds.end.y if draft.turned else draft.bounds.end.x
	draft.t0 = draft.bounds.position.x if draft.turned else draft.bounds.position.y
	draft.t1 = draft.bounds.end.x if draft.turned else draft.bounds.end.y
	if not row and not _set_out_bands(draft):
		return null
	layout.ground = _row_level(draft, true) if row else _band_level(draft, true)
	if layout.ground == null:
		return null
	_finish_level(layout.ground, draft, obstacles, windows)
	# The front door has to open into the first room, not onto the end of a wall.
	for point: Vector2 in [Vector2(-0.72, 0.45), Vector2(0.72, 0.45), Vector2(0.0, 1.3)]:
		if not Geometry2D.is_point_in_polygon(point, layout.ground.cells[layout.ground.root].shape):
			layout.ground.penalty += BROKEN
	layout.penalty = layout.ground.penalty
	if floors > 1:
		if draft.stairs.is_empty():
			layout.penalty += 60.0
		else:
			layout.upper = _row_level(draft, false) if row else _band_level(draft, false)
			_finish_level(layout.upper, draft, [] as Array[PackedVector2Array], windows)
			layout.penalty += layout.upper.penalty
	layout.stairs = draft.stairs
	layout.lift = draft.lift
	return layout


# --- Wide buildings: a hallway with a band of rooms on each side.

static func _set_out_bands(draft: Draft) -> bool:
	var rng := draft.rng
	var depth := draft.t1 - draft.t0
	var hall: float = HALLS.get(draft.kind, HALL)
	if draft.turned:
		# The hallway runs straight in from the front door.
		draft.hall0 = -hall * 0.5
		draft.hall1 = hall * 0.5
		for side in 2:
			var width := (draft.hall0 - draft.t0) if side == 0 else (draft.t1 - draft.hall1)
			if width < 2.8:
				if width > 1.4:
					return false
				if side == 0:
					draft.hall0 = draft.t0
				else:
					draft.hall1 = draft.t1
		if FOYERS.has(draft.kind):
			var want: Array = FOYERS[draft.kind]
			draft.foyer = minf(want[0] * rng.randf_range(0.9, 1.1), (draft.s1 - draft.s0) * 0.42)
			if draft.foyer < 3.2:
				draft.foyer = 0.0
			# What is left beside it has to be a proper room too.
			draft.foyer_span = Vector2(-want[1] * 0.5, want[1] * 0.5)
			if draft.foyer_span.x - draft.t0 < 3.0:
				draft.foyer_span.x = draft.t0
			if draft.t1 - draft.foyer_span.y < 3.0:
				draft.foyer_span.y = draft.t1
	else:
		if (draft.kind in FRONT_ROOM or draft.open) and draft.floors == 1 or not draft.plan.get("hall", true):
			# Nobody needs a hallway behind a shop, a diner or an open living space: the back rooms open straight onto it.
			hall = 0.0
		if depth < BAND * 2.0 + hall:
			return false
		var share := rng.randf_range(0.55, 0.62 if draft.kind == CAFE else 0.75) if draft.kind in FRONT_ROOM else rng.randf_range(0.38, 0.6)
		var front := clampf((depth - hall) * share, BAND, depth - hall - BAND)
		if draft.plan.has("foyer"):
			front = clampf(depth * rng.randf_range(0.3, 0.4), 5.0, 7.5)
		elif draft.kind in FRONT_ROOM or not draft.plan.get("hall", true):
			# Back rooms do not grow with the size of the shop.
			front = maxf(front, depth - hall - 7.0)
		draft.hall0 = draft.t0 + front
		draft.hall1 = draft.hall0 + hall
		if not draft.kind in FRONT_ROOM and hall > 0.0:
			# Nearly square, so that it is a room and not another hallway.
			var width := clampf(front * rng.randf_range(0.8, 1.1), 5.0, FOYERS[draft.kind][1] + 1.4) if FOYERS.has(draft.kind) else 3.2
			if draft.kind == HOUSE and maxf(-draft.s0, draft.s1) - width * 0.5 < LENGTHS[&"living_kitchen"][0]:
				# In a narrow house the living room needs the space more.
				width = 2.3
			draft.lobby = Vector2(-width * 0.5, width * 0.5)
			# No sliver rooms beside the entrance.
			if draft.lobby.x - draft.s0 < 2.2:
				draft.lobby.x = draft.s0
			if draft.s1 - draft.lobby.y < 2.2:
				draft.lobby.y = draft.s1
	if draft.floors > 1:
		draft.has_lift = draft.lifts and draft.floors >= 3 and _area(draft.usable) > 80.0
		var first := 1 if rng.randf() < 0.7 else -1
		for side: int in [first, -first]:
			if not draft.turned and side < 0:
				continue
			var band := (draft.t1 - draft.hall1) if side > 0 else (draft.hall0 - draft.t0)
			if band < STAIR_WIDTH:
				continue
			draft.core_side = side
			draft.core_deep = band >= STAIR_LENGTH
			var length := (STAIR_WIDTH if draft.core_deep else STAIR_LENGTH) + (LIFT_WIDTH if draft.has_lift else 0.0)
			var low := draft.s0 + (maxf(3.0, draft.foyer) if draft.turned else 0.0)
			if draft.s1 - low < length:
				continue
			# Against an end wall or in the middle, never leaving a sliver beside it.
			var at := low + (draft.s1 - low - length) * ([0.0, 0.5, 1.0][rng.randi_range(0, 2)] as float)
			if at - draft.s0 < 2.2:
				at = draft.s0 if not draft.turned else low
			if draft.s1 - at - length < 2.2:
				at = draft.s1 - length
			draft.core = Vector2(at, at + length)
			draft.core_flip = rng.randf() < 0.5
			break
	return true


static func _band_level(draft: Draft, ground: bool) -> Level:
	if draft.plan.has("foyer"):
		return _foyer_level(draft)
	if draft.hall1 - draft.hall0 < 0.1:
		return _shop_level(draft, ground)
	var level := _level(draft, ground)
	var hall_type := &"corridor"
	var foyer := draft.foyer if ground else 0.0
	if ground and draft.turned and foyer == 0.0:
		hall_type = &"hall" if draft.kind == HOUSE else &"lobby"
	var s0 := draft.s0 + foyer
	var hall := _cell(level, draft, hall_type, s0, draft.s1, draft.hall0, draft.hall1)
	level.root = hall
	if foyer > 0.0:
		var type := &"reception" if draft.kind in [OFFICE, CLINIC] else &"lobby"
		level.root = _cell(level, draft, type, draft.s0, s0, draft.foyer_span.x, draft.foyer_span.y)
		level.cells[hall].links.append(level.root)
		# These rooms have the windows to the street, so no stores go here.
		var beside: Array = {OFFICE: [&"meeting", &"waiting"], CLINIC: [&"waiting", &"office"], SHOP: [SHOP, SHOP], CAFE: [CAFE, CAFE], FLATS_OVER_SHOP: [SHOP, SHOP], APARTMENTS: [&"office", &"break_room"]}.get(draft.kind, [&"office", &"storage"])
		if draft.plan.has("front"):
			beside = draft.plan["front"].duplicate()
		for side in 2:
			var t := Vector2(draft.t0, draft.foyer_span.x) if side == 0 else Vector2(draft.foyer_span.y, draft.t1)
			if t.y - t.x > 0.1:
				var kind: StringName = beside.pop_front()
				_cell(level, draft, kind if t.y - t.x > 2.6 else &"storage", draft.s0, s0, t.x, t.y, [level.root])
				level.todo.erase(kind)
	var has_lobby := ground and draft.lobby != Vector2.ZERO
	if has_lobby:
		var type: StringName = {HOUSE: &"hall", OFFICE: &"reception", CLINIC: &"reception"}.get(draft.kind, &"lobby")
		level.root = _cell(level, draft, type, draft.lobby.x, draft.lobby.y, draft.t0, draft.hall0, [hall])
		level.cells[hall].links.append(level.root)
	var segments: Array[Dictionary] = []
	for side: int in [-1, 1]:
		var near := draft.hall0 if side < 0 else draft.hall1
		var far := draft.t0 if side < 0 else draft.t1
		if absf(far - near) < 1.0:
			continue
		var cuts: Array[Vector2] = []
		if side < 0 and has_lobby:
			cuts.append(draft.lobby)
		if draft.core != Vector2.ZERO and side == draft.core_side:
			cuts.append(draft.core)
		var cursor := s0
		for cut in cuts:
			segments.append({"a": cursor, "b": cut.x, "near": near, "far": far, "side": side})
			cursor = cut.y
		segments.append({"a": cursor, "b": draft.s1, "near": near, "far": far, "side": side})
	for segment in segments:
		_trim(level, draft, segment)
	segments = segments.filter(func(segment: Dictionary) -> bool: return segment["b"] - segment["a"] > 0.3)
	# Longest first, so the main rooms get the best place.
	segments.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if not draft.turned and x["side"] != y["side"]:
			return x["side"] < y["side"]
		return x["b"] - x["a"] > y["b"] - y["a"] + 0.01)
	if draft.core != Vector2.ZERO:
		_add_core(level, draft, hall)
	for segment in segments:
		_fill_segment(level, draft, segment, ground, hall)
	if ground and not draft.turned and draft.kind in FRONT_ROOM:
		# Customers walk straight in; the hallway behind the shop is for staff.
		for index in range(level.cells.size()):
			if level.cells[index].type == draft.kind:
				level.root = index
				level.cells[hall].links.append(index)
				break
	return level


## One storey with one large room in front, a shop or an open living space, and the other rooms straight behind it.
static func _shop_level(draft: Draft, ground: bool) -> Level:
	var level := _level(draft, ground)
	var side := signf(draft.gate)
	var end := draft.s1 if side > 0.0 else draft.s0
	var split := draft.gate - side * WORKSHOP
	if side > 0.0:
		draft.s1 = split
	elif side < 0.0:
		draft.s0 = split
	var main: StringName = level.todo.pop_front() if not level.todo.is_empty() else &"great_room" if draft.open else draft.kind
	level.root = _cell(level, draft, main, draft.s0, draft.s1, draft.t0, draft.hall0)
	level.programs = 1
	if side != 0.0:
		# A car needs the whole depth of the building.
		_cell(level, draft, &"workshop", minf(split, end), maxf(split, end), draft.t0, draft.t1, [level.root])
	var cuts: Array[float] = [draft.s0, draft.s1]
	if draft.core != Vector2.ZERO:
		cuts = [draft.s0, draft.core.x, draft.core.y, draft.s1]
		_add_core(level, draft, level.root)
	for index in range(0, cuts.size(), 2):
		var back := {"a": cuts[index], "b": cuts[index + 1], "near": draft.hall0, "far": draft.t1, "side": 1}
		_trim(level, draft, back)
		if back["b"] - back["a"] > 0.3:
			_fill_segment(level, draft, back, ground, level.root)
	return level


## A house of plays or films: tickets and refreshments behind the front door, and behind those the hall, across the
## whole building. Other rooms lie left and right of the foyer, so that nobody has to cross the hall.
static func _foyer_level(draft: Draft) -> Level:
	var level := _level(draft, true)
	var hall: StringName = level.todo.pop_front()
	var span := Vector2(draft.s0, draft.s1)
	# The foyer needs room for two counters and a queue, and some on either side of the door.
	var spare := span.y - span.x - 7.6
	for side in 2:
		var free := minf(absf(span[side]) - 2.2, spare)
		if free >= 2.6:
			span[side] -= signf(span[side]) * minf(free, 3.6)
			spare -= minf(free, 3.6)
	level.root = _cell(level, draft, draft.plan["foyer"], span.x, span.y, draft.t0, draft.hall0)
	_cell(level, draft, hall, draft.s0, draft.s1, draft.hall0, draft.t1, [level.root])
	for side: Vector2 in [Vector2(draft.s0, span.x), Vector2(span.y, draft.s1)]:
		if side.y - side.x > 0.1:
			_cell(level, draft, level.todo.pop_front(), side.x, side.y, draft.t0, draft.hall0, [level.root])
	level.todo.clear()
	return level


## An empty floor and what city_plans.gd wants on it.
static func _level(draft: Draft, ground: bool) -> Level:
	var level := Level.new()
	var list := "ground" if ground else "upper"
	if ground and draft.floors == 1 and draft.plan.has("only"):
		list = "only"
	# With shops on both sides of the entrance there is no need for another one behind it.
	level.programs = int(ground and draft.kind == FLATS_OVER_SHOP and draft.foyer > 0.0)
	level.todo.assign(draft.plan.get(list, []))
	if not level.todo.is_empty():
		level.main = level.todo[0]
	if draft.plan.has("again"):
		level.again.assign(draft.plan["again"][0 if ground else 1])
	return level


## Cuts off the ends of a stretch where the building is missing or too shallow for a room.
static func _trim(level: Level, draft: Draft, segment: Dictionary) -> void:
	var near: float = segment["near"]
	var far: float = segment["far"]
	var has_depth := func(s: float) -> bool:
		var inside := 0
		for step in range(1, 11):
			inside += int(Geometry2D.is_point_in_polygon(_point(draft, s, lerpf(near, far, float(step) / 10.0 - 0.05)), draft.usable))
		return inside >= 5 and Geometry2D.is_point_in_polygon(_point(draft, s, near + signf(far - near) * 0.2), draft.usable)
	var a: float = segment["a"]
	var b: float = segment["b"]
	while a < b and not has_depth.call(a + 0.1):
		a += 0.2
	while b > a and not has_depth.call(b - 0.1):
		b -= 0.2
	if a - segment["a"] > 0.1:
		_cell(level, draft, &"void", segment["a"], minf(a, segment["b"]), near, far)
	if segment["b"] - b > 0.1 and b > a:
		_cell(level, draft, &"void", b, segment["b"], near, far)
	segment["a"] = a
	segment["b"] = b


static func _add_core(level: Level, draft: Draft, hall: int) -> void:
	var side := draft.core_side
	var near := draft.hall1 if side > 0 else draft.hall0
	var far := draft.t1 if side > 0 else draft.t0
	var stair_s := STAIR_WIDTH if draft.core_deep else STAIR_LENGTH
	var stair_t := STAIR_LENGTH if draft.core_deep else STAIR_WIDTH
	# The elevator sits on one side of the stairs; with stairs along the hall it is beside the landing.
	var stair_first := draft.core_flip
	var a := draft.core.x if stair_first or not draft.has_lift else draft.core.x + LIFT_WIDTH
	var b := a + stair_s
	var stairs := _cell(level, draft, &"stairs", a, b, near, near + side * stair_t, [hall])
	var run := _direction(draft, 0.0, side) if draft.core_deep else _direction(draft, -1.0 if stair_first and draft.has_lift else 1.0, 0.0)
	var across := _direction(draft, 1.0, 0.0) if draft.core_deep else _direction(draft, 0.0, side)
	var corner := _point(draft, a, near)
	if not draft.core_deep and stair_first and draft.has_lift:
		corner = _point(draft, b, near)
	draft.stairs = {"corner": corner, "run": run, "side": across, "width": STAIR_WIDTH}
	var landing_end := corner + run * STAIR_LANDING + across * STAIR_WIDTH
	level.cells[stairs].door_rect = Rect2(corner, Vector2.ZERO).expand(landing_end)
	if draft.has_lift:
		var l0 := b if stair_first else draft.core.x
		_cell(level, draft, &"elevator", l0, l0 + LIFT_WIDTH, near, near + side * LIFT_DEPTH, [hall])
		draft.lift = {
			"center": _point(draft, l0 + LIFT_WIDTH * 0.5, near + side * LIFT_DEPTH * 0.5), "out": _direction(draft, 0.0, -side),
			"half": Vector2(LIFT_WIDTH, LIFT_DEPTH) * 0.5,
		}
		if absf(stair_t - LIFT_DEPTH) > 0.3:
			_cell(level, draft, &"storage" if stair_t - LIFT_DEPTH > 1.5 else &"void", l0, l0 + LIFT_WIDTH, near + side * LIFT_DEPTH, near + side * stair_t)
	if absf(far - near) - stair_t > 0.05:
		_cell(level, draft, &"void" if absf(far - near) - stair_t < 1.5 else &"storage", draft.core.x, draft.core.y, near + side * stair_t, far)


static func _fill_segment(level: Level, draft: Draft, segment: Dictionary, ground: bool, hall: int) -> void:
	var a: float = segment["a"]
	var b: float = segment["b"]
	var near: float = segment["near"]
	var far: float = segment["far"]
	var depth := absf(far - near)
	var links: Array[int] = [hall]
	if level.root != hall:
		links.append(level.root)
	var flats := draft.kind == APARTMENTS or (draft.kind == FLATS_OVER_SHOP and not ground)
	# Lodgers get rooms of their own behind a long wall instead of a bed at the end of a tunnel.
	var reach := Vector2(a, b)
	if not draft.plan.is_empty() and draft.hall1 - draft.hall0 > 0.1:
		# The hallway may end before the building does; then the outer room gets the rest.
		while reach.x < b and not Geometry2D.is_point_in_polygon(_point(draft, reach.x + 0.1, near - signf(far - near) * 0.4), draft.usable):
			reach.x += 0.2
		while reach.y > reach.x and not Geometry2D.is_point_in_polygon(_point(draft, reach.y - 0.1, near - signf(far - near) * 0.4), draft.usable):
			reach.y -= 0.2
	flats = flats or depth > LODGING and reach == Vector2(a, b) and not level.again.is_empty() and level.again[0] in [&"guest_room", &"small_bedroom"]
	if flats and b - a >= 3.6 and depth >= 2.6 and (b - a) * depth >= 24.0:
		_add_flats(level, draft, a, b, near, far, links)
		return
	var types: Array[StringName] = []
	if draft.plan.has("ground" if ground else "upper"):
		types = _hand_out(level, reach.y - reach.x)
		if types.is_empty():
			_cell(level, draft, &"storage" if b - a >= 1.4 else &"void", a, b, near, far, links)
			return
		if draft.lobby != Vector2.ZERO and absf(b - draft.lobby.x) < 0.1:
			# The first one lies beside the entrance.
			types.reverse()
	else:
		var wanted := _program(draft, level.programs, ground, segment["side"])
		if wanted[0] == &"great_room" and (b - a < LENGTHS[&"great_room"][0] or depth < 4.4):
			wanted[0] = &"living_kitchen"
		# A stretch too short for its main room leaves that room to the next stretch.
		if b - a < LENGTHS[wanted[0]][0]:
			_cell(level, draft, &"storage" if b - a >= 1.4 else &"void", a, b, near, far, links)
			return
		level.programs += 1
		var smallest := 0.0
		while true:
			# More of the same only up to a point; after that the rooms grow instead.
			var repeats: Array[StringName] = wanted.filter(func(each: StringName) -> bool: return each in REPEATS and types.count(each) + level.cells.filter(func(cell: Cell) -> bool: return cell.type == each).size() < (2 if draft.kind == HOUSE else 4))
			if types.size() >= wanted.size() and (repeats.is_empty() or (ground and draft.kind in FRONT_ROOM)):
				break
			var type: StringName = wanted[types.size()] if types.size() < wanted.size() else repeats[types.size() % repeats.size()]
			var need: float = LENGTHS[type][0]
			# A bathroom can do with less.
			if smallest + need - (0.5 if type == &"bathroom" else 0.0) > b - a:
				break
			types.append(type)
			smallest += need
			var preferred := 0.0
			for each in types:
				preferred += LENGTHS[each][1]
			if preferred >= (b - a) * 0.92 and not (&"bathroom" in wanted and not &"bathroom" in types):
				break
	var ideal := 0.0
	for type in types:
		ideal += LENGTHS[type][1] if LENGTHS.has(type) else 1.0
	if draft.kind in FRONT_ROOM and draft.rng.randf() < 0.5:
		types.reverse()
	var cursor := reach.x
	for index in types.size():
		var type := types[index]
		var end: float = cursor + (reach.y - reach.x) * (LENGTHS[type][1] if LENGTHS.has(type) else 1.0) / ideal
		if index == 0:
			cursor = a
		if index == types.size() - 1:
			end = b
		# Deep bathrooms become two: one on the hallway, one for the bedroom next door.
		if type in [&"bathroom", &"wc", &"laundry", &"storage", &"vault", &"changing"] and depth > 4.6:
			var split := near + (far - near) * clampf(2.7 / depth, 0.4, 0.6)
			_cell(level, draft, type, cursor, end, near, split, links)
			_cell(level, draft, &"ensuite" if type == &"bathroom" else &"storage", cursor, end, split, far)
		elif type == &"bedroom" and not &"bathroom" in types and draft.kind == HOUSE and draft.plan.is_empty() and depth > 6.4:
			# A bathroom beside it did not fit, so it lies behind.
			_cell(level, draft, type, cursor, end, near, far - signf(far - near) * 2.3, links)
			_cell(level, draft, &"ensuite", cursor, end, far - signf(far - near) * 2.3, far)
		elif depth >= SUITE and draft.plan.is_empty() and draft.kind in [OFFICE, CLINIC] and level.cells.filter(func(cell: Cell) -> bool: return cell.type == &"anteroom").size() < 2 and (type == &"office" or (type == &"exam" and draft.rng.randf() < 0.5)):
			# A secretary or nurse sits in front, the office or surgery lies behind at the windows.
			var split := near + (far - near) * clampf(3.0 / depth, 0.38, 0.47)
			var front := _cell(level, draft, &"anteroom", cursor, end, near, split, links)
			_cell(level, draft, type, cursor, end, split, far, [front])
		else:
			_cell(level, draft, type, cursor, end, near, far, links)
		cursor = end


## The next rooms of the list that fit on `length` metres, and more of the same while there is space.
static func _hand_out(level: Level, length: float) -> Array[StringName]:
	var types: Array[StringName] = []
	var least := 0.0
	var good := 0.0
	for room: StringName in level.todo.duplicate():
		if good < length * 0.9 and least + LENGTHS[room][0] <= length:
			types.append(room)
			level.todo.erase(room)
			least += LENGTHS[room][0]
			good += LENGTHS[room][1]
	while good < length * 0.9 and not level.again.is_empty():
		var room: StringName = level.again[types.size() % level.again.size()]
		var built: StringName = BUILT_AS.get(room, room)
		if least + LENGTHS[room][0] > length or types.count(room) + level.cells.filter(func(cell: Cell) -> bool: return cell.type == built).size() >= MOST.get(room, 12):
			break
		types.append(room)
		least += LENGTHS[room][0]
		good += LENGTHS[room][1]
	return types


## Room types along one stretch of hallway, best first; everything after the first repeats.
static func _program(draft: Draft, index: int, ground: bool, side: int) -> Array[StringName]:
	var rows: Array
	match draft.kind:
		HOUSE:
			if not ground:
				rows = [[&"bedroom", &"bathroom", &"small_bedroom"], [&"small_bedroom", &"study", &"bathroom"], [&"guest_room", &"bathroom"], [&"study"]]
			elif draft.floors == 1 and draft.turned and (draft.hall0 <= draft.t0 or draft.hall1 >= draft.t1):
				# The front door is near a corner: rooms on one side of the hallway only.
				rows = [[&"great_room" if draft.open else &"living_kitchen", &"bathroom", &"bedroom", &"small_bedroom", &"study"], [&"study"]]
			elif draft.open and draft.floors > 1:
				rows = [[&"great_room"], [&"study", &"wc", &"laundry", &"guest_room"], [&"study", &"wc"], [&"study"]]
			elif draft.open:
				rows = [[&"great_room"], [&"bedroom", &"bathroom", &"small_bedroom", &"guest_room"], [&"small_bedroom", &"study"], [&"study"]]
			elif draft.floors > 1:
				rows = [[&"living", &"dining"], [&"kitchen", &"laundry"], [&"dining", &"wc", &"study", &"guest_room"], [&"study", &"wc"]]
			elif draft.compact:
				rows = [[&"living_kitchen"], [&"bedroom", &"bathroom", &"small_bedroom"], [&"small_bedroom", &"study"], [&"study"]]
			elif not draft.turned and side > 0 and index == 1:
				# The entrance takes one side of the front, so the back holds everything else.
				rows = [[], [&"kitchen", &"bedroom", &"bathroom", &"small_bedroom", &"guest_room"]]
			elif draft.turned:
				rows = [[&"living", &"bedroom", &"bathroom", &"small_bedroom"], [&"kitchen", &"dining", &"bathroom", &"guest_room"], [&"study"]]
			else:
				rows = [[&"living", &"dining"], [&"kitchen", &"laundry"], [&"bedroom", &"bathroom", &"small_bedroom", &"guest_room"], [&"study"]]
		OFFICE:
			rows = [[&"open_office", &"meeting", &"office"], [&"meeting", &"wc", &"office"], [&"break_room", &"wc", &"office"], [&"office", &"wc"]]
		CLINIC:
			rows = [[&"waiting" if ground else &"lab", &"exam", &"office"], [&"exam", &"wc", &"exam"], [&"exam", &"wc", &"lab", &"exam"], [&"office", &"storage"]]
		SHOP, CAFE, WAREHOUSE:
			if ground:
				rows = [[draft.kind], [&"stock" if draft.kind == SHOP else &"break_room", &"wc", &"office", &"stock"], [&"office", &"wc"]]
				if draft.kind == CAFE:
					# With a hallway in between, the kitchen moves beside the guests, so it can still serve them.
					rows = [[CAFE, &"galley"], [&"stock", &"wc", &"office"], [&"office", &"wc"]] if draft.floors > 1 else [[CAFE], [&"galley", &"wc", &"stock", &"office"]]
			else:
				rows = [[draft.kind], [&"stock", &"wc", &"office"], [&"office"]]
		FLATS_OVER_SHOP:
			rows = [[&"shop"], [&"stock", &"wc"], [&"stock", &"wc", &"office"], [&"stock"]]
		_:
			rows = [[&"laundry", &"storage"], [&"storage"]]
	var types: Array[StringName] = []
	types.assign(rows[mini(index, rows.size() - 1)])
	return types


static func _add_flats(level: Level, draft: Draft, a: float, b: float, near: float, far: float, links: Array[int]) -> void:
	var depth := absf(far - near)
	var side := signf(far - near)
	var count := maxi(1, floori((b - a) / (7.2 if depth >= 5.0 else 9.0)))
	var width := (b - a) / float(count)
	for number in range(count):
		var unit := 1
		for cell in level.cells:
			unit = maxi(unit, cell.unit + 1)
		var u0 := a + width * float(number)
		var u1 := u0 + width
		var first := level.cells.size()
		var mirrored := draft.rng.randf() < 0.5
		if depth < 5.0 and depth >= BAND and width >= 7.0:
			# Shallow: living room, then a short passage beside the bathroom, then the bedroom.
			var cut := [u0 + width * 0.46, u0 + width * 0.46 + 2.3]
			if mirrored:
				cut = [u1 - width * 0.46 - 2.3, u1 - width * 0.46]
			var living := _cell(level, draft, &"living_kitchen", cut[1] if mirrored else u0, u1 if mirrored else cut[0], near, far, links)
			var passage := _cell(level, draft, &"passage", cut[0], cut[1], near, near + side * PASSAGE, [living])
			_cell(level, draft, &"bathroom", cut[0], cut[1], near + side * PASSAGE, far, [passage])
			_cell(level, draft, &"bedroom", u0 if mirrored else cut[1], cut[0] if mirrored else u1, near, far, [passage])
		elif width >= 6.4 and depth >= 5.0:
			# Living room through the full depth; bathroom by the hallway, bedroom at the windows.
			var wing := clampf(width * 0.45, 2.9, 4.2)
			var split := near + side * clampf(depth * 0.38, 2.1, 2.8)
			var l0 := u0 if mirrored else u0 + wing
			var l1 := u1 - wing if mirrored else u1
			var w0 := l1 if mirrored else u0
			var w1 := u1 if mirrored else l0
			var second := l1 - l0 > minf(maxf(6.2, 3.0 + depth / 3.4), 7.5)
			# A bedroom at most twice as deep as wide; what lies behind it is for the washing machine.
			var bed := far - side * minf(depth - absf(split - near), wing * 2.0)
			if absf(bed - split) < 1.8:
				split = bed
			var x0 := l0 + (3.0 if second and mirrored else 0.0)
			var x1 := l1 - (3.0 if second and not mirrored else 0.0)
			var living := _cell(level, draft, &"living_kitchen", x0, x1, near, far, links)
			_cell(level, draft, &"bathroom", w0, w1, near, split, [living])
			_cell(level, draft, &"bedroom", w0, w1, bed, far, [living])
			if absf(bed - split) > 0.1:
				_cell(level, draft, &"laundry" if absf(bed - split) * wing < 12.0 else &"study", w0, w1, split, bed, [living])
			if second:
				var small := far - side * minf(depth, 6.0)
				if absf(small - near) < 1.8:
					small = near
				else:
					_cell(level, draft, &"storage", l0 if mirrored else x1, x0 if mirrored else l1, near, small, [living])
				_cell(level, draft, &"small_bedroom", l0 if mirrored else x1, x0 if mirrored else l1, small, far, [living])
		elif depth >= 5.0:
			# Studio: entry and bathroom side by side, one room behind them.
			var split := near + side * 2.2
			var bath := clampf(width * 0.52, 1.9, 2.6)
			var e0 := u0 if mirrored else u0 + bath
			var e1 := u1 - bath if mirrored else u1
			var entry := _cell(level, draft, &"passage", e0, e1, near, split, links)
			_cell(level, draft, &"bathroom", e1 if mirrored else u0, u1 if mirrored else e0, near, split, [entry])
			_cell(level, draft, &"studio", u0, u1, split, far, [entry])
		else:
			_cell(level, draft, &"storage", u0, u1, near, far, links)
		for index in range(first, level.cells.size()):
			level.cells[index].unit = unit


# --- Narrow buildings: rooms in a row, with a passage beside the bathroom.

static func _row_level(draft: Draft, ground: bool) -> Level:
	var level := _level(draft, ground)
	var a := draft.s0
	var b := draft.s1
	var width := draft.t1 - draft.t0
	var door := draft.s0 if draft.turned else 0.0
	var stairs := -1
	# Put the stairs at the end farther from the front door.
	if ground:
		draft.stairs_last = draft.turned or (absf(b - door) >= absf(a - door)) == (draft.rng.randf() < 0.75)
	var stairs_last := draft.stairs_last
	if draft.floors > 1 and width >= 2.3 and (b - door if stairs_last else door - a) >= STAIR_LENGTH + 0.9 + (2.2 if draft.turned else 0.0):
		var c0 := b - STAIR_LENGTH if stairs_last else a
		var lane := minf(width, 3.0)
		stairs = _cell(level, draft, &"stairs", c0, c0 + STAIR_LENGTH, draft.t0, draft.t0 + lane)
		if width - lane > 0.05:
			_cell(level, draft, &"void", c0, c0 + STAIR_LENGTH, draft.t0 + lane, draft.t1)
		var entry := c0 if stairs_last else c0 + STAIR_LENGTH
		var corner := _point(draft, entry, draft.t0)
		var run := _direction(draft, 1.0 if stairs_last else -1.0, 0.0)
		draft.stairs = {"corner": corner, "run": run, "side": _direction(draft, 0.0, 1.0), "width": lane}
		level.cells[stairs].door_rect = Rect2(corner, Vector2.ZERO).expand(corner + run * STAIR_LANDING + _direction(draft, 0.0, 1.0) * lane)
		if stairs_last:
			b = c0
		else:
			a = c0 + STAIR_LENGTH
	var trade := not draft.kind in [HOUSE, APARTMENTS]
	var main: StringName = {SHOP: &"shop", CAFE: &"cafe", WAREHOUSE: &"warehouse", FLATS_OVER_SHOP: &"shop", OFFICE: &"open_office", CLINIC: &"waiting"}.get(draft.kind, &"living_kitchen")
	var back: StringName = {SHOP: &"stock", CAFE: &"stock", WAREHOUSE: &"stock", FLATS_OVER_SHOP: &"stock", OFFICE: &"office", CLINIC: &"exam"}.get(draft.kind, &"bedroom")
	var flat := draft.kind == APARTMENTS or (draft.kind == FLATS_OVER_SHOP and not ground)
	if flat:
		trade = false
		main = &"studio" if stairs >= 0 else &"living_kitchen"
		back = &"bedroom"
	elif not ground and draft.kind in [HOUSE, SHOP, CAFE, WAREHOUSE]:
		main = &"bedroom" if draft.kind == HOUSE else &"office"
	var length := b - a
	if not ground and stairs >= 0 and draft.plan.has("upper") and width >= PASSAGE + 2.8 and length >= 6.5:
		# Upstairs a passage runs along one wall, with the rooms side by side.
		var aisle := _cell(level, draft, &"passage", a, b, draft.t0, draft.t0 + PASSAGE, [stairs])
		var rooms := _hand_out(level, length)
		var total := 0.0
		for room in rooms:
			total += LENGTHS[room][1]
		var cursor := b if stairs_last else a
		for room in rooms:
			var next: float = cursor + (-1.0 if stairs_last else 1.0) * length * LENGTHS[room][1] / total
			_cell(level, draft, room, minf(cursor, next), maxf(cursor, next), draft.t0 + PASSAGE, draft.t1, [aisle])
			cursor = next
		level.root = stairs
		return level
	var wash: StringName = draft.plan.get("wash", &"wc" if trade else &"bathroom")
	if level.todo.size() > 1 and not flat:
		main = level.todo.pop_front()
		back = level.todo.pop_front()
		level.todo.erase(wash)
	var strip := 2.3
	var beside := width >= 1.7 + PASSAGE
	# Everything is laid out from the living room outwards; `out` points at the stairs or the back.
	var out := 1.0 if stairs_last else -1.0
	var start := a if stairs_last else b
	var keeps_back := stairs < 0 and length >= strip + 3.2 + 2.8
	var main_length := length - strip - (clampf((length - strip) * draft.rng.randf_range(0.35, 0.55), 2.8, 4.6) if keeps_back else 0.0)
	if ground and not draft.turned:
		# The first room has to take in the front door.
		main_length = maxf(main_length, absf(out * 0.85 - start))
	if main == &"bedroom" and stairs >= 0 and wash == &"bathroom" and length >= 3.4 and length < strip + 3.0:
		var bath := clampf(length - 2.6, 1.3, 1.9)
		level.root = _cell(level, draft, main, start + out * bath, start + out * length, draft.t0, draft.t1)
		_cell(level, draft, &"ensuite", start, start + out * bath, draft.t0, draft.t1)
	elif length < strip + 3.0 or not beside or main_length > length - strip + 0.01:
		level.root = _cell(level, draft, &"studio" if main == &"living_kitchen" and stairs < 0 else main, a, b, draft.t0, draft.t1)
	else:
		keeps_back = keeps_back and length - strip - main_length >= 2.6
		if not keeps_back:
			main_length = length - strip
		var m1 := start + out * main_length
		level.root = _cell(level, draft, main, start, m1, draft.t0, draft.t1)
		var passage := _cell(level, draft, &"passage", m1, m1 + out * strip, draft.t0, draft.t0 + PASSAGE, [level.root])
		# Nobody needs a bathroom as large as a bedroom.
		var wet := draft.t0 + PASSAGE + (2.2 if width - PASSAGE > 4.0 and wash != &"storage" else width - PASSAGE)
		_cell(level, draft, wash, m1, m1 + out * strip, draft.t0 + PASSAGE, wet, [passage])
		var front := level.root
		if draft.t1 - wet > 0.1:
			_cell(level, draft, &"storage", m1, m1 + out * strip, wet, draft.t1, [front])
		if keeps_back:
			_cell(level, draft, back, m1 + out * strip, start + out * length, draft.t0, draft.t1, [passage])
		if stairs >= 0:
			level.cells[stairs].links.append(passage)
			if not ground:
				level.root = stairs
				level.cells[passage].links = [stairs]
				level.cells[front].links = [passage]
	if stairs >= 0 and level.cells[stairs].links.is_empty():
		if ground:
			level.cells[stairs].links.append(level.root)
		else:
			level.cells[level.root].links = [stairs]
			level.root = stairs
	for cell in level.cells:
		cell.unit = int(flat and not cell.type in [&"stairs", &"void"])
	return level


# --- Shared: shapes, doors and marks.

static func _cell(level: Level, draft: Draft, type: StringName, s0: float, s1: float, t0: float, t1: float, links: Array = []) -> int:
	var cell := Cell.new()
	_furnish_as(cell, type)
	cell.rect = Rect2(_point(draft, s0, t0), Vector2.ZERO).expand(_point(draft, s1, t1))
	cell.links.assign(links)
	level.cells.append(cell)
	return level.cells.size() - 1


static func _furnish_as(cell: Cell, room: StringName) -> void:
	cell.type = BUILT_AS.get(room, room)
	cell.use = room if cell.type != room else &""


static func _point(draft: Draft, s: float, t: float) -> Vector2:
	return Vector2(t, s) if draft.turned else Vector2(s, t)


static func _direction(draft: Draft, s: float, t: float) -> Vector2:
	return _point(draft, s, t)


static func _finish_level(level: Level, draft: Draft, obstacles: Array[PackedVector2Array], windows: PackedVector2Array) -> void:
	var leftovers: Array[Cell] = []
	for cell in level.cells:
		var box := PackedVector2Array([cell.rect.position, Vector2(cell.rect.end.x, cell.rect.position.y), cell.rect.end, Vector2(cell.rect.position.x, cell.rect.end.y)])
		var pieces := Geometry2D.intersect_polygons(draft.usable, box)
		pieces.sort_custom(func(x: PackedVector2Array, y: PackedVector2Array) -> bool: return _area(x) > _area(y))
		for index in range(pieces.size()):
			if index == 0:
				cell.shape = pieces[0]
			elif _area(pieces[index]) > 0.02:
				var rest := Cell.new()
				rest.type = &"void"
				rest.shape = pieces[index]
				leftovers.append(rest)
		if cell.shape.size() > 4:
			leftovers.append_array(_cut_strips(cell))
		if cell.type in [&"stairs", &"elevator"] and _area(cell.shape) < cell.rect.get_area() - 0.05:
			# A skewed outer wall cuts through the core.
			level.penalty += BROKEN
		elif not cell.type in CIRCULATION and _area(cell.shape) < 1.6:
			cell.type = &"void"
	level.cells.append_array(leftovers)
	# The far end of a wing is a room too, when it is large enough and a door fits.
	for cell in level.cells:
		if cell.type == &"void" and cell.unit <= 0 and _area(cell.shape) > 7.0 and _area(cell.shape) / FoundationBlockRecord._bounds_for_boundary(cell.shape).size.length() > 1.5:
			cell.type = {HOUSE: &"study", OFFICE: &"office", CLINIC: &"office", SHOP: &"stock", FLATS_OVER_SHOP: &"storage", APARTMENTS: &"storage"}.get(draft.kind, &"stock")
			if not level.again.is_empty():
				_furnish_as(cell, level.again[0])
			elif not level.todo.is_empty() or draft.plan.has("ground"):
				cell.type = &"storage"
			cell.spare = true
	_add_doors(level)
	_add_hatches(level)
	_mark(level, draft, obstacles, windows)


## Takes parts too narrow to walk through off a room beside a courtyard; returns them as unused cells.
static func _cut_strips(cell: Cell) -> Array[Cell]:
	var strips: Array[Cell] = []
	var wide := PackedVector2Array()
	for core in Geometry2D.offset_polygon(cell.shape, -NECK * 0.5, Geometry2D.JOIN_MITER):
		for piece in Geometry2D.offset_polygon(core, NECK * 0.5, Geometry2D.JOIN_MITER):
			for part in Geometry2D.intersect_polygons(piece, cell.shape):
				if _area(part) > _area(wide):
					wide = part
	if wide.is_empty() or _area(cell.shape) - _area(wide) < 0.6:
		return strips
	for piece in Geometry2D.clip_polygons(cell.shape, wide):
		if _area(piece) > 0.02:
			var strip := Cell.new()
			strip.type = &"void"
			strip.shape = piece
			strips.append(strip)
	cell.shape = wide
	return strips


static func _add_doors(level: Level) -> void:
	var joined := {level.root: true}
	var waiting: Array[int] = []
	for index in range(level.cells.size()):
		if index != level.root and level.cells[index].type != &"void" and not level.cells[index].shape.is_empty():
			waiting.append(index)
	# First the doors the plan asks for, then any sensible neighbour for rooms still without one.
	for relaxed: bool in [false, true]:
		var progress := true
		while progress:
			progress = false
			for index in waiting.duplicate():
				var cell := level.cells[index]
				var parents: Array[int] = cell.links.duplicate()
				if relaxed:
					for other in range(level.cells.size()):
						var type := level.cells[other].type
						if other != index and level.cells[other].unit == cell.unit and (not type in PRIVATE or (cell.type in [&"ensuite", &"storage"] and type in STORAGE_HOSTS)):
							parents.append(other)
				for parent in parents:
					if joined.has(parent) and _join(level, index, parent, false):
						joined[index] = true
						waiting.erase(index)
						progress = true
						break
	for index in waiting:
		level.penalty += 25.0 if not level.cells[index].spare and not level.cells[index].type in [&"storage", &"ensuite"] else 1.5
		if level.cells[index].type == &"stairs" or level.cells[index].type == &"elevator":
			level.penalty += BROKEN
		level.cells[index].type = &"void"
	for a in range(level.cells.size()):
		for b in range(a + 1, level.cells.size()):
			for pair: Array in OPEN_PAIRS:
				if (level.cells[a].type == pair[0] and level.cells[b].type == pair[1]) or (level.cells[a].type == pair[1] and level.cells[b].type == pair[0]):
					if not level.doors.any(func(door: Dictionary) -> bool: return (door["a"] == a and door["b"] == b) or (door["a"] == b and door["b"] == a)):
						_join(level, a, b, true)


## A serving window in the longest stretch of wall between kitchen and guests that has no door.
static func _add_hatches(level: Level) -> void:
	for kitchen in level.cells:
		for room in level.cells:
			if kitchen.type != &"galley" or room.type != CAFE:
				continue
			var wall := _shared_wall(kitchen, room)
			var length := wall[0].distance_to(wall[1])
			if length < 1.0:
				continue
			var along := (wall[1] - wall[0]) / length
			var cuts: Array[float] = [0.0, length]
			for door in level.doors:
				var middle: Vector2 = (door["start"] + door["end"]) * 0.5
				if Geometry2D.get_closest_point_to_segment(middle, wall[0], wall[1]).distance_to(middle) < 0.05:
					var half: float = door["start"].distance_to(door["end"]) * 0.5
					cuts.append((middle - wall[0]).dot(along) - half)
					cuts.append((middle - wall[0]).dot(along) + half)
			cuts.sort()
			var best := Vector2.ZERO
			for index in range(0, cuts.size(), 2):
				if cuts[index + 1] - cuts[index] > best.y - best.x:
					best = Vector2(cuts[index], cuts[index + 1])
			var width := minf(HATCH, best.y - best.x - (0.8 if best.y - best.x > 2.0 else 0.6))
			if width >= 1.1:
				var center := wall[0] + along * (best.x + best.y) * 0.5
				level.hatches.append(PackedVector2Array([center - along * width * 0.5, center + along * width * 0.5]))


static func _shared_wall(cell: Cell, other: Cell) -> PackedVector2Array:
	var best := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
	for i in range(cell.shape.size()):
		for j in range(other.shape.size()):
			var shared := FoundationInteriorGenerator._collinear_overlap_segment(
				cell.shape[i], cell.shape[(i + 1) % cell.shape.size()], other.shape[j], other.shape[(j + 1) % other.shape.size()], 0.01
			)
			if float(shared["length"]) > best[0].distance_to(best[1]):
				best = PackedVector2Array([shared["start"], shared["end"]])
	return best


## Puts a door in the longest shared wall. Doors to private rooms sit near a corner, open ones in the middle.
static func _join(level: Level, index: int, parent: int, optional: bool) -> bool:
	var cell := level.cells[index]
	var other := level.cells[parent]
	var best_start := Vector2.ZERO
	var best_end := Vector2.ZERO
	for i in range(cell.shape.size()):
		for j in range(other.shape.size()):
			var shared := FoundationInteriorGenerator._collinear_overlap_segment(
				cell.shape[i], cell.shape[(i + 1) % cell.shape.size()], other.shape[j], other.shape[(j + 1) % other.shape.size()], 0.01
			)
			if float(shared["length"]) <= best_start.distance_to(best_end):
				continue
			var start: Vector2 = shared["start"]
			var end: Vector2 = shared["end"]
			for limited in [cell, other]:
				if limited.door_rect.has_area():
					start = start.clamp(limited.door_rect.position, limited.door_rect.end)
					end = end.clamp(limited.door_rect.position, limited.door_rect.end)
			if start.distance_to(end) > best_start.distance_to(best_end):
				best_start = start
				best_end = end
	var length := best_start.distance_to(best_end)
	var tight := cell.door_rect.has_area() or other.door_rect.has_area() or cell.type == &"passage" or other.type == &"passage"
	var margin := 0.05 if tight else 0.25
	var narrow := cell.type in SMALL_DOORS or other.type in SMALL_DOORS
	if length < (SMALL_DOOR if narrow else DOOR) + margin * 2.0 - 0.02 or (optional and length < 2.4):
		return false
	var public := not cell.type in PRIVATE and not other.type in PRIVATE and cell.unit == other.unit and not tight
	# Staff use a plain door at the end of the wall, which leaves its middle for the serving window.
	public = public and cell.type != &"galley" and other.type != &"galley"
	var width := SMALL_DOOR if narrow else DOOR
	if &"elevator" in [cell.type, other.type]:
		width = LIFT_DOOR
	elif public and length >= DOOR + 0.8:
		width = minf(OPENING if &"great_room" in [cell.type, other.type] else WIDE_DOOR, length - 0.8)
	var direction := (best_end - best_start) / length
	var slots: Array[float] = [length * 0.5]
	if not public and length > (2.0 if narrow else 3.0):
		slots = [0.35 + width * 0.5, length - 0.35 - width * 0.5, 0.7 + width * 0.5, length - 0.7 - width * 0.5, length * 0.5]
	if &"vault" in [cell.use, other.use]:
		if length < 3.1:
			return false
		# Its door is wider than the way through.
		slots = [length * 0.5]
	for slot in slots:
		var middle := best_start + direction * slot
		var side := direction.orthogonal() * 0.8
		# Both sides of the doorway need standing room, also in rooms with a slanted wall.
		var half := direction * (minf(width, DOOR) * 0.5 - 0.1)
		if [-half, Vector2.ZERO, half].all(func(aside: Vector2) -> bool: return _stands(cell.shape, middle + aside, side) and _stands(other.shape, middle + aside, side)):
			level.doors.append({"a": index, "b": parent, "start": middle - direction * width * 0.5, "end": middle + direction * width * 0.5})
			return true
	return false


static func _stands(shape: PackedVector2Array, middle: Vector2, side: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(middle + side, shape) or Geometry2D.is_point_in_polygon(middle - side, shape)


## Adds up everything that makes a floor plan feel wrong.
static func _mark(level: Level, draft: Draft, obstacles: Array[PackedVector2Array], windows: PackedVector2Array) -> void:
	var total := _area(draft.usable)
	var unused := 0.0
	var walked := 0.0
	var stored := 0.0
	var found: Dictionary = {}
	if draft.kind == HOUSE and draft.plan.is_empty():
		# Without a place for a kitchen, people cook in the living room.
		var living := level.cells.filter(func(cell: Cell) -> bool: return cell.type == &"living" and not cell.shape.is_empty())
		if not living.is_empty() and not level.cells.any(func(cell: Cell) -> bool: return cell.type == &"kitchen" and not cell.shape.is_empty()):
			living[0].type = &"living_kitchen"
			level.penalty += 15.0
	for cell in level.cells:
		if cell.shape.is_empty():
			continue
		var area := _area(cell.shape)
		found[cell.type] = true
		if cell.type == &"void":
			unused += area
			continue
		var size := FoundationBlockRecord._bounds_for_boundary(cell.shape).size
		if cell.type in CIRCULATION:
			if cell.type in [&"lobby", &"reception"]:
				# Visitors wait here, so it must not feel like a corridor.
				level.penalty += maxf(0.0, 3.6 - minf(size.x, size.y)) * 14.0 + maxf(0.0, maxf(size.x, size.y) / minf(size.x, size.y) - 1.8) * 10.0
				walked += area * 0.4
			elif not cell.type in [&"stairs", &"elevator"]:
				walked += area
			continue
		var short := minf(size.x, size.y)
		var long := maxf(size.x, size.y)
		if cell.type in HABITABLE:
			level.penalty += maxf(0.0, 2.6 - area / long) * 30.0
			if _outside_wall(cell.shape, draft.usable) < 1.2:
				level.penalty += 10.0
			if area < 6.5:
				level.penalty += 8.0
		else:
			stored += area if cell.type in [&"storage", &"stock"] else 0.0
			level.penalty += maxf(0.0, 1.5 - area / long) * 12.0
		if cell.type == &"great_room":
			level.penalty += maxf(0.0, 4.6 - area / long) * 25.0
		if not cell.type in [&"open_office", &"shop", &"cafe"]:
			level.penalty += maxf(0.0, long / maxf(short, 0.1) - 2.3) * 5.0
	# In the thin end of a wedge rooms can come out on top of each other.
	if level.cells.reduce(func(sum: float, cell: Cell) -> float: return sum + (0.0 if cell.shape.is_empty() else _area(cell.shape)), 0.0) > total * 1.02:
		level.penalty += BROKEN
	level.penalty += 60.0 * maxf(0.0, unused / total - 0.03) + 50.0 * maxf(0.0, walked / total - 0.22) + 60.0 * maxf(0.0, stored / total - 0.12)
	# The first room of a list is what the building is for.
	for index in level.todo.size():
		level.penalty += 200.0 if level.todo[index] in [level.main, &"vault"] else 60.0 if index < 2 else 15.0
	var needs: Array = []
	if not level.again.is_empty() or draft.plan.has("ground"):
		pass
	elif draft.kind == HOUSE and draft.floors == 1:
		needs = [[&"great_room", &"living", &"living_kitchen", &"studio"], [&"bathroom", &"studio"], [&"great_room", &"kitchen", &"living_kitchen", &"studio"], [&"bedroom", &"small_bedroom", &"studio"]]
	elif draft.kind == HOUSE and level.root < level.cells.size() and level.cells[level.root].type in [&"hall", &"living_kitchen", &"great_room"]:
		needs = [[&"great_room", &"living", &"living_kitchen"], [&"great_room", &"kitchen", &"living_kitchen"]]
	elif draft.kind == HOUSE:
		needs = [[&"bedroom", &"small_bedroom"], [&"bathroom", &"ensuite"]]
	elif draft.kind in [OFFICE, CLINIC, SHOP, CAFE, WAREHOUSE]:
		needs = [[&"wc"]]
		if draft.kind == CAFE and level.root < level.cells.size() and level.cells[level.root].type == CAFE:
			needs.append([&"galley"])
	for options: Array in needs:
		if not options.any(func(type: StringName) -> bool: return found.has(type)):
			level.penalty += 250.0
	for cell in level.cells:
		for point in cell.shape:
			if _corner_distance(point, draft.usable) > 0.05:
				for window in windows:
					if window.distance_to(point) < 1.0:
						level.penalty += 0.6
		for obstacle in obstacles:
			var overlap := 0.0
			for piece in Geometry2D.intersect_polygons(cell.shape, obstacle):
				overlap += _area(piece)
			# Something that must stay put has to end up whole inside an ordinary room.
			if overlap > 0.001 and (overlap < _area(obstacle) - 0.001 or not cell.type in HABITABLE):
				level.penalty += 1000.0
	for door in level.doors:
		var middle: Vector2 = (door["start"] + door["end"]) * 0.5
		for obstacle in obstacles:
			for point in obstacle:
				if point.distance_to(middle) < 1.4:
					level.penalty += 1000.0


static func _outside_wall(shape: PackedVector2Array, usable: PackedVector2Array) -> float:
	var length := 0.0
	for i in range(shape.size()):
		for j in range(usable.size()):
			length += float(FoundationInteriorGenerator._collinear_overlap_segment(shape[i], shape[(i + 1) % shape.size()], usable[j], usable[(j + 1) % usable.size()], 0.02)["length"])
	return length


static func _corner_distance(point: Vector2, polygon: PackedVector2Array) -> float:
	var best := INF
	for corner in polygon:
		best = minf(best, corner.distance_to(point))
	return best


static func _area(polygon: PackedVector2Array) -> float:
	return absf(FoundationBlockRecord._signed_area(polygon)) if polygon.size() >= 3 else 0.0
