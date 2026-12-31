extends RefCounted

## The ArtBench pieces the furnished city is made of: facades, street and garden pieces and furniture.
## Contract: 1 unit = 1 m, Y up, +Z front, origin at the bottom centre; pieces for walls have it on the
## wall face instead. Sizes are part of the plan data, so planning never loads a mesh and collision
## matches even when art is missing.
## A city is made of the pieces of one period, chosen with use(). ArtBench/workshop/tools/pack_city.sh writes the files.

const FOLDER := "res://addons/foundation/city/kit/"
## Older single pieces that no kit has a counterpart for.
const SINGLE := {
	&"chair": Vector3(0.5, 0.9375, 0.5),
	&"portico": Vector3(4.4688, 4.0, 1.775),
	&"roof_vent": Vector3(0.5156, 0.7344, 0.4904),
	&"roof_pipes": Vector3(0.5203, 0.75, 0.2391),
	&"yard_reel": Vector3(1.0938, 1.0663, 0.6662),
}
const MODERN := &"modern"
const PERIODS: Array[StringName] = [MODERN, &"western", &"primitive", &"tribal", &"wasteland", &"future", &"noir", &"medieval"]

## Types to walk over or through.
const FLAT_TYPES: PackedStringArray = ["flower_bed", "grass_tuft", "street_plate", "parking_bays", "rug", "crops", "crop_field", "garden_deck"]
## Types that meet the ground in one post or trunk, with its thickness. They are placed and collide by it.
const POSTS := {
	"tree": 0.4, "street_tree": 0.5, "utility_pole": 0.35, "traffic_light": 0.25, "road_sign": 0.12, "flagpole": 0.2, "house_mailbox": 0.25,
	"street_lamp": 0.2, "banner_pole": 0.3,
}
## Roofs on posts, to walk under.
## One model to walk into: solid walls, an open door and no floor.
const HOLLOW: PackedStringArray = ["home", "garage"]
const SHELTERS: PackedStringArray = ["pergola", "camo_net", "station_canopy", "hospital_canopy", "cemetery_gate", "plank_bridge"]
## What stands in outdoors for a type that a period does not have. Types in neither list are left out.
const SWAPS := {
	"car": ["classic_vehicle", "hover_car", "wagon"], "container": ["barrels"], "dumpster": ["barrels"], "pallets": ["barrels"], "storage_tank": ["water_catcher"],
	"shed": ["outhouse"], "fountain": ["well"], "monument": ["megalith", "totem"], "flagpole": ["totem"], "street_lamp": ["totem"],
	"hedge": ["topiary"], "garden_wall": ["fence"], "guard_booth": ["outhouse"], "bike_rack": ["hitching_rail"], "bus_shelter": ["hitching_rail"],
	"litter_bin": ["barrels"], "fire_hydrant": ["trough"], "play_equipment": ["megalith"], "guard_rail": ["fence"], "tunnel": ["gatehouse"],
	"mobile_home": ["wagon", "hut"], "shack": ["hut"], "street_junk": ["bone_pile"], "tyre_stack": ["barrels"], "military_vehicle": ["wagon"],
	"gun_emplacement": ["sandbags"], "razor_wire": ["obstacle"], "swimming_pool": ["water_catcher"], "basketball_hoop": ["log_pile"],
	"shopping_trolleys": ["wagon"], "wagon": ["hover_car"], "washing_line": ["fishing_gear"], "crops": ["planter"], "hay": ["barrels"],
	"windmill": ["energy_tower"], "farm_machine": ["wagon"], "classic_vehicle": ["hover_car", "wagon"], "barbecue": ["fire_pit"],
	"service_vehicle": ["classic_vehicle", "wagon"], "clock_tower": ["totem"], "noir_stand": ["market_stall"], "noodle_stall": ["market_stall"], "siege": ["wagon"],
}

## Mall fronts: the opening that people walk through, and their glass with the depth of its face.
const MALLS := {
	"mall_front_glass_mall": [Rect2(-1.56, 0.0, 3.12, 2.24), 0.437, [Rect2(-3.719, 0.0, 7.438, 4.837)]],
	"mall_front_strip_mall": [Rect2(0.25, 0.0, 1.915, 2.45), 0.062, [Rect2(-4.58, 0.187, 1.915, 2.25), Rect2(-2.165, 0.187, 1.915, 2.25), Rect2(0.25, 0.187, 1.915, 2.25), Rect2(2.665, 0.187, 1.914, 2.25)]],
	"mall_front_arcade_front": [Rect2(-0.65, 0.0, 1.3, 2.5), 0.062, [Rect2(-4.721, 0.125, 1.282, 2.362), Rect2(-2.681, 0.125, 1.282, 2.362), Rect2(-0.641, 0.125, 1.282, 2.362), Rect2(1.399, 0.125, 1.282, 2.362), Rect2(3.439, 0.125, 1.282, 2.362)]],
	"mall_front_market_hall": [Rect2(0.17, 0.0, 1.32, 2.6), 0.0, []],
}
## Parts of a piece and versions of it, which are asked for by their full name and never chosen from a group.
const PARTS: PackedStringArray = ["door_frame", "door_leaf", "inner_frame", "inner_leaf", "double_frame", "double_leaf", "roller_frame", "roller_curtain"]
const VERSIONS: PackedStringArray = ["_amber", "_green", "_3x3", "_4x4"]

