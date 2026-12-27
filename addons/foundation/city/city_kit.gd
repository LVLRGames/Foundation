extends RefCounted

## The ArtBench furniture, window and street pieces used by the furnished city.
## Contract: 1 unit = 1 m, Y up, +Z front, origin at the bottom centre; pieces for walls have it on the
## wall face instead. Sizes are part of the plan data, so planning never loads a mesh and collision
## matches even when art is missing.

const FOLDER := "res://addons/foundation/city/kit/"
const INDOOR := {
	&"chair": Vector3(0.5, 0.9375, 0.5),
	&"inset_window": Vector3(1.5, 1.5, 0.1875),
	&"bench_entry": Vector3(1.125, 0.46875, 0.4375),
	&"bench_settle": Vector3(2.1875, 1.28125, 0.65625),
	&"chair_dining": Vector3(0.53125, 1.09375, 0.53125),
	&"chair_lounge": Vector3(0.71875, 1.125, 0.6875),
	&"table_coffee": Vector3(1.1875, 0.40625, 0.75),
	&"table_dining": Vector3(2.0, 0.78125, 1.0),
	&"table_bistro": Vector3(0.9375, 0.75, 0.9375),
	&"bed_double": Vector3(1.625, 0.71875, 2.0625),
	&"bed_king": Vector3(2.0, 0.96875, 2.1875),
	&"bed_single": Vector3(0.9375, 0.71875, 1.9375),
	&"shelf_low": Vector3(1.25, 0.875, 0.34375),
	&"shelf_tower": Vector3(0.6875, 2.09375, 0.375),
	&"shelf_library": Vector3(1.875, 1.6875, 0.4375),
	&"cabinet_nightstand": Vector3(0.5625, 0.5625, 0.5),
	&"cabinet_dresser": Vector3(1.375, 0.8125, 0.5625),
	&"cabinet_wardrobe": Vector3(1.1875, 1.9375, 0.6875),
	&"counter_island": Vector3(1.5, 0.90625, 0.9375),
	&"counter_service": Vector3(2.1875, 1.09375, 0.6875),
	&"office_writing": Vector3(1.1875, 0.75, 0.75),
	&"office_computer": Vector3(1.5625, 1.3125, 0.75),
	&"office_reception": Vector3(2.0625, 1.09375, 0.75),
	&"office_storage_files": Vector3(0.53125, 1.375, 0.6875),
	&"office_storage_credenza": Vector3(1.5625, 0.78125, 0.625),
	&"office_storage_archive": Vector3(1.1875, 1.59375, 0.40625),
	&"lab_workbench": Vector3(1.875, 1.625, 0.8125),
	&"lab_sink": Vector3(1.6875, 1.25, 0.8125),
	&"lab_island": Vector3(2.3125, 1.625, 1.125),
	&"lab_storage_cart": Vector3(0.75, 0.96875, 0.5),
	&"lab_storage_locker": Vector3(0.75, 1.875, 0.5625),
	&"lab_storage_display": Vector3(1.375, 2.0, 0.5625),
	&"bath_basin": Vector3(0.7031, 1.1515, 0.5313),
	&"bath_shower": Vector3(0.8906, 2.0781, 1.1094),
	&"bath_toilet": Vector3(0.4688, 0.8599, 0.6594),
	&"bath_tub": Vector3(1.6094, 0.6719, 0.8219),
	&"cafe_bar": Vector3(2.6406, 1.1938, 0.8281),
	&"cafe_booth": Vector3(1.3594, 1.0697, 0.6844),
	&"clinic_bed": Vector3(0.6719, 0.8319, 1.7568),
	&"clinic_cart": Vector3(0.7706, 0.9063, 0.4755),
	&"clinic_screen": Vector3(1.8219, 1.6094, 0.1875),
	&"floor_lamp": Vector3(0.483, 1.4562, 0.483),
	&"kitchen_counter": Vector3(1.6406, 0.9906, 0.7625),
	&"kitchen_fridge": Vector3(0.7969, 1.7813, 0.7422),
	&"kitchen_sink": Vector3(1.3281, 1.125, 0.7406),
	&"kitchen_stove": Vector3(0.8906, 0.9484, 0.7547),
	&"office_chair": Vector3(0.6406, 1.092, 0.6676),
	&"office_cooler": Vector3(0.4034, 1.3594, 0.4031),
	&"office_copier": Vector3(1.2814, 1.0003, 0.8178),
	&"office_desk": Vector3(1.5781, 0.7563, 0.8438),
	&"office_waiting": Vector3(1.6469, 0.89, 0.6024),
	&"office_whiteboard": Vector3(1.425, 1.7188, 0.4688),
	&"plant_tall": Vector3(0.5442, 1.1563, 0.5273),
	&"rug_large": Vector3(2.1719, 0.0188, 1.5781),
	&"shop_case": Vector3(1.4562, 1.0712, 0.6313),
	&"shop_checkout": Vector3(1.9219, 1.6094, 0.75),
	&"shop_fridge": Vector3(0.7813, 2.0156, 0.7172),
	&"shop_rack": Vector3(1.5342, 1.8125, 0.5342),
	&"shop_rail": Vector3(1.4219, 1.4688, 0.4688),
	&"shop_shelving": Vector3(1.3125, 1.6563, 0.875),
	&"street_bench": Vector3(1.8125, 0.9015, 0.5813),
	&"street_bikes": Vector3(1.7781, 0.8719, 0.625),
	&"street_bin": Vector3(0.4709, 0.9219, 0.4709),
	&"street_hydrant": Vector3(0.4219, 0.7813, 0.3662),
	&"street_lamp": Vector3(0.6754, 3.4688, 0.2264),
	&"street_newsbox": Vector3(0.4688, 1.2656, 0.4453),
	&"street_picnic": Vector3(1.7813, 0.6909, 1.5906),
	&"street_planter": Vector3(1.2031, 0.7, 0.5469),
	&"street_postbox": Vector3(0.5469, 1.25, 0.5125),
	&"street_shelter": Vector3(3.2969, 2.6658, 1.375),
	&"table_meeting": Vector3(3.375, 0.7563, 1.375),
	&"tv_set": Vector3(1.2969, 0.8594, 0.5437),
	# Outdoor pieces that the exterior kit has no counterpart for.
	&"portico": Vector3(4.4688, 4.0, 1.775),
	&"roof_vent": Vector3(0.5156, 0.7344, 0.4904),
	&"roof_pipes": Vector3(0.5203, 0.75, 0.2391),
	&"yard_reel": Vector3(1.0938, 1.0663, 0.6662),
}

