extends SceneTree

## Packs an ArtBench exterior kit into two files the city loads: exterior.res holds the models and
## textures, exterior.json their sizes, attachment points, styles and colours. The kit repeats the
## same few textures in hundreds of files; here every texture and material exists once.
## godot --headless --path . --script res://addons/foundation/city/pack_exterior.gd -- <kit folder>

const OUT := "res://addons/foundation/city/kit/exterior"
## Depth of the pane in the kit's windows. It is left out, so that open buildings can be seen into.
const PANE := Vector2(-0.1695, -0.143)

var _textures: Dictionary = {}
var _materials: Dictionary = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not FileAccess.file_exists(args[0].path_join("kit.json")):
		printerr("Give the folder of an ArtBench exterior kit (the one with kit.json).")
		quit(1)
		return
	var folder := args[0]
	var styles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("exterior.json")))
	var models: Array = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("kit.json")))
	var library := MeshLibrary.new()
	var pieces := {}
	var failed := 0
	for index in models.size():
		var model: Dictionary = models[index]
		var id: String = model["id"]
		var packed := _model(folder.path_join(id + ".gltf"), model["type"] == "window")
		if packed.is_empty():
			printerr("Cannot read ", id)
			failed += 1
			continue
		library.create_item(index)
		library.set_item_name(index, id)
		library.set_item_mesh(index, packed["mesh"])
		var anchors := {}
		for key: String in model["anchors"]:
			if not key in ["placement", "opening"]:
				anchors[key] = _round(model["anchors"][key])
		pieces[id] = {"type": model["type"], "min": _round(model["min"]), "max": _round(model["max"]), "anchors": anchors, "color": packed["color"]}
	var surfaces := {}
	var tones := {}
	for file in DirAccess.get_files_at(folder.path_join("surfaces")):
		if file.get_extension() == "png":
			var image := Image.load_from_file(folder.path_join("surfaces").path_join(file))
			tones[file.get_basename()] = _average(image)
			surfaces[file.get_basename()] = _texture(image)
	library.set_meta(&"surfaces", surfaces)
	var error := ResourceSaver.save(library, OUT + ".res", ResourceSaver.FLAG_COMPRESS)
	var file := FileAccess.open(OUT + ".json", FileAccess.WRITE)
	# One piece per line keeps changes to the kit readable in a diff.
	file.store_string("{\n\"eras\": %s,\n\"purposes\": %s,\n\"tones\": %s,\n\"styles\": {\n" % [JSON.stringify(styles["eras"]), JSON.stringify(styles["purposes"]), JSON.stringify(tones)])
	file.store_string(",\n".join(styles["styles"].keys().map(func(key: String) -> String: return "\"%s\": %s" % [key, JSON.stringify(styles["styles"][key])])))
	file.store_string("},\n\"pieces\": {\n")
	file.store_string(",\n".join(pieces.keys().map(func(key: String) -> String: return "\"%s\": %s" % [key, JSON.stringify(pieces[key])])))
	file.store_string("}\n}\n")
	file.close()
	print("Packed %d models with %d textures and %d surfaces, %d failed." % [pieces.size(), _materials.size(), surfaces.size(), failed])
	quit(0 if error == OK and failed == 0 else 1)


## {"mesh", "color"}, or empty when the file cannot be read.
func _model(path: String, open: bool) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return {}
	var picture := String(data["images"][0]["uri"]).get_slice(",", 1)
	var key := picture.md5_text()
	if not _materials.has(key):
		var image := Image.new()
		if image.load_png_from_buffer(Marshalls.base64_to_raw(picture)) != OK:
			return {}
		_textures[key] = image.duplicate()
		var material := StandardMaterial3D.new()
		material.albedo_texture = _texture(image)
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		material.metallic_specular = 0.3
		_materials[key] = material
	var state := GLTFState.new()
	if GLTFDocument.new().append_from_file(path, state) != OK or state.get_meshes().size() != 1:
		return {}
	var source: ImporterMesh = (state.get_meshes()[0] as GLTFMesh).mesh
	var arrays := source.get_surface_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var order := PackedInt32Array(range(points.size())) if arrays[Mesh.ARRAY_INDEX] == null else arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var texture: Image = _textures[key]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(_materials[key])
	var sum := Vector3.ZERO
	var weight := 0.0
	for first in range(0, order.size(), 3):
		var corners := [order[first], order[first + 1], order[first + 2]]
		if open and corners.all(func(corner: int) -> bool: return points[corner].z > PANE.x and points[corner].z < PANE.y):
			continue
		var uv := (uvs[corners[0]] + uvs[corners[1]] + uvs[corners[2]]) / 3.0
		var area := (points[corners[1]] - points[corners[0]]).cross(points[corners[2]] - points[corners[0]]).length()
		var texel := texture.get_pixel(clampi(int(uv.x * texture.get_width()), 0, texture.get_width() - 1), clampi(int(uv.y * texture.get_height()), 0, texture.get_height() - 1))
		sum += Vector3(texel.r, texel.g, texel.b) * area
		weight += area
		for corner: int in corners:
			tool.set_normal(normals[corner])
			tool.set_uv(uvs[corner])
			tool.add_vertex(points[corner])
	tool.index()
	sum /= maxf(weight, 0.0001)
	return {"mesh": tool.commit(), "color": Color(sum.x, sum.y, sum.z).to_html(false)}


static func _texture(image: Image) -> Texture2D:
	image.convert(Image.FORMAT_RGB8)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _average(image: Image) -> String:
	var small := image.duplicate() as Image
	small.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	return small.get_pixel(0, 0).to_html(false)


static func _round(values: Array) -> Array:
	return values.map(func(value: float) -> float: return snappedf(value, 0.0001))
