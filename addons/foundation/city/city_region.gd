extends RefCounted

## The facts every tile of a streamed city agrees on: its size, districts, ground height, streets
## and their names, and the scenery that closes it in. Everything follows from the seed and a world
## position, so tiles can be made in any order, on any thread, and still meet at their edges.
##
## A tile is a 256 m square. Avenues run along tile edges and are shared by both sides; local
## streets run inside. A tile is one district block, as in most cities where big roads divide
## neighbourhoods.

const Services = preload("res://addons/foundation/city/city_services.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Ramparts = preload("res://addons/foundation/city/city_ramparts.gd")

const TILE := 256.0
const STEP := 64.0
## The town wall stands this far from the middle of the street that runs along it, and the castle this high.
const RAMPART := 7.8
const HILL := 18.0

const COMMERCIAL := District.COMMERCIAL
const ADMINISTRATIVE := District.ADMINISTRATIVE
const RESIDENTIAL := District.RESIDENTIAL
const INDUSTRIAL := District.INDUSTRIAL
## Outside the city.
const WILD := &"wild"

const MOUNTAINS := &"mountains"
const CLIFFS := &"cliffs"
const FOREST := &"forest"
const BORDERS: Array[StringName] = [MOUNTAINS, FOREST, CLIFFS]

const YEAR_NOW := 2025
## Distance between city centres when the city never ends, in tiles.
const CENTER_SPACING := 11
## Scenery starts to rise this far beyond the outermost road, and nobody gets further than the wall.
const FOOT := 9.0
## Metres of woodland between the last street and the foot of the cliffs, and to the line nobody gets past.
const WOODS := 64.0
const WALL := 68.0
## Water level of the sea and the river, between two steps of the terrain so they never lie in one plane, and the level of the streets beside them.
const SEA := 2.9
const QUAY := 5.0
## Half the width of the river between its walls, and from its middle to the streets along both banks.
const RIVER := 12.0
const BANK := 21.0
## Behind a quay wall the ground starts this much further back, below the paving.
const BEHIND := 1.4
## How far the sea reaches past the wall that stops everyone: swimmers and piers go this far.
const OFFSHORE := 90.0
## Outer radius of the carriageway of a roundabout.
const ROUND := 14.0
## Half the width of the carriageway and the width of each pavement, by kind of street. District.LEVELS has
## those of other periods. A path is for walking only, and only towns of the Old West have a main street.
const WIDTHS := {&"main": Vector2(6.2, 2.8), &"highway": Vector2(7.7, 2.8), &"avenue": Vector2(6.2, 2.8), &"street": Vector2(3.5, 2.2), &"lane": Vector2(2.4, 2.0), &"path": Vector2(0.0, 1.2)}

## Districts with dead ends.
const CLOSES: Array[StringName] = [&"suburb", &"gated", &"wealthy", &"trailer", &"projects"]

const AVENUES: PackedStringArray = [
	"Lincoln", "Harbor", "Franklin", "Mercer", "Union", "Grant", "Bishop", "Station", "Marshall", "College",
	"Madison", "Foundry", "Hamilton", "Prospect", "Carver", "Liberty", "Monroe", "Fairfax", "Garfield", "Lexington",
	"Commerce", "Jefferson", "Granville", "Pioneer", "Sheridan", "Douglas", "Exchange", "Wellington", "Summit", "Kingsley",
	"Ashland", "Broad", "Clinton", "Delaware", "Empire", "Fulton", "Hudson", "Quincy", "Tremont", "Vernon",
]
const STREETS: PackedStringArray = [
	"Maple", "Oak", "Elm", "Cedar", "Birch", "Willow", "Chestnut", "Walnut", "Spruce", "Juniper",
	"Hawthorn", "Laurel", "Magnolia", "Poplar", "Sycamore", "Linden", "Hazel", "Aspen", "Alder", "Cypress",
	"Rowan", "Beech", "Hickory", "Mulberry", "Dogwood", "Redwood", "Acacia", "Holly", "Ivy", "Orchard",
	"Clover", "Fern", "Heather", "Primrose", "Rosewood", "Sage", "Thistle", "Violet", "Wisteria", "Larch",
]
const LANES: PackedStringArray = [
	"Miller's", "Weaver's", "Baker's", "Fox", "Heron", "Sparrow", "Quarry", "Brook", "Meadow", "Chapel",
	"Cooper's", "Mason's", "Swan", "Lark", "Badger", "Garden", "Mill", "Well", "Bridge", "Tanner's",
	"Robin", "Pond", "Hill", "Stable", "Ferry", "Potter's", "Falcon", "Market", "Windmill", "Shepherd's",
]

var seed := 1337
## City radius in tiles, or 0 for a city without end.
var radius := 3
var border := MOUNTAINS

## Where the sea lies from the city centre and on which side of it the river passes; zero without water.
var sea := Vector2i.ZERO
var river := Vector2i.ZERO
## Ends of the city's sides that face the sea, and those near each tile.
## The wall of a town that has one, see city_ramparts.gd, in one of the makes of its kit. The castle has the
## "tile", the middle "at", the way "out" that its front faces, its own "pieces" and "make".
var ramparts: Array[Dictionary] = []
var make := ""
var castle := {}

## Tiles at the edge that lie outside the town wall.
var _outside: Dictionary = {}
var _shore: Array[PackedVector2Array] = []
var _near_shore: Dictionary = {}
var _bends := PackedFloat32Array()
## Tiles of the city within two tiles of those outside it.
var _outskirts: Dictionary = {}
var _needs: Dictionary = {}
## Tiles where the hills are low, because something as large as a stadium stands there.
var _level: Array[Vector2i] = []
var _foot := PackedVector2Array()
var _limit := PackedVector2Array()
var _quays: Array[Array] = []
## District of every tile of a city with an end.
var _districts: Dictionary = {}
var _noise := FastNoiseLite.new()
var _peaks := FastNoiseLite.new()
var _avenues := PackedStringArray()
var _streets := PackedStringArray()


func _init(p_seed := 1337, p_radius := 3, p_border: StringName = &"") -> void:
	seed = p_seed
	radius = maxi(p_radius, 0)
	border = p_border if p_border in BORDERS else BORDERS[posmod(seed, BORDERS.size())]
	_noise.seed = FoundationSeed.derive(seed, &"city_ground")
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.004
	_noise.fractal_octaves = 2
	_peaks.seed = FoundationSeed.derive(seed, &"city_peaks")
	_peaks.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_peaks.frequency = 0.011
	_peaks.fractal_octaves = 3
	_avenues = _shuffled(AVENUES, &"city_avenues")
	_streets = _shuffled(STREETS, &"city_streets")
	# Taking turns through each list puts every district on the map before any comes twice.
	var turns: Dictionary = {}
	for tile in city_tiles():
		var list := _choices(tile)
		var turn: int = turns.get(list, 0)
		turns[list] = turn + 1
		_districts[tile] = list[turn % list.size()]
	for y in range(-radius - 2, radius + 3) if radius > 0 else []:
		for x in range(-radius - 2, radius + 3):
			var near: Array[Rect2] = []
			for tile in city_tiles() if not is_city(Vector2i(x, y)) else []:
				# Those behind another tile are never the nearest.
				if maxi(absi(tile.x - x), absi(tile.y - y)) <= 2 and not (is_city(tile + Vector2i(signi(x - tile.x), 0)) and is_city(tile + Vector2i(0, signi(y - tile.y)))):
					near.append(tile_rect(tile))
			_outskirts[Vector2i(x, y)] = near
	if radius >= 2:
		_lay_water()
	if radius > 0 and District.level().get("town_wall", false):
		for tile in city_tiles():
			if district(tile) in District.OUTSIDE and not has_river(tile) and [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT].any(func(way: Vector2i) -> bool: return not is_city(tile + way)):
				_outside[tile] = true
	if radius > 0:
		_limit = _find_limit()
		var walled: bool = District.level().get("town_wall", false)
		if walled:
			_find_castle()
		_needs = Services.share_out(self)
		if not castle.is_empty():
			_needs.get_or_add(castle["tile"], []).push_front(&"castle")
		_level.assign(_needs.keys().filter(func(tile: Vector2i) -> bool: return _has_large_site(tile)))
		if walled:
			_build_wall()


func rng_for(key: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = FoundationSeed.derive(seed, StringName(key))
	return rng


func _shuffled(names: PackedStringArray, key: String) -> PackedStringArray:
	var rng := rng_for(key)
	var out := names.duplicate()
	for index in range(out.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var name := out[index]
		out[index] = out[other]
		out[other] = name
	return out


# --- River and sea

## The river runs past the centre to the sea; the town hall is on the other side of the centre, industry
## at the mouth. Everything here is a function of the seed, like the rest of the city.
func _lay_water() -> void:
	var turn := posmod(hash([seed, center_near(Vector2.ZERO)]), 4)
	var around: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
	sea = around[(turn + 1) % 4]
	river = around[(turn + 2) % 4]
	# Sideways place of the river every 64 m, from far inland to the last street.
	var rng := rng_for("city_river")
	var phases := [rng.randf() * TAU, rng.randf() * TAU]
	for index in 4 * (radius * 2 + 9):
		_bends.append(34.0 * sin(index * STEP / 190.0 + phases[0]) + 14.0 * sin(index * STEP / 83.0 + phases[1]))
	for tile in city_tiles():
		for side in around:
			var middle := tile_rect(tile).get_center() + Vector2(side) * TILE * 0.5
			if not is_city(tile + side) and _bearing(middle) < deg_to_rad(50.0):
				var half := Vector2(side).orthogonal() * TILE * 0.5
				_shore.append(PackedVector2Array([middle - half, middle + half]))
	for y in range(-radius - 2, radius + 3):
		for x in range(-radius - 2, radius + 3):
			var rect := tile_rect(Vector2i(x, y)).grow(100.0)
			var near := _shore.filter(func(line: PackedVector2Array) -> bool: return rect.intersects(Rect2(line[0], Vector2.ZERO).expand(line[1]).grow(0.1)))
			if not near.is_empty():
				_near_shore[Vector2i(x, y)] = near
	# The harbour belongs at the mouth of the river and seaside homes at the beach; whoever has the place
	# moves to where they were.
	var sands := city_tiles().filter(func(tile: Vector2i) -> bool: return not is_city(tile + sea) and beach(tile_rect(tile).get_center()) > 0.5 and _bearing(tile_rect(tile).get_center()) < deg_to_rad(46.0))
	for wanted: Array in [[&"docks", [river + sea * radius_at_river()], District.WORKING], [&"seaside", sands, District.OUTER]]:
		var from := city_tiles().filter(func(tile: Vector2i) -> bool: return _districts[tile] == wanted[0])
		var to: Array = wanted[1].filter(func(tile: Vector2i) -> bool: return _choices(tile) == wanted[2])
		if not from.is_empty() and not to.is_empty() and not _districts[to[0]] == wanted[0]:
			_districts[from[0]] = _districts[to[0]]
			_districts[to[0]] = wanted[0]
	# Nothing grows in salt wind: the fields change places with the quarter furthest from the sea.
	var inland := city_tiles().filter(func(tile: Vector2i) -> bool: return _choices(tile) == District.OUTER and not has_river(tile))
	inland.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return [-Vector2(a).dot(sea), a] > [-Vector2(b).dot(sea), b])
	var farms := city_tiles().filter(func(tile: Vector2i) -> bool: return _districts[tile] == &"country")
	for index in mini(farms.size(), inland.size()):
		var other: StringName = _districts[inland[index]]
		_districts[farms[index]] = other
		_districts[inland[index]] = &"country"


## Angle between the direction of the sea and a point, seen from the centre.
func _bearing(point: Vector2) -> float:
	return absf(Vector2(sea).angle_to(point - Vector2.ONE * TILE * 0.5))


## Metres along the river from the middle of the city towards the sea, and metres sideways from the middle of
## its row of tiles.
func _along_river(point: Vector2) -> Vector2:
	var from := point - (Vector2.ONE * 0.5 + Vector2(river)) * TILE
	return Vector2(from.dot(sea), from.dot(river))


func _bend(along: float) -> float:
	var at := (minf(along, (radius_at_river() + 0.5) * TILE) + (radius + 6.5) * TILE) / STEP
	var index := clampi(floori(at), 0, _bends.size() - 2)
	return lerpf(_bends[index], _bends[index + 1], clampf(at - index, 0.0, 1.0))


## Tiles from the centre to the end of the row the river follows.
func radius_at_river() -> int:
	var count := 0
	while sea != Vector2i.ZERO and is_city(river + sea * (count + 1)):
		count += 1
	return count


## Metres sideways from the middle of the river, negative towards the centre of the city; INF without one.
func river_side(point: Vector2) -> float:
	if river == Vector2i.ZERO:
		return INF
	var at := _along_river(point)
	return at.y - _bend(at.x)


## The point so far along the river and to its side.
func river_point(along: float, side := 0.0) -> Vector2:
	return (Vector2.ONE * 0.5 + Vector2(river)) * TILE + Vector2(sea) * along + Vector2(river) * (_bend(along) + side)


## How far along the river a tile starts, in its row of tiles, or INF for the other tiles.
func river_start(tile: Vector2i) -> float:
	var row := tile - river
	return (row.x * sea.x + row.y * sea.y - 0.5) * TILE if river != Vector2i.ZERO and row.x * river.x + row.y * river.y == 0 else INF


## Whether the river flows through a tile.
func has_river(tile: Vector2i) -> bool:
	return river_start(tile) <= (radius_at_river() - 0.5) * TILE


## Whether part of a tile outside the city lies under the sea.
func has_sea(tile: Vector2i) -> bool:
	if sea == Vector2i.ZERO or is_city(tile):
		return false
	var rect := tile_rect(tile)
	return [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)].any(func(corner: Vector2) -> bool: return _bearing(corner) < deg_to_rad(58.0))


## 1 on the open sea, 0 where the mountains stand.
func _sea_share(point: Vector2) -> float:
	return 1.0 - smoothstep(deg_to_rad(46.0), deg_to_rad(58.0), _bearing(point)) if sea != Vector2i.ZERO else 0.0


## 1 where the shore is a beach, 0 where it is a quay. The beach is on the side away from the river.
func beach(point: Vector2) -> float:
	return smoothstep(TILE * 0.75, TILE * 0.95, -(point - Vector2.ONE * TILE * 0.5).dot(river))


## Metres to the nearest street end of the shore, from inside the city.
func _to_shore(point: Vector2) -> float:
	var best := INF
	for line: PackedVector2Array in _near_shore.get(tile_at(point), []):
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, line[0], line[1]).distance_to(point))
	return best


