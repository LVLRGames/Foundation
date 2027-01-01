extends MarionetteMotionRule

## What the gait of Marionette leaves open for this character: a run with a flight phase and bent arms,
## jumping, falling, swimming, breathing, and hips and feet that settle on steps and slopes.
## Lengths are in legs or arms like everywhere in an intent, angles in radians, -z is ahead.

## A foot from leaving the ground to touching it again at a run, seen from the side.
const RUN_SWING: Array[Vector3] = [Vector3(0.0, 0.12, 0.4), Vector3(0.0, 0.52, 0.72), Vector3(0.0, 0.62, 0.2), Vector3(0.0, 0.42, -0.5), Vector3(0.0, 0.0, -0.42)]
## Hands of a swimmer: ahead, out, in front of the chest, and ahead again.
const STROKE: Array[Vector3] = [Vector3(0.45, 2.85, -0.25), Vector3(1.35, 2.45, -0.3), Vector3(0.7, 1.75, -0.5), Vector3(0.4, 2.2, -0.55)]
## Seconds in which a foot glides to a new place when it has to jump there.
const SETTLE := 0.07

## Height of the water above the soles in metres, or less than nothing.
var water := -INF
## Where the head looks relative to the body: to the left and up.
var gaze := Vector2.ZERO

var _time := 0.0
var _air := 0.0
var _swim := 0.0
var _sink := 0.0
var _rise := 0.0
var _left_leads := true
var _look := Vector2.ZERO
var _ground := Vector2.ZERO
var _seen := PackedVector3Array()
var _slip := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])


func reset() -> void:
	_seen.clear()
	_slip.fill(Vector3.ZERO)
	_air = 0.0
	_swim = 0.0
	_sink = 0.0
	_ground = Vector2.ZERO


func modify(intent: MarionetteMotionIntent, context: Dictionary) -> void:
	var delta: float = context["delta"]
	var metrics: MarionetteBodyMetrics = context["metrics"]
	var terrain: MarionetteTerrainSampler = context["terrain"]
	var style: MarionetteLocomotionStyle = (context["owner"] as MarionetteAnimator3D).locomotion_style
	_time += delta
	var swimming := water > 0.0
	if intent.grounded:
		_left_leads = intent.phase > 0.5
	_air = lerpf(_air, float(not intent.grounded and not swimming), MarionetteMath.exp_decay_rate(14.0, delta))
	_swim = lerpf(_swim, float(swimming), MarionetteMath.exp_decay_rate(7.0, delta))
	_rise = lerpf(_rise, clampf(intent.velocity.y / 5.0, -1.0, 1.0), MarionetteMath.exp_decay_rate(12.0, delta))
	var run := smoothstep(2.0, 5.0, intent.speed) * (1.0 - _swim)
	_stand(intent, terrain, metrics, delta)
	_breathe(intent, 1.0 - clampf(intent.speed, 0.0, 1.0))
	if run > 0.001:
		_run(intent, style.planted_fraction, run)
		if intent.grounded:
			_clear_steps(intent, context)
	_keep_feet(intent, metrics, delta)
	if _air > 0.001:
		_fly(intent, run)
	if _swim > 0.001:
		_paddle(intent, metrics)
	_look = _look.lerp(Vector2(clampf(gaze.x, -1.1, 1.1) * float(absf(gaze.x) < 2.2), clampf(gaze.y, -0.6, 0.6)), MarionetteMath.exp_decay_rate(7.0, delta))
	intent.look_target = Vector3(-sin(_look.x), tan(_look.y), -cos(_look.x))
	intent.chest_rotation *= Quaternion(Vector3.UP, _look.x * 0.2)


## The hips come down to the lower foot, as far as the ground is from where the body stands.
func _stand(intent: MarionetteMotionIntent, terrain: MarionetteTerrainSampler, metrics: MarionetteBodyMetrics, delta: float) -> void:
	var feet := [terrain.left, terrain.right]
	for index in 2:
		var contact: MarionetteTerrainSampler.FootContact = feet[index]
		var level := (contact.anchor.y - intent.world_anchor.origin.y) / metrics.leg_length if intent.grounded and contact.collider != null else 0.0
		_ground[index] = lerpf(_ground[index], clampf(level, -0.9, 0.9), MarionetteMath.exp_decay_rate(18.0, delta))
	_sink = lerpf(_sink, minf(_ground.x, _ground.y), MarionetteMath.exp_decay_rate(12.0, delta))
	intent.pelvis_position.y += _sink * metrics.leg_length / metrics.hip_height