static var period := &""
static var _catalog: Dictionary
static var _indoor: Dictionary
## Per piece of the period: {"type", "min", "max", "anchors", "color"}. Wall pieces hang from their origin.
static var PIECES: Dictionary
## Outline of every piece, indoors and out.
static var SIZES: Dictionary
## Names of outdoor pieces by every leading part of the name: "tree", "tree_round" and "tree_round_2".
static var GROUPS: Dictionary
static var TYPES: Dictionary
## Pieces to walk over.
static var FLAT: Dictionary
## Pieces whose solid part is smaller than their outline: [centre, size].
static var SOLID: Dictionary
## Looks of buildings by "<district>_<age>", and what each purpose of a building needs.
static var STYLES: Dictionary
static var PURPOSES: Dictionary
## Names of pieces by furniture style and type.
static var FURNITURE: Dictionary
## Walls and floors of rooms: finishes[age][kind]["walls" or "floors"] are names for surface().
static var finishes: Dictionary
## Average colour of each wall, roof and ground texture.
static var TONES: Dictionary = use(MODERN)


## Changes all tables to another period. ponytail: one period at a time for the whole program, so call
## it only while no city is being planned or built; per-city tables if two periods ever share a screen.
static func use(name: StringName) -> Dictionary:
	if name == period:
		return TONES
	period = name if name in PERIODS else MODERN
	_catalog = (load(FOLDER + String(period) + ".json") as JSON).data
	STYLES = _catalog["styles"]
	PURPOSES = _catalog["purposes"]
	FURNITURE = _catalog["furniture"]
	TONES = _catalog["tones"]
	finishes = _catalog["finishes"]
	PIECES = {}
	TYPES = {}
	for id: String in _catalog["pieces"]:
		PIECES[StringName(id)] = _catalog["pieces"][id]
		TYPES[_catalog["pieces"][id]["type"]] = true
	_indoor = {}
	for style: String in FURNITURE:
		_indoor.merge(FURNITURE[style])
	SIZES = _sizes()
	GROUPS = _groups()
	FLAT = _flat()
	SOLID = _solid()
	return TONES


## Materials for meshes with flat pictures on them: outdoors, furniture, pictures.
var skins: Array[Material] = []
var _meshes: Dictionary = {}
var _library: MeshLibrary
var _fronts: Dictionary = {}
var _cutting := Mutex.new()


## Returns the kit mesh, or a plain box of the same size when the asset cannot be loaded.
func mesh(asset: StringName) -> Mesh:
	if _meshes.has(asset):
		return _meshes[asset]
	var library := FOLDER + String(period) + ".res"
	if _library == null and PIECES.has(asset) and ResourceLoader.exists(library):
		_library = load(library)
		for id in _library.get_item_list():
			var name := StringName(_library.get_item_name(id))
			var piece := _library.get_item_mesh(id)
			if piece.get_surface_count() > 1 and not skins.is_empty():
				piece.surface_set_material(0, skins[1 if _indoor.has(type_of(name)) else (3 if type_of(name) == "window" else 0)])
				piece.surface_set_material(1, skins[2])
			_meshes[name] = piece
		if _meshes.has(asset):
			return _meshes[asset]
	var found: Mesh
	if SINGLE.has(asset) and ResourceLoader.exists(FOLDER + "single.res"):
		var singles := load(FOLDER + "single.res") as MeshLibrary
		found = singles.get_item_mesh(singles.find_item_by_name(asset))
	if found == null:
		found = _fallback(asset)
	_meshes[asset] = found
	return found


## The glass of a shop front, as rectangles on the wall seen from its origin.
static func panes(asset: StringName) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var glass: Array = PIECES[asset].get("glass", [])
	if not glass.is_empty():
		out.append(Rect2(glass[0], glass[1], glass[2] - glass[0], glass[3] - glass[1]))
	out.assign(out + MALLS.get(String(asset).get_slice("@", 0), [0, 0, []])[2])
	return out


## Where people walk through a mall front.
static func doorway(asset: StringName) -> Rect2:
	return MALLS.get(String(asset).get_slice("@", 0), [Rect2()])[0]