## Height of the ground with the river bed cut into it. height_at() is the level of the streets, which
## cross the river on bridges.
func bed_at(point: Vector2) -> float:
	var side := absf(river_side(point))
	if side > RIVER + BEHIND or _along_river(point).x > (radius_at_river() + 0.5) * TILE + FOOT + BEHIND:
		return height_at(point)
	return 0.4 + 0.5 * smoothstep(2.0, RIVER, side)


func is_water(point: Vector2) -> bool:
	return sea != Vector2i.ZERO and (absf(river_side(point)) < RIVER and _along_river(point).x < (radius_at_river() + 0.5) * TILE + FOOT + 1.0 or not is_city(tile_at(point)) and height_at(point) < SEA)


## Bridges in or at the edges of a tile: {"at", "across", "along", "kind"}, where "across" leads from bank to
## bank. Avenues always cross, and so does every second of the streets between them.
func bridges(tile: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var from := river_start(tile)
	# The first tile of the sea has the outer half of the last bridge.
	if from > (radius_at_river() + 0.5) * TILE:
		return out
	for step in 3:
		var beside := tile + sea * (step - 1)
		if is_city(tile) and (step != 1 or _crosses(tile)) or step != 1 and is_city(beside):
			var at := river_point(from + step * TILE * 0.5)
			var kind := &"street" if step == 1 else &"highway" if _is_highway(sea.x != 0, roundi((at.x if sea.x != 0 else at.y) / TILE)) else &"avenue"
			out.append({"at": at, "across": Vector2(river), "along": Vector2(sea), "kind": kind})
	return out


func _crosses(tile: Vector2i) -> bool:
	return posmod(roundi(river_start(tile) / TILE - 0.5), 2) == 0


func _outline(tiles: Array[Vector2i]) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for tile in tiles:
		var rect := tile_rect(tile)
		var square := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
		outline = square if outline.is_empty() else Geometry2D.merge_polygons(outline, square)[0]
	return outline


## The castle stands on a hill of its own in the quarter of the rich, at the edge of the town, and looks at its middle.
func _find_castle() -> void:
	var best := INF
	for tile in city_tiles():
		if zone(tile) != RESIDENTIAL or not has_room(tile) or has_sea(tile) or District.DISTRICTS[district(tile)].has("wall") or district(tile) in District.OUTSIDE:
			continue
		var cost := (0.0 if district(tile) == &"wealthy" else 10.0) - Vector2(tile).length()
		if cost < best:
			best = cost
			castle = {"tile": tile}
	if castle.is_empty():
		return
	var tile: Vector2i = castle["tile"]
	# Its block lies between two avenues and the two streets that _grid() puts on the sides away from the middle.
	var middle := Vector2(159.3 if tile.x < 0 else 96.7, 159.3 if tile.y < 0 else 96.7)
	castle["at"] = tile_rect(tile).position + middle
	castle["out"] = Vector2(-signf(tile.x), 0.0) if absi(tile.x) > absi(tile.y) else Vector2(0.0, 1.0 if tile.y < 0 else -1.0)
	var makes := Ramparts.MAKES.duplicate()
	makes.remove_at(posmod(seed, makes.size()))
	make = makes[0]
	castle["make"] = makes[1]
	castle["pieces"] = Ramparts.plan_castle(castle["at"], castle["out"])


## The town wall runs along the outermost street, and leaves farms and hovels at the edge outside.
func _build_wall() -> void:
	if make.is_empty():
		make = Ramparts.MAKES[posmod(seed, Ramparts.MAKES.size())]
	var inside: Array[Vector2i] = []
	inside.assign(city_tiles().filter(func(tile: Vector2i) -> bool: return not _outside.has(tile)))
	var line := Geometry2D.offset_polygon(_outline(inside), RAMPART, Geometry2D.JOIN_MITER)[0]
	var ways := PackedVector2Array()
	var seen: Dictionary = {}
	for index in line.size():
		var a := line[index]
		var b := line[(index + 1) % line.size()]
		var steps := maxi(1, int(a.distance_to(b) / 64.0))
		for step in steps + 1:
			var tile := tile_at(a.lerp(b, float(step) / steps))
			if seen.has([tile, index]):
				continue
			seen[[tile, index]] = true
			for street in _streets_of(tile):
				var crossing = Geometry2D.segment_intersects_segment(a, b, street["a"], street["b"])
				if crossing != null and not street.get("shut", false) and not Array(ways).any(func(way: Vector2) -> bool: return way.distance_to(crossing) < 2.0):
					ways.append(crossing)
	# It is open to the harbour and the river.
	ramparts = Ramparts.plan(line, ways, func(at: Vector2) -> bool: return absf(river_side(at)) < BANK + 4.0 or _to_shore(at) < 14.0 or (beyond(at) > 0.0 and _sea_share(at) > 0.0))


## How far one can go: through the woods to the foot of the mountains, and out onto the sea.
func _find_limit() -> PackedVector2Array:
	# Also finds the edge of the quays, which follows the same outline.
	var outline := _outline(city_tiles())
	_foot = Geometry2D.offset_polygon(outline, WOODS, Geometry2D.JOIN_ROUND)[0]
	var limit := Geometry2D.offset_polygon(outline, WALL, Geometry2D.JOIN_ROUND)[0]
	if sea == Vector2i.ZERO:
		return limit
	var edge := Geometry2D.offset_polygon(outline, FOOT, Geometry2D.JOIN_ROUND)[0]
	var from := edge[0]
	for index in edge.size():
		var to := edge[(index + 1) % edge.size()]
		var length := from.distance_to(to)
		if length < 2.6:
			continue
		var count := maxi(1, roundi(length / 4.0))
		var away := (to - from).orthogonal() / length
		if beyond((from + to) * 0.5 + away) < beyond((from + to) * 0.5 - away):
			away = -away
		for step in count:
			_quays.append([from.lerp(to, float(step) / count), from.lerp(to, float(step + 1) / count), away])
		from = to
	var middle := Vector2.ONE * TILE * 0.5
	var wedge := PackedVector2Array([middle, middle + Vector2(sea).rotated(deg_to_rad(-44.0)) * 9000.0, middle + Vector2(sea).rotated(deg_to_rad(44.0)) * 9000.0])
	return Geometry2D.merge_polygons(limit, Geometry2D.intersect_polygons(wedge, Geometry2D.offset_polygon(outline, OFFSHORE, Geometry2D.JOIN_MITER)[0])[0])[0]


## Sides of the city that face the sea: [from, to, direction of the sea].
func shore() -> Array[Array]:
	var out: Array[Array] = []
	for line in _shore:
		var away := (line[1] - line[0]).orthogonal().normalized()
		out.append([line[0], line[1], -away if is_city(tile_at((line[0] + line[1]) * 0.5 + away)) else away])
	return out


## The water's edge where the shore is a quay, in lengths of about 4 m: [from, to, direction of the water].
func shoreline() -> Array[Array]:
	return _quays


## The outer edge of the woods, where the cliffs stand.
func foot() -> PackedVector2Array:
	return _foot


## The line nobody gets past, or nothing when the city has no end.
func limit() -> PackedVector2Array:
	return _limit


# --- Tiles and districts

static func tile_at(point: Vector2) -> Vector2i:
	return Vector2i((point / TILE).floor())


static func tile_rect(tile: Vector2i) -> Rect2:
	return Rect2(Vector2(tile) * TILE, Vector2.ONE * TILE)


func is_city(tile: Vector2i) -> bool:
	return radius == 0 or Vector2(tile).length() <= float(radius) + 0.35


## Every tile of the city, nearest the centre first. Empty for a city without end.
func city_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if radius > 0 and is_city(Vector2i(x, y)):
				tiles.append(Vector2i(x, y))
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared() if a.length_squared() != b.length_squared() else a < b)
	return tiles


