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
	"street_lamp": 0.2, "banner_pole": 0.3, "walk_signal": 0.2,
}
## One model to walk into: solid walls, an open door and no floor.
const HOLLOW: PackedStringArray = ["home", "garage", "garage_frame"]
## Parts of castles that one walks through or on, see Builder._add_rampart().
const CLIMBED: PackedStringArray = ["castle_wall", "castle_wall_stair", "castle_gate_frame", "castle_gate_leaf", "castle_tower", "drawbridge_frame", "drawbridge_leaf"]
## Pieces for rooms whose origin lies at their back, and not in the middle.
const BACKED: PackedStringArray = ["cinema_screen", "vault_door", "toilet_cubicle", "cubicle_end", "urinal", "stage_unit_steps"]
## Pieces for rooms with a door of their own.
const GATED: PackedStringArray = ["cell_gate", "toilet_cubicle"]
## Large pieces to walk through that collide as they are drawn.
const TRACED: PackedStringArray = ["great_arch", "stone_circle"]
## Roofs on posts, to walk under.
const SHELTERS: PackedStringArray = ["gantry_sign", "pergola", "camo_net", "station_canopy", "hospital_canopy", "cemetery_gate", "plank_bridge"]
## Pieces of a period's kit that do not belong there.
const FOREIGN := {
	&"western": ["smokestack_steel", "utility_pole_transformer", "utility_pole_lamp"], &"medieval": ["smokestack"],
	&"modern": ["street_lamp_nightclub"], &"tribal": ["flagpole_striped"], &"future": ["banner_pole_tall_banner"],
}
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

## Parts of a piece and versions of it, which are asked for by their full name and never chosen from a group.
const PARTS: PackedStringArray = ["far_twin", "door_frame", "door_leaf", "inner_frame", "inner_leaf", "double_frame", "double_leaf", "roller_frame", "roller_curtain", "cell_gate_frame", "cell_gate_leaf", "cubicle_frame", "cubicle_leaf", "garage_frame", "garage_leaf", "storefront_open", "mall_front_open", "station_front_open"]
## Fronts as wide as a shop, with the door in them.
const WIDE_FRONTS: PackedStringArray = ["mall_front", "station_front"]
const GLAZED: PackedStringArray = ["tower_wall", "tower_base", "tower_entrance"]
const VERSIONS: PackedStringArray = ["_amber", "_green", "_3x3", "_4x4"]

const ARMS: PackedStringArray = ["dagger", "sword", "wand", "rune_gun", "rune_sword", "pistol", "smg", "rifle", "shotgun", "launcher"]

## Loose gravel is warmer than the stone of the kit.
const GRAVEL := "9e8c79"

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
## Pieces made to go together, by the name of their family and their type.
static var FAMILIES: Dictionary
## Pieces to walk over.
static var FLAT: Dictionary
## Pieces whose solid part is smaller than their outline: [centre, size].
static var SOLID: Dictionary
## Looks of buildings by "<district>_<age>", and what each purpose of a building needs.
static var STYLES: Dictionary
static var PURPOSES: Dictionary
## The colour that walls, roofs and families of towers have from afar.
static var SEEN: Dictionary
## Walls that are nothing but ivy.
static var LEAFY: Array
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
	TONES["ground_gravel"] = GRAVEL
	finishes = _catalog["finishes"]
	PIECES = {}
	TYPES = {}
	FAMILIES = {}
	for id: String in _catalog["pieces"]:
		var piece: Dictionary = _catalog["pieces"][id]
		if FOREIGN.get(period, []).any(func(start: String) -> bool: return id.begins_with(start)):
			continue
		if piece.has("holds"):
			piece["stock"] = _most(piece["holds"])
			piece.erase("holds")
		PIECES[StringName(id)] = piece
		TYPES[piece["type"]] = true
		if piece.has("family") and not id.contains("@"):
			(FAMILIES.get_or_add(piece["family"], {}).get_or_add(piece["type"], []) as Array).append(StringName(id))
	# What colour the boards of signs have and which walls are all leaves, see kit/boards.gd.
	var baked: Dictionary = (load(FOLDER + "boards.json") as JSON).data[String(period)] if ResourceLoader.exists(FOLDER + "boards.json") else {}
	for id: String in baked.get("faces", {}):
		if PIECES.has(StringName(id)):
			PIECES[StringName(id)]["faces"] = baked["faces"][id]
	LEAFY = baked.get("leafy", [])
	SEEN = baked.get("seen", {})
	# Tower pieces have no twin without glass in the kit: mesh() makes it.
	for id: StringName in PIECES.keys():
		if PIECES[id]["type"] in GLAZED and PIECES[id].has("glass"):
			PIECES[id]["open"] = "%s_unglazed" % id
			PIECES[StringName(PIECES[id]["open"])] = (PIECES[id] as Dictionary).merged({"glazed": id})
	_indoor = {}
	for style: String in FURNITURE:
		for type: String in FURNITURE[style].keys():
			FURNITURE[style][type] = (FURNITURE[style][type] as Array).filter(func(id: String) -> bool: return PIECES.has(StringName(id)))
			if FURNITURE[style][type].is_empty():
				FURNITURE[style].erase(type)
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
		for twin: StringName in PIECES:
			if PIECES[twin].has("glazed"):
				_meshes[twin] = _unglazed(_meshes[PIECES[twin]["glazed"]], PIECES[twin]["glass"])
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


## The glass of a front, as rectangles on the wall seen from its origin.
static func panes(asset: StringName) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var glass: Array = PIECES[asset].get("glass", [])
	for pane: Array in (glass if glass.is_empty() or glass[0] is Array else [glass]):
		out.append(Rect2(pane[0], pane[1], pane[2] - pane[0], pane[3] - pane[1]))
	return out


