class_name FoundationCityRuntimeGeometry
extends RefCounted

## Deterministic greybox geometry derived from authoritative Foundation records.
## The helpers allocate renderer resources but never mutate their source data.

const EPSILON := 0.00001
const BUILDING_EMBED_DEPTH := 0.1


static func sample_height(
	terrain: FoundationTerrainData,
	origin_cell: Vector2i,
	world_xz: Vector2
) -> float:
	if terrain == null or terrain.grid_cells.x <= 0 or terrain.grid_cells.y <= 0:
		return 0.0
	var local_xz := world_xz - Vector2(origin_cell) * terrain.cell_size
	return FoundationTerrainSampler.new(terrain).get_height_at_world(local_xz)


static func build_road_mesh(
	edge: FoundationRoadEdge,
	cross_section: FoundationRoadCrossSectionRecord,
	terrain: FoundationTerrainData,
	origin_cell: Vector2i,
	lift := 0.04
) -> ArrayMesh:
	if (
		edge == null
		or cross_section == null
		or terrain == null
		or edge.route_points.size() < 2
		or cross_section.carriageway_width <= EPSILON
	):
		return ArrayMesh.new()
	# A road should read as a continuous surface, not a pair of terrain-hugging
	# edge lines. Resampling at half a terrain cell and placing each entire
	# cross-section above its highest terrain sample avoids the ground cutting
	# through the ribbon on sloped or diagonally triangulated cells.
	var centers := _resample_route(edge.route_points, maxf(terrain.cell_size * 0.5, EPSILON))
	if centers.size() < 2:
		return ArrayMesh.new()
	var sampler := FoundationTerrainSampler.new(terrain)
	var origin_world := Vector2(origin_cell) * terrain.cell_size
	var half_width := cross_section.carriageway_width * 0.5
	var left_points := PackedVector3Array()
	var right_points := PackedVector3Array()
	for index in range(centers.size()):
		var previous := centers[maxi(0, index - 1)]
		var following := centers[mini(centers.size() - 1, index + 1)]
		var tangent := (following - previous).normalized()
		if tangent == Vector2.ZERO:
			continue
		var right := Vector2(-tangent.y, tangent.x)
		var left_xz := centers[index] - right * half_width
		var right_xz := centers[index] + right * half_width
		var surface_height := _road_cross_section_height(
			sampler,
			origin_world,
			centers[index],
			right,
			half_width,
			terrain.cell_size
		) + lift
		left_points.append(Vector3(
			left_xz.x,
			surface_height,
			left_xz.y
		))
		right_points.append(Vector3(
			right_xz.x,
			surface_height,
			right_xz.y
		))
	if left_points.size() < 2 or left_points.size() != right_points.size():
		return ArrayMesh.new()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for index in range(left_points.size() - 1):
		_append_upward_triangle(
			vertices, normals, uvs,
			left_points[index], left_points[index + 1], right_points[index + 1]
		)
		_append_upward_triangle(
			vertices, normals, uvs,
			left_points[index], right_points[index + 1], right_points[index]
		)
	return _mesh_from_buffers(vertices, normals, uvs)


static func build_building_mesh(
	building: FoundationBuildingRecord,
	terrain: FoundationTerrainData,
	origin_cell: Vector2i
) -> ArrayMesh:
	var polygon := _canonical_footprint(building)
	if polygon.size() < 3 or terrain == null:
		return ArrayMesh.new()
	var roof_indices := Geometry2D.triangulate_polygon(polygon)
	if roof_indices.size() < 3:
		return ArrayMesh.new()
	var base_height := _building_base_height(building, polygon, terrain, origin_cell)
	var wall_bottom := base_height - BUILDING_EMBED_DEPTH
	var roof_height := base_height + maxf(building.height, EPSILON)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for index in range(0, roof_indices.size(), 3):
		var a2 := polygon[roof_indices[index]]
		var b2 := polygon[roof_indices[index + 1]]
		var c2 := polygon[roof_indices[index + 2]]
		_append_upward_triangle(
			vertices, normals, uvs,
			Vector3(a2.x, roof_height, a2.y),
			Vector3(b2.x, roof_height, b2.y),
			Vector3(c2.x, roof_height, c2.y)
		)
	for index in range(polygon.size()):
		var from := polygon[index]
		var to := polygon[(index + 1) % polygon.size()]
		var edge := to - from
		if edge.length_squared() <= EPSILON * EPSILON:
			continue
		var outward := Vector3(edge.y, 0.0, -edge.x).normalized()
		var base_from := Vector3(from.x, wall_bottom, from.y)
		var base_to := Vector3(to.x, wall_bottom, to.y)
		var top_from := Vector3(from.x, roof_height, from.y)
		var top_to := Vector3(to.x, roof_height, to.y)
		_append_outward_triangle(vertices, normals, uvs, base_from, base_to, top_to, outward)
		_append_outward_triangle(vertices, normals, uvs, base_from, top_to, top_from, outward)
	return _mesh_from_buffers(vertices, normals, uvs)


