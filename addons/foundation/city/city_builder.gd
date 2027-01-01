extends RefCounted

## Turns an area result and its CityPlan into disposable nodes: terrain, streets, textured
## buildings with real doorways, stairs, elevators, walls, furniture and collision. Holds no authority of its own.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const AreaBuilder = preload("res://addons/foundation/world_to_chair/area_scene_builder.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Doors = preload("res://addons/foundation/city/city_doors.gd")
const Elevator = preload("res://addons/foundation/city/city_elevator.gd")
const SurfaceDrape = preload("res://addons/foundation/runtime/surface_drape.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Paving = preload("res://addons/foundation/city/city_paving.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")
const Streets = preload("res://addons/foundation/city/city_streets.gd")
const Style = preload("res://addons/foundation/city/city_style.gd")
const Grounds = preload("res://addons/foundation/city/city_grounds.gd")
const Water = preload("res://addons/foundation/city/city_water.gd")
const Pixel = preload("res://addons/foundation/city/pixel/pixel.gd")
const Lights = preload("res://addons/foundation/city/city_lights.gd")
const Letters := preload("res://addons/foundation/city/city_letters.gd")
const Brands := preload("res://addons/foundation/city/city_brands.gd")

const WALL := Planner.WALL
const PARTITION := Planner.PARTITION
const CEILING_DROP := Planner.CEILING
const TEXTURE_METERS := 2.0
## Skirting and door linings indoors.
const TRIM := Color(0.25, 0.37, 0.38)
const PLASTER := Color(0.93, 0.9, 0.82)
## Which of the kit's room linings a room takes. Rooms in neither list are "home" in homes and "public" elsewhere.
const LININGS := {
	"wet": [&"bathroom", &"ensuite", &"wc", &"laundry", &"kitchen", &"galley", &"exam", &"lab", &"med_bay", &"laboratory", &"mess", &"canteen", &"pharmacy", &"washroom", &"surgery", &"changing"],
	"work": [&"storage", &"stock", &"warehouse", &"control_room", &"bunk_room", &"armoury", &"tack_room", &"still", &"core_room", &"shelter", &"gym", &"cells", &"engine_hall", &"workshop", &"vault"],
	"grand": [&"lobby", &"great_room", &"theatre", &"cinema", &"cinema_foyer", &"theatre_foyer", &"casino", &"bank", &"nave", &"shrine", &"great_hall", &"parlour", &"saloon", &"council_chamber", &"courtroom", &"library"],
}
## Shapes of ceiling lamps for such rooms, where the period has one.
const LAMP_SHAPES := {
	"wet": ["strip_light", "cone_pendant", "cage_lamp", "globe_pendant", "hung_lantern"], "work": ["strip_light", "cone_pendant", "cage_lamp", "hung_lantern", "bare_bulb"],
	"grand": ["chandelier", "deco_tiers", "candle_ring", "antler_ring", "wagon_wheel", "halo_ring"],
}
const SIDEWALK := Color(0.56, 0.56, 0.54)
const WALK := "ground_paving"
## Indoor things keep this much of their own colour where no lamp reaches them.
const INDOOR_GLOW := 0.06
## and this much of the light of the sky.
const INDOOR_SKY := 0.4
## Furniture is on this layer too, which suns leave out of their shadows: a roof covers it anyway.
const INDOOR_LAYER := 2
## Shop windows and tower walls: seen from afar or shut, the glass shows a drawn room.
const GLAZED: Array[String] = ["storefront", "tower_wall", "mall_front", "station_front", "tower_top", "tower_crown", "window"]
## Colour, energy and reach of the light of each kind of lamp, and how far below its top it hangs.
const LAMPS := {
	"street_lamp": [Color("ffc987"), 14.0, 13.0, 0.45], "ceiling_lamp": [Color("ffe2b0"), 2.1, 8.0, 0.3],
	"floor_lamp": [Color("ffc987"), 0.7, 4.0, 0.2], "floodlight": [Color("e6ecff"), 15.0, 28.0, 0.6],
	"station_canopy": [Color("e6ecff"), 3.0, 10.0, 0.95],
	"hearth": [Color("ff9a4d"), 1.2, 5.5, 1.6], "wall_fitting": [Color("ffc987"), 1.0, 5.0, 0.0],
}
const FIRE := [Color("ff9a4d"), 1.6, 7.0]
## What ceilings are made of; plain plaster where a period is not listed.
const CEILINGS := {
	&"modern": "inner_smooth_c7dcd0", &"western": "floor_planks_966c6c", &"primitive": "inner_hide_ab947a", &"tribal": "inner_weave_fbb954",
	&"wasteland": "inner_peeling_92a984", &"future": "inner_hull_7f708a", &"medieval": "floor_planks_966c6c",
}
const PAINT := Color(0.93, 0.9, 0.76)
const STEP := Color(0.62, 0.52, 0.42)
const STEEL := Color(0.68, 0.71, 0.74)
const STEPS := 10
## Collision layer of the visible steps of stairs, see _add_treads().
const TREADS := 2
const GUARD := 0.1
const RAIL_HEIGHT := 1.0
## Furniture cannot be seen from outside, so it is only drawn from this close to its building.
const INDOOR_RANGE := 35.0
## Full racks and shelves have thousands of triangles. From this far on a plain twin with the same look stands in,
## for all those within the same few metres together.
const FULL_RANGE := 7.0
const FULL_CELL := 3.0
## Small outdoor pieces are grouped by cells of this size and drawn from closer by.
const DETAIL_CELL := 64.0
const DETAIL_RANGE := {"crop_field": 240.0, 
	"flower_bed": 80.0, "grass_tuft": 60.0, "shrub": 100.0, "hedge": 170.0, "fence": 130.0, "garden_wall": 150.0, "gate": 130.0, "car": 220.0,
	"wall_fitting": 70.0, "balcony": 170.0, "fire_escape": 200.0, "awning": 130.0, "sign": 110.0, "cornice": 150.0, "parapet": 190.0, "band": 170.0,
	"plinth": 120.0, "pilaster": 170.0, "street_plate": 45.0, "house_mailbox": 70.0, "road_sign": 110.0, "road_works": 90.0, "guard_rail": 160.0,
	"parking_gear": 90.0, "utility_pole": 330.0, "shop_sign": 110.0, "storefront": 230.0, "entrance": 170.0, "door": 170.0,
	"window": 100.0, "tower_wall": 150.0, "tower_base": 150.0, "tower_entrance": 150.0, "tower_ledge": 200.0, "tower_pier": 150.0, "tower_corner_outer": 150.0, "tower_corner_wide": 150.0,
	"tower_corner_inner": 150.0, "tower_band": 150.0, "tower_band_corner_outer": 150.0, "tower_band_corner_wide": 150.0, "tower_band_corner_inner": 150.0,
	"tower_ledge_corner_outer": 200.0, "tower_ledge_corner_wide": 200.0, "tower_ledge_corner_inner": 200.0,
	"mansard": 170.0, "roof_deck": 130.0, "roof_dormer": 200.0, "roof_lantern": 170.0, "porch": 200.0, "stoop": 130.0, "rooftop_unit": 170.0,
}
## Farther away than this a window is also there as one flat picture. Less than the range of the real one,
## because the two are measured from the middles of different groups.
const FAR_WINDOW := 60.0
## Trim too shallow for its shadow to be missed.
const NO_SHADOW: Array[String] = ["window", "cornice", "band", "plinth", "pilaster", "wall_fitting", "door", "grass_tuft", "street_plate", "parking_bays", "shop_sign", "flower_bed", "wall_growth", "cable_tangle", "wainscot", "room_cornice", "door_casing",
	# The plain walls behind these throw the shadow.
	"storefront", "tower_wall", "tower_base", "tower_entrance", "tower_ledge", "tower_pier", "tower_band", "tower_corner_outer", "tower_corner_wide", "tower_corner_inner",
	"tower_band_corner_outer", "tower_band_corner_wide", "tower_band_corner_inner", "tower_ledge_corner_outer", "tower_ledge_corner_wide", "tower_ledge_corner_inner", "mansard", "sign", "corner", "entrance"]
## Nor are things lower than this.
const LOW := 0.7
## Lawns and squares larger than this, in square metres, are there in the distance too.
const FAR_PATCH := 80.0


## Triangle buffers for one pattern and palette row of the shared material.
class Surface:
	extends RefCounted
	var look: Vector2
	var scale := 1.0 / TEXTURE_METERS
	var tint := Color.WHITE
	## Texels to the edges above, below, left and right, per vertex. Only walls of houses have them.
	var rims := PackedFloat32Array()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()

	## Which colour of the palette is nearest to a colour, and the middle tone of every palette row.
	static var _nearest := PackedByteArray()
	static var _middle := PackedColorArray()
	static var _rows: Dictionary = {}

	func _init(p_look: Vector2) -> void:
		look = p_look

	static func use_palette(nearest: Image, palette: Image) -> void:
		var middle := PackedColorArray()
		for row in palette.get_height():
			middle.append(palette.get_pixel(2, row))
		_middle = middle
		_rows = {}
		for row in range(Pixel.LAYERS.size(), middle.size()):
			if not _rows.has(middle[row]):
				_rows[middle[row]] = row
		_nearest = nearest.get_data()

	static func row_for(row: int, tone: Color) -> int:
		if tone == Color.WHITE:
			return row
		if row == Pixel.LAYERS.size() and _rows.has(tone):
			# Paint in a colour of the palette is that colour, the table of the nearest ones is coarser.
			return _rows[tone]
		var want := (_middle[row] * tone).clamp()
		return Pixel.LAYERS.size() + Pixel.FIXED.size() + _nearest[roundi(want.g * 31.0) * 1024 + roundi(want.b * 31.0) * 32 + roundi(want.r * 31.0)]

	## The colour of the palette nearest to a colour.
	static func snap(tone: Color) -> Color:
		return _middle[row_for(Pixel.LAYERS.size(), tone)]

	func triangle(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
		if (b - a).cross(c - a).dot(normal) > 0.0:
			var swap := b
			b = c
			c = swap
		for point: Vector3 in [a, b, c]:
			vertices.append(point)
			normals.append(normal)
			colors.append(color)
			if absf(normal.y) > 0.7:
				uvs.append(Vector2(point.x, point.z) * scale)
			else:
				uvs.append(Vector2(point.dot(Vector3(-normal.z, 0.0, normal.x).normalized()), -point.y) * scale)

	## Ground triangles that already wind the right way, many at once.
	func ground(points: PackedVector3Array, color: Color) -> void:
		var up := PackedVector3Array()
		up.resize(points.size())
		up.fill(Vector3.UP)
		var tone := PackedColorArray()
		tone.resize(points.size())
		tone.fill(color)
		var flat := PackedVector2Array()
		flat.resize(points.size())
		for index in points.size():
			flat[index] = Vector2(points[index].x, points[index].z) * scale
		vertices.append_array(points)
		normals.append_array(up)
		colors.append_array(tone)
		uvs.append_array(flat)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
		triangle(a, b, c, normal, color)
		triangle(a, c, d, normal, color)

	## `shade` darkens the sides, for unshaded parts that would otherwise lose their edges.
	func box(frame: Transform3D, size: Vector3, color: Color, shade := 0.0) -> void:
		var half := size * 0.5
		for axis in range(3):
			for side: float in [-1.0, 1.0]:
				var normal := Vector3.ZERO
				normal[axis] = side
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = half[(axis + 1) % 3]
				var v := Vector3.ZERO
				v[(axis + 2) % 3] = half[(axis + 2) % 3]
				var center := normal * half[axis]
				quad(frame * (center - u - v), frame * (center + u - v), frame * (center + u + v), frame * (center - u + v), (frame.basis * normal).normalized(), color.darkened(shade * [0.6, 0.0, 1.0][axis]))

	## Puts all surfaces that share a material into one, which makes them one draw call.
	static func add_all(mesh: ArrayMesh, list: Array, material: Material) -> void:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var points := PackedVector3Array()
		var sides := PackedVector3Array()
		var spots := PackedVector2Array()
		var looks := PackedVector2Array()
		var edges := PackedFloat32Array()
		var edged := list.any(func(surface: Surface) -> bool: return not surface.rims.is_empty())
		for surface: Surface in list:
			var count := surface.vertices.size()
			points.append_array(surface.vertices)
			sides.append_array(surface.normals)
			spots.append_array(surface.uvs)
			var same := PackedVector2Array()
			same.resize(count)
			same.fill(surface.look)
			# A coloured surface takes the palette row that comes nearest to its colour.
			var last := Color.WHITE
			var look := surface.look
			for index in count:
				var tone := surface.colors[index]
				if tone != last:
					last = tone
					look = Vector2(surface.look.x, row_for(int(surface.look.y), tone * surface.tint))
				elif index == 0 and surface.tint != Color.WHITE:
					look = Vector2(surface.look.x, row_for(int(surface.look.y), tone * surface.tint))
				same[index] = look
			looks.append_array(same)
			if edged:
				edges.append_array(surface.rims)
				edges.resize(points.size() * 4)
		if points.is_empty():
			return
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = sides
		arrays[Mesh.ARRAY_TEX_UV] = spots
		arrays[Mesh.ARRAY_TEX_UV2] = looks
		if edged:
			Pixel.put_rims(arrays, edges)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Pixel.FORMAT if edged else 0)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)

	## Adds such glass to a mesh. The rooms of every wall differ.
	static func add_glass(mesh: ArrayMesh, surface: Surface, material: Material) -> void:
		if surface.vertices.is_empty():
			return
		surface.look = Vector2(Pixel.LAYERS.find("glass"), 0.0)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surface.vertices
		arrays[Mesh.ARRAY_NORMAL] = surface.normals
		arrays[Mesh.ARRAY_TEX_UV] = surface.uvs
		var looks := PackedVector2Array()
		for index in surface.vertices.size():
			looks.append(Vector2(surface.look.x, float(posmod(hash(surface.normals[index].snappedf(0.01)), 97)) / 97.0))
		arrays[Mesh.ARRAY_TEX_UV2] = looks
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)


