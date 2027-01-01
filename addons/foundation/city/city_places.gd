extends RefCounted

## Open places with a layout: a way in, paths or lanes, a middle, rows along them and tidy edges. Each one
## fills a rectangle seen from its entrance. `find()` cuts the ground a block has left over into such
## rectangles and gives every one a use that fits its size, its district and the way in.

const District = preload("res://addons/foundation/city/city_district.gd")
const Gen = preload("res://addons/foundation/world_to_chair/area_generator.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Region = preload("res://addons/foundation/city/city_region.gd")
const Roads = preload("res://addons/foundation/city/city_roads.gd")
const Site = preload("res://addons/foundation/city/city_site.gd")
const Ramparts = preload("res://addons/foundation/city/city_ramparts.gd")
const Surface := FoundationTerrainSurface.Type

const PAVING := "ground_paving"
const BRICK := "ground_brick_paving"
const COBBLE := "ground_cobble"
const GRAVEL := "ground_gravel"
const SOIL := "ground_soil"
const GRASS := "ground_grass"
const ASPHALT := "ground_asphalt"
const CONCRETE := "ground_concrete"
const PAINT := Color(0.9, 0.9, 0.86)

## Which way a piece looks, seen from the entrance: out to it, away from it, left or right.
const OUT := Vector2(0, -1)
const IN := Vector2(0, 1)
const LEFT := Vector2(-1, 0)
const RIGHT := Vector2(1, 0)

## What the ground between plots can become: least width and depth, whether vehicles must get in, how many
## a tile has, and what it is called.
const USES := {
	&"lot": {"size": Vector2(18.4, 14), "road": true, "most": 3, "name": "Car park"},
	&"park": {"size": Vector2(20, 20), "most": 3, "name": "Park"},
	&"garden": {"size": Vector2(8, 8), "most": 9, "name": "Garden"},
	&"playground": {"size": Vector2(12, 11), "most": 2, "name": "Playground"},
	&"court": {"size": Vector2(13, 11), "most": 1, "name": "Ball court"},
	&"allotments": {"size": Vector2(11, 11), "most": 2, "name": "Allotments"},
	&"storage": {"size": Vector2(15, 13), "road": true, "most": 3, "name": "Storage yard"},
	&"boats": {"size": Vector2(14, 12), "road": true, "most": 2, "name": "Boat yard"},
	&"service": {"size": Vector2(7, 7), "road": true, "most": 3, "name": "Service yard"},
	&"shanty": {"size": Vector2(14, 13), "most": 9, "name": "Shacks"},
	&"trailers": {"size": Vector2(17, 14), "road": true, "most": 6, "name": "Trailer park"},
	&"ruins": {"size": Vector2(12, 12), "most": 2, "name": "Empty lot"},
	&"wagons": {"size": Vector2(12, 11), "most": 2, "name": "Wagon yard"},
	&"market": {"size": Vector2(15, 17), "most": 1, "name": "Market place"},
	&"pool": {"size": Vector2(17, 16), "most": 1, "name": "Pool"},
	&"motor_pool": {"size": Vector2(24, 24), "road": true, "most": 4, "name": "Motor pool"},
	&"camp": {"size": Vector2(13, 13), "most": 4, "name": "Camp"},
	&"grove": {"size": Vector2(4, 4), "most": 99, "name": ""},
}
## Places that so many people come to that the ground near them is for their cars.
const CROWDS: Array[StringName] = [&"stadium", &"arena"]
## In periods without cars.
const INSTEAD := {&"lot": &"wagons", &"court": &"garden", &"playground": &"garden", &"storage": &"wagons", &"service": &"garden", &"pool": &"garden", &"trailers": &"camp", &"motor_pool": &"wagons"}
## Rectangles smaller than this stay bare ground.
const LEAST := 4.0


## One place, in its own measures: x to the right along the front, y inwards from it.
class Yard:
	var site: Site
	var front: Dictionary
	var w: float
	var d: float
	## Where the way in meets the front.
	var entry: float
	var rng: RandomNumberGenerator
	## Nothing stands outside of it. Empty for the whole rectangle.
	var inside: PackedVector2Array

	func _init(site_: Site, front_: Dictionary, rng_: RandomNumberGenerator, inside_ := PackedVector2Array()) -> void:
		site = site_
		front = front_
		w = front["width"]
		d = front["depth"]
		entry = front.get("entry", w * 0.5)
		rng = rng_
		inside = inside_

	func at(x: float, y: float) -> Vector2:
		return front["a"] + front["along"] * x + front["in"] * y

	func way(look: Vector2) -> Vector2:
		return front["along"] * look.x + front["in"] * look.y

	func quad(x0: float, x1: float, y0: float, y1: float) -> PackedVector2Array:
		return PackedVector2Array([at(x0, y0), at(x1, y0), at(x1, y1), at(x0, y1)])

	func cover(surface: String) -> void:
		paint(0.0, w, 0.0, d, surface, 0.03)

	func paint(x0: float, x1: float, y0: float, y1: float, surface: String, lift := 0.05, color := Color.WHITE) -> void:
		for part in ([quad(x0, x1, y0, y1)] as Array[PackedVector2Array]) if inside.is_empty() else Geometry2D.intersect_polygons(quad(x0, x1, y0, y1), inside):
			site.paint(part, color, lift, surface)

	func line(a: Vector2, b: Vector2, width := 0.1) -> void:
		var side := (b - a).normalized().orthogonal() * width * 0.5
		site.paint(PackedVector2Array([at(a.x - side.x, a.y - side.y), at(b.x - side.x, b.y - side.y), at(b.x + side.x, b.y + side.y), at(a.x + side.x, a.y + side.y)]), PAINT, 0.08)

	func disc(x: float, y: float, radius: float, surface: String, lift := 0.06) -> void:
		var out := PackedVector2Array()
		for step in 20:
			out.append(at(x, y) + Vector2.from_angle(TAU * step / 20.0) * radius)
		site.paint(out, Color.WHITE, lift, surface)

	## A path of a surface that stays free.
	func path(x0: float, x1: float, y0: float, y1: float, surface: String) -> void:
		paint(x0, x1, y0, y1, surface)
		keep(x0, x1, y0, y1)

	func keep(x0: float, x1: float, y0: float, y1: float) -> void:
		site.block(quad(x0, x1, y0, y1))

	func size(type: StringName) -> Vector3:
		return Kit.SIZES.get(Kit.one_of(type, 0, site.age, site.style), Vector3.ZERO)

	func put(type: StringName, x: float, y: float, look := OUT, room := 0.1, scale := 1.0) -> bool:
		var spot := at(x, y)
		if not inside.is_empty() and not Geometry2D.is_point_in_polygon(spot, inside):
			return false
		return site.put(type, spot, way(look), Vector3.ONE * scale, room)

	## The first of some spots, given as x, y and the way to look, that has room.
	func one(type: StringName, spots: Array, room := 0.1) -> bool:
		for spot: Array in spots:
			if put(type, spot[0], spot[1], spot[2], room):
				return true
		return false

	## Pieces of one kind at even distances of at least `step`, from end to end of a line.
	func row(type: StringName, a: Vector2, b: Vector2, step: float, look := OUT, room := 0.05, scale := 1.0) -> int:
		var gaps := int(a.distance_to(b) / step + 0.01)
		var stood := 0
		for index in gaps + 1:
			var spot := a.lerp(b, float(index) / gaps) if gaps > 0 else (a + b) * 0.5
			stood += int(put(type, spot.x, spot.y, look, room, scale))
		return stood

	func ring(type: StringName, x: float, y: float, radius: float, count: int, turn := 0.5, inward := true, room := 0.1) -> int:
		var stood := 0
		for index in count:
			var out := Vector2.from_angle(TAU * (index + turn) / count)
			stood += int(put(type, x + out.x * radius, y + out.y * radius, -out if inward else out, room))
		return stood

	## Fence or hedge along the edge with a gap `gap` wide at the way in. `sides` are left, back, right and front.
	func fence(type: StringName, gap := 3.0, inset := 0.35, sides := "lbrf") -> void:
		if gap > 0.0:
			keep(entry - gap * 0.5, entry + gap * 0.5, -0.5, 1.2)
		var corners := {"l": [Vector2(inset, inset), Vector2(inset, d - inset)], "b": [Vector2(inset, d - inset), Vector2(w - inset, d - inset)],
			"r": [Vector2(w - inset, d - inset), Vector2(w - inset, inset)], "f": [Vector2(w - inset, inset), Vector2(inset, inset)]}
		var asset := Kit.one_of(type, site.city.street.size(), site.age, site.style)
		if asset.is_empty():
			return
		var wide: float = Kit.SIZES[asset].x
		for side in sides:
			var a: Vector2 = corners[side][0]
			var b: Vector2 = corners[side][1]
			var along := (b - a).normalized()
			var parts: Array = [[a, b]]
			if side == "f" and gap > 0.0:
				parts = [[a, Vector2(entry + gap * 0.5, inset)], [Vector2(entry - gap * 0.5, inset), b]]
			for part: Array in parts:
				var length: float = (part[1] - part[0] as Vector2).dot(along)
				var count := roundi(length / wide)
				for index in count:
					var spot: Vector2 = part[0] + along * length * (index + 0.5) / count
					if inside.is_empty() or Geometry2D.is_point_in_polygon(at(spot.x, spot.y), inside):
						site.put(asset, at(spot.x, spot.y), way(Vector2(along.y, -along.x)), Vector3(length / count / wide, 1.0, 1.0), -0.02)


# --- Finding room

## Everything of a tile's blocks that no building and no place has: gardens grow into it first, where homes have
## gardens, and what is left becomes more of `plots`.
## Only `inner` streets lead to them.
static func find(result: Gen.AreaResult, streets: Array[Dictionary], inner: Array[Dictionary], plots: Array[Dictionary], zone: StringName, district: StringName) -> void:
	var uses: Array = District.level().get("open", District.DISTRICTS[district]["open"])
	var taken: Array[PackedVector2Array] = Roads.corridors(streets)
	taken.append_array(result.get_meta(&"walls", []))
	for plot in plots:
		taken.append(plot["polygon"])
	taken.append_array(_waters(result))
	var homes := {}
	for building in result.world.get_buildings():
		homes[building.parent_id] = building
	var parcels: Array[FoundationParcelRecord] = []
	parcels.assign(Gen._sorted(result.world.get_parcels()).filter(func(parcel: FoundationParcelRecord) -> bool: return homes.has(parcel.stable_id)))
	var sites: Dictionary = result.get_meta(&"sites", {})
	var counts := {}
	for plot in plots:
		var kind: StringName = plot.get("scene", plot["kind"])
		counts[kind] = counts.get(kind, 0) + 1
	# Car parks there may be beside a stadium on top of the others.
	var beside := 3 if District.level()["motor"] else 0
	if zone in [Region.COMMERCIAL, Region.ADMINISTRATIVE] or district in [&"condo", &"projects"]:
		_share_backs(result, parcels, homes)
	for block in Gen._sorted(result.world.get_blocks()):
		var axis := _longest(block.outer_boundary)
		var here := parcels.filter(func(parcel: FoundationParcelRecord) -> bool: return parcel.world_bounds.intersects(block.world_bounds))
		var rooms: Array[Dictionary] = []
		for attempt in 3:
			var built: Array[PackedVector2Array] = []
			for parcel: FoundationParcelRecord in here:
				built.append(parcel.boundary)
			var open := Roads.without([block.outer_boundary], taken + built)
			if zone == Region.RESIDENTIAL and not district in [&"condo", &"projects"]:
				open = _grow(result, here.filter(func(parcel: FoundationParcelRecord) -> bool: return not sites.has(parcel.stable_id)), open)
			rooms = _reached(rectangles(open, axis), inner)
			# A large yard that nobody can get to costs the smallest building beside it.
			var shut: Array = rooms.filter(func(room: Dictionary) -> bool: return not room["open"] and room["size"].x * room["size"].y > 420.0)
			var gate: FoundationParcelRecord = null
			if attempt < 2 and not shut.is_empty() and parcels.size() > 8:
				for parcel: FoundationParcelRecord in here:
					var building: FoundationBuildingRecord = homes[parcel.stable_id]
					if building.has_meta(&"need") or building.has_meta(&"farm") or building.has_meta(&"church") or building.has_meta(&"party") or parcel.frontage_references.is_empty() or (gate != null and building.gross_floor_area >= homes[gate.stable_id].gross_floor_area):
						continue
					if not Geometry2D.intersect_polygons(_outline(shut[0], 1.6), parcel.boundary).is_empty():
						gate = parcel
			if gate == null:
				break
			result.world.unregister_record(homes[gate.stable_id].stable_id)
			here.erase(gate)
			parcels.erase(gate)
		for room in rooms:
			var size := Vector2(room["front"]["width"], room["front"]["depth"])
			if beside > 0 and room["road"] and not room.has("lane") and size.x >= USES[&"lot"]["size"].x and size.y >= USES[&"lot"]["size"].y \
					and plots.any(func(plot: Dictionary) -> bool: return plot.get("scene", &"") in CROWDS and plot["front"]["a"].distance_to(room["front"]["a"]) < 110.0):
				beside -= 1
				_choose(room, plots, [&"lot"], {})
			else:
				_choose(room, plots, uses, counts)


## Banks and water nobody builds on.
static func _waters(result: Gen.AreaResult) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var region: Region = result.get_meta(&"region")
	var tile := Region.tile_at(result.rect.get_center())
	if region.has_river(tile):
		var from := region.river_start(tile)
		for step in 4:
			var a := from + step * Region.STEP
			var b := a + Region.STEP
			out.append(PackedVector2Array([region.river_point(a, -Region.BANK), region.river_point(b, -Region.BANK), region.river_point(b, Region.BANK), region.river_point(a, Region.BANK)]))
	return out


## The front of a plot: [one end, along it, into the plot], or nothing where it touches no street.
static func _frame(parcel: FoundationParcelRecord) -> Array[Vector2]:
	if parcel.frontage_references.is_empty():
		return []
	var side := parcel.frontage_references[maxi(parcel.primary_frontage_index, 0)].parcel_boundary_segment_index
	var a := parcel.boundary[side]
	var along := (parcel.boundary[(side + 1) % parcel.boundary.size()] - a).normalized()
	var into := along.orthogonal()
	return [a, along, -into if (parcel.centroid - a).dot(into) < 0.0 else into]


## Where houses stand wall to wall, what lies far behind them belongs to the whole block.
static func _share_backs(result: Gen.AreaResult, parcels: Array[FoundationParcelRecord], homes: Dictionary) -> void:
	for parcel in parcels:
		var building: FoundationBuildingRecord = homes[parcel.stable_id]
		var frame := _frame(parcel)
		if frame.is_empty() or building.has_meta(&"need") or building.has_meta(&"church"):
			continue
		var back := 0.0
		var deep := 0.0
		for point in building.footprint:
			back = maxf(back, (point - frame[0]).dot(frame[2]))
		for point in parcel.boundary:
			deep = maxf(deep, (point - frame[0]).dot(frame[2]))
		if deep - back < 6.5:
			continue
		var kept := Geometry2D.intersect_polygons(parcel.boundary, PackedVector2Array([frame[0] - frame[1] * 200.0 - frame[2] * 50.0, frame[0] + frame[1] * 200.0 - frame[2] * 50.0,
			frame[0] + frame[1] * 200.0 + frame[2] * (back + 2.5), frame[0] - frame[1] * 200.0 + frame[2] * (back + 2.5)]))
		if kept.size() == 1 and Geometry2D.clip_polygons(building.footprint, kept[0]).is_empty():
			_set_boundary(result, parcel, Roads._tidy(kept[0]))


## Plots with a home take the open ground behind them, a few metres each in turn. Returns what stays open.
static func _grow(result: Gen.AreaResult, parcels: Array, open: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	for turn in 6:
		for parcel: FoundationParcelRecord in parcels:
			var frame := _frame(parcel)
			if frame.is_empty():
				continue
			var near := parcel.world_bounds.grow(5.0)
			if not open.any(func(part: PackedVector2Array) -> bool: return near.intersects(FoundationBlockRecord._bounds_for_boundary(part))):
				continue
			var a := frame[0]
			var along := frame[1]
			var into := frame[2]
			var span := Vector2(INF, -INF)
			var deep := 0.0
			for point in parcel.boundary:
				deep = maxf(deep, (point - a).dot(into))
			for point in parcel.boundary:
				# As wide as its back, where the sides of a plot are not square to the street.
				if (point - a).dot(into) > deep - 1.0:
					span = Vector2(minf(span.x, (point - a).dot(along)), maxf(span.y, (point - a).dot(along)))
			if span.y - span.x < 5.0 or deep > 46.0:
				continue
			var more := PackedVector2Array([a + along * span.x + into * (deep - 0.6), a + along * span.y + into * (deep - 0.6), a + along * span.y + into * (deep + 4.0), a + along * span.x + into * (deep + 4.0)])
			for index in open.size():
				var gained := Geometry2D.intersect_polygons(more, open[index])
				if gained.size() != 1 or absf(FoundationBlockRecord._signed_area(gained[0])) < (span.y - span.x) * 2.5:
					continue
				var whole := Geometry2D.merge_polygons(parcel.boundary, Geometry2D.offset_polygon(gained[0], 0.02, Geometry2D.JOIN_MITER)[0])
				if whole.size() != 1:
					continue
				var kept := Roads._tidy(whole[0])
				open = Roads.without(open, [kept])
				_set_boundary(result, parcel, kept)
				break
	return open


static func _set_boundary(result: Gen.AreaResult, parcel: FoundationParcelRecord, boundary: PackedVector2Array) -> void:
	var old := parcel.boundary
	result.world.unregister_record(parcel.stable_id)
	for reference in parcel.frontage_references:
		var middle := (old[reference.parcel_boundary_segment_index] + old[(reference.parcel_boundary_segment_index + 1) % old.size()]) * 0.5
		var best := INF
		for index in boundary.size():
			var distance := Geometry2D.get_closest_point_to_segment(middle, boundary[index], boundary[(index + 1) % boundary.size()]).distance_to(middle)
			if distance < best:
				best = distance
				reference.parcel_boundary_segment_index = index
	parcel.set_boundary(boundary)
	result.world.register_record(parcel)


static func _longest(outline: PackedVector2Array) -> Vector2:
	var best := Vector2.ZERO
	for index in outline.size():
		var side := outline[(index + 1) % outline.size()] - outline[index]
		if side.length_squared() > best.length_squared() + 0.01:
			best = side
	return best.normalized()


## The largest rectangles along an axis that fit into some polygons without overlapping, largest first:
## {"at", "axis", "size"}. Works on a grid of one metre.
static func rectangles(polygons: Array[PackedVector2Array], axis: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var turn := Transform2D(axis, -axis.orthogonal(), Vector2.ZERO)
	for polygon in polygons:
		var local: PackedVector2Array = turn.affine_inverse() * polygon
		var bounds := FoundationBlockRecord._bounds_for_boundary(local)
		var wide := int(bounds.size.x)
		var deep := int(bounds.size.y)
		if minf(wide, deep) < LEAST:
			continue
		var origin := bounds.position + (bounds.size - Vector2(wide, deep)) * 0.5
		var corners: Array[PackedByteArray] = []
		for y in deep + 1:
			var line := PackedByteArray()
			line.resize(wide + 1)
			for part in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([origin + Vector2(-1.0, y), origin + Vector2(wide + 1.0, y)]), local):
				for x in range(maxi(0, ceili(minf(part[0].x, part[-1].x) - origin.x - 0.02)), mini(wide, floori(maxf(part[0].x, part[-1].x) - origin.x + 0.02)) + 1):
					line[x] = 1
			corners.append(line)
		var free: Array[PackedByteArray] = []
		for y in deep:
			var line := PackedByteArray()
			line.resize(wide)
			for x in wide:
				line[x] = corners[y][x] & corners[y][x + 1] & corners[y + 1][x] & corners[y + 1][x + 1]
			free.append(line)
		for number in 7:
			var best := Rect2i()
			var most := 0.0
			var high := PackedInt32Array()
			high.resize(wide + 1)
			for y in deep:
				var open: Array[Vector2i] = []
				for x in wide + 1:
					high[x] = high[x] + 1 if x < wide and free[y][x] else 0
					var start := x
					while not open.is_empty() and open[-1].y > high[x]:
						var bar: Vector2i = open.pop_back()
						start = bar.x
						var narrow := mini(x - bar.x, bar.y)
						# Rather square than long.
						var worth := float(narrow * mini(maxi(x - bar.x, bar.y), narrow * 3))
						if narrow >= LEAST and worth > most:
							most = worth
							best = Rect2i(bar.x, y - bar.y + 1, x - bar.x, bar.y)
					if high[x] > 0 and (open.is_empty() or open[-1].y < high[x]):
						open.append(Vector2i(start, high[x]))
			if most == 0.0:
				break
			for y in range(best.position.y, best.end.y):
				for x in range(best.position.x, best.end.x):
					free[y][x] = 0
			var parts := Vector2i(ceili(best.size.x / 58.0), ceili(best.size.y / 58.0))
			var size := Vector2(best.size) / Vector2(parts)
			for index in parts.x * parts.y:
				out.append({"at": turn * (origin + Vector2(best.position) + size * Vector2(index % parts.x, index / parts.x)), "axis": axis, "size": size})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["size"].x * a["size"].y > b["size"].x * b["size"].y)
	return out


static func _outline(room: Dictionary, more := 0.0) -> PackedVector2Array:
	var u: Vector2 = room["axis"]
	var v := -u.orthogonal()
	var a: Vector2 = room["at"] - (u + v) * more
	var size: Vector2 = room["size"] + Vector2.ONE * more * 2.0
	return PackedVector2Array([a, a + u * size.x, a + u * size.x + v * size.y, a + v * size.y])


## The room seen from one of its sides.
static func _seen(room: Dictionary, side: int) -> Dictionary:
	var u: Vector2 = room["axis"]
	var v := -u.orthogonal()
	var size: Vector2 = room["size"]
	match side:
		0: return {"a": room["at"], "along": u, "in": v, "width": size.x, "depth": size.y}
		1: return {"a": room["at"] + v * size.y, "along": u, "in": -v, "width": size.x, "depth": size.y}
		2: return {"a": room["at"], "along": v, "in": u, "width": size.y, "depth": size.x}
	return {"a": room["at"] + u * size.x, "along": v, "in": -u, "width": size.y, "depth": size.x}


## Gives every rectangle its "front": the widest side on a street, or the side with a lane from one that has a
## street. The lane is cut off that one. "open" says whether anybody can get in, "road" whether vehicles can.
static func _reached(rooms: Array[Dictionary], streets: Array[Dictionary]) -> Array[Dictionary]:
	for room in rooms:
		var best := 0.0
		room["open"] = false
		room["road"] = false
		for side in 4:
			var front := _seen(room, side)
			var gaps := [0.2, 0.5, 0.8].map(func(share: float) -> float: return Roads.reach(streets, front["a"] + front["along"] * front["width"] * share, -front["in"]))
			var walked := Roads.nearest(streets, front["a"] + front["along"] * front["width"] * 0.5 - front["in"] * 1.5)
			var foot: bool = not walked.is_empty() and walked.get("kind") == &"path" and Geometry2D.get_closest_point_to_segment(front["a"] + front["along"] * front["width"] * 0.5, walked["a"], walked["b"]).distance_to(front["a"] + front["along"] * front["width"] * 0.5) < 3.0
			if (gaps.max() < 8.0 or foot) and front["width"] > best:
				best = front["width"]
				front["gap"] = gaps[1] if gaps.max() < 8.0 else 12.0
				room["front"] = front
				room["open"] = true
				room["road"] = gaps.max() < 8.0
	var out: Array[Dictionary] = []
	out.assign(rooms)
	for room in rooms:
		if room["open"]:
			continue
		for other in rooms:
			if not other["open"] or other.has("lane") or other.get("through", false) or room["open"]:
				continue
			for side in 4:
				var front := _seen(room, side)
				# How much of the other lies right outside of this side, as seen along it.
				var span := Vector2(INF, -INF)
				var near := INF
				for point in _outline(other):
					var x: float = (point - front["a"] as Vector2).dot(front["along"])
					span = Vector2(minf(span.x, x), maxf(span.y, x))
					near = minf(near, -(point - front["a"] as Vector2).dot(front["in"]))
				var shared := Vector2(maxf(span.x, 0.0), minf(span.y, front["width"]))
				if near < -0.5 or near > 2.5 or shared.y - shared.x < 6.0:
					continue
				var straight: bool = other["front"]["in"].dot(front["in"]) > 0.9
				if not straight:
					continue
				# Along the edge of the other, which keeps the rest, where the street has not ended yet.
				var way: Dictionary = other["front"]
				var edges := [shared.x + 2.75, shared.y - 2.75]
				if shared.x - span.x >= span.y - shared.y:
					edges.reverse()
				edges = edges.filter(func(at: float) -> bool: return not other["road"] or Roads.reach(streets, front["a"] + front["along"] * at - front["in"] * (way["depth"] + near), -front["in"]) < 8.0)
				if edges.is_empty():
					continue
				var x: float = edges[0]
				var from: Vector2 = front["a"] + front["along"] * x
				var lane := {"a": from - front["along"] * 2.75 - front["in"] * (way["depth"] + near), "along": front["along"], "in": front["in"], "width": 5.5, "depth": way["depth"] + near, "gap": way["gap"]}
				var place: float = (from - way["a"] as Vector2).dot(way["along"])
				other["through"] = true
				out.append({"lane": true, "front": lane, "open": true, "road": other["road"], "size": Vector2(5.5, lane["depth"])})
				if place < way["width"] * 0.5:
					way["a"] += way["along"] * (place + 2.75)
					way["width"] -= place + 2.75
				else:
					way["width"] = place - 2.75
				front["entry"] = x
				front["gap"] = 0.0
				room["front"] = front
				room["open"] = true
				room["road"] = other["road"]
				break
	for room in out:
		if not room.has("front"):
			room["front"] = _seen(room, 0 if room["size"].x > room["size"].y else 2)
			room["front"]["gap"] = 12.0
			room["front"]["shut"] = true
	return out


static func _choose(room: Dictionary, plots: Array[Dictionary], uses: Array, counts: Dictionary) -> void:
	var front: Dictionary = room["front"]
	var size := Vector2(front["width"], front["depth"])
	if minf(size.x, size.y) < 3.0:
		return
	var motor: bool = District.level()["motor"]
	var best := &"grove"
	if room.has("lane"):
		best = &"lane"
	else:
		var least := INF
		for index in uses.size():
			var use: StringName = uses[index] if motor else INSTEAD.get(uses[index], uses[index])
			var facts: Dictionary = USES[use]
			var fits: bool = size.x >= facts["size"].x and size.y >= facts["size"].y
			# A place of its own for each thing, before there are two of one.
			var cost: float = index + counts.get(use, 0) * uses.size() * 0.75
			if fits and (room["road"] or not facts.get("road", false)) and counts.get(use, 0) < facts["most"] and cost < least:
				least = cost
				best = use
	if best == &"grove" and (minf(size.x, size.y) < 5.0 or size.x * size.y < 45.0):
		return
	counts[best] = counts.get(best, 0) + 1
	plots.append({"kind": best, "polygon": PackedVector2Array([front["a"], front["a"] + front["along"] * size.x, front["a"] + front["along"] * size.x + front["in"] * size.y, front["a"] + front["in"] * size.y]),
		"front": front, "road": room["road"], "name": "" if best == &"lane" else USES[best]["name"]})


# --- Walls

## A fence or wall all round a tile, along the pavements of its avenues, with an open gate where a street leaves.
static func enclose(site: Site, type: StringName) -> void:
	var rect := site.ground.rect
	var age: StringName = site.age
	var asset := Kit.one_of(type, hash(Vector2i(rect.position)), age)
	if asset.is_empty():
		return
	var family: String = Kit.PIECES[asset].get("family", "")
	var gate := Kit.member(family, "base_gate_frame" if type == &"base_fence" else "estate_gate_frame", 0, age)
	var pier := Kit.member(family, "estate_wall_pier", 0, age)
	var avenues: Array[Dictionary] = site.city.lines.filter(func(street: Dictionary) -> bool: return street["avenue"])
	var blocked: Array[PackedVector2Array] = []
	for street in avenues:
		blocked.append(Roads.strip(street, Roads.corridor(street)))
	for circle in Roads.circles(avenues).filter(func(circle: Dictionary) -> bool: return not rect.grow(-20.0).has_point(circle["at"])):
		blocked.append(Region.circle(circle["at"], circle["radius"] + circle["walk"]))
	var inside := Roads.without([Roads.box(rect)] as Array[PackedVector2Array], blocked)
	inside.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool: return absf(FoundationBlockRecord._signed_area(a)) > absf(FoundationBlockRecord._signed_area(b)))
	var corner := Kit.member(family, "base_fence_corner", 0, age)
	var last := Vector2.ZERO
	# As close to the pavement as it can be, since houses stand a metre from there.
	var line := Roads._tidy(Geometry2D.offset_polygon(inside[0], -clampf(Kit.SIZES[asset].z * 0.5 + 0.005, 0.3, 0.6), Geometry2D.JOIN_MITER)[0])
	var wide: float = Kit.SIZES[asset].x
	var clear: float = Kit.anchor(gate, "door_right").x * 2.0 if not gate.is_empty() else 6.0
	for index in line.size():
		var a := line[index]
		var b := line[(index + 1) % line.size()]
		var along := (b - a).normalized()
		var out := along.orthogonal()
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + out * 0.3, line):
			out = -out
		if not corner.is_empty() and absf(out.dot(last)) < 0.3 and last != Vector2.ZERO:
			var facing := out if Vector2(out.y, -out.x).dot(last) > 0.0 else last
			_leaning(site, corner, a, a + along * 0.01, facing, 1.0)
		last = out
		var stops: Array[float] = [0.0]
		for street in site.city.lines:
			var crossing = Geometry2D.segment_intersects_segment(a, b, street["a"], street["b"])
			if street["avenue"] or crossing == null:
				continue
			var at: float = (crossing - a as Vector2).dot(along)
			# As wide as the road.
			var wider := maxf(1.0, (Roads.half(street) * 2.0 + 0.6) / clear)
			var gap: float = Kit.SIZES[gate].x * wider if not gate.is_empty() else clear * wider
			stops.append_array([at - gap * 0.5, at + gap * 0.5])
			_gate(site, gate, crossing, out, wider)
		stops.append(a.distance_to(b))
		stops.sort()
		for run in range(0, stops.size(), 2):
			var length := stops[run + 1] - stops[run]
			var count := maxi(1, roundi(length / wide))
			if length < 0.5:
				continue
			for step in count:
				var from := a + along * (stops[run] + length * step / count)
				var to := a + along * (stops[run] + length * (step + 1) / count)
				_leaning(site, asset, from, to, out, length / count / wide)
				if not pier.is_empty():
					_leaning(site, pier, from - along * 0.01, from + along * 0.01, out, 1.0)


