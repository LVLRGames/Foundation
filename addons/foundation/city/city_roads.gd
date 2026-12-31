extends RefCounted

## What the streets of an area measure, and the ground they take. city_paving.gd builds them.
##
## A street is a Dictionary with "a" and "b". "half" is half the width of its carriageway, "walk" the width of
## the pavement on each side and "past" how far it goes on beyond both ends. "rounds" are the roundabouts of the
## tile and "ends" the turning circles of its dead ends: {"at", "radius", "walk"}. "one_way" is 1 or -1 where cars
## only go from "a" to "b" or back. The streets of an area without a region have one size.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")

## Pavements lie this far above the ground, and the road one step below them.
const TOP := 0.05
const STEP := 0.15
const KERB := 0.25
## Radius of the kerb at a corner.
const CORNER := 3.0
const TURN := 7.0
const ROUND_WALK := 2.2
## A dropped kerb slopes over this depth, and rises again over this length at both ends.
const SLOPE := 1.1
const FLARE := 0.9
const LONGEST := 4.0
## A flyover takes the inner lanes of a highway over a crossing: half its width, the height of its road above the
## crossing, how far the level part goes beyond the kerb of the street below, and the length of its ramps.
const FLY := 4.0
const FLY_RISE := 5.2
const FLY_FLAT := 7.8
const FLY_RAMP := 44.0
const FLY_SLAB := 0.6
## How far below the pavement the ground is taken away, and how far from its outer edge that starts: the
## ground slopes down over the length of one of its cells, which has to stay out of sight.
const CUT := 0.6
const MARGIN := 1.42


static func half(street: Dictionary) -> float:
	return street.get("half", Gen.ROAD_HALF_WIDTH)


static func walk(street: Dictionary) -> float:
	return street.get("walk", Gen.ROAD_VERGE)


## From the centre line to the plots.
static func corridor(street: Dictionary) -> float:
	return half(street) + walk(street)


## Height of the kerbs: none in periods without them.
static func step(area: Gen.AreaResult) -> float:
	return STEP if area.inputs.has("tile") and District.level().get("kerbs", true) else 0.0


## Height of the road above the ground.
static func level(area: Gen.AreaResult) -> float:
	return TOP - step(area)


static func strip(street: Dictionary, reach: float) -> PackedVector2Array:
	var along: Vector2 = (street["b"] - street["a"]).normalized()
	var past: float = street.get("past", Gen.ROAD_HALF_WIDTH)
	var a: Vector2 = street["a"] - along * past
	var b: Vector2 = street["b"] + along * past
	var side := along.orthogonal() * reach
	return PackedVector2Array([a - side, a + side, b + side, b - side])