## Where people walk through a front.
static func doorway(asset: StringName) -> Rect2:
	var way: Array = PIECES[asset].get("doorway", [0.0, 0.0, 0.0, 0.0])
	return Rect2(way[0], way[1], way[2] - way[0], way[3] - way[1])


## The piece of some type that belongs to a family, or nothing.
static func member(family: String, type: String, pick := 0, age: StringName = &"") -> StringName:
	var list: Array = FAMILIES.get(family, {}).get(type, [])
	return one_of(list[posmod(pick, list.size())], pick, age) if not list.is_empty() else &""


## The name of a part of a door: "_frame", "_leaf" or "_leaf_right". Empty when it has none.
static func door_part(asset: StringName, part: String) -> StringName:
	var name := String(asset).split("@")
	name[0] += part
	return StringName("@".join(name)) if PIECES.has(StringName("@".join(name))) else &""


## How a door opens: swing, slide, lift, tilt, curtain, turn, vanish, or fixed when it does not.
static func opens(asset: StringName) -> String:
	var leaf := door_part(asset, "_leaf")
	return PIECES[leaf].get("opens", "swing") if not leaf.is_empty() else "fixed"


## The piece that is a front without its glass, which the builder puts into the wall behind it.
static func unglazed(asset: StringName) -> StringName:
	return StringName(PIECES[asset].get("open", asset))


## A copy without the triangles that lie in the glass.
static func _unglazed(source: Mesh, glass: Array) -> Mesh:
	var out := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
		var kept := PackedInt32Array()
		for index in range(0, indices.size(), 3):
			var low := points[indices[index]].min(points[indices[index + 1]]).min(points[indices[index + 2]])
			var high := points[indices[index]].max(points[indices[index + 1]]).max(points[indices[index + 2]])
			if low.x < glass[0] - 0.02 or low.y < glass[1] - 0.02 or high.x > glass[2] + 0.02 or high.y > glass[3] + 0.02 or absf(low.z - glass[4]) > 0.012 or absf(high.z - glass[4]) > 0.012:
				kept.append_array(indices.slice(index, index + 3))
		if kept.is_empty():
			continue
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
		group = group.filter(func(id: StringName) -> bool: return not PIECES.has(id) or id == name or String(name).begins_with(type_of(id)))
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


## A shelf or case with any of these goods on it, if possible of the same style or else the same time. Failing
## that one with all sorts of things, but never one with weapons. A shop has no case rather than a wrong one.
static func stocked(type: String, goods: Array, style: String, pick: int) -> StringName:
	var best: Array = []
	var least := 100
	var any := false
	for other: String in FURNITURE:
		var strange := 0 if other == style else (1 if other.get_slice("_", 1) == style.get_slice("_", 1) else 2)
		for id: String in FURNITURE[other].get(type, []):
			any = true
			var stock: String = PIECES[StringName(id)].get("stock", "")
			if not stock in goods and (stock in ARMS or type == "display_case" and not goods.is_empty() and not stock.is_empty()):
				continue
			var cost := strange + (0 if stock in goods else (10 if stock.is_empty() else 20))
			if cost < least:
				least = cost
				best = []
			if cost == least:
				best.append(StringName(id))
	if not any:
		return furniture(type, style, pick)
	return best[posmod(pick, best.size())] if not best.is_empty() else &""


## What there is most of in a list of [type, style, number, place].
static func _most(holds: Array) -> String:
	var counts := {}
	for thing: Array in holds:
		counts[thing[0]] = counts.get(thing[0], 0) + 1
	return counts.keys().reduce(func(most: String, kind: String) -> String: return kind if most.is_empty() or counts[kind] > counts[most] else most, "")


## Where the middle of a piece lies on the floor, as seen from its origin.
static func middle(asset: StringName) -> Vector3:
	return center(asset) if type_of(asset) in BACKED or type_of(asset) == "cubicle_frame" else Vector3.ZERO


## The same for pieces outdoors, where many stand with their back or a corner at their origin.
static func center(asset: StringName) -> Vector3:
	if not PIECES.has(asset):
		return Vector3.ZERO
	var low: Array = PIECES[asset]["min"]
	var high: Array = PIECES[asset]["max"]
	return Vector3((low[0] + high[0]) * 0.5, 0.0, (low[2] + high[2]) * 0.5)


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
		if _indoor.has(PIECES[id]["type"]) or PIECES[id].has("glazed") or name.contains("@") or PIECES[id]["type"] in PARTS or Array(VERSIONS).any(func(version: String) -> bool: return name.contains(version)):
			continue
		var parts := name.split("_")
		for count in range(1, parts.size() + 1):
			var name_of_type := "_".join(parts.slice(0, count))
			# Whoever asks for a wall wants no corner of one.
			if not TYPES.has(name_of_type) or name_of_type == PIECES[id]["type"]:
				(out.get_or_add(StringName(name_of_type), []) as Array).append(id)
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
		elif type == "overpass":
			var low := Vector3(PIECES[id]["min"][0], PIECES[id]["min"][1], PIECES[id]["min"][2])
			out[id] = [low + SIZES[id] * 0.5, SIZES[id]]
		elif type in BACKED:
			out[id] = [middle(id) + Vector3.UP * high * 0.5, SIZES[id]]
		elif type == "cubicle_frame":
			# The wall on its left.
			out[id] = [Vector3(-0.57, high * 0.5, SIZES[id].z * 0.5), Vector3(0.06, high, SIZES[id].z)]
		elif type.begins_with("stage_unit"):
			out[id] = [Vector3(0.0, 0.45, 0.0), Vector3(2.0, 0.9, 2.0)]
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