## Tile coordinates of the nearest city centre.
func center_near(at: Vector2) -> Vector2:
	if radius > 0:
		return Vector2.ZERO
	var home := Vector2i((at / float(CENTER_SPACING)).round())
	var best := Vector2.INF
	for y in range(home.y - 1, home.y + 2):
		for x in range(home.x - 1, home.x + 2):
			var spot := Vector2(x, y) * CENTER_SPACING
			if x != 0 or y != 0:
				spot += Vector2(posmod(hash([seed, x, y, 1]), 5) - 2, posmod(hash([seed, x, y, 2]), 5) - 2)
			if best == Vector2.INF or spot.distance_squared_to(at) < best.distance_squared_to(at):
				best = spot
	return best


func _reach() -> float:
	return float(radius) if radius > 0 else 5.0


## 1 in the centre, 0 at the edge of town.
func density(tile: Vector2i) -> float:
	return clampf(1.0 - (Vector2(tile) - center_near(tile)).length() / (_reach() + 0.5), 0.0, 1.0)


## One of the four kinds the district of a tile is planned as, or WILD.
func zone(tile: Vector2i) -> StringName:
	return District.DISTRICTS[district(tile)]["zone"] if is_city(tile) else WILD


func district(tile: Vector2i) -> StringName:
	if not is_city(tile):
		return WILD
	if _districts.has(tile):
		return _districts[tile]
	var list := _choices(tile)
	return list[posmod(hash([seed, tile.x, tile.y, "district"]), list.size())]


