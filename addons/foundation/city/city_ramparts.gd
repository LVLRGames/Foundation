extends RefCounted

## The wall round a medieval town and the one round its castle: lengths of wall between towers, with a
## gatehouse wherever a street passes through. Region keeps the lists made by `plan()`, since the tiles
## of the city and the land outside both build their share of them.

const Kit = preload("res://addons/foundation/city/city_kit.gd")

## Half the length of wall that a tower and a gatehouse take the place of.
const TOWER := 2.3
const GATE := 4.0
const PIECE := 4.0
## Towers on a straight wall are no further apart than this.
const REACH := 52.0
## Of the castle: half its wall, the middle of the line, and the house inside it, as Shapes puts it on the site.
const CASTLE := 44.0
## The keeps are the tallest thing in the town after the cathedral.
const KEEP := 1.5
## The road up its hill, as Region._hill lays it: across from its middle, and out from there. The last one leads to the bridge.
const ROAD: Array[Rect2] = [Rect2(-82.5, 66.5, 7.0, 25.5), Rect2(-75.5, 66.5, 79.0, 7.0), Rect2(-3.0, 52.0, 6.0, 14.5)]
const MAKES: Array[String] = ["granite_castle", "sandstone_castle", "hoarded_castle"]


## Pieces of a wall along a closed line: {"type", "at", "x", "out", "stretch"}, where "x" is the way its length runs.
## `ways` are the points where streets cross it. Nothing stands where `bars` says so, as in a river.
static func plan(line: PackedVector2Array, ways: PackedVector2Array, bars := Callable()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var open := func(at: Vector2) -> bool: return not bars.is_valid() or not bars.call(at)
	for index in line.size():
		var a := line[index]
		var b := line[(index + 1) % line.size()]
		var length := a.distance_to(b)
		var along := (b - a) / length
		var side := along.orthogonal()
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + side * 0.5, line):
			side = -side
		# Towers have doors on the walk at -x and +x, those on a corner at -x and -z.
		var before := (line[posmod(index - 1, line.size())] - a).normalized()
		var facing := -along if Vector2(-along.y, along.x).dot(-before) > 0.5 else -before
		if open.call(a):
			out.append({"type": "castle_tower", "at": a, "out": facing})
		# [middle, half its length] of what interrupts the wall.
		var posts: Array[Array] = [[0.0, TOWER], [length, TOWER]]
		for way in ways:
			var at := (way - a).dot(along)
			if absf((way - a).cross(along)) > 0.5 or at < 1.0 or at > length - 1.0 or not open.call(way):
				continue
			posts.append([at, GATE])
			out.append({"type": "castle_gate", "at": way, "out": side})
			for beside: float in [at - GATE - TOWER, at + GATE + TOWER]:
				if beside > TOWER * 2.0 + 1.0 and beside < length - TOWER * 2.0 - 1.0:
					posts.append([beside, TOWER, side])
		posts.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		for step in range(posts.size() - 1, 0, -1):
			var gap: float = posts[step][0] - posts[step - 1][0]
			for more in range(1, ceili(gap / REACH)):
				posts.append([posts[step - 1][0] + gap * more / ceili(gap / REACH), TOWER, side])
		posts.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		for step in posts.size():
			if posts[step].size() == 3 and open.call(a + along * posts[step][0]):
				out.append({"type": "castle_tower", "at": a + along * posts[step][0], "out": side})
			if step == 0:
				continue
			var from: float = posts[step - 1][0] + posts[step - 1][1]
			var to: float = posts[step][0] - posts[step][1]
			var count := maxi(1, roundi((to - from) / PIECE))
			if to - from < 0.3:
				continue
			for post: Array in [[posts[step - 1][0], from], [posts[step][0], to]]:
				if not open.call(a + along * post[0]) and open.call(a + along * post[1]):
					# The next tower would stand in the water.
					out.append({"type": "castle_tower", "at": a + along * post[1], "out": side})
			for piece in count:
				var ends := [a + along * lerpf(from, to, float(piece) / count), a + along * lerpf(from, to, float(piece + 1) / count)]
				if open.call(ends[0]) and open.call(ends[1]):
					# One in each stretch has steps up to the walk.
					out.append({"type": "castle_wall_stair" if piece == count / 2 and count > 3 else "castle_wall", "at": (ends[0] + ends[1]) * 0.5, "out": side, "stretch": (to - from) / count / PIECE})
				elif open.call(ends[0]) or open.call(ends[1]):
					# The wall ends in a tower at the water.
					out.append({"type": "castle_tower", "at": ends[0] if open.call(ends[0]) else ends[1], "out": side})
	return out


