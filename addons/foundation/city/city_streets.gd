extends RefCounted

## Street furniture along the sidewalks: lamps at a steady rhythm, everything else drawn by lot
## between them. Node-free; the entries have the same form as room furniture.

const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Layout = preload("res://addons/foundation/city/city_layout.gd")

const SPACING := 6.0
const LAMP_EVERY := 3
## Distance kept from junctions along a street, and from walls. The wall margin also stays off the
## terrain that the builder lowers around open buildings.
const CORNER := 8.0
const WALL_MARGIN := 2.0
const PATH_WIDTH := 2.4
const SIDEWALK_RISE := 0.09
const STEEPEST := 0.25
const SHOP_REACH := 26.0
## Relative chances on an ordinary street and near shops, cafés, offices and clinics.
const CHANCES := {
	&"": [5.0, 2.0], &"street_bench": [3.0, 3.0], &"street_bin": [3.0, 3.0], &"street_planter": [3.0, 4.0],
	&"street_hydrant": [1.5, 1.5], &"street_postbox": [1.0, 1.0], &"street_newsbox": [0.5, 2.0],
	&"street_bikes": [0.7, 2.5], &"street_shelter": [1.0, 1.5], &"street_picnic": [1.2, 0.8],
}
## Too deep for the one-metre sidewalk, so they stand on the grass behind it.
const BEHIND: Array[StringName] = [&"street_bikes", &"street_shelter", &"street_picnic"]


## `city` is a CityPlan with its buildings filled in.
static func plan(result: Gen.AreaResult, city: RefCounted) -> Array[Dictionary]:
	var blocked := paths(city)
	for item in city.buildings:
		blocked.append(Geometry2D.offset_polygon(item.building.footprint, WALL_MARGIN, Geometry2D.JOIN_MITER)[0])
	blocked.append_array(Gen.road_polygons(result, Gen.ROAD_HALF_WIDTH + 0.1))
	var shops := PackedVector2Array()
	for item in city.buildings:
		if not item.kind in [Layout.HOUSE, Layout.APARTMENTS, &""]:
			shops.append(item.building.centroid)
	var weights: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	for asset: StringName in CHANCES:
		weights[0].append(CHANCES[asset][0])
		weights[1].append(CHANCES[asset][1])
	var placed: Array[Dictionary] = []
	for edge: FoundationRoadEdge in Gen._sorted(result.world.get_road_edges()):
		var rng := RandomNumberGenerator.new()
		rng.seed = FoundationSeed.derive(result.world.metadata.seed, StringName("city_street:%s" % edge.stable_id))
		var shelters := 0
		for index in range(edge.route_points.size() - 1):
			var a := Vector2(edge.route_points[index].x, edge.route_points[index].z)
			var b := Vector2(edge.route_points[index + 1].x, edge.route_points[index + 1].z)
			var along := (b - a).normalized()
			for sign: int in [-1, 1]:
				# Lamps alternate between the two sides.
				var slot := 0 if sign < 0 else 1
				var distance := CORNER
				while distance <= a.distance_to(b) - CORNER:
					var asset: StringName = &"street_lamp"
					var at := a + along * distance
					if slot % LAMP_EVERY != 0:
						at += along * rng.randf_range(-1.0, 1.0)
						var near_shop := Array(shops).any(func(shop: Vector2) -> bool: return shop.distance_to(at) < SHOP_REACH)
						asset = CHANCES.keys()[rng.rand_weighted(weights[int(near_shop)])]
					if asset == &"street_shelter" and shelters > 0:
						asset = &"street_bench"
					if asset != &"":
						var piece := _place(result, asset, at, along.orthogonal() * float(sign), blocked)
						if not piece.is_empty():
							piece["id"] = StringName("%s_%s_%d" % [edge.stable_id, asset, placed.size()])
							placed.append(piece)
							shelters += int(asset == &"street_shelter")
							blocked.append(Gen.box_corners_2d(piece["transform"], piece["size"], 0.8))
					slot += 1
					distance += SPACING
	return placed


## Ground that has to stay free: every open building's ramp and its walk from the street.
static func paths(city: RefCounted) -> Array[PackedVector2Array]:
	var polygons: Array[PackedVector2Array] = []
	for item in city.enterable():
		polygons.append(Gen.ramp_footprint(item.ramp, 1.5))
		var bottom := Vector2(item.ramp["bottom"].x, item.ramp["bottom"].z)
		var side: Vector2 = (item.street - bottom).normalized().orthogonal() * PATH_WIDTH * 0.5
		polygons.append(PackedVector2Array([bottom - side, item.street - side, item.street + side, bottom + side]))
	return polygons


## `outward` points away from the road. Returns an empty dictionary when the spot will not do.
static func _place(result: Gen.AreaResult, asset: StringName, at: Vector2, outward: Vector2, blocked: Array[PackedVector2Array]) -> Dictionary:
	var size: Vector3 = Kit.SIZES[asset]
	var behind := asset in BEHIND
	var offset := Gen.ROAD_HALF_WIDTH + (Gen.ROAD_VERGE + size.z * 0.5 + 0.15 if behind else 0.68)
	var spot := at + outward * offset
	var yaw := atan2(-outward.x, -outward.y)
	if asset == &"street_lamp":
		# The lamp's arm reaches along its own +x.
		yaw = atan2(outward.y, -outward.x)
	var frame := Transform3D(Basis(Vector3.UP, yaw), Vector3(spot.x, 0.0, spot.y))
	var outline := Gen.box_corners_2d(frame, size)
	var low := INF
	var high := -INF
	for point in outline:
		if not result.rect.has_point(point):
			return {}
		var height := Gen.terrain_height(result, point)
		low = minf(low, height)
		high = maxf(high, height)
	if high - low > STEEPEST:
		return {}
	for polygon in blocked:
		if not Geometry2D.intersect_polygons(outline, polygon).is_empty():
			return {}
	frame.origin.y = low + (0.0 if behind else SIDEWALK_RISE)
	return {"asset": asset, "transform": frame, "size": size, "id": &""}
