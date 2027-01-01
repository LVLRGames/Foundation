extends MarionetteSolverAdapter

## Puts a Marionette intent on the bones of the character. Keeps the last two physics ticks and shows
## what lies between them, so that limbs and feet stay smooth and planted at any frame rate.
## The add-on's own adapter leaves the pelvis where it is and aims no elbows; the city needs both.

enum {ROOT, PELVIS, LEFT_FOOT, RIGHT_FOOT, LEFT_HAND, RIGHT_HAND}
enum {FACING, HIPS, CHEST, HEAD}

## Two bones and what hangs on them. `aim` turns a frame made of the bone's direction and the hinge of its
## joint into the bone's own axes.
class Limb:
	var bones: Array[int] = []
	var is_arm := false
	var root := Vector3.ZERO
	var lengths := Vector2.ONE
	var aims: Array[Basis] = []
	var mount := Basis.IDENTITY

var _limbs: Array[Limb] = []
var _spine: Array[int] = []
var _rest: Array[Vector3] = []
## From where Marionette has the hips of somebody who stands to where this model has them. The boots are
## part of the shins, so soles are only flat when the legs are as straight as in the model.
var _seat := 0.0
var _points: Array[PackedVector3Array] = []
var _turns: Array[Array] = []


func bind(target_skeleton: Skeleton3D, target_profile: MarionetteRigProfile) -> PackedStringArray:
	skeleton = target_skeleton
	profile = target_profile
	var errors := profile.validate(skeleton)
	if not errors.is_empty():
		return errors
	_limbs.clear()
	_spine.clear()
	_rest.clear()
	for semantic: StringName in [&"pelvis", &"chest", &"upper_chest", &"neck"]:
		_spine.append(skeleton.find_bone(profile.bone(semantic)))
		if _spine[-1] < 0:
			return PackedStringArray(["The character needs a bone for %s" % semantic])
		_rest.append(skeleton.get_bone_global_rest(_spine[-1]).origin)
	for names: Array in [[&"left_upper_leg", &"left_lower_leg", &"left_foot"], [&"right_upper_leg", &"right_lower_leg", &"right_foot"],
			[&"left_upper_arm", &"left_lower_arm", &"left_hand"], [&"right_upper_arm", &"right_lower_arm", &"right_hand"]]:
		_limbs.append(_limb(names, _limbs.size() > 1))
	_seat = _rest[0].y - profile.metrics.leg_length * 0.94
	return errors


func _limb(names: Array, is_arm: bool) -> Limb:
	var limb := Limb.new()
	limb.is_arm = is_arm
	var rests: Array[Transform3D] = []
	for semantic: StringName in names:
		limb.bones.append(skeleton.find_bone(profile.bone(semantic)))
		rests.append(skeleton.get_bone_global_rest(limb.bones[-1]))
	limb.root = rests[0].origin
	limb.lengths = Vector2(rests[0].origin.distance_to(rests[1].origin), rests[1].origin.distance_to(rests[2].origin))
	limb.mount = skeleton.get_bone_global_rest(skeleton.get_bone_parent(limb.bones[0])).basis.orthonormalized()
	var hinge := _hinge(is_arm, rests[0].origin.direction_to(rests[2].origin))
	for index in 2:
		limb.aims.append(_frame(rests[index].origin.direction_to(rests[index + 1].origin), hinge).transposed() * rests[index].basis.orthonormalized())
	return limb


## Takes over the pose of this tick. Metres, in the space of the character: -z ahead, the ground at 0.
func solve(intent: MarionetteMotionIntent) -> void:
	var metrics := profile.metrics
	var points := PackedVector3Array([
		intent.world_anchor.origin,
		metrics.body_to_metres(intent.pelvis_position) + Vector3.UP * _seat,
		metrics.limb_to_metres(intent.left_foot_position, false),
		metrics.limb_to_metres(intent.right_foot_position, false),
		metrics.limb_to_metres(intent.left_hand_position, true),
		metrics.limb_to_metres(intent.right_hand_position, true),
	])
	var turns := [
		intent.world_anchor.basis.get_rotation_quaternion(), intent.pelvis_rotation, intent.chest_rotation,
		Basis.looking_at(intent.look_target).get_rotation_quaternion(),
	]
	if _points.is_empty():
		_points = [points, points]
		_turns = [turns, turns]
	_points = [_points[1], points]
	_turns = [_turns[1], turns]


