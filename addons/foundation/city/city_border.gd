extends RefCounted

## Ground outside the detailed tiles: the coarse ground under the skyline, and the scenery that
## closes the city in. The outermost road is followed by a strip of grass and then a slope too steep
## to climb, or a wall of trees; an invisible wall just behind the foot of it stops everyone.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const AreaBuilder = preload("res://addons/foundation/world_to_chair/area_scene_builder.gd")
const Builder = preload("res://addons/foundation/city/city_builder.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")
const Water = preload("res://addons/foundation/city/city_water.gd")
const District = preload("res://addons/foundation/city/city_district.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Ramparts = preload("res://addons/foundation/city/city_ramparts.gd")

const STEP := 16.0
const SKIRT := 5.0
const WALL_HEIGHT := 260.0
## Grass seen from afar: the green that ground.gdshader gives the terrain.
const GREEN := Color("667d54")


# --- Coarse ground of one tile, with its streets, seen from far away.

static func build_far_ground(region: Region, tile: Vector2i, assets: Builder.Assets) -> MeshInstance3D:
	var rect := Region.tile_rect(tile)
	# A finer grid where a river or a shore has to show.
	var step := STEP * 0.5 if Water.has_water(region, tile) else STEP
	var count := int(Region.TILE / step)
	var zone := region.zone(tile)
	var surface := assets.surface("ground")
	var heights := PackedFloat32Array()
	for y in range(count + 1):
		for x in range(count + 1):
			heights.append(region.bed_at(rect.position + Vector2(x, y) * step) - 0.15)
	var color := GREEN
	if zone in [Region.COMMERCIAL, Region.INDUSTRIAL]:
		color = Builder.ground_tone(FoundationTerrainSurface.Type.CONCRETE if zone == Region.COMMERCIAL and District.level()["motor"] else FoundationTerrainSurface.Type.GRAVEL)
	for y in range(count):
		for x in range(count):
			var p: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var at := rect.position + Vector2(Vector2i(x, y) + corner) * step
				p.append(Vector3(at.x, heights[(y + corner.y) * (count + 1) + x + corner.x], at.y))
			for triangle: Array in [[p[0], p[1], p[2]], [p[0], p[2], p[3]]]:
				var normal: Vector3 = (triangle[2] - triangle[0]).cross(triangle[1] - triangle[0]).normalized()
				surface.triangle(triangle[0], triangle[1], triangle[2], normal, _wild_color(region, triangle[0], normal) if zone == Region.WILD else color)
	# Skirts hide the step to neighbours with finer ground.
	for side in 4:
		for index in range(count):
			var ends: Array[Vector3] = []
			for k in 2:
				var i := index + k
				var cell: Vector2i = [Vector2i(i, 0), Vector2i(count, i), Vector2i(i, count), Vector2i(0, i)][side]
				var at := rect.position + Vector2(cell) * step
				ends.append(Vector3(at.x, heights[cell.y * (count + 1) + cell.x], at.y))
			var out: Vector3 = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][side]
			surface.quad(ends[0], ends[1], ends[1] + Vector3.DOWN * SKIRT, ends[0] + Vector3.DOWN * SKIRT, out, color.darkened(0.2))
	# In the colour of the roads nearby.
	var tarmac := District.road_color()
	for street in region.streets(tile):
		var a: Vector2 = street["a"].clamp(rect.position, rect.end)
		var b: Vector2 = street["b"].clamp(rect.position, rect.end)
		var length := a.distance_to(b)
		var side := (b - a).normalized().orthogonal() * Roads.half(street)
		var steps := maxi(1, int(length / STEP))
		for index in range(steps):
			var p := a.lerp(b, float(index) / float(steps))
			var q := a.lerp(b, float(index + 1) / float(steps))
			var hp := region.height_at(p) + 0.12
			var hq := region.height_at(q) + 0.12
			surface.quad(Vector3(p.x - side.x, hp, p.y - side.y), Vector3(q.x - side.x, hq, q.y - side.y), Vector3(q.x + side.x, hq, q.y + side.y), Vector3(p.x + side.x, hp, p.y + side.y), Vector3.UP, tarmac)
	for spot in region.roundabouts(tile):
		var disc := Region.circle(spot, Region.ROUND)
		var high := region.height_at(spot) + 0.14
		for index in 32:
			surface.triangle(Vector3(spot.x, high, spot.y), Vector3(disc[index].x, high, disc[index].y), Vector3(disc[(index + 1) % 32].x, high, disc[(index + 1) % 32].y), Vector3.UP, tarmac)
	if zone == Region.WILD:
		# Distant trees are plain cones.
		for spot in _woods(region, tile, 9.0) + _spots(region, tile, 220 if region.border == Region.FOREST else 90):
			var ground := region.height_at(spot)
			var high := 7.0 + fposmod(spot.x * 3.7 + spot.y, 5.0)
			var tone := Color("3c6b3a").darkened(fposmod(spot.x + spot.y * 1.7, 0.25))
			for k in 4:
				var u := Vector2.from_angle(TAU * float(k) / 4.0) * 2.7
				var v := Vector2.from_angle(TAU * float(k + 1) / 4.0) * 2.7
				var out := (u + v).normalized()
				surface.triangle(Vector3(spot.x + u.x, ground + 0.5, spot.y + u.y), Vector3(spot.x + v.x, ground + 0.5, spot.y + v.y), Vector3(spot.x, ground + high, spot.y), Vector3(out.x, 0.4, out.y).normalized(), tone)
	var high := func(at: Vector2) -> float: return region.height_at(at)
	Ramparts.draw_far(surface, region.ramparts, rect, high, Color("8f8a86"))
	if region.castle.get("tile") == tile:
		Ramparts.draw_far(surface, region.castle["pieces"], rect, high, Color("a39c94"))
		Ramparts.draw_far_road(surface, region.castle["at"], region.castle["out"], high, tarmac)
	var mesh := ArrayMesh.new()
	Builder.Surface.add_all(mesh, [surface], assets.outdoors)
	var instance := MeshInstance3D.new()
	instance.name = "Ground"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _wild_color(region: Region, at: Vector3, normal: Vector3) -> Color:
	if at.y < Region.QUAY and region.has_sea(Region.tile_at(Vector2(at.x, at.z))):
		return FoundationTerrainSurface.COLORS[FoundationTerrainSurface.Type.SAND]
	if at.y > 95.0 and normal.y > 0.55:
		return Color("e3e7e8")
	return Color("70757a").lightened(fposmod(at.x * 0.13 + at.z * 0.07, 0.12)) if normal.y < 0.8 else GREEN


