extends RefCounted

## The ArtBench furniture, window and street pieces used by the furnished city.
## Contract: 1 unit = 1 m, Y up, +Z front, origin at the bottom centre. Sizes are part of the
## plan data, so planning never loads a mesh and collision matches even when art is missing.

const FOLDER := "res://addons/foundation/city/kit/"
const SIZES := {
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
	# Building fronts, roofs, planting, street equipment and parking.
	&"window_sash": Vector3(1.5, 1.5, 0.2719),
	&"window_grid": Vector3(1.5, 1.5, 0.1875),
	&"window_casement": Vector3(1.5, 1.5, 0.3187),
	&"window_picture": Vector3(1.5, 1.5, 0.1875),
	&"awning_sloped": Vector3(2.6875, 0.75, 1.1929),
	&"awning_scalloped": Vector3(2.5469, 0.6781, 1.0125),
	&"canopy_slab": Vector3(2.0781, 0.5736, 1.2969),
	&"canopy_gable": Vector3(2.3906, 0.5592, 1.3281),
	&"canopy_glass": Vector3(2.0781, 0.6486, 1.2969),
	&"canopy_arched": Vector3(2.2656, 0.5281, 1.25),
	&"portico": Vector3(4.4688, 4.0, 1.775),
	&"portico_square": Vector3(3.8125, 3.7526, 1.5156),
	&"sign_plain": Vector3(3.2656, 0.5625, 0.125),
	&"sign_framed": Vector3(3.4281, 0.5781, 0.1781),
	&"sign_lamps": Vector3(3.3906, 0.6375, 0.3641),
	&"blade_plate": Vector3(0.0625, 0.8625, 1.0088),
	&"blade_cross": Vector3(0.075, 0.7844, 0.9463),
	&"blade_cup": Vector3(0.0812, 0.7688, 0.9776),
	&"blade_bag": Vector3(0.0938, 0.7688, 0.9307),
	&"fire_escape": Vector3(2.625, 3.0447, 1.0),
	&"balcony_bars": Vector3(2.1719, 1.1406, 1.0781),
	&"balcony_glass": Vector3(2.1094, 1.0781, 1.0469),
	&"roller_door": Vector3(3.3281, 2.8906, 0.2656),
	&"wall_lantern": Vector3(0.1591, 0.4003, 0.2707),
	&"wall_cage": Vector3(0.1963, 0.3378, 0.2817),
	&"flagpole": Vector3(1.3781, 3.9844, 0.2972),
	&"chimney": Vector3(0.9062, 1.7656, 0.6562),
	&"roof_unit": Vector3(1.6875, 1.05, 1.1437),
	&"roof_unit_duct": Vector3(1.8594, 1.625, 1.2687),
	&"water_tank": Vector3(2.2424, 3.8906, 2.1861),
	&"roof_vent": Vector3(0.5156, 0.7344, 0.4904),
	&"roof_pipes": Vector3(0.5203, 0.75, 0.2391),
	&"skylight": Vector3(1.8906, 0.6562, 1.3594),
	&"skylight_saw": Vector3(2.0, 0.6562, 1.3844),
	&"antenna": Vector3(1.0625, 3.1406, 0.7437),
	&"antenna_cell": Vector3(0.457, 2.8281, 0.4375),
	&"smokestack": Vector3(1.3131, 3.9688, 1.3131),
	&"smokestack_steel": Vector3(1.2829, 4.0, 1.2829),
	&"tree_round": Vector3(2.6071, 3.6828, 2.6071),
	&"tree_layered": Vector3(1.9179, 3.6719, 2.0526),
	&"tree_conifer": Vector3(2.6621, 3.5266, 2.6216),
	&"tree_columnar": Vector3(1.2883, 3.6875, 1.2687),
	&"tree_grate": Vector3(2.5778, 3.7592, 2.5778),
	&"shrub_ball": Vector3(1.0312, 0.8125, 0.9808),
	&"shrub_loose": Vector3(0.809, 0.7656, 0.8404),
	&"shrub_flowering": Vector3(0.7392, 0.8125, 0.768),
	&"hedge": Vector3(2.1719, 1.1094, 0.7188),
	&"flower_bed": Vector3(2.1063, 0.2688, 1.072),
	&"fence_picket": Vector3(1.9531, 0.9844, 0.0812),
	&"fence_iron": Vector3(2.1562, 1.375, 0.0812),
	&"fence_chain": Vector3(2.0781, 2.0625, 0.0812),
	&"fence_board": Vector3(2.1562, 1.6875, 0.0812),
	&"fountain": Vector3(4.8125, 1.75, 4.8125),
	&"statue": Vector3(1.3125, 3.7031, 1.3125),
	&"obelisk": Vector3(1.1875, 3.6562, 1.1875),
	&"boulder": Vector3(1.3721, 0.9219, 1.3218),
	&"boulder_group": Vector3(2.2749, 1.5625, 2.2411),
	&"play_swing": Vector3(2.85, 2.2062, 1.9616),
	&"play_slide": Vector3(0.55, 2.2969, 1.9904),
	&"play_seesaw": Vector3(2.9792, 0.875, 0.4375),
	&"play_climber": Vector3(2.25, 2.2344, 1.3625),
	&"power_pole": Vector3(1.25, 3.7812, 0.166),
	&"power_transformer": Vector3(1.25, 3.7812, 0.4297),
	&"traffic_light": Vector3(3.1069, 3.4688, 0.4026),
	&"name_sign": Vector3(1.375, 2.6437, 1.375),
	&"stop_sign": Vector3(0.563, 2.4768, 0.0844),
	&"parking_sign": Vector3(0.5906, 2.4219, 0.085),
	&"parking_meter": Vector3(0.2125, 1.4219, 0.1812),
	&"parking_kiosk": Vector3(0.425, 1.3906, 0.325),
	&"bus_stop": Vector3(0.6094, 2.7969, 0.125),
	&"utility_box": Vector3(1.3906, 1.375, 0.7812),
	&"dumpster": Vector3(2.2031, 1.175, 1.2188),
	&"yard_drums": Vector3(1.0927, 0.875, 1.0175),
	&"yard_crates": Vector3(1.2747, 1.1556, 0.7166),
	&"yard_pallets": Vector3(1.2969, 1.0391, 1.0505),
	&"yard_reel": Vector3(1.0938, 1.0663, 0.6662),
	&"container": Vector3(4.875, 2.4688, 2.5938),
	&"site_office": Vector3(4.875, 2.5312, 2.3438),
	&"car_sedan": Vector3(1.8531, 1.4286, 4.4313),
	&"car_hatch": Vector3(1.8844, 1.3817, 4.5094),
	&"car_wagon": Vector3(2.0563, 1.4598, 4.775),
	&"car_van": Vector3(1.7906, 1.7989, 4.275),
	&"car_pickup": Vector3(1.8844, 1.3192, 3.9938),
	&"parking_gate": Vector3(3.0469, 1.0625, 0.4375),
}