## The name of a part of a door: "_frame", "_leaf" or "_leaf_right". Empty when it has none.
static func door_part(asset: StringName, part: String) -> StringName:
	var name := String(asset).split("@")
	name[0] += part
	return StringName("@".join(name)) if PIECES.has(StringName("@".join(name))) else &""


## How a door opens: swing, slide, lift, curtain, turn, vanish, or fixed when it does not.
static func opens(asset: StringName) -> String:
	var leaf := door_part(asset, "_leaf")
	return PIECES[leaf].get("opens", "swing") if not leaf.is_empty() else "fixed"


## The mesh of a shop front without its panes, which the builder puts into the wall behind it, and with its
## doorway clear. Cut on first use, by any thread.
func open_front(asset: StringName) -> Mesh:
	_cutting.lock()
	if not _fronts.has(asset):
		_fronts[asset] = _open_front(asset, mesh(asset))
	_cutting.unlock()
	return _fronts[asset]


func _open_front(asset: StringName, source: Mesh) -> Mesh:
	var glass := panes(asset)
	var face: float = MALLS.get(String(asset).get_slice("@", 0), [0, 0.05])[1] + 0.01
	var way := doorway(asset)
	return _rebuilt(source, func(a: Vector3, b: Vector3, c: Vector3) -> Array:
		for pane in glass:
			if [a, b, c].all(func(p: Vector3) -> bool: return minf(absf(p.x - pane.position.x), absf(p.x - pane.end.x)) < 0.01 and minf(absf(p.y - pane.position.y), absf(p.y - pane.end.y)) < 0.01 and p.z < face):
				return []
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		var kept := [Vector3(-INF, -INF, INF)]
		if not way.has_area() or low.y > way.end.y - 0.02 or high.x < way.position.x + 0.02 or low.x > way.end.x - 0.02:
			return kept
		if low.x > way.position.x - 0.02 and high.x < way.end.x + 0.02:
			# Posts end above the doorway.
			return [] if high.y < way.end.y + 0.02 else [Vector3(-INF, way.end.y, INF)]
		# Rails end beside it.
		kept.clear()
		if low.x < way.position.x:
			kept.append(Vector3(-INF, -INF, way.position.x))
		if high.x > way.end.x:
			kept.append(Vector3(way.end.x, -INF, INF))
		return kept)


## Copies a mesh. `keep` gets the corners of each triangle and returns how it goes on: an empty array drops
## it, and each Vector3 in it is a copy pushed to x >= .x, y >= .y and x <= .z.
static func _rebuilt(source: Mesh, keep: Callable) -> Mesh:
	var out := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var count := points.size()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(count))
		var kept := PackedInt32Array()
		var extra: Array[Array] = []
		for index in range(0, indices.size(), 3):
			for push: Vector3 in keep.call(points[indices[index]], points[indices[index + 1]], points[indices[index + 2]]):
				for corner in 3:
					var from := indices[index + corner]
					if push == Vector3(-INF, -INF, INF):
						kept.append(from)
					else:
						kept.append(count + extra.size())
						extra.append([from, push])
		if kept.is_empty():
			continue
		for kind in arrays.size() if not extra.is_empty() else 0:
			if kind == Mesh.ARRAY_INDEX or arrays[kind] == null:
				continue
			var each: int = arrays[kind].size() / count
			for entry in extra:
				for step in each:
					var value: Variant = arrays[kind][entry[0] * each + step]
					if kind == Mesh.ARRAY_VERTEX:
						value = Vector3(clampf(value.x, entry[1].x, entry[1].z), maxf(value.y, entry[1].y), value.z)
					arrays[kind].append(value)
		arrays[Mesh.ARRAY_INDEX] = kept
		# The upper bits of the format say how the custom arrays are stored.
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, source.surface_get_format(surface) >> Mesh.ARRAY_FORMAT_CUSTOM_BASE << Mesh.ARRAY_FORMAT_CUSTOM_BASE)
		out.surface_set_material(out.get_surface_count() - 1, source.surface_get_material(surface))
	return out


## Loads everything now, so worker threads only ever read.
func warm() -> void:
	for asset: StringName in SIZES:
		mesh(asset)

## Pattern and palette row of a wall, roof or ground.
func surface(name: String) -> Vector2:
	mesh(PIECES.keys()[0])
	return _library.get_meta(&"surfaces").get(name, Vector2.ZERO) if _library != null else Vector2.ZERO