## Where trees stand in the woods between the last street and the cliffs, `gap` metres apart. They leave
## clearings, and keep off the street that leads out.
static func _woods(region: Region, tile: Vector2i, gap: float) -> PackedVector2Array:
	var rng := region.rng_for("city_woods:%d:%d" % [tile.x, tile.y])
	var rect := Region.tile_rect(tile)
	var roads := Roads.corridors(region.streets(tile))
	var spots := PackedVector2Array()
	var count := int(Region.TILE / gap)
	for index in count * count:
		var at := rect.position + (Vector2(index % count, index / count) + Vector2(rng.randf(), rng.randf()) * 0.75) * gap
		var away := region.beyond(at)
		if away > Region.FOOT + 2.5 and away < Region.WOODS - 1.0 and _stand(region, at) < 0.45 and _on_land(region, at) \
				and not roads.any(func(road: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(at, road)):
			spots.append(at)
	return spots


## What grows at a place: below 0 pines, above it broad trees, and from 0.45 on nothing but grass.
static func _stand(region: Region, at: Vector2) -> float:
	return region._noise.get_noise_2d(at.x * 4.0 + 900.0, at.y * 4.0) * 1.6


## Tree positions of a wild tile on the slopes past the woods.
static func _spots(region: Region, tile: Vector2i, count: int) -> PackedVector2Array:
	var rng := region.rng_for("city_wild:%d:%d" % [tile.x, tile.y])
	var rect := Region.tile_rect(tile)
	var spots := PackedVector2Array()
	for index in count:
		var at := rect.position + Vector2(rng.randf(), rng.randf()) * rect.size
		if region.beyond(at) > Region.WOODS + 1.5 and absf(region.river_side(at)) > Region.RIVER + 4.0 and region._sea_share(at) < 0.5 and region.height_at(at) > Region.SEA + 1.0:
			spots.append(at)
	return spots


# --- A wild tile close by

static func build(region: Region, result: Gen.AreaResult, assets: Builder.Assets) -> Node3D:
	var root := Node3D.new()
	root.name = "Wild"
	Builder.build_terrain(result, root, assets, region)
	Builder.build_roads(result, root, assets)
	var tile := Region.tile_at(result.rect.get_center())
	var context := Builder.Context.new(result, assets)
	var forest := region.border == Region.FOREST
	var trees: Array[StringName] = [&"tree_conifer", &"tree_conifer", &"tree_round", &"tree_spreading"]
	if region.border != Region.FOREST:
		trees = [&"tree_conifer", &"tree_conifer", &"tree_bare", &"rock_group"]
	var rng := region.rng_for("city_wild_near:%d:%d" % [tile.x, tile.y])
	for spot in _spots(region, tile, 1300 if forest else 420):
		var high := Gen.terrain_height(result, spot)
		var slope := absf(Gen.terrain_height(result, spot + Vector2(1.0, 0.0)) - high) + absf(Gen.terrain_height(result, spot + Vector2(0.0, 1.0)) - high)
		if slope < 1.7:
			_plant(context, trees[rng.randi_range(0, 3)], spot, high, rng, 1.1)
	for spot in _woods(region, tile, 6.0):
		var pines := _stand(region, spot) < 0.0
		_plant(context, trees[rng.randi_range(0, 2)] if pines else [&"tree_round", &"tree_spreading"][rng.randi_range(0, 1)], spot, Gen.terrain_height(result, spot), rng, 1.0)
		if rng.randf() < 0.55:
			var foot := spot + Vector2.from_angle(rng.randf() * TAU) * 2.2
			_plant(context, [&"shrub_loose", &"grass_tuft_grass", &"grass_tuft_reed", &"rock", &"log_pile_fallen", &"log_pile_stump"][rng.randi_range(0, 5)], foot, Gen.terrain_height(result, foot), rng, 1.0)
	var body := StaticBody3D.new()
	body.name = "Boundary"
	root.add_child(body)
	_wall(body, region.limit(), result.rect)
	_close(region, result, context)
	var solid := Ramparts.stand(region.ramparts, region.make, result.rect, func(at: Vector2) -> float: return Gen.terrain_height(result, at))
	for piece in solid:
		context.place(piece["asset"], piece["transform"], piece["scale"])
	solid.append_array(Builder.build_waterside(context, root, region))
	context.add_surfaces(root, "Paving")
	Builder._build_instances(context, root, true)
	Builder._build_props_collision(root, solid, context.assets.kit)
	return root


## Not on a quay, on the beach or in the river.
static func _on_land(region: Region, at: Vector2) -> bool:
	return region._sea_share(at) < 0.05 and absf(region.river_side(at)) > Region.RIVER + 5.0


## Lines the outer edge of the woods with overlapping lengths of cliff or thicket, and bars the tunnel where a
## street leads out.
static func _close(region: Region, result: Gen.AreaResult, context: Builder.Context) -> void:
	var forest := region.border == Region.FOREST
	var stand := func(asset: StringName, at: Vector2, out: Vector2, depth: float, sink: float, scale: Vector3) -> void:
		var spot := at + out * depth
		if not asset.is_empty() and _on_land(region, spot) and result.rect.has_point(spot):
			context.place(asset, Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.y)), Vector3(spot.x, Gen.terrain_height(result, at) - sink, spot.y)), scale)
	var portals := PackedVector2Array()
	for street in region.streets(Region.tile_at(result.rect.get_center())):
		if String(street["key"]).begins_with("out_"):
			var out: Vector2 = (street["b"] - street["a"] as Vector2).normalized()
			portals.append(street["b"])
			stand.call(Kit.one_of(&"tunnel_gated", hash(result.rect.position)), street["b"], out, 0.0, 0.3, Vector3.ONE)
			for side: float in [-7.0, 7.0]:
				stand.call(Kit.one_of(&"retaining_wall", hash(result.rect.position)), street["b"] + out.orthogonal() * side, out, 0.0, 0.2, Vector3.ONE)
	var line := region.foot()
	var step := 7.4 if not forest else 5.6
	var next := 0.0
	for index in line.size():
		var a := line[index]
		var b := line[(index + 1) % line.size()]
		var out := (b - a).normalized().orthogonal()
		if region.beyond((a + b) * 0.5 + out) < Region.WOODS:
			out = -out
		while next < a.distance_to(b):
			var at := a.move_toward(b, next)
			next += step
			if not result.rect.grow(8.0).has_point(at) or Array(portals).any(func(portal: Vector2) -> bool: return portal.distance_to(at) < 8.6):
				continue
			var pick := hash(Vector2i(at))
			if forest:
				stand.call(Kit.one_of(&"thicket", pick), at, out, 1.2, 0.2, Vector3.ONE * 1.15)
				stand.call(Kit.one_of(&"thicket", pick / 7), at + out.orthogonal() * 2.0, out, 4.4, 0.0, Vector3.ONE * 1.35)
			else:
				var kind := &"cliff_bare" if pick % 3 == 0 else &"cliff_scrub" if region.border == Region.CLIFFS else &"cliff_pines"
				stand.call(Kit.one_of(kind, pick), at, out, 2.0, 0.6, Vector3(1.0, 0.8 + 0.4 * fposmod(float(pick % 1000) * 0.137, 1.0), 1.4))
		next -= a.distance_to(b)


static func _plant(context: Builder.Context, name: StringName, at: Vector2, ground: float, rng: RandomNumberGenerator, size: float) -> void:
	var asset := Kit.one_of(name, rng.randi())
	if asset.is_empty():
		return
	context.place(asset, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(at.x, ground - 0.15, at.y)), Vector3.ONE * size * rng.randf_range(0.7, 1.4))


## Walls along the part of a line that lies in a tile.
static func _wall(body: StaticBody3D, line: PackedVector2Array, rect: Rect2) -> void:
	var square := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	line = line.duplicate()
	line.append(line[0])
	for part in Geometry2D.intersect_polyline_with_polygon(line, square):
		for index in part.size() - 1:
			var center := (part[index] + part[index + 1]) * 0.5
			var along := part[index + 1] - part[index]
			Builder._add_box(body, Transform3D(Basis(Vector3.UP, -along.angle()), Vector3(center.x, 0.0, center.y)), Vector3(along.length() + 1.0, WALL_HEIGHT, 1.0))
