extends SceneTree

## Packs the ArtBench kits into the files the city loads: per period <period>.res with the models and
## <period>.json with their sizes, attachment points, styles, furniture and rooms. Every texture of the
## kits is a sheet of eight 128 px swatches. Here every swatch becomes a pattern and a palette row of the
## "Pixel art" look (pixel/pixel.gd), so all periods draw with one material and need no textures of their own.
## godot --headless --path . --script res://addons/foundation/city/pack_kit.gd -- <ArtBench exports folder> [period...]

const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Pixel = preload("res://addons/foundation/city/pixel/pixel.gd")
const OUT := "res://addons/foundation/city/kit/"
## The modern city mixes buildings of three ages. Newest first: it lends its outdoor pieces to the others.
const PERIODS := {
	"modern": ["new", "mid", "old"], "western": ["western"], "primitive": ["primitive"], "tribal": ["tribal"],
	"wasteland": ["wasteland"], "future": ["future"],
}
## The first four districts of the modern city also come in two more looks, from a kit of their own.
const FIRST := "exterior_kit"
const FIRST_DISTRICTS: Array[String] = ["commercial", "administrative", "residential", "industrial"]
## Outdoor types that carry wires, letters or marks at fixed places, so one age serves all.
const AGELESS: PackedStringArray = ["utility_pole", "road_sign", "billboard", "parking_bays", "garage_bay", "garage_ramp", "tunnel", "cliff", "thicket"]
const SWATCH := 128
## Depth of the pane in the kit's windows. It is left out, so that open buildings can be seen into.
const PANE := Vector2(-0.1695, -0.143)

## Per swatch its pattern and palette row, and the list of all known ones by MD5.
var _looks: Array[Array] = []
var _known: Dictionary = {}
var _strange := 0
var _tones: Array[Color] = []
var _swatch_ids: Dictionary = {}
var _sheets: Dictionary = {}
var _jobs: Array[Dictionary] = []
var _pieces: Dictionary = {}
var _surfaces: Dictionary = {}
var _surface_tones: Dictionary = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not FileAccess.file_exists(args[0].path_join("world_kit/new/world.json")):
		printerr("Give the exports folder of ArtBench Workshop (the one with world_kit and exterior_kit).")
		quit(1)
		return
	_known = _read(args[0].path_join("pixel_kit/swatches.json"))
	# Written with the modern city only, so that periods can be packed side by side.
	var ok := args.size() > 1 and not "modern" in args or _pack_single()
	for period: String in args.slice(1) if args.size() > 1 else PERIODS.keys():
		ok = _pack(args[0], period) and ok
	quit(0 if ok else 1)


func _clear() -> void:
	for store: Variant in [_looks, _tones, _swatch_ids, _sheets, _jobs, _pieces, _surfaces, _surface_tones]:
		store.clear()


## The older single pieces, which every period uses. The chair has a sheet of its own: 2 x 2 swatches.
func _pack_single() -> bool:
	_clear()
	for id: StringName in Kit.SINGLE:
		_add_model(OUT + "source/" + String(id) + ".gltf", id, {"type": id, "anchors": {}, "min": [], "max": []})
	var fixed := Pixel.LAYERS.size()
	_looks.append([Pixel.LAYERS.find("weave"), fixed + 3])
	_looks.append([Pixel.LAYERS.find("wood"), fixed + 2])
	_tones.append(Color("415c5e"))
	_tones.append(Color("94502f"))
	var last := _looks.size() - 1
	_jobs[0]["sheet"] = PackedInt32Array([last, last - 1, last, last, last, last, last, last])
	_jobs[0]["wide"] = 0.5
	_strange = 0
	for index in _jobs.size():
		_shape(index)
	return ResourceSaver.save(_library(), OUT + "single.res", ResourceSaver.FLAG_COMPRESS) == OK


