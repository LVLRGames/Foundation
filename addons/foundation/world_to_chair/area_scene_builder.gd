extends RefCounted

## Builds readable placeholder nodes (meshes + collision) from one world-to-chair AreaResult,
## and exports an explicitly selected rect as a .tscn plus a separate world-state JSON.
## Interior detail (walls with a door gap, rooms, furniture, ramp) is built only for the
## selected/validated building. No class_name on purpose (see area_generator.gd).

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const WorldState = preload("res://addons/foundation/world_to_chair/world_state.gd")

const WALL_THICKNESS := 0.25
const PLINTH_DEPTH := 1.0
const OVERLAY_LIFT := 0.35
const OVERLAY_COLORS := {
	&"district": Color(1.0, 0.85, 0.2),
	&"block": Color(0.95, 0.95, 0.95),
	&"parcel": Color(0.35, 0.95, 0.45),
	&"room": Color(0.2, 0.9, 1.0),
	&"door": Color(1.0, 0.3, 0.3),
}


## export_rect with zero area means "everything in the result".
static func build(result: Gen.AreaResult, export_rect := Rect2()) -> Node3D:
	var limit := export_rect if export_rect.has_area() else result.rect
	var root := Node3D.new()
	root.name = "WorldToChairArea"
	root.set_meta("w2c_seed", int(result.inputs.get("seed", 0)))
	root.set_meta("w2c_generator_version", int(result.inputs.get("generator_version", Gen.GENERATOR_VERSION)))
	root.set_meta("w2c_rect", limit)
	_build_terrain(result, root, limit)
	_build_roads(result, root, limit)
	_build_buildings(result, root, limit)
	_build_overlay(result, root, limit)
	var selected := Gen.get_selected_building(result)
	if selected != null and limit.has_point(selected.centroid):
		_build_interior(result, root, selected)
	return root


static func spawn_point(result: Gen.AreaResult) -> Vector3:
	if result.ramp.is_empty():
		var center := result.rect.get_center()
		return Vector3(center.x, Gen.terrain_height(result, center) + 2.0, center.y)
	var top: Vector3 = result.ramp["top"]
	var bottom: Vector3 = result.ramp["bottom"]
	var outward := Vector3(bottom.x - top.x, 0.0, bottom.z - top.z).normalized()
	var spot := bottom + outward * 1.2
	return Vector3(spot.x, Gen.terrain_height(result, Vector2(spot.x, spot.z)) + 1.5, spot.z)


static func export_area(result: Gen.AreaResult, export_rect: Rect2, scene_path: String, state_path: String, edits: Array = []) -> Error:
	for path in [scene_path, state_path]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(String(path).get_base_dir()))
	var root := build(result, export_rect)
	_set_owner_recursive(root, root)
	var packed := PackedScene.new()
	var error := packed.pack(root)
	root.free()
	if error != OK:
		return error
	error = ResourceSaver.save(packed, scene_path)
	if error != OK:
		return error
	var state := WorldState.capture(result, edits)
	state["export_rect"] = {"x": export_rect.position.x, "y": export_rect.position.y, "w": export_rect.size.x, "h": export_rect.size.y}
	state["export_scene_path"] = scene_path
	return WorldState.save_json(state, state_path)


