@tool
class_name FoundationCityRuntimeAdapter
extends Node3D

## Disposable renderer/physics projection of Foundation's authoritative city data.

@export var terrain_material: Material
@export var road_material: Material
@export var building_material: Material
@export var terrain_collision_enabled := true
@export var smooth_terrain_normals := true
@export_range(0.0, 1.0, 0.005) var road_surface_lift := 0.16
@export_flags_3d_physics var terrain_collision_layer := 1
@export_flags_3d_physics var building_collision_layer := 2

var _terrain: FoundationTerrain
var _road_mesh_instance: MeshInstance3D
var _building_mesh_instance: MeshInstance3D
var _building_static_body: StaticBody3D
var _building_collision_shape: CollisionShape3D
var _fallback_road_material: StandardMaterial3D
var _fallback_building_material: StandardMaterial3D


func rebuild(
	world: FoundationWorldData,
	terrain_data: FoundationTerrainData,
	origin_cell := Vector2i.ZERO
) -> FoundationCityRuntimeBuildResult:
	clear_runtime()
	var result := FoundationCityRuntimeBuildResult.new()
	if world == null:
		return result.fail("City runtime projection requires FoundationWorldData.")
	if terrain_data == null:
		return result.fail("City runtime projection requires FoundationTerrainData.")
	if terrain_data.grid_cells.x <= 0 or terrain_data.grid_cells.y <= 0:
		return result.fail("City runtime projection requires a non-empty terrain grid.")

	_create_terrain(terrain_data, origin_cell)
	result.terrain_chunk_count = _terrain.get_loaded_chunk_coordinates().size()

	var road_meshes: Array[ArrayMesh] = []
	var cross_sections := world.get_road_cross_sections()
	cross_sections.sort_custom(func(a: FoundationRoadCrossSectionRecord, b: FoundationRoadCrossSectionRecord) -> bool:
		return String(a.stable_id) < String(b.stable_id)
	)
	for cross_section in cross_sections:
		var edge := world.get_record(cross_section.road_edge_id) as FoundationRoadEdge
		if edge == null:
			result.add_diagnostic("Skipped road cross section %s: missing parent edge." % cross_section.stable_id)
			continue
		var mesh := FoundationCityRuntimeGeometry.build_road_mesh(
			edge, cross_section, terrain_data, origin_cell, road_surface_lift
		)
		if mesh.get_surface_count() == 0:
			result.add_diagnostic("Skipped road cross section %s: no renderable geometry." % cross_section.stable_id)
			continue
		road_meshes.append(mesh)
		result.road_record_count += 1
	result.road_mesh = _combine_meshes(road_meshes)
	result.road_triangle_count = _triangle_count(result.road_mesh)
	_create_road_visual(result.road_mesh)

	var building_meshes: Array[ArrayMesh] = []
	var collision_faces := PackedVector3Array()
	var buildings := world.get_buildings()
	buildings.sort_custom(func(a: FoundationBuildingRecord, b: FoundationBuildingRecord) -> bool:
		return String(a.stable_id) < String(b.stable_id)
	)
	for building in buildings:
		var mesh := FoundationCityRuntimeGeometry.build_building_mesh(
			building, terrain_data, origin_cell
		)
		var faces := FoundationCityRuntimeGeometry.build_building_collision_faces(
			building, terrain_data, origin_cell
		)
		if mesh.get_surface_count() == 0 or faces.is_empty():
			result.add_diagnostic("Skipped building %s: invalid or empty massing geometry." % building.stable_id)
			continue
		building_meshes.append(mesh)
		collision_faces.append_array(faces)
		result.building_record_count += 1
	result.building_mesh = _combine_meshes(building_meshes)
	result.building_triangle_count = _triangle_count(result.building_mesh)
	result.building_collision_faces = collision_faces
	result.building_collision_triangle_count = collision_faces.size() / 3
	_create_building_visual(result.building_mesh)
	_create_building_collision(collision_faces)
	result.message = "Projected %d roads and %d buildings across %d terrain chunks." % [
		result.road_record_count,
		result.building_record_count,
		result.terrain_chunk_count,
	]
	return result


func clear_runtime() -> void:
	_dispose_node(_terrain)
	_dispose_node(_road_mesh_instance)
	_dispose_node(_building_mesh_instance)
	_dispose_node(_building_static_body)
	_terrain = null
	_road_mesh_instance = null
	_building_mesh_instance = null
	_building_static_body = null
	_building_collision_shape = null


func get_terrain() -> FoundationTerrain:
	return _terrain


func get_terrain_presentation() -> FoundationTerrain:
	return _terrain


