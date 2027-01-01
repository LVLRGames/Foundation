extends RefCounted

## Projects a flat XZ polygon onto terrain by clipping it to every terrain triangle it covers.
## The result shares the LOD-0 terrain planes, so it can neither float over dips nor sink into ridges.
## Vertex order is not normalized; callers orient the triangles.


static func append(
	output: PackedVector3Array,
	sampler: FoundationTerrainSampler,
	origin: Vector2,
	polygon: PackedVector2Array,
	lift: float
) -> void:
	if polygon.size() < 3:
		return
	var data := sampler.data
	var cell_size := data.cell_size
	var bounds := FoundationBlockRecord._bounds_for_boundary(polygon)
	var limit := data.grid_cells - Vector2i.ONE
	var first := Vector2i(((bounds.position - origin) / cell_size).floor()).clamp(Vector2i.ZERO, limit)
	var last := Vector2i(((bounds.end - origin) / cell_size).floor()).clamp(first, limit)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var a := origin + Vector2(x, y) * cell_size
			var b := a + Vector2(cell_size, 0.0)
			var c := a + Vector2(cell_size, cell_size)
			var d := a + Vector2(0.0, cell_size)
			var triangles: Array[PackedVector2Array]
			if data.get_cell_diagonal(Vector2i(x, y)) == FoundationTerrainData.TriangleDiagonal.NORTHWEST_SOUTHEAST:
				triangles = [PackedVector2Array([a, b, c]), PackedVector2Array([a, c, d])]
			else:
				triangles = [PackedVector2Array([a, b, d]), PackedVector2Array([b, c, d])]
			for triangle in triangles:
				for clipped in Geometry2D.intersect_polygons(polygon, triangle):
					for index in range(1, clipped.size() - 1):
						for point: Vector2 in [clipped[0], clipped[index], clipped[index + 1]]:
							output.append(Vector3(point.x, sampler.get_height_at_world(point - origin) + lift, point.y))