## The part of the town wall that runs through a tile.
static func raise_wall(site: Site, region: Region) -> void:
	for piece in Ramparts.stand(region.ramparts, region.make, site.ground.rect, func(spot: Vector2) -> float: return site.height(spot)):
		_raise(site, piece)


## A piece of wall between two points that follows the slope of the ground.
static func _leaning(site: Site, asset: StringName, a: Vector2, b: Vector2, out: Vector2, stretch: float) -> void:
	var at := (a + b) * 0.5
	var basis := Basis(Vector3.UP, atan2(out.x, out.y))
	var side := Vector2(basis.x.x, basis.x.z)
	var half := a.distance_to(b) * 0.5
	basis.x.y = (site.height(at + side * half) - site.height(at - side * half)) / maxf(half * 2.0, 1.0)
	var size: Vector3 = Kit.SIZES[asset] * Vector3(stretch, 1.0, 1.0)
	var frame := Transform3D(basis, Vector3(at.x, (site.height(at + side * half) + site.height(at - side * half)) * 0.5 - 0.06, at.y))
	site.city.street.append({"asset": asset, "transform": frame, "scale": Vector3(stretch, 1.0, 1.0), "size": size, "id": StringName("out_%d_%s" % [site.city.street.size(), asset])})
	site.block(Gen.box_corners_2d(Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), frame.origin).translated_local(Kit.center(asset) * Vector3(stretch, 1.0, 1.0)), size, -0.02))


