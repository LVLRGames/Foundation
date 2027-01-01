extends Camera3D

## The player's view: through their own eyes, or from behind over the right shoulder. A child of the head,
## which the mouse turns. From behind it comes as close as walls, ceilings and the ground ask for.

const DISTANCE := 3.3
## From the eyes to the point the camera looks past, to the right and up.
const SHOULDER := Vector3(0.45, 0.15, 0.0)
## Room around the camera. Its near plane needs 0.1 m.
const ROOM := 0.2
const OWN_EYES := 75.0
const FROM_BEHIND := 65.0

var from_behind := false:
	set(value):
		from_behind = value
		fov = FROM_BEHIND if value else OWN_EYES
		transform = Transform3D.IDENTITY
		jump()

var _query := PhysicsShapeQueryParameters3D.new()
var _was := Vector3.ZERO
var _is := Vector3.ZERO
var _height := 0.0
var _side := 1.0
var _far := 1.0


func _init() -> void:
	near = 0.05
	fov = OWN_EYES
	var ball := SphereShape3D.new()
	ball.radius = ROOM
	_query.shape = ball
	_query.collision_mask = 1


func _ready() -> void:
	_query.exclude = [_body().get_rid()]


func _physics_process(_delta: float) -> void:
	_was = _is
	_is = _body().global_position


func _process(delta: float) -> void:
	if from_behind and current:
		_follow(delta)


## Call this after the player was put somewhere else: the camera is there at once.
func jump() -> void:
	if is_inside_tree():
		_is = _body().global_position
		_was = _is
		_height = _is.y
		_side = 1.0
		_far = 1.0
		if from_behind:
			_follow(0.0)


func _follow(delta: float) -> void:
	var at := _was.lerp(_is, Engine.get_physics_interpolation_fraction())
	# Steps and kerbs do not shake the view.
	_height = clampf(lerpf(_height, at.y, 1.0 - exp(-14.0 * delta)), at.y - 0.25, at.y + 0.1)
	at.y = _height + (get_parent() as Node3D).position.y
	var turn := (get_parent() as Node3D).global_basis
	# First to the shoulder, then back: where there is no room behind, the head is still not in the way.
	_side = _closer(_side, at, turn * SHOULDER, delta)
	at += turn * SHOULDER * _side
	_far = _closer(_far, at, turn.z * DISTANCE, delta)
	global_transform = Transform3D(turn, at + turn.z * DISTANCE * _far)


## How much of the way is free: at once when that is less than before, and slowly when it is more.
func _closer(before: float, from: Vector3, way: Vector3, delta: float) -> float:
	_query.transform.origin = from
	_query.motion = way
	var free := get_world_3d().direct_space_state.cast_motion(_query)[0]
	return free if free < before else lerpf(before, free, 1.0 - exp(-6.0 * delta))


func _body() -> CharacterBody3D:
	return get_parent().get_parent() as CharacterBody3D
