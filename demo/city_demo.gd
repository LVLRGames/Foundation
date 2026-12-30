extends Node3D

## The unified playable city. Walk a whole generated city that streams in around you, or one saved
## neighbourhood (F6), and enter its furnished buildings.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const WorldState = preload("res://addons/foundation/world_to_chair/world_state.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")
const Elevator = preload("res://addons/foundation/city/city_elevator.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Streamer = preload("res://addons/foundation/city/city_streamer.gd")
const Player = preload("res://demo/world_to_chair_player.gd")
const FlyCamera = preload("res://demo/fly_camera.gd")
const Minimap = preload("res://demo/minimap.gd")

const HELP := "WASD walk   Shift sprint   Space jump   Mouse look (click to capture, Esc to release)\nN next open building   T next district   P next period   L day, dusk, night\nF fly / drop here   M map   F2 new city   F6 load saved area   H hide help\nElevator: E call or go up   1-9 choose floor"

@export var area_seed := 1337
## Off shows one 256 m neighbourhood instead of a streamed city.
@export var streamed := true
## City radius in tiles of 256 m; 0 never ends.
@export_range(0, 8) var city_radius := 3
@export_enum("by seed", "mountains", "cliffs", "forest") var border := "by seed"
## The time the city belongs to. P goes through them.
@export_enum("modern", "western", "primitive", "tribal", "wasteland", "future", "noir", "medieval") var period := "modern"
## Written by the World-to-Chair demo's F5 export; F6 opens it here with its pinned building.
@export var saved_state_path := "user://world_to_chair_export/area_state.json"

## The light. "by period" has night in the noir and cyberpunk cities. L goes through the hours.
@export_enum("by period", "day", "dusk", "night") var hour := "by period"

const HOURS := {
	"day": {"sun_at": Vector3(-42, 35, 0), "sun": "ffe8c2", "sun_power": 0.8, "top": "4d65b4", "horizon": "8fd3ff", "shade": "ccccf0", "shade_power": 0.42, "shine": 0.3, "pools": 0.0, "glow": 0.4, "glow_from": 1.0},
	"dusk": {"sun_at": Vector3(-17, 52, 0), "sun": "f79617", "sun_power": 1.0, "top": "484a77", "horizon": "fca790", "shade": "b3a2e8", "shade_power": 0.5, "shine": 0.9, "pools": 0.28, "glow": 0.7, "glow_from": 0.85},
	"night": {"sun_at": Vector3(-38, -40, 0), "sun": "8fd3ff", "sun_power": 0.28, "top": "2e222f", "horizon": "323353", "shade": "7f8ae0", "shade_power": 0.42, "shine": 1.0, "pools": 0.5, "glow": 0.9, "glow_from": 0.75},
}
const HOUR_OF := {&"noir": "night", &"future": "night", &"wasteland": "dusk", &"medieval": "dusk"}

var _sun: DirectionalLight3D
var _sky: ProceduralSkyMaterial
var _air: Environment
var result: Gen.AreaResult
var plan: Planner.CityPlan
var streamer: Streamer
var _city: Node3D
var _player: Player
var _fly: FlyCamera
var _flying := false
var _visit := 0
var _street: Label
var _place: Label
var _help: Label
var _map: Minimap
var _busy := false


func _ready() -> void:
	_build_environment()
	_light_up()
	_build_hud()
	_player = Player.new()
	_player.name = "Player"
	add_child(_player)
	_fly = FlyCamera.new()
	_fly.name = "FlyCamera"
	_fly.far = 2000.0
	add_child(_fly)
	if streamed:
		show_city(area_seed)
	else:
		show_area(Gen.generate(Gen.default_inputs(area_seed)))


## Starts a streamed city and puts the player in its centre as soon as that stands.
func show_city(seed: int) -> void:
	area_seed = seed
	await _clear()
	Kit.use(StringName(period))
	streamer = Streamer.new()
	streamer.name = "City"
	_city = streamer
	add_child(streamer)
	streamer.setup(Region.new(seed, city_radius, StringName(border)))
	_light_up()
	_visit = 0
	travel(Region.tile_rect(Vector2i.ZERO).get_center())


## Moves the player to the first open building near a point, waiting for the city to build there.
func travel(at: Vector2) -> void:
	if streamer == null:
		return
	_busy = true
	_set_flying(false)
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	streamer.focus = Vector3(at.x, 0.0, at.y)
	_street.text = "Building the city..."
	_place.text = "Seed %d" % area_seed
	var here := streamer
	while here == streamer and (here.plan_at(at) == null or not here.is_ready_at(at)):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if here != streamer:
		return
	plan = here.plan_at(at)
	result = plan.ground
	var open := plan.enterable()
	var nearest := 0
	for index in range(open.size()):
		if open[index].building.centroid.distance_to(at) < open[nearest].building.centroid.distance_to(at):
			nearest = index
	await _arrive(nearest)


## Streamed cities need the ground and rooms at the destination before the player lands there.
func _arrive(index: int) -> void:
	visit(index)
	await _land()


## Holds the player still until the city around them stands.
func _land() -> void:
	_busy = true
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	var here := streamer
	var at := Vector2(_player.global_position.x, _player.global_position.z)
	here.focus = _player.global_position
	while here == streamer and not here.is_ready_at(at):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if here == streamer:
		_player.process_mode = Node.PROCESS_MODE_INHERIT
		_busy = false


func _clear() -> void:
	if streamer != null:
		_busy = true
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		_street.text = "Leaving the city..."
		await streamer.leave()
	if _city != null:
		_city.free()
	_city = null
	streamer = null
	_player.process_mode = Node.PROCESS_MODE_INHERIT


## To the nearest tile of the district after this one in the list.
func next_district() -> void:
	var here := Region.tile_at(Vector2(_player.global_position.x, _player.global_position.z))
	var order: Array = District.DISTRICTS.keys()
	var from := order.find(streamer.region.district(here))
	for step in range(1, order.size() + 1):
		var wanted: StringName = order[(from + step) % order.size()]
		for ring in range(0, 7):
			for y in range(-ring, ring + 1):
				for x in range(-ring, ring + 1):
					if maxi(absi(x), absi(y)) == ring and streamer.region.district(here + Vector2i(x, y)) == wanted:
						travel(Region.tile_rect(here + Vector2i(x, y)).get_center())
						return


## Generation takes a few seconds on the main thread, so say so before the frame freezes.
func _generate_later(seed: int) -> void:
	if _busy:
		return
	_busy = true
	_place.text = "Generating seed %d..." % seed
	await get_tree().process_frame
	await get_tree().process_frame
	show_area(Gen.generate(Gen.default_inputs(seed)))
	_busy = false


func show_area(area: Gen.AreaResult) -> void:
	result = area
	area_seed = int(result.inputs.get("seed", area_seed))
	await _clear()
	_busy = false
	plan = Planner.plan(result)
	_city = Builder.build(result, plan)
	add_child(_city)
	_visit = 0
	for index in range(plan.enterable().size()):
		if plan.enterable()[index].building.stable_id == result.selected_building_id:
			_visit = index
	_set_flying(false)
	visit(_visit)


## Stand on the street facing the front door of the given enterable building.
func visit(index: int) -> void:
	var open := plan.enterable()
	if open.is_empty():
		var center := result.rect.get_center()
		_put_player(center, center + Vector2.UP)
		return
	_visit = posmod(index, open.size())
	var door: Vector3 = open[_visit].ramp["bottom"]
	_put_player(open[_visit].street, Vector2(door.x, door.z))


func _put_player(at: Vector2, facing: Vector2) -> void:
	_player.global_position = Vector3(at.x, _ground_height(at) + 1.0, at.y)
	_player.velocity = Vector3.ZERO
	_player.face_point(Vector3(facing.x, 0.0, facing.y))
	_player.reset_physics_interpolation()


func _physics_process(_delta: float) -> void:
	if _busy or result == null:
		return
	var at := _player.global_position if not _flying else _fly.global_position
	if streamer != null:
		streamer.focus = at
		var here := streamer.plan_at(Vector2(at.x, at.z))
		if here != null and here != plan:
			plan = here
			result = plan.ground
			_visit = 0
		# On a slow computer the player may arrive before the city does. They wait instead of falling.
		_player.process_mode = Node.PROCESS_MODE_INHERIT if _flying or streamer.has_ground(Vector2(at.x, at.z)) else Node.PROCESS_MODE_DISABLED
	if not _flying and _player.global_position.y < _ground_height(Vector2(_player.global_position.x, _player.global_position.z)) - 5.0:
		visit(_visit)
	_street.text = street_name(at)
	_place.text = place_name(at)
	_map.region = streamer.region if streamer != null else null
	_map.follow(streamer.plans() if streamer != null else {Vector2i.ZERO: plan}, Vector2(at.x, at.z), (_fly if _flying else _player).rotation.y)
	var elevator := elevator_here() if not _flying else null
	if elevator != null:
		_place.text += "\n" + ("E next floor, or press 1-%d" % elevator.heights.size() if elevator.is_inside(_player.global_position) else "E call elevator")


func _ground_height(at: Vector2) -> float:
	return streamer.height_at(at) if streamer != null else Gen.terrain_height(result, at)


## The street the point is on, and the one it meets there: "Maple Street at Lincoln Avenue".
func street_name(point: Vector3) -> String:
	var at := Vector2(point.x, point.z)
	var found := plan.street_at(at, 45.0)
	if found.is_empty():
		return "Off the streets"
	return "%s at %s" % [found["name"], found["cross"]] if not String(found["cross"]).is_empty() else found["name"]


func place_name(point: Vector3) -> String:
	var at := Vector2(point.x, point.z)
	var found := plan.locate(point)
	if found.is_empty() or found["room"] == null:
		var district := "Seed %d" % area_seed
		if streamer != null:
			district += "   %s   %s" % [District.level()["label"], streamer.region.label(Region.tile_at(at))]
		for plot in plan.plots:
			if Geometry2D.is_point_in_polygon(at, plot["polygon"]):
				return "%s   %s%s" % [district, plot["name"], ", %d spaces" % plot["spaces"] if plot.has("spaces") else ""]
		var nearest: Planner.BuildingPlan
		var distance := 9.0
		for item in plan.buildings:
			var bounds := item.building.world_bounds
			var away := at.distance_to(at.clamp(bounds.position, bounds.end))
			if away < distance:
				distance = away
				nearest = item
		return "%s   Outside" % district if nearest == null else "%s   %s" % [district, building_name(nearest)]
	return "Seed %d   %s   Floor %d of %d   %s" % [
		area_seed, building_name(found["building"]), (found["level"] as Planner.LevelPlan).index + 1,
		(found["building"] as Planner.BuildingPlan).building.floor_count, (found["room"] as Planner.RoomPlan).label(),
	]


## Only the modern city has buildings of different ages.
func building_name(item: Planner.BuildingPlan) -> String:
	return "%s, built %d" % [item.label(), item.look.year] if Kit.period == Kit.MODERN else item.label()


## The elevator the player stands in or in front of, or null.
func elevator_here() -> Elevator:
	for node in get_tree().get_nodes_in_group(&"foundation_elevators"):
		var elevator := node as Elevator
		if _city.is_ancestor_of(elevator) and (elevator.is_inside(_player.global_position) or elevator.level_at_door(_player.global_position) >= 0):
			return elevator
	return null


## E calls the car or rides one floor up; a number rides to that floor.
func use_elevator(floor_number := 0) -> void:
	var elevator := elevator_here()
	if elevator == null or _flying:
		return
	if not elevator.is_inside(_player.global_position):
		elevator.call_to(elevator.level_at_door(_player.global_position))
	elif floor_number > 0:
		elevator.call_to(floor_number - 1)
	else:
		elevator.call_to((elevator.target + 1) % elevator.heights.size())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _flying:
		_player.capture_mouse()
		return
	if _busy or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_9:
		use_elevator(event.keycode - KEY_0)
		return
	match event.keycode:
		KEY_E:
			use_elevator()
		KEY_F:
			if _flying:
				_drop()
			else:
				_set_flying(true)
		KEY_M:
			_map.large = not _map.large
		KEY_N:
			_set_flying(false)
			if streamer != null:
				_arrive(_visit + 1)
			else:
				visit(_visit + 1)
		KEY_T:
			if streamer != null:
				next_district()
		KEY_L:
			var hours: Array = HOURS.keys()
			hour = hours[(hours.find(hour if hour != "by period" else HOUR_OF.get(StringName(period), "day")) + 1) % hours.size()]
			_light_up()
		KEY_P:
			period = Kit.PERIODS[(Kit.PERIODS.find(Kit.period) + 1) % Kit.PERIODS.size()]
			if streamer != null:
				show_city(area_seed)
		KEY_H:
			_help.visible = not _help.visible
		KEY_F2:
			if streamer != null:
				show_city(area_seed + 1)
			else:
				_generate_later(area_seed + 1)
		KEY_F6:
			var state := WorldState.load_json(saved_state_path)
			var area: Gen.AreaResult = WorldState.regenerate(state) if not state.is_empty() else null
			if area == null:
				_help.text = "No saved area yet. Export one with F5 in demo/world_to_chair_demo.tscn.\n" + HELP
				_help.visible = true
			else:
				_help.text = HELP
				show_area(area)


## Stops flying: the player falls from where the camera is. Out of reach of the city they go back to
## where they took off.
func _drop() -> void:
	var spot := _fly.global_position
	var at := Vector2(spot.x, spot.z)
	var reachable := streamer.region.beyond(at) < Region.FOOT if streamer != null else result.rect.has_point(at)
	if reachable:
		spot.y = maxf(spot.y - 0.58, _ground_height(at) + 1.0)
		for item in plan.buildings:
			var eaves := item.base() + item.building.height
			# Not into a solid block or a loft.
			if (not item.enterable or spot.y > eaves - 1.0) and Geometry2D.is_point_in_polygon(at, item.building.footprint):
				spot.y = maxf(spot.y, item.roof_top() + 1.0)
		_player.global_position = spot
		_player.align_view(_fly.rotation.y, _fly.rotation.x)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	_set_flying(false)
	_player.capture_mouse()
	if streamer != null:
		await _land()


func _set_flying(flying: bool) -> void:
	if flying and not _flying:
		_fly.global_transform = _player.get_view_camera().global_transform
	_flying = flying
	if not flying and _fly.is_look_active():
		_fly.set_look_active(false)
	_fly.process_mode = Node.PROCESS_MODE_INHERIT if flying else Node.PROCESS_MODE_DISABLED
	_fly.current = flying
	_player.set_control_enabled(not flying)


func _build_environment() -> void:
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 140.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(_sun)
	_sky = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = _sky
	_air = Environment.new()
	_air.background_mode = Environment.BG_SKY
	_air.sky = sky
	_air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_air.fog_enabled = true
	_air.fog_density = 0.0008
	_air.fog_sky_affect = 0.0
	_air.glow_enabled = true
	_air.glow_bloom = 0.0
	_air.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var world_environment := WorldEnvironment.new()
	world_environment.environment = _air
	add_child(world_environment)


## Sun, sky and lamps for the hour, or for the one that suits the period.
func _light_up() -> void:
	var now := hour if hour != "by period" else String(HOUR_OF.get(StringName(period), "day"))
	var light: Dictionary = HOURS[now]
	_sun.rotation_degrees = light["sun_at"]
	_sun.light_color = Color(light["sun"])
	_sun.light_energy = light["sun_power"]
	_sky.sky_top_color = Color(light["top"])
	for part in ["sky_horizon_color", "ground_horizon_color", "ground_bottom_color"]:
		_sky.set(part, Color(light["horizon"]))
	_air.fog_light_color = Color(light["horizon"])
	_air.ambient_light_color = Color(light["shade"])
	_air.ambient_light_energy = light["shade_power"]
	_air.glow_intensity = light["glow"]
	_air.glow_hdr_threshold = light["glow_from"]
	if streamer != null:
		streamer.assets.set_lights(light["shine"], light["pools"])


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	_street = _hud_label(box, 26)
	_place = _hud_label(box, 18)
	_help = _hud_label(box, 14)
	_help.text = HELP
	_map = Minimap.new()
	layer.add_child(_map)


func _hud_label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", preload("res://addons/foundation/city/pixel/Silkscreen-Regular.ttf"))
	label.add_theme_font_size_override("font_size", 24 if font_size > 20 else 16)
	label.add_theme_color_override("font_outline_color", Color("2e222f"))
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
