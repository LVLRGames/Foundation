extends RefCounted

## Turns an area result and its CityPlan into disposable nodes: terrain, streets, textured
## buildings with real doorways, stairs, elevators, walls, furniture and collision. Holds no authority of its own.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const AreaBuilder = preload("res://addons/foundation/world_to_chair/area_scene_builder.gd")
const Planner = preload("res://addons/foundation/city/city_planner.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Elevator = preload("res://addons/foundation/city/city_elevator.gd")
const SurfaceDrape = preload("res://addons/foundation/runtime/surface_drape.gd")
const MASONRY := "res://addons/foundation/city/kit/masonry.png"
const WOOD := "res://addons/foundation/city/kit/wood.png"
const FLOOR := "res://addons/foundation/city/kit/floor.png"

const WALL := Planner.WALL
const PARTITION := Planner.PARTITION
const CEILING_DROP := 0.2
const TEXTURE_METERS := 4.0
const TRIM := Color(0.25, 0.37, 0.38)
const ROOF := Color(0.36, 0.38, 0.41)
const PLASTER := Color(0.93, 0.9, 0.82)
const SIDEWALK := Color(0.56, 0.56, 0.54)
const KERB_OVERLAP := 0.12
## Rooms have no baked lighting, so indoor art keeps this much of its own colour in the shade.
const INDOOR_GLOW := 0.45
const PAINT := Color(0.93, 0.9, 0.76)
const TILE := Color(0.78, 0.85, 0.85)
const STEP := Color(0.62, 0.52, 0.42)
const STEEL := Color(0.68, 0.71, 0.74)
const TILED: Array[StringName] = [&"bathroom", &"ensuite", &"wc", &"laundry", &"kitchen", &"exam", &"lab", &"stairs"]
const STEPS := 10
const GUARD := 0.1
const RAIL_HEIGHT := 1.0
## Furniture cannot be seen from outside, so it is only drawn from this close to its building.
const INDOOR_RANGE := 35.0


## Triangle buffers for one material.
class Surface:
	extends RefCounted
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()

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
				uvs.append(Vector2(point.x, point.z) / TEXTURE_METERS)
			else:
				uvs.append(Vector2(point.dot(Vector3(-normal.z, 0.0, normal.x).normalized()), -point.y) / TEXTURE_METERS)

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

	func add_to(mesh: ArrayMesh, material: Material) -> void:
		if vertices.is_empty():
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)


## Shared state of one build call.
class Context:
	extends RefCounted
	var result: Gen.AreaResult
	var kit := Kit.new()
	var facades: Dictionary = {}
	var instances: Dictionary = {}
	var masonry := _surface_material(MASONRY)
	var wood := _surface_material(WOOD)
	var paint := _surface_material("")
	var indoor := _surface_material("")
	var indoor_floor := _surface_material(FLOOR)
	var door := StandardMaterial3D.new()

	func _init() -> void:
		door.albedo_color = STEEL.darkened(0.2)
		door.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		indoor.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		indoor_floor.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	## Pieces with the same `holder` are drawn together; a building's furniture has its own.
	func place(asset: StringName, transform: Transform3D, holder := "City") -> void:
		if not instances.has(holder):
			instances[holder] = {}
		if not instances[holder].has(asset):
			instances[holder][asset] = []
		instances[holder][asset].append(transform)

	static func _surface_material(texture_path: String) -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.95
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		if not texture_path.is_empty() and ResourceLoader.exists(texture_path):
			material.albedo_texture = load(texture_path)
		return material


static func build(result: Gen.AreaResult, plan: Planner.CityPlan) -> Node3D:
	var root := Node3D.new()
	root.name = "City"
	var context := Context.new()
	context.result = result
	for facade in result.world.get_facades():
		if not context.facades.has(facade.parent_id):
			context.facades[facade.parent_id] = []
		context.facades[facade.parent_id].append(facade)
	AreaBuilder._build_terrain(_graded(result, plan), root, result.rect)
	AreaBuilder._build_roads(result, root, result.rect)
	_build_street_details(result, root)
	var buildings := Node3D.new()
	buildings.name = "Buildings"
	root.add_child(buildings)
	for item in plan.buildings:
		_build_building(context, buildings, item)
	_build_street_props(context, root, plan.street)
	_build_instances(context, root)
	_build_boundary(result, root)
	return root