## Temporary non-colliding placement volume and outlines, outside of the export area.
static func build_pin_ghost(building: FoundationBuildingRecord, ramp: Dictionary, valid: bool) -> Node3D:
	var holder := Node3D.new()
	holder.name = "BuildingPinPreview"
	holder.set_meta("valid", valid)
	holder.set_meta("centroid", building.centroid)
	var color := Color(0.08, 0.95, 0.88) if valid else Color(1.0, 0.24, 0.20)
	var wire := ImmediateMesh.new()
	var line_material := StandardMaterial3D.new()
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.albedo_color = color
	line_material.no_depth_test = true
	wire.surface_begin(Mesh.PRIMITIVE_LINES, line_material)
	for i in range(building.footprint.size()):
		var a := building.footprint[i]
		var b := building.footprint[(i + 1) % building.footprint.size()]
		var low := building.base_elevation
		var high := low + building.height
		for point: Vector3 in [Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(a.x, high, a.y), Vector3(b.x, high, b.y), Vector3(a.x, low, a.y), Vector3(a.x, high, a.y)]:
			wire.surface_add_vertex(point)
	wire.surface_end()
	var outline := MeshInstance3D.new()
	outline.mesh = wire
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(outline)
	var shade := StandardMaterial3D.new()
	shade.albedo_color = Color(color, 0.34)
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var shell := MeshInstance3D.new()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	_append_prism(vertices, normals, building.footprint, building.base_elevation, building.base_elevation + building.height)
	shell.mesh = _triangle_mesh(vertices, normals, Color.WHITE)
	shell.material_override = shade
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(shell)
	if not ramp.is_empty():
		var mesh := BoxMesh.new()
		mesh.size = ramp_size(ramp)
		var ramp_ghost := MeshInstance3D.new()
		ramp_ghost.mesh = mesh
		ramp_ghost.material_override = shade
		ramp_ghost.transform = ramp_transform(ramp)
		ramp_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(ramp_ghost)
	return holder



## Presentation bounds for every outliner kind, independent of instancing or hidden geometry.
static func element_bounds(result: Gen.AreaResult, element: Dictionary) -> AABB:
	var id := StringName(element["id"])
	var kind := String(element["kind"])
	var rect := result.rect
	var minimum_y := INF
	var maximum_y := -INF
	if kind == "building":
		var building := result.world.get_record(id) as FoundationBuildingRecord
		if building == null:
			return AABB()
		rect = building.world_bounds
		minimum_y = building.base_elevation
		maximum_y = building.base_elevation + building.height
	elif kind == "floor" or kind == "room":
		var building := Gen.get_selected_building(result)
		var floor := Gen.get_selected_floor(result)
		if building == null or floor == null:
			return AABB()
		rect = building.world_bounds
		if kind == "room":
			var room := floor.get_room(id)
			if room == null:
				return AABB()
			rect = FoundationBlockRecord._bounds_for_boundary(room.boundary)
		minimum_y = floor.elevation
		maximum_y = minimum_y + floor.clear_height
	elif kind == "furniture":
		for chair in result.furniture:
			if chair.stable_id != id:
				continue
			var frame := Gen.furniture_world_transform(result, chair)
			rect = FoundationBlockRecord._bounds_for_boundary(Gen.box_corners_2d(frame, chair.size))
			minimum_y = frame.origin.y
			maximum_y = minimum_y + chair.size.y
			break
		if not is_finite(minimum_y):
			return AABB()
	else:
		if kind != "area":
			var record := result.world.get_record(id)
			if record == null:
				return AABB()
			rect = record.world_bounds.grow(Gen.ROAD_HALF_WIDTH) if kind == "road" else record.world_bounds
		for y in range(5):
			for x in range(5):
				var point := rect.position + rect.size * Vector2(float(x), float(y)) / 4.0
				var height := Gen.terrain_height(result, point)
				minimum_y = minf(minimum_y, height)
				maximum_y = maxf(maximum_y, height)
	return AABB(Vector3(rect.position.x, minimum_y, rect.position.y), Vector3(rect.size.x, maxf(maximum_y - minimum_y, 0.45), rect.size.y))



static func count_nodes(node: Node) -> int:
	var total := 1
	for child in node.get_children():
		total += count_nodes(child)
	return total


static func _set_owner_recursive(node: Node, owner: Node) -> void:
	for child in node.get_children():
		child.owner = owner
		_set_owner_recursive(child, owner)


# --- Terrain: one mesh + concave collision per chunk, using the shared Phase 0 mesher.