func label(tile: Vector2i) -> String:
	if not is_city(tile):
		return "City limits"
	if castle.get("tile") == tile:
		return "Castle hill"
	var title := District.label(district(tile))
	return title if _outside.has(tile) else title.replace("outside the wall", "under the wall")


## The districts that suit a tile.
func _choices(tile: Vector2i) -> Array[StringName]:
	var center := center_near(tile)
	var offset := Vector2(tile) - center
	var turn := posmod(hash([seed, center]), 4)
	if offset == Vector2.ZERO:
		return [COMMERCIAL]
	# The town hall quarter borders the centre on one side, industry fills a wedge on another.
	if offset == Vector2.from_angle(float(turn) * PI * 0.5).round():
		return [ADMINISTRATIVE]
	var bearing := absf(angle_difference(offset.angle(), float(turn) * PI * 0.5 + PI * 0.75))
	if offset.length() >= 1.4 and bearing < 0.62:
		return District.WORKING
	if offset.length() < 1.2:
		return District.BESIDE
	return District.INNER if offset.length() < 2.5 else District.OUTER


## What this tile has for the people of the city, see Services.NEEDS. Leaves out what the period does not know.
func needs(tile: Vector2i) -> Array:
	return _needs.get(tile, []).filter(func(need: StringName) -> bool: return not Services.title(need).is_empty())


