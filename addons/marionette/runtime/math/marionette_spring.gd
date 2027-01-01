class_name MarionetteSpring
extends RefCounted

var value := Vector3.ZERO
var velocity := Vector3.ZERO


func reset(new_value: Vector3 = Vector3.ZERO) -> void:
	value = new_value if new_value.is_finite() else Vector3.ZERO
	velocity = Vector3.ZERO


## Stable analytic critically-damped spring. Frequency is in hertz.
func step(target: Vector3, frequency: float, delta: float) -> Vector3:
	if not target.is_finite():
		return value
	var dt := clampf(delta, 0.0, 0.25)
	var omega := TAU * maxf(frequency, 0.001)
	var offset := value - target
	var decay := exp(-omega * dt)
	var temp := (velocity + offset * omega) * dt
	value = target + (offset + temp) * decay
	velocity = (velocity - temp * omega) * decay
	if not value.is_finite() or not velocity.is_finite():
		reset(target)
	return value


func step_scalar(target: float, frequency: float, delta: float) -> float:
	return step(Vector3(target, 0.0, 0.0), frequency, delta).x