static func _build_terrain(result: Gen.AreaResult, root: Node3D, limit: Rect2) -> void:
	var terrain_root := Node3D.new()
	terrain_root.name = "Terrain"
	root.add_child(terrain_root)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	material.albedo_texture = _debug_terrain_detail()
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	material.uv1_scale = Vector3.ONE * result.terrain.cell_size
	var chunk_size := result.world.coordinate_system.get_chunk_world_size()
	var origin_chunk := result.world.coordinate_system.world_to_chunk(Vector3(result.terrain_origin.x, 0.0, result.terrain_origin.y))
	for chunk in Gen.terrain_chunks(result.terrain):
		var chunk_origin := result.terrain_origin + Vector2(chunk) * chunk_size
		if not Rect2(chunk_origin, chunk_size).intersects(limit):
			continue
		var world_chunk := chunk + origin_chunk
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = "Chunk_%d_%d" % [world_chunk.x, world_chunk.y]
		mesh_instance.mesh = FoundationTerrainMesher.build_mesh(result.terrain, chunk, false)
		mesh_instance.material_override = material
		mesh_instance.position = Vector3(chunk_origin.x, 0.0, chunk_origin.y)
		mesh_instance.set_meta("w2c_chunk", world_chunk)
		terrain_root.add_child(mesh_instance)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
		shape.backface_collision = true
		var body := _add_static_body(mesh_instance, "Collision", Transform3D.IDENTITY, shape)
		body.set_meta("w2c_pick_surface", "terrain")


# --- Roads: exact overlay. Clip the pavement to each LOD-0 terrain triangle so no road
# --- triangle can bridge a ridge between samples. Walking still uses the terrain collider.

const ROAD_LIFT := 0.06


static func _build_roads(result: Gen.AreaResult, root: Node3D, limit: Rect2) -> void:
	var vertices := PackedVector3Array()
	var data := result.terrain
	var cell_size := data.cell_size
	var origin := result.terrain_origin
	var spans: Array[Dictionary] = []
	var export_polygon := PackedVector2Array([limit.position, Vector2(limit.end.x, limit.position.y), limit.end, Vector2(limit.position.x, limit.end.y)])
	for strip in Gen.road_strips(result):
		var road: PackedVector2Array = strip["polygon"]
		var pick_start := vertices.size()
		for clipped in Geometry2D.intersect_polygons(road, export_polygon):
			var bounds := FoundationBlockRecord._bounds_for_boundary(clipped)
			var first := Vector2i(((bounds.position - origin) / cell_size).floor()).clamp(Vector2i.ZERO, data.grid_cells - Vector2i.ONE)
			var last := Vector2i(((bounds.end - origin) / cell_size).floor()).clamp(first, data.grid_cells - Vector2i.ONE)
			var along := (road[1] - road[0]).normalized()
			var side := Vector2(-along.y, along.x)
			for y in range(first.y, last.y + 1):
				# Only scan cells in this row near the strip. The wide road AABB would
				# otherwise visit most cells on the denser grid for every diagonal.
				var row_first := first.x
				var row_last := last.x
				var center_z := origin.y + (float(y) + 0.5) * cell_size
				var across := side.y * (center_z - road[0].y)
				if absf(side.x) > 0.0001:
					var x0 := (road[0].x + (-cell_size - across) / side.x - origin.x) / cell_size - 0.5
					var x1 := (road[0].x + (2.0 * Gen.ROAD_HALF_WIDTH + cell_size - across) / side.x - origin.x) / cell_size - 0.5
					row_first = maxi(row_first, floori(minf(x0, x1)))
					row_last = mini(row_last, ceili(maxf(x0, x1)))
				elif across < -cell_size or across > 2.0 * Gen.ROAD_HALF_WIDTH + cell_size:
					continue
				for x in range(row_first, row_last + 1):
					var a := origin + Vector2(x, y) * cell_size
					var b := a + Vector2(cell_size, 0.0)
					var c := a + Vector2(cell_size, cell_size)
					var d := a + Vector2(0.0, cell_size)
					# A separating-axis quick reject avoids asking polygon clipping about distant cells.
					var center := (a + c) * 0.5
					if absf(side.dot(center - road[0]) - Gen.ROAD_HALF_WIDTH) > Gen.ROAD_HALF_WIDTH + cell_size:
						continue
					if data.get_cell_diagonal(Vector2i(x, y)) == FoundationTerrainData.TriangleDiagonal.NORTHWEST_SOUTHEAST:
						_add_draped_triangles(result, clipped, PackedVector2Array([a, b, c]), vertices)
						_add_draped_triangles(result, clipped, PackedVector2Array([a, c, d]), vertices)
					else:
						_add_draped_triangles(result, clipped, PackedVector2Array([a, b, d]), vertices)
						_add_draped_triangles(result, clipped, PackedVector2Array([b, c, d]), vertices)
		if vertices.size() > pick_start:
			spans.append({"id": strip["id"], "polygon": road, "first": pick_start, "count": vertices.size() - pick_start})
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Roads"
	mesh_instance.set_meta("w2c_pick_spans", spans)
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.mesh = _triangle_mesh(vertices, PackedVector3Array(), Color(0.18, 0.18, 0.2))
	mesh_instance.material_override = _material(Color.WHITE)
	root.add_child(mesh_instance)