## Whether a tile has whole blocks: no river, boulevard, roundabout or cathedral.
func has_room(tile: Vector2i, plain := true) -> bool:
	if has_river(tile) or tile == cathedral_tile():
		return false
	return not plain or not _diagonal(tile, 0) and not _diagonal(tile, 1) and roundabouts(tile).is_empty()


## The tile whose cathedral the whole city can see: beside the centre, in the oldest quarter if there is one.
func cathedral_tile() -> Vector2i:
	var best := Vector2i.ZERO
	for tile in city_tiles():
		if tile != Vector2i.ZERO and not has_river(tile) and zone(tile) == COMMERCIAL and (best == Vector2i.ZERO or district(tile) == &"historic") and district(best) != &"historic":
			best = tile
	return best


## Year of construction. The middle is oldest, but much of it has been rebuilt since.
func year_for(tile: Vector2i, id: StringName) -> int:
	var rng := rng_for("city_year:%s" % id)
	var core := density(tile)
	if rng.randf() < 0.18 + 0.3 * core:
		return rng.randi_range(1994, YEAR_NOW - 1)
	return clampi(roundi(lerpf(1978.0, 1908.0, core) + rng.randfn(0.0, 16.0)), 1880, 1993)


# --- Ground

## Metres from the city's outer edge, 0 inside it.
func beyond(point: Vector2) -> float:
	var tile := tile_at(point)
	if is_city(tile):
		return 0.0
	var best := TILE * 2.0
	for rect: Rect2 in _outskirts.get(tile, []):
		best = minf(best, point.distance_to(point.clamp(rect.position, rect.end)))
	return best


func height_at(point: Vector2) -> float:
	var height := _street_level(point)
	# Level ground for the middle of a roundabout.
	var spot := (point / (TILE * 0.5)).round() * TILE * 0.5
	var away := point.distance_to(spot)
	if away < ROUND * 2.5 and _is_round(spot):
		height = lerpf(_street_level(spot), height, smoothstep(ROUND + 2.0, ROUND * 2.5, away))
	var outside := beyond(point)
	if outside <= FOOT:
		return height
	outside -= FOOT
	var wild := height + _rise(point, outside + FOOT - WOODS) + 1.8 * _peaks.get_noise_2d(point.y, point.x) * smoothstep(0.0, 15.0, outside)
	if sea == Vector2i.ZERO:
		return wild
	# The river comes down through a valley.
	wild = lerpf(QUAY, wild, smoothstep(RIVER + 5.0, 95.0, absf(river_side(point))))
	var share := _sea_share(point)
	if share == 0.0:
		return wild
	var bed := 0.4 - 7.0 * smoothstep(60.0, 220.0, outside)
	var sand := beach(point)
	var shore := lerpf(bed, maxf(QUAY - outside * 0.085, bed), sand)
	return lerpf(wild, shore, share)


func _street_level(point: Vector2) -> float:
	var at := point / TILE - Vector2(0.5, 0.5)
	# Cities start on level ground; hills begin in the suburbs.
	var hills := smoothstep(0.7, _reach(), at.distance_to(center_near(at)))
	for tile in _level:
		var off := (at - Vector2(tile)).abs()
		hills *= smoothstep(0.5, 1.0, maxf(off.x, off.y))
	var height := 6.0 + _noise.get_noise_2d(point.x, point.y) * lerpf(1.2, 7.0, hills)
	if not castle.is_empty():
		height += _hill(point)
	if sea == Vector2i.ZERO:
		return height
	height = lerpf(QUAY, maxf(height, SEA + 1.2), smoothstep(BANK + 6.0, 110.0, absf(river_side(point))))
	return lerpf(QUAY, height, smoothstep(12.0, 95.0, _to_shore(point)))


## How far the castle's hill rises above the streets around it. A road climbs its front, see Places.castle(), and a dry
## moat runs round the wall, except at the back, where one can walk out of it.
func _hill(point: Vector2) -> float:
	var off: Vector2 = point - castle["at"]
	var out: Vector2 = castle["out"]
	var u := off.dot(out)
	var v := off.dot((-out).orthogonal())
	if maxf(absf(u), absf(v)) > 87.0:
		return 0.0
	var high := HILL * (1.0 - clampf((Vector2(u, v).distance_to(Vector2(clampf(u, -50.0, 50.0), clampf(v, -50.0, 50.0))) - 6.0) / 28.0, 0.0, 1.0))
	var climb := HILL * clampf((v + 76.0) / 70.0, 0.0, 1.0)
	high = lerpf(climb, high, smoothstep(0.0, 1.0, maxf((absf(u - 70.0) - 3.8) / 9.0, (v - 4.0) / 26.0)))
	if u > 40.0:
		high = maxf(high, HILL * (1.0 - smoothstep(5.0, 30.0 if v > 0.0 else 12.0, absf(v))) * clampf((82.5 - u) / 9.0, 0.0, 1.0))
	var ring := maxf(absf(u), absf(v))
	return high - 3.4 * smoothstep(48.6, 49.8, ring) * (1.0 - smoothstep(51.8, 53.0, ring)) * smoothstep(-38.0, -24.0, u)


func _rise(point: Vector2, distance: float) -> float:
	var wild := _peaks.get_noise_2d(point.x, point.y)
	match border:
		CLIFFS:
			return (30.0 + wild * 9.0) * smoothstep(0.0, 11.0, distance) + (12.0 + wild * 12.0) * smoothstep(20.0, 34.0 + wild * 8.0, distance)
		FOREST:
			return (7.0 + wild * 7.0) * smoothstep(4.0, 130.0, distance)
	return 12.0 * smoothstep(0.0, 9.0, distance) + (105.0 + wild * 75.0) * pow(smoothstep(0.0, 330.0, distance), 1.15) + wild * 9.0 * smoothstep(5.0, 40.0, distance)


# --- Streets