## Floor heights come from footprint corners, so a hill can bulge up through a floor between them.
## Lower a display-only copy of the terrain under open buildings; the area data stays as generated.
static func _graded(result: Gen.AreaResult, plan: Planner.CityPlan) -> Gen.AreaResult:
	var source := result.terrain
	var terrain := FoundationTerrainData.new(source.seed, source.grid_cells, source.cell_size, source.height_step, source.chunk_cells, source.generator_version, source.content_pack_version)
	terrain.vertex_heights = source.vertex_heights.duplicate()
	terrain.cell_surfaces = source.cell_surfaces.duplicate()
	terrain.cell_diagonals = source.cell_diagonals.duplicate()
	for item in plan.enterable():
		var limit := floorf((item.floor.elevation - 0.05) / source.height_step) * source.height_step
		# One and a half cells of margin keeps triangles that straddle the wall below the floor too.
		var margin := source.cell_size * 1.5
		var pad := Geometry2D.offset_polygon(item.building.footprint, margin, Geometry2D.JOIN_MITER)[0]
		var bounds := FoundationBlockRecord._bounds_for_boundary(pad)
		var first := Vector2i(((bounds.position - result.terrain_origin) / source.cell_size).floor()).clamp(Vector2i.ZERO, source.grid_cells)
		var last := Vector2i(((bounds.end - result.terrain_origin) / source.cell_size).ceil()).clamp(Vector2i.ZERO, source.grid_cells)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var vertex := Vector2i(x, y)
				if source.get_vertex_height(vertex) > limit and Geometry2D.is_point_in_polygon(result.terrain_origin + Vector2(vertex) * source.cell_size, pad):
					terrain.set_vertex_height(vertex, limit, FoundationTerrainData.ModificationSource.NATURAL, false)
	var graded := Gen.AreaResult.new()
	graded.world = result.world
	graded.rect = result.rect
	graded.terrain_origin = result.terrain_origin
	graded.terrain = terrain
	return graded


# --- Streets: sidewalks on the reserved verge and a dashed centre line, both draped on terrain.

static func _build_street_details(result: Gen.AreaResult, root: Node3D) -> void:
	var walk := PackedVector3Array()
	var dashes := PackedVector3Array()
	var pavement := Gen.road_polygons(result)
	# Tuck the sidewalk slightly over the asphalt so no grass shows through at the kerb.
	var asphalt := Gen.road_polygons(result, Gen.ROAD_HALF_WIDTH - KERB_OVERLAP)
	for edge in result.world.get_road_edges():
		for index in range(edge.route_points.size() - 1):
			var a := Vector2(edge.route_points[index].x, edge.route_points[index].z)
			var b := Vector2(edge.route_points[index + 1].x, edge.route_points[index + 1].z)
			var length := a.distance_to(b)
			var along := (b - a).normalized()
			var side := along.orthogonal()
			var own := PackedVector2Array([a - side, a + side, b + side, b - side])
			var distance := 0.0
			while distance < length:
				var step := minf(4.0, length - distance)
				var p := a + along * distance
				var q := p + along * step
				for sign: float in [-1.0, 1.0]:
					var near := side * sign * (Gen.ROAD_HALF_WIDTH - KERB_OVERLAP)
					var far := side * sign * (Gen.ROAD_HALF_WIDTH + Gen.ROAD_VERGE)
					for piece in _outside(PackedVector2Array([p + near, q + near, q + far, p + far]), asphalt):
						SurfaceDrape.append(walk, result.sampler, result.terrain_origin, piece, 0.09)
				var dash := PackedVector2Array([p - side * 0.07, p + along * step * 0.5 - side * 0.07, p + along * step * 0.5 + side * 0.07, p + side * 0.07])
				if not _crosses_other_road(dash, own, pavement):
					SurfaceDrape.append(dashes, result.sampler, result.terrain_origin, dash, 0.1)
				distance += step
	var surface := Surface.new()
	for entry: Array in [[walk, SIDEWALK], [dashes, PAINT]]:
		var points: PackedVector3Array = entry[0]
		for index in range(0, points.size(), 3):
			surface.triangle(points[index], points[index + 1], points[index + 2], Vector3.UP, entry[1])
	var mesh := ArrayMesh.new()
	surface.add_to(mesh, Context._surface_material(""))
	var instance := MeshInstance3D.new()
	instance.name = "StreetDetails"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)