static func _add_draped_triangles(result: Gen.AreaResult, road: PackedVector2Array, triangle: PackedVector2Array, output: PackedVector3Array) -> void:
	for clipped in Geometry2D.intersect_polygons(road, triangle):
		if clipped.size() < 3:
			continue
		var anchor := clipped[0]
		for i in range(1, clipped.size() - 1):
			for point: Vector2 in [anchor, clipped[i], clipped[i + 1]]:
				output.append(Vector3(point.x, Gen.terrain_height(result, point) + ROAD_LIFT, point.y))


static func _debug_terrain_detail() -> ImageTexture:
	# One neutral pixel texture shared by every chunk; vertex colors still identify biomes.
	var image := Image.create_empty(32, 32, false, Image.FORMAT_RGB8)
	for y in range(32):
		for x in range(32):
			var noise := float((x * 43 + y * 71 + x * y * 13) % 19) / 18.0
			var broad := float((floori(float(x) / 4.0) * 17 + floori(float(y) / 4.0) * 23) % 11) / 10.0
			var value := 0.80 + noise * 0.12 + broad * 0.08
			image.set_pixel(x, y, Color(value, value, value))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)



# --- Buildings: extruded footprints (plinth to roof) with one batched concave collider.

static func _build_buildings(result: Gen.AreaResult, root: Node3D, limit: Rect2) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var face_ids := PackedStringArray()
	for building in result.world.get_buildings():
		if building.stable_id == result.selected_building_id or not limit.has_point(building.centroid):
			continue
		var start := vertices.size()
		_append_prism(vertices, normals, building.footprint, _ground_min(result, building.footprint) - PLINTH_DEPTH, building.base_elevation + building.height)
		for _face in range(start, vertices.size(), 3):
			face_ids.append(String(building.stable_id))
		var color := Color.from_hsv(float(absi(hash(String(building.stable_id))) % 360) / 360.0, 0.22, 0.86)
		for _index in range(vertices.size() - start):
			colors.append(color)
	var holder := Node3D.new()
	holder.name = "Buildings"
	root.add_child(holder)
	if vertices.is_empty():
		return
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Massing"
	mesh_instance.mesh = _triangle_mesh(vertices, normals, Color.WHITE, colors)
	mesh_instance.material_override = _material(Color.WHITE)
	holder.add_child(mesh_instance)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(vertices)
	shape.backface_collision = true
	var body := _add_static_body(holder, "Collision", Transform3D.IDENTITY, shape)
	body.set_meta("w2c_pick_face_ids", face_ids)


# --- Overlay lines from the exact data, via the existing debug geometry builder.

static func _build_overlay(result: Gen.AreaResult, root: Node3D, limit: Rect2) -> void:
	var builder := FoundationDebugGeometryBuilder.new()
	for district in result.world.get_districts():
		for component in district.boundary_components:
			if limit.intersects(FoundationBlockRecord._bounds_for_boundary(component)):
				builder.add_polygon_outline(_draped(result, component, OVERLAY_LIFT + 0.1), &"district")
	for block in result.world.get_blocks():
		if limit.intersects(block.world_bounds):
			builder.add_polygon_outline(_draped(result, block.outer_boundary, OVERLAY_LIFT), &"block")
	for parcel in result.world.get_parcels():
		if limit.has_point(parcel.centroid):
			builder.add_polygon_outline(_draped(result, parcel.boundary, OVERLAY_LIFT), &"parcel")
	var colors := PackedColorArray()
	for purpose in builder.line_purposes:
		colors.append(OVERLAY_COLORS.get(purpose, Color.MAGENTA))
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Overlay"
	mesh_instance.mesh = _line_mesh(builder.line_vertices, colors)
	mesh_instance.material_override = _line_material()
	root.add_child(mesh_instance)