## Stands open: its leaves are swung inwards.
static func _gate(site: Site, frame_asset: StringName, at: Vector2, out: Vector2, wider: float) -> void:
	if frame_asset.is_empty():
		return
	var frame := Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), Vector3(at.x, site.height(at), at.y))
	var parts := [[frame_asset, frame]]
	for side: Array in [["_leaf", "hinge", 0.47], ["_leaf_right", "hinge_right", -0.47]]:
		var leaf := StringName(String(frame_asset).replace("_frame", side[0]))
		if Kit.SIZES.has(leaf):
			parts.append([leaf, frame * Transform3D(Basis(Vector3.UP, side[2] * PI), Kit.anchor(frame_asset, side[1]) * Vector3(wider, 1.0, 1.0))])
	for part: Array in parts:
		var around: Array = [Kit.PIECES[part[0]]["min"], Kit.PIECES[part[0]]["max"]]
		var swung := Gen.box_corners_2d((part[1] as Transform3D).translated_local(Vector3((around[0][0] + around[1][0]) * 0.5 * wider, 0.0, 0.0)), Kit.SIZES[part[0]] * Vector3(wider, 1.0, 1.0))
		# No leaf opens onto the steps of a house.
		if part[0] != frame_asset and not site.is_free(swung, 1):
			continue
		site.city.street.append({"asset": part[0], "transform": part[1], "scale": Vector3(wider, 1.0, 1.0), "size": Kit.SIZES[part[0]] * Vector3(wider, 1.0, 1.0), "id": StringName("out_%d_%s" % [site.city.street.size(), part[0]])})
		if part[0] != frame_asset:
			site.block(swung)
	site.block(Gen.box_corners_2d(frame, Vector3(Kit.SIZES[frame_asset].x * wider, 1.0, 3.0)))
	# Its wings may reach further.
	site.block(Gen.box_corners_2d(frame.translated_local(Kit.center(frame_asset)), Kit.SIZES[frame_asset] * Vector3(wider, 1.0, 1.0)))


## Fruit trees in rows with a cart between them.
static func _orchard(y: Yard) -> void:
	y.cover(GRASS)
	y.keep(y.entry - 1.5, y.entry + 1.5, 0.0, y.d - 3.0)
	var rows := maxi(1, int((y.w - 5.0) / 5.2))
	for index in rows + 1:
		var x := 2.6 + (y.w - 5.2) * index / rows
		y.row(&"tree_round", Vector2(x, 3.2), Vector2(x, y.d - 3.0), 4.8)
	y.put(&"wagon", y.entry, y.d * 0.6, OUT, 0.0)
	y.put(&"hay", y.entry, y.d - 2.0)
	y.fence(&"fence_rail", 3.0)


## Grass behind a fence, with water and hay by the gate and a tree for shade.
static func _paddock(y: Yard) -> void:
	y.cover(GRASS)
	y.keep(y.entry - 1.5, y.entry + 1.5, 0.0, 5.0)
	y.put(&"trough", y.entry + 4.0, 2.4, OUT)
	y.row(&"hay", Vector2(y.entry - 7.5, 2.6), Vector2(y.entry - 3.0, 2.6), 2.2)
	y.put(&"tree_spreading", y.w * 0.72, y.d * 0.6)
	y.put(&"shed", 3.2, y.d - 3.0, OUT)
	for index in int(y.w * y.d / 40.0):
		y.put(&"grass_tuft_grass", y.rng.randf_range(1.5, y.w - 1.5), y.rng.randf_range(5.0, y.d - 1.5), OUT, 0.0)
	y.fence(&"fence_rail", 3.0)


# --- Layouts. `lay()` picks one by name; all of them work in any size from the least one in USES.

static func lay(site: Site, plot: Dictionary, name: StringName, rng: RandomNumberGenerator) -> bool:
	var y := Yard.new(site, plot["front"], rng, Geometry2D.offset_polygon(plot["polygon"], 0.05, Geometry2D.JOIN_MITER)[0])
	var before: int = site.city.surfaces.size()
	match name:
		&"lane": _lane(y, plot)
		&"garden": _garden(y)
		&"park": _park(y, plot)
		&"playground": _playground(y)
		&"court": _court(y)
		&"allotments": _allotments(y)
		&"service": _service(y)
		&"storage", &"works": _storage(y, plot)
		&"farm": _farmstead(y, plot)
		&"cemetery", &"churchyard": _graves(y, name)
		&"castle": _castle(y)
		&"boats", &"harbour": _boats(y, plot)
		&"shanty": _shanty(y)
		&"trailers": _trailers(y)
		&"ruins": _ruins(y)
		&"grove": _grove(y)
		&"orchard": _orchard(y)
		&"paddock": _paddock(y)
		&"wagons", &"main_street", &"stable": _wagons(y, plot)
		&"market": _market(y)
		&"plaza", &"old_square", &"civic": _square(y, name)
		&"strip": _fair(y)
		&"base", &"motor_pool": _base(y, plot)
		&"pool", &"beach": _pool(y)
		&"village", &"camp": _camp(y)
		&"wastes": _refuge(y)
		&"sports": _sports(y)
		&"stadium": _stadium(y, 6, 3)
		&"arena": _stadium(y, 3, 2)
		&"back_street": _back_street(y, plot)
		&"skyport": _skyport(y)
		_: return false
	if site.city.surfaces.size() == before and name != &"grove":
		var soft: bool = name in [&"cemetery", &"churchyard", &"farm", &"orchard", &"paddock", &"trailers", &"garden", &"park", &"playground", &"allotments", &"grove", &"pool", &"beach", &"sports", &"camp", &"village", &"shanty"]
		site.city.surfaces.append([plot["polygon"], Surface.GRASS if soft else Surface.GRAVEL])
	return true