## Where the streets of a tile widen into circles: {"at", "radius", "walk"}.
static func circles(streets: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if streets.is_empty():
		return out
	for spot: Vector2 in streets[0].get("rounds", []):
		out.append({"at": spot, "radius": Region.ROUND, "walk": ROUND_WALK})
	out.append_array(streets[0].get("ends", []))
	return out


static func nearest(streets: Array[Dictionary], at: Vector2) -> Dictionary:
	var best := {}
	var near := INF
	for street in streets:
		var distance := Geometry2D.get_closest_point_to_segment(at, street["a"], street["b"]).distance_to(at)
		if distance < near:
			near = distance
			best = street
	return best


## How far the nearest carriageway is from a point in a direction, or INF.
static func reach(streets: Array[Dictionary], from: Vector2, toward: Vector2) -> float:
	var best := INF
	for polygon in carriageways(streets):
		for index in polygon.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(from, from + toward * 30.0, polygon[index - 1], polygon[index])
			if hit != null:
				best = minf(best, from.distance_to(hit))
	return best


## The carriageways, `extra` wider on each side.
static func carriageways(streets: Array[Dictionary], extra := 0.0) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for street in streets:
		# A footpath has none.
		if half(street) > 0.0:
			out.append(strip(street, half(street) + extra))
	for circle in circles(streets):
		out.append(Region.circle(circle["at"], circle["radius"] + extra))
	return out


## Everything that belongs to the streets, up to the plots.
static func corridors(streets: Array[Dictionary]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for street in streets:
		out.append(strip(street, corridor(street)))
	for circle in circles(streets):
		out.append(Region.circle(circle["at"], circle["radius"] + circle["walk"]))
	return out


## Height of the road of a flyover, `away` metres from its middle towards one of its `end`s.
static func fly_height(area: Gen.AreaResult, fly: Dictionary, end: float, away: float) -> float:
	var flat: float = fly["half"] + FLY_FLAT
	var foot: Vector2 = fly["at"] + fly["along"] * end * (flat + FLY_RAMP)
	var rect := area.rect
	return lerpf(Gen.terrain_height(area, fly["at"]) + FLY_RISE, Gen.terrain_height(area, foot.clamp(rect.position, rect.end)) + level(area) + 0.02, clampf((away - flat) / FLY_RAMP, 0.0, 1.0))


# --- Ground

## What lies over every corner of the terrain grid: 2 for a road, 1 for the inner part of a pavement, else 0.
static func cover(area: Gen.AreaResult, streets: Array[Dictionary]) -> PackedByteArray:
	var terrain := area.terrain
	var size := terrain.grid_cells + Vector2i.ONE
	var out := PackedByteArray()
	out.resize(size.x * size.y)
	var road := 2 if step(area) > 0.0 else 1
	var shapes: Array[Dictionary] = circles(streets)
	for street in streets:
		shapes.append({"a": street["a"], "b": street["b"], "radius": half(street), "walk": walk(street), "past": street.get("past", Gen.ROAD_HALF_WIDTH)})
	for shape in shapes:
		var a: Vector2 = shape.get("a", shape.get("at"))
		var b: Vector2 = shape.get("b", a)
		var along := (b - a).normalized()
		var length := a.distance_to(b)
		var radius: float = shape["radius"]
		var wide: float = radius + shape["walk"] - MARGIN
		var past: float = shape.get("past", 0.0)
		var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(maxf(radius, wide) + minf(past, 2.0))
		var first := Vector2i(((bounds.position - area.terrain_origin) / terrain.cell_size).ceil()).clamp(Vector2i.ZERO, terrain.grid_cells)
		var last := Vector2i(((bounds.end - area.terrain_origin) / terrain.cell_size).floor()).clamp(Vector2i.ZERO, terrain.grid_cells)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var from := area.terrain_origin + Vector2(x, y) * terrain.cell_size - a
				var away := from.length()
				if along != Vector2.ZERO:
					var t := from.dot(along)
					if t < -past or t > length + past:
						continue
					away = absf(from.cross(along))
				var index := y * size.x + x
				if road == 2 and away < radius:
					out[index] = 2
				elif away < wide:
					out[index] = maxi(out[index], 1)
	return out


# --- Shapes

static func box(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


## Polygons without the parts that lie in any of the blockers. Never makes a hole: a blocker that would is
## reached by a cut.
static func without(parts: Array[PackedVector2Array], blockers: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	for blocker in blockers:
		var bounds := FoundationBlockRecord._bounds_for_boundary(blocker)
		var rest: Array[PackedVector2Array] = []
		for part in parts:
			if not bounds.intersects(FoundationBlockRecord._bounds_for_boundary(part)):
				rest.append(part)
				continue
			var pieces := Geometry2D.clip_polygons(part, blocker)
			if pieces.any(Geometry2D.is_polygon_clockwise):
				var middle := bounds.get_center().x
				pieces = []
				for side: Rect2 in [Rect2(middle - 2000.0, -1e5, 2000.0, 2e5), Rect2(middle, -1e5, 2000.0, 2e5)]:
					for piece in Geometry2D.intersect_polygons(part, box(side)):
						pieces.append_array(Geometry2D.clip_polygons(piece, blocker))
			rest.append_array(pieces)
		parts = rest
	return parts


## The ground between the streets, with a kerb all round: {"sharp", "round"}, before and after rounding corners.
static func blocks(rect: Rect2, streets: Array[Dictionary]) -> Dictionary:
	var sharp := without([box(rect.grow(20.0))], carriageways(streets))
	var rounded: Array[PackedVector2Array] = []
	# Offsets are rounded to a quarter of a unit, so work in eighths of a metre.
	var fine := Transform2D.IDENTITY.scaled(Vector2.ONE * 8.0)
	for part in sharp:
		for core in Geometry2D.offset_polygon(fine * part, -CORNER * 8.0, Geometry2D.JOIN_MITER):
			for whole in Geometry2D.offset_polygon(core, CORNER * 8.0, Geometry2D.JOIN_ROUND):
				if not Geometry2D.is_polygon_clockwise(whole):
					rounded.append(_tidy(fine.affine_inverse() * whole))
	return {"sharp": sharp, "round": rounded}


## Leaves out points that lie on top of each other or on a straight line.
static func _tidy(polygon: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for index in polygon.size():
		var before := out[-1] if not out.is_empty() else polygon[-1]
		var here := polygon[index]
		var after := polygon[(index + 1) % polygon.size()]
		if here.distance_to(before) > 0.05 and absf((here - before).normalized().cross((after - here).normalized())) > 0.001:
			out.append(here)
	return out


## Every corner moved inwards by `width`.
static func inset(polygon: PackedVector2Array, width: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for index in polygon.size():
		var before := -(polygon[index] - polygon[index - 1]).normalized().orthogonal()
		var after := -(polygon[(index + 1) % polygon.size()] - polygon[index]).normalized().orthogonal()
		var middle := (before + after).normalized()
		out.append(polygon[index] + middle * width / maxf(middle.dot(before), 0.4))
	return out


## The part of a line inside a rectangle, as shares of its length; empty when x > y.
static func within(rect: Rect2, a: Vector2, b: Vector2) -> Vector2:
	var span := Vector2(0.0, 1.0)
	for axis in 2:
		var run := b[axis] - a[axis]
		if absf(run) < 1e-6:
			if a[axis] < rect.position[axis] or a[axis] > rect.end[axis]:
				return Vector2(1.0, 0.0)
			continue
		var from := (rect.position[axis] - a[axis]) / run
		var to := (rect.end[axis] - a[axis]) / run
		span = Vector2(maxf(span.x, minf(from, to)), minf(span.y, maxf(from, to)))
	return span