## Kit meshes and materials. A streamed city shares one between all its tiles; after warm() it is
## only read, so worker threads can use it together.
class Assets:
	extends RefCounted
	var kit := Kit.new()
	## Pattern and palette row of everything that is not a kit piece.
	var looks: Dictionary = {}
	## The one material of everything out of doors; the same for furniture, which keeps some of its colour
	## in the shade; and one without light for the walls of rooms.
	var outdoors: ShaderMaterial
	var furniture: ShaderMaterial
	var rooms: ShaderMaterial
	## Flat pictures on the pieces, the second surface of their meshes.
	var sprites: ShaderMaterial
	## The same with drawn rooms behind their glass, the windows of shut houses, and panes in front of real rooms.
	var glazed: ShaderMaterial
	var windows: ShaderMaterial
	var pane := ShaderMaterial.new()
	## The light under a street lamp.
	var pool := ShaderMaterial.new()
	var pool_mesh := PlaneMesh.new()
	var flame_mesh := QuadMesh.new()
	var door := StandardMaterial3D.new()
	var wire := StandardMaterial3D.new()
	var terrain := ShaderMaterial.new()
	var letters := ShaderMaterial.new()
	var road := ShaderMaterial.new()
	var water := ShaderMaterial.new()

	func _init() -> void:
		door.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var box := load("res://addons/foundation/city/pixel/patterns.res") as Resource
		var patterns := Texture2DArray.new()
		patterns.create_from_images(Array(box.get_meta(&"images"), TYPE_OBJECT, &"Image", null))
		Surface.use_palette(box.get_meta(&"nearest"), box.get_meta(&"palette"))
		door.albedo_color = Surface.snap(STEEL.darkened(0.2))
		wire.albedo_color = Surface.snap(Color(0.09, 0.09, 0.1))
		var pictures := Texture2DArray.new()
		pictures.create_from_images(Array(box.get_meta(&"sprites"), TYPE_OBJECT, &"Image", null))
		sprites = Pixel.sprite_material(pictures, load("res://addons/foundation/city/pixel/sprite.gdshader"), box.get_meta(&"first_lit"))
		var shader := load("res://addons/foundation/city/pixel/pixel.gdshader") as Shader
		outdoors = Pixel.material(patterns, box.get_meta(&"palette"), shader)
		furniture = outdoors.duplicate()
		furniture.set_shader_parameter(&"glow", INDOOR_GLOW)
		furniture.set_shader_parameter(&"open_air", INDOOR_SKY)
		rooms = furniture.duplicate()
		var mirrors := Shader.new()
		mirrors.code = shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define GLASS")
		outdoors.shader = mirrors
		outdoors.set_shader_parameter(&"glass", float(Pixel.LAYERS.find("glass")))
		glazed = outdoors.duplicate()
		glazed.set_shader_parameter(&"rooms_behind", true)
		pane.shader = load("res://addons/foundation/city/pixel/pane.gdshader")
		for glass: ShaderMaterial in [outdoors, glazed, pane]:
			glass.set_shader_parameter(&"tones", ImageTexture.create_from_image(box.get_meta(&"palette")))
			glass.set_shader_parameter(&"nearest", ImageTexture.create_from_image(box.get_meta(&"nearest")))
			glass.set_shader_parameter(&"first_row", float(Pixel.LAYERS.size() + Pixel.FIXED.size()))
		windows = glazed.duplicate()
		windows.set_shader_parameter(&"by_uv", true)
		for ground: ShaderMaterial in [terrain, road]:
			ground.shader = load("res://addons/foundation/city/pixel/ground.gdshader")
			ground.set_shader_parameter(&"patterns", patterns)
			ground.set_shader_parameter(&"palette", ImageTexture.create_from_image(box.get_meta(&"palette")))
			ground.set_shader_parameter(&"nearest", ImageTexture.create_from_image(box.get_meta(&"nearest")))
			ground.set_shader_parameter(&"first_row", float(Pixel.LAYERS.size() + Pixel.FIXED.size()))
		terrain.set_shader_parameter(&"grass", float(Pixel.LAYERS.find("turf")))
		terrain.set_shader_parameter(&"bare", float(Pixel.LAYERS.find("gravel")))
		kit.skins = [outdoors, furniture, sprites, glazed]
		water.shader = load("res://addons/foundation/city/pixel/water.gdshader")
		pool.shader = load("res://addons/foundation/city/pixel/light_pool.gdshader")
		letters.shader = load("res://addons/foundation/city/pixel/letters.gdshader")
		letters.set_shader_parameter(&"sheet", load("res://addons/foundation/city/pixel/letters.png"))
		pool_mesh.size = Vector2(9.0, 9.0)
		pool_mesh.material = pool
		var flame := ShaderMaterial.new()
		flame.shader = load("res://addons/foundation/city/pixel/flame.gdshader")
		flame.set_shader_parameter(&"picture", load("res://addons/foundation/city/pixel/flames.png"))
		flame_mesh.center_offset.y = 0.5
		flame_mesh.material = flame
		road.set_shader_parameter(&"one_pattern", true)
		road.set_shader_parameter(&"bare", float(Pixel.LAYERS.find("asphalt")))
		for name: String in Kit.TONES:
			looks[name] = kit.surface(name)
		looks["ground_gravel"].y = Surface.row_for(Pixel.LAYERS.size(), Color(Kit.GRAVEL))
		var plain := Vector2(Pixel.LAYERS.find("plain"), Pixel.LAYERS.size())
		for name: String in ["paint", "ground", "indoor"]:
			looks[name] = plain
		for name: String in ["pane", "pane_lit"]:
			looks[name] = Vector2(Pixel.LAYERS.find(name), Pixel.LAYERS.size())
		looks["far"] = Vector2(Pixel.LAYERS.find("facade"), Pixel.LAYERS.size())
		looks["indoor_floor"] = looks[District.level().get("floor", "")] if District.level().has("floor") else Vector2(Pixel.LAYERS.find("planks"), Pixel.LAYERS.size() + 1)
		if District.level().has("road"):
			road.set_shader_parameter(&"bare", looks[District.level()["road"]].x)
			var dust := District.road_color()
			# As numbers: what is called a colour would be turned into a linear one on the way.
			road.set_shader_parameter(&"dye", Vector4(dust.r, dust.g, dust.b, 1.0))

	func warm() -> void:
		kit.warm()
		flame_mesh.get_mesh_arrays()
		pool_mesh.get_mesh_arrays()   # built here, not by a worker thread

	## How bright lamps, signs and lit windows are, how much light lamps throw on the ground, how many rooms
	## have a light on, and the sky that glass mirrors.
	func set_lights(shine: float, pools: float, lit := 0.1, low := Color("8fd3ff"), top := Color("4d65b4")) -> void:
		letters.set_shader_parameter(&"shine", shine)
		for material: ShaderMaterial in [outdoors, furniture, rooms, sprites, glazed, windows]:
			material.set_shader_parameter(&"shine", shine)
		pool.set_shader_parameter(&"strength", pools)
		for glass: ShaderMaterial in [outdoors, glazed, windows, pane]:
			glass.set_shader_parameter(&"lamps", lit)
			glass.set_shader_parameter(&"sky_low", Vector3(low.r, low.g, low.b))
			glass.set_shader_parameter(&"sky_top", Vector3(top.r, top.g, top.b))

	func piece_material(asset: StringName, outside: bool) -> Material:
		return furniture if not outside else (glazed if Kit.type_of(asset) in GLAZED else outdoors)

	func surface(name: String) -> Surface:
		var out := Surface.new(looks[name] if looks.has(name) else kit.surface(name.trim_prefix("indoor:")))
		if name == "far":
			out.scale = 0.25
		# Rooms of other periods have walls of their own tone.
		if name == "indoor":
			out.tint = Color(District.level().get("plaster", "ffffff"))
		return out


## Shared state of one build call.
class Context:
	extends RefCounted
	var result: Gen.AreaResult
	var assets: Assets
	## Instance transforms by cell of the area and asset.
	var instances: Dictionary = {}
	var surfaces: Dictionary = {}
	## Panes of houses nobody can enter, see _glaze().
	var glass: Surface
	## Furniture is grouped by floor, so that the floors hide each other's.
	var by_floor := false

	func _init(p_result: Gen.AreaResult, p_assets: Assets) -> void:
		result = p_result
		assets = p_assets if p_assets != null else Assets.new()
		glass = assets.surface("paint")

	func place(asset: StringName, transform: Transform3D, scale := Vector3.ONE) -> void:
		var cell := Vector2i.ZERO
		if by_floor:
			cell = Vector2i(0, floori(transform.origin.y / 3.0))
			if Kit.PIECES.has(asset) and Kit.PIECES[asset].has("far"):
				cell.x = hash((Vector2(transform.origin.x, transform.origin.z) / FULL_CELL).floor())
		elif _range(asset) > 0.0:
			cell = Vector2i.ONE + Vector2i(((Vector2(transform.origin.x, transform.origin.z) - result.rect.position) / DETAIL_CELL).floor())
		instances.get_or_add([cell, asset], []).append(transform * Transform3D(Basis.from_scale(scale), Vector3.ZERO))

	## How far away a small piece is drawn, or zero for pieces drawn at any distance.
	static func _range(asset: StringName) -> float:
		var type: String = Kit.PIECES[asset]["type"] if Kit.PIECES.has(asset) else ""
		return DETAIL_RANGE.get(type, 110.0 if Kit.SIZES[asset].y < 1.6 else 0.0)

	func surface(name: String) -> Surface:
		if not surfaces.has(name):
			surfaces[name] = assets.surface(name)
		return surfaces[name]

	func add_surfaces(parent: Node3D, name: String) -> void:
		var mesh := ArrayMesh.new()
		var lit := surfaces.keys().filter(func(key: String) -> bool: return not key.begins_with("indoor"))
		Surface.add_all(mesh, lit.map(func(key: String) -> Surface: return surfaces[key]), assets.outdoors)
		var unlit := surfaces.keys().filter(func(key: String) -> bool: return key.begins_with("indoor"))
		Surface.add_all(mesh, unlit.map(func(key: String) -> Surface: return surfaces[key]), assets.rooms)
		surfaces = {}
		Surface.add_glass(mesh, glass, assets.windows)
		glass = assets.surface("paint")
		if mesh.get_surface_count() > 0:
			var instance := MeshInstance3D.new()
			instance.name = name
			instance.mesh = mesh
			parent.add_child(instance)


## The whole area with every open building furnished.
static func build(result: Gen.AreaResult, plan: Planner.CityPlan, assets: Assets = null) -> Node3D:
	if assets == null:
		assets = Assets.new()
	var root := build_outside(result, plan, assets)
	for item in plan.enterable():
		root.get_node("Buildings/Building_%s" % item.building.stable_id).add_child(build_inside(result, item, assets))
		open_building(root, item)
	var lights := Lights.new()
	lights.name = "Lights"
	root.add_child(lights)
	# A tile of a streamed city goes on next door.
	if not result.inputs.has("tile"):
		_build_boundary(result, root)
	return root


## Everything visible from the street. Open buildings are shut and solid until build_inside() is
## added under their node and open_building() called.
static func build_outside(result: Gen.AreaResult, plan: Planner.CityPlan, assets: Assets) -> Node3D:
	var root := Node3D.new()
	root.name = "City"
	var context := Context.new(result, assets)
	for entry in plan.surfaces:
		_paint_cells(plan.ground, entry[0], entry[1])
	var region: Region = result.get_meta(&"region") if result.has_meta(&"region") else null
	build_terrain(plan.ground, root, assets, region)
	build_roads(result, root, assets, plan)
	var buildings := Node3D.new()
	buildings.name = "Buildings"
	root.add_child(buildings)
	for item in plan.buildings:
		_build_shell(context, buildings, item)
	for plot in plan.plots:
		if plot["kind"] == &"garage":
			_build_garage(context, buildings, plot)
	var afloat := build_waterside(context, root, region)
	context.add_surfaces(root, "Shells")
	var hiding := PackedVector3Array()
	for item in plan.buildings:
		var base := item.base()
		if not item.enterable:
			_add_prism(hiding, item.building.footprint, base - 1.0, base + item.building.height)
		for stage: Dictionary in item.look.stages:
			_add_prism(hiding, stage["outline"], base + stage["from"], base + stage["to"])
	_add_occluder(root, hiding)
	for piece in plan.street:
		context.place(piece["asset"], piece["transform"], piece.get("scale", Vector3.ONE))
	_build_instances(context, root, true)
	_build_props_collision(root, plan.street + afloat, context.assets.kit)
	_build_labels(root, plan, assets)
	_build_wires(root, plan.wires, assets)
	return root


## The river and the sea of a tile with all that belongs to them. Returns the pieces that need collision.
static func build_waterside(context: Context, root: Node3D, region: Region) -> Array[Dictionary]:
	var solid: Array[Dictionary] = []
	if region == null:
		return solid
	var tile := Region.tile_at(context.result.rect.get_center())
	if Water.has_water(region, tile):
		root.add_child(Water.build_water(region, tile, context.assets.water))
	var body := StaticBody3D.new()
	body.name = "Quays"
	root.add_child(body)
	for piece in Water.furnish(region, tile, context.surface(District.level().get("walk", WALK)), body):
		context.place(piece["asset"], piece["transform"], piece["scale"])
		if piece["solid"]:
			solid.append(piece)
	return solid


## The roads of the area in the surface of the period, with their pavements and what is painted on them, and
## everything else that covers the ground.
static func build_roads(result: Gen.AreaResult, root: Node3D, assets: Assets, plan: Planner.CityPlan = null) -> void:
	var paving: String = District.level().get("walk", WALK)
	if District.level().has("boards") and result.has_meta(&"region") and result.get_meta(&"region").zone(Region.tile_at(result.rect.get_center())) == Region.COMMERCIAL:
		# In front of shops in the Old West one walks on boards, above the mud.
		paving = District.level()["boards"]
	var surfaces := {"ground": assets.surface("ground"), paving: assets.surface(paving)}
	var streets := Streets.lines(result)
	var laying := Paving.new(result, surfaces["ground"], surfaces[paving])
	laying.kerb_color = SIDEWALK.lightened(0.25) if District.level()["motor"] else SIDEWALK
	laying.build(result.rect, streets, plan.drops if plan != null else ([] as Array[Dictionary]))
	if laying.road.is_empty():
		return
	if plan != null and not plan.flyovers.is_empty():
		var concrete := assets.surface("ground_concrete")
		var body := StaticBody3D.new()
		body.name = "Flyovers"
		root.add_child(body)
		for fly in plan.flyovers:
			laying.flyover(fly, concrete, body)
		var mesh := ArrayMesh.new()
		Surface.add_all(mesh, [concrete], assets.outdoors)
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		body.add_child(instance)
	for mark: Array in plan.marks if plan != null else []:
		var name: String = mark[2] if mark.size() > 2 else "ground"
		for part in Geometry2D.intersect_polygons(mark[0], Roads.box(result.rect)):
			(surfaces.get_or_add(name, assets.surface(name)) as Surface).ground(laying.sheet(part, laying.low + 0.03), mark[1])
	for patch in plan.paint if plan != null else []:
		var points := PackedVector3Array()
		var surface: Surface = surfaces.get_or_add(patch["surface"], assets.surface(patch["surface"]))
		surface.ground(_drape(points, plan.ground, patch["polygon"], patch["lift"]), patch["color"])
		for index in range(0, points.size(), 3):
			surface.triangle(points[index], points[index + 1], points[index + 2], Vector3.UP, patch["color"])
	var normals := PackedVector3Array()
	normals.resize(laying.road.size())
	normals.fill(Vector3.UP)
	var colors := PackedColorArray()
	colors.resize(laying.road.size())
	colors.fill(Color(0.18, 0.18, 0.2))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = laying.road
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var road := MeshInstance3D.new()
	road.name = "Roads"
	road.mesh = ArrayMesh.new()
	(road.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	road.material_override = assets.road
	var details := MeshInstance3D.new()
	details.name = "StreetDetails"
	details.mesh = ArrayMesh.new()
	Surface.add_all(details.mesh, surfaces.values(), assets.outdoors)
	for instance: MeshInstance3D in [road, details]:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)