## A drive over the pavement, up to `to` metres into the place, with a dropped kerb.
static func _drive(y: Yard, plot: Dictionary, x: float, wide: float, to: float, surface: String) -> void:
	var from := 0.0
	if y.front.get("gap", 0.0) > 0.05 and y.front["gap"] < 12.0:
		from = _mouth(y.site, y.front, x, wide)
	y.site.paint(y.quad(x - wide * 0.5, x + wide * 0.5, from, to), Color.WHITE, 0.1, surface)
	y.keep(x - wide * 0.5, x + wide * 0.5, minf(from, -0.5), to)


## Where a drive over the pavement starts at the back of its dropped kerb, which it gets here.
static func _mouth(site: Site, front: Dictionary, x: float, wide: float) -> float:
	var at: Vector2 = front["a"] + front["along"] * x
	var gap := minf(Roads.reach(site.city.lines, at, -front["in"]), front["gap"] + 4.0)
	site.city.drops.append({"at": at - front["in"] * gap, "out": front["in"], "half": wide * 0.5})
	return -gap + (Roads.KERB + Roads.SLOPE if Roads.step(site.ground) > 0.0 else 0.05)


## Between two buildings to what lies behind them.
static func _lane(y: Yard, plot: Dictionary) -> void:
	var motor: bool = District.level()["motor"] and plot["road"]
	y.site.paint(y.quad(0.0, y.w, 0.0, y.d), Color.WHITE, 0.04, GRAVEL if not motor else CONCRETE)
	_drive(y, plot, y.w * 0.5, 4.2 if motor else 2.4, y.d, ASPHALT if motor else SOIL)
	y.put(&"utility_box", 0.4, 5.0, RIGHT, 0.0)


## A seat among flowers at the end of a short path.
static func _garden(y: Yard) -> void:
	var path: String = [GRAVEL, BRICK, PAVING][y.rng.randi_range(0, 2)]
	var round := minf(y.w, y.d) * 0.24
	var cy := y.d * 0.55
	y.paint(y.entry - 0.8, y.entry + 0.8, -0.1, cy, path)
	y.disc(y.w * 0.5, cy, round, path)
	if absf(y.entry - y.w * 0.5) > 1.0:
		y.paint(minf(y.entry - 0.8, y.w * 0.5), maxf(y.entry + 0.8, y.w * 0.5), cy - 0.8, cy + 0.8, path)
	y.put([&"fountain", &"tree_spreading", &"flower_bed_kerb"][y.rng.randi_range(0, 2)] if round > 3.0 else &"tree_round", y.w * 0.5, cy, OUT, 0.0, 0.9)
	y.keep(y.entry - 0.8, y.entry + 0.8, 0.0, cy - round * 0.4)
	y.ring(&"park_bench", y.w * 0.5, cy, round - 0.45, 3 if round > 2.4 else 1, 0.75 if round > 2.4 else 0.25, true, 0.0)
	y.put(&"litter_bin", y.entry + 1.3, 0.9)
	y.put(&"street_lamp", y.entry - 1.3, minf(cy - round, 3.0), RIGHT, 0.0, 1.1)
	for side: float in [1.6, y.w - 1.6]:
		y.row(&"flower_bed_open", Vector2(side, 2.6), Vector2(side, y.d - 4.4), 4.2, RIGHT if side < y.w * 0.5 else LEFT)
	for corner in [Vector2(2.0, y.d - 2.0), Vector2(y.w - 2.0, y.d - 2.0)]:
		y.put(&"tree_columnar", corner.x, corner.y, OUT, 0.2, 0.9)
	y.row(&"shrub_ball", Vector2(4.4, y.d - 1.3), Vector2(y.w - 4.4, y.d - 1.3), 1.9)
	y.fence(&"hedge", 2.0)


## One of the large things that the period has for the middle of an open place this wide, seen from far away.
static func _landmark(y: Yard, types: Array[StringName], wide: float) -> StringName:
	var fit := types.filter(func(type: StringName) -> bool: return Kit.GROUPS.has(type) and Kit.GROUPS[type].all(func(asset: StringName) -> bool: return maxf(Kit.SIZES[asset].x, Kit.SIZES[asset].z) < wide * 0.4))
	return &"monument" if fit.is_empty() else fit[y.rng.randi_range(0, fit.size() - 1)]


## Paths to a middle, trees along the sides, and something to do on each of the four lawns.
static func _park(y: Yard, plot: Dictionary) -> void:
	var tile := Region.tile_at(y.at(0.0, 0.0))
	plot["name"] = ["Memorial Gardens", "Fountain Square", "Lime Tree Park", "Jubilee Gardens", "Rose Garden", "Orchard Green", "Mill Meadow", "Chestnut Park", "Founders' Green", "Lantern Park", "Swan Garden", "Willow Park"][posmod(tile.x * 5 + tile.y * 7 + int(plot.get("number", 0)), 12)]
	var path: String = [GRAVEL, BRICK, PAVING][y.rng.randi_range(0, 2)]
	var c := Vector2(y.w * 0.5, y.d * 0.5)
	var round := clampf(minf(y.w, y.d) * 0.17, 3.4, 7.0)
	y.paint(c.x - 1.2, c.x + 1.2, -0.1, y.d - 3.0, path)
	y.paint(3.0, y.w - 3.0, c.y - 1.0, c.y + 1.0, path)
	y.disc(c.x, c.y, round, path)
	y.put([&"fountain", &"monument"][y.rng.randi_range(0, 1)] if y.w < 44.0 else _landmark(y, [&"great_statue", &"observatory", &"tall_idol", &"giant_totem", &"stone_circle"], minf(y.w, y.d)), c.x, c.y, OUT, 0.3)
	y.keep(c.x - 1.2, c.x + 1.2, 0.0, c.y - round)
	y.ring(&"park_bench", c.x, c.y, round - 0.5, 4, 0.5, true, 0.0)
	y.ring(&"litter_bin", c.x, c.y, round - 0.3, 2, 0.35, true, 0.0)
	for side: float in [-1.0, 1.0]:
		y.row(&"street_lamp", Vector2(c.x + side * 1.7, 3.0), Vector2(c.x + side * 1.7, c.y - round - 1.0), 11.0, Vector2(-side, 0), 0.0, 1.1)
		y.row(&"park_bench", Vector2(c.x + side * 1.9, 6.0), Vector2(c.x + side * 1.9, c.y - round - 3.0), 9.0, Vector2(-side, 0), 0.0)
		y.row(&"park_bench", Vector2(c.x + side * (round + 4.0), c.y - 1.5), Vector2(c.x + side * (c.x - 5.0), c.y - 1.5), 9.0, IN, 0.0)
		y.row([&"tree_round", &"tree_spreading"][posmod(tile.x, 2)], Vector2(c.x + side * (c.x - 2.6), 3.0), Vector2(c.x + side * (c.x - 2.6), y.d - 3.0), 6.4, OUT, 0.2)
	y.keep(3.0, y.w - 3.0, c.y - 1.0, c.y + 1.0)
	y.keep(c.x - 1.2, c.x + 1.2, 0.0, y.d - 3.0)
	y.row(&"tree_columnar", Vector2(5.6, y.d - 2.4), Vector2(y.w - 5.6, y.d - 2.4), 5.4, OUT, 0.2)
	var lawns := [Vector2(c.x * 0.5 + 1.2, c.y * 0.5), Vector2(c.x * 1.5 - 1.2, c.y * 0.5), Vector2(c.x * 0.5 + 1.2, c.y * 1.5 - 0.8), Vector2(c.x * 1.5 - 1.2, c.y * 1.5 - 0.8)]
	var first := y.rng.randi_range(0, 3)
	for index in 4:
		var at: Vector2 = lawns[(index + first) % 4]
		match index:
			0:
				for step: Vector2 in [Vector2(-2.3, -1.9), Vector2(2.3, -1.9), Vector2(-2.3, 2.1), Vector2(2.3, 2.1)]:
					y.put([&"play_equipment_swings", &"play_equipment_slide", &"play_equipment_climber", &"play_equipment_seesaw"][posmod(int(step.x > 0) + int(step.y > 0) * 2, 4)], at.x + step.x, at.y + step.y, OUT, 0.3)
			1:
				y.put(&"pergola", at.x, at.y, OUT, 0.3)
				for side: float in [-3.2, 3.2]:
					y.put(&"picnic_table", at.x + side, at.y, OUT, 0.3)
			2:
				for step in 3:
					y.put(&"flower_bed_kerb", at.x, at.y + (step - 1) * 2.2, OUT, 0.2)
			3:
				for step in 3:
					var out := Vector2.from_angle(TAU * step / 3.0 + 0.4) * 2.7
					y.put(&"tree_spreading", at.x + out.x, at.y + out.y, OUT, 0.2)
	y.fence(&"fence_iron" if y.site.city.ground.inputs.get("zone", "") != String(Region.RESIDENTIAL) else &"hedge", 3.6)


static func _playground(y: Yard) -> void:
	y.paint(1.4, y.w - 1.4, 2.6, y.d - 1.4, SOIL, 0.045)
	y.path(y.entry - 0.9, y.entry + 0.9, -0.1, 2.8, PAVING)
	y.row(&"park_bench", Vector2(2.4, 1.7), Vector2(y.w - 2.4, 1.7), 4.5, IN)
	y.put(&"litter_bin", y.entry + 1.5, 1.6)
	var columns := maxi(2, int((y.w - 2.0) / 5.2))
	var rows := maxi(2, int((y.d - 4.0) / 4.6))
	var rides: Array[StringName] = [&"play_equipment_swings", &"play_equipment_slide", &"play_equipment_climber", &"play_equipment_seesaw"]
	for index in mini(columns * rows, 6):
		y.put(rides[index % 4], 1.4 + (y.w - 2.8) * (index % columns + 0.5) / columns, 3.2 + (y.d - 4.8) * (index / columns + 0.5) / rows, OUT if index % 2 == 0 else RIGHT, 0.5)
	for corner in [Vector2(1.5, y.d - 1.5), Vector2(y.w - 1.5, y.d - 1.5)]:
		y.put(&"tree_round", corner.x, corner.y, OUT, 0.0)
	y.fence(&"fence_rail", 1.8)


## Lines and a basket at each end.
static func _court(y: Yard) -> void:
	y.paint(0.6, y.w - 0.6, 0.6, y.d - 0.6, ASPHALT)
	var c := Vector2(y.w, y.d) * 0.5
	var along := Vector2.RIGHT if y.w >= y.d else Vector2.DOWN
	if along == Vector2.DOWN and y.front.get("entry", -1.0) < 0.0:
		# In beside the end line, not under the basket.
		y.entry = 1.6
		y.front["entry"] = y.entry
	y.keep(y.entry - 0.8, y.entry + 0.8, -0.5, 1.6)
	var over := Vector2(-along.y, along.x)
	var half := minf(maxf(y.w, y.d) * 0.5 - 2.0, 13.0)
	var wide := minf(minf(y.w, y.d) * 0.5 - 1.8, 7.0)
	for side: float in [-1.0, 1.0]:
		y.line(c + along * half * side - over * wide, c + along * half * side + over * wide)
		y.line(c + over * wide * side - along * half, c + over * wide * side + along * half)
		y.line(c + along * (half - 4.6) * side - over * 1.8, c + along * (half - 4.6) * side + over * 1.8)
		for edge: float in [-1.8, 1.8]:
			y.line(c + along * (half - 4.6) * side + over * edge, c + along * half * side + over * edge)
		var hoop := c + along * (half + 0.7) * side
		y.put(&"basketball_hoop", hoop.x, hoop.y, -along * side, 0.0)
	y.line(c - over * wide, c + over * wide)
	y.keep(c.x - 2.0, c.x + 2.0, c.y - 2.0, c.y + 2.0)
	y.put(&"park_bench", y.entry - 3.4, 1.2, IN)
	y.put(&"litter_bin", y.entry - 1.8, 1.2, IN)
	y.fence(&"fence_chain", 1.8)


