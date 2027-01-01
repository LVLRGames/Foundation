extends RefCounted

## The river and the sea of a city: water, quays, bridges, piers and boats. Where they are is decided in
## city_region.gd; the ground there really goes down below the water. Node-free apart from build_water().

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")
const District = preload("res://addons/foundation/city/city_district.gd")

## Paving behind the edge of a quay, in front of the pavement of the street there.
const PAVED := 4.5
const PAVED_SHORE := 2.6
const BLOCK := 4.0
## Height of the deck of a jetty above its feet.
const DECK := 1.88
const STONE := Color(0.62, 0.6, 0.57)


static func has_water(region: Region, tile: Vector2i) -> bool:
	return region.has_river(tile) or region.has_sea(tile)


# --- Ground

## The ground of a tile with the river bed cut into it: a copy, or the same when the tile has no river.
static func carved(area: Gen.AreaResult, region: Region) -> FoundationTerrainData:
	var source := area.terrain
	var tile := Region.tile_at(area.rect.get_center())
	if region == null or not has_water(region, tile):
		return source
	var data := FoundationTerrainData.new(source.seed, source.grid_cells, source.cell_size, source.height_step, source.chunk_cells, source.generator_version, source.content_pack_version)
	data.vertex_heights = source.vertex_heights.duplicate()
	data.cell_surfaces = source.cell_surfaces.duplicate()
	data.cell_diagonals = source.cell_diagonals.duplicate()
	var size := source.grid_cells + Vector2i.ONE
	var sea := region.has_sea(tile)
	var river := region.has_river(tile) or region.has_river(tile - region.sea)
	# The river keeps to the middle of its row of tiles.
	var middle := (Vector2.ONE * 0.5 + Vector2(region.river)) * Region.TILE - area.terrain_origin
	var band := Vector2(region.river.abs())
	for y in size.y:
		if not sea and band.y > 0.0 and absf(y * source.cell_size - middle.y) > 66.0:
			continue
		for x in size.x:
			if not sea and band.x > 0.0 and absf(x * source.cell_size - middle.x) > 66.0:
				continue
			var at := area.terrain_origin + Vector2(x, y) * source.cell_size
			var index := y * size.x + x
			if river and absf(region.river_side(at)) <= Region.RIVER + Region.BEHIND:
				data.vertex_heights[index] = roundf(region.bed_at(at) / data.height_step) * data.height_step
			if x == size.x - 1 or y == size.y - 1:
				continue
			var cell := y * source.grid_cells.x + x
			var low := data.vertex_heights[index]
			if low < Region.SEA - 0.4:
				data.cell_surfaces[cell] = FoundationTerrainSurface.Type.SAND if sea and region.beach(at) > 0.5 else FoundationTerrainSurface.Type.WATERBED
			elif sea and low < Region.QUAY + 1.0 and region.beach(at) > 0.4 and region.beyond(at) > Region.FOOT - 3.0:
				data.cell_surfaces[cell] = FoundationTerrainSurface.Type.SAND
	if region.has_sea(tile):
		# The ground also ends a little behind the face of the quays, below their paving.
		for edge in _edges(region, tile):
			var a: Vector2 = (edge["a"] - area.terrain_origin) / source.cell_size
			var b: Vector2 = (edge["b"] - area.terrain_origin) / source.cell_size
			var back: Vector2 = -edge["out"]
			var along := (b - a).normalized()
			var bounds := Rect2(a, Vector2.ZERO).expand(b).expand(a + back * Region.BEHIND).expand(b + back * Region.BEHIND).grow(0.5)
			for y in range(maxi(ceili(bounds.position.y), 0), mini(floori(bounds.end.y), size.y - 1) + 1):
				for x in range(maxi(ceili(bounds.position.x), 0), mini(floori(bounds.end.x), size.x - 1) + 1):
					var from := Vector2(x, y) - a
					if from.dot(back) > -0.1 and from.dot(back) < Region.BEHIND and from.dot(along) > -0.6 and from.dot(along) < a.distance_to(b) + 0.6:
						data.vertex_heights[y * size.x + x] = 0.5
	return data


# --- Water