func _breathe(intent: MarionetteMotionIntent, still: float) -> void:
	var breath := sin(_time * 1.9) * still
	intent.pelvis_position.y += breath * 0.006
	intent.pelvis_position.x += sin(_time * 0.7) * 0.05 * still
	intent.chest_rotation *= Quaternion(Vector3.RIGHT, breath * 0.022)
	intent.left_hand_position += Vector3(-0.02, 0.025, -0.01) * breath
	intent.right_hand_position += Vector3(0.02, 0.025, -0.01) * breath


func _run(intent: MarionetteMotionIntent, planted: float, run: float) -> void:
	var sprint := clampf((intent.speed - 6.0) / 4.8, 0.0, 1.0)
	var swing := cos(intent.phase * TAU)
	intent.left_foot_position = _run_foot(intent.phase, planted, intent.left_foot_position, _ground.x, run)
	intent.right_foot_position = _run_foot(intent.phase + 0.5, planted, intent.right_foot_position, _ground.y, run)
	# Lowest over the standing foot, highest between two steps.
	intent.pelvis_position.y -= (0.05 + 0.05 * cos((intent.phase - planted * 0.5) * 2.0 * TAU)) * run
	var twist := Quaternion(Vector3.UP, -0.2 * swing * run)
	intent.pelvis_rotation = twist * intent.pelvis_rotation * Quaternion(Vector3.RIGHT, -lerpf(0.07, 0.2, sprint) * run)
	intent.chest_rotation = twist.inverse() * twist.inverse() * intent.chest_rotation * Quaternion(Vector3.RIGHT, -0.08 * run)
	intent.left_hand_position = intent.left_hand_position.lerp(_run_hand(-1.0, -swing, sprint), run)
	intent.right_hand_position = intent.right_hand_position.lerp(_run_hand(1.0, swing, sprint), run)


func _run_foot(phase: float, planted: float, foot: Vector3, ground: float, run: float) -> Vector3:
	var step := MarionetteMath.wrap_phase(phase)
	var side := foot.x * (1.0 - 0.25 * run)
	if step < planted:
		# The heel leaves the ground before the toes do.
		var late := maxf(step / planted * 2.0 - 1.0, 0.0)
		return Vector3(side, foot.y + 0.12 * late * late * run, foot.z)
	var far := (step - planted) / (1.0 - planted) * 4.0
	var index := mini(int(far), 3)
	var key := MarionetteMath.catmull_rom(RUN_SWING[maxi(index - 1, 0)], RUN_SWING[index], RUN_SWING[index + 1], RUN_SWING[mini(index + 2, 4)], far - index)
	return Vector3(side, lerpf(foot.y, maxf(key.y, 0.0) + ground, run), lerpf(foot.z, key.z, run))


## Marionette felt for the ground where a walking foot would be. A running foot on its way is elsewhere,
## and goes over the step that is there.
func _clear_steps(intent: MarionetteMotionIntent, context: Dictionary) -> void:
	var owner := context["owner"] as MarionetteAnimator3D
	var metrics: MarionetteBodyMetrics = context["metrics"]
	var terrain: MarionetteTerrainSampler = context["terrain"]
	var space := owner.get_world_3d().direct_space_state
	for is_left: bool in [true, false]:
		if (terrain.left if is_left else terrain.right).planted:
			continue
		var foot := intent.left_foot_position if is_left else intent.right_foot_position
		var at := intent.world_anchor * metrics.limb_to_metres(foot, false)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at, owner.terrain_settings.collision_mask, [(owner.get_parent() as CollisionObject3D).get_rid()]))
		if hit.is_empty():
			continue
		foot.y += ((hit["position"] as Vector3).y - at.y) / metrics.leg_length
		if is_left:
			intent.left_foot_position = foot
		else:
			intent.right_foot_position = foot


## A hand between its way back (-1) and its way forward (1), the elbow bent.
func _run_hand(side: float, far: float, sprint: float) -> Vector3:
	return Vector3(side * lerpf(0.78, 0.66, far * 0.5 + 0.5), 1.35 + 0.3 * far + 0.45 * far * far, -0.62 * far * (1.0 + 0.15 * sprint) - 0.12 * (1.0 - far * far))


