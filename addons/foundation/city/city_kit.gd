extends RefCounted

## The ArtBench furniture and window pieces used by the furnished city.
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
