extends Node3D

## A working elevator: one car, one sliding door per floor. The local origin is the shaft centre at
## ground-floor height and +z points out through the doors. Send the car with call_to().

const SPEED := 2.0
const DOOR_SECONDS := 0.5
const DOOR_SIZE := Vector3(1.1, 2.4, 0.06)
## How far in front of a door somebody counts as waiting for the car.
const REACH := 1.8

var heights: Array[float] = []
var half := Vector2.ONE
var target := 0
var _car: AnimatableBody3D
var _doors: Array[StaticBody3D] = []
var _door := 0
var _open := 1.0
var _sign: Label3D


## `floor_heights` are relative to the ground floor.
func setup(floor_heights: Array[float], half_size: Vector2, car_mesh: Mesh, door_material: Material) -> void:
	heights = floor_heights
	half = half_size
	_car = AnimatableBody3D.new()
	_car.name = "Car"
	add_child(_car)
	var visual := MeshInstance3D.new()
	visual.mesh = car_mesh
	_car.add_child(visual)
	for part: Array in car_parts(half):
		_add_box(_car, part[0], part[1])
	_sign = Label3D.new()
	_sign.font = preload("res://addons/foundation/city/pixel/Silkscreen-Regular.ttf")
	_sign.font_size = 16
	_sign.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_sign.outline_size = 4
	_sign.pixel_size = 0.008
	_sign.position = Vector3(0.0, 1.9, -half.y + 0.16)
	_car.add_child(_sign)
	for height in heights:
		var door := StaticBody3D.new()
		door.name = "Door%d" % _doors.size()
		door.position = Vector3(0.0, height + DOOR_SIZE.y * 0.5, half.y)
		add_child(door)
		_add_box(door, Vector3.ZERO, DOOR_SIZE)
		var panel := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = DOOR_SIZE
		box.material = door_material
		panel.mesh = box
		door.add_child(panel)
		_doors.append(door)
	_show_door(0, 1.0)
	_sign.text = "1"
	set_physics_process(false)


## Boxes of the car as [centre, size]: floor, ceiling, back and sides.
static func car_parts(half_size: Vector2) -> Array:
	var wide := half_size.x * 2.0 - 0.2
	var back := -half_size.y + 0.1
	var front := half_size.y - 0.1
	var middle := (back + front) * 0.5
	return [
		[Vector3(0.0, -0.04, (back + half_size.y) * 0.5), Vector3(wide, 0.1, half_size.y - back)],
		[Vector3(0.0, 2.45, middle), Vector3(wide, 0.05, front - back)],
		[Vector3(0.0, 1.2, back), Vector3(wide, 2.45, 0.05)],
		[Vector3(-wide * 0.5, 1.2, middle), Vector3(0.05, 2.45, front - back)],
		[Vector3(wide * 0.5, 1.2, middle), Vector3(0.05, 2.45, front - back)],
	]


func call_to(level: int) -> void:
	target = clampi(level, 0, heights.size() - 1)
	set_physics_process(true)


func is_inside(point: Vector3) -> bool:
	var local := to_local(point) - _car.position
	return absf(local.x) < half.x and absf(local.z) < half.y and local.y > -0.5 and local.y < 2.6


## The floor somebody at `point` could call the car to, or -1 when they are not at one of its doors.
func level_at_door(point: Vector3) -> int:
	var local := to_local(point)
	if absf(local.x) > REACH or local.z < half.y or local.z > half.y + REACH:
		return -1
	for level in range(heights.size()):
		if local.y > heights[level] - 0.5 and local.y < heights[level] + 2.6:
			return level
	return -1


## True when the car stands open at a floor.
func is_ready_at(level: int) -> bool:
	return _door == level and _open >= 1.0 and is_equal_approx(_car.position.y, heights[level])


func _physics_process(delta: float) -> void:
	if not is_equal_approx(_car.position.y, heights[target]):
		if _open > 0.0:
			if not _doorway_taken():
				_show_door(_door, _open - delta / DOOR_SECONDS)
		else:
			_car.position.y = move_toward(_car.position.y, heights[target], SPEED * delta)
			for level in range(heights.size()):
				if absf(_car.position.y - heights[level]) < 0.5:
					_sign.text = str(level + 1)
	elif _door != target and _open > 0.0:
		_show_door(_door, _open - delta / DOOR_SECONDS)
	elif _open < 1.0:
		_show_door(target, _open + delta / DOOR_SECONDS)
	else:
		set_physics_process(false)


func _show_door(level: int, open: float) -> void:
	_door = level
	_open = clampf(open, 0.0, 1.0)
	# The panel telescopes into the wall on one side.
	var width := lerpf(1.0, 0.04, _open)
	var panel := _doors[level].get_child(1) as MeshInstance3D
	panel.scale.x = width
	panel.position.x = -DOOR_SIZE.x * 0.5 * (1.0 - width)
	(_doors[level].get_child(0) as CollisionShape3D).disabled = _open > 0.0


func _doorway_taken() -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(DOOR_SIZE.x, 1.6, 0.4)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = global_transform * Transform3D(Basis.IDENTITY, _doors[_door].position)
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		if hit["collider"] is CharacterBody3D or hit["collider"] is RigidBody3D:
			return true
	return false


static func _add_box(body: PhysicsBody3D, center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = center
	body.add_child(collision)
