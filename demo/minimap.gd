extends Control

## Map of the city around one point, north up. The arrow is the player, or the fly camera and with it
## the spot where flying stops. Every tile is drawn once and then only moved.

const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")

const FONT := preload("res://addons/foundation/city/pixel/Silkscreen-Regular.ttf")
const SMALL := 230.0
## Metres across the small and the large map.
const REACH := 320.0
const FAR_REACH := 1700.0
const LAND := Color("676633")
const WILD := Color("374e4a")
const GREEN := Color("239063")
const PAVED := Color("7f708a")
const GROUND := {&"park": GREEN, &"garden": GREEN, &"playground": GREEN, &"grove": GREEN, &"allotments": GREEN, &"sports": GREEN, &"churchyard": GREEN,
	&"farm": Color("91a047"), &"paddock": Color("91a047"), &"orchard": GREEN, &"garage": PAVED, &"lot": PAVED, &"lane": PAVED, &"motor_pool": PAVED, &"service": PAVED}
const PLACE := Color("ab947a")
const WATER := Color("0b8a8f")
const STREET := Color("9babb2")
const AVENUE := Color("fdcbb0")
const OPEN := Color("e6904e")
## What everybody needs now and then: school, hospital, grocer.
const NEED := Color("f9c22b")
const CLOSED := Color("966c6c")
const INK := Color("2e222f")
const WALLS := Color("c7dcd0")

var large := false: set = set_large
## Names the districts on the large map; null for a single area.
var region: Region: set = set_region
var at := Vector2.ZERO
var yaw := 0.0

var _world := Node2D.new()
var _top := Control.new()
var _sea: Polygon2D
## Tile to its drawing; the drawing holds its plan as metadata.
var _sheets: Dictionary = {}


func _init() -> void:
	name = "Minimap"
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_world)
	_top.mouse_filter = MOUSE_FILTER_IGNORE
	_top.set_anchors_preset(PRESET_FULL_RECT)
	_top.draw.connect(_draw_top)
	add_child(_top)


func _ready() -> void:
	set_large(large)


## The sea lies under everything else and is drawn once.
func set_region(value: Region) -> void:
	if value == region:
		return
	region = value
	if _sea != null:
		_sea.free()
		_sea = null
	if region == null or region.sea == Vector2i.ZERO:
		return
	_sea = Polygon2D.new()
	_sea.color = WATER
	var middle := Vector2.ONE * Region.TILE * 0.5
	_sea.polygon = PackedVector2Array([middle, middle + Vector2(region.sea).rotated(deg_to_rad(-52.0)) * 4000.0, middle + Vector2(region.sea).rotated(deg_to_rad(52.0)) * 4000.0])
	_world.add_child(_sea)
	_world.move_child(_sea, 0)


func set_large(value: bool) -> void:
	large = value
	if large:
		set_anchors_preset(PRESET_CENTER)
		var half := get_viewport_rect().size.y * 0.42
		offset_left = -half
		offset_right = half
		offset_top = -half
		offset_bottom = half
	else:
		set_anchors_preset(PRESET_TOP_RIGHT)
		offset_left = -SMALL - 14.0
		offset_right = -14.0
		offset_top = 14.0
		offset_bottom = SMALL + 14.0


## Pixels per metre.
func zoom() -> float:
	# Before its first layout the map has no width, and nothing can be drawn at scale 0.
	return maxf(size.x, 1.0) / (FAR_REACH if large else REACH)


## Where a world position is on the map, in pixels from its corner.
func pixel(point: Vector2) -> Vector2:
	return size * 0.5 + (point - at) * zoom()


## `plans` holds the city plan of every known tile.
func follow(plans: Dictionary, p_at: Vector2, p_yaw: float) -> void:
	at = p_at
	yaw = p_yaw
	for key: Variant in _sheets.keys():
		if plans.get(key) != _sheets[key].get_meta(&"plan"):
			_sheets[key].free()
			_sheets.erase(key)
	for key: Variant in plans:
		if not _sheets.has(key):
			var sheet := Node2D.new()
			sheet.set_meta(&"plan", plans[key])
			sheet.draw.connect(_draw_sheet.bind(sheet, plans[key]))
			_world.add_child(sheet)
			_sheets[key] = sheet
			# One a frame, so a whole city does not arrive as a hitch.
			break
	_world.scale = Vector2.ONE * zoom()
	_world.position = pixel(Vector2.ZERO)
	_top.queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), WILD)