## Pieces to walk over.
const FLAT: Array[StringName] = [&"rug_large", &"flower_bed", &"shrub_flowering", &"shrub_loose"]
const TRUNK := [Vector3(0.0, 1.0, 0.0), Vector3(0.24, 2.0, 0.24)]
## Pieces whose solid part is smaller than their outline: [centre, size].
const SOLID := {
	&"street_lamp": [Vector3(-0.25, 1.7, 0.0), Vector3(0.2, 3.4, 0.2)],
	&"street_shelter": [Vector3(0.0, 1.3, -0.42), Vector3(3.2, 2.6, 0.5)],
	&"tree_round": TRUNK, &"tree_layered": TRUNK, &"tree_conifer": TRUNK, &"tree_columnar": TRUNK, &"tree_grate": TRUNK,
	&"power_pole": TRUNK, &"power_transformer": TRUNK, &"flagpole": [Vector3(-0.55, 1.0, 0.0), Vector3(0.15, 2.0, 0.15)],
	&"traffic_light": [Vector3(1.42, 1.5, 0.0), Vector3(0.2, 3.0, 0.2)], &"name_sign": [Vector3(0.0, 1.0, 0.0), Vector3(0.1, 2.0, 0.1)],
	&"bus_stop": [Vector3(-0.16, 1.4, 0.0), Vector3(0.2, 2.8, 0.2)],
	&"play_swing": [Vector3(0.0, 1.1, 0.0), Vector3(0.1, 0.1, 0.1)], &"play_climber": [Vector3(0.0, 1.1, 0.0), Vector3(2.0, 2.2, 1.0)],
}

var _meshes: Dictionary = {}


## Returns the kit mesh, or a plain box of the same size when the asset cannot be loaded.
func mesh(asset: StringName) -> Mesh:
	if _meshes.has(asset):
		return _meshes[asset]
	var found: Mesh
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