## The pieces of one tile as they stand there: {"asset", "transform", "scale", "size", "id"}. `height` gives the ground.
static func stand(pieces: Array[Dictionary], make: String, rect: Rect2, height: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for index in pieces.size():
		var part := pieces[index]
		var at: Vector2 = part["at"]
		if not rect.has_point(at):
			continue
		var facing: Vector2 = part["out"]
		var type: String = part["type"]
		var gate := type == "castle_gate"
		var asset := Kit.member(make, "castle_gate_frame" if gate else type, index)
		if asset.is_empty():
			continue
		var basis := Basis(Vector3.UP, atan2(facing.x, facing.y))
		var side := Vector2(basis.x.x, basis.x.z)
		var stretch: float = part.get("stretch", 1.0)
		var half := PIECE * stretch * 0.5
		var base: float = height.call(at)
		if type.begins_with("castle_wall"):
			# A length of wall follows the slope.
			basis.x.y = (height.call(at + side * half) - height.call(at - side * half)) / (half * 2.0)
			base = (height.call(at + side * half) + height.call(at - side * half)) * 0.5
		elif not gate:
			for corner: Vector2 in [Vector2(3, 3), Vector2(-3, 3), Vector2(3, -3), Vector2(-3, -3)]:
				base = minf(base, height.call(at + corner))
			# No lower than that, or its doors would miss the walk on the wall.
			base = maxf(base, height.call(at) - 0.3)
		var frame := Transform3D(basis, Vector3(at.x, base - 0.08, at.y))
		out.append(piece(asset, frame, stretch))
		if gate:
			# The portcullis is up.
			var leaf := Kit.member(make, "castle_gate_leaf", index)
			if not leaf.is_empty():
				out.append(piece(leaf, frame.translated_local(Kit.anchor(asset, "hinge") * Vector3(0, 1, 1) + Vector3.UP * 3.5), 1.0))
	return out


static func piece(asset: StringName, frame: Transform3D, stretch: float, size := 1.0) -> Dictionary:
	var scale := Vector3(stretch, 1.0, 1.0) * size
	return {"asset": asset, "transform": frame, "scale": scale, "size": Kit.SIZES[asset] * scale, "id": StringName("out_wall_%d_%d_%s" % [roundi(frame.origin.x * 10.0), roundi(frame.origin.z * 10.0), asset])}


## Boxes in the shape of the same pieces, for the view from far away.
static func draw_far(surface: RefCounted, pieces: Array[Dictionary], rect: Rect2, height: Callable, color: Color) -> void:
	for piece in pieces:
		var at: Vector2 = piece["at"]
		if not rect.has_point(at):
			continue
		var facing: Vector2 = piece["out"]
		var size := {"castle_gate": Vector3(8.0, 11.5, 3.6), "castle_tower": Vector3(6.0, 12.8, 6.0), "keep_tower": Vector3(8.5, 20.0, 8.0) * KEEP}.get(piece["type"], Vector3(PIECE * piece.get("stretch", 1.0), 7.8, 2.0)) as Vector3
		var base: float = height.call(at) - 3.0
		surface.box(Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(at.x, base + (size.y + 3.0) * 0.5, at.y)), size + Vector3(0.0, 3.0, 0.0), color)


static func draw_far_road(surface: RefCounted, at: Vector2, out: Vector2, height: Callable, color: Color) -> void:
	var side := (-out).orthogonal()
	for part in ROAD:
		var across := part.size.x > part.size.y
		var steps := ceili(maxf(part.size.x, part.size.y) / 6.0)
		for step in steps:
			var piece := part
			if across:
				piece = Rect2(part.position.x + part.size.x * step / steps, part.position.y, part.size.x / steps, part.size.y)
			else:
				piece = Rect2(part.position.x, part.position.y + part.size.y * step / steps, part.size.x, part.size.y / steps)
			var corners: Array[Vector3] = []
			for corner: Vector2 in [piece.position, Vector2(piece.end.x, piece.position.y), piece.end, Vector2(piece.position.x, piece.end.y)]:
				var spot := at + side * corner.x + out * corner.y
				corners.append(Vector3(spot.x, height.call(spot) + 0.2, spot.y))
			if (corners[2] - corners[0]).cross(corners[1] - corners[0]).y < 0.0:
				corners.reverse()
			surface.quad(corners[0], corners[1], corners[2], corners[3], Vector3.UP, color)


## The wall, with its gate in the middle of the front, and the three keeps behind the hall.
static func plan_castle(at: Vector2, out: Vector2) -> Array[Dictionary]:
	var side := out.orthogonal()
	var line := PackedVector2Array()
	for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]:
		line.append(at + (out * corner.x + side * corner.y) * CASTLE)
	var pieces := plan(line, PackedVector2Array([at + out * CASTLE]))
	for place: float in [-16.0, 0.0, 16.0]:
		pieces.append({"type": "keep_tower", "at": at - out * 35.4 + side * place, "out": out, "keep": int(place / 16.0) + 1})
	return pieces