func _pack(exports: String, period: String) -> bool:
	_clear()
	var styles := {}
	var furniture := {}
	var catalog := {"period": period, "styles": styles, "furniture": furniture, "tones": _surface_tones}
	var first: Dictionary = _read(exports.path_join(FIRST).path_join("exterior.json"))
	catalog["purposes"] = first["purposes"]
	if period == "modern":
		_add_first(exports.path_join(FIRST), first, styles)
	for age: String in PERIODS[period]:
		_add_period(exports.path_join("world_kit").path_join(age), age, period, styles, furniture, catalog)
	# What a kind of furniture that this period lacks is replaced by, as the kit's own rooms have it.
	var swaps := {}
	var modern: Dictionary = _read(exports.path_join("world_kit/new/world.json"))
	var model: Dictionary = modern["rooms"]
	var known: Dictionary = modern["furniture"].values()[0]
	for room: String in model:
		if not catalog["rooms"].has(room):
			continue
		for index in mini(model[room]["types"].size(), catalog["rooms"][room].size()):
			var type: String = model[room]["types"][index]
			var here: String = catalog["rooms"][room][index]
			if type != here and known.has(type) and not swaps.has(type) and not furniture.values().any(func(set: Dictionary) -> bool: return set.has(type)):
				swaps[type] = here
	catalog["swaps"] = swaps
	var workers := WorkerThreadPool.add_group_task(_shape, _jobs.size())
	WorkerThreadPool.wait_for_group_task_completion(workers)
	return _save(period, catalog)


## The four first districts, each in the looks "a" and "b", and their streets.
func _add_first(folder: String, first: Dictionary, styles: Dictionary) -> void:
	for key: String in first["styles"]:
		var source: Dictionary = first["styles"][key]
		var style := {"name": source["name"], "pitched": source["pitched_roof"], "roof": _surface(folder, source["roof"], ""), "looks": {}}
		for letter: String in source["looks"]:
			var look: Dictionary = source["looks"][letter]
			style["looks"][letter] = {"wall": _surface(folder, look["wall"], ""), "cladding": _surface(folder, look["cladding"], ""), "pieces": look["pieces"], "signs": source["signs"]}
		styles[key] = style
	for model: Dictionary in _read(folder.path_join("kit.json")):
		_add_model(folder.path_join(model["id"] + ".gltf"), model["id"], model)


func _add_period(folder: String, age: String, period: String, styles: Dictionary, furniture: Dictionary, catalog: Dictionary) -> void:
	var world: Dictionary = _read(folder.path_join("world.json"))
	var name_of := func(id: String) -> String:
		var name := id.get_slice("/", 1)
		if not id.begins_with("districts/"):
			return name + "_" + age if period == "modern" else name
		# The first four districts have signs of the same name in their own kit.
		return "%s_%s%s" % [name, age, "_c" if period == "modern" and FIRST_DISTRICTS.any(func(district: String) -> bool: return name.ends_with("_" + district)) else ""]
	for district: String in world["districts"]:
		var source: Dictionary = world["districts"][district]
		var look := {"wall": _surface(folder, source["wall"], age), "cladding": _surface(folder, source["cladding"], age), "pieces": {}, "signs": {}}
		for piece: String in source["pieces"]:
			look["pieces"][piece] = name_of.call(source["pieces"][piece])
		for icon: String in source["signs"]:
			look["signs"][icon] = name_of.call(source["signs"][icon])
		var style: Dictionary = styles.get_or_add("%s_%s" % [district, age], {
			"pitched": "house" in source["uses"], "roof": _surface(folder, source["roof"], age), "looks": {},
		})
		style["name"] = source["name"]
		style["uses"] = source["uses"]
		style["floors"] = source["storeys"]
		style["inside"] = source["furniture_style"] + ("_" + age if period == "modern" else "")
		style["looks"]["a" if style["looks"].is_empty() else "c"] = look
	for style: String in world["furniture"]:
		var set := {}
		for type: String in world["furniture"][style]:
			set[type] = world["furniture"][style][type].map(name_of)
		furniture[style + ("_" + age if period == "modern" else "")] = set
	for room: String in world["rooms"]:
		catalog.get_or_add("rooms", {}).get_or_add(room, world["rooms"][room]["types"])
	for ground: String in world["ground"]:
		_surface(folder, ground, "")
	for model: Dictionary in _read(folder.path_join("kit.json")):
		var id: String = model["id"]
		if model["type"] == "sample_building":
			continue
		var name: String = name_of.call(id)
		if id.begins_with("outdoor/"):
			# The plain name is what the city asks for. Other ages of the same piece are "<name>@<age>".
			name = id.get_slice("/", 1)
			if _pieces.has(name):
				_pieces[name].get_or_add("ages", []).append(age)
				if model["type"] in AGELESS:
					continue
				name += "@" + age
			elif period == "modern":
				model["ages"] = [age]
		_add_model(folder.path_join(id + ".gltf"), name, model)