## Types of the exterior kit to walk over or through.
const FLAT_TYPES: PackedStringArray = ["flower_bed", "grass_tuft", "street_plate", "parking_bays"]
## Types that meet the ground in one post or trunk, with its thickness. They are placed and collide by it.
const POSTS := {
	"tree": 0.4, "street_tree": 0.5, "utility_pole": 0.35, "traffic_light": 0.25, "road_sign": 0.12, "flagpole": 0.2, "house_mailbox": 0.25,
}
const CATALOG := "res://addons/foundation/city/kit/exterior.json"
const LIBRARY := "res://addons/foundation/city/kit/exterior.res"

## Everything below comes from the catalogue of the exterior kit; pack_exterior.gd writes it.
static var _catalog: Dictionary = (load(CATALOG) as JSON).data
## Per exterior piece: {"type", "min", "max", "anchors", "color"}. Wall pieces hang from their origin.
static var PIECES := _pieces()
## Outline of every piece, indoors and out.
static var SIZES := _sizes()
## Piece names by every leading part of the name: "tree", "tree_round" and "tree_round_2".
static var GROUPS := _groups()
## Pieces to walk over.
static var FLAT := _flat()
## Pieces whose solid part is smaller than their outline: [centre, size].
static var SOLID := _solid()
## The twelve looks, "<district>_<era>".
static var STYLES: Dictionary = _catalog["styles"]
static var PURPOSES: Dictionary = _catalog["purposes"]
## Average colour of each wall, roof and ground texture.
static var TONES: Dictionary = _catalog["tones"]