static func build_building_collision_faces(
	building: FoundationBuildingRecord,
	terrain: FoundationTerrainData,
	origin_cell: Vector2i
) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var polygon := _canonical_footprint(building)
	if polygon.size() < 3 or terrain == null:
		return faces
	var roof_indices := Geometry2D.triangulate_polygon(polygon)
	if roof_indices.size() < 3:
		return faces
	var base_height := _building_base_height(building, polygon, terrain, origin_cell)
	var wall_bottom := base_height - BUILDING_EMBED_DEPTH
	var roof_height := base_height + maxf(building.height, EPSILON)
	for index in range(0, roof_indices.size(), 3):
		var a2 := polygon[roof_indices[index]]
		var b2 := polygon[roof_indices[index + 1]]
		var c2 := polygon[roof_indices[index + 2]]
		_append_upward_face(
			faces,
			Vector3(a2.x, roof_height, a2.y),
			Vector3(b2.x, roof_height, b2.y),
			Vector3(c2.x, roof_height, c2.y)
		)
	for index in range(polygon.size()):
		var from := polygon[index]
		var to := polygon[(index + 1) % polygon.size()]
		var edge := to - from
		if edge.length_squared() <= EPSILON * EPSILON:
			continue
		var outward := Vector3(edge.y, 0.0, -edge.x).normalized()
		var base_from := Vector3(from.x, wall_bottom, from.y)
		var base_to := Vector3(to.x, wall_bottom, to.y)
		var top_from := Vector3(from.x, roof_height, from.y)
		var top_to := Vector3(to.x, roof_height, to.y)
		_append_outward_face(faces, base_from, base_to, top_to, outward)
		_append_outward_face(faces, base_from, top_to, top_from, outward)
	return faces


static func _resample_route(points: PackedVector3Array, maximum_spacing: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for segment_index in range(points.size() - 1):
		var from := Vector2(points[segment_index].x, points[segment_index].z)
		var to := Vector2(points[segment_index + 1].x, points[segment_index + 1].z)
		var length := from.distance_to(to)
		if length <= EPSILON:
			continue
		if result.is_empty():
			result.append(from)
		elif result[-1].distance_squared_to(from) > EPSILON * EPSILON:
			result.append(from)
		var step_count := maxi(1, ceili(length / maximum_spacing))
		for step in range(1, step_count + 1):
			result.append(from.lerp(to, float(step) / float(step_count)))
	return result


static func _canonical_footprint(building: FoundationBuildingRecord) -> PackedVector2Array:
	var result := PackedVector2Array()
	if building == null:
		return result
	for point in building.footprint:
		if not is_finite(point.x) or not is_finite(point.y):
			return PackedVector2Array()
		if result.is_empty() or result[-1].distance_squared_to(point) > EPSILON * EPSILON:
			result.append(point)
	if result.size() > 2 and result[0].distance_squared_to(result[-1]) <= EPSILON * EPSILON:
		result.resize(result.size() - 1)
	if result.size() < 3 or absf(_signed_area(result)) <= EPSILON:
		return PackedVector2Array()
	if _signed_area(result) < 0.0:
		result.reverse()
	return result


static func _building_base_height(
	building: FoundationBuildingRecord,
	polygon: PackedVector2Array,
	terrain: FoundationTerrainData,
	origin_cell: Vector2i
) -> float:
	var sample_point := building.centroid
	if not Geometry2D.is_point_in_polygon(sample_point, polygon):
		sample_point = building.label_point
	if not Geometry2D.is_point_in_polygon(sample_point, polygon):
		sample_point = polygon[0]
	return sample_height(terrain, origin_cell, sample_point)


static func _sample_height_with_sampler(
	sampler: FoundationTerrainSampler,
	origin_world: Vector2,
	world_xz: Vector2
) -> float:
	return sampler.get_height_at_world(world_xz - origin_world)


static func _road_cross_section_height(
	sampler: FoundationTerrainSampler,
	origin_world: Vector2,
	center: Vector2,
	right: Vector2,
	half_width: float,
	cell_size: float
) -> float:
	var spacing := maxf(cell_size * 0.5, EPSILON)
	var sample_count := maxi(2, ceili((half_width * 2.0) / spacing))
	var highest := -INF
	for sample_index in range(sample_count + 1):
		var offset := lerpf(-half_width, half_width, float(sample_index) / float(sample_count))
		highest = maxf(
			highest,
			_sample_height_with_sampler(sampler, origin_world, center + right * offset)
		)
	return highest


static func _append_upward_triangle(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	a: Vector3,
	b: Vector3,
	c: Vector3
) -> void:
	var cross := (b - a).cross(c - a)
	if cross.length_squared() <= EPSILON * EPSILON:
		return
	if cross.y > 0.0:
		var swap := b
		b = c
		c = swap
		cross = -cross
	var normal := -cross.normalized()
	_append_visual_vertex(vertices, normals, uvs, a, normal)
	_append_visual_vertex(vertices, normals, uvs, b, normal)
	_append_visual_vertex(vertices, normals, uvs, c, normal)


static func _append_outward_triangle(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	outward: Vector3
) -> void:
	var cross := (b - a).cross(c - a)
	if cross.length_squared() <= EPSILON * EPSILON:
		return
	if -cross.dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
	_append_visual_vertex(vertices, normals, uvs, a, outward)
	_append_visual_vertex(vertices, normals, uvs, b, outward)
	_append_visual_vertex(vertices, normals, uvs, c, outward)


static func _append_visual_vertex(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	point: Vector3,
	normal: Vector3
) -> void:
	vertices.append(point)
	normals.append(normal)
	uvs.append(Vector2(point.x, point.z) * 0.1)


static func _append_upward_face(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).y > 0.0:
		var swap := b
		b = c
		c = swap
	faces.append(a)
	faces.append(b)
	faces.append(c)


static func _append_outward_face(
	faces: PackedVector3Array,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	outward: Vector3
) -> void:
	if -(b - a).cross(c - a).dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
	faces.append(a)
	faces.append(b)
	faces.append(c)


static func _mesh_from_buffers(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array
) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if vertices.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _signed_area(polygon: PackedVector2Array) -> float:
	var doubled := 0.0
	for index in range(polygon.size()):
		doubled += polygon[index].cross(polygon[(index + 1) % polygon.size()])
	return doubled * 0.5