static func build_water(region: Region, tile: Vector2i, material: Material) -> MeshInstance3D:
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var add := func(corners: Array, tones: Array) -> void:
		for index: int in [0, 1, 2, 0, 2, 3]:
			points.append(Vector3(corners[index].x, Region.SEA, corners[index].y))
			colors.append(Color(tones[index], 0.0, 0.0))
	if region.has_sea(tile):
		var rect := Region.tile_rect(tile)
		var count := 16
		var step := Region.TILE / count
		var tones := PackedFloat32Array()
		for y in count + 1:
			for x in count + 1:
				tones.append(clampf((region.bed_at(rect.position + Vector2(x, y) * step) + 2.5) / 5.5, 0.0, 1.0) if region.beach(rect.position + Vector2(x, y) * step) > 0.02 else 0.3)
		for y in count:
			for x in count:
				var from := rect.position + Vector2(x, y) * step
				var at := y * (count + 1) + x
				add.call([from, from + Vector2(step, 0.0), from + Vector2(step, step), from + Vector2(0.0, step)], [tones[at], tones[at + 1], tones[at + count + 2], tones[at + count + 1]])
	elif region.has_river(tile):
		var from := region.river_start(tile)
		var wide := Region.RIVER + (0.6 if region.is_city(tile) else 2.6)
		for step in 4:
			var a := from + step * Region.STEP
			var b := a + Region.STEP
			for side: float in [-1.0, 1.0]:
				add.call([region.river_point(a), region.river_point(b), region.river_point(b, side * wide), region.river_point(a, side * wide)], [0.3, 0.3, 0.55, 0.55])
	return _sheet(points, colors, material)


## The open sea out to the horizon, below the water of the tiles nearby.
static func build_horizon(region: Region, material: Material) -> MeshInstance3D:
	var middle := Vector2.ONE * Region.TILE * 0.5
	var out := Vector2(region.sea)
	var side := out.orthogonal()
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var near := (region.radius + 0.5) * Region.TILE + Region.FOOT + 4.0
	var corners: Array[Vector2] = []
	for spot: Array in [[near, -1.0], [near, 1.0], [6000.0, 1.0], [6000.0, -1.0]]:
		corners.append(middle + out * spot[0] + side * spot[0] * spot[1] * 1.1)
	for index: int in [0, 1, 2, 0, 2, 3]:
		points.append(Vector3(corners[index].x, Region.SEA - 0.3, corners[index].y))
		colors.append(Color(0.0, 0.0, 0.0))
	return _sheet(points, colors, material)