## The ground with exact collision. Never reads a mesh back from the graphics card, which would make
## the main thread wait when this runs on a worker.
static func build_terrain(area: Gen.AreaResult, root: Node3D, assets: Assets, region: Region = null) -> void:
	var ground := Water.carved(area, region)
	# Streets lie on what they stand on: the ground is taken away below them, and people walk on the streets.
	var cover := Roads.cover(area, Streets.lines(area))
	var walked := ground.vertex_heights.duplicate()
	var raised := {1: Roads.TOP, 2: Roads.level(area)}
	if ground == area.terrain:
		ground = FoundationTerrainData.new(ground.seed, ground.grid_cells, ground.cell_size, ground.height_step, ground.chunk_cells, ground.generator_version, ground.content_pack_version)
		ground.cell_surfaces = area.terrain.cell_surfaces
		ground.cell_diagonals = area.terrain.cell_diagonals
		ground.vertex_heights = walked.duplicate()
	for index in cover.size():
		if cover[index] > 0:
			ground.vertex_heights[index] -= Roads.CUT
	var terrain := Node3D.new()
	terrain.name = "Terrain"
	root.add_child(terrain)
	var chunk_size := area.world.coordinate_system.get_chunk_world_size()
	for chunk in Gen.terrain_chunks(area.terrain):
		var origin := area.terrain_origin + Vector2(chunk) * chunk_size
		if not Rect2(origin, chunk_size).intersects(area.rect):
			continue
		var instance := MeshInstance3D.new()
		instance.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
		instance.mesh = FoundationTerrainMesher.build_mesh(ground, chunk, false)
		instance.material_override = assets.terrain
		instance.position = Vector3(origin.x, 0.0, origin.y)
		terrain.add_child(instance)
		if area.inputs.has("tile") and is_equal_approx(area.terrain.cell_size, 1.0):
			# Triangle soup takes the physics engine 80 ms per chunk, a height map next to nothing. It
			# splits some squares along the other diagonal, which moves the ground by 12 cm at most.
			var cells := area.terrain.get_chunk_cell_rect(chunk)
			var heights := PackedFloat32Array()
			for y in range(cells.position.y, cells.end.y + 1):
				for x in range(cells.position.x, cells.end.x + 1):
					var index := y * (area.terrain.grid_cells.x + 1) + x
					heights.append(walked[index] + raised.get(cover[index], 0.0))
			var field := HeightMapShape3D.new()
			field.map_width = cells.size.x + 1
			field.map_depth = cells.size.y + 1
			field.map_data = heights
			AreaBuilder._add_static_body(instance, "Collision", Transform3D(Basis.IDENTITY, Vector3(cells.size.x, 0.0, cells.size.y) * 0.5), field)
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(FoundationTerrainMesher.build_collision_faces(area.terrain, chunk))
		shape.backface_collision = true
		AreaBuilder._add_static_body(instance, "Collision", Transform3D.IDENTITY, shape)


static func _paint_cells(area: Gen.AreaResult, polygon: PackedVector2Array, type: int) -> void:
	var terrain := area.terrain
	if polygon.is_empty():
		for index in range(terrain.cell_surfaces.size()):
			terrain.cell_surfaces[index] = type
		return
	var bounds := FoundationBlockRecord._bounds_for_boundary(polygon)
	var limit := terrain.grid_cells - Vector2i.ONE
	var first := Vector2i(((bounds.position - area.terrain_origin) / terrain.cell_size).floor()).clamp(Vector2i.ZERO, limit)
	var last := Vector2i(((bounds.end - area.terrain_origin) / terrain.cell_size).floor()).clamp(Vector2i.ZERO, limit)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if Geometry2D.is_point_in_polygon(area.terrain_origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * terrain.cell_size, polygon):
				terrain.cell_surfaces[y * terrain.grid_cells.x + x] = type


## Like SurfaceDrape.append(), but takes squares that lie wholly inside straight from the grid, which
## makes covering a plot many times faster. Returns their triangles, wound to face up; the clipped ones
## along the edge go to `points`.
static func _drape(points: PackedVector3Array, area: Gen.AreaResult, polygon: PackedVector2Array, lift: float) -> PackedVector3Array:
	var whole := PackedVector3Array()
	var data := area.terrain
	var cell := data.cell_size
	var origin := area.terrain_origin
	var bounds := FoundationBlockRecord._bounds_for_boundary(polygon)
	if bounds.get_area() < 16.0:
		SurfaceDrape.append(points, area.sampler, origin, polygon, lift)
		return whole
	var limit := data.grid_cells - Vector2i.ONE
	var first := Vector2i(((bounds.position - origin) / cell).floor()).clamp(Vector2i.ZERO, limit)
	var last := Vector2i(((bounds.end - origin) / cell).floor()).clamp(first, limit)
	var inside: Dictionary = {}
	for y in range(first.y, last.y + 2):
		for x in range(first.x, last.x + 2):
			if Geometry2D.is_point_in_polygon(origin + Vector2(x, y) * cell, polygon):
				inside[Vector2i(x, y)] = true
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var corners: Array[Vector2i] = [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 1, y + 1), Vector2i(x, y + 1)]
			if inside.has(corners[0]) and inside.has(corners[1]) and inside.has(corners[2]) and inside.has(corners[3]):
				var p: Array[Vector3] = []
				for corner in corners:
					var at := origin + Vector2(corner) * cell
					p.append(Vector3(at.x, data.get_vertex_height(corner) + lift, at.y))
				if data.get_cell_diagonal(corners[0]) == FoundationTerrainData.TriangleDiagonal.NORTHWEST_SOUTHEAST:
					whole.append_array([p[0], p[1], p[2], p[0], p[2], p[3]])
				else:
					whole.append_array([p[0], p[1], p[3], p[1], p[2], p[3]])
				continue
			var a := origin + Vector2(x, y) * cell
			for piece in Geometry2D.intersect_polygons(polygon, PackedVector2Array([a, a + Vector2(cell, 0.0), a + Vector2(cell, cell), a + Vector2(0.0, cell)])):
				SurfaceDrape.append(points, area.sampler, origin, piece, lift)
	return whole


# --- Buildings

## Glass with a store or a staircase behind it.
const BLANK_GLASS := Color("4d5a7d")

## The outside of one building goes into the shared meshes; its node holds collision and, while
## nobody is near, a shut front door.
static func _build_shell(context: Context, parent: Node3D, item: Planner.BuildingPlan) -> void:
	var building := item.building
	var footprint := building.footprint
	var look: Style.Look = item.look
	var base := item.base()
	var top := base + building.height
	var ground := AreaBuilder._ground_min(context.result, footprint) - AreaBuilder.PLINTH_DEPTH
	var walls := context.surface(look.wall)
	var paint := context.surface("paint")

	var node := Node3D.new()
	node.name = "Building_%s" % building.stable_id
	node.set_meta("foundation_id", String(building.stable_id))
	node.set_meta("enterable", item.enterable)
	parent.add_child(node)
	if item.enterable:
		node.add_child(_make_shut(item, context.assets))
	else:
		var solid := StaticBody3D.new()
		solid.name = "Collision"
		node.add_child(solid)
		_add_solid(solid, footprint, ground, top)

	for wall in Planner.walls(item) + look.upper:
		var a: Vector2 = wall["a"]
		var along: Vector2 = wall["along"]
		var out: Vector2 = wall["out"]
		var length: float = wall["length"]
		# The closed floors of a house have walls of their own.
		var closed := wall.has("stage")
		var foot: float = wall["base"] if closed else base
		var head: float = foot + wall["high"] if closed else top
		var normal := Vector3(out.x, 0.0, out.y)
		var facing := Basis(Vector3.UP, atan2(out.x, out.y))
		var point := func(distance: float, height: float, depth: float) -> Vector3:
			var xz := a + along * distance - out * depth
			return Vector3(xz.x, foot + height, xz.y)
		var door: Rect2 = wall["door"]
		for rect: Rect2 in wall["openings"]:
			var spot: Vector3 = point.call(rect.get_center().x, rect.position.y, 0.0)
			context.place(StringName(look.windows[posmod(hash(Vector3i(spot * 10.0)), look.windows.size())]), Transform3D(facing, spot))
			if building.has_meta(&"church"):
				# Stained glass for the people inside as well.
				context.place(StringName(look.windows[0]), Transform3D(facing.rotated(Vector3.UP, PI), point.call(rect.get_center().x, rect.position.y, Planner.WALL)))
		var openings := Planner.holes(wall)
		if closed or not item.enterable:
			for gate in item.gates:
				if gate["wall"] == wall["index"]:
					# Shut for good, with the wall whole behind it.
					openings.erase(Planner.gate_rect(item, gate))
					var back: bool = gate.has("back")
					context.place(StringName(look.pieces["door"]) if back else gate["asset"], Transform3D(facing, point.call(gate["x"], 0.0, 0.0)), Vector3(Planner.BACK_DOOR.x / Style.KIT_DOOR.x, Planner.BACK_DOOR.y / Style.KIT_DOOR.y, 1.0) if back else Vector3(1.0, Planner.gate_scale(item, gate["asset"]), 1.0))
			_glaze(context.glass, wall, point, 0.1)
			if door.has_area():
				context.place(StringName(look.pieces["door"]), Transform3D(facing, point.call(door.get_center().x, 0.0, 0.0)), Vector3(door.size.x / Style.KIT_DOOR.x, 1.0, 1.0))
		if not look.family.is_empty():
			# The pieces of a tower are its wall. This is what closes it behind them.
			_wall_face(context.surface("far"), point, openings, length, head - foot, WALL - 0.01, normal, Style.tower_color(look))
			for rect: Rect2 in wall["blank"]:
				paint.quad(point.call(rect.position.x, rect.position.y, wall["glass"]), point.call(rect.end.x, rect.position.y, wall["glass"]), point.call(rect.end.x, rect.end.y, wall["glass"]), point.call(rect.position.x, rect.end.y, wall["glass"]), normal, BLANK_GLASS)
			context.surface(look.cladding).quad(point.call(0.0, ground - base, 0.0), point.call(length, ground - base, 0.0), point.call(length, 0.0, 0.0), point.call(0.0, 0.0, 0.0), normal, look.wall_color.darkened(0.12))
			continue
		var before := walls.vertices.size()
		_wall_face(walls, point, openings, length, head - foot, 0.0, normal, look.wall_color)
		# Dark lines down the corners of the house and under its roof.
		walls.rims.resize(before * 4)
		for index in range(before, walls.vertices.size()):
			var corner := walls.vertices[index]
			var distance := (Vector2(corner.x, corner.z) - a).dot(along)
			for far: float in [head - corner.y, 1000.0, distance, length - distance]:
				walls.rims.append(far * Pixel.PER_METRE)
		if closed:
			continue
		# Foundation wall below the ground floor.
		context.surface(look.cladding).quad(point.call(0.0, ground - base, 0.0), point.call(length, ground - base, 0.0), point.call(length, 0.0, 0.0), point.call(0.0, 0.0, 0.0), normal, look.wall_color.darkened(0.12))
	var covering := context.surface(look.covering)
	var indices := Geometry2D.triangulate_polygon(footprint)
	for index in range(0, indices.size(), 3):
		_flat(covering, [footprint[indices[index]], footprint[indices[index + 1]], footprint[indices[index + 2]]] as Array[Vector2], top, Vector3.UP, Color.WHITE)
	if look.roof != &"flat":
		for shape: Dictionary in Style.roof_shapes(look, building):
			_pitched_roof(context, item, shape, top, node)
	if building.has_meta(&"church"):
		var steeple := StaticBody3D.new()
		steeple.name = "Steeple"
		node.add_child(steeple)
		_add_solid(steeple, building.get_meta(&"church"), ground, base + (14.0 if not building.has_meta(&"cathedral") else 34.0))
		if building.has_meta(&"cathedral"):
			_add_solid(steeple, building.get_meta(&"cathedral")[1], ground, base + 34.0)
	if not look.stages.is_empty():
		var tower := StaticBody3D.new()
		tower.name = "Tower"
		node.add_child(tower)
		for stage: Dictionary in look.stages:
			_add_solid(tower, stage["outline"], base + stage["from"], base + stage["to"])
			if stage.has("mansard"):
				_mansard(covering, covering, stage, base, 0.12, Color.WHITE)
				continue
			if not look.family.is_empty():
				# Behind the glass of the tower, and all there is of it from afar.
				_stage_walls(context.surface("far"), stage, base, WALL + 0.02, Style.tower_color(look))
			_flat_polygon(covering, stage["outline"], base + stage["to"], Vector3.UP, Color.WHITE)
	for gate in item.gates:
		_add_way(paint, node, "Drive", gate["ramp"], ground)
	if item.enterable:
		_add_way(paint, node, "Ramp", item.ramp, ground)
	for part in look.parts:
		context.place(part["asset"], part["transform"], part["scale"])
	for box in look.boxes:
		paint.box(box["frame"], box["size"], box["color"])


## The ramp, steps or landing in front of a door. Feet walk on a smooth slope either way.
static func _add_way(paint: Surface, node: Node3D, title: String, ramp: Dictionary, ground: float) -> void:
	var way := StaticBody3D.new()
	way.name = title
	node.add_child(way)
	if ramp.has("landing"):
		var edge: Vector3 = ramp["top"] + ((ramp["bottom"] - ramp["top"]) * Vector3(1, 0, 1)).normalized() * ramp["landing"]
		var level := ramp.merged({"bottom": edge}, true)
		_add_box(way, AreaBuilder.ramp_transform(level), AreaBuilder.ramp_size(level))
		ramp = ramp.merged({"top": edge}, true)
	var frame := AreaBuilder.ramp_transform(ramp)
	var size := AreaBuilder.ramp_size(ramp)
	_add_box(way, frame, size)
	# A stoop of the kit shows its own steps.
	if ramp.has("kit"):
		return
	if ramp.has("steps"):
		_front_steps(paint, way, ramp, ground)
	else:
		paint.box(frame, size, SIDEWALK)


