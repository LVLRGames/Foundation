class_name MarionetteMath
extends RefCounted

const EPSILON := 0.000001


static func wrap_phase(value: float) -> float:
	var wrapped := fposmod(value, 1.0)
	return 0.0 if wrapped < EPSILON or wrapped > 1.0 - EPSILON else wrapped


static func hermite(a: Vector3, tangent_a: Vector3, b: Vector3, tangent_b: Vector3, t: float) -> Vector3:
	var u := clampf(t, 0.0, 1.0)
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * a \
		+ (u3 - 2.0 * u2 + u) * tangent_a \
		+ (-2.0 * u3 + 3.0 * u2) * b \
		+ (u3 - u2) * tangent_b


static func catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var u := clampf(t, 0.0, 1.0)
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u \
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 \
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3)


static func shortest_slerp(from: Quaternion, to: Quaternion, weight: float) -> Quaternion:
	var destination := to.normalized()
	var origin := from.normalized()
	if origin.dot(destination) < 0.0:
		destination = Quaternion(-destination.x, -destination.y, -destination.z, -destination.w)
	return origin.slerp(destination, clampf(weight, 0.0, 1.0)).normalized()


static func exp_decay_rate(speed: float, delta: float) -> float:
	return 1.0 - exp(-maxf(speed, 0.0) * clampf(delta, 0.0, 0.25))


static func safe_direction(value: Vector3, fallback: Vector3 = Vector3.FORWARD) -> Vector3:
	if not value.is_finite() or value.length_squared() < EPSILON:
		return fallback.normalized()
	return value.normalized()


static func clamp_vector_length(value: Vector3, maximum: float) -> Vector3:
	if not value.is_finite() or maximum <= 0.0:
		return Vector3.ZERO
	var length := value.length()
	return value if length <= maximum else value * (maximum / length)