## Forgets the tick before, so that nothing is drawn on the way from the old place to the new one.
func jump() -> void:
	_points.clear()
	_turns.clear()


## Where the head is now, in the world.
func head() -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(_spine[3]).translated_local(Vector3.UP * 0.2).origin


## Draws the pose `far` of the way from the last tick but one to the last.
func show(model: Node3D, far: float) -> void:
	if _points.is_empty():
		return
	var points := PackedVector3Array()
	for index in 6:
		points.append(_points[0][index].lerp(_points[1][index], far))
	var turns: Array[Quaternion] = []
	for index in 4:
		turns.append((_turns[0][index] as Quaternion).slerp(_turns[1][index], far))
	# The model looks along +z.
	model.global_transform = Transform3D(Basis(turns[FACING]) * Basis(Vector3.UP, PI), points[ROOT])
	for index in range(1, 6):
		points[index] = Vector3(-points[index].x, points[index].y, -points[index].z)
	for index in range(1, 4):
		turns[index] = Quaternion(-turns[index].x, turns[index].y, -turns[index].z, turns[index].w)

	var hips := Basis(turns[HIPS])
	var waist := Basis(turns[HIPS] * Quaternion.IDENTITY.slerp(turns[CHEST], 0.5))
	var chest := Basis(turns[HIPS] * turns[CHEST])
	var at := points[PELVIS]
	skeleton.set_bone_pose_position(_spine[0], at)
	skeleton.set_bone_pose_rotation(_spine[0], turns[HIPS])
	skeleton.set_bone_pose_rotation(_spine[1], (hips.transposed() * waist).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(_spine[2], (waist.transposed() * chest).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(_spine[3], (chest.transposed() * Basis(turns[HEAD])).get_rotation_quaternion())
	var breast := at + hips * (_rest[1] - _rest[0]) + waist * (_rest[2] - _rest[1])
	for index in 4:
		var limb := _limbs[index]
		if limb.is_arm:
			# Hands are given for an upright body and go along with the chest.
			_bend(limb, breast + chest * (limb.root - _rest[2]), breast + chest * (points[LEFT_FOOT + index] - _rest[2]), chest)
		else:
			_bend(limb, at + hips * (limb.root - _rest[0]), points[LEFT_FOOT + index], hips)


func _bend(limb: Limb, root: Vector3, goal: Vector3, parent: Basis) -> void:
	var upper := limb.lengths.x
	var lower := limb.lengths.y
	var way := goal - root
	var far := clampf(way.length(), absf(upper - lower) + 0.02, (upper + lower) * 0.998)
	way = way.normalized()
	var hinge := _hinge(limb.is_arm, way)
	var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
	var joint := way * along + hinge.cross(way) * sqrt(maxf(upper * upper - along * along, 0.0))
	var first := _frame(joint / upper, hinge) * limb.aims[0]
	var second := _frame((way * far - joint) / lower, hinge) * limb.aims[1]
	skeleton.set_bone_pose_rotation(limb.bones[0], ((parent * limb.mount).transposed() * first).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(limb.bones[1], (first.transposed() * second).get_rotation_quaternion())


## The axis a knee or an elbow turns around: knees bend forward, elbows point back and never up in front.
static func _hinge(is_arm: bool, way: Vector3) -> Vector3:
	var hinge := way.cross(Vector3.FORWARD) + Vector3(0.6, 0.0, 0.0) if is_arm else Vector3.LEFT
	return (hinge - way * hinge.dot(way)).normalized()


static func _frame(along: Vector3, hinge: Vector3) -> Basis:
	var side := (hinge - along * hinge.dot(along)).normalized()
	return Basis(side, along, side.cross(along))