## What stands inside or behind this need not be drawn. Lies within the walls, so it never hides them.
static func _add_prism(hiding: PackedVector3Array, outline: PackedVector2Array, bottom: float, top: float) -> void:
	for part in Geometry2D.offset_polygon(outline, -0.35):
		for index in part.size():
			var a := part[index]
			var b := part[(index + 1) % part.size()]
			for corner: Array in [[a, bottom], [b, bottom], [b, top], [a, bottom], [b, top], [a, top]]:
				hiding.append(Vector3(corner[0].x, corner[1], corner[0].y))
		_add_cover(hiding, part, top - 0.35)


static func _add_cover(hiding: PackedVector3Array, outline: PackedVector2Array, height: float) -> void:
	for index in Geometry2D.triangulate_polygon(outline):
		hiding.append(Vector3(outline[index].x, height, outline[index].y))


static func _add_occluder(parent: Node3D, hiding: PackedVector3Array) -> void:
	if hiding.is_empty():
		return
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(hiding, PackedInt32Array(range(hiding.size())))
	var instance := OccluderInstance3D.new()
	instance.name = "Occluder"
	instance.occluder = shape
	parent.add_child(instance)


## The slopes and the flat top of a mansard roof.
static func _mansard(surface: Surface, covering: Surface, stage: Dictionary, base: float, depth: float, color: Color) -> void:
	var outline: PackedVector2Array = stage["outline"]
	var low := Geometry2D.offset_polygon(outline, -depth, Geometry2D.JOIN_MITER)[0] if depth > 0.0 else outline
	var top := Geometry2D.offset_polygon(outline, -MANSARD - depth, Geometry2D.JOIN_MITER)[0]
	for index in low.size():
		var a := low[index]
		var b := low[(index + 1) % low.size()]
		var out := -Planner._inward(low, a, b)
		# The offsets may start at different corners.
		var near := func(point: Vector2) -> Vector2: return Array(top).reduce(func(best: Vector2, each: Vector2) -> Vector2: return each if each.distance_squared_to(point) < best.distance_squared_to(point) else best)
		var c: Vector2 = near.call(b)
		var d: Vector2 = near.call(a)
		surface.quad(Vector3(a.x, base + stage["from"], a.y), Vector3(b.x, base + stage["from"], b.y), Vector3(c.x, base + stage["to"], c.y), Vector3(d.x, base + stage["to"], d.y), Vector3(out.x, 0.3, out.y).normalized(), color)
	_flat_polygon(covering, top, base + stage["to"], Vector3.UP, color)


## How far a mansard roof leans back over its storey.
const MANSARD := 0.95

## Plain walls of one part of a tower, `depth` behind its outline.
static func _stage_walls(surface: Surface, stage: Dictionary, base: float, depth: float, color: Color) -> void:
	var outline: PackedVector2Array = stage["outline"]
	for index in outline.size():
		var a := outline[index]
		var b := outline[(index + 1) % outline.size()]
		var out := -Planner._inward(outline, a, b)
		a -= out * depth
		b -= out * depth
		surface.quad(Vector3(a.x, base + stage["from"], a.y), Vector3(b.x, base + stage["from"], b.y), Vector3(b.x, base + stage["to"], b.y), Vector3(a.x, base + stage["to"], a.y), Vector3(out.x, 0.0, out.y), color)


## Glass in the openings of a wall, `depth` behind its face, with rooms drawn behind it. See glass.gdshaderinc.
static func _glaze(surface: Surface, wall: Dictionary, point: Callable, depth: float) -> void:
	var normal := Vector3(wall["out"].x, 0.0, wall["out"].y)
	# Seen from outside, right is the other way on every second wall.
	var turned: bool = Vector3.UP.cross(normal).dot(Vector3(wall["along"].x, 0.0, wall["along"].y)) < 0.0
	for rect: Rect2 in wall["openings"] + wall["panes"]:
		var from := surface.vertices.size()
		var x0 := rect.position.x - 0.1
		var x1 := rect.end.x + 0.1
		surface.quad(point.call(x0, rect.position.y - 0.1, depth), point.call(x1, rect.position.y - 0.1, depth), point.call(x1, rect.end.y + 0.1, depth), point.call(x0, rect.end.y + 0.1, depth), normal, Color.WHITE)
		for index in range(from, surface.vertices.size()):
			var corner: Vector3 = surface.vertices[index] - point.call(0.0, 0.0, 0.0)
			var x := corner.dot(Vector3(wall["along"].x, 0.0, wall["along"].y))
			surface.uvs[index] = Vector2(400.0 - x if turned else x, corner.y)


## What an open building shows and collides with while its rooms are not there: a solid block, a
## shut door, and drawn rooms behind the windows.
static func _make_shut(item: Planner.BuildingPlan, assets: Assets) -> StaticBody3D:
	var shut := StaticBody3D.new()
	shut.name = "Shut"
	var base := item.floor.elevation
	_add_solid(shut, item.building.footprint, base - 1.0, base + item.building.height)
	var surface := assets.surface("paint")
	for wall in Planner.walls(item):
		var out: Vector2 = wall["out"]
		var point := func(distance: float, height: float, depth: float) -> Vector3:
			var xz: Vector2 = wall["a"] + wall["along"] * distance - out * depth
			return Vector3(xz.x, base + height, xz.y)
		_glaze(surface, wall, point, wall["glass"])
	for door in item.doors:
		var parts: Array = [[door["asset"], Vector3.ZERO]]
		if door["kind"] == &"garage":
			parts = [] if door["open"] else Doors.leaves(door).values()
		elif door["kind"] == &"room":
			continue
		for part: Array in parts:
			var leaf := MeshInstance3D.new()
			leaf.mesh = assets.kit.mesh(part[0])
			if leaf.mesh.get_surface_count() == 1:
				leaf.material_override = assets.outdoors
			leaf.transform = Doors.hung(door).translated_local(part[1])
			shut.add_child(leaf)
	var mesh := ArrayMesh.new()
	Surface.add_glass(mesh, surface, assets.windows)
	var instance := MeshInstance3D.new()
	instance.name = "Glass"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shut.add_child(instance)
	var hiding := PackedVector3Array()
	_add_prism(hiding, item.building.footprint, base - 1.0, base + item.building.height)
	_add_occluder(shut, hiding)
	return shut


static func _pitched_roof(context: Context, item: Planner.BuildingPlan, shape: Dictionary, top: float, parent: Node3D) -> void:
	var look: Style.Look = item.look
	var p: PackedVector2Array = shape["corners"]
	var eaves := top - 0.05
	var corners: Array[Vector3] = []
	for point in p:
		corners.append(Vector3(point.x, eaves, point.y))
	var from: Vector2 = shape["ridge"][0]
	var to: Vector2 = shape["ridge"][1]
	var r0 := Vector3(from.x, top + shape["rise"], from.y)
	var r1 := Vector3(to.x, top + shape["rise"], to.y)
	var body := StaticBody3D.new()
	body.name = "Roof"
	parent.add_child(body)
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array(corners + ([r0, r1] as Array[Vector3]))
	var collision := CollisionShape3D.new()
	collision.shape = hull
	body.add_child(collision)
	var roof := context.surface(look.covering)
	var ends := roof if look.roof == &"hip" else context.surface(look.cladding)
	var end_color := Color.WHITE.darkened(0.06) if look.roof == &"hip" else look.wall_color
	var slope := func(surface: Surface, points: Array[Vector3], color: Color) -> void:
		var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
		var middle := (points[0] + points[1] + points[2]) / 3.0
		var center := (r0 + r1) * 0.5 if look.roof != &"shed" else (corners[0] + corners[2]) * 0.5
		if normal.dot(Vector3(middle.x - center.x, 0.0, middle.z - center.z)) < 0.0:
			normal = -normal
		if points.size() == 4:
			surface.quad(points[0], points[1], points[2], points[3], normal, color)
		else:
			surface.triangle(points[0], points[1], points[2], normal, color)
	slope.call(roof if look.roof != &"shed" else ends, [corners[0], corners[1], r1, r0] as Array[Vector3], Color.WHITE if look.roof != &"shed" else end_color)
	slope.call(roof, [corners[2], corners[3], r0, r1] as Array[Vector3], Color.WHITE)
	slope.call(ends, [corners[3], corners[0], r0] as Array[Vector3], end_color)
	slope.call(ends, [corners[1], corners[2], r1] as Array[Vector3], end_color)
	# Underside of the overhang and a board along the eaves.
	var paint := context.surface("paint")
	_flat_polygon(paint, p, eaves - 0.02, Vector3.DOWN, look.trim.darkened(0.2))
	for index in 4:
		var a := p[index]
		var b := p[(index + 1) % 4]
		paint.box(Transform3D(Basis(Vector3.UP, -(b - a).angle()), Vector3((a.x + b.x) * 0.5, eaves - 0.04, (a.y + b.y) * 0.5)), Vector3(a.distance_to(b) + 0.06, 0.2, 0.08), look.trim)


## Removes what kept an open building shut. Call when its inside has been added.
static func open_building(root: Node3D, item: Planner.BuildingPlan) -> void:
	var shut := root.get_node_or_null("Buildings/Building_%s/Shut" % item.building.stable_id)
	if shut != null:
		shut.name = "Opened"
		shut.queue_free()


## Shuts it again; the caller removes the inside.
static func shut_building(root: Node3D, item: Planner.BuildingPlan, assets: Assets) -> void:
	var node := root.get_node("Buildings/Building_%s" % item.building.stable_id)
	if node.has_node("Shut"):
		return
	node.add_child(_make_shut(item, assets))


## Rooms, stairs, elevator, furniture and all their collision for one open building.
static func build_inside(result: Gen.AreaResult, item: Planner.BuildingPlan, assets: Assets) -> Node3D:
	var context := Context.new(result, assets)
	context.by_floor = true
	var footprint := item.building.footprint
	var base := item.floor.elevation
	var hiding := assets.surface("paint")
	var ground := AreaBuilder._ground_min(result, footprint) - AreaBuilder.PLINTH_DEPTH
	var paint := context.surface("paint")
	var indoor := context.surface("indoor")
	var indoor_floor := context.surface("indoor_floor")
	var node := Node3D.new()
	node.name = "Inside"
	var panes := assets.surface("paint")
	var body := StaticBody3D.new()
	body.name = "Collision"
	node.add_child(body)
	for wall in Planner.walls(item):
		_build_inner_wall(context, item, wall, paint, body)
		var point := func(distance: float, height: float, depth: float) -> Vector3:
			var xz: Vector2 = wall["a"] + wall["along"] * distance - wall["out"] * depth
			return Vector3(xz.x, base + height, xz.y)
		_glaze(panes, wall, point, wall["glass"])
		_wall_face(hiding, point, Planner.holes(wall), wall["length"], item.building.height, WALL * 0.5, Vector3.UP, Color.WHITE)
	var indices := Geometry2D.triangulate_polygon(footprint)
	for index in range(0, indices.size(), 3):
		var corners: Array[Vector2] = [footprint[indices[index]], footprint[indices[index + 1]], footprint[indices[index + 2]]]
		_flat(indoor_floor, corners, base, Vector3.UP, Color.WHITE)
		_flat(_ceiling(context), corners, _inner_top(item), Vector3.DOWN, Color.WHITE)
	_add_solid(body, footprint, ground, base)
	_add_solid(body, footprint, _inner_top(item), base + item.building.height)
	_add_cover(hiding.vertices, footprint, _inner_top(item) + 0.1)
	_build_slabs(item, indoor, _ceiling(context), indoor_floor, body, hiding.vertices)
	_add_occluder(node, hiding.vertices)
	_build_interior(context, item, indoor, body)
	_add_words(node, _notices(item), assets)
	if not item.stairs.is_empty():
		_build_stairs(item, indoor, body)
	if not item.lift.is_empty():
		_build_elevator(assets, item, node)
	var doors := Doors.new()
	doors.name = "Doors"
	doors.setup(item.doors, assets.kit, assets.outdoors, assets.furniture)
	node.add_child(doors)
	context.add_surfaces(node, "Rooms")
	var glass := ArrayMesh.new()
	Surface.add_glass(glass, panes, assets.pane)
	if glass.get_surface_count() > 0:
		var instance := MeshInstance3D.new()
		instance.name = "Panes"
		instance.mesh = glass
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(instance)
	_build_instances(context, node, false)
	return node


static func _build_inner_wall(context: Context, item: Planner.BuildingPlan, wall: Dictionary, paint: Surface, body: StaticBody3D) -> void:
	var building := item.building
	var base := item.floor.elevation
	var a: Vector2 = wall["a"]
	var b: Vector2 = wall["b"]
	var along: Vector2 = wall["along"]
	var length: float = wall["length"]
	var trim := _woodwork(item)
	var paint_indoor := context.surface("indoor")
	var outward := Vector3(wall["out"].x, 0.0, wall["out"].y)
	var door: Rect2 = wall["door"]
	var openings := Planner.holes(wall)
	var point := func(distance: float, height: float, depth: float) -> Vector3:
		var xz: Vector2 = a + along * distance - wall["out"] * depth
		return Vector3(xz.x, base + height, xz.y)
	var ceiling := building.floor_height - CEILING_DROP
	var reach := _reach(building.footprint, a, b, wall["out"])
	for level in item.levels:
		var height := level.elevation - base
		var inside: Array[Rect2] = []
		for rect in openings:
			if rect.position.y >= height - 0.01 and rect.position.y < height + ceiling:
				inside.append(Rect2(rect.position - Vector2(0.0, height), rect.size))
		var level_point := func(distance: float, up: float, depth: float) -> Vector3: return point.call(distance, up + height, depth)
		var stretches := _linings(context, item, level, a - wall["out"] * WALL, b - wall["out"] * WALL, -wall["out"])
		stretches[0][0] -= reach.x
		stretches[-1][1] += reach.y
		for stretch: Array in stretches:
			var part: Array[Rect2] = []
			for rect in inside:
				if rect.position.x < stretch[1] and rect.end.x > stretch[0]:
					var from := maxf(rect.position.x, stretch[0])
					part.append(Rect2(from - stretch[0], rect.position.y, minf(rect.end.x, stretch[1]) - from, rect.size.y))
			var stretch_point := func(distance: float, up: float, depth: float) -> Vector3: return level_point.call(distance + stretch[0], up, depth)
			_wall_face(stretch[2], stretch_point, part, stretch[1] - stretch[0], ceiling, WALL, -outward, Color.WHITE)
		var skirting: Array[Rect2] = []
		for rect in inside:
			if rect.position.y < 0.12:
				skirting.append(Rect2(rect.position + Vector2(reach.x, 0.0), rect.size))
		var skirting_point := func(distance: float, up: float, depth: float) -> Vector3: return level_point.call(distance - reach.x, up, depth)
		_wall_face(paint_indoor, skirting_point, skirting, length + reach.x + reach.y, 0.12, WALL + 0.012, -outward, trim)
	# The reveals of a tower start behind its pieces.
	var skin: float = 0.0 if item.look.family.is_empty() else wall["glass"]
	for rect in openings:
		if rect.position.y >= _inner_top(item) - base:
			continue
		var x0 := rect.position.x
		var x1 := rect.end.x
		var y0 := rect.position.y
		var y1 := rect.end.y
		var right := Vector3(along.x, 0.0, along.y)
		paint.quad(point.call(x0, y0, skin), point.call(x0, y1, skin), point.call(x0, y1, WALL), point.call(x0, y0, WALL), right, trim)
		paint.quad(point.call(x1, y0, skin), point.call(x1, y1, skin), point.call(x1, y1, WALL), point.call(x1, y0, WALL), -right, trim)
		paint.quad(point.call(x0, y1, skin), point.call(x1, y1, skin), point.call(x1, y1, WALL), point.call(x0, y1, WALL), Vector3.DOWN, trim)
		if y0 > 0.0:
			paint.quad(point.call(x0, y0, skin), point.call(x1, y0, skin), point.call(x1, y0, WALL), point.call(x0, y0, WALL), Vector3.UP, trim)
	var frame := Basis(Vector3.UP, -along.angle())
	var top := _inner_top(item) - base
	var ways: Array[Rect2] = wall["gates"].duplicate()
	if door.has_area():
		ways.append(door)
	ways.sort_custom(func(one: Rect2, other: Rect2) -> bool: return one.position.x < other.position.x)
	var spans: Array[Vector2] = [Vector2(-reach.x, length + reach.y)]
	for way in ways:
		spans[-1].y = way.position.x
		spans.append(Vector2(way.end.x, length + reach.y))
		_add_box(body, Transform3D(frame, point.call(way.get_center().x, (way.end.y + top) * 0.5, WALL * 0.5)), Vector3(way.size.x, top - way.end.y, WALL))
	for span in spans:
		if span.y - span.x > 0.02:
			_add_box(body, Transform3D(frame, point.call((span.x + span.y) * 0.5, top * 0.5, WALL * 0.5)), Vector3(span.y - span.x, top, WALL))