func _draw_sheet(sheet: Node2D, plan: Planner.CityPlan) -> void:
	# One mesh for the whole tile: hundreds of separate polygons cost more to draw than the city itself.
	var points: Array[Vector2] = []
	var colors: Array[Color] = []
	var add := func(polygon: PackedVector2Array, color: Color) -> void:
		for index in Geometry2D.triangulate_polygon(polygon):
			points.append(polygon[index])
			colors.append(color)
	var ground: Rect2 = plan.ground.rect
	# Outside the city are the sea and the mountains.
	if plan.ground.inputs.get("zone", "") != String(Region.WILD):
		add.call(PackedVector2Array([ground.position, Vector2(ground.end.x, ground.position.y), ground.end, Vector2(ground.position.x, ground.end.y)]), LAND)
	for plot in plan.plots:
		add.call(plot["polygon"], NEED if plot.has("need") else GROUND.get(plot.get("scene", plot["kind"]), PLACE))
	var river: Region = plan.ground.get_meta(&"region") if plan.ground.has_meta(&"region") else null
	if river != null and river.has_river(Region.tile_at(ground.get_center())):
		var from := river.river_start(Region.tile_at(ground.get_center()))
		for step in 4:
			var a := from + step * Region.STEP
			var b := a + Region.STEP
			add.call(PackedVector2Array([river.river_point(a, -Region.RIVER), river.river_point(b, -Region.RIVER), river.river_point(b, Region.RIVER), river.river_point(a, Region.RIVER)]), WATER)
	for avenue: bool in [false, true]:
		for line in plan.lines:
			if line["avenue"] == avenue:
				var a: Vector2 = line["a"]
				var b: Vector2 = line["b"]
				var side := (b - a).normalized().orthogonal() * maxf(line.get("half", 3.5), 0.8)
				add.call(PackedVector2Array([a + side, b + side, b - side, a - side]), AVENUE if avenue else STREET)
	for spot: Vector2 in plan.lines[0].get("rounds", []) if not plan.lines.is_empty() else []:
		for part in Geometry2D.intersect_polygons(PackedVector2Array(range(16).map(func(step: int) -> Vector2: return spot + Vector2.from_angle(TAU * step / 16.0) * 15.0)), PackedVector2Array([ground.position, Vector2(ground.end.x, ground.position.y), ground.end, Vector2(ground.position.x, ground.end.y)])):
			add.call(part, AVENUE)
		if ground.grow(-8.0).has_point(spot):
			add.call(PackedVector2Array(range(16).map(func(step: int) -> Vector2: return spot + Vector2.from_angle(TAU * step / 16.0) * 6.0)), GROUND[&"park"])
	for piece in plan.street:
		# Town and castle walls with their towers and gates.
		if Kit.type_of(piece["asset"]).begins_with("castle_") or Kit.type_of(piece["asset"]) == "keep_tower":
			add.call(Planner.Gen.box_corners_2d(piece["transform"], piece["size"] + Vector3(0.0, 0.0, 1.5)), WALLS)
	for item in plan.buildings:
		add.call(item.building.footprint, CLOSED if not item.enterable else OPEN if item.need.is_empty() else NEED)
	if points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array(points)
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray(colors)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	sheet.set_meta(&"mesh", mesh)   # the drawing does not keep it alive
	sheet.draw_mesh(mesh, null)


func _draw_top() -> void:
	var font := FONT
	if large and region != null:
		# A city without end only has names where it is known.
		for tile: Vector2i in region.city_tiles() if region.radius > 0 else _sheets.keys():
			if not region.is_city(tile):
				continue
			var rect := Region.tile_rect(tile)
			var width := rect.size.x * zoom()
			if not _sheets.has(tile):
				_top.draw_rect(Rect2(pixel(rect.position), Vector2.ONE * width).grow(-2.0), LAND)
			var text := region.label(tile)
			var height := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, 8).y
			var from := pixel(rect.get_center()) + Vector2(-width * 0.5, font.get_ascent(8) - height * 0.5)
			_top.draw_multiline_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_CENTER, width, 8, -1, 5, INK)
			_top.draw_multiline_string(font, from, text, HORIZONTAL_ALIGNMENT_CENTER, width, 8)
	var ahead := Vector2(-sin(yaw), -cos(yaw))
	var side := ahead.orthogonal()
	var middle := size * 0.5
	for arrow: Array in [[INK, 1.45], [Color("ea4f36"), 1.0]]:
		var length: float = 11.0 * arrow[1]
		_top.draw_colored_polygon(PackedVector2Array([middle + ahead * length, middle - ahead * length * 0.7 + side * length * 0.7, middle - ahead * length * 0.3, middle - ahead * length * 0.7 - side * length * 0.7]), arrow[0])
	var north := Vector2(size.x * 0.5 - 6.0, 19.0)
	_top.draw_string_outline(font, north, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, INK)
	_top.draw_string(font, north, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	_top.draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2.0), INK, false, 3.0)
