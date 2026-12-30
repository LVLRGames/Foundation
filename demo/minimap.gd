extends Control

## Map of the city around one point, north up. The arrow is the player, or the fly camera and with it
## the spot where flying stops. Every tile is drawn once and then only moved.

const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")

const FONT := preload("res://addons/foundation/city/pixel/Silkscreen-Regular.ttf")
const SMALL := 230.0
## Metres across the small and the large map.
const REACH := 320.0
const FAR_REACH := 1700.0
const LAND := Color("57694f")
const WILD := Color("33452f")
const GROUND := {&"park": Color("5f9450"), &"garage": Color("6d7178"), &"lot": Color("6d7178")}
const PLACE := Color("8a8660")
const WATER := Color("4b86ab")
const STREET := Color("a9adb0")
const AVENUE := Color("e2cf8e")
const OPEN := Color("eda65c")
const CLOSED := Color("8b8078")
const INK := Color(0.05, 0.08, 0.1)

var large := false: set = set_large
## Names the districts on the large map; null for a single area.
var region: Region
var at := Vector2.ZERO
var yaw := 0.0

var _world := Node2D.new()
var _top := Control.new()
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
	return size.x / (FAR_REACH if large else REACH)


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
	sheet.draw_rect(plan.ground.rect, LAND)
	for plot in plan.plots:
		sheet.draw_colored_polygon(plot["polygon"], GROUND.get(plot["kind"], PLACE))
		if plot.has("water"):
			sheet.draw_colored_polygon(plot["water"], WATER)
	for avenue: bool in [false, true]:
		for line in plan.lines:
			if line["avenue"] == avenue:
				sheet.draw_line(line["a"], line["b"], AVENUE if avenue else STREET, 9.0 if avenue else 7.0)
	for item in plan.buildings:
		sheet.draw_colored_polygon(item.building.footprint, OPEN if item.enterable else CLOSED)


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
	for arrow: Array in [[INK, 1.45], [Color("ff4438"), 1.0]]:
		var length: float = 11.0 * arrow[1]
		_top.draw_colored_polygon(PackedVector2Array([middle + ahead * length, middle - ahead * length * 0.7 + side * length * 0.7, middle - ahead * length * 0.3, middle - ahead * length * 0.7 - side * length * 0.7]), arrow[0])
	var north := Vector2(size.x * 0.5 - 6.0, 19.0)
	_top.draw_string_outline(font, north, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, INK)
	_top.draw_string(font, north, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	_top.draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2.0), INK, false, 3.0)