func get_terrain_presenter() -> FoundationTerrain:
	return _terrain


func get_road_mesh_instance() -> MeshInstance3D:
	return _road_mesh_instance


func get_road_mesh() -> ArrayMesh:
	return _road_mesh_instance.mesh as ArrayMesh if is_instance_valid(_road_mesh_instance) else null


func get_building_mesh_instance() -> MeshInstance3D:
	return _building_mesh_instance


func get_building_mesh() -> ArrayMesh:
	return _building_mesh_instance.mesh as ArrayMesh if is_instance_valid(_building_mesh_instance) else null


func get_building_static_body() -> StaticBody3D:
	return _building_static_body


func get_building_collision_shape() -> CollisionShape3D:
	return _building_collision_shape


func get_building_collision() -> ConcavePolygonShape3D:
	if not is_instance_valid(_building_collision_shape):
		return null
	return _building_collision_shape.shape as ConcavePolygonShape3D


func _create_terrain(data: FoundationTerrainData, origin_cell: Vector2i) -> void:
	_terrain = FoundationTerrain.new()
	_terrain.name = "Terrain"
	_terrain.generate_on_ready = false
	_terrain.collision_enabled = terrain_collision_enabled
	_terrain.smooth_normals = smooth_terrain_normals
	_terrain.terrain_material = terrain_material
	_terrain.position = Vector3(
		float(origin_cell.x) * data.cell_size,
		0.0,
		float(origin_cell.y) * data.cell_size
	)
	add_child(_terrain)
	_terrain.present_terrain_data(data, true)
	for coordinate in _terrain.get_loaded_chunk_coordinates():
		var chunk := _terrain.get_chunk(coordinate)
		if chunk == null:
			continue
		var collision_shape := chunk.get_collision_shape()
		if collision_shape != null and collision_shape.get_parent() is CollisionObject3D:
			(collision_shape.get_parent() as CollisionObject3D).collision_layer = terrain_collision_layer


func _create_road_visual(mesh: ArrayMesh) -> void:
	_road_mesh_instance = MeshInstance3D.new()
	_road_mesh_instance.name = "Roads"
	_road_mesh_instance.mesh = mesh
	_road_mesh_instance.material_override = road_material if road_material != null else _get_fallback_road_material()
	_road_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_road_mesh_instance)


func _create_building_visual(mesh: ArrayMesh) -> void:
	_building_mesh_instance = MeshInstance3D.new()
	_building_mesh_instance.name = "Buildings"
	_building_mesh_instance.mesh = mesh
	_building_mesh_instance.material_override = building_material if building_material != null else _get_fallback_building_material()
	add_child(_building_mesh_instance)


func _create_building_collision(faces: PackedVector3Array) -> void:
	_building_static_body = StaticBody3D.new()
	_building_static_body.name = "BuildingCollision"
	_building_static_body.collision_layer = building_collision_layer
	_building_static_body.collision_mask = 0
	_building_collision_shape = CollisionShape3D.new()
	_building_collision_shape.name = "Shape"
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		_building_collision_shape.shape = shape
	_building_static_body.add_child(_building_collision_shape)
	add_child(_building_static_body)


func _get_fallback_road_material() -> StandardMaterial3D:
	if _fallback_road_material == null:
		_fallback_road_material = StandardMaterial3D.new()
		_fallback_road_material.albedo_color = Color("343941")
		_fallback_road_material.roughness = 0.96
	return _fallback_road_material


func _get_fallback_building_material() -> StandardMaterial3D:
	if _fallback_building_material == null:
		_fallback_building_material = StandardMaterial3D.new()
		_fallback_building_material.albedo_color = Color("a9b2bd")
		_fallback_building_material.roughness = 0.88
	return _fallback_building_material


static func _combine_meshes(meshes: Array[ArrayMesh]) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for mesh in meshes:
		if mesh == null:
			continue
		for surface_index in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface_index)
			var surface_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var surface_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var surface_uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			vertices.append_array(surface_vertices)
			normals.append_array(surface_normals)
			uvs.append_array(surface_uvs)
	var combined := ArrayMesh.new()
	if vertices.is_empty():
		return combined
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return combined


static func _triangle_count(mesh: ArrayMesh) -> int:
	if mesh == null:
		return 0
	var count := 0
	for surface_index in range(mesh.get_surface_count()):
		var vertices: PackedVector3Array = mesh.surface_get_arrays(surface_index)[Mesh.ARRAY_VERTEX]
		count += vertices.size() / 3
	return count


func _dispose_node(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node.get_parent() == self:
		remove_child(node)
	node.free()