## Beds in rows on both sides of a path, a shed for every other pair.
static func _allotments(y: Yard) -> void:
	y.path(y.entry - 0.7, y.entry + 0.7, -0.1, y.d - 1.0, GRAVEL)
	for side: float in [-1.0, 1.0]:
		var room := y.entry - 0.7 if side < 0.0 else y.w - y.entry - 0.7
		var line := 3.0
		var number := 0
		while line < y.d - 1.8:
			for column in int((room - 0.6) / 4.2):
				var x := y.entry + side * (0.7 + 0.4 + 2.1 + column * 4.2)
				if number % 4 == 3 and column == 0:
					y.put([&"shed", &"water_catcher"][int(side > 0.0)], x, line, Vector2(-side, 0), 0.0)
				else:
					y.paint(x - 1.95, x + 1.95, line - 1.05, line + 1.05, SOIL, 0.05)
					y.put(&"crops", x, line, OUT, 0.0)
			number += 1
			line += 2.7
	y.put(&"scarecrow", y.entry + 1.2, y.d * 0.5, LEFT, 0.0)
	y.fence(&"fence_wattle", 1.6)


## Bins and switchgear along the back, room for a van to turn.
static func _service(y: Yard) -> void:
	y.cover(ASPHALT)
	y.keep(y.entry - 1.8, y.entry + 1.8, 0.0, y.d - 2.6)
	y.row(&"dumpster_dumpster", Vector2(1.6, y.d - 1.1), Vector2(minf(y.w - 1.6, 9.0), y.d - 1.1), 2.5)
	y.put(&"utility_box", y.w - 1.2, y.d - 0.8)
	for index in 2:
		y.put(&"pallets", 0.9, y.d - 4.4 - index * 1.5, RIGHT)
	y.put(&"dumpster_wheelie", y.w - 0.7, y.d - 3.0, LEFT)
	y.put(&"dumpster_wheelie", y.w - 0.7, y.d - 4.0, LEFT)
	y.fence(&"garden_wall_coping", 4.6, 0.25, "lbr")


## Containers on one side of a lane, tanks and pallets on the other, a crane at its end.
static func _storage(y: Yard, plot: Dictionary) -> void:
	y.cover(CONCRETE)
	_drive(y, plot, y.entry, 5.0, y.d - 8.5, ASPHALT)
	y.put(&"guard_booth", y.entry + 4.2, 2.0, LEFT)
	y.put(&"crane", y.entry, y.d - 4.4, OUT, 0.1)
	# One in sight of the whole district is enough.
	if y.d > 30.0 and not y.site.city.street.any(func(piece: Dictionary) -> bool: return Kit.type_of(piece["asset"]) == "water_tower"):
		y.put(&"water_tower", y.w - 4.4, y.d - 4.4, OUT, 0.0)
	var left := y.entry - 3.0
	for column in int((left - 0.6) / 3.0):
		y.row(&"container_double" if column % 2 == 1 else &"container_one", Vector2(y.entry - 4.4 - column * 3.0, 4.6), Vector2(y.entry - 4.4 - column * 3.0, y.d - 4.6), 6.6, RIGHT, 0.0)
	var right := y.w - y.entry - 3.0
	if right > 4.0:
		y.row(&"storage_tank_standing", Vector2(y.w - 2.6, y.d - 2.6), Vector2(y.w - 2.6, y.d * 0.55), 4.6, LEFT)
		for column in mini(int((right - 0.8) / 1.7), 5):
			y.row(&"pallets", Vector2(y.entry + 3.8 + column * 1.7, 5.6), Vector2(y.entry + 3.8 + column * 1.7, y.d * 0.5 - 1.0), 1.9, LEFT, 0.0)
		y.put(&"yard_reel", y.entry + 4.4, y.d - 3.0, LEFT)
	y.row(&"floodlight" if y.d > 40.0 else &"parking_gear_lamp", Vector2(1.0, 1.4), Vector2(y.w - 1.0, 1.4), y.w - 2.0, IN, 0.0)
	y.fence(&"fence_mesh", 5.2, 0.4)


## Boats laid up in two rows with a slope of nets and barrels by the shed at the end.
static func _boats(y: Yard, plot: Dictionary) -> void:
	y.cover(GRAVEL)
	_drive(y, plot, y.entry, 4.6, y.d - 5.0, CONCRETE)
	for side: float in [-1.0, 1.0]:
		var room := y.entry - 2.5 if side < 0.0 else y.w - y.entry - 2.5
		for column in int(room / 6.3):
			y.row(&"boat", Vector2(y.entry + side * (5.5 + column * 6.3), 3.0), Vector2(y.entry + side * (5.5 + column * 6.3), y.d - 6.5), 3.4, Vector2(-side, 0), 0.1)
	y.put(&"shed", y.entry - 2.0, y.d - 2.2)
	y.put(&"fishing_gear", y.entry + 1.6, y.d - 2.0)
	y.put(&"barrels", y.entry + 4.8, y.d - 1.8)
	y.put(&"barrels", y.entry - 5.0, y.d - 1.8)
	y.fence(&"fence_mesh", 4.8, 0.35)


## Shacks along both sides of an alley, a fire where it widens.
static func _shanty(y: Yard) -> void:
	y.cover(SOIL)
	var half := 1.5
	y.keep(y.entry - half, y.entry + half, -0.5, y.d * 0.5 - 2.2)
	y.put(&"fire_pit", y.entry, y.d * 0.5, OUT, 0.8)
	for side: float in [-1.0, 1.0]:
		var room := y.entry if side < 0.0 else y.w - y.entry
		var x := y.entry + side * (half + 2.9)
		if room > half + 5.6:
			y.row([&"shack", &"hut"][int(y.rng.randf() < 0.2)], Vector2(x, 3.0), Vector2(x, y.d - 3.4), 6.3, Vector2(-side, 0), 0.0)
			y.row(&"water_catcher", Vector2(y.entry + side * (room - 1.6), 6.2), Vector2(y.entry + side * (room - 1.6), y.d - 6.0), 12.0, Vector2(-side, 0))
			y.put(&"washing_line", y.entry + side * (room - 2.2), y.d * 0.5, RIGHT)
	y.put(&"outhouse", y.entry - 0.9, y.d - 1.2)
	y.put(&"outhouse", y.entry + 0.9, y.d - 1.2)
	y.put(&"tyre_stack", y.entry - 2.4, 0.9)


## Homes on wheels on both sides of a lane, each with a place to sit at its door.
static func _trailers(y: Yard) -> void:
	y.cover(GRASS)
	y.path(y.entry - 1.9, y.entry + 1.9, 0.0, y.d - 2.0, GRAVEL)
	var make: StringName = [&"pod_home", &"mobile_home"][int(not Kit.GROUPS.has(&"pod_home"))]
	var home := y.size(make)
	var step := maxf(home.x, 8.0) + 1.6
	for side: float in [-1.0, 1.0]:
		var room := y.entry - 1.9 if side < 0.0 else y.w - y.entry - 1.9
		if room < 5.0:
			continue
		var x := y.entry + side * (1.9 + minf(room - 1.6, 5.4))
		y.row(make, Vector2(x, step * 0.5 + 0.6), Vector2(x, y.d - step * 0.5 - 0.6), step, Vector2(-side, 0), 0.0)
		y.row(&"patio_set", Vector2(y.entry + side * 3.4, step * 0.5 + 1.4), Vector2(y.entry + side * 3.4, y.d - step * 0.5), step, Vector2(-side, 0), 0.0)
		y.row(&"tree_round", Vector2(y.entry + side * (1.9 + room - 1.4), 1.6), Vector2(y.entry + side * (1.9 + room - 1.4), y.d - 1.6), step, OUT, 0.0, 0.8)
	y.put(&"dumpster_dumpster", y.entry, y.d - 1.2)
	y.put(&"pylon_sign", y.entry - 3.6, 1.0, OUT, 0.0, 0.6)


## What is left of a house: its walls round a heap of rubble, behind a hoarding.
static func _ruins(y: Yard) -> void:
	y.cover(GRAVEL)
	var c := Vector2(y.w * 0.5, y.d * 0.55)
	var h := Vector2(minf(y.w * 0.5 - 3.4, 5.4), minf(y.d * 0.45 - 2.6, 4.8))
	y.paint(c.x - h.x, c.x + h.x, c.y - h.y, c.y + h.y, CONCRETE, 0.06)
	y.put(&"ruined_wall", c.x, c.y + h.y, OUT, 0.0)
	y.put(&"ruined_wall", c.x - h.x, c.y, RIGHT, 0.0)
	y.put(&"ruined_wall", c.x + h.x, c.y, LEFT, 0.0)
	y.put(&"rubble", c.x - h.x * 0.3, c.y + h.y * 0.2, OUT, 0.0)
	y.put(&"rubble", c.x + h.x * 0.45, c.y - h.y * 0.45, RIGHT, 0.0)
	y.keep(y.entry - 1.5, y.entry + 1.5, 0.0, 2.5)
	y.put(&"wreck", minf(c.x + h.x + 1.0, y.w - 2.6), 3.6, LEFT)
	y.put(&"dumpster_skip", 2.4, 3.0, RIGHT)
	for spot in [Vector2(2.0, y.d - 2.0), Vector2(y.w - 2.0, y.d - 2.0), Vector2(1.8, y.d * 0.5)]:
		y.put([&"overgrowth", &"shrub_loose", &"tree_bare"][y.rng.randi_range(0, 2)], spot.x, spot.y, OUT, 0.0)
	y.fence(&"fence_hoarding", 3.4)


## A green: trees round its edge, open grass between them. Narrow ones are a row of trees, downtown with seats between.
static func _grove(y: Yard) -> void:
	var middle := Vector2(y.w, y.d) * 0.5
	if not y.front.get("shut", false):
		y.keep(y.entry - 0.8, y.entry + 0.8, -0.5, minf(3.0, y.d))
	if y.site.city.ground.inputs.get("zone", "") == String(Region.INDUSTRIAL):
		y.cover(GRASS)
	if y.site.city.ground.inputs.get("zone", "") == String(Region.COMMERCIAL):
		y.cover(PAVING)
		if minf(y.w, y.d) < 11.0:
			var along := Vector2(middle.x - 2.6, 0.0) if y.w > y.d else Vector2(0.0, middle.y - 2.6)
			y.row(&"street_tree_box", middle - along, middle + along, 6.4, OUT, 0.1)
			y.row(&"park_bench", middle - along * 0.5, middle + along * 0.5, 6.4, OUT, 0.1)
			return
	var kind: StringName = [&"tree_round", &"tree_spreading", &"tree_conifer", &"tree_columnar"][posmod(int(y.w * 3.0 + y.d), 4)]
	if minf(y.w, y.d) < 9.0:
		var along := Vector2(middle.x - 2.6, 0.0) if y.w > y.d else Vector2(0.0, middle.y - 2.6)
		y.row(kind, middle - along, middle + along, 6.6, OUT, 0.1)
		return
	for side: float in [2.6, y.d - 2.6]:
		y.row(kind, Vector2(2.6, side), Vector2(y.w - 2.6, side), 7.4, OUT, 0.1)
	for side: float in [2.6, y.w - 2.6]:
		y.row(kind, Vector2(side, 2.6), Vector2(side, y.d - 2.6), 7.4, OUT, 0.1)
	if minf(y.w, y.d) > 15.0:
		y.put(&"tree_spreading", middle.x, middle.y, OUT, 0.2, 1.1)
		y.ring(&"park_bench", middle.x, middle.y, 2.8, 2, 0.25, false, 0.0)


## Wagons in a row, a rail and a trough for the horses, hay by the barn.
static func _wagons(y: Yard, plot: Dictionary) -> void:
	y.cover(SOIL)
	_drive(y, plot, y.entry, 4.0, y.d * 0.5, SOIL)
	var barn := y.size(&"barn")
	if y.d > barn.z + 12.0 and y.w > barn.x + 6.0:
		y.put(&"barn", y.w * 0.5, y.d - barn.z * 0.5 - 0.8, OUT, 0.0)
		y.row(&"hay", Vector2(y.w * 0.5 + barn.x * 0.5 + 2.2, y.d - 2.0), Vector2(y.w * 0.5 + barn.x * 0.5 + 2.2, y.d - barn.z + 1.0), 3.2, LEFT)
	else:
		y.row(&"hay", Vector2(2.2, y.d - 1.8), Vector2(minf(y.w - 2.0, 9.0), y.d - 1.8), 3.4)
	y.row(&"wagon", Vector2(2.6, 4.4), Vector2(2.6, y.d - 7.0), 3.0, RIGHT)
	y.row(&"hitching_rail", Vector2(y.w - 1.2, 3.4), Vector2(y.w - 1.2, y.d * 0.6), 3.6, LEFT)
	y.put(&"trough", y.w - 3.4, y.d * 0.6 + 1.4, LEFT)
	y.put(&"well", y.entry + 4.0, 3.0)
	y.fence(&"fence_rail", 4.4)


