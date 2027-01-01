extends RefCounted

## What finishes the walls of a room: panelling up to the hip, a cornice under the ceiling, casings around
## openings without a door, and lamps on the walls. All of one make per building. Nothing here is in the way.

const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")

## Rooms where people are received, and the ways to them.
const FINE: Array[StringName] = [
	&"hall", &"lobby", &"reception", &"corridor", &"dining", &"parlour", &"study", &"library", &"council_chamber", &"courtroom", &"meeting",
	&"bank", &"theatre", &"cinema", &"cinema_foyer", &"theatre_foyer", &"casino", &"saloon", &"great_hall", &"lecture_hall", &"classroom", &"canteen", &"waiting", &"solar", &"shrine",
]
## These have a cornice only.
const PLAIN: Array[StringName] = [&"living", &"living_kitchen", &"great_room", &"bedroom", &"homestead", &"hearth_hall", &"office", &"boutique", &"bookshop", &"jeweller", &"cafe", &"guest_room"]
## Long or dim rooms, with lamps on their walls.
const LAMPLIT: Array[StringName] = [&"corridor", &"lobby", &"dining", &"theatre", &"cinema", &"theatre_foyer", &"saloon", &"great_hall", &"hearth_hall", &"council_chamber", &"library", &"shrine", &"nave"]
## Panelling stays this low, so it runs beneath most windows.
const HIP := 1.0
## Planner.HATCH_SILL
const SILL := 1.0
## How far trim stands out from the wall.
const DEPTH := 0.14
const SCONCE_HEIGHT := 1.75
const SCONCE_EVERY := 4.5