## A foot that is given a new place from one tick to the next glides there.
func _keep_feet(intent: MarionetteMotionIntent, metrics: MarionetteBodyMetrics, delta: float) -> void:
	var feet := PackedVector3Array([
		intent.world_anchor * metrics.limb_to_metres(intent.left_foot_position, false),
		intent.world_anchor * metrics.limb_to_metres(intent.right_foot_position, false),
	])
	if _seen.is_empty() or _air > 0.5 or _swim > 0.5:
		_slip.fill(Vector3.ZERO)
	else:
		for index in 2:
			var move := feet[index] - _seen[index]
			if move.length() > (intent.speed * 4.0 + 1.5) * delta:
				_slip[index] -= move
			_slip[index] = MarionetteMath.clamp_vector_length(_slip[index], 0.5) * exp(-delta / SETTLE)
	_seen = feet
	for index in 2:
		var shift := intent.world_anchor.basis.inverse() * (_slip[index] + Vector3.UP * minf(Vector2(_slip[index].x, _slip[index].z).length() * 0.35, 0.1))
		shift = Vector3(shift.x / metrics.hip_width, shift.y / metrics.leg_length, shift.z / metrics.leg_length)
		if index == 0:
			intent.left_foot_position += shift
		else:
			intent.right_foot_position += shift


## Knees up and arms out on the way up, legs down for the ground and arms up on the way down.
func _fly(intent: MarionetteMotionIntent, run: float) -> void:
	var up := maxf(_rise, 0.0)
	var down := maxf(-_rise, 0.0)
	var lead := Vector3(0.5, lerpf(0.42, 0.14, down), lerpf(-0.12, -0.5, run) * (1.0 - 0.5 * down))
	var trail := Vector3(0.5, lerpf(0.16, 0.3, run) * (1.0 - 0.5 * down), lerpf(0.12, 0.75, run) * (1.0 - 0.6 * down))
	var left := lead if _left_leads else trail
	var right := trail if _left_leads else lead
	intent.left_foot_position = intent.left_foot_position.lerp(Vector3(-left.x, left.y, left.z), _air)
	intent.right_foot_position = intent.right_foot_position.lerp(Vector3(right.x, right.y, right.z), _air)
	var hand := Vector3(0.95 + 0.35 * down, 1.2 + 0.2 * up + 0.75 * down, -0.1 - 0.25 * up)
	intent.left_hand_position = intent.left_hand_position.lerp(Vector3(-hand.x, hand.y, hand.z + (0.35 if _left_leads else -0.15) * run), _air)
	intent.right_hand_position = intent.right_hand_position.lerp(Vector3(hand.x, hand.y, hand.z + (-0.15 if _left_leads else 0.35) * run), _air)
	intent.chest_rotation *= Quaternion(Vector3.RIGHT, (0.06 * up - 0.16 * down) * _air)


## Upright and treading water on the spot, stretched out with strokes of both arms on the way.
func _paddle(intent: MarionetteMotionIntent, metrics: MarionetteBodyMetrics) -> void:
	var going := clampf(intent.speed / 3.0, 0.0, 1.0)
	var lean := Quaternion(Vector3.RIGHT, -1.05 * going)
	# The neck stays at the surface however flat the body lies.
	var spine := metrics.torso_length + 0.1
	var hips := Vector3(0.0, water - spine * cos(1.05 * going) + 0.02 * sin(_time * 1.7), 0.0)
	intent.pelvis_position = intent.pelvis_position.lerp(Vector3(0.0, hips.y / metrics.hip_height, 0.0), _swim)
	intent.pelvis_rotation = intent.pelvis_rotation.slerp(lean, _swim)
	intent.chest_rotation = intent.chest_rotation.slerp(Quaternion(Vector3.RIGHT, 0.2 * going), _swim)
	var beat := _time * lerpf(5.0, 9.0, going)
	var feet := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		var kick := Vector3(0.0, -0.84 + 0.1 * cos(beat) * side * (1.0 - going), lerpf(0.3, 0.2, going) * sin(beat) * side)
		var foot := hips / metrics.leg_length + Quaternion(Vector3.RIGHT, -1.2 * going) * kick
		feet.append(Vector3(side * 0.5, foot.y, foot.z))
	intent.left_foot_position = intent.left_foot_position.lerp(feet[0], _swim)
	intent.right_foot_position = intent.right_foot_position.lerp(feet[1], _swim)
	var far := fposmod(_time * 0.9, 1.0) * 4.0
	var index := int(far)
	var stroke := MarionetteMath.catmull_rom(STROKE[posmod(index - 1, 4)], STROKE[index], STROKE[(index + 1) % 4], STROKE[(index + 2) % 4], far - index)
	var hand := Vector3(1.25 + 0.3 * sin(_time * 3.2), 1.75 + 0.08 * cos(_time * 3.2), -0.45).lerp(stroke, going)
	intent.left_hand_position = intent.left_hand_position.lerp(Vector3(-hand.x, hand.y, hand.z), _swim)
	intent.right_hand_position = intent.right_hand_position.lerp(hand, _swim)