## The piece itself, or one of a group such as "tree_round", chosen by `pick`. `age` prefers pieces of
## that time, `style` the furniture of that style. Empty when the period has nothing of the kind.
static func one_of(name: StringName, pick: int, age: StringName = &"", style := "") -> StringName:
	if FURNITURE.has(style) and FURNITURE[style].has(String(name)):
		var set: Array = FURNITURE[style][String(name)]
		return StringName(set[posmod(pick, set.size())])
	var group: Array = [name] if SIZES.has(name) else GROUPS.get(name, [])
	if not style.is_empty():
		# A clock for a room is no clock tower.
		group = group.filter(func(id: StringName) -> bool: return not PIECES.has(id) or String(name).begins_with(type_of(id)))
	if group.is_empty():
		# Another make of the same thing, or else what this period had in its place.
		var type := String(name)
		while type.contains("_") and not TYPES.has(type) and not SWAPS.has(type):
			type = type.left(type.rfind("_"))
		if TYPES.has(type) and GROUPS.has(StringName(type)) and StringName(type) != name and type != "corner":
			return one_of(StringName(type), pick, age, style)
		for other: String in SWAPS.get(type, []):
			if GROUPS.has(StringName(other)) or (FURNITURE.has(style) and FURNITURE[style].has(other)):
				return one_of(StringName(other), pick, age, style)
		return &""
	if age.is_empty():
		return group[posmod(pick, group.size())]
	var fitting := group.filter(func(id: StringName) -> bool: return not PIECES.has(id) or String(age) in PIECES[id].get("ages", [String(age)]))
	var id: StringName = (group if fitting.is_empty() else fitting)[posmod(pick, group.size() if fitting.is_empty() else fitting.size())]
	var aged := StringName("%s@%s" % [id, age])
	# A piece that has a version for every age is itself of no age in particular.
	if not SIZES.has(aged) or (SIZES.has(StringName("%s@%s" % [id, PIECES[id]["ages"][0]])) and posmod(pick / 7, 2) == 0):
		return id
	return aged


## A piece of furniture of a style, or what its period used instead. Empty when there was neither.
static func furniture(type: String, style: String, pick: int) -> StringName:
	for name: String in [type, String(_catalog["swaps"].get(type, ""))]:
		if FURNITURE[style].has(name):
			return StringName(FURNITURE[style][name][posmod(pick, FURNITURE[style][name].size())])
	return &""


static func type_of(asset: StringName) -> String:
	return PIECES[asset]["type"] if PIECES.has(asset) else ""


static func anchor(asset: StringName, name: String) -> Vector3:
	var at: Array = PIECES[asset]["anchors"].get(name, [0.0, 0.0, 0.0])
	return Vector3(at[0], at[1], at[2])


static func _sizes() -> Dictionary:
	var out := SINGLE.duplicate()
	for id: StringName in PIECES:
		var low: Array = PIECES[id]["min"]
		var high: Array = PIECES[id]["max"]
		out[id] = Vector3(high[0] - low[0], high[1] - low[1], high[2] - low[2])
	return out


static func _groups() -> Dictionary:
	var out := {}
	for id: StringName in PIECES:
		var name := String(id)
		if _indoor.has(PIECES[id]["type"]) or name.contains("@") or PIECES[id]["type"] in PARTS or Array(VERSIONS).any(func(version: String) -> bool: return name.contains(version)):
			continue
		var parts := name.split("_")
		for count in range(1, parts.size() + 1):
			(out.get_or_add(StringName("_".join(parts.slice(0, count))), []) as Array).append(id)
	return out


static func _flat() -> Dictionary:
	var out := {}
	for id: StringName in PIECES:
		var type: String = PIECES[id]["type"]
		if type in FLAT_TYPES or String(id).begins_with("shrub_loose") or String(id).begins_with("shrub_flowering") or (type in ["landing_pad", "grave", "overgrowth"] and SIZES[id].y < 0.5):
			out[id] = true
	return out


static func _solid() -> Dictionary:
	var out := {}
	for id: StringName in PIECES:
		var type: String = PIECES[id]["type"]
		var high: float = PIECES[id]["max"][1]
		if POSTS.has(type):
			var foot := anchor(id, "foot")
			out[id] = [Vector3(foot.x, high * 0.5, foot.z), Vector3(POSTS[type], high, POSTS[type])]
		elif type in SHELTERS:
			out[id] = [Vector3(0.0, high - 0.1, 0.0), Vector3(SIZES[id].x * 0.8, 0.1, SIZES[id].z * 0.8)]
		elif type == "bus_shelter":
			out[id] = [Vector3(0.0, high * 0.5, -SIZES[id].z * 0.32), Vector3(SIZES[id].x, high, SIZES[id].z * 0.35)]
		elif String(id).begins_with("play_equipment_swings"):
			out[id] = [Vector3(0.0, 1.1, 0.0), Vector3(0.1, 0.1, 0.1)]
	return out


static func _fallback(asset: StringName) -> Mesh:
	var size: Vector3 = SIZES.get(asset, Vector3.ONE * 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.55, 0.3, 0.12)
	var box := BoxMesh.new()
	box.size = size
	var tool := SurfaceTool.new()
	tool.append_from(box, 0, Transform3D(Basis.IDENTITY, Vector3.UP * size.y * 0.5))
	tool.set_material(material)
	return tool.commit()
