class_name MarionetteTerrainSampler
extends RefCounted

class FootContact:
	var planted: bool = false
	var anchor := Vector3.ZERO
	var normal := Vector3.UP
	var collider: Object
	var local_anchor := Vector3.ZERO

var left := FootContact.new()
var right := FootContact.new()
var raw_hits: Array[Dictionary] = []
var predicted_left := Vector3.ZERO
var predicted_right := Vector3.ZERO


func reset() -> void:
	left = FootContact.new()
	right = FootContact.new()
	raw_hits.clear()


func apply(intent: MarionetteMotionIntent, metrics: MarionetteBodyMetrics, settings: MarionetteTerrainSettings,
		space_state: PhysicsDirectSpaceState3D, exclude: Array[RID] = []) -> void:
	if not settings.enabled or space_state == null:
		return
	raw_hits.clear()
	if not intent.grounded:
		left.planted = false
		right.planted = false
		return
	predicted_left = _desired_world(intent.left_foot_position, intent.world_anchor, metrics)
	predicted_right = _desired_world(intent.right_foot_position, intent.world_anchor, metrics)
	_sample_foot(intent, metrics, settings, space_state, left, true, predicted_left, exclude)
	_sample_foot(intent, metrics, settings, space_state, right, false, predicted_right, exclude)
	intent.ground_normal = MarionetteMath.safe_direction(left.normal + right.normal, Vector3.UP)


func _desired_world(normalized: Vector3, anchor: Transform3D, metrics: MarionetteBodyMetrics) -> Vector3:
	return anchor * metrics.limb_to_metres(normalized, false)


func _sample_foot(intent: MarionetteMotionIntent, metrics: MarionetteBodyMetrics, settings: MarionetteTerrainSettings,
		space: PhysicsDirectSpaceState3D, contact: FootContact, is_left: bool, desired: Vector3, exclude: Array[RID]) -> void:
	var requested_weight := intent.left_contact if is_left else intent.right_contact
	if contact.planted and is_instance_valid(contact.collider) and contact.collider is Node3D:
		contact.anchor = (contact.collider as Node3D).to_global(contact.local_anchor)
	var hip_local := metrics.body_to_metres(intent.pelvis_position)
	hip_local.x += (-metrics.hip_width * 0.5) if is_left else (metrics.hip_width * 0.5)
	var hip_world := intent.world_anchor * hip_local
	var beyond_reach := contact.planted and hip_world.distance_to(contact.anchor) > metrics.leg_length * 1.02
	var idle_recenter := contact.planted and intent.speed < 0.12 \
		and contact.anchor.distance_to(desired) > metrics.leg_length * 0.10
	# Gait release normally owns unlock. Reach protection and idle recentering
	# prevent a stopped or narrow-surface character from keeping a remote anchor.
	if contact.planted and (requested_weight < 0.5 or beyond_reach or idle_recenter):
		contact.planted = false
	var hit := _cast(space, desired, settings, metrics, exclude)
	if not _hit_is_reachable(hit, intent, settings):
		# On a ridge or stair edge, retry closer to the body center instead of
		# accepting the lower floor and stretching a leg down the side.
		var desired_local: Vector3 = intent.world_anchor.affine_inverse() * desired
		desired_local.x *= 0.35
		desired = intent.world_anchor * desired_local
		hit = _cast(space, desired, settings, metrics, exclude)
		if not _hit_is_reachable(hit, intent, settings):
			hit = {}
	if not hit.is_empty():
		var normal: Vector3 = MarionetteMath.safe_direction(hit.normal, Vector3.UP)
		var slope := rad_to_deg(acos(clampf(normal.dot(Vector3.UP), -1.0, 1.0)))
		if slope <= settings.maximum_slope_degrees:
			contact.normal = normal
			if not contact.planted and requested_weight >= 0.5:
				contact.planted = true
				contact.anchor = hit.position
				contact.collider = hit.collider
				if hit.collider is Node3D:
					contact.local_anchor = (hit.collider as Node3D).to_local(hit.position)
			elif not contact.planted:
				contact.anchor = hit.position
				# Keep the swinging sole above the sampled surface without snapping
				# it into a planted anchor. This prevents stair/ramp penetration.
				var surface_local: Vector3 = intent.world_anchor.affine_inverse() * Vector3(hit.position)
				var current_position: Vector3 = intent.left_foot_position if is_left else intent.right_foot_position
				current_position.y = maxf(current_position.y, surface_local.y / maxf(metrics.leg_length, 0.01))
				if is_left:
					intent.left_foot_position = current_position
				else:
					intent.right_foot_position = current_position
	if contact.planted:
		var local_metres := intent.world_anchor.affine_inverse() * contact.anchor
		var local_normal := intent.world_anchor.basis.inverse() * contact.normal
		var normalized := Vector3(
			local_metres.x / maxf(metrics.hip_width, 0.01),
			local_metres.y / maxf(metrics.leg_length, 0.01),
			local_metres.z / maxf(metrics.leg_length, 0.01))
		if is_left:
			intent.left_foot_position = normalized
			intent.left_foot_rotation = _foot_rotation(local_normal, settings.maximum_foot_tilt_degrees)
		else:
			intent.right_foot_position = normalized
			intent.right_foot_rotation = _foot_rotation(local_normal, settings.maximum_foot_tilt_degrees)


func _cast(space: PhysicsDirectSpaceState3D, desired: Vector3, settings: MarionetteTerrainSettings,
		metrics: MarionetteBodyMetrics, exclude: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
		desired + Vector3.UP * settings.probe_up * metrics.leg_length,
		desired - Vector3.UP * settings.probe_down * metrics.leg_length,
		settings.collision_mask,
		exclude)
	query.hit_from_inside = true
	var hit: Dictionary = space.intersect_ray(query)
	raw_hits.append({"from": query.from, "to": query.to, "hit": hit})
	return hit


func _hit_is_reachable(hit: Dictionary, intent: MarionetteMotionIntent, settings: MarionetteTerrainSettings) -> bool:
	if hit.is_empty():
		return false
	var height_delta := absf(Vector3(hit.position).y - intent.world_anchor.origin.y)
	return height_delta <= settings.maximum_step_height


func _foot_rotation(normal: Vector3, maximum_degrees: float) -> Quaternion:
	var up := MarionetteMath.safe_direction(normal, Vector3.UP)
	var angle := minf(Vector3.UP.angle_to(up), deg_to_rad(maximum_degrees))
	var axis := Vector3.UP.cross(up)
	if axis.length_squared() < MarionetteMath.EPSILON:
		return Quaternion.IDENTITY
	return Quaternion(axis.normalized(), angle)