var _meshes: Dictionary = {}
var _library: MeshLibrary


## Returns the kit mesh, or a plain box of the same size when the asset cannot be loaded.
func mesh(asset: StringName) -> Mesh:
	if _meshes.has(asset):
		return _meshes[asset]
	var found: Mesh
	if _library == null and PIECES.has(asset) and ResourceLoader.exists(LIBRARY):
		_library = load(LIBRARY)
		for id in _library.get_item_list():
			_meshes[StringName(_library.get_item_name(id))] = _library.get_item_mesh(id)
		if _meshes.has(asset):
			return _meshes[asset]
	var path := FOLDER + String(asset) + ".gltf"
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			var root := scene.instantiate()
			for node in root.find_children("*", "MeshInstance3D", true, false):
				found = (node as MeshInstance3D).mesh
				break
			root.free()
	if found == null:
		found = _fallback(asset)
	_meshes[asset] = found
	return found


## Loads everything now, so worker threads only ever read.
func warm() -> void:
	for asset: StringName in SIZES:
		mesh(asset)


## Texture of a wall, roof or ground of the exterior kit, or null.
func surface(name: String) -> Texture2D:
	mesh(&"hedge_square")
	return _library.get_meta(&"surfaces").get(name) if _library != null else null


## The piece itself, or one of a group such as "tree_round", chosen by `pick`.
static func one_of(name: StringName, pick: int) -> StringName:
	if SIZES.has(name):
		return name
	var group: Array = GROUPS[name]
	return group[posmod(pick, group.size())]


static func anchor(asset: StringName, name: String) -> Vector3:
	var at: Array = PIECES[asset]["anchors"][name]
	return Vector3(at[0], at[1], at[2])


static func _pieces() -> Dictionary:
	var out := {}
	for id: String in _catalog["pieces"]:
		out[StringName(id)] = _catalog["pieces"][id]
	return out


static func _sizes() -> Dictionary:
	var out := INDOOR.duplicate()
	for id: StringName in PIECES:
		var low: Array = PIECES[id]["min"]
		var high: Array = PIECES[id]["max"]
		out[id] = Vector3(high[0] - low[0], high[1] - low[1], high[2] - low[2])
	return out


static func _groups() -> Dictionary:
	var out := {}
	for id: StringName in PIECES:
		var parts := String(id).split("_")
		for count in range(1, parts.size() + 1):
			(out.get_or_add(StringName("_".join(parts.slice(0, count))), []) as Array).append(id)
	return out


static func _flat() -> Array[StringName]:
	var out: Array[StringName] = [&"rug_large"]
	for id: StringName in PIECES:
		if PIECES[id]["type"] in FLAT_TYPES or String(id).begins_with("shrub_loose") or String(id).begins_with("shrub_flowering"):
			out.append(id)
	return out


static func _solid() -> Dictionary:
	var out := {
		&"street_lamp": [Vector3(-0.25, 1.7, 0.0), Vector3(0.2, 3.4, 0.2)],
		&"street_shelter": [Vector3(0.0, 1.3, -0.42), Vector3(3.2, 2.6, 0.5)],
		&"play_equipment_swings": [Vector3(0.0, 1.1, 0.0), Vector3(0.1, 0.1, 0.1)],
	}
	for id: StringName in PIECES:
		var type: String = PIECES[id]["type"]
		if POSTS.has(type):
			var foot := anchor(id, "foot")
			var high: float = PIECES[id]["max"][1]
			out[id] = [Vector3(foot.x, high * 0.5, foot.z), Vector3(POSTS[type], high, POSTS[type])]
		elif type == "pergola":
			out[id] = [Vector3(0.0, 2.4, 0.0), Vector3(3.2, 0.1, 2.6)]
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