## Every wall of every room of a furnished building. `outer` are its Planner.walls(), `holes` a function that gives the
## openings of one of them, and `ceiling` is the height of a room. Rooms end in the middle of an inner wall, `half` a
## wall behind its face, and a little before an outer one, which is `thick`.
static func finish(item: RefCounted, outer: Array[Dictionary], holes: Callable, ceiling: float, thick: float, half: float) -> void:
	if item.building.has_meta(&"church"):
		return
	var pick := hash(String(item.building.stable_id))
	var era: StringName = item.look.era
	var panel := Kit.one_of(&"wainscot", pick, era)
	if panel.is_empty():
		return
	var family: String = Kit.PIECES[panel]["family"]
	var cornice := Kit.member(family, "room_cornice", pick, era)
	var sconce := Kit.furniture("wall_sconce", item.look.inside, pick)
	# Bare walls are in fashion in new homes.
	var panelled: bool = not (item.kind in [Layout.HOUSE, Layout.APARTMENTS] and era == &"new" and Kit.period in [&"modern", &"future"])
	for level in item.levels:
		var hung: Array = item.doors.filter(func(door: Dictionary) -> bool: return door["kind"] == &"room" and door["level"] == level.index).map(func(door: Dictionary) -> Vector2: return Vector2(door["frame"].origin.x, door["frame"].origin.z))
		for hatch: PackedVector2Array in level.hatches:
			_serve(level, hatch, Kit.one_of(&"hatch", pick, era))
		for plan in level.rooms:
			if plan.theme in [&"stairs", &"elevator", &"void"]:
				continue
			var boundary := PackedVector2Array()
			# A sharp corner may be cut off by a side too short to stand for a wall.
			for point: Vector2 in plan.room.boundary:
				if boundary.is_empty() or point.distance_to(boundary[-1]) > 0.15:
					boundary.append(point)
			if boundary[-1].distance_to(boundary[0]) <= 0.15:
				boundary.remove_at(boundary.size() - 1)
			if boundary.size() < 3:
				continue
			boundary = _split(boundary, outer)
			var lit := 0.0
			var turn := -1.0 if Geometry2D.is_polygon_clockwise(boundary) else 1.0
			# How far into the room each wall stands.
			var skins: Array[float] = []
			for index in boundary.size():
				var middle := (boundary[index] + boundary[(index + 1) % boundary.size()]) * 0.5
				var skin := half
				for wall in outer:
					var far: float = (middle - wall["a"] as Vector2).dot(-wall["out"])
					if absf(far) < 0.6 and absf((wall["along"] as Vector2).cross(boundary[(index + 1) % boundary.size()] - middle)) < 0.05 and (middle - wall["a"] as Vector2).dot(wall["along"]) == clampf((middle - wall["a"] as Vector2).dot(wall["along"]), 0.0, wall["length"]):
						skin = thick - far
				skins.append(skin)
			for index in boundary.size():
				var a := boundary[index]
				var b := boundary[(index + 1) % boundary.size()]
				var length := a.distance_to(b)
				if length < 0.3:
					continue
				var along := (b - a) / length
				var inward := along.orthogonal() * -turn
				var skin := skins[index]
				var ends := Vector2(_corner((boundary[index - 1] - a).normalized(), along, turn, skins[index - 1], skin), length - _corner(-along, (boundary[(index + 2) % boundary.size()] - b).normalized(), turn, skins[(index + 1) % skins.size()], skin))
				var basis := Basis(Vector3.UP, atan2(inward.x, inward.y))
				var at := func(distance: float, up: float) -> Transform3D: return Transform3D(basis, Vector3(a.x + along.x * distance + inward.x * skin, level.elevation + up, a.y + along.y * distance + inward.y * skin))
				# Each as Vector3(from, to, how low it reaches).
				var gaps: Array[Vector3] = []
				for portal in level.portals:
					var middle: Vector2 = (portal.start + portal.end) * 0.5 - a
					if absf(middle.dot(inward)) > 0.3 or absf((portal.end - portal.start).normalized().dot(along)) < 0.9 or middle.dot(along) < 0.0 or middle.dot(along) > length:
						continue
					var clear: float = portal.width * 0.5 if not &"vault" in _themes(level, portal) else 1.35
					gaps.append(Vector3(middle.dot(along) - clear - 0.17, middle.dot(along) + clear + 0.17, 0.0))
					if not hung.any(func(spot: Vector2) -> bool: return spot.distance_to(middle + a) < 0.2) and portal.width < Layout.WIDE_DOOR + 0.1 and not &"elevator" in _themes(level, portal):
						var casing := StringName("door_casing_%s%s" % [family, "_double" if portal.width > Layout.DOOR + 0.5 else ""])
						if Kit.PIECES.has(casing):
							level.trim.append({"asset": casing, "transform": at.call(middle.dot(along), 0.0), "scale": Vector3(portal.width / (Kit.anchor(casing, "door_right").x * 2.0), 1.0, 1.0)})
				for hatch: PackedVector2Array in level.hatches:
					var middle := (hatch[0] + hatch[1]) * 0.5 - a
					if absf(middle.dot(inward)) < 0.3 and middle.dot(along) > 0.0 and middle.dot(along) < length and absf((hatch[1] - hatch[0]).normalized().dot(along)) > 0.9:
						var wide := hatch[0].distance_to(hatch[1]) * 0.5
						gaps.append(Vector3(middle.dot(along) - wide, middle.dot(along) + wide, HIP))
				for wall in outer:
					if absf((wall["along"] as Vector2).dot(along)) < 0.99 or absf((wall["a"] - a as Vector2).dot(inward)) > 0.6:
						continue
					for hole: Rect2 in holes.call(wall):
						var low: float = hole.position.y + item.building.base_elevation - level.elevation
						if low + hole.size.y < 0.1 or low > ceiling:
							continue
						var x0: float = (wall["a"] + wall["along"] * hole.position.x - a as Vector2).dot(along)
						var x1: float = (wall["a"] + wall["along"] * hole.end.x - a as Vector2).dot(along)
						gaps.append(Vector3(minf(x0, x1) - 0.02, maxf(x0, x1) + 0.02, low))
				# A tall cupboard stands flat against the wall itself.
				var tall: Array[Vector3] = []
				for piece in plan.furniture:
					var size: Vector3 = piece["size"]
					var spot := Vector2(piece["transform"].origin.x, piece["transform"].origin.z) - a
					if Kit.type_of(piece["asset"]) in ["wall_decor", "tapestry"] and skin < 0.0 and absf(spot.dot(inward)) < 0.35 and spot.dot(along) > 0.0 and spot.dot(along) < length:
						# What was hung up as on an inner wall.
						piece["transform"].origin += Vector3(inward.x, 0.0, inward.y) * (skin - half)
					var deep: float = absf(piece["transform"].basis.z.normalized().dot(Vector3(inward.x, 0.0, inward.y)))
					var depth := lerpf(size.x, size.z, deep) * 0.5
					var wide := lerpf(size.z, size.x, deep) * 0.5
					if size.y > HIP and spot.dot(inward) - depth < 0.2 and spot.dot(along) + wide > 0.0 and spot.dot(along) - wide < length:
						tall.append(Vector3(spot.dot(along) - wide, spot.dot(along) + wide, 0.0))
				if panelled and plan.theme in FINE:
					for free in _free(ends, gaps.filter(func(gap: Vector3) -> bool: return gap.z < HIP) + tall):
						_run(level.trim, panel, at, free, 0.0)
				if ends.y - ends.x < 0.15:
					continue
				if not cornice.is_empty() and (plan.theme in FINE or plan.theme in PLAIN):
					_run(level.trim, cornice, at, ends, ceiling - Kit.anchor(cornice, "ceiling").y)
				if sconce.is_empty() or not plan.theme in LAMPLIT:
					continue
				for free in _free(ends, gaps + tall):
					var count := ceili((free.y - free.x - 0.8) / SCONCE_EVERY)
					for number in count:
						# Between the two sides of a corridor, one after the other.
						if plan.theme != &"corridor" or posmod(number + index, 2) == 0 or count == 1 and lit > SCONCE_EVERY:
							level.trim.append({"asset": sconce, "transform": at.call(free.x + (free.y - free.x) * (number + 0.5) / count, SCONCE_HEIGHT), "scale": Vector3.ONE})
							lit = 0.0
					lit += free.y - free.x


