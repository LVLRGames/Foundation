extends StaticBody3D

## All doors of one building that open and shut: the street door, garage doors and those between rooms.
## One node with a few instanced meshes, however many doors there are. The plan (BuildingPlan.doors) keeps
## which are open, so they stay as they were left when the building is taken down and built again.
## ponytail: an open leaf stops nobody; give it a shape of its own if doors are to shield from anything.

const Kit = preload("res://addons/foundation/city/city_kit.gd")

const GROUP := &"foundation_doors"
## How far from the middle of a door somebody can reach for it, by kind.
const REACH := {&"street": 2.0, &"room": 1.7, &"vault": 2.4, &"gate": 3.4, &"cell": 1.7, &"garage": 3.0}
const SECONDS := {&"street": 0.45, &"room": 0.4, &"vault": 2.2, &"gate": 1.6, &"cell": 0.7, &"garage": 1.6}
const ANGLE := deg_to_rad(96.0)
var doors: Array[Dictionary] = []
## Per door: how far it is open, its leaves as [multimesh, number, box, hinge, side], and its shape.
var _far := PackedFloat32Array()
var _leaves: Array[Array] = []
var _shapes := PackedInt32Array()


func setup(plan: Array[Dictionary], kit: RefCounted, outdoors: Material, indoors: Material) -> void:
	doors = plan
	add_to_group(GROUP)
	var batches: Dictionary = {}
	for index in doors.size():
		var door := doors[index]
		var asset: StringName = door["asset"]
		var frame := Kit.door_part(asset, "_frame")
		# That of a cell stands among the furniture, and that of a garage in the yard.
		if not door["kind"] in [&"cell", &"garage"]:
			(batches.get_or_add([frame, door["kind"]], []) as Array).append([hung(door), -1])
		_leaves.append([])
		var whole := AABB()
		for side: String in leaves(door):
			var leaf: StringName = leaves(door)[side][0]
			var low: Array = Kit.PIECES[leaf]["min"]
			var high: Array = Kit.PIECES[leaf]["max"]
			var box := AABB(Vector3(low[0], low[1], low[2]), Kit.SIZES[leaf])
			var hinge: Vector3 = leaves(door)[side][1]
			(batches.get_or_add([leaf, door["kind"]], []) as Array).append([hung(door), index])
			_leaves[index].append([null, 0, box, hinge, 1.0 if side.is_empty() else -1.0])
			whole = AABB(box.position + hinge, box.size) if side.is_empty() else whole.merge(AABB(box.position + hinge, box.size))
			batches[[leaf, door["kind"]]][-1].append(_leaves[index][-1])
		# Garage doors go up when somebody comes near, all others are found as they were left.
		_far.append(1.0 if door["open"] and door["kind"] != &"gate" else 0.0)
		var shape := BoxShape3D.new()
		shape.size = Vector3(whole.size.x, whole.size.y, 0.12) * (door["scale"] as Vector3)
		var owner_id := create_shape_owner(self)
		shape_owner_add_shape(owner_id, shape)
		shape_owner_set_transform(owner_id, (door["frame"] as Transform3D).translated_local(whole.get_center() * (door["scale"] as Vector3)))
		_shapes.append(owner_id)
	for key: Array in batches:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = kit.mesh(key[0])
		many.instance_count = batches[key].size()
		for number in batches[key].size():
			var entry: Array = batches[key][number]
			many.set_instance_transform(number, entry[0])
			if entry[1] >= 0:
				entry[2][0] = many
				entry[2][1] = number
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = many
		if many.mesh.get_surface_count() == 1:
			instance.material_override = indoors if key[1] in [&"room", &"cell", &"vault"] else outdoors
		add_child(instance)
	for index in doors.size():
		_show(index)
	set_process(doors.any(func(door: Dictionary) -> bool: return door["kind"] == &"gate" and door["open"]))


## The moving parts of a door and where each hangs, by side ("" or "_right").
static func leaves(door: Dictionary) -> Dictionary:
	var out := {}
	for side: String in ["", "_right"]:
		var leaf := Kit.door_part(door["asset"], "_leaf" + side)
		if not leaf.is_empty():
			var hinge := Kit.anchor(Kit.door_part(door["asset"], "_frame"), "hinge" + side)
			# A garage has its middle behind its door.
			out[side] = [leaf, Vector3(hinge.x, hinge.y, 0.0) if door["kind"] == &"garage" else hinge]
	return out


static func hung(door: Dictionary) -> Transform3D:
	return (door["frame"] as Transform3D).scaled_local(door["scale"])


## The door within reach that somebody at `point` who looks `ahead` means, or -1.
func find(point: Vector3, ahead := Vector3.ZERO) -> int:
	var best := -1
	var score := INF
	for index in doors.size():
		var way: Vector3 = doors[index]["frame"].origin - point
		if way.y < -1.7 or way.y > 0.4:
			continue
		way.y = 0.0
		var here := way.length() - way.normalized().dot(ahead) * 0.7
		if way.length() < REACH[doors[index]["kind"]] and here < score:
			score = here
			best = index
	return best


## Opens or shuts a door. It stays open while whoever asks stands in it.
func use(index: int, who := Vector3.INF) -> void:
	var door := doors[index]
	if door["open"] and who.is_finite():
		var local := (door["frame"] as Transform3D).affine_inverse() * who
		var half: float = Kit.SIZES[door["asset"]].x * (door["scale"] as Vector3).x * 0.5
		if absf(local.z) < 0.55 and absf(local.x) < half + 0.3:
			return
	door["open"] = not door["open"]
	set_process(true)


func _process(delta: float) -> void:
	var moving := false
	for index in doors.size():
		var goal := 1.0 if doors[index]["open"] else 0.0
		if _far[index] != goal:
			_far[index] = move_toward(_far[index], goal, delta / SECONDS[doors[index]["kind"]])
			_show(index)
			moving = true
	set_process(moving)


func _show(index: int) -> void:
	var door := doors[index]
	var far := smoothstep(0.0, 1.0, _far[index])
	shape_owner_set_disabled(_shapes[index], _far[index] > 0.35)
	for leaf: Array in _leaves[index]:
		(leaf[0] as MultiMesh).set_instance_transform(leaf[1], hung(door) * Transform3D(Basis.IDENTITY, leaf[3]) * swung(door, far, leaf[4], leaf[2]))


## How a leaf has moved from where it hangs when the door is that `far` open. `side` is -1 for a right leaf.
static func swung(door: Dictionary, far: float, side: float, box: AABB) -> Transform3D:
	var move := Transform3D.IDENTITY
	match Kit.opens(door["asset"]):
		"slide":
			move.origin.x = side * door.get("slide", -1.0) * box.size.x * 0.96 * far
		"lift":
			# The curtain hangs from its origin.
			move.basis = Basis.from_scale(Vector3(1.0, 1.0 - 0.94 * far, 1.0))
		"tilt":
			# Out at the foot would hit a car on the drive: it swings in and up under the ceiling.
			move = Transform3D(Basis(Vector3.RIGHT, PI * 0.5 * far), Vector3(0.0, 0.03 * far, -0.19 * minf(far * 2.0, 1.0)))
		"curtain":
			move.basis = Basis.from_scale(Vector3(1.0 - 0.75 * far, 1.0, 1.0))
		"vanish":
			move = Transform3D(Basis.from_scale(Vector3.ONE * (1.0 - 0.98 * far)), box.get_center() * 0.98 * far)
		_:
			move.basis = Basis(Vector3.UP, -ANGLE * far * side * door["into"])
	return move