func _add_model(path: String, id: String, model: Dictionary) -> void:
	var data: Dictionary = _read(path)
	var picture := String(data["images"][0]["uri"]).get_slice(",", 1)
	var key := picture.md5_text()
	if not _sheets.has(key):
		var image := Image.new()
		image.load_png_from_buffer(Marshalls.base64_to_raw(picture))
		image.convert(Image.FORMAT_RGB8)
		var ids := PackedInt32Array()
		for index in 8:
			ids.append(_swatch(image.get_region(Rect2i(index % 4 * SWATCH, index / 4 * SWATCH, SWATCH, SWATCH))))
		_sheets[key] = ids
	var anchors := {}
	for name: String in model["anchors"]:
		if name in ["sign_text", "foot", "support"] or name.begins_with("name_") or name.begins_with("wire_"):
			anchors[name] = _round(model["anchors"][name])
	_pieces[id] = {"type": model["type"], "min": _round(model["min"]), "max": _round(model["max"]), "anchors": anchors}
	if model.has("ages"):
		_pieces[id]["ages"] = model["ages"]
	_jobs.append({"id": id, "data": data, "sheet": _sheets[key], "open": model["type"] == "window", "lamp": model["type"] == "street_lamp"})


func _swatch(image: Image) -> int:
	var key := image.get_data().hex_encode().md5_text()
	if not _swatch_ids.has(key):
		_swatch_ids[key] = _looks.size()
		if not _known.has(key):
			_strange += 1
		_looks.append(_known.get(key, [Pixel.LAYERS.find("smooth"), Pixel.LAYERS.size()]))
		_tones.append(_average(image))
	return _swatch_ids[key]


## Turns one model into mesh arrays. Runs on worker threads; every job only touches its own entry.
func _shape(index: int) -> void:
	var job := _jobs[index]
	var data: Dictionary = job["data"]
	var buffer := Marshalls.base64_to_raw(String(data["buffers"][0]["uri"]).get_slice(",", 1))
	var attributes: Dictionary = data["meshes"][0]["primitives"][0]["attributes"]
	var points := _floats(data, buffer, attributes["POSITION"], 3)
	var uvs := _floats(data, buffer, attributes["TEXCOORD_0"], 2)
	var corners := PackedVector3Array()
	var corner_uvs := PackedVector2Array()
	var sum := Vector3.ZERO
	var weight := 0.0
	for first in range(0, points.size() / 3, 3):
		var p: Array[Vector3] = []
		var uv: Array[Vector2] = []
		for corner in range(first, first + 3):
			p.append(Vector3(points[corner * 3], points[corner * 3 + 1], points[corner * 3 + 2]))
			uv.append(Vector2(uvs[corner * 2] * job.get("wide", 1.0), uvs[corner * 2 + 1]))
		if job["open"] and p.all(func(point: Vector3) -> bool: return point.z > PANE.x and point.z < PANE.y):
			continue
		var cell := ((uv[0] + uv[1] + uv[2]) / 3.0 * Vector2(4.0, 2.0)).floor()
		var tone := _tones[job["sheet"][posmod(int(cell.y), 2) * 4 + posmod(int(cell.x), 4)]]
		var area := (p[1] - p[0]).cross(p[2] - p[0]).length()
		sum += Vector3(tone.r, tone.g, tone.b) * area
		weight += area
		corners.append_array(p)
		corner_uvs.append_array(uv)
	var arrays := Pixel.arrays(corners, corner_uvs, Array(job["sheet"]).map(func(id: int) -> Array: return _looks[id]))
	var out_points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	sum /= maxf(weight, 0.0001)
	job["arrays"] = arrays
	if job["lamp"]:
		# The post of a lamp stands under one end of its arm.
		var low := AABB()
		for point in out_points:
			if point.y < 0.15:
				low = low.expand(point) if low.has_volume() else AABB(point, Vector3.ONE * 0.0001)
		job["foot"] = [snappedf(low.get_center().x, 0.0001), 0.0, snappedf(low.get_center().z, 0.0001)]
	job["color"] = Color(sum.x, sum.y, sum.z).to_html(false)
	job.erase("data")