## The frame and counter of a serving hatch, turned to the guests.
static func _serve(level: RefCounted, hatch: PackedVector2Array, asset: StringName) -> void:
	var length := hatch[0].distance_to(hatch[1])
	var narrow := StringName(String(asset).trim_suffix("_narrow") + "_narrow")
	if length < 2.1 and Kit.PIECES.has(narrow):
		asset = narrow
	elif String(asset).ends_with("_narrow"):
		asset = StringName(String(asset).trim_suffix("_narrow"))
	if asset.is_empty() or not Kit.PIECES.has(asset):
		return
	var middle := (hatch[0] + hatch[1]) * 0.5
	var facing := (hatch[1] - hatch[0]).normalized().orthogonal()
	if level.rooms.any(func(plan: RefCounted) -> bool: return plan.type == &"galley" and Geometry2D.is_point_in_polygon(middle + facing * 0.5, plan.room.boundary)):
		facing = -facing
	var open := Kit.anchor(asset, "open_right")
	level.trim.append({"asset": asset, "transform": Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(middle.x, level.elevation + SILL - Kit.anchor(asset, "open_left").y, middle.y)), "scale": Vector3(length / (open.x * 2.0), 1.0, 1.0)})


static func _themes(level: RefCounted, portal: RefCounted) -> Array:
	return level.rooms.filter(func(plan: RefCounted) -> bool: return plan.room.room_id in [portal.room_a_id, portal.room_b_id]).map(func(plan: RefCounted) -> StringName: return plan.theme)


## The outline with a point wherever an outer wall behind it ends and an inner one goes on.
static func _split(boundary: PackedVector2Array, outer: Array[Dictionary]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for index in boundary.size():
		var a := boundary[index]
		var along := (boundary[(index + 1) % boundary.size()] - a).normalized()
		var length := a.distance_to(boundary[(index + 1) % boundary.size()])
		var cuts: Array[float] = [0.0]
		for wall in outer:
			if absf((wall["along"] as Vector2).cross(along)) > 0.05 or absf((wall["a"] - a as Vector2).cross(along)) > 0.6:
				continue
			for end: float in [0.0, wall["length"]]:
				var cut: float = (wall["a"] + wall["along"] * end - a as Vector2).dot(along)
				if cut > 0.3 and cut < length - 0.3 and not cuts.any(func(other: float) -> bool: return absf(other - cut) < 0.3):
					cuts.append(cut)
		cuts.sort()
		for cut in cuts:
			out.append(a + along * cut)
	return out


## How far from a corner the face of a wall begins, for the walls that leave it towards `before` and `after`, one of
## them `other` and this one `skin` before the line of the room: at the face of the other wall, or around an outward
## corner. In a sharp corner it is where a piece of trim has room in front of it.
static func _corner(before: Vector2, after: Vector2, turn: float, other: float, skin: float) -> float:
	var sine := after.cross(before) * turn
	var cosine := before.dot(after)
	if absf(sine) < 0.15:
		return 0.0 if cosine < 0.0 else DEPTH * 7.0
	return (other + skin * cosine + (DEPTH * cosine if sine > 0.0 and cosine > 0.0 else 0.0)) / sine


## The stretches of a wall between its gaps.
static func _free(ends: Vector2, gaps: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var cursor := ends.x
	gaps.sort()
	for gap: Vector3 in gaps:
		if minf(gap.x, ends.y) - cursor > 0.15:
			out.append(Vector2(cursor, minf(gap.x, ends.y)))
		cursor = maxf(cursor, gap.y)
	if ends.y - cursor > 0.15:
		out.append(Vector2(cursor, ends.y))
	return out


## Metre-long pieces side by side, stretched to end where the wall does.
static func _run(trim: Array[Dictionary], asset: StringName, at: Callable, span: Vector2, up: float) -> void:
	var count := maxi(1, roundi(span.y - span.x))
	var step := (span.y - span.x) / count
	for number in count:
		trim.append({"asset": asset, "transform": at.call(span.x + step * (number + 0.5), up), "scale": Vector3(step, 1.0, 1.0)})