## Streets in and around a tile: {"key", "name", "a", "b", "avenue", "kind", ...} in world XZ; city_roads.gd
## describes the rest. A street with bends is several of these in a row with one name. The ends of local
## streets overshoot the avenues they meet, so the block extractor always finds the crossing.
func streets(tile: Vector2i) -> Array[Dictionary]:
	var out := _streets_of(tile)
	out.assign(out.filter(func(street: Dictionary) -> bool: return not street.get("shut", false)))
	var rounds := roundabouts(tile)
	var ends: Array[Dictionary] = []
	if not is_city(tile):
		# The street round the city turns its outer corner here.
		for corner: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
			if is_city(tile + corner) and not is_city(tile + Vector2i(corner.x, 0)) and not is_city(tile + Vector2i(0, corner.y)):
				var spot := tile_rect(tile).get_center() + Vector2(corner) * TILE * 0.5
				ends.append({"at": spot, "radius": width(&"avenue").x, "walk": width(&"avenue").y})
				if out.is_empty():
					out.append({"key": "corner", "name": "", "a": spot, "b": spot + Vector2(corner.x, 0) * 20.0, "avenue": true, "kind": &"avenue"})
	for street in out:
		if street.has("turn"):
			ends.append({"at": street["turn"], "radius": 7.0, "walk": width(street["kind"] if street["kind"] != &"path" else &"street").y})
		var wide := width(street["kind"])
		street.merge({"half": wide.x, "walk": wide.y, "past": 0.0 if street["key"] == "corner" else 30.0 if street["avenue"] else 1.0, "rounds": rounds, "ends": ends})
	return out


## Where a dead end would go on to the avenue behind a wall. Nothing but the blocks between streets knows of them.
func shut_streets(tile: Vector2i) -> Array[Dictionary]:
	return _streets_of(tile).filter(func(street: Dictionary) -> bool: return street.get("shut", false))


## Whether a tile lies outside the town wall.
func is_outside(tile: Vector2i) -> bool:
	return _outside.has(tile)


## The sides of a tile outside the town wall along which the wall runs: 0 is north, 1 east, 2 south, 3 west.
func wall_sides(tile: Vector2i) -> Array[int]:
	var out: Array[int] = []
	for side in 4 if _outside.has(tile) else 0:
		var next: Vector2i = tile + [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT][side]
		if is_city(next) and not _outside.has(next):
			out.append(side)
	return out


## Ground of a tile on which the town wall stands.
func wall_strips(tile: Vector2i) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var rect := tile_rect(tile)
	var wide := RAMPART + 4.4
	for side in wall_sides(tile):
		var strip: Rect2 = [Rect2(rect.position, Vector2(TILE, wide)), Rect2(rect.end.x - wide, rect.position.y, wide, TILE), Rect2(rect.position.x, rect.end.y - wide, TILE, wide), Rect2(rect.position, Vector2(wide, TILE))][side]
		out.append(PackedVector2Array([strip.position, Vector2(strip.end.x, strip.position.y), strip.end, Vector2(strip.position.x, strip.end.y)]))
	return out


## The sides of a tile whose avenue lies behind a wall.
func shut_sides(tile: Vector2i) -> Array[int]:
	var all: Array[int] = [0, 1, 2, 3]
	return all if is_walled(tile) else wall_sides(tile)


## Whether a fence or a wall stands all round a tile, with gates where its main street leaves.
func is_walled(tile: Vector2i) -> bool:
	return is_city(tile) and Kit.GROUPS.has(District.DISTRICTS[district(tile)].get("wall", &"")) and not has_river(tile) \
		and not _has_large_site(tile)


func _has_large_site(tile: Vector2i) -> bool:
	return needs(tile).any(func(need: StringName) -> bool: return Services.NEEDS[need].get("site", Vector2.ZERO).x > 40.0)


## The streets that doors and places of a tile may open to.
func open_streets(tile: Vector2i, among: Array[Dictionary]) -> Array[Dictionary]:
	var shut := shut_sides(tile).map(func(side: int) -> String: return "avenue_%d" % side)
	return among.filter(func(street: Dictionary) -> bool: return not street["key"] in shut) if not shut.is_empty() else among


## Flyovers at the corners of a tile, where a highway crosses another great street: {"at", "along", "half"}, with
## the way of the highway and half the width of the street below. None where a roundabout or a bridge is near.
func flyovers(tile: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for corner: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]:
		var line := tile + corner
		var around: Array[Vector2i] = [line, line - Vector2i.RIGHT, line - Vector2i.ONE, line - Vector2i.DOWN]
		var vertical := _is_highway(true, line.x)
		if not (vertical or _is_highway(false, line.y)) or not around.all(is_city) or _is_round(Vector2(line) * TILE) or posmod(hash([seed, line, "fly"]), 3) == 0 and not (vertical and _is_highway(false, line.y)):
			continue
		if vertical and river.y != 0 and around.any(has_river):
			vertical = false
		if not _is_highway(vertical, line.x if vertical else line.y) or not vertical and river.x != 0 and around.any(has_river):
			continue
		out.append({"at": Vector2(line) * TILE, "along": Vector2.DOWN if vertical else Vector2.RIGHT, "half": width(&"highway" if _is_highway(not vertical, line.y if vertical else line.x) else &"avenue").x})
	return out


## Half the carriageway and the width of the pavements, in the current period.
static func width(kind: StringName) -> Vector2:
	return District.level().get("streets", {}).get(kind, WIDTHS[kind])


## One avenue in five or so is a highway: a pair that crosses beside the centre, but none along the edge of town.
func _is_highway(vertical: bool, line: int) -> bool:
	if not District.level()["motor"] or radius == 1:
		return false
	var pick: int = [-1, 2][posmod(hash([seed, vertical, "highway"]), 2)]
	return line == pick if radius > 0 else posmod(line - pick, 5) == 0


## The one wide street that a town of the Old West grew along. It runs beside the river and not across it.
func _is_main(vertical: bool, line: int) -> bool:
	return line == 0 and radius > 0 and vertical == (river.y != 0) and District.level().get("streets", {}).has(&"main")