static func _floats(data: Dictionary, buffer: PackedByteArray, accessor: int, width: int) -> PackedFloat32Array:
	var entry: Dictionary = data["accessors"][accessor]
	var view: Dictionary = data["bufferViews"][entry["bufferView"]]
	var from := int(view.get("byteOffset", 0)) + int(entry.get("byteOffset", 0))
	return buffer.slice(from, from + int(entry["count"]) * width * 4).to_float32_array()


func _library() -> MeshLibrary:
	var library := MeshLibrary.new()
	for index in _jobs.size():
		var job := _jobs[index]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, job["arrays"], [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Pixel.FORMAT)
		library.create_item(index)
		library.set_item_name(index, job["id"])
		library.set_item_mesh(index, mesh)
		_pieces[job["id"]]["color"] = job["color"]
		if job.has("foot"):
			_pieces[job["id"]]["anchors"]["foot"] = job["foot"]
	library.set_meta(&"surfaces", _surfaces)
	return library


func _save(period: String, catalog: Dictionary) -> bool:
	var library := _library()
	var error := ResourceSaver.save(library, OUT + period + ".res", ResourceSaver.FLAG_COMPRESS)
	# One piece per line keeps changes to the kit readable in a diff.
	var file := FileAccess.open(OUT + period + ".json", FileAccess.WRITE)
	var parts := PackedStringArray()
	for key: String in catalog:
		if catalog[key] is Dictionary and key in ["styles", "furniture", "rooms"]:
			parts.append("\"%s\": {\n%s}" % [key, _lines(catalog[key])])
		else:
			parts.append("\"%s\": %s" % [key, JSON.stringify(catalog[key])])
	parts.append("\"pieces\": {\n%s}" % _lines(_pieces))
	file.store_string("{\n%s\n}\n" % ",\n".join(parts))
	file.close()
	print("Packed %s: %d models, %d swatches (%d unknown), %d surfaces." % [period, _pieces.size(), _looks.size(), _strange, _surfaces.size()])
	return error == OK and _strange == 0 and _pieces.size() == _jobs.size()


static func _lines(entries: Dictionary) -> String:
	return ",\n".join(entries.keys().map(func(key: String) -> String: return "\"%s\": %s" % [key, JSON.stringify(entries[key])])) + "\n"


## Name of a wall, roof or ground, kept as its pattern and palette row.
func _surface(folder: String, path: String, age: String) -> String:
	var name := path.get_file().get_basename() + ("" if age.is_empty() else "_" + age)
	if not _surfaces.has(name):
		var image := Image.load_from_file(folder.path_join(path))
		_surface_tones[name] = _average(image).to_html(false)
		image.convert(Image.FORMAT_RGB8)
		var look: Array = _looks[_swatch(image)]
		_surfaces[name] = Vector2(look[0], look[1])
	return name


static func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func _average(image: Image) -> Color:
	var small := image.duplicate() as Image
	small.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	return small.get_pixel(0, 0)


static func _round(values: Array) -> Array:
	return values.map(func(value: float) -> float: return snappedf(value, 0.0001))