## Stalls back to back in rows along the aisles, something to look at where the middle is.
static func _market(y: Yard) -> void:
	y.cover(PAVING if District.level()["motor"] else COBBLE)
	var aisle := 3.6
	y.keep(y.entry - aisle * 0.5, y.entry + aisle * 0.5, -0.5, y.d * 0.5 - 2.4)
	y.put([&"clock_tower", &"well"][int(not District.level()["motor"])], y.entry, y.d * 0.5, OUT, 0.8)
	y.keep(y.entry - aisle * 0.5, y.entry + aisle * 0.5, y.d * 0.5 + 1.0, y.d - 5.0)
	for side: float in [-1.0, 1.0]:
		var room := y.entry if side < 0.0 else y.w - y.entry
		var x := y.entry + side * (aisle * 0.5 + 1.2)
		var look := Vector2(-side, 0)
		while absf(x - y.entry) < room - 1.4:
			y.row(&"market_stall", Vector2(x, 4.2), Vector2(x, y.d - 7.0), 3.9, look, 0.0)
			x += side * (2.4 if look.x == -side else aisle + 2.4)
			look = -look
		y.put(&"street_tree_box", y.entry + side * (room - 1.8), 1.8)
		y.put(&"banner_pole", y.entry + side * (aisle * 0.5 + 0.8), 0.9)
		y.put(&"litter_bin", y.entry + side * (aisle * 0.5 + 0.5), 2.1)
	y.row(&"noodle_stall", Vector2(3.4, y.d - 1.8), Vector2(y.w - 3.4, y.d - 1.8), 7.0)
	y.row(&"picnic_table", Vector2(4.0, y.d - 5.0), Vector2(y.w - 4.0, y.d - 5.0), 4.0)


## A paved square: a middle, seats that face it, trees in lines down the sides, a grand end.
static func _square(y: Yard, name: StringName) -> void:
	y.cover({&"plaza": PAVING, &"civic": PAVING}.get(name, COBBLE))
	var c := Vector2(y.w * 0.5, y.d * 0.46)
	var round := clampf(minf(y.w, y.d) * 0.2, 3.6, 9.0)
	y.disc(c.x, c.y, round, BRICK if name != &"old_square" else PAVING)
	y.put(_landmark(y, [&"great_statue", &"great_arch", &"stone_circle", &"tall_idol", &"giant_totem"], minf(y.w, y.d)) if minf(y.w, y.d) > 30.0 else [&"fountain", &"monument"][posmod(int(y.w), 2)], c.x, c.y, OUT, 0.4)
	y.keep(y.entry - 1.6, y.entry + 1.6, 0.0, c.y - round * 0.6)
	y.ring(&"park_bench", c.x, c.y, round - 0.5, 6 if round > 5.0 else 4, 0.5, true, 0.0)
	if y.d > 24.0:
		y.put({&"civic": &"civic_steps", &"plaza": &"civic_steps"}.get(name, &"clock_tower"), y.w * 0.5, y.d - 2.6, OUT, 0.2)
		for side: float in [-1.0, 1.0]:
			y.put(&"flagpole" if name != &"old_square" else &"banner_pole", y.w * 0.5 + side * 6.0, y.d - 2.4)
	for side: float in [2.4, y.w - 2.4]:
		var look := RIGHT if side < c.x else LEFT
		y.row(&"street_tree_box", Vector2(side, 3.0), Vector2(side, y.d - 3.4), 6.6, OUT, 0.1)
		y.row(&"planter", Vector2(side, 6.3), Vector2(side, y.d - 6.7), 6.6, look, 0.0)
		y.row(&"street_lamp", Vector2(side + look.x * 2.2, 4.0), Vector2(side + look.x * 2.2, y.d - 5.0), 13.0, look, 0.0, 1.1)
	if name == &"old_square":
		y.put(&"well", c.x - round - 2.4, c.y, RIGHT)
		y.row(&"market_stall", Vector2(y.w * 0.5 - 7.5, y.d - 7.0), Vector2(y.w * 0.5 + 7.5, y.d - 7.0), 5.0, OUT)
	y.put(&"litter_bin", y.entry + 2.4, 1.2)


## Rides at the end, stalls on both sides of the way there, tickets at the entrance.
static func _fair(y: Yard) -> void:
	y.cover(ASPHALT)
	var wheel := y.size(&"ferris_wheel")
	var back := y.d - 2.0
	if wheel.x > 0.0 and y.w > wheel.x + 2.0 and y.d > 24.0:
		y.put(&"ferris_wheel", y.w * 0.5, y.d - 4.0, OUT, 0.2)
		back = y.d - 9.0
	y.put(&"ticket_booth", y.entry - 3.6, 2.4)
	y.put(&"pylon_sign", y.entry + 4.0, 1.4)
	y.keep(y.entry - 1.9, y.entry + 1.9, -0.5, back)
	for side: float in [-1.0, 1.0]:
		var room := y.entry if side < 0.0 else y.w - y.entry
		var x := y.entry + side * (1.9 + 1.7)
		y.row(&"noodle_stall", Vector2(x, 7.0), Vector2(x, back - 2.0), 9.0, Vector2(-side, 0), 0.0)
		y.row(&"market_stall", Vector2(x, 11.5), Vector2(x, back - 2.0), 9.0, Vector2(-side, 0), 0.0)
		if room > 9.0:
			y.row(&"picnic_table", Vector2(x + side * 4.6, 8.0), Vector2(x + side * 4.6, back - 2.0), 4.2, Vector2(-side, 0), 0.0)
			y.row(&"street_lamp", Vector2(x + side * 2.6, 5.0), Vector2(x + side * 2.6, back), 9.0, Vector2(-side, 0), 0.0, 1.1)
		y.put(&"litter_bin", y.entry + side * 2.3, 4.6)
	y.fence(&"fence_iron", 4.4)


## A square to drill on with flags at its head, barracks along one side and vehicles in line on the other.
static func _base(y: Yard, plot: Dictionary) -> void:
	y.cover(CONCRETE)
	_drive(y, plot, y.entry, 5.6, 7.0, ASPHALT)
	y.put(&"guard_booth", y.entry + 4.4, 2.2, LEFT)
	y.put(&"sandbags", y.entry - 5.4, 2.4)
	for corner in [Vector2(2.6, y.d - 2.6), Vector2(y.w - 2.6, y.d - 2.6)]:
		y.put(&"watchtower", corner.x, corner.y)
	var hut := y.size(&"barracks")
	y.row(&"barracks", Vector2(hut.z * 0.5 + 1.0, 8.0 + hut.x * 0.5), Vector2(hut.z * 0.5 + 1.0, y.d - 6.0 - hut.x * 0.5), hut.x + 1.6, RIGHT, 0.0)
	var column := y.w - 4.8
	y.row(&"military_vehicle", Vector2(column, 9.0), Vector2(column, y.d - 8.0), 4.4, LEFT, 0.0)
	var x0 := hut.z + 3.0
	var x1 := y.w - 9.4
	if x1 - x0 > 9.0:
		y.put(&"landing_pad", (x0 + x1) * 0.5, y.d * 0.62, OUT, 0.2)
		for side: float in [-1.0, 1.0]:
			y.put(&"flagpole", (x0 + x1) * 0.5 + side * 2.2, y.d - 2.0)
			y.put(&"gun_emplacement", (x0 + x1) * 0.5 + side * 4.6, y.d - 3.4)
		y.line(Vector2(x0, 9.0), Vector2(x1, 9.0), 0.16)
		y.line(Vector2(x0, y.d * 0.62 - 6.4), Vector2(x1, y.d * 0.62 - 6.4), 0.16)
	y.fence(&"fence_barbed", 5.8, 0.4)


## A pool in the middle of its terrace, loungers on both sides, tables by the entrance.
static func _pool(y: Yard) -> void:
	var c := Vector2(y.w * 0.5, y.d * 0.55)
	var pool := y.size(&"swimming_pool")
	y.paint(maxf(1.6, c.x - pool.x * 0.5 - 4.4), minf(y.w - 1.6, c.x + pool.x * 0.5 + 4.4), c.y - pool.z * 0.5 - 2.2, minf(y.d - 1.6, c.y + pool.z * 0.5 + 2.2), PAVING)
	y.path(y.entry - 0.9, y.entry + 0.9, -0.1, c.y - pool.z * 0.5 - 2.0, PAVING)
	y.put(&"swimming_pool", c.x, c.y, OUT, 0.2)
	for side: float in [-1.0, 1.0]:
		y.row(&"beach_set", Vector2(c.x + side * (pool.x * 0.5 + 2.6), c.y - pool.z * 0.5 + 0.8), Vector2(c.x + side * (pool.x * 0.5 + 2.6), c.y + pool.z * 0.5), 2.9, Vector2(-side, 0), 0.0)
		y.put(&"patio_set", y.entry + side * 3.6, 4.4, IN)
		y.put(&"tree_palm" if Kit.GROUPS.has(&"tree_palm") else &"tree_columnar", c.x + side * (y.w * 0.5 - 2.2), y.d - 2.2)
		y.put(&"topiary", y.entry + side * 1.6, 1.4)
	y.put(&"pergola", c.x, y.d - 2.6 if c.y + pool.z * 0.5 + 4.4 < y.d else -9.0)
	y.put(&"barbecue", y.entry + 6.6, 3.0, IN)
	y.fence(&"hedge", 2.2)


## Homes in a ring that look at the fire in the middle.
static func _camp(y: Yard) -> void:
	y.cover(SOIL)
	var c := Vector2(y.w, y.d) * 0.5
	y.keep(y.entry - 1.1, y.entry + 1.1, -0.5, c.y - 1.8)
	y.put(&"fire_pit", c.x, c.y, OUT, 0.8)
	y.ring(&"log_pile_fallen", c.x, c.y, 2.6, 3, 0.25)
	var home := &"home" if minf(y.w, y.d) > 26.0 else &"hut"
	var size := y.size(home)
	if size == Vector3.ZERO:
		home = &"hut"
		size = y.size(home)
	var reach := Vector2(c.x - size.z * 0.5 - 0.8, c.y - size.z * 0.5 - 0.8)
	var count := clampi(int((reach.x + reach.y) * PI / (size.x + 2.4)), 3, 9)
	for index in count:
		# The gap in the ring is where the way comes in.
		var out := Vector2.from_angle(-PI * 0.5 + TAU * (index + 0.5) / count)
		y.put(home, c.x + out.x * reach.x, c.y + out.y * reach.y, -out, 0.0)
	for side: float in [-1.0, 1.0]:
		y.put([&"totem", &"megalith", &"banner_pole"].filter(func(type: StringName) -> bool: return Kit.GROUPS.has(type))[0], y.entry + side * 2.2, 1.2)
	y.ring(&"drying_rack", c.x, c.y, 5.0, 2, 0.5)
	y.ring(&"vessels", c.x, c.y, 3.9, 2, 0.9)


## People who made themselves safe among the wreckage: a barricade all round, shacks along it, one gate.
static func _refuge(y: Yard) -> void:
	y.cover(GRAVEL)
	y.fence(&"scrap_barricade", 4.0, 1.4)
	y.put(&"watchtower", y.entry + 4.6, 4.6, OUT)
	y.put(&"tyre_stack", y.entry - 2.8, 3.4)
	y.keep(y.entry - 1.5, y.entry + 1.5, 0.0, y.d * 0.5 - 2.0)
	y.put(&"fire_pit", y.entry, y.d * 0.5, OUT, 0.8)
	for side: float in [-1.0, 1.0]:
		var x := y.entry + side * ((y.entry if side < 0.0 else y.w - y.entry) - 5.6)
		y.row(&"shack", Vector2(x, 8.6), Vector2(x, y.d - 6.0), 6.6, Vector2(-side, 0), 0.0)
	y.put(&"ruin", y.entry, y.d - 6.0, OUT, 0.0)
	y.put(&"water_catcher", y.entry - 3.4, y.d * 0.5 + 3.0)
	y.put(&"water_catcher", y.entry + 3.4, y.d * 0.5 + 3.0)
	y.put(&"wreck", y.entry - 5.0, 5.0, RIGHT)