func _streets_of(tile: Vector2i) -> Array[Dictionary]:
	var rect := tile_rect(tile)
	var out: Array[Dictionary] = []
	var inside := is_city(tile)
	var walled := not shut_sides(tile).is_empty()
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var beside: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for side in 4:
		if not inside and not is_city(tile + beside[side]):
			continue
		var a := corners[side]
		var b := corners[(side + 1) % 4]
		var line := roundi((a.x if side % 2 == 1 else a.y) / TILE)
		var main := _is_main(side % 2 == 1, line)
		out.append({"key": "avenue_%d" % side, "name": "Main Street" if main else _line_name(side % 2 == 1, a.x if side % 2 == 1 else a.y), "a": a, "b": b, "avenue": true,
			"kind": &"main" if main else &"highway" if _is_highway(side % 2 == 1, line) else &"avenue"})
	if not inside:
		for side in 4:
			out.append_array(_way_out(tile, beside[side]))
		return out
	if has_river(tile):
		return out + _bank_streets(tile)
	var plan := _grid(tile)
	if needs(tile).any(func(need: StringName) -> bool: return not need in [&"town_hall", &"castle"] and Services.NEEDS[need].get("site", Vector2.ZERO).x > 40.0):
		# Blocks long and deep enough for a school or a stadium among the other plots.
		plan = {"x": [STEP * 2.0], "y": [STEP * 1.5, STEP * 3.0], "angle": 0.0, "closes": district(tile) in CLOSES}
	# Great diagonal avenues cut through the grid from corner to corner, and carry on in the next tile.
	for way in 2:
		if _diagonal(tile, way):
			var a := rect.position if way == 0 else Vector2(rect.end.x, rect.position.y)
			var b := rect.end if way == 0 else Vector2(rect.position.x, rect.end.y)
			var line := tile.x - tile.y if way == 0 else tile.x + tile.y
			out.append({"key": "diagonal_%d" % way, "name": _streets[posmod(line * 5 + way * 3 + 1, _streets.size())] + " Boulevard", "a": a, "b": b, "avenue": true, "kind": &"avenue"})
	if plan["angle"] == 0.0:
		for axis in 2:
			var offsets: Array = plan["x" if axis == 0 else "y"]
			for number in offsets.size():
				var at: float = (rect.position.x if axis == 0 else rect.position.y) + offsets[number]
				var side: bool = offsets.size() > 1 and offsets[number] != STEP * 2.0
				if walled and (side or district(tile) == &"military" and axis == 1):
					_lay(out, "street_%d_%d" % [axis, roundi(offsets[number])], _line_name(axis == 0, at), rect, axis, at, 0.0, &"lane", 0, true, true)
					continue
				_lay(out, "street_%d_%d" % [axis, roundi(offsets[number])], _line_name(axis == 0, at), rect, axis, at, plan.get("bend", 0.0) if offsets.size() > 1 else 0.0,
					plan.get("side", &"street") if side else &"street", (-1 if number == 0 else 1) if side and plan.get("side") == &"lane" else 0, side and plan.get("closes", false) and offsets[number] != STEP * 1.5)
		return out
	# An older neighbourhood with a grid of its own; its lanes end at the avenues.
	var number := 0
	for family in 2:
		var direction := Vector2.from_angle(plan["angle"] + float(family) * PI * 0.5)
		for k in range(-3, 4):
			var middle := rect.get_center() + direction.orthogonal() * float(k) * (STEP if family == 0 else STEP * 1.4)
			var ends := _clip(middle, direction, rect.grow(8.0))
			if ends.size() == 2 and ends[0].distance_to(ends[1]) > STEP * 1.5:
				var name := LANES[posmod(hash([seed, tile.x, tile.y]) + number * 7, LANES.size())] + (" Lane" if family == 0 else " Row")
				var one_way := (1 if posmod(k, 2) == 0 else -1) if family == 0 else 0
				out.append({"key": "lane_%d_%d" % [family, k], "name": name, "a": ends[0], "b": ends[1], "avenue": false, "kind": &"lane" if family == 0 else &"street", "one_way": one_way})
				number += 1
	return out


