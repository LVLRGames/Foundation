extends RefCounted


## Lays the streets of one area: a carriageway one step below its pavements, with kerbs that go round the
## corners and dip at crossings and driveways. `stone` takes kerbs and slopes, `paving` the pavements; the

## triangles of the carriageway end up in `road`.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")

var area: Gen.AreaResult
var stone: RefCounted
var paving: RefCounted
var kerb_color := Color(0.72, 0.72, 0.7)
var road := PackedVector3Array()
var rise := 0.0
var low := 0.0


func _init(p_area: Gen.AreaResult, p_stone: RefCounted, p_paving: RefCounted) -> void:
	area = p_area
	stone = p_stone
	paving = p_paving
	rise = Roads.step(area)
	low = Roads.level(area)


func point(at: Vector2, lift: float) -> Vector3:
	return Vector3(at.x, Gen.terrain_height(area, at) + lift, at.y)


## A flat piece as triangles facing up. Only its corners follow the ground, so it must not be long.
func sheet(polygon: PackedVector2Array, lift: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var order := PackedInt32Array([0, 1, 2, 0, 2, 3]) if polygon.size() == 4 else Geometry2D.triangulate_polygon(polygon)
	for index in range(0, order.size(), 3):
		var corners: Array[Vector2] = [polygon[order[index]], polygon[order[index + 1]], polygon[order[index + 2]]]
		var turn := (corners[1] - corners[0]).cross(corners[2] - corners[0])
		if absf(turn) < 0.0005:
			continue
		for corner: int in ([0, 2, 1] if turn < 0.0 else [0, 1, 2]):
			out.append(point(corners[corner], lift))
	return out


func build(rect: Rect2, streets: Array[Dictionary], drops: Array[Dictionary]) -> void:
	var shapes := Roads.blocks(rect, streets)
	var ramps := _ramps(drops)
	for block: PackedVector2Array in shapes["round"]:
		_kerb(block, rect, drops)
	_pavements(rect, streets, shapes["round"], ramps)
	_road(rect, streets)
	for sharp: PackedVector2Array in shapes["sharp"]:
		for sliver in Roads.without([sharp], shapes["round"]):
			for part in Geometry2D.intersect_polygons(sliver, Roads.box(rect)):
				road.append_array(sheet(part, low))


func _road(rect: Rect2, streets: Array[Dictionary]) -> void:
	var taken: Array[PackedVector2Array] = []
	for circle in Roads.circles(streets):
		var disc := Region.circle(circle["at"], circle["radius"])
		# Rings, so that a wide circle follows the ground.
		for ring in 3:
			var inner: float = circle["radius"] * ring / 3.0
			var outer: float = circle["radius"] * (ring + 1) / 3.0
			for index in 32:
				var u := Vector2.from_angle(TAU * index / 32.0)
				var v := Vector2.from_angle(TAU * (index + 1) / 32.0)
				var part := PackedVector2Array([circle["at"] + u * inner, circle["at"] + u * outer, circle["at"] + v * outer, circle["at"] + v * inner])
				if ring == 0:
					part.remove_at(3)
				for piece in Geometry2D.intersect_polygons(part, Roads.box(rect)):
					road.append_array(sheet(piece, low))
		taken.append(disc)
	for street in streets:
		var width := Roads.half(street)
		if width == 0.0:
			continue
		for part in _lengths(street, rect):
			var across := (part[1] - part[0]).normalized().orthogonal()
			for side: float in [-1.0, 1.0]:
				var out := across * side * width
				for piece in Roads.without([PackedVector2Array([part[0], part[1], part[1] + out, part[0] + out])], taken):
					for inside in Geometry2D.intersect_polygons(piece, Roads.box(rect)):
						road.append_array(sheet(inside, low))
		taken.append(Roads.strip(street, width))


## A street in short lengths, as pairs of points on its centre line, as far as it touches the area.
func _lengths(street: Dictionary, rect: Rect2) -> Array[PackedVector2Array]:
	var a: Vector2 = street["a"]
	var b: Vector2 = street["b"]
	var along := (b - a).normalized()
	var past := minf(street.get("past", Gen.ROAD_HALF_WIDTH), 1.0)
	var length := a.distance_to(b)
	var count := maxi(1, roundi(length / Roads.LONGEST))
	var marks: Array[float] = [-past]
	for index in count + 1:
		marks.append(length * index / count)
	marks.append(length + past)
	var near := rect.grow(Roads.corridor(street) + 1.0)
	var out: Array[PackedVector2Array] = []
	for index in marks.size() - 1:
		var p := a + along * marks[index]
		var q := a + along * marks[index + 1]
		if near.has_point(p) or near.has_point(q):
			out.append(PackedVector2Array([p, q]))
	return out


func _pavements(rect: Rect2, streets: Array[Dictionary], islands: Array, ramps: Array[PackedVector2Array]) -> void:
	var inner: Array[PackedVector2Array] = []
	for island: PackedVector2Array in islands:
		inner.append_array(Geometry2D.offset_polygon(island, -Roads.KERB, Geometry2D.JOIN_MITER))
	var bounds := inner.map(func(part: PackedVector2Array) -> Rect2: return FoundationBlockRecord._bounds_for_boundary(part))
	# Where two streets meet, the corner belongs to the first of them.
	var taken: Array[PackedVector2Array] = []
	var lay := func(polygon: PackedVector2Array, spot: Callable) -> void:
		var here := FoundationBlockRecord._bounds_for_boundary(polygon)
		for index in inner.size():
			if not here.intersects(bounds[index]):
				continue
			for piece in Roads.without(Geometry2D.intersect_polygons(polygon, inner[index]), taken + ramps):
				for part in Geometry2D.intersect_polygons(piece, Roads.box(rect)):
					var first: int = paving.vertices.size()
					paving.ground(sheet(part, Roads.TOP), Color.WHITE)
					for vertex in range(first, paving.vertices.size()):
						paving.uvs[vertex] = spot.call(Vector2(paving.vertices[vertex].x, paving.vertices[vertex].z)) * paving.scale
	for circle in Roads.circles(streets):
		var near: float = circle["radius"] + Roads.KERB - 0.02
		var far: float = circle["radius"] + circle["walk"]
		for index in 32:
			var u := Vector2.from_angle(TAU * index / 32.0)
			var v := Vector2.from_angle(TAU * (index + 1) / 32.0)
			var spot := func(at: Vector2) -> Vector2:
				var turn := fposmod((at - circle["at"]).angle() - u.angle(), TAU)
				return Vector2(turn * circle["radius"] if turn < PI else 0.0, _slab(at.distance_to(circle["at"]), near, far))
			lay.call(PackedVector2Array([circle["at"] + u * near, circle["at"] + v * near, circle["at"] + v * far, circle["at"] + u * far]), spot)
		taken.append(Region.circle(circle["at"], far))
	for street in streets:
		var near := Roads.half(street) + Roads.KERB - 0.02 if Roads.half(street) > 0.0 else 0.0
		var far := Roads.corridor(street)
		var a: Vector2 = street["a"]
		var along := ((street["b"] as Vector2) - a).normalized()
		var across := along.orthogonal()
		var spot := func(at: Vector2) -> Vector2: return Vector2((at - a).dot(along), _slab(absf((at - a).dot(across)), near, far))
		if far > near + 0.2:
			for part in _lengths(street, rect):
				for side: float in [-1.0, 1.0]:
					lay.call(PackedVector2Array([part[0] + across * side * near, part[1] + across * side * near, part[1] + across * side * far, part[0] + across * side * far]), spot)
		taken.append(Roads.strip(street, maxf(far, Roads.half(street))))


## Whole slabs from the kerb to the plots.
func _slab(at: float, near: float, far: float) -> float:
	return (at - near) / (far - near) * maxf(1.0, roundf(far - near))


## Kerb stones along the edge of a block, lower where a drop is.
func _kerb(block: PackedVector2Array, rect: Rect2, drops: Array[Dictionary]) -> void:
	var inside := Roads.inset(block, Roads.KERB)
	for index in block.size():
		var next := (index + 1) % block.size()
		var a := block[index]
		var b := block[next]
		var span := Roads.within(rect, a, b)
		var length := a.distance_to(b)
		if (span.y - span.x) * length < 0.02:
			continue
		var along := (b - a) / length
		var out := along.orthogonal()
		var marks: Array[float] = [span.x * length, span.y * length]
		var here: Array[Vector2] = []
		for drop in drops:
			var at: float = (drop["at"] - a).dot(along)
			if absf((drop["at"] - a).dot(out)) > 0.6 or absf((drop["out"] as Vector2).dot(out)) < 0.9 or at < -drop["half"] - Roads.FLARE or at > length + drop["half"] + Roads.FLARE:
				continue
			here.append(Vector2(at, drop["half"]))
			for edge: float in [at - drop["half"] - Roads.FLARE, at - drop["half"], at + drop["half"], at + drop["half"] + Roads.FLARE]:
				if edge > marks[0] and edge < marks[1]:
					marks.append(edge)
		var count := int((span.y - span.x) * length / Roads.LONGEST)
		for part in range(1, count + 1):
			marks.append(lerpf(marks[0], marks[1], float(part) / (count + 1)))
		marks.sort()
		var normal := Vector3(out.x, 0.0, out.y)
		for part in marks.size() - 1:
			if marks[part + 1] - marks[part] < 0.01:
				continue
			var feet: Array[Vector3] = []
			var tops: Array[Vector3] = []
			var backs: Array[Vector3] = []
			for at: float in [marks[part], marks[part + 1]]:
				var high := 1.0
				for drop in here:
					high = minf(high, clampf((absf(at - drop.x) - drop.y) / Roads.FLARE, 0.0, 1.0))
				var top := low + 0.02 + (rise - 0.02) * high if rise > 0.0 else Roads.TOP
				feet.append(point(a + along * at, low - 0.05))
				tops.append(point(a + along * at, top))
				backs.append(point(inside[index].lerp(inside[next], at / length), top))
			if rise > 0.0:
				stone.quad(feet[0], feet[1], tops[1], tops[0], normal, kerb_color)
			stone.quad(tops[0], tops[1], backs[1], backs[0], Vector3.UP, kerb_color)


## The slopes behind dropped kerbs. Returns the ground they take.
func _ramps(drops: Array[Dictionary]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if rise <= 0.0:
		return out
	for drop in drops:
		var into: Vector2 = drop["out"]
		var side := into.orthogonal()
		var wide: float = drop["half"]
		var front: Vector2 = drop["at"] + into * Roads.KERB
		var back := front + into * Roads.SLOPE
		var down := low + 0.02
		for sign: float in [-1.0, 1.0]:
			var corner := side * sign * wide
			var end := side * sign * (wide + Roads.FLARE)
			stone.triangle(point(front + end, Roads.TOP), point(front + corner, down), point(back + corner, Roads.TOP), Vector3.UP, kerb_color)
			stone.triangle(point(front + end, Roads.TOP), point(back + corner, Roads.TOP), point(back + end, Roads.TOP), Vector3.UP, kerb_color)
		stone.quad(point(front - side * wide, down), point(front + side * wide, down), point(back + side * wide, Roads.TOP), point(back - side * wide, Roads.TOP), Vector3.UP, drop.get("color", kerb_color))
		var whole := side * (wide + Roads.FLARE)
		out.append(PackedVector2Array([front - whole, front + whole, back + whole, back - whole]))
	return out


## One tile's quarters of a flyover: its road, slab and walls, with collision in `body`. `concrete` casts its shadow.
func flyover(fly: Dictionary, concrete: RefCounted, body: StaticBody3D) -> void:
	var flat: float = fly["half"] + Roads.FLY_FLAT
	for end: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			var along: Vector2 = fly["along"] * end
			var out: Vector2 = fly["along"].orthogonal() * side
			if not area.rect.has_point(fly["at"] + along * 10.0 + out):
				continue
			var spot := func(away: float, across: float, sink: float) -> Vector3:
				var at: Vector2 = fly["at"] + along * away + out * across
				return Vector3(at.x, Roads.fly_height(area, fly, end, away) - sink, at.y)
			var foot := func(away: float, across: float) -> Vector3:
				return point(fly["at"] + along * away + out * across, low - 0.05)
			var marks: Array[float] = [0.0, flat * 0.5, flat]
			var steps := int(Roads.FLY_RAMP / Roads.LONGEST)
			for step in range(1, steps + 1):
				marks.append(flat + Roads.FLY_RAMP * step / steps)
			for index in marks.size() - 1:
				var a := marks[index]
				var b := marks[index + 1]
				_face(road, spot.call(a, 0.0, 0.0), spot.call(b, 0.0, 0.0), spot.call(b, Roads.FLY, 0.0), spot.call(a, Roads.FLY, 0.0), Vector3.UP)
				# What lies below keeps the sun off the crossing.
				concrete.quad(spot.call(a, 0.0, 0.03), spot.call(b, 0.0, 0.03), spot.call(b, Roads.FLY, 0.03), spot.call(a, Roads.FLY, 0.03), Vector3.UP, kerb_color)
				if index < 2:
					concrete.quad(spot.call(a, 0.0, Roads.FLY_SLAB), spot.call(b, 0.0, Roads.FLY_SLAB), spot.call(b, Roads.FLY, Roads.FLY_SLAB), spot.call(a, Roads.FLY, Roads.FLY_SLAB), Vector3.DOWN, kerb_color)
				else:
					concrete.quad(foot.call(a, Roads.FLY - 0.05), foot.call(b, Roads.FLY - 0.05), spot.call(b, Roads.FLY - 0.05, 0.0), spot.call(a, Roads.FLY - 0.05, 0.0), Vector3(out.x, 0.0, out.y), kerb_color)
				for line: Array in [[0.07, 0.18, Color("d8a63c")], [Roads.FLY - 0.75, Roads.FLY - 0.62, Color(0.93, 0.9, 0.76)]]:
					stone.quad(spot.call(a, line[0], -0.02), spot.call(b, line[0], -0.02), spot.call(b, line[1], -0.02), spot.call(a, line[1], -0.02), Vector3.UP, line[2])
			concrete.quad(foot.call(flat, 0.0), foot.call(flat, Roads.FLY), spot.call(flat, Roads.FLY, 0.0), spot.call(flat, 0.0, 0.0), Vector3(-along.x, 0.0, -along.y), kerb_color)
			for part: Array in [[0.0, flat, true], [flat, flat + Roads.FLY_RAMP, false]]:
				var points := PackedVector3Array()
				for across: float in [0.0, Roads.FLY]:
					for away: float in [part[0], part[1]]:
						points.append(spot.call(away, across, 0.0))
						points.append(spot.call(away, across, Roads.FLY_SLAB) if part[2] else foot.call(away, across) + Vector3.DOWN * 0.3)
				var shape := ConvexPolygonShape3D.new()
				shape.points = points
				var collision := CollisionShape3D.new()
				collision.shape = shape
				body.add_child(collision)


## Four corners as two triangles that face `normal`.
static func _face(to: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	to.append_array([a, c, b, a, d, c] if (b - a).cross(c - a).dot(normal) > 0.0 else [a, b, c, a, c, d])