## How far the inner face of a wall goes on beyond its two ends, to meet the next one where the house has an
## inward corner. Elsewhere the inner faces cross before they end.
static func _reach(footprint: PackedVector2Array, a: Vector2, b: Vector2, out: Vector2) -> Vector2:
	var along := (b - a).normalized()
	var reach := Vector2.ZERO
	for index in footprint.size():
		for neighbor: Vector2 in [footprint[index - 1], footprint[(index + 1) % footprint.size()]]:
			var away := (neighbor - footprint[index]).normalized()
			if away.dot(out) < 0.01:
				continue
			if footprint[index].distance_to(a) < 0.01:
				reach.x = WALL * tan(absf(away.angle_to(-along)) * 0.5)
			elif footprint[index].distance_to(b) < 0.01:
				reach.y = WALL * tan(absf(away.angle_to(along)) * 0.5)
	return reach


## Colour of skirtings, door and window linings.
static func _woodwork(item: Planner.BuildingPlan) -> Color:
	var tones: Array = ["c7dcd0", "7f708a", "966c6c"] if Kit.period == Kit.MODERN else ["966c6c", "694f62", "625565"]
	return Color(tones[posmod(hash(String(item.building.stable_id)), 3)])


## Surface of the walls or the floor of a room.
static func _lining(context: Context, item: Planner.BuildingPlan, room: Planner.RoomPlan, part: String) -> Surface:
	var look: Style.Look = item.look
	if part == "walls" and item.building.has_meta(&"cathedral"):
		return context.surface("indoor:" + look.wall)
	var homely: bool = item.kind in [Layout.HOUSE, Layout.APARTMENTS] or room.flat > 0
	var kind := "home" if homely else "public"
	for name: String in LININGS:
		if room.theme in LININGS[name]:
			kind = name
	if look.district in [&"slum", &"rundown"] and kind != "grand":
		kind = "poor"
	var ages: Dictionary = Kit.finishes
	var names: Array = ages.get(String(look.era), ages.values()[0])[kind][part]
	return context.surface("indoor:" + names[posmod(hash([String(item.building.stable_id), room.flat, part]), names.size())])


static func _ceiling(context: Context) -> Surface:
	return context.surface("indoor:" + CEILINGS[Kit.period] if CEILINGS.has(Kit.period) else "indoor")


## A lamp in the middle of a room, or rows of them in a large one.
static func _hang_lamps(context: Context, item: Planner.BuildingPlan, room: Planner.RoomPlan, ceiling: float) -> void:
	if room.theme in [&"stairs", &"elevator"] or item.building.has_meta(&"church"):
		return
	var pick := hash([String(item.building.stable_id), room.flat])
	var asset := Kit.furniture("ceiling_lamp", item.look.inside, pick)
	for kind: String in LAMP_SHAPES:
		if room.theme in LININGS[kind] and room.theme != &"great_room":
			var fitting: Array = Kit.FURNITURE.values().reduce(func(all: Array, style: Dictionary) -> Array: return all + style.get("ceiling_lamp", []), []).filter(func(id: String) -> bool:
				return String(item.look.era) in Kit.PIECES[StringName(id)].get("ages", [String(item.look.era)]) and LAMP_SHAPES[kind].any(func(shape: String) -> bool: return id.contains(shape)))
			if not fitting.is_empty():
				asset = StringName(fitting[posmod(pick, fitting.size())])
	var boundary := room.room.boundary
	var long := Vector2.ZERO
	for index in boundary.size():
		var side := boundary[(index + 1) % boundary.size()] - boundary[index]
		if side.length() > long.length():
			long = side
	var frame := Transform2D(-long.normalized().orthogonal(), long.normalized(), Vector2.ZERO)
	var bounds := FoundationBlockRecord._bounds_for_boundary(frame.affine_inverse() * boundary)
	var size := bounds.size
	if asset.is_empty() or size.x < 1.6:
		return
	var count := Vector2i(clampi(roundi(size.x / 6.0), 1, 4), clampi(roundi(size.y / 6.0), 1, 6))
	for index in count.x * count.y:
		var at := frame * (bounds.position + size * (Vector2(index % count.x, index / count.x) + Vector2(0.5, 0.5)) / Vector2(count))
		if Geometry2D.is_point_in_polygon(at, boundary):
			context.place(asset, Transform3D(Basis.IDENTITY, Vector3(at.x, ceiling, at.y) - Kit.anchor(asset, "ceiling")))


## Stretches of one side of a wall by the room they face, which lies towards `side`: [from, to, surface].
static func _linings(context: Context, item: Planner.BuildingPlan, level: Planner.LevelPlan, a: Vector2, b: Vector2, side: Vector2) -> Array:
	var length := a.distance_to(b)
	var along := (b - a) / length
	var stops: Array[float] = [0.0, length]
	for room in level.rooms:
		for point in room.room.boundary:
			var local := point - a
			if absf(local.dot(side)) < 0.6 and local.dot(along) > 0.05 and local.dot(along) < length - 0.05:
				stops.append(local.dot(along))
	stops.sort()
	var out := []
	for index in stops.size() - 1:
		if stops[index + 1] - stops[index] < 0.001:
			continue
		var spot := a + along * (stops[index] + stops[index + 1]) * 0.5 + side * 0.2
		var best: Planner.RoomPlan
		var near := INF
		for room in level.rooms:
			var far := 0.0
			if not Geometry2D.is_point_in_polygon(spot, room.room.boundary):
				far = INF
				for corner in room.room.boundary.size():
					far = minf(far, spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, room.room.boundary[corner], room.room.boundary[(corner + 1) % room.room.boundary.size()])))
			if far < near:
				near = far
				best = room
		var surface := _lining(context, item, best, "walls") if best != null else context.surface("indoor")
		if not out.is_empty() and out[-1][2] == surface:
			out[-1][1] = stops[index + 1]
		else:
			out.append([stops[index], stops[index + 1], surface])
	return out


## One wall plane with rectangular holes, split into full-height columns between hole edges.
static func _wall_face(surface: Surface, point: Callable, openings: Array[Rect2], length: float, height: float, depth: float, normal: Vector3, color: Color) -> void:
	var stops: Array[float] = [0.0, length]
	for rect in openings:
		stops.append(rect.position.x)
		stops.append(rect.end.x)
	stops.sort()
	for index in range(stops.size() - 1):
		var x0 := stops[index]
		var x1 := stops[index + 1]
		if x1 - x0 < 0.001:
			continue
		var middle := (x0 + x1) * 0.5
		var holes: Array[Rect2] = openings.filter(func(rect: Rect2) -> bool: return rect.position.x < middle and rect.end.x > middle)
		holes.sort_custom(func(first: Rect2, second: Rect2) -> bool: return first.position.y < second.position.y)
		var y := 0.0
		for hole in holes:
			if hole.position.y > y + 0.001:
				surface.quad(point.call(x0, y, depth), point.call(x1, y, depth), point.call(x1, hole.position.y, depth), point.call(x0, hole.position.y, depth), normal, color)
			y = maxf(y, hole.end.y)
		if height > y + 0.001:
			surface.quad(point.call(x0, y, depth), point.call(x1, y, depth), point.call(x1, height, depth), point.call(x0, height, depth), normal, color)


## Underside of the ceiling over the highest walkable floor.
static func _inner_top(item: Planner.BuildingPlan) -> float:
	return item.levels[-1].elevation + item.building.floor_height - CEILING_DROP


## Openings in every upper floor, each as [corner, u, v] with u and v spanning the hole.
static func _floor_holes(item: Planner.BuildingPlan) -> Array:
	var holes := []
	if not item.stairs.is_empty():
		var run: Vector2 = item.stairs["run"]
		holes.append([item.stairs["corner"] + run * Layout.STAIR_LANDING, run * (Layout.STAIR_LENGTH - Layout.STAIR_LANDING), item.stairs["side"] * item.stairs["width"]])
	if not item.lift.is_empty():
		var out: Vector2 = item.lift["out"]
		var half: Vector2 = item.lift["half"]
		holes.append([item.lift["center"] - out * half.y - out.orthogonal() * half.x, out * half.y * 2.0, out.orthogonal() * half.x * 2.0])
	return holes


static func _build_slabs(item: Planner.BuildingPlan, indoor: Surface, ceiling: Surface, indoor_floor: Surface, body: StaticBody3D, hiding: PackedVector3Array) -> void:
	if item.levels.size() < 2:
		return
	var holes := _floor_holes(item)
	var pieces: Array[PackedVector2Array] = [item.building.footprint]
	for hole: Array in holes:
		# Cut into the four parts around the hole, so no piece ever has a hole of its own.
		var o: Vector2 = hole[0]
		var u: Vector2 = hole[1]
		var v: Vector2 = hole[2]
		var far_u := u.normalized() * 200.0
		var far_v := v.normalized() * 200.0
		var remaining: Array[PackedVector2Array] = []
		for part: PackedVector2Array in [
			PackedVector2Array([o - far_v, o + far_v, o + far_v - far_u, o - far_v - far_u]),
			PackedVector2Array([o + u - far_v, o + u + far_v, o + u + far_v + far_u, o + u - far_v + far_u]),
			PackedVector2Array([o, o + u, o + u - far_v, o - far_v]),
			PackedVector2Array([o + v, o + u + v, o + u + v + far_v, o + v + far_v]),
		]:
			for piece in pieces:
				for rest in Geometry2D.intersect_polygons(piece, part):
					# Slivers are too thin to see or stand on.
					rest = _tidy(rest)
					if rest.size() >= 3 and not Geometry2D.offset_polygon(rest, -0.02).is_empty():
						remaining.append(rest)
		pieces = remaining
	for level: Planner.LevelPlan in item.levels.slice(1):
		var top := level.elevation
		var bottom := top - CEILING_DROP
		for piece in pieces:
			_add_solid(body, piece, bottom, top)
			_flat_polygon(indoor_floor, piece, top, Vector3.UP, Color.WHITE)
			_flat_polygon(ceiling, piece, bottom, Vector3.DOWN, Color.WHITE)
			_add_cover(hiding, piece, (bottom + top) * 0.5)
		for hole: Array in holes:
			var o: Vector2 = hole[0]
			var u: Vector2 = hole[1]
			var v: Vector2 = hole[2]
			for side: Array in [[o, o + u, v], [o + v, o + u + v, -v], [o, o + v, u], [o + u, o + u + v, -u]]:
				var a: Vector2 = side[0]
				var b: Vector2 = side[1]
				var normal := Vector3(side[2].x, 0.0, side[2].y).normalized()
				indoor.quad(Vector3(a.x, bottom, a.y), Vector3(b.x, bottom, b.y), Vector3(b.x, top, b.y), Vector3(a.x, top, a.y), normal, PLASTER.darkened(0.12))


## Drops corners closer than a centimetre to the line between their neighbours.
static func _tidy(polygon: PackedVector2Array) -> PackedVector2Array:
	var points := polygon.duplicate()
	var index := 0
	while index < points.size() and points.size() >= 3:
		var before := points[posmod(index - 1, points.size())]
		var after := points[(index + 1) % points.size()]
		if Geometry2D.get_closest_point_to_segment(points[index], before, after).distance_to(points[index]) < 0.01:
			points.remove_at(index)
			index = 0
		else:
			index += 1
	return points


## Stone ribs from corbels between the windows of a cathedral up to the middle of its ceiling.
static func _vault(stone: Surface, item: Planner.BuildingPlan, ceiling: float) -> void:
	for wall in Planner.walls(item):
		if wall["length"] < 20.0:
			continue
		var bays := Style.church_bays(item.building, wall["length"])
		var turn := Basis(Vector3.UP, atan2(-wall["out"].x, -wall["out"].y))
		var half: float = Style.Shapes.CATHEDRAL.size.x * 0.5
		var rise := ceiling - 7.4
		for bay in range(1, bays):
			var at: Vector2 = wall["a"] + wall["along"] * wall["length"] * bay / bays
			var foot := Transform3D(turn, Vector3(at.x, item.floor.elevation, at.y))
			stone.box(foot.translated_local(Vector3(0.0, 5.1, WALL + 0.14)), Vector3(0.45, 4.8, 0.28), Color.WHITE)
			stone.box(foot.translated_local(Vector3(0.0, 7.4 + rise * 0.5, half * 0.5)) * Transform3D(Basis(Vector3.RIGHT, -atan2(rise, half)), Vector3.ZERO), Vector3(0.4, 0.4, Vector2(rise, half).length()), Color.WHITE)


## What counters have on the boards above them, and with which logo.
const NOTICES := {"ticket_counter": ["Tickets", "star"], "snack_counter": ["Popcorn & Drinks", "cup"], "nurse_station": ["Reception", "cross"]}