static func _outside(polygon: PackedVector2Array, blockers: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = [polygon]
	for blocker in blockers:
		var remaining: Array[PackedVector2Array] = []
		for piece in pieces:
			remaining.append_array(Geometry2D.clip_polygons(piece, blocker))
		pieces = remaining
	return pieces


static func _crosses_other_road(dash: PackedVector2Array, own: PackedVector2Array, pavement: Array[PackedVector2Array]) -> bool:
	for road in pavement:
		var direction := (road[1] - road[0]).normalized()
		if absf(direction.cross((own[2] - own[1]).normalized())) > 0.01 and not Geometry2D.intersect_polygons(dash, road).is_empty():
			return true
	return false


# --- Buildings

static func _build_building(context: Context, parent: Node3D, item: Planner.BuildingPlan) -> void:
	var building := item.building
	var footprint := building.footprint
	var base := item.floor.elevation if item.floor != null else building.base_elevation
	var roof := base + building.height
	var ground := AreaBuilder._ground_min(context.result, footprint) - AreaBuilder.PLINTH_DEPTH
	var hue := float(absi(hash(String(building.stable_id))) % 360) / 360.0
	var tint := Color.from_hsv(hue, 0.16, 1.0)
	var masonry := Surface.new()
	var wood := Surface.new()
	var paint := Surface.new()
	var indoor := Surface.new()
	var indoor_floor := Surface.new()

	var node := Node3D.new()
	node.name = "Building_%s" % building.stable_id
	node.set_meta("foundation_id", String(building.stable_id))
	node.set_meta("enterable", item.enterable)
	parent.add_child(node)
	var body := StaticBody3D.new()
	body.name = "Collision"
	node.add_child(body)

	for index in range(footprint.size()):
		var a := footprint[index]
		var b := footprint[(index + 1) % footprint.size()]
		if a.distance_to(b) < 0.01:
			continue
		_build_wall(context, item, a, b, base, roof, ground, tint, masonry, wood, paint, indoor, body)
	var roof_points := Geometry2D.triangulate_polygon(footprint)
	for index in range(0, roof_points.size(), 3):
		var corners: Array[Vector2] = [footprint[roof_points[index]], footprint[roof_points[index + 1]], footprint[roof_points[index + 2]]]
		_flat(paint, corners, roof, Vector3.UP, ROOF)
		if item.enterable:
			_flat(indoor_floor, corners, base, Vector3.UP, Color.WHITE)
			_flat(indoor, corners, _inner_top(item), Vector3.DOWN, PLASTER)

	if item.enterable:
		_add_solid(body, footprint, ground, base)
		_add_solid(body, footprint, _inner_top(item), roof)
		_build_slabs(item, indoor, indoor_floor, body)
		_build_interior(context, item, indoor, body)
		if not item.stairs.is_empty():
			_build_stairs(item, indoor, body)
		if not item.lift.is_empty():
			_build_elevator(context, item, node)
		var ramp_size := AreaBuilder.ramp_size(item.ramp)
		var ramp_frame := AreaBuilder.ramp_transform(item.ramp)
		paint.box(ramp_frame, ramp_size, SIDEWALK)
		_add_box(body, ramp_frame, ramp_size)
	else:
		_add_solid(body, footprint, ground, roof)
	var mesh := ArrayMesh.new()
	masonry.add_to(mesh, context.masonry)
	wood.add_to(mesh, context.wood)
	paint.add_to(mesh, context.paint)
	indoor.add_to(mesh, context.indoor)
	indoor_floor.add_to(mesh, context.indoor_floor)
	var visual := MeshInstance3D.new()
	visual.name = "Shell"
	visual.mesh = mesh
	node.add_child(visual)


static func _build_wall(
	context: Context, item: Planner.BuildingPlan, a: Vector2, b: Vector2, base: float, roof: float, ground: float,
	tint: Color, masonry: Surface, wood: Surface, paint: Surface, indoor: Surface, body: StaticBody3D
) -> void:
	var building := item.building
	var length := a.distance_to(b)
	var along := (b - a) / length
	var inward := Planner._inward(building.footprint, a, b)
	var outward := Vector3(-inward.x, 0.0, -inward.y)
	var facade := _facade_for(context, building.stable_id, a, b)
	var openings: Array[Rect2] = []
	var door := Rect2()
	if item.enterable and Planner.wall_index(PackedVector2Array([a, b]), item.door_start, item.door_end) >= 0:
		var d0 := (item.door_start - a).dot(along)
		var d1 := (item.door_end - a).dot(along)
		door = Rect2(minf(d0, d1), 0.0, absf(d1 - d0), Planner.DOOR_HEIGHT)
		openings.append(door)
	if facade != null:
		# Facade distances run from facade.start, which may be either end of this edge.
		var reversed := facade.start.distance_squared_to(a) > facade.start.distance_squared_to(b)
		for rect: Rect2 in item.windows.get(facade.stable_id, Planner.window_rects(facade)):
			if reversed:
				rect.position.x = length - rect.end.x
			if rect.position.x < WALL or rect.end.x > length - WALL or rect.end.y > building.height or (door.has_area() and rect.intersects(door.grow(0.1))):
				continue
			openings.append(rect)
			var middle := a + along * rect.get_center().x + inward * 0.1
			context.place(&"inset_window", Transform3D(Basis(Vector3.UP, atan2(outward.x, outward.z)), Vector3(middle.x, base + rect.position.y, middle.y)))
		if not item.enterable:
			var entrance := facade.get_module(facade.entrance_module_id)
			if entrance != null:
				var center := (entrance.horizontal_start + entrance.horizontal_end) * 0.5
				var at := a + along * (length - center if reversed else center)
				wood.box(Transform3D(Basis(Vector3.UP, atan2(outward.x, outward.z)), Vector3(at.x, base + 1.15, at.y)), Vector3(1.3, 2.3, 0.12), Color.WHITE)
	var point := func(distance: float, height: float, depth: float) -> Vector3:
		var xz := a + along * distance + inward * depth
		return Vector3(xz.x, base + height, xz.y)
	var ceiling := building.floor_height - CEILING_DROP
	_wall_face(masonry, point, openings, length, roof - base, 0.0, outward, tint)
	for level in item.levels:
		var height := level.elevation - base
		var inside: Array[Rect2] = []
		for rect in openings:
			if rect.position.y >= height - 0.01 and rect.position.y < height + ceiling:
				inside.append(Rect2(rect.position - Vector2(0.0, height), rect.size))
		var level_point := func(distance: float, up: float, depth: float) -> Vector3: return point.call(distance, up + height, depth)
		_wall_face(indoor, level_point, inside, length, ceiling, WALL, -outward, _wall_tone(-outward, along))
		var skirting: Array[Rect2] = []
		if door.has_area() and level.index == 0:
			skirting.append(door)
		_wall_face(indoor, level_point, skirting, length, 0.12, WALL + 0.01, -outward, TRIM)
	for rect in openings:
		if not item.enterable or rect.position.y >= _inner_top(item) - base:
			continue
		var x0 := rect.position.x
		var x1 := rect.end.x
		var y0 := rect.position.y
		var y1 := rect.end.y
		var right := Vector3(along.x, 0.0, along.y)
		paint.quad(point.call(x0, y0, 0.0), point.call(x0, y1, 0.0), point.call(x0, y1, WALL), point.call(x0, y0, WALL), right, TRIM)
		paint.quad(point.call(x1, y0, 0.0), point.call(x1, y1, 0.0), point.call(x1, y1, WALL), point.call(x1, y0, WALL), -right, TRIM)
		paint.quad(point.call(x0, y1, 0.0), point.call(x1, y1, 0.0), point.call(x1, y1, WALL), point.call(x0, y1, WALL), Vector3.DOWN, TRIM)
		if y0 > 0.0:
			paint.quad(point.call(x0, y0, 0.0), point.call(x1, y0, 0.0), point.call(x1, y0, WALL), point.call(x0, y0, WALL), Vector3.UP, TRIM)
	# Plinth below the floor, a band at every storey line, and a cornice.
	paint.quad(point.call(0.0, ground - base, 0.0), point.call(length, ground - base, 0.0), point.call(length, 0.0, 0.0), point.call(0.0, 0.0, 0.0), outward, TRIM)
	var frame := Basis(Vector3.UP, -along.angle())
	for storey in range(1, building.floor_count):
		paint.box(Transform3D(frame, point.call(length * 0.5, float(storey) * building.floor_height, 0.0)), Vector3(length + 0.1, 0.14, 0.1), TRIM)
	paint.box(Transform3D(frame, point.call(length * 0.5, roof - base, 0.0)), Vector3(length + 0.3, 0.35, 0.3), TRIM)
	if item.enterable:
		var top := _inner_top(item) - base
		var spans: Array[Vector2] = [Vector2(0.0, length)]
		if door.has_area():
			spans = [Vector2(0.0, door.position.x), Vector2(door.end.x, length)]
			_add_box(body, Transform3D(frame, point.call(door.get_center().x, (door.end.y + top) * 0.5, WALL * 0.5)), Vector3(door.size.x, top - door.end.y, WALL))
		for span in spans:
			if span.y - span.x > 0.02:
				_add_box(body, Transform3D(frame, point.call((span.x + span.y) * 0.5, top * 0.5, WALL * 0.5)), Vector3(span.y - span.x, top, WALL))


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


static func _facade_for(context: Context, building_id: StringName, a: Vector2, b: Vector2) -> FoundationFacadeRecord:
	for facade: FoundationFacadeRecord in context.facades.get(building_id, []):
		if (facade.start.distance_to(a) < 0.05 and facade.end.distance_to(b) < 0.05) or (facade.start.distance_to(b) < 0.05 and facade.end.distance_to(a) < 0.05):
			return facade
	return null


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


static func _build_slabs(item: Planner.BuildingPlan, indoor: Surface, indoor_floor: Surface, body: StaticBody3D) -> void:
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
			_flat_polygon(indoor, piece, bottom, Vector3.DOWN, PLASTER)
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


static func _build_interior(context: Context, item: Planner.BuildingPlan, indoor: Surface, body: StaticBody3D) -> void:
	var ceiling := item.building.floor_height - CEILING_DROP
	for level in item.levels:
		for segment in level.partitions:
			_partition(indoor, body, segment, level.elevation, 0.0, ceiling)
		for segment in level.lintels:
			_partition(indoor, body, segment, level.elevation, Planner.DOOR_HEIGHT, ceiling)
		for room in level.rooms:
			if room.theme in TILED and not (room.theme == &"stairs" and level.index > 0):
				_flat_polygon(indoor, room.room.boundary, level.elevation + 0.01, Vector3.UP, TILE)
			for piece in room.furniture:
				context.place(piece["asset"], piece["transform"], String(item.building.stable_id))
				_add_piece(body, piece)


static func _add_piece(body: StaticBody3D, piece: Dictionary) -> void:
	var asset: StringName = piece["asset"]
	if asset in Kit.FLAT:
		return
	var size: Vector3 = piece["size"]
	var solid: Array = Kit.SOLID.get(asset, [Vector3.UP * size.y * 0.5, size])
	var shape := _add_box(body, (piece["transform"] as Transform3D).translated_local(solid[0]), solid[1])
	shape.set_meta("foundation_id", String(piece["id"]))
	shape.set_meta("asset", String(asset))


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
	var block := func(s0: float, s1: float, w0: float, w1: float, y0: float, y1: float, color: Color, solid: bool) -> void:
		var frame := Transform3D(basis, at.call((s0 + s1) * 0.5, (w0 + w1) * 0.5, (y0 + y1) * 0.5))
		var size := Vector3(w1 - w0, y1 - y0, s1 - s0)
		indoor.box(frame, size, color, 0.35)
		if solid:
			_add_box(body, frame, size)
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


static func _build_elevator(context: Context, item: Planner.BuildingPlan, parent: Node3D) -> void:
	var center: Vector2 = item.lift["center"]
	var out: Vector2 = item.lift["out"]
	var car := Surface.new()
	for part: Array in Elevator.car_parts(item.lift["half"]):
		car.box(Transform3D(Basis.IDENTITY, part[0]), part[1], STEEL, 0.25)
	var mesh := ArrayMesh.new()
	car.add_to(mesh, context.indoor)
	var heights: Array[float] = []
	for level in item.levels:
		heights.append(level.elevation - item.floor.elevation)
	var elevator := Elevator.new()
	elevator.name = "Elevator"
	elevator.transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(center.x, item.floor.elevation, center.y))
	elevator.add_to_group(&"foundation_elevators")
	elevator.setup(heights, item.lift["half"], mesh, context.door)
	parent.add_child(elevator)