## A pitch with its lines, goals at the ends, seats along the side by the street.
static func _sports(y: Yard) -> void:
	var c := Vector2(y.w * 0.5, y.d * 0.5 + 2.0)
	var h := Vector2(minf(y.w * 0.5 - 3.4, 30.0), minf(y.d * 0.5 - 5.0, 20.0))
	y.path(y.entry - 1.0, y.entry + 1.0, -0.1, 3.4, PAVING)
	for side: float in [-1.0, 1.0]:
		y.line(c + Vector2(h.x * side, -h.y), c + Vector2(h.x * side, h.y), 0.14)
		y.line(c + Vector2(-h.x, h.y * side), c + Vector2(h.x, h.y * side), 0.14)
		var box := Vector2(h.x * 0.3, h.y * 0.55)
		y.line(c + Vector2((h.x - box.x) * side, -box.y), c + Vector2((h.x - box.x) * side, box.y), 0.14)
		for edge: float in [-1.0, 1.0]:
			y.line(c + Vector2((h.x - box.x) * side, box.y * edge), c + Vector2(h.x * side, box.y * edge), 0.14)
			y.put(&"floodlight", c.x + side * (h.x + 1.6), c.y + edge * (h.y + 0.4), Vector2(-side, 0), 0.0)
		y.put(&"goalposts", c.x + side * h.x, c.y, Vector2(-side, 0), 0.0)
	y.line(c - Vector2(0.0, h.y), c + Vector2(0.0, h.y), 0.14)
	var seats := &"bleachers" if Kit.GROUPS.has(&"bleachers") else &"park_bench"
	y.row(seats, Vector2(3.6, 1.9), Vector2(y.entry - 3.6, 1.9), 4.6, IN, 0.0)
	y.row(seats, Vector2(y.entry + 3.6, 1.9), Vector2(y.w - 3.6, 1.9), 4.6, IN, 0.0)
	y.put(&"scoreboard", c.x, y.d - 1.4, OUT, 0.0)
	y.fence(&"fence_chain", 2.2)


## Taxis at the kerb, a snack bar and a paper stand under one lamp.
static func _back_street(y: Yard, plot: Dictionary) -> void:
	y.cover(ASPHALT)
	_drive(y, plot, y.entry, 5.0, y.d - 7.0, ASPHALT)
	y.row(&"classic_vehicle_fifties", Vector2(3.4, 5.0), Vector2(3.4, y.d - 8.0), 3.2, RIGHT, 0.0)
	y.row(&"noir_stand", Vector2(y.w - 2.4, 4.0), Vector2(y.w - 2.4, y.d - 8.0), 6.0, LEFT, 0.0)
	y.row(&"street_steam", Vector2(y.w - 5.4, 6.0), Vector2(y.w - 5.4, y.d - 8.0), 9.0, LEFT, 0.0)
	y.row(&"dumpster_dumpster", Vector2(2.0, y.d - 1.2), Vector2(y.w * 0.5, y.d - 1.2), 2.8)
	y.put(&"sign_stack", y.entry + 4.0, 1.2)
	y.put(&"street_lamp", y.w - 1.0, 1.4, LEFT, 0.0, 1.1)
	y.fence(&"fence_board", 0.0, 0.25, "lbr")


## A landing pad between towers of light, waiting cars on one side and food on the other.
static func _skyport(y: Yard) -> void:
	y.cover(CONCRETE)
	var c := Vector2(y.w * 0.5, y.d * 0.6)
	y.put(&"landing_pad", c.x, c.y, OUT, 0.3)
	for corner in [Vector2(2.4, y.d - 2.4), Vector2(y.w - 2.4, y.d - 2.4)]:
		y.put(&"energy_tower", corner.x, corner.y)
	y.keep(y.entry - 2.0, y.entry + 2.0, -0.5, c.y - 5.0)
	y.row(&"hover_car", Vector2(3.2, 5.0), Vector2(3.2, y.d - 6.0), 3.4, RIGHT, 0.0)
	y.row(&"noodle_stall", Vector2(y.w - 2.4, 5.0), Vector2(y.w - 2.4, y.d - 6.0), 5.6, LEFT, 0.0)
	for side: float in [-1.0, 1.0]:
		y.put(&"holo_ad", y.entry + side * 3.4, 1.6)
		y.put(&"topiary", y.entry + side * 5.4, 1.4)


## Pumps under a lit roof between two drives, with the prices at the corner. The shop behind them is a building.
static func forecourt(site: Site, front: Dictionary, shop: StringName, rng: RandomNumberGenerator) -> void:
	var y := Yard.new(site, front, rng)
	var family: String = Kit.PIECES[shop].get("family", "") if Kit.PIECES.has(shop) else ""
	y.paint(0.0, y.w, 0.0, y.d, CONCRETE, 0.04)
	for x: float in [3.4, y.w - 3.4]:
		_drive(y, {}, x, 5.2, 5.0, ASPHALT)
	y.keep(3.4 - 2.6, 3.4 + 2.6, 0.0, 14.0)
	y.keep(y.w - 6.0, y.w - 0.8, 0.0, 14.0)
	var c := Vector2(y.w * 0.5, 8.4)
	var pump := Kit.member(family, "pump_pair", 0, site.age)
	for side: float in [-1.0, 1.0]:
		if pump.is_empty():
			y.put(&"fuel_pump", c.x + side * 2.6, c.y, RIGHT, 0.0)
		else:
			# One walks between them to the shop.
			_stand(y, pump, c.x + side * 3.75, c.y, OUT)
		# A car at every other pump.
		y.put(&"car", c.x + side * 3.75, c.y - side * 2.0, RIGHT if side > 0.0 else LEFT, 0.0)
	var roof := Kit.member(family, "station_canopy", 0, site.age)
	_stand(y, roof if not roof.is_empty() else Kit.one_of(&"station_canopy", 0, site.age), c.x, c.y, OUT)
	for sign: StringName in [Kit.member(family, "station_sign", 0, site.age), &"pylon_sign"]:
		if not sign.is_empty() and y.put(sign, 8.0, 1.0, OUT, 0.0):
			break
	y.put(&"planter", y.w * 0.5, 1.2, OUT, 0.0)
	for x: float in [2.2, y.w - 2.2]:
		y.put(&"vending_machine" if x < c.x else &"phone_booth", y.w * 0.5 + (x - c.x) * 0.5, y.d - 9.6, OUT, 0.0)
		y.put(&"dumpster_wheelie", x, y.d - 1.2)
	y.put(&"tyre_stack", 1.4, y.d - 4.0, RIGHT)
	y.put(&"litter_bin", y.w * 0.5 + 6.6, y.d - 9.8)


## Exactly there, whatever stands around it.
static func _stand(y: Yard, asset: StringName, x: float, deep: float, look: Vector2, lift := 0.0) -> void:
	if asset.is_empty():
		return
	var at := y.at(x, deep)
	var way := y.way(look)
	var frame := Transform3D(Basis(Vector3.UP, atan2(way.x, way.y)), Vector3(at.x, y.site.height(at) + lift, at.y))
	y.site.city.street.append({"asset": asset, "transform": frame, "scale": Vector3.ONE, "size": Kit.SIZES[asset], "id": StringName("out_%d_%s" % [y.site.city.street.size(), asset])})


## Two tiers of stands round a field of `long` by `deep` lengths of stand, behind a wall. From the forecourt with
## the ticket booths one walks through the gate straight to the field.
static func _stadium(y: Yard, long: int, deep: int) -> void:
	var site := y.site
	y.cover(PAVING)
	var look := String(Kit.one_of(&"stands", y.rng.randi(), site.age)).get_slice("@", 0).trim_suffix("_corner").trim_suffix("_upper")
	if look.is_empty():
		return
	# All four pieces of the same make.
	var kinds := ["stands", "stands_corner", "stands_upper", "stands_upper_corner"].map(func(type: String) -> StringName: return Kit.one_of(StringName(type.replace("stands", look)), 0, site.age))
	var bay: Vector3 = Kit.SIZES[kinds[0]]
	var bevel: float = Kit.anchor(kinds[1], "join_right").x - Kit.anchor(kinds[1], "join_left").x
	var field := Vector2(long, deep) * bay.x + Vector2.ONE * bevel * 2.0
	var outer: Vector2 = field * 0.5 + Vector2.ONE * (bay.z + Kit.SIZES[kinds[2]].z + 0.6)
	var c := Vector2(y.w * 0.5, y.d - outer.y - 0.7)
	var base := site.height(y.at(c.x, c.y))
	var set_down := func(asset: StringName, at: Vector2, way: Vector2, offset := Vector3.ZERO, stretch := 1.0) -> void:
		var spot := y.at(at.x, at.y)
		var facing := y.way(way)
		var frame := Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), Vector3(spot.x, base, spot.y)).translated_local(offset)
		site.city.street.append({"asset": asset, "transform": frame, "scale": Vector3(stretch, 1.0, 1.0), "size": Kit.SIZES[asset] * Vector3(stretch, 1.0, 1.0), "id": StringName("out_%d_%s" % [site.city.street.size(), asset])})
		if Kit.type_of(asset) == "stadium_wall_corner":
			# Its buttress reaches past the plot, where a neighbour's hedge could stand.
			var piece: Array = [Kit.PIECES[asset]["min"], Kit.PIECES[asset]["max"]]
			site.block(Gen.box_corners_2d(frame.translated_local(Vector3((piece[0][0] + piece[1][0]) * 0.5, 0.0, (piece[0][2] + piece[1][2]) * 0.5)), Kit.SIZES[asset]))
	var wall := Kit.one_of(&"stadium_wall", y.rng.randi(), site.age)
	var family: String = Kit.PIECES[wall]["family"] if not wall.is_empty() else ""
	var gate := Kit.member(family, "stadium_gate", 0, site.age)
	var corner := Kit.member(family, "stadium_wall_corner", 0, site.age)
	for side: Vector2 in [OUT, LEFT, IN, RIGHT]:
		var wide := field.x if side.x == 0.0 else field.y
		var count := roundi((wide - bevel * 2.0) / bay.x)
		var edge := c + side * field * 0.5
		for tier in 2:
			var join: Vector3 = Kit.anchor(kinds[tier * 2], "join_right")
			var back := bay.z * tier
			for index in count:
				if side == OUT and absf(index - (count - 1) * 0.5) < 0.8:
					continue
				set_down.call(kinds[tier * 2], edge, -side, Vector3((index - (count - 1) * 0.5) * bay.x, 0.0, -back - join.z))
			var turn: Vector3 = Kit.anchor(kinds[tier * 2 + 1], "join_left")
			set_down.call(kinds[tier * 2 + 1], edge, -side, Vector3(count * 0.5 * bay.x - turn.x, 0.0, -back - turn.z))
		if wall.is_empty():
			continue
		var along := Vector2(-side.y, side.x)
		var reach: float = outer.x if side.x == 0.0 else outer.y
		for part: Vector2 in [Vector2(-reach, -4.0), Vector2(4.0, reach)] if side == OUT else [Vector2(-reach, reach)]:
			var bays := roundi((part.y - part.x) / 4.0)
			var length := (part.y - part.x) / bays
			for index in bays:
				set_down.call(wall, c + side * outer + along * (part.x + length * (index + 0.5)), side, Vector3.ZERO, length / 4.0)
		set_down.call(corner, c + side * outer + along * reach, side)
	if not gate.is_empty():
		set_down.call(gate, c + OUT * outer, OUT)
	# The field and its lines.
	var half := field * 0.5
	var ball := long < 5
	y.paint(c.x - half.x, c.x + half.x, c.y - half.y, c.y + half.y, ASPHALT if ball else GRASS)
	# Masts in the corners light the whole field at night.
	var mast := Kit.one_of(&"floodlight", y.rng.randi(), site.age)
	for corner_at: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)] if not mast.is_empty() else []:
		set_down.call(mast, c + corner_at * (half - Vector2.ONE * 1.15), -corner_at)
	half -= Vector2(2.3, 2.1)
	if Kit.period == &"medieval":
		# Riders charge along either side of the barrier.
		var rail := Kit.one_of(&"fence_rail", 0, site.age)
		for index in range(-4, 5):
			set_down.call(rail, c + Vector2(index * Kit.SIZES[rail].x, 0.0), IN)
	for side: float in [-1.0, 1.0] if Kit.period != &"medieval" else []:
		y.line(c + Vector2(half.x * side, -half.y), c + Vector2(half.x * side, half.y), 0.2)
		y.line(c + Vector2(-half.x, half.y * side), c + Vector2(half.x, half.y * side), 0.2)
		y.line(c + Vector2((half.x - 5.0) * side, -3.0), c + Vector2((half.x - 5.0) * side, 3.0), 0.2)
		for edge: float in [-3.0, 3.0]:
			y.line(c + Vector2((half.x - 5.0) * side, edge), c + Vector2(half.x * side, edge), 0.2)
		var goal := c + Vector2((half.x + 0.5) * side, 0.0)
		y.put(&"basketball_hoop" if ball else &"goalposts", goal.x, goal.y, LEFT if side > 0.0 else RIGHT, 0.0)
	if Kit.period != &"medieval":
		y.line(c - Vector2(0.0, half.y), c + Vector2(0.0, half.y), 0.2)
	site.block(y.quad(c.x - outer.x, c.x + outer.x, c.y - outer.y, c.y + outer.y))
	# The forecourt: booths on both sides of the way in, flags, trees along the wall and lamps along the street.
	var front: float = c.y - outer.y
	y.keep(c.x - 3.6, c.x + 3.6, 0.0, front)
	for side: float in [-1.0, 1.0]:
		y.put(Kit.member(family, "ticket_booth", 0, site.age) if not family.is_empty() else &"ticket_booth", c.x + side * 6.0, front - 3.4, OUT)
		y.put(&"flagpole", c.x + side * 4.6, 1.4)
		y.put(&"litter_bin", c.x + side * 8.6, front - 3.0)
		y.put(&"bike_rack", c.x + side * 12.0, front - 2.0)
		for spot in range(1, 5):
			y.put(&"street_tree_box", c.x + side * (9.0 + spot * 6.6), minf(front - 3.0, 4.0))
			y.put(&"park_bench", c.x + side * (12.3 + spot * 6.6), front - 1.6)
	y.put(&"street_lamp", c.x - 9.5, 1.6, OUT)
	y.put(&"street_lamp", c.x + 9.5, 1.6, OUT)


