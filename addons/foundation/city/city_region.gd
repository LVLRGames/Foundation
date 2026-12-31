extends RefCounted

## The facts every tile of a streamed city agrees on: its size, districts, ground height, streets
## and their names, and the scenery that closes it in. Everything follows from the seed and a world
## position, so tiles can be made in any order, on any thread, and still meet at their edges.
##
## A tile is a 256 m square. Avenues run along tile edges and are shared by both sides; local
## streets run inside. A tile is one district block, as in most cities where big roads divide
## neighbourhoods.

const District = preload("res://addons/foundation/city/city_district.gd")

const TILE := 256.0
const STEP := 64.0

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
const WALL := 13.0
## Outer radius of the carriageway of a roundabout.
const ROUND := 14.0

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
	return District.label(district(tile)) if is_city(tile) else "City limits"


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


## The tile whose cathedral the whole city can see: beside the centre, in the oldest quarter if there is one.
func cathedral_tile() -> Vector2i:
	var best := Vector2i.ZERO
	for tile in city_tiles():
		if tile != Vector2i.ZERO and zone(tile) == COMMERCIAL and (best == Vector2i.ZERO or district(tile) == &"historic") and district(best) != &"historic":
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
	for y in range(tile.y - 2, tile.y + 3):
		for x in range(tile.x - 2, tile.x + 3):
			if is_city(Vector2i(x, y)):
				var rect := tile_rect(Vector2i(x, y))
				best = minf(best, point.distance_to(point.clamp(rect.position, rect.end)))
	return best


func height_at(point: Vector2) -> float:
	var at := point / TILE - Vector2(0.5, 0.5)
	# Cities start on level ground; hills begin in the suburbs.
	var hills := smoothstep(0.7, _reach(), at.distance_to(center_near(at)))
	var height := 6.0 + _noise.get_noise_2d(point.x, point.y) * lerpf(1.2, 7.0, hills)
	# Level ground for the middle of a roundabout.
	var spot := (point / (TILE * 0.5)).round() * TILE * 0.5
	var away := point.distance_to(spot)
	if away < ROUND * 2.5 and _is_round(spot):
		height = lerpf(6.0 + _noise.get_noise_2d(spot.x, spot.y) * lerpf(1.2, 7.0, hills), height, smoothstep(ROUND + 2.0, ROUND * 2.5, away))
	var outside := beyond(point)
	return height if outside <= FOOT else height + _rise(point, outside - FOOT)


func _rise(point: Vector2, distance: float) -> float:
	var wild := _peaks.get_noise_2d(point.x, point.y)
	match border:
		CLIFFS:
			return (30.0 + wild * 9.0) * smoothstep(0.0, 11.0, distance) + (12.0 + wild * 12.0) * smoothstep(20.0, 34.0 + wild * 8.0, distance)
		FOREST:
			return (7.0 + wild * 7.0) * smoothstep(4.0, 130.0, distance)
	return 12.0 * smoothstep(0.0, 9.0, distance) + (105.0 + wild * 75.0) * pow(smoothstep(0.0, 330.0, distance), 1.15) + wild * 9.0 * smoothstep(5.0, 40.0, distance)


# --- Streets

## Streets in and around a tile: {"key", "name", "a", "b", "avenue", "rounds"} in world XZ, where "rounds"
## are the roundabouts of the tile. The ends of local
## streets overshoot the avenues they meet, so the block extractor always finds the crossing.
func streets(tile: Vector2i) -> Array[Dictionary]:
	var out := _streets_of(tile)
	var rounds := roundabouts(tile)
	for street in out:
		street["rounds"] = rounds
	return out