static func _build_street_props(context: Context, root: Node3D, pieces: Array[Dictionary]) -> void:
	var body := StaticBody3D.new()
	body.name = "StreetProps"
	root.add_child(body)
	for piece in pieces:
		context.place(piece["asset"], piece["transform"])
		_add_piece(body, piece)


## Opposite walls share a tone and adjacent walls differ, which keeps room corners readable.
static func _wall_tone(normal: Vector3, along: Vector2) -> Color:
	var facing := absf(normal.x) if absf(along.x) < 0.999 and absf(along.y) < 0.999 else roundf(absf(normal.x))
	return PLASTER.darkened(0.05 + 0.16 * facing * facing)


static func _partition(indoor: Surface, body: StaticBody3D, segment: PackedVector2Array, base: float, bottom: float, top: float) -> void:
	var center := (segment[0] + segment[1]) * 0.5
	var frame := Transform3D(Basis(Vector3.UP, -(segment[1] - segment[0]).angle()), Vector3(center.x, base + (bottom + top) * 0.5, center.y))
	var size := Vector3(segment[0].distance_to(segment[1]), top - bottom, PARTITION)
	var along := segment[1] - segment[0]
	var normal := Vector3(-along.y, 0.0, along.x).normalized()
	indoor.box(frame, size, _wall_tone(normal, along.normalized()))
	if bottom == 0.0:
		indoor.box(frame.translated(Vector3.DOWN * (size.y * 0.5 - 0.06)), Vector3(size.x, 0.12, size.z + 0.02), TRIM)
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