## On one side in three of the city, the street nearest the middle goes on through the woods to a barred tunnel.
func _way_out(tile: Vector2i, toward: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if border == FOREST or not is_city(tile + toward) or posmod(hash([seed, tile, "out"]), 3) != 0 or Kit.one_of(&"tunnel_gated", 0).is_empty():
		return out
	var away := -Vector2(toward)
	var edge := tile_rect(tile).get_center() + Vector2(toward) * TILE * 0.5
	var nearest := 90.0
	for street in _streets_of(tile + toward):
		var at := Geometry2D.get_closest_point_to_segment_uncapped(edge, street["a"], street["b"])
		var straight: bool = absf((street["b"] - street["a"] as Vector2).normalized().dot(away)) > 0.99
		if street["avenue"] or street.get("shut", false) or street["kind"] == &"path" or not straight or edge.distance_to(at) >= nearest:
			continue
		var end := edge + away * WOODS
		if _sea_share(end + at - edge) > 0.0 or absf(river_side(end + at - edge)) < BANK + 20.0:
			continue
		nearest = edge.distance_to(at)
		at = edge + (at - edge).slide(away)
		out = [{"key": "out_%d" % roundi(away.angle() * 2.0 / PI), "name": street["name"], "a": at - away * 8.0, "b": at + away * (WOODS + 1.0), "avenue": false, "kind": &"street", "one_way": 0}]
	return out


## One street of a square grid. `bend` is how far it swings out in the middle, in a smooth curve. `closed` makes
## two dead ends of it, each with a turning circle and a footpath on to the middle street. Behind a wall they begin
## at the middle street and end before the avenue.
func _lay(out: Array[Dictionary], key: String, name: String, rect: Rect2, axis: int, at: float, bend: float, kind: StringName, one_way: int, closed: bool, walled := false) -> void:
	var from := rect.position.y if axis == 0 else rect.position.x
	var stops: Array[float] = [-8.0, TILE + 8.0]
	if closed or bend != 0.0:
		stops = [-8.0, 28.0, 56.0, 84.0, 106.0, 128.0, 150.0, 172.0, 200.0, 228.0, TILE + 8.0]
	var points: Array[Vector2] = []
	for stop in stops:
		var away := at + bend * 0.5 * (1.0 - cos(TAU * clampf(stop / TILE, 0.0, 1.0)))
		points.append(Vector2(away, from + stop) if axis == 0 else Vector2(from + stop, away))
	for index in points.size() - 1:
		var walked := closed and not walled and index >= 3 and index < 7
		var street := {"key": key + ("" if index == int(walled) else "_%d_on" % index), "name": name, "a": points[index], "b": points[index + 1], "avenue": false,
			"kind": &"path" if walked else kind, "one_way": 0 if closed else one_way}
		if walled:
			street["shut"] = index == 0 or index == points.size() - 2
			if index == 1 or index == points.size() - 3:
				street["turn"] = points[index if index == 1 else index + 1]
		elif closed and index in [3, 6]:
			street["turn"] = points[index if index == 3 else index + 1]
		out.append(street)


## A street along each bank, and streets down to them from the avenues on both sides.
func _bank_streets(tile: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var from := river_start(tile)
	var vertical := river.x == 0
	for side: float in [-1.0, 1.0]:
		var name := "Quay Street" if side < 0.0 else "Embankment"
		for step in 4:
			var a := river_point(from + step * STEP, side * BANK)
			var b := river_point(from + (step + 1) * STEP, side * BANK)
			var run := (b - a).normalized() * 8.0
			out.append({"key": "bank_%d_%d%s" % [int(side), step, "_on" if step > 0 else ""], "name": name, "a": a - run if step == 0 else a, "b": b + run if step == 3 else b, "avenue": false, "kind": &"street"})
	var quarters := zone(tile) in [COMMERCIAL, RESIDENTIAL]
	for step in [1, 2, 3]:
		if step != 2 and not quarters:
			continue
		var along: float = from + step * STEP
		var middle := river_point(along)
		var name := _line_name(vertical, middle.x if vertical else middle.y)
		var bend := _bend(along)
		var out_from := river_point(along, -bend - TILE * 0.5 - 8.0)
		var out_to := river_point(along, -bend + TILE * 0.5 + 8.0)
		if step == 2 and _crosses(tile):
			out.append({"key": "cross_%d" % step, "name": name, "a": out_from, "b": out_to, "avenue": false, "kind": &"street"})
			continue
		out.append({"key": "cross_%d_0" % step, "name": name, "a": out_from, "b": river_point(along, -BANK + 1.0), "avenue": false, "kind": &"street"})
		out.append({"key": "cross_%d_on" % step, "name": name, "a": river_point(along, BANK - 1.0), "b": out_to, "avenue": false, "kind": &"street"})
	return out


## Whether a diagonal avenue runs through a tile: one line in four, for each of the two ways.
## Not between the fields, nor through a place with a wall round it, nor in a town with a main street.
func _diagonal(tile: Vector2i, way: int) -> bool:
	var line := tile.x - tile.y if way == 0 else tile.x + tile.y
	return is_city(tile) and not District.level().get("streets", {}).has(&"main") and not has_river(tile) and not _outside.has(tile) and district(tile) != &"country" and not District.DISTRICTS[district(tile)].has("wall") and posmod(line - 1 - 2 * posmod(hash([seed, way, "diagonal"]), 2), 4) == 0


## Centres of the roundabouts in and at the corners of a tile, where diagonal avenues meet other streets.
func roundabouts(tile: Vector2i) -> Array[Vector2]:
	var rect := tile_rect(tile)
	var out: Array[Vector2] = []
	for spot: Vector2 in [rect.get_center(), rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		if _is_round(spot):
			out.append(spot)
	return out


## Whether a roundabout has its centre at a point halfway or at the corner of tiles.
func _is_round(spot: Vector2) -> bool:
	var half := Vector2i((spot / (TILE * 0.5)).round())
	if posmod(half.x, 2) != posmod(half.y, 2):
		return false
	var tile := tile_at(spot)
	if posmod(half.x, 2) == 1:
		return _diagonal(tile, 0) or _diagonal(tile, 1)
	var around: Array[Vector2i] = [tile, tile - Vector2i.RIGHT, tile - Vector2i.ONE, tile - Vector2i.DOWN]
	return around.all(func(near: Vector2i) -> bool: return is_city(near) and not _outside.has(near)) and (_diagonal(tile, 0) or _diagonal(tile - Vector2i.ONE, 0) or _diagonal(tile - Vector2i.RIGHT, 1) or _diagonal(tile - Vector2i.DOWN, 1))


## The outline of a circle, for the parts of a roundabout.
static func circle(spot: Vector2, distance: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for index in 32:
		out.append(spot + Vector2.from_angle(TAU * index / 32.0) * distance)
	return out


func _grid(tile: Vector2i) -> Dictionary:
	if tile == castle.get("tile"):
		return {"angle": 0.0, "x": [STEP if tile.x < 0 else STEP * 3.0], "y": [STEP if tile.y < 0 else STEP * 3.0]}
	if _diagonal(tile, 0) or _diagonal(tile, 1) or district(tile) == &"country":
		return {"angle": 0.0, "x": [STEP * 2.0], "y": [STEP * 2.0]}
	var pick := posmod(hash([seed, tile.x, tile.y, "grid"]), 12)
	var half := [STEP * 2.0]
	var quarters := [STEP, STEP * 2.0, STEP * 3.0]
	if not shut_sides(tile).is_empty():
		return {"angle": 0.0, "x": half, "y": quarters, "side": &"lane"}
	# Nobody planned a village or a medieval town: most of its lanes run askew or wind.
	var crooked: bool = District.level().get("crooked", false)
	match zone(tile):
		INDUSTRIAL, ADMINISTRATIVE:
			return {"angle": 0.0, "x": half, "y": half}
		RESIDENTIAL, COMMERCIAL:
			if pick < (7 if crooked else 4 if zone(tile) == RESIDENTIAL else 0):
				return {"angle": deg_to_rad([12.0, 17.0, -14.0, 22.0][pick % 4]), "x": [], "y": []}
	var bend: float = [18.0 if crooked else 0.0, 22.0, -22.0][posmod(hash([seed, tile.x, tile.y, "bend"]), 3)]
	# Shops and flats have narrow one-way streets behind the main ones, and quiet quarters dead ends.
	var plan := {"angle": 0.0, "x": half if pick % 2 == 0 else quarters, "y": quarters if pick % 2 == 0 else half, "bend": bend, "side": &"lane" if zone(tile) == COMMERCIAL else &"street"}
	if district(tile) in CLOSES:
		plan["closes"] = true
		plan["side"] = &"street"
	return plan


func _line_name(vertical: bool, at: float) -> String:
	var line := roundi(at / STEP)
	if posmod(line, 4) == 0:
		var index := floori(line / 4.0) * 2 + int(vertical)
		return _avenues[posmod(index, _avenues.size())] + " Avenue"
	return _streets[posmod(line * 2 + int(vertical), _streets.size())] + " Street"


static func _clip(origin: Vector2, direction: Vector2, rect: Rect2) -> PackedVector2Array:
	var points := Geometry2D.intersect_polyline_with_polygon(
		PackedVector2Array([origin - direction * 600.0, origin + direction * 600.0]),
		PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]))
	return points[0] if not points.is_empty() else PackedVector2Array()


## The street at a point: {"name", "distance", "cross"}. `cross` is the other street at a junction,
## or empty. Returns an empty dictionary more than `reach` metres from any street.
func street_at(point: Vector2, reach := 40.0) -> Dictionary:
	return load("res://addons/foundation/city/city_streets.gd").street_at(streets(tile_at(point)), point, reach)