func _streets_of(tile: Vector2i) -> Array[Dictionary]:
	var rect := tile_rect(tile)
	var out: Array[Dictionary] = []
	var inside := is_city(tile)
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var beside: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for side in 4:
		if not inside and not is_city(tile + beside[side]):
			continue
		var a := corners[side]
		var b := corners[(side + 1) % 4]
		out.append({"key": "avenue_%d" % side, "name": _line_name(side % 2 == 1, a.x if side % 2 == 1 else a.y), "a": a, "b": b, "avenue": true})
	if not inside:
		return out
	var plan := _grid(tile)
	# Great diagonal avenues cut through the grid from corner to corner, and carry on in the next tile.
	for way in 2:
		if _diagonal(tile, way):
			var a := rect.position if way == 0 else Vector2(rect.end.x, rect.position.y)
			var b := rect.end if way == 0 else Vector2(rect.position.x, rect.end.y)
			var line := tile.x - tile.y if way == 0 else tile.x + tile.y
			out.append({"key": "diagonal_%d" % way, "name": _streets[posmod(line * 5 + way * 3 + 1, _streets.size())] + " Boulevard", "a": a, "b": b, "avenue": true})
	if plan["angle"] == 0.0:
		for axis in 2:
			for offset: float in plan["x" if axis == 0 else "y"]:
				var at := (rect.position.x if axis == 0 else rect.position.y) + offset
				var a := Vector2(at, rect.position.y - 8.0) if axis == 0 else Vector2(rect.position.x - 8.0, at)
				var b := Vector2(at, rect.end.y + 8.0) if axis == 0 else Vector2(rect.end.x + 8.0, at)
				var key := "street_%d_%d" % [axis, roundi(offset)]
				var bend: float = plan.get("bend", 0.0)
				if bend == 0.0 or plan["x" if axis == 0 else "y"].size() < 2:
					out.append({"key": key, "name": _line_name(axis == 0, at), "a": a, "b": b, "avenue": false})
					continue
				# Streets that swing out in the middle, all the same way.
				var middle := (a + b) * 0.5 + (Vector2(bend, 0.0) if axis == 0 else Vector2(0.0, bend))
				out.append({"key": key, "name": _line_name(axis == 0, at), "a": a, "b": middle, "avenue": false})
				out.append({"key": key + "_on", "name": _line_name(axis == 0, at), "a": middle, "b": b, "avenue": false})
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
				out.append({"key": "lane_%d_%d" % [family, k], "name": name, "a": ends[0], "b": ends[1], "avenue": false})
				number += 1
	return out


## Whether a diagonal avenue runs through a tile: one line in four, for each of the two ways.
func _diagonal(tile: Vector2i, way: int) -> bool:
	var line := tile.x - tile.y if way == 0 else tile.x + tile.y
	return is_city(tile) and posmod(line - 1 - 2 * posmod(hash([seed, way, "diagonal"]), 2), 4) == 0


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
	return around.all(is_city) and (_diagonal(tile, 0) or _diagonal(tile - Vector2i.ONE, 0) or _diagonal(tile - Vector2i.RIGHT, 1) or _diagonal(tile - Vector2i.DOWN, 1))


## The outline of a circle, for the parts of a roundabout.
static func circle(spot: Vector2, distance: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for index in 32:
		out.append(spot + Vector2.from_angle(TAU * index / 32.0) * distance)
	return out


func _grid(tile: Vector2i) -> Dictionary:
	if _diagonal(tile, 0) or _diagonal(tile, 1):
		return {"angle": 0.0, "x": [STEP * 2.0], "y": [STEP * 2.0]}
	var pick := posmod(hash([seed, tile.x, tile.y, "grid"]), 12)
	var half := [STEP * 2.0]
	var quarters := [STEP, STEP * 2.0, STEP * 3.0]
	match zone(tile):
		INDUSTRIAL, ADMINISTRATIVE:
			return {"angle": 0.0, "x": half, "y": half}
		RESIDENTIAL:
			if pick < 4:
				return {"angle": deg_to_rad([12.0, 17.0, -14.0, 22.0][pick]), "x": [], "y": []}
	var bend: float = [0.0, 22.0, -22.0][posmod(hash([seed, tile.x, tile.y, "bend"]), 3)]
	return {"angle": 0.0, "x": half, "y": quarters, "bend": bend} if pick % 2 == 0 else {"angle": 0.0, "x": quarters, "y": half, "bend": bend}


## Streets keep one name along their whole line, whichever tile they are in.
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