static func _notices(item: Planner.BuildingPlan) -> Array[Dictionary]:
	var labels: Array[Dictionary] = []
	for level in item.levels:
		for room in level.rooms:
			for piece in room.furniture:
				var type := Kit.type_of(piece["asset"])
				var words: Array = NOTICES.get(type, [str(roundi(piece.get("x", 0.0) * 0.5 + 2.6)), "coin"] if type == "teller_line" else [])
				if not words.is_empty():
					Brands.label(labels, Brands.named(words[0], words[1], "bold", item.look.pick), piece["asset"], (piece["transform"] as Transform3D).scaled_local(piece["scale"]))
	return labels


static func _build_interior(context: Context, item: Planner.BuildingPlan, indoor: Surface, body: StaticBody3D) -> void:
	var ceiling := item.building.floor_height - CEILING_DROP
	if item.building.has_meta(&"cathedral"):
		_vault(context.surface("indoor:" + item.look.wall), item, ceiling)
	for level in item.levels:
		for segment in level.partitions:
			_partition(context, item, level, body, segment, 0.0, ceiling)
		for segment in level.lintels:
			_partition(context, item, level, body, segment, Planner.DOOR_HEIGHT, ceiling)
		for segment in level.hatches:
			_partition(context, item, level, body, segment, 0.0, Planner.HATCH_SILL)
			_partition(context, item, level, body, segment, Planner.HATCH_TOP, ceiling)
			if level.trim.any(func(piece: Dictionary) -> bool: return Kit.type_of(piece["asset"]) == "hatch"):
				continue
			var middle := (segment[0] + segment[1]) * 0.5
			indoor.box(Transform3D(Basis(Vector3.UP, -(segment[1] - segment[0]).angle()), Vector3(middle.x, level.elevation + Planner.HATCH_SILL + 0.03, middle.y)), Vector3(segment[0].distance_to(segment[1]), 0.06, 0.45), _woodwork(item))
		for piece in level.trim:
			context.place(piece["asset"], piece["transform"], piece["scale"])
		for room in level.rooms:
			if room.theme not in [&"stairs", &"elevator"] or level.index == 0:
				_flat_polygon(_lining(context, item, room, "floors"), room.room.boundary, level.elevation + 0.01, Vector3.UP, Color.WHITE)
			_hang_lamps(context, item, room, level.elevation + ceiling)
			for piece in room.furniture:
				context.place(piece["asset"], piece["transform"], piece.get("scale", Vector3.ONE))
				if piece["transform"].origin.y < level.elevation + 0.3:
					_add_piece(body, piece)


## Walls with a way in, and a lid for whoever lands on the roof.
static func _add_home(body: StaticBody3D, piece: Dictionary) -> bool:
	var home := Grounds.home_inside(piece)
	if home.is_empty():
		return false
	var outline: PackedVector2Array = home["outline"]
	var base: float = piece["transform"].origin.y - 0.3
	var high: float = home["height"] + 0.3
	var passage := PackedVector2Array([home["door"][0] - home["in"] * 1.0, home["door"][1] - home["in"] * 1.0, home["door"][1] + home["in"] * 4.0, home["door"][0] + home["in"] * 4.0])
	for index in outline.size():
		for part in Geometry2D.clip_polyline_with_polygon(PackedVector2Array([outline[index], outline[(index + 1) % outline.size()]]), passage):
			# Of an opening at the front, the wall at the back is none.
			var middle := (part[0] + part[-1]) * 0.5
			_add_box(body, Transform3D(Basis(Vector3.UP, -(part[-1] - part[0]).angle()), Vector3(middle.x, base + high * 0.5, middle.y)), Vector3(part[0].distance_to(part[-1]), high, 0.2))
	var size: Vector3 = piece["size"]
	# The walls of a tent end below head height, its roof does not.
	var ceiling := maxf(home["height"], 2.4)
	if size.y > ceiling + 0.1:
		_add_box(body, (piece["transform"] as Transform3D).translated_local(Vector3.UP * (ceiling + size.y) * 0.5), Vector3(size.x * 0.6, size.y - ceiling, size.z * 0.6))
	return true


static func _add_piece(body: StaticBody3D, piece: Dictionary) -> void:
	var asset: StringName = piece["asset"]
	if Kit.FLAT.has(asset):
		return
	if Kit.type_of(asset) in Kit.HOLLOW and _add_home(body, piece):
		return
	if Kit.type_of(asset) in Kit.CLIMBED:
		_add_rampart(body, piece)
		return
	var size: Vector3 = piece["size"]
	var scale: Vector3 = piece.get("scale", Vector3.ONE)
	var solid: Array = Kit.SOLID.get(asset, [Kit.center(asset) + Vector3.UP * size.y * 0.5 / scale.y, size / scale])
	var frame: Transform3D = piece["transform"]
	if Kit.type_of(asset).ends_with("gate_frame"):
		# Only the posts: people and cars pass between them.
		var low: float = Kit.PIECES[asset]["min"][0] * scale.x
		for side: Array in [[low, Kit.anchor(asset, "door_left").x * scale.x], [Kit.anchor(asset, "door_right").x * scale.x, low + size.x]]:
			_add_box(body, frame.translated_local(Vector3((side[0] + side[1]) * 0.5, size.y * 0.5, 0.0)), Vector3(side[1] - side[0], size.y, 0.6))
		return
	if Kit.type_of(asset) == &"stadium_gate":
		# Three ways in beside each other.
		for post: Array in [[-3.68, 0.64], [-1.2, 0.5], [1.2, 0.5], [3.68, 0.64]]:
			_add_box(body, frame.translated_local(Vector3(post[0], size.y * 0.5, 0.2)), Vector3(post[1], size.y, 0.8))
		_add_box(body, frame.translated_local(Vector3(0.0, size.y * 0.5 + 1.5, 0.2)), Vector3(size.x, size.y - 3.0, 0.8))
		return
	if Kit.type_of(asset).ends_with("gate_leaf"):
		solid = [(Vector3(Kit.PIECES[asset]["min"][0], 0.0, 0.0) + Vector3(Kit.PIECES[asset]["max"][0], size.y, 0.0)) * 0.5, Kit.SIZES[asset]]
	if Kit.type_of(asset) == "stage_unit_steps":
		_add_box(body, frame.translated_local(Vector3.UP * 0.45), Vector3(2.0, 0.9, 2.0))
		_add_convex(body, PackedVector3Array([Vector3(-0.8, 0.0, 1.0), Vector3(0.8, 0.0, 1.0), Vector3(-0.8, 0.9, 1.0), Vector3(0.8, 0.9, 1.0), Vector3(-0.8, 0.0, 2.5), Vector3(0.8, 0.0, 2.5)].map(
			func(point: Vector3) -> Vector3: return frame * point)))
		return
	# A wall on a slope is drawn leaning; its box only turns.
	frame.basis = frame.basis.orthonormalized()
	var shape := _add_box(body, frame.translated_local(solid[0] * scale), solid[1] * scale)
	shape.set_meta("foundation_id", String(piece["id"]))
	shape.set_meta("asset", String(asset))