static func _sheet(points: PackedVector3Array, colors: PackedColorArray, material: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var instance := MeshInstance3D.new()
	instance.name = "Water"
	instance.mesh = ArrayMesh.new()
	(instance.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


# --- Quays, bridges, piers

## One tile's share of everything that stands in or at the water. `paving` is a surface to draw on, `body`
## takes the collision of quays, decks and bridges. Returns pieces as {"asset", "transform", "scale",
## "size", "id"}; those with "solid" need collision of their own.
static func furnish(region: Region, tile: Vector2i, paving: RefCounted, body: StaticBody3D) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	if not has_water(region, tile) and not region.has_river(tile - region.sea):
		return pieces
	var rng := region.rng_for("city_water:%d:%d" % [tile.x, tile.y])
	var age: StringName = District.level().get("age", [&"old", &"mid", &"old", &"new"][posmod(hash([region.seed, "quay"]), 4)])
	var roads := Roads.carriageways(region.streets(tile))
	for edge in _edges(region, tile):
		_quay(pieces, edge, paving, body, age, roads)
		if edge["landing"]:
			_landing(pieces, (edge["a"] + edge["b"]) * 0.5, edge["out"], body, age)
	for bridge in region.bridges(tile):
		_bridge(pieces, region, tile, bridge, paving, body)
	for dock in docks(region):
		if Region.tile_at(dock["at"] + dock["out"] * (Region.FOOT + 1.0)) == tile:
			_dock(pieces, region, dock, body, rng)
	if region.has_river(tile):
		_river_life(pieces, region, tile, rng)
	if region.has_sea(tile):
		_shore_life(pieces, region, tile, rng, body)
	return pieces


## Lengths of quay wall in a tile, about 4 m each: {"a", "b", "out", "back"}, with the water on the side of
## "out" and "back" the depth of the paving behind.
static func _edges(region: Region, tile: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rect := Region.tile_rect(tile)
	var end := (region.radius_at_river() + 0.5) * Region.TILE + Region.FOOT
	var row := tile if region.river_start(tile) != INF else Vector2i.MAX
	if row != Vector2i.MAX and region.river_start(tile) < end:
		var from := maxf(region.river_start(tile), -end)
		var to := minf(region.river_start(tile) + Region.TILE, end)
		var count := roundi((to - from) / BLOCK)
		for index in count:
			var s := lerpf(from, to, float(index) / count)
			var e := lerpf(from, to, float(index + 1) / count)
			for side: float in [-1.0, 1.0]:
				var a := region.river_point(s, side * Region.RIVER)
				var b := region.river_point(e, side * Region.RIVER)
				var away := (b - a).orthogonal().normalized()
				# Halfway along every other block, by turns on either bank.
				out.append({"a": a, "b": b, "landing": posmod(floori((s + Region.STEP * side * 0.5) / BLOCK), roundi(Region.STEP * 2.0 / BLOCK)) == 0, "out": away if away.dot(Vector2(region.river)) * side < 0.0 else -away,
					"a_back": region.river_point(s, side * (Region.RIVER + PAVED)), "b_back": region.river_point(e, side * (Region.RIVER + PAVED))})
	if region.has_sea(tile):
		var piers := docks(region)
		var along := 0
		for edge in region.shoreline():
			along += 1
			var middle: Vector2 = (edge[0] + edge[1]) * 0.5
			if not rect.has_point(middle) or region.beach(middle) > 0.02 or region._sea_share(middle) < 0.98 or absf(region.river_side(middle)) < Region.RIVER:
				continue
			var free := piers.all(func(pier: Dictionary) -> bool: return middle.distance_to(pier["at"] + pier["out"] * Region.FOOT) > pier["wide"] + 8.0)
			out.append({"a": edge[0], "b": edge[1], "landing": along % 16 == 0 and free, "out": edge[2], "a_back": edge[0] - edge[2] * PAVED_SHORE, "b_back": edge[1] - edge[2] * PAVED_SHORE})
	return out


static func _quay(pieces: Array[Dictionary], edge: Dictionary, paving: RefCounted, body: StaticBody3D, age: StringName, roads: Array[PackedVector2Array]) -> void:
	var a: Vector2 = edge["a"]
	var b: Vector2 = edge["b"]
	var out: Vector2 = edge["out"]
	var length := a.distance_to(b)
	var middle := (a + b) * 0.5
	_add(pieces, &"quay_wall", 0, middle, Region.QUAY, out, Vector3(length / BLOCK, 1.0, 1.0), age)
	var corners: Array[Vector2] = [a, b, edge["b_back"], edge["a_back"]]
	var top := Region.QUAY + 0.03
	for part in Roads.without([PackedVector2Array(corners)], roads):
		var p := Array(part).map(func(point: Vector2) -> Vector3: return Vector3(point.x, Region.QUAY + 0.03, point.y))
		var order := Geometry2D.triangulate_polygon(part)
		for index in range(0, order.size(), 3):
			paving.triangle(p[order[index]], p[order[index + 1]], p[order[index + 2]], Vector3.UP, Color.WHITE)
	if roads.any(func(road: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon((a + b + corners[2] + corners[3]) * 0.25, road)):
		top = Region.QUAY + (Roads.TOP - Roads.STEP if District.level().get("kerbs", true) else Roads.TOP)
	var deep := absf(out.dot(edge["a_back"] - a))
	_block(body, middle - out * deep * 0.5, out, Vector3(length + 0.1, 5.0, deep), top)


## A platform level with the quay, from which steps go down along the wall into the water, and a boat beside it.
static func _landing(pieces: Array[Dictionary], at: Vector2, out: Vector2, body: StaticBody3D, age: StringName) -> void:
	var pick := hash(Vector2i(at))
	_add(pieces, &"river_landing", pick, at, Region.QUAY, out, Vector3.ONE, age)
	var along := Vector2(out.y, -out.x)
	_block(body, at + out, out, Vector3(3.0, 3.0, 2.0), Region.QUAY)
	var slope := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for deep: float in [0.0, 1.9]:
		for corner: Vector2 in [Vector2(1.5, 0.0), Vector2(3.3, -1.9), Vector2(1.5, -3.0), Vector2(3.3, -3.0)]:
			var spot := at + along * corner.x + out * deep
			points.append(Vector3(spot.x, Region.QUAY + corner.y, spot.y))
	slope.points = points
	var node := CollisionShape3D.new()
	node.shape = slope
	body.add_child(node)
	_add(pieces, &"boat", pick, at - along * 4.2 + out * 1.9, Region.SEA - 0.35, along, Vector3.ONE, &"", true)


## A deck under the street, a parapet on each side and two piers. An avenue between two tiles is built by
## both, each its own half.
static func _bridge(pieces: Array[Dictionary], region: Region, tile: Vector2i, bridge: Dictionary, paving: RefCounted, body: StaticBody3D) -> void:
	var across: Vector2 = bridge["across"]
	var along: Vector2 = bridge["along"]
	var at: Vector2 = bridge["at"]
	var here := Region.tile_rect(tile)
	var pick := hash([region.seed, roundi(region._along_river(at).x)])
	var reach := Region.RIVER + 2.5
	var width := region.width(bridge["kind"])
	var wide := width.x + width.y + 0.3
	var low := Region.QUAY + (Roads.TOP - Roads.STEP if District.level().get("kerbs", true) else Roads.TOP)
	for side: float in [-1.0, 1.0]:
		var out := along * side
		if not here.has_point(at + out * 2.0):
			continue
		var deck := at + out * wide * 0.5
		paving.box(Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(deck.x, low - 0.45, deck.y)), Vector3(reach * 2.0, 0.8, wide), STONE)
		_block(body, deck, out, Vector3(reach * 2.0, 0.8, wide), low)
		_block(body, at + out * (width.x + wide) * 0.5, out, Vector3(reach * 2.0, 0.8, wide - width.x), Region.QUAY + Roads.TOP)
		var edge := region.river_point(region._along_river(at).x + side * wide)
		for index in 3:
			_add(pieces, &"bridge_side", pick, edge + across * (index - 1) * 8.0, Region.QUAY, out, Vector3.ONE)
		_block(body, edge - out * 0.2, out, Vector3(24.0, 1.1, 0.4), Region.QUAY + 1.1)
	for side: float in [-1.0, 1.0]:
		_add(pieces, &"bridge_pier", pick, at + across * side * 4.0, Region.QUAY, along, Vector3.ONE)


## Piers of the whole shore: {"at", "out", "length", "wide", "beach", "light"}, "at" on the last street.
static func docks(region: Region) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for line in region.shore():
		var away: Vector2 = line[2]
		var inside := Region.tile_at((line[0] + line[1]) * 0.5 - away * 20.0)
		var harbour := region.zone(inside) == Region.INDUSTRIAL
		for share: float in [0.2, 0.5, 0.8] if harbour else [0.5]:
			var at: Vector2 = (line[0] as Vector2).lerp(line[1], share)
			var beach := region.beach(at) > 0.5
			var length := 60.0 if beach or harbour else 40.0
			var tip := at + away * (Region.FOOT + length)
			if absf(region.river_side(at)) < 34.0 or region._sea_share(tip) < 0.99 or region._sea_share(at) < 0.99 or not Geometry2D.is_point_in_polygon(tip + away * BLOCK * 2.0, region.limit()):
				continue
			if out.any(func(other: Dictionary) -> bool:
				var near := Geometry2D.get_closest_points_between_segments(at, tip, other["at"], other["at"] + other["out"] * (Region.FOOT + other["length"]))
				return near[0].distance_to(near[1]) < 26.0):
				continue
			out.append({"at": at, "out": away, "length": length, "wide": 2 if harbour else 1, "beach": beach, "light": false})
	# A lighthouse on the pier nearest the mouth of the river.
	var best := -1
	for index in out.size():
		if best < 0 or absf(region.river_side(out[index]["at"])) < absf(region.river_side(out[best]["at"])):
			best = index
	if best >= 0:
		out[best]["light"] = true
	return out


static func _dock(pieces: Array[Dictionary], region: Region, dock: Dictionary, body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var at: Vector2 = dock["at"]
	var out: Vector2 = dock["out"]
	var side := out.orthogonal()
	var length: float = dock["length"]
	var wide: int = dock["wide"]
	var pick := hash(region.seed)
	var age: StringName = &"new" if wide == 2 and Kit.period == Kit.MODERN else &"old"
	for row in int(length / BLOCK):
		for lane in wide:
			_add(pieces, &"dock_deck", pick, at + out * (Region.FOOT + (row + 0.5) * BLOCK) + side * (lane - (wide - 1) * 0.5) * BLOCK, Region.QUAY, out, Vector3.ONE, age)
	_block(body, at + out * (Region.FOOT + length * 0.5), out, Vector3(wide * BLOCK, 0.6, length), Region.QUAY)
	var tip := at + out * (Region.FOOT + length)
	if dock["light"]:
		for corner: Vector2 in [Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2(-0.5, 1.5), Vector2(0.5, 1.5)]:
			_add(pieces, &"dock_deck", pick, tip + side * corner.x * BLOCK + out * corner.y * BLOCK, Region.QUAY, out, Vector3.ONE, age)
		_block(body, tip + out * BLOCK, out, Vector3(BLOCK * 2.0, 0.6, BLOCK * 2.0), Region.QUAY)
		_add(pieces, &"lighthouse", pick, tip + out * (BLOCK + 1.5), Region.QUAY, -out, Vector3.ONE, &"", true)
	var half := wide * BLOCK * 0.5
	for sign: float in [-1.0, 1.0]:
		for post in range(1, int(length / 12.0) + 1):
			_add(pieces, &"mooring_post", pick, at + out * (Region.FOOT + post * 12.0 - 2.0) + side * sign * (half - 0.4), Region.QUAY, side * sign, Vector3.ONE, &"", true)
		# One large ship where the water is deep enough, small boats further in.
		var ship := Kit.one_of(&"ship", rng.randi())
		var size: Vector3 = Kit.SIZES[ship] if Kit.SIZES.has(ship) else Vector3.ZERO
		if not dock["beach"] and size.z > 0.0 and (wide == 2 or sign > 0.0):
			_add(pieces, ship, 0, tip - out * (size.z * 0.5 + 1.0) + side * sign * (half + size.x * 0.5 + 0.7), Region.SEA, out, Vector3.ONE, &"", true)
		for step in 2:
			if rng.randf() < 0.75:
				var from := 26.0 if dock["beach"] else 8.0
				_add(pieces, &"boat", rng.randi(), at + out * (Region.FOOT + from + step * 9.0) + side * sign * (half + 1.7), Region.SEA - 0.35, out * (1.0 if rng.randf() < 0.5 else -1.0), Vector3.ONE, &"", true)
	if wide == 2:
		for step in 5:
			_add(pieces, [&"barrels", &"fishing_gear", &"pallets", &"container"][rng.randi_range(0, 3)], rng.randi(), at + out * (Region.FOOT + 6.0 + step * 8.0) - side * 1.9, Region.QUAY, side, Vector3.ONE, &"", true)


## Moored boats and plants along the river.
static func _river_life(pieces: Array[Dictionary], region: Region, tile: Vector2i, rng: RandomNumberGenerator) -> void:
	var from := region.river_start(tile)
	var wild := not region.is_city(tile)
	var crossings := region.bridges(tile).map(func(bridge: Dictionary) -> float: return region._along_river(bridge["at"]).x)
	var at := from + 8.0
	while at < from + Region.TILE - 6.0:
		if not crossings.any(func(other: float) -> bool: return absf(other - at) < 14.0):
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			var flow := (region.river_point(at + 1.0) - region.river_point(at)).normalized()
			if wild or region.zone(tile) == Region.RESIDENTIAL and rng.randf() < 0.6:
				for step in rng.randi_range(1, 3):
					_add(pieces, &"river_plants", rng.randi(), region.river_point(at + step * 2.4, side * rng.randf_range(9.6, 10.4)), Region.SEA, flow, Vector3.ONE)
			elif rng.randf() < 0.55:
				_add(pieces, &"boat", rng.randi(), region.river_point(at, side * 10.1), Region.SEA - 0.35, flow, Vector3.ONE, &"", true)
		at += rng.randf_range(10.0, 22.0)


## A low railed jetty from the sand into the water, with boats at its end.
static func _jetty(pieces: Array[Dictionary], region: Region, at: Vector2, out: Vector2, body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var asset := Kit.one_of(&"pier", region.seed)
	if asset.is_empty():
		return
	var size: Vector3 = Kit.SIZES[asset]
	# It starts where the sand is as high as its deck.
	var from := Region.FOOT
	while region.height_at(at + out * from) > Region.SEA + 0.6:
		from += 0.5
	for part in 4:
		_add(pieces, asset, 0, at + out * (from + (part + 0.5) * size.z), Region.SEA + 0.6 - DECK, out, Vector3.ONE)
	_block(body, at + out * (from + size.z * 2.0), out, Vector3(size.x, DECK, size.z * 4.0), Region.SEA + 0.6)
	for side: float in [-1.0, 1.0]:
		if rng.randf() < 0.7:
			_add(pieces, &"boat", rng.randi(), at + out * (from + size.z * 3.2) + out.orthogonal() * side * (size.x * 0.5 + 1.3), Region.SEA - 0.35, out, Vector3.ONE, &"", true)


## What stands on the quay by the sea and lies on the beach.
static func _shore_life(pieces: Array[Dictionary], region: Region, tile: Vector2i, rng: RandomNumberGenerator, body: StaticBody3D) -> void:
	var rect := Region.tile_rect(tile)
	var piers := docks(region)
	for line in region.shore():
		var along: Vector2 = (line[1] - line[0]).normalized()
		var out: Vector2 = line[2]
		var harbour := region.zone(Region.tile_at((line[0] + line[1]) * 0.5 - out * 20.0)) == Region.INDUSTRIAL
		var t := 6.0
		while t < Region.TILE - 6.0:
			var at: Vector2 = line[0] + along * t
			var sand := region.beach(at)
			t += 8.0
			if not rect.has_point(at + out * 2.0) or region._sea_share(at) < 0.98 or absf(region.river_side(at)) < 20.0 or piers.any(func(dock: Dictionary) -> bool: return (dock["at"] as Vector2).distance_to(at) < 7.0):
				continue
			if sand > 0.98:
				if int(t / 8.0) % 16 == 8:
					_jetty(pieces, region, at, out, body, rng)
					continue
				if int(t / 8.0) % 3 == 0:
					_add(pieces, &"tree_palm", rng.randi(), at + out * rng.randf_range(6.5, 10.0), region.height_at(at + out * 8.0) - 0.2, out, Vector3.ONE, &"", true)
				var spot := at + out * rng.randf_range(12.0, 24.0) + along * rng.randf_range(-2.0, 2.0)
				_add(pieces, &"beach_set", rng.randi(), spot, region.height_at(spot) - 0.08, out, Vector3.ONE, &"", true)
				if rng.randf() < 0.2:
					spot = at + out * 29.0 + along * 4.0
					_add(pieces, &"boat", rng.randi(), spot, region.height_at(spot) - 0.05, out, Vector3.ONE, &"", true)
			elif sand < 0.02:
				if int(t / 8.0) % 2 == 0:
					_add(pieces, &"mooring_post", hash(region.seed), at + out * (Region.FOOT - 0.7), Region.QUAY, out, Vector3.ONE, &"", true)
				elif harbour:
					_add(pieces, [&"barrels", &"fishing_gear", &"pallets", &"crane"][rng.randi_range(0, 3)], rng.randi(), at + out * 6.6, Region.QUAY, out, Vector3.ONE, &"", true)
				else:
					_add(pieces, &"park_bench", rng.randi(), at + out * 6.4, Region.QUAY, out, Vector3.ONE, &"", true)


static func _add(pieces: Array[Dictionary], name: StringName, pick: int, at: Vector2, height: float, facing: Vector2, scale: Vector3, age: StringName = &"", solid := false) -> void:
	var asset := name if Kit.SIZES.has(name) else Kit.one_of(name, pick, age)
	if asset.is_empty():
		return
	pieces.append({"asset": asset, "transform": Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(at.x, height, at.y)),
		"scale": scale, "size": Kit.SIZES[asset] * scale, "id": StringName("water_%d_%s" % [pieces.size(), asset]), "solid": solid})


## A solid block with its top at a height; `facing` is the way its depth runs.
static func _block(body: StaticBody3D, at: Vector2, facing: Vector2, size: Vector3, top: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(at.x, top - size.y * 0.5, at.y))
	body.add_child(node)