## One MultiMesh per asset for windows and street furniture, and one per asset and building indoors.
static func _build_instances(context: Context, root: Node3D) -> void:
	var kit := Node3D.new()
	kit.name = "Kit"
	root.add_child(kit)
	var materials: Dictionary = {}
	for holder: String in context.instances:
		var outdoors := holder == "City"
		for asset: StringName in context.instances[holder]:
			var transforms: Array = context.instances[holder][asset]
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = context.kit.mesh(asset)
			multimesh.instance_count = transforms.size()
			for index in range(transforms.size()):
				multimesh.set_instance_transform(index, transforms[index])
			var instance := MultiMeshInstance3D.new()
			instance.name = "%s_%s" % [holder, asset]
			instance.multimesh = multimesh
			if not materials.has(asset):
				materials[asset] = _kit_material(multimesh.mesh, outdoors)
			instance.material_override = materials[asset]
			if not outdoors:
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				instance.visibility_range_end = INDOOR_RANGE
			kit.add_child(instance)


static func _kit_material(mesh: Mesh, outdoors: bool) -> Material:
	var material := mesh.surface_get_material(0) as StandardMaterial3D
	if material == null:
		return null
	material = material.duplicate()
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	if not outdoors:
		material.emission_enabled = true
		material.emission = Color.BLACK
		material.emission_texture = material.albedo_texture
		material.emission_energy_multiplier = INDOOR_GLOW
	return material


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