static func _draped(result: Gen.AreaResult, polygon: PackedVector2Array, lift: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for point in polygon:
		points.append(Vector3(point.x, Gen.terrain_height(result, point) + lift, point.y))
	return points


# --- Selected building: walkable plinth, one storey of walls with a door gap, rooms, furniture, ramp.

static func _build_interior(result: Gen.AreaResult, root: Node3D, building: FoundationBuildingRecord) -> void:
	var interior_root := Node3D.new()
	interior_root.name = "Interior"
	interior_root.set_meta("w2c_building_id", String(building.stable_id))
	root.add_child(interior_root)
	var floor := Gen.get_selected_floor(result)
	var elevation := floor.elevation if floor != null else building.base_elevation

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	_append_prism(vertices, normals, building.footprint, _ground_min(result, building.footprint) - PLINTH_DEPTH, elevation)
	var plinth := MeshInstance3D.new()
	plinth.name = "Plinth"
	plinth.mesh = _triangle_mesh(vertices, normals, Color(0.62, 0.55, 0.48))
	plinth.material_override = _material(Color.WHITE)
	interior_root.add_child(plinth)
	var plinth_shape := ConcavePolygonShape3D.new()
	plinth_shape.set_faces(vertices)
	plinth_shape.backface_collision = true
	var floor_body := _add_static_body(plinth, "Collision", Transform3D.IDENTITY, plinth_shape)
	floor_body.set_meta("w2c_pick_surface", "furnished_floor")

	var door_start: Vector2 = result.ramp.get("door_start", Vector2.INF)
	var door_end: Vector2 = result.ramp.get("door_end", Vector2.INF)
	var wall_height := building.floor_height
	var wall_material := _material(Color(0.9, 0.88, 0.8))
	var walls := Node3D.new()
	walls.name = "Walls"
	interior_root.add_child(walls)
	var footprint := building.footprint
	for index in range(footprint.size()):
		var a := footprint[index]
		var b := footprint[(index + 1) % footprint.size()]
		var pieces: Array[Vector2] = [Vector2(0.0, 1.0)]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		if _on_segment(door_start, a, b) and _on_segment(door_end, a, b):
			var t0 := minf(_param(door_start, a, b), _param(door_end, a, b))
			var t1 := maxf(_param(door_start, a, b), _param(door_end, a, b))
			pieces.clear()
			pieces.append(Vector2(0.0, t0))
			pieces.append(Vector2(t1, 1.0))
		for piece_index in range(pieces.size()):
			var piece := pieces[piece_index]
			var p := a.lerp(b, piece.x)
			var q := a.lerp(b, piece.y)
			var piece_length := p.distance_to(q)
			if piece_length < 0.05:
				continue
			var direction := (q - p) / piece_length
			var center := (p + q) * 0.5
			var frame := Transform3D(Basis(Vector3.UP, -direction.angle()), Vector3(center.x, elevation + wall_height * 0.5, center.y))
			_add_box(walls, "Wall_%d_%d" % [index, piece_index], frame, Vector3(piece_length, wall_height, WALL_THICKNESS), wall_material)

	if floor != null:
		var builder := FoundationDebugGeometryBuilder.new()
		for room in floor.rooms:
			var outline := PackedVector3Array()
			for point in room.boundary:
				outline.append(Vector3(point.x, elevation + 0.05, point.y))
			builder.add_polygon_outline(outline, &"room")
		for portal in floor.portals:
			builder.add_line(Vector3(portal.start.x, elevation + 0.08, portal.start.y), Vector3(portal.end.x, elevation + 0.08, portal.end.y), &"door")
		var colors := PackedColorArray()
		for purpose in builder.line_purposes:
			colors.append(OVERLAY_COLORS.get(purpose, Color.MAGENTA))
		var rooms := MeshInstance3D.new()
		rooms.name = "RoomOutlines"
		rooms.mesh = _line_mesh(builder.line_vertices, colors)
		rooms.material_override = _line_material()
		interior_root.add_child(rooms)

	var chair_material := _material(Color(0.55, 0.3, 0.12))
	for chair in result.furniture:
		var frame: Transform3D = Gen.furniture_world_transform(result, chair)
		frame.origin += Vector3.UP * chair.size.y * 0.5
		var body := _add_box(interior_root, "Furniture_%s" % chair.stable_id, frame, chair.size, chair_material)
		body.set_meta("w2c_id", String(chair.stable_id))
		body.set_meta("w2c_asset_ref", chair.asset_ref)
		body.set_meta("w2c_parent_room_id", String(chair.parent_room_id))

	if not result.ramp.is_empty():
		var ramp_body := _add_box(root, "Ramp", ramp_transform(result.ramp), ramp_size(result.ramp), _material(Color(0.5, 0.5, 0.55)))
		ramp_body.set_meta("w2c_id", String(building.stable_id))


## A single planar slab whose top face runs from the door threshold to the outside ground.
static func ramp_transform(ramp: Dictionary) -> Transform3D:
	var top: Vector3 = ramp["top"]
	var bottom: Vector3 = ramp["bottom"]
	var along := (bottom - top).normalized()
	var side := Vector3(-along.z, 0.0, along.x).normalized()
	var up := along.cross(side)
	if up.y < 0.0:
		up = -up
	var basis := Basis(along, up, along.cross(up))
	var thickness := float(ramp.get("thickness", 0.3))
	return Transform3D(basis, (top + bottom) * 0.5 - up * thickness * 0.5)


static func ramp_size(ramp: Dictionary) -> Vector3:
	var top: Vector3 = ramp["top"]
	var bottom: Vector3 = ramp["bottom"]
	return Vector3(top.distance_to(bottom), float(ramp.get("thickness", 0.3)), float(ramp.get("width", 2.0)))


# --- Small geometry helpers.

static func _ground_min(result: Gen.AreaResult, polygon: PackedVector2Array) -> float:
	var lowest := INF
	for point in polygon:
		lowest = minf(lowest, Gen.terrain_height(result, point))
	return lowest if lowest < INF else 0.0


static func _append_prism(vertices: PackedVector3Array, normals: PackedVector3Array, polygon: PackedVector2Array, bottom: float, top: float) -> void:
	var center := FoundationBlockRecord._polygon_centroid(polygon)
	for index in range(polygon.size()):
		var a := polygon[index]
		var b := polygon[(index + 1) % polygon.size()]
		var normal2 := Vector2(-(b - a).y, (b - a).x).normalized()
		if normal2.dot((a + b) * 0.5 - center) < 0.0:
			normal2 = -normal2
		var normal := Vector3(normal2.x, 0.0, normal2.y)
		var quad := [Vector3(a.x, bottom, a.y), Vector3(b.x, bottom, b.y), Vector3(b.x, top, b.y), Vector3(a.x, top, a.y)]
		for corner in [0, 1, 2, 0, 2, 3]:
			vertices.append(quad[corner])
			normals.append(normal)
	var indices := Geometry2D.triangulate_polygon(polygon)
	for index in indices:
		vertices.append(Vector3(polygon[index].x, top, polygon[index].y))
		normals.append(Vector3.UP)


static func _triangle_mesh(vertices: PackedVector3Array, normals: PackedVector3Array, color: Color, colors := PackedColorArray()) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if vertices.is_empty():
		return mesh
	if colors.is_empty():
		colors.resize(vertices.size())
		colors.fill(color)
	if normals.size() != vertices.size():
		normals = PackedVector3Array()
		normals.resize(vertices.size())
		normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _line_mesh(vertices: PackedVector3Array, colors: PackedColorArray) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if vertices.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.9
	return material


static func _line_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	return material


static func _add_static_body(parent: Node, body_name: String, frame: Transform3D, shape: Shape3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.transform = frame
	parent.add_child(body)
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	collision.shape = shape
	body.add_child(collision)
	return body


static func _add_box(parent: Node, body_name: String, frame: Transform3D, size: Vector3, material: Material) -> StaticBody3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var body := _add_static_body(parent, body_name, frame, shape)
	var mesh := BoxMesh.new()
	mesh.size = size
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	return body


static func _on_segment(point: Vector2, a: Vector2, b: Vector2) -> bool:
	return point.is_finite() and Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point) <= 0.3


static func _param(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	return clampf((point - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