## Graves in rows on both sides of the path that leads from the gate to the crypt.
static func _graves(y: Yard, name: StringName) -> void:
	y.path(y.entry - 1.3, y.entry + 1.3, 0.0, y.d - 5.6, GRAVEL)
	y.put(&"cemetery_gate", y.entry, 1.0, OUT, 0.0)
	y.put(&"crypt" if name == &"cemetery" else &"monument", y.entry, y.d - 3.2, OUT, 0.2)
	for side: float in [-1.0, 1.0]:
		var room := y.entry if side < 0.0 else y.w - y.entry
		y.row(&"tree_conifer" if name == &"cemetery" else &"tree_spreading", Vector2(y.entry + side * (room - 2.2), 3.4), Vector2(y.entry + side * (room - 2.2), y.d - 3.0), 7.0, OUT, 0.1, 0.9)
		y.row(&"park_bench", Vector2(y.entry + side * 2.0, 5.2), Vector2(y.entry + side * 2.0, y.d - 7.0), 12.8, Vector2(-side, 0), 0.0)
		var line := 5.0
		while line < y.d - 6.0:
			y.row(&"grave", Vector2(y.entry + side * 3.4, line), Vector2(y.entry + side * (room - 4.4), line), 1.9, OUT, 0.05)
			line += 3.2
	y.fence(&"fence_iron", 3.2)


## A track to the barn, its yard to one side and the kitchen garden in beds on the other.
static func _farmstead(y: Yard, plot: Dictionary) -> void:
	y.cover(GRASS)
	_drive(y, plot, y.entry, 3.4, y.d - 7.0, SOIL)
	var barn := y.size(&"barn")
	var home := y.size(&"home")
	var left := minf(y.entry - 2.0, y.w - y.entry - 2.0)
	if left > barn.x + 0.8 and y.d > barn.z + 6.0:
		y.put(&"barn", y.entry - 2.0 - barn.x * 0.5, y.d - barn.z * 0.5 - 1.0, OUT, 0.0)
	y.put(&"windmill", y.entry + 0.2, y.d - 3.4, OUT, 0.0)
	if home != Vector3.ZERO:
		y.put(&"home", y.entry - 2.4 - home.z * 0.5, 2.0 + home.x * 0.5, RIGHT, 0.0)
	for piece: Array in [[&"farm_machine", 0.55], [&"wagon", 0.42], [&"trough", 0.3], [&"hay", 0.7]]:
		y.put(piece[0], y.entry - 4.6, y.d * piece[1], RIGHT)
	y.put(&"silo", 2.6, y.d * 0.4, RIGHT)
	y.put(&"outhouse", 1.6, y.d - 1.8, RIGHT)
	var line := 2.6
	while line < y.d - 2.0:
		y.paint(y.entry + 2.6, y.w - 1.2, line - 1.05, line + 1.05, SOIL, 0.05)
		y.row(&"crops", Vector2(y.entry + 4.7, line), Vector2(y.w - 3.2, line), 4.0, OUT, 0.0)
		line += 2.7
	y.put(&"scarecrow", y.entry + 2.4, y.d * 0.5, LEFT, 0.0)
	y.fence(&"fence_rail", 3.8)


# --- The castle. Coordinates inside its wall: x along the front, y inwards from the gate.

## What stands and lies inside the wall, the bridge over the moat and the road down the hill.
static func castle(site: Site, region: Region, rng: RandomNumberGenerator) -> void:
	var at: Vector2 = region.castle["at"]
	var out: Vector2 = region.castle["out"]
	var pieces: Array[Dictionary] = region.castle["pieces"]
	var make: String = region.castle["make"]
	var height := func(spot: Vector2) -> float: return site.height(spot)
	var inner := Ramparts.CASTLE - 2.0
	# Right-handed seen from the front, like the front of a plot.
	var along := (-out).orthogonal()
	var front := {"a": at + out * inner - along * inner, "along": along, "in": -out, "width": inner * 2.0, "depth": inner * 2.0, "gap": 20.0}
	var y := Yard.new(site, front, rng)
	y.cover(COBBLE)
	var c := y.w * 0.5
	_castle_road(y, c)
	for piece in Ramparts.stand(pieces, make, site.ground.rect, height):
		_raise(site, piece)
	var bridge := Kit.member(make, "drawbridge_frame", 0)
	var turned := Basis(Vector3.UP, atan2(out.x, out.y))
	if not bridge.is_empty():
		var spot := at + out * (Ramparts.CASTLE + 3.7)
		var deck := Transform3D(turned, Vector3(spot.x, height.call(at + out * Ramparts.CASTLE) + 0.02, spot.y))
		_raise(site, Ramparts.piece(bridge, deck, 1.0))
		var leaf := Kit.member(make, "drawbridge_leaf", 0)
		if not leaf.is_empty():
			_raise(site, Ramparts.piece(leaf, deck.translated_local(Kit.anchor(bridge, "hinge")), 1.0))
	var keeps: Array = Kit.GROUPS.get(&"keep_tower", []).filter(func(id: StringName) -> bool: return not String(id).contains("ruined"))
	for piece in pieces:
		if piece["type"] == "keep_tower" and not keeps.is_empty():
			var spot: Vector2 = piece["at"]
			_raise(site, Ramparts.piece(keeps[posmod(piece["keep"] + 2, keeps.size())], Transform3D(turned, Vector3(spot.x, height.call(spot) - 0.08, spot.y)), 1.0, Ramparts.KEEP))
	# A wall between the two wards.
	var ward := 40.0
	var low := Kit.member(make, "castle_wall_inner", 0)
	for half: float in [-1.0, 1.0] if not low.is_empty() else []:
		for step in 10:
			var spot := y.at(c + half * (4.0 + (c - 4.0) / 10.0 * (step + 0.5)), ward)
			_raise(site, Ramparts.piece(low, Transform3D(turned, Vector3(spot.x, height.call(spot) - 0.08, spot.y)), (c - 4.0) / 10.0 / Ramparts.PIECE))
	for piece in Ramparts.stand([{"type": "castle_gate", "at": y.at(c, ward), "out": out}] as Array[Dictionary], make, site.ground.rect, height):
		_raise(site, piece)
	# The way from the gate to the hall stays free.
	y.keep(c - 2.2, c + 2.2, -1.0, 50.0)
	# The outer ward works: the smith and the stables on one side, the soldiers and their engines on the other.
	y.put(&"forge", y.w - 9.0, 9.0, LEFT)
	y.row(&"market_stall", Vector2(c + 6.0, 16.0), Vector2(c + 6.0, 34.0), 4.6, LEFT)
	y.row(&"hay", Vector2(y.w - 5.0, 18.0), Vector2(y.w - 5.0, 34.0), 3.2, LEFT)
	y.row(&"wagon", Vector2(y.w - 12.0, 20.0), Vector2(y.w - 12.0, 32.0), 6.0, LEFT)
	y.row(&"trough", Vector2(y.w - 20.0, 22.0), Vector2(y.w - 20.0, 30.0), 4.0, LEFT)
	y.put(&"great_hall", 11.0, 28.0, RIGHT)
	y.row(&"siege", Vector2(8.0, 9.0), Vector2(26.0, 9.0), 6.0, IN)
	y.row(&"stocks", Vector2(c - 8.0, 30.0), Vector2(c - 8.0, 34.0), 3.0, RIGHT)
	y.row(&"barrels", Vector2(22.0, 37.5), Vector2(32.0, 37.5), 2.4)
	y.put(&"well", c - 10.0, 18.0, OUT, 0.8)
	# The inner ward is for the lord: his garden, his kitchen and his stores.
	for half: float in [-1.0, 1.0]:
		y.row(&"banner_pole", Vector2(c + half * 4.0, 5.0), Vector2(c + half * 4.0, 33.0), 9.0)
		y.row(&"banner_pole", Vector2(c + half * 5.0, 43.0), Vector2(c + half * 11.0, 43.0), 6.0)
	y.put(&"great_hall", y.w - 10.0, 62.0, LEFT)
	y.paint(5.0, 19.0, 46.0, 78.0, GRASS, 0.06)
	y.put(&"fountain", 12.0, 62.0, RIGHT, 1.0)
	for spot: Vector2 in [Vector2(7.5, 50), Vector2(16.5, 50), Vector2(7.5, 74), Vector2(16.5, 74)]:
		y.put(&"tree", spot.x, spot.y)
	y.row(&"topiary", Vector2(7.0, 56.0), Vector2(7.0, 68.0), 3.0, RIGHT)
	y.row(&"barrels", Vector2(y.w - 16.0, 79.0), Vector2(y.w - 6.0, 79.0), 2.4)
	# The slopes are kept clear of trees, as in any castle that means it.
	for index in 46:
		var turn := Vector2.from_angle(TAU * index / 46.0 + rng.randf() * 0.1)
		var spot := at + turn * (rng.randf_range(62.0, 76.0) / maxf(absf(turn.x), absf(turn.y)))
		site.put([&"rock", &"shrub_loose", &"rock_group", &"grass_tuft_grass"][index % 4], spot, turn, Vector3.ONE, 0.3)


## The road from the corner of the site up the hill to the bridge, as Region._hill lays it.
static func _castle_road(y: Yard, c: float) -> void:
	for part in Ramparts.ROAD:
		y.path(c + part.position.x, c + part.end.x, Ramparts.CASTLE - 2.0 - part.end.y, Ramparts.CASTLE - 2.0 - part.position.y, COBBLE)
	# Flags at its foot, at the bend and before the bridge.
	for spot: Vector2 in [Vector2(-84.0, -48.0), Vector2(-74.0, -48.0), Vector2(-84.0, -23.0), Vector2(-4.4, -22.5), Vector2(4.4, -22.5)]:
		y.put(&"banner_pole", c + spot.x, spot.y, OUT)


static func _raise(site: Site, piece: Dictionary) -> void:
	site.city.street.append(piece)
	site.block(Gen.box_corners_2d(piece["transform"], piece["size"], -0.02))


## The yard of a castle: a well in the middle, the smith and the stocks before it, engines of war in line.
static func _castle(y: Yard) -> void:
	y.cover(COBBLE)
	var c := Vector2(y.w * 0.5, y.d * 0.5)
	y.put(&"well", c.x, c.y, OUT, 0.8)
	y.keep(y.entry - 1.8, y.entry + 1.8, -0.5, c.y - 2.0)
	for side: float in [-1.0, 1.0]:
		y.put(&"banner_pole", y.entry + side * 2.6, 1.0)
		y.put(&"stocks", c.x + side * 4.0, c.y - 2.0, IN)
	y.put(&"gatehouse", c.x, y.d - 4.0, OUT, 0.0)
	y.row(&"siege", Vector2(3.0, 5.0), Vector2(3.0, y.d - 5.0), 5.0, RIGHT)
	y.row(&"market_stall", Vector2(y.w - 1.8, 4.0), Vector2(y.w - 1.8, y.d - 9.0), 4.2, LEFT)
	y.put(&"forge", y.w - 3.0, y.d - 4.0, LEFT)
	y.row(&"hay", Vector2(2.0, y.d - 1.8), Vector2(7.0, y.d - 1.8), 2.6)
	y.row(&"barrels", Vector2(y.w - 7.0, y.d - 1.2), Vector2(y.w - 3.0, y.d - 1.2), 2.0)