## The parts of a castle that people walk through and on: the walk along a wall lies 6.2 m up, a stretch of it has
## steps to it, and towers have doors to it.
static func _add_rampart(body: StaticBody3D, piece: Dictionary) -> void:
	var asset: StringName = piece["asset"]
	var type := Kit.type_of(asset)
	var scale: Vector3 = piece["scale"]
	var frame: Transform3D = piece["transform"]
	frame.basis = frame.basis.orthonormalized()
	var low: Array = Kit.PIECES[asset]["min"]
	var high: Array = Kit.PIECES[asset]["max"]
	var block := func(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
		_add_box(body, frame.translated_local(Vector3((x0 + x1) * 0.5 * scale.x, (y0 + y1) * 0.5, (z0 + z1) * 0.5)), Vector3((x1 - x0) * scale.x, y1 - y0, z1 - z0))
	match type:
		"castle_wall", "castle_wall_stair":
			block.call(-2.0, 2.0, -1.0, 6.2, -1.0, 1.0)
			block.call(-2.0, 2.0, 6.2, high[1], 0.62, 1.0)
			if type == "castle_wall_stair":
				# Two flights along the wall. Feet walk on a smooth slope.
				_add_slope(body, frame, [Vector3(-2.4, 0.0, 0), Vector3(0.84, 3.1, 0)], Vector2(-2.45, -1.69), scale.x)
				block.call(0.84, 1.94, 0.0, 3.1, -2.4, -1.0)
				_add_slope(body, frame, [Vector3(1.2, 3.1, 0), Vector3(-1.9, 6.2, 0)], Vector2(-1.69, -0.95), scale.x)
		"castle_gate_frame":
			var door := [Kit.anchor(asset, "door_left").x, Kit.anchor(asset, "door_right").x]
			block.call(low[0], door[0], -1.0, high[1] - 1.5, low[2], high[2])
			block.call(door[1], high[0], -1.0, high[1] - 1.5, low[2], high[2])
			block.call(door[0], door[1], 4.1, high[1] - 1.5, low[2], high[2])
		"castle_tower":
			# A room at the height of the walk, with doors to both sides and to the back.
			block.call(-2.9, 2.9, -1.0, 6.2, -2.9, 2.9)
			block.call(-2.9, 2.9, 8.4, high[1] - 1.0, -2.9, 2.9)
			block.call(-2.9, 2.9, 6.2, 8.4, 0.9, 2.9)
			for side: float in [-1.0, 1.0]:
				block.call(minf(side * 2.9, side * 0.55), maxf(side * 2.9, side * 0.55), 6.2, 8.4, -2.9, -0.9)
		"drawbridge_leaf":
			_add_box(body, frame.translated_local(Vector3(0.0, -0.2, 2.7)), Vector3(high[0] - low[0], 0.4, 6.2))


## A solid slope between two points of a piece, from one z to another.
static func _add_slope(body: StaticBody3D, frame: Transform3D, ends: Array, deep: Vector2, stretch: float) -> void:
	var points := PackedVector3Array()
	for end: Vector3 in ends:
		for z: float in [deep.x, deep.y]:
			for y: float in [end.y, -0.5]:
				points.append(frame * Vector3(end.x * stretch, y, z))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var shape := CollisionShape3D.new()
	shape.shape = hull
	body.add_child(shape)


## Steps from the door down to the ground, between two low walls.
static func _front_steps(paint: Surface, way: Node3D, ramp: Dictionary, ground: float) -> void:
	var top: Vector3 = ramp["top"]
	var bottom: Vector3 = ramp["bottom"]
	var run := (bottom - top) * Vector3(1, 0, 1)
	var basis := Basis(Vector3.UP, atan2(run.x, run.z))
	var count: int = ramp["steps"]
	var width: float = ramp["width"]
	var foot := minf(ground, bottom.y) - 0.3
	var treads := PackedVector3Array()
	for index in count:
		var middle := top + run * (float(index) + 0.5) / float(count)
		var high := top.y - (top.y - bottom.y) * float(index) / float(count)
		for part: Array in [[0.0, width - 0.3, 0.0, SIDEWALK.darkened(0.06 * float(index % 2))], [width * 0.5 - 0.075, 0.15, 0.22, SIDEWALK.lightened(0.15)], [0.075 - width * 0.5, 0.15, 0.22, SIDEWALK.lightened(0.15)]]:
			var tall: float = high + part[2] - foot
			paint.box(Transform3D(basis, Vector3(middle.x, foot + tall * 0.5, middle.z) + basis.x * part[0]), Vector3(part[1], tall, run.length() / float(count)), part[3])
		_tread(treads, Transform3D(basis, Vector3(middle.x, high, middle.z)), Vector2(width, run.length() / float(count)))
	_add_treads(way, treads)


## Two flights with a half landing between them. Steps are drawn; feet walk on a smooth slope.
static func _build_stairs(item: Planner.BuildingPlan, indoor: Surface, body: StaticBody3D) -> void:
	var corner: Vector2 = item.stairs["corner"]
	var run: Vector2 = item.stairs["run"]
	var side: Vector2 = item.stairs["side"]
	var width: float = item.stairs["width"]
	var basis := Basis(Vector3.UP, atan2(run.x, run.y))
	var near := Layout.STAIR_LANDING
	var far := near + Layout.STAIR_RUN
	var middle := width * 0.5
	var rise := item.building.floor_height * 0.5
	var at := func(s: float, w: float, y: float) -> Vector3:
		var xz := corner + run * s + side * w
		return Vector3(xz.x, y, xz.y)
	var faces := PackedVector3Array()
	var block := func(s0: float, s1: float, w0: float, w1: float, y0: float, y1: float, color: Color, solid: bool) -> void:
		var frame := Transform3D(basis, at.call((s0 + s1) * 0.5, (w0 + w1) * 0.5, (y0 + y1) * 0.5))
		var size := Vector3(w1 - w0, y1 - y0, s1 - s0)
		indoor.box(frame, size, color, 0.35)
		if solid:
			_add_box(body, frame, size)
		else:
			_tread(faces, frame.translated_local(Vector3.UP * size.y * 0.5), Vector2(size.x, size.z))
	for level in item.levels:
		var base := level.elevation
		var last := level.index == item.levels.size() - 1
		block.call(near, far, middle - GUARD * 0.5, middle + GUARD * 0.5, base, base + item.building.floor_height - CEILING_DROP, PLASTER, true)
		if level.index == 0:
			# Closes the low space under the upper flight.
			block.call(near, near + GUARD, middle, width, base, base + item.building.floor_height - 0.35, PLASTER, true)
		if last:
			block.call(near, near + GUARD, 0.0, middle, base, base + RAIL_HEIGHT, TRIM, true)
			continue
		var treads := Layout.STAIR_RUN / float(STEPS)
		for step in range(STEPS):
			var up := base + rise * float(step + 1) / float(STEPS)
			block.call(near + treads * step, near + treads * (step + 1), 0.0, middle, up - 0.3, up, STEP, false)
			block.call(far - treads * (step + 1), far - treads * step, middle, width, up + rise - 0.3, up + rise, STEP, false)
		block.call(far, Layout.STAIR_LENGTH, 0.0, width, base + rise - 0.2, base + rise, STEP, true)
		for flight: Array in [[near, far, 0.0, middle, base], [far, near, middle, width, base + rise]]:
			var points := PackedVector3Array()
			for w: float in [flight[2], flight[3]]:
				for drop: float in [0.0, 0.25]:
					points.append(at.call(flight[0], w, flight[4] - drop))
					points.append(at.call(flight[1], w, flight[4] + rise - drop))
			_add_convex(body, points)
	_add_treads(body, faces)


## The top of a step for feet to stand on.
static func _tread(faces: PackedVector3Array, frame: Transform3D, size: Vector2) -> void:
	var corners: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		corners.append(frame * Vector3(corner.x * size.x, 0.0, corner.y * size.y))
	for index: int in [0, 1, 2, 0, 2, 3]:
		faces.append(corners[index])


## Steps stop nobody, bodies walk on the slope below them: they are only on the layer of things that feet feel for.
static func _add_treads(parent: Node3D, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.name = "Treads"
	body.collision_layer = TREADS
	body.collision_mask = 0
	body.add_child(collision)
	parent.add_child(body)


static func _build_elevator(assets: Assets, item: Planner.BuildingPlan, parent: Node3D) -> void:
	var center: Vector2 = item.lift["center"]
	var out: Vector2 = item.lift["out"]
	var car := assets.surface("indoor")
	for part: Array in Elevator.car_parts(item.lift["half"]):
		car.box(Transform3D(Basis.IDENTITY, part[0]), part[1], STEEL, 0.25)
	var mesh := ArrayMesh.new()
	Surface.add_all(mesh, [car], assets.rooms)
	var heights: Array[float] = []
	for level in item.levels:
		heights.append(level.elevation - item.floor.elevation)
	var elevator := Elevator.new()
	elevator.name = "Elevator"
	elevator.transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(center.x, item.floor.elevation, center.y))
	elevator.add_to_group(&"foundation_elevators")
	elevator.setup(heights, item.lift["half"], mesh, assets.door)
	parent.add_child(elevator)


static func _partition(context: Context, item: Planner.BuildingPlan, level: Planner.LevelPlan, body: StaticBody3D, segment: PackedVector2Array, bottom: float, top: float) -> void:
	var center := (segment[0] + segment[1]) * 0.5
	var base := level.elevation
	var frame := Transform3D(Basis(Vector3.UP, -(segment[1] - segment[0]).angle()), Vector3(center.x, base + (bottom + top) * 0.5, center.y))
	var size := Vector3(segment[0].distance_to(segment[1]), top - bottom, PARTITION)
	var along := (segment[1] - segment[0]).normalized()
	var paint := context.surface("indoor")
	var trim := _woodwork(item)
	var put := func(surface: Surface, a: Vector2, b: Vector2, normal: Vector2) -> void:
		surface.quad(Vector3(a.x, base + bottom, a.y), Vector3(b.x, base + bottom, b.y), Vector3(b.x, base + top, b.y), Vector3(a.x, base + top, a.y), Vector3(normal.x, 0.0, normal.y), Color.WHITE)
	for sign: float in [-1.0, 1.0]:
		var side := along.orthogonal() * sign
		var a := segment[0] + side * PARTITION * 0.5
		var b := segment[1] + side * PARTITION * 0.5
		var parts := _linings(context, item, level, a, b, side)
		for part: Array in parts:
			put.call(part[2], a + along * part[0], a + along * part[1], side)
		# The end of the wall, beside a door, in the paper of the room behind it.
		var end := segment[0] if sign < 0.0 else segment[1]
		var last: Array = parts[0] if sign < 0.0 else parts[-1]
		put.call(last[2], end - along.orthogonal() * PARTITION * 0.5, end + along.orthogonal() * PARTITION * 0.5, along * sign)
	if bottom > 0.0:
		_flat_polygon(paint, Gen.box_corners_2d(frame, size), base + bottom, Vector3.DOWN, trim)
	else:
		# Larger on every side: a board flush with the end of its wall flickers.
		paint.box(frame.translated(Vector3.DOWN * (size.y * 0.5 - 0.06)), Vector3(size.x + 0.024, 0.12, size.z + 0.024), trim)
	_add_box(body, frame, size)


static func _flat(surface: Surface, corners: Array[Vector2], height: float, normal: Vector3, color: Color) -> void:
	surface.triangle(
		Vector3(corners[0].x, height, corners[0].y), Vector3(corners[1].x, height, corners[1].y), Vector3(corners[2].x, height, corners[2].y), normal, color
	)


static func _flat_polygon(surface: Surface, polygon: PackedVector2Array, height: float, normal: Vector3, color: Color) -> void:
	var indices := Geometry2D.triangulate_polygon(polygon)
	for index in range(0, indices.size(), 3):
		_flat(surface, [polygon[indices[index]], polygon[indices[index + 1]], polygon[indices[index + 2]]] as Array[Vector2], height, normal, color)


static func _add_box(body: StaticBody3D, frame: Transform3D, size: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.transform = frame
	body.add_child(collision)
	return collision


## A solid vertical prism over the footprint. Convex pieces, not a triangle mesh: a walking capsule
## can snag on a mesh floor and stop dead with nothing in front of it.
static func _add_solid(body: StaticBody3D, footprint: PackedVector2Array, bottom: float, top: float) -> void:
	for piece in Geometry2D.decompose_polygon_in_convex(footprint):
		var points := PackedVector3Array()
		for point in piece:
			points.append(Vector3(point.x, bottom, point.y))
			points.append(Vector3(point.x, top, point.y))
		_add_convex(body, points)


static func _add_convex(body: StaticBody3D, points: PackedVector3Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)


## One MultiMesh per asset, and per cell for small outdoor pieces, which are not drawn far away.
static func _build_instances(context: Context, root: Node3D, outdoors: bool) -> void:
	var kit := Node3D.new()
	kit.name = "Kit"
	root.add_child(kit)
	var panes: Dictionary = {}
	var pools: Array[Transform3D] = []
	var flames: Array[Transform3D] = []
	var lamps: Array[Array] = []
	for key: Array in context.instances:
		var asset: StringName = key[1]
		var transforms: Array = context.instances[key]
		if outdoors and Kit.PIECES.has(asset) and Kit.PIECES[asset]["type"] == "window":
			_add_panes(panes.get_or_add(key[0], [context.assets.surface("pane"), context.assets.surface("pane_lit")]), Kit.PIECES[asset], transforms)
		var type := Kit.type_of(asset)
		# The canopy of a stable in the Old West has no electric light.
		if type == "station_canopy" and Kit.period == &"western":
			type = ""
		var lamp: Array = LAMPS.get(type, [])
		if not lamp.is_empty() and (lamp[3] > 0.0 or String(asset).contains("lamp")):
			var low: Array = Kit.PIECES[asset]["min"]
			var high: Array = Kit.PIECES[asset]["max"]
			for transform: Transform3D in transforms:
				lamps.append([transform * Vector3((low[0] + high[0]) * 0.5, high[1] - lamp[3], 7.0 if lamp[2] > 20.0 else high[2] + 0.15 if lamp[3] == 0.0 or lamp[3] > 1.0 else (low[2] + high[2]) * 0.5), lamp[0], lamp[1], lamp[2], not outdoors])
		# Twice as tall means white, see light_pool.gdshader.
		var white: Array = {"floodlight": [3.2, 8.0], "station_canopy": [1.5, 0.0]}.get(type, [])
		for transform: Transform3D in transforms if outdoors and not white.is_empty() else []:
			pools.append(transform * Transform3D(Basis.from_scale(Vector3(white[0], 2.0, white[0])), Vector3(0.0, 0.16, white[1])))
		if outdoors and type == "street_lamp":
			var box: Array = [Kit.PIECES[asset]["min"], Kit.PIECES[asset]["max"]]
			for transform: Transform3D in transforms:
				pools.append(transform * Transform3D(Basis.IDENTITY, Vector3((box[0][0] + box[1][0]) * 0.5, 0.16, (box[0][2] + box[1][2]) * 0.5)))
		var fires := 0
		while Kit.PIECES.has(asset) and Kit.PIECES[asset]["anchors"].has("flame_%d" % fires):
			var tall := Kit.anchor(asset, "flame_size")
			for transform: Transform3D in transforms:
				var size := transform.basis.get_scale()
				var foot := transform * Kit.anchor(asset, "flame_%d" % fires)
				flames.append(Transform3D(Basis.from_scale(Vector3(tall.x * size.x, tall.y * size.y, 1.0)), foot))
				if fires == 0 and tall.x > 0.25:
					lamps.append([foot + Vector3(0.0, tall.y * 0.7, 0.0)] + FIRE + [not outdoors])
				if outdoors and fires == 0 and tall.x > 0.35:
					pools.append(Transform3D(Basis.from_scale(Vector3(0.6, 1.0, 0.6)), Vector3(foot.x, transform.origin.y + 0.16, foot.z)))
			fires += 1
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = context.assets.kit.mesh(Kit.unglazed(asset) if Kit.type_of(asset) in ["storefront", "mall_front", "station_front"] else asset)
		multimesh.instance_count = transforms.size()
		for index in range(transforms.size()):
			multimesh.set_instance_transform(index, transforms[index])
		var instance := MultiMeshInstance3D.new()
		instance.name = "%s_%d_%d" % [asset, key[0].x, key[0].y]
		instance.multimesh = multimesh
		# Meshes with flat pictures bring a material for each of their surfaces.
		if multimesh.mesh.get_surface_count() == 1:
			instance.material_override = context.assets.piece_material(asset, outdoors)
		if not outdoors:
			instance.layers = INDOOR_LAYER
			instance.visibility_range_end = INDOOR_RANGE
			if Kit.PIECES.has(asset) and Kit.PIECES[asset].has("far"):
				var twin := instance.duplicate() as MultiMeshInstance3D
				twin.name = "%s_far" % instance.name
				twin.multimesh = multimesh.duplicate()
				twin.multimesh.mesh = context.assets.kit.mesh(StringName(Kit.PIECES[asset]["far"]))
				twin.material_override = context.assets.piece_material(asset, outdoors) if twin.multimesh.mesh.get_surface_count() == 1 else null
				twin.visibility_range_begin = FULL_RANGE
				kit.add_child(twin)
				instance.visibility_range_end = FULL_RANGE
		elif key[0] != Vector2i.ZERO:
			instance.visibility_range_end = Context._range(asset)
		if Kit.PIECES.has(asset) and (Kit.PIECES[asset]["type"] in NO_SHADOW or outdoors and Kit.SIZES[asset].y < LOW):
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kit.add_child(instance)
	for glow: Array in [["LampLight", pools, context.assets.pool_mesh, 160.0], ["Flames", flames, context.assets.flame_mesh, 140.0 if outdoors else INDOOR_RANGE]]:
		if glow[1].is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = glow[2]
		multimesh.instance_count = glow[1].size()
		for index in glow[1].size():
			multimesh.set_instance_transform(index, glow[1][index])
		var instance := MultiMeshInstance3D.new()
		instance.name = glow[0]
		instance.multimesh = multimesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.visibility_range_end = glow[3]
		kit.add_child(instance)
	if not lamps.is_empty():
		var reach := AABB(lamps[0][0], Vector3.ZERO)
		for lamp in lamps:
			reach = reach.expand(lamp[0])
		kit.set_meta(&"lamps", lamps)
		kit.set_meta(&"reach", reach.grow(Lights.FAR))
		kit.add_to_group(Lights.LAMPS)
	for cell: Vector2i in panes:
		var mesh := ArrayMesh.new()
		Surface.add_all(mesh, panes[cell], context.assets.outdoors)
		var instance := MeshInstance3D.new()
		instance.name = "Panes_%d_%d" % [cell.x, cell.y]
		instance.mesh = mesh
		instance.visibility_range_begin = FAR_WINDOW
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kit.add_child(instance)


## Real windows are a third of a city's triangles, so from afar each is two triangles with a painted window.
static func _add_panes(surfaces: Array, piece: Dictionary, transforms: Array) -> void:
	var low: Array = piece["min"]
	var high: Array = piece["max"]
	var tone := Color(piece["color"])
	tone /= maxf(maxf(tone.r, tone.g), tone.b) * 1.15
	tone.a = 1.0
	var corners := [Vector2(low[0], low[1]), Vector2(high[0], low[1]), Vector2(high[0], high[1]), Vector2(low[0], high[1])]
	var spots := [Vector2(0.0, 1.0), Vector2.ONE, Vector2(1.0, 0.0), Vector2.ZERO]
	for frame: Transform3D in transforms:
		var normal := frame.basis.z.normalized()
		var surface: Surface = surfaces[1 if posmod(hash(frame.origin.snappedf(0.1)), 5) < 3 else 0]
		for index: int in [0, 2, 1, 0, 3, 2]:
			surface.vertices.append(frame * Vector3(corners[index].x, corners[index].y, 0.03))
			surface.normals.append(normal)
			surface.colors.append(tone)
			surface.uvs.append(spots[index])


## Collision for outdoor pieces, one body per cell of the area.
static func _build_props_collision(root: Node3D, pieces: Array[Dictionary], kit: Kit) -> void:
	var parent := Node3D.new()
	parent.name = "StreetProps"
	root.add_child(parent)
	var bodies: Dictionary = {}
	for piece in pieces:
		var at: Vector3 = piece["transform"].origin
		var cell := Vector2i((Vector2(at.x, at.z) / DETAIL_CELL).floor())
		if not bodies.has(cell):
			bodies[cell] = StaticBody3D.new()
			parent.add_child(bodies[cell])
		if Kit.type_of(piece["asset"]) in Kit.TRACED:
			var shape := CollisionShape3D.new()
			shape.shape = kit.mesh(piece["asset"]).create_trimesh_shape()
			shape.transform = piece["transform"]
			bodies[cell].add_child(shape)
			continue
		_add_piece(bodies[cell], piece)


static func _build_labels(root: Node3D, plan: Planner.CityPlan, assets: Assets) -> void:
	var parent := Node3D.new()
	parent.name = "Labels"
	root.add_child(parent)
	var labels := plan.labels.duplicate()
	for item in plan.buildings:
		labels.append_array(item.look.labels)
	_add_words(parent, labels, assets)


static func _add_words(parent: Node3D, labels: Array, assets: Assets) -> void:
	var mesh := Letters.build(labels, Surface.snap)
	if mesh == null:
		return
	var words := MeshInstance3D.new()
	words.name = "Words"
	words.mesh = mesh
	words.material_override = assets.letters
	words.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(words)


static func _build_wires(root: Node3D, points: PackedVector3Array, assets: Assets) -> void:
	if points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	mesh.surface_set_material(0, assets.wire)
	var instance := MeshInstance3D.new()
	instance.name = "Wires"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = 260.0
	root.add_child(instance)


# --- Parking garage: decks, columns, walls to lean on and a straight ramp per floor.

static func _build_garage(context: Context, parent: Node3D, plot: Dictionary) -> void:
	var frame: Transform3D = plot["frame"]
	var levels: int = plot["levels"]
	var paint := context.surface("paint")
	var body := StaticBody3D.new()
	body.name = "Garage"
	parent.add_child(body)
	var storey := Grounds.STOREY
	var deck := Grounds.DECK
	var wide := deck.x + Grounds.RAMP
	var gray := Color(0.5, 0.49, 0.47)
	var basis := Basis(Vector3.UP, atan2(frame.basis.z.x, frame.basis.z.z))
	# A clear colour makes a solid that kit pieces already show.
	var block := func(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, color: Color, solid := true) -> void:
		var at := Transform3D(basis, frame * Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5))
		var size := Vector3(x1 - x0, y1 - y0, z1 - z0)
		if color.a > 0.0:
			paint.box(at, size, color)
		if solid:
			_add_box(body, at, size)
	var low: float = plot["low"] - frame.origin.y
	block.call(0.0, wide, low, 0.0, 0.0, deck.y, gray.darkened(0.2))
	paint.box(AreaBuilder.ramp_transform(plot["ramp"]), AreaBuilder.ramp_size(plot["ramp"]), gray.darkened(0.1))
	_add_box(body, AreaBuilder.ramp_transform(plot["ramp"]), AreaBuilder.ramp_size(plot["ramp"]))
	var pick := posmod(hash(Vector2i(frame.origin.x, frame.origin.z)), 100)
	var front := Kit.one_of(&"garage_bay", pick)
	var bay: Vector3 = Kit.SIZES[front]
	var lane: Vector3 = Kit.SIZES[&"garage_ramp_walls"]
	# Bays of the kit face the front, the back and the side away from the ramp. They stop short of the
	# ramp's opening, and sit a little low so that their decks stay under the garage's own.
	var face := func(x: float, y: float, z: float, turn: float, length: float) -> void:
		context.place(front, Transform3D(basis * Basis(Vector3.UP, turn), frame * Vector3(x, y - 0.27, z)), Vector3(length / 5.0, 1.0, 4.9 / bay.z))
	for level in range(levels):
		var y := float(level) * storey
		var clad := level < levels - 1
		if clad:
			for index in 4:
				var x := (float(index) + 0.5) * wide / 4.0
				if level > 0 or absf(x - deck.x * 0.5) > 3.2 + wide / 8.0:
					face.call(x, y, 2.45, PI, wide / 4.0)
				face.call(x, y, deck.y - 2.45, 0.0, wide / 4.0)
			var aside := -PI * 0.5 if frame.basis.determinant() > 0.0 else PI * 0.5
			for index in 4:
				face.call(2.45, y, 4.9 + (float(index) + 0.5) * (deck.y - 9.8) / 4.0, aside, (deck.y - 9.8) / 4.0)
			for z: float in [2.45, deck.y - 2.45]:
				# The bays at the corners face the front and the back, so this side gets a thin one for its panel.
				var at := Transform3D(basis * Basis(Vector3.UP, aside), frame * Vector3(0.45, y - 0.29, z))
				context.place(front, at, Vector3(0.96, 1.0, 0.9 / bay.z))
			context.place(Kit.one_of(&"garage_ramp", pick), Transform3D(basis * Basis(Vector3.UP, PI), frame * Vector3(deck.x + Grounds.RAMP * 0.5, y, (Grounds.RAMP_FROM + Grounds.RAMP_TO) * 0.5)), Vector3((Grounds.RAMP - 0.3) / lane.x, 1.0, (Grounds.RAMP_TO - Grounds.RAMP_FROM) / lane.z))
		var guard := Color.TRANSPARENT if clad else gray.lightened(0.12)
		if level > 0:
			block.call(0.0, deck.x, y - 0.25, y, 0.0, deck.y, gray)
			block.call(deck.x, wide, y - 0.25, y, 0.0, Grounds.RAMP_FROM, gray)
			block.call(deck.x, wide, y - 0.25, y, Grounds.RAMP_TO, deck.y, gray)
			# Edge beams, open between floors.
			block.call(0.0, wide, y - 0.55, y + 1.0, -0.15, 0.0, guard)
		if level == levels - 1:
			for z: float in [deck.y * 0.3, deck.y * 0.7]:
				context.place(&"parking_gear_lamp", Transform3D(basis * Basis(Vector3.UP, PI * 0.5), frame * Vector3(0.4, y, z)))
		if level < levels - 1:
			var corners := PackedVector3Array()
			for x: float in [deck.x + 0.15, wide - 0.15]:
				for drop: float in [0.0, 0.25]:
					corners.append(frame * Vector3(x, y - drop, Grounds.RAMP_FROM))
					corners.append(frame * Vector3(x, y + storey - drop, Grounds.RAMP_TO))
			_add_convex(body, corners)
			block.call(deck.x, deck.x + 0.15, y, y + storey, Grounds.RAMP_FROM + 1.5, Grounds.RAMP_TO - 1.5, gray)
		if level == levels - 1:
			# Rails around the opening above the last ramp. On the floors below, the next ramp starts there.
			block.call(deck.x, wide, y, y + 1.0, Grounds.RAMP_FROM - 0.1, Grounds.RAMP_FROM, gray)
			block.call(deck.x, deck.x + 0.15, y, y + 1.0, Grounds.RAMP_FROM, Grounds.RAMP_TO - 1.5, gray)
		for x: float in [-0.15, wide]:
			block.call(x, x + 0.15, y - 0.55 if level > 0 else low, y + 1.0, 0.0, deck.y, guard if x < 0.0 else gray.lightened(0.12))
		block.call(0.0, wide, y - 0.55 if level > 0 else low, y + 1.0, deck.y, deck.y + 0.15, guard)
		if level < levels - 1:
			for x: float in [deck.x - 0.2]:
				for step in 5:
					var z := 0.25 + float(step) * (deck.y - 0.5) / 4.0
					block.call(x - 0.18, x + 0.18, y, y + storey, z - 0.18, z + 0.18, gray.darkened(0.08))
		# Stall lines on both sides of the aisle.
		for step in int((deck.y - 1.0) / Grounds.STALL.x) + 1:
			var z := 0.8 + float(step) * Grounds.STALL.x
			for x: float in [0.1, deck.x - Grounds.STALL.y - 0.1]:
				if x < 1.0 or z < Grounds.RAMP_FROM or z > Grounds.RAMP_TO - 1.0:
					block.call(x, x + Grounds.STALL.y, y, y + 0.02, z - 0.05, z + 0.05, PAINT, false)
	# Ground-floor front: walls either side of the entrance.
	block.call(0.0, deck.x * 0.5 - 3.2, low, 1.0, -0.15, 0.0, gray.lightened(0.12))
	block.call(deck.x * 0.5 + 3.2, wide, low, 1.0, -0.15, 0.0, gray.lightened(0.12))
	for car: Dictionary in plot["cars"]:
		context.place(car["asset"], car["transform"])
		_add_piece(body, car)
	block.call(deck.x * 0.5 - 1.9, deck.x * 0.5 + 1.9, storey - 0.15, storey + 0.6, -0.42, -0.34, Color("f1f0ea"), false)
	var out := -frame.basis.z
	var words := MeshInstance3D.new()
	words.mesh = Letters.build([{"text": "PARKING", "height": 0.5, "color": Color("2f5f9e"), "transform": Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), frame * Vector3(deck.x * 0.5, storey + 0.22, -0.44))}], Surface.snap)
	words.material_override = context.assets.letters
	body.add_child(words)


