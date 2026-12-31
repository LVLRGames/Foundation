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
	if group.is_empty():
		# Another make of the same thing, or else what this period had in its place.
		var type := String(name)
		while type.contains("_") and not TYPES.has(type) and not SWAPS.has(type):
			type = type.left(type.rfind("_"))
		if TYPES.has(type) and GROUPS.has(StringName(type)) and StringName(type) != name:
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
		if _indoor.has(PIECES[id]["type"]) or String(id).contains("@"):
			continue
		var parts := String(id).split("_")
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