# --- Far view: plain boxes with painted windows.

static func build_far(plan: Planner.CityPlan, assets: Assets) -> MeshInstance3D:
	var surfaces := {"far": assets.surface("far"), "paint": assets.surface("paint")}
	for item in plan.buildings:
		var look: Style.Look = item.look
		var tone := Color(Kit.SEEN[look.family]) if not look.family.is_empty() else Color(Kit.SEEN[look.wall]) * look.wall_color
		var base := item.building.base_elevation
		var top := base + item.building.height
		var footprint := item.building.footprint
		for index in range(footprint.size()):
			var a := footprint[index]
			var b := footprint[(index + 1) % footprint.size()]
			if a.distance_to(b) > 0.01:
				var out := -Planner._inward(footprint, a, b)
				surfaces["far"].quad(Vector3(a.x, base - 2.0, a.y), Vector3(b.x, base - 2.0, b.y), Vector3(b.x, top, b.y), Vector3(a.x, top, a.y), Vector3(out.x, 0.0, out.y), tone)
		var paint: Surface = surfaces["paint"]
		var covering := Color(Kit.SEEN[look.covering])
		_flat_polygon(paint, footprint, top, Vector3.UP, covering)
		if item.building.has_meta(&"church"):
			var grand: bool = item.building.has_meta(&"cathedral")
			for outline: PackedVector2Array in [item.building.get_meta(&"church")] + ([item.building.get_meta(&"cathedral")[1]] if grand else []):
				var steeple := {"outline": outline, "from": 0.0, "to": 28.0 if grand else 13.5}
				_stage_walls(surfaces["far"], steeple, base, 0.0, tone)
				_flat_polygon(paint, outline, base + steeple["to"], Vector3.UP, covering)
		for stage: Dictionary in look.stages:
			if stage.has("mansard"):
				_mansard(paint, paint, stage, base, 0.0, covering)
				continue
			_stage_walls(surfaces["far"], stage, base, 0.0, tone)
			_flat_polygon(paint, stage["outline"], base + stage["to"], Vector3.UP, covering)
		if look.roof != &"flat":
			for shape: Dictionary in Style.roof_shapes(look, item.building):
				var p: PackedVector2Array = shape["corners"]
				var r0 := Vector3(shape["ridge"][0].x, top + shape["rise"], shape["ridge"][0].y)
				var r1 := Vector3(shape["ridge"][1].x, top + shape["rise"], shape["ridge"][1].y)
				var c := Array(p).map(func(point: Vector2) -> Vector3: return Vector3(point.x, top, point.y))
				for face: Array in [[c[0], c[1], r1], [c[0], r1, r0], [c[2], c[3], r0], [c[2], r0, r1], [c[3], c[0], r0], [c[1], c[2], r1]]:
					var normal: Vector3 = (face[1] - face[0]).cross(face[2] - face[0]).normalized()
					if normal.y < -0.01 or (absf(normal.y) <= 0.01 and normal.dot(face[0] - (c[0] + c[2]) * 0.5) < 0.0):
						normal = -normal
					paint.triangle(face[0], face[1], face[2], normal, covering)
	for patch in plan.paint:
		if patch.has("far"):
			# Fields keep their colour in the distance.
			var corners: PackedVector2Array = patch["polygon"]
			for index in 64:
				var p: Array = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)].map(func(step: Vector2) -> Vector3:
					var share := (Vector2(index % 8, index / 8) + step) / 8.0
					var at := corners[0].lerp(corners[1], share.x).lerp(corners[3].lerp(corners[2], share.x), share.y)
					return Vector3(at.x, Gen.terrain_height(plan.ground, at) + 0.35, at.y))
				for triangle: Array in [[p[0], p[1], p[2]], [p[0], p[2], p[3]]]:
					surfaces["paint"].triangle(triangle[0], triangle[1], triangle[2], Vector3.UP, patch["color"])
		elif absf(FoundationBlockRecord._signed_area(patch["polygon"])) > FAR_PATCH:
			_far_patch(surfaces["paint"], plan.ground, patch["polygon"], Color(Kit.TONES.get(patch["surface"], "ffffff")) * (patch["color"] as Color), 0.45)
	for entry in plan.surfaces:
		if not (entry[0] as PackedVector2Array).is_empty():
			_far_patch(surfaces["paint"], plan.ground, entry[0], ground_tone(entry[1]), 0.3)
	for piece in plan.street:
		if Kit.type_of(piece["asset"]) in ["tree", "street_tree"] and Kit.SIZES[piece["asset"]].y > 2.5:
			_far_tree(surfaces["paint"], piece)
	for plot in plan.plots:
		if plot["kind"] == &"garage":
			var outline: PackedVector2Array = plot["outline"]
			var height: float = plot["frame"].origin.y + float(plot["levels"] - 1) * Grounds.STOREY + 1.0
			for index in 4:
				var a := outline[index]
				var b := outline[(index + 1) % 4]
				var out := -Planner._inward(outline, a, b)
				surfaces["paint"].quad(Vector3(a.x, height - 14.0, a.y), Vector3(b.x, height - 14.0, b.y), Vector3(b.x, height, b.y), Vector3(a.x, height, a.y), Vector3(out.x, 0.0, out.y), Color(0.62, 0.61, 0.58))
			_flat_polygon(surfaces["paint"], outline, height - 1.0, Vector3.UP, Color(0.6, 0.6, 0.58))
	var mesh := ArrayMesh.new()
	Surface.add_all(mesh, surfaces.values(), assets.outdoors)
	var instance := MeshInstance3D.new()
	instance.name = "Skyline"
	instance.mesh = mesh
	return instance


## The colour that a kind of ground has in the pattern of near tiles, see ground.gdshader.
static func ground_tone(type: int) -> Color:
	return {FoundationTerrainSurface.Type.GRASS: Color("667d54"), FoundationTerrainSurface.Type.CONCRETE: Color("a6aeba")}.get(type, FoundationTerrainSurface.color(type))


## A lawn, a car park or a square in the distance.
static func _far_patch(paint: Surface, ground: Gen.AreaResult, polygon: PackedVector2Array, color: Color, lift: float) -> void:
	var order := Geometry2D.triangulate_polygon(polygon)
	var high := func(at: Vector2) -> Vector3: return Vector3(at.x, Gen.terrain_height(ground, at) + lift, at.y)
	for index in range(0, order.size(), 3):
		paint.triangle(high.call(polygon[order[index]]), high.call(polygon[order[index + 1]]), high.call(polygon[order[index + 2]]), Vector3.UP, color)


## Two pyramids, one on the other, as large as the crown of the tree: the upper one is the taller the more it is a fir.
static func _far_tree(paint: Surface, piece: Dictionary) -> void:
	var size: Vector3 = Kit.SIZES[piece["asset"]] * (piece.get("scale", Vector3.ONE) as Vector3)
	var at: Vector3 = (piece["transform"] as Transform3D).origin
	var color := Color(Kit.PIECES[piece["asset"]]["color"])
	var middle := at + Vector3.UP * size.y * (0.35 if String(piece["asset"]).contains("pine") or String(piece["asset"]).contains("fir") else 0.6)
	for k in 4:
		var u := Vector2.from_angle(TAU * k / 4.0) * size.x * 0.5
		var v := Vector2.from_angle(TAU * (k + 1) / 4.0) * size.x * 0.5
		var out := Vector3(u.x + v.x, size.x * 0.5, u.y + v.y).normalized()
		paint.triangle(middle + Vector3(u.x, 0.0, u.y), middle + Vector3(v.x, 0.0, v.y), at + Vector3.UP * size.y, out, color)
		paint.triangle(middle + Vector3(u.x, 0.0, u.y), middle + Vector3(v.x, 0.0, v.y), at + Vector3.UP * size.y * 0.25, Vector3(out.x, -out.y, out.z), color)


## Invisible walls, so a walker cannot step off the generated terrain.
static func _build_boundary(result: Gen.AreaResult, root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	root.add_child(body)
	var center := result.rect.get_center()
	var size := result.rect.size
	for sign: float in [-1.0, 1.0]:
		_add_box(body, Transform3D(Basis.IDENTITY, Vector3(center.x + sign * size.x * 0.5, 0.0, center.y)), Vector3(1.0, 400.0, size.y + 1.0))
		_add_box(body, Transform3D(Basis.IDENTITY, Vector3(center.x, 0.0, center.y + sign * size.y * 0.5)), Vector3(size.x + 1.0, 400.0, 1.0))
