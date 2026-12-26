extends "res://core/rigid/craft.gd"
## A finite burn uses one throttle channel and the actual enabled valves.
## Reserve attitude propellant while the selected main engines can fire.
## With jets alone, meter only nozzles pushing in a common direction.
const BASIS_EPSILON := 1.1920928955078125e-7 # One float32 unit at 1.0.


static func _direction(motor: Dictionary) -> Vector3:
	return (motor.a.b * motor.a.d.engine.direction).normalized()


static func meter(groups: Dictionary) -> void:
	var jets := []
	var main := false
	for group in groups.values():
		if group.stock <= 0.0 or group.motors.is_empty():
			continue
		if group.motors[0].a.d.propellant == "mono":
			jets.append_array(group.motors)
		else:
			main = true
	if not jets:
		return
	var axis := Vector3.ZERO
	if not main:
		# Prefer a noseward burn. An assembly with only side or aft jets
		# can still turn to use its strongest available nozzle.
		var strongest := 0.0
		for jet in jets:
			var unit := _direction(jet)
			if unit.y > BASIS_EPSILON:
				axis = Vector3.UP
				break
			if jet.perf.thrust_n > strongest:
				strongest = jet.perf.thrust_n
				axis = unit
	for jet in jets:
		var alignment := _direction(jet).dot(axis)
		# Orthogonal float32 mount transforms can leave a rounding residual.
		jet.target *= minf(alignment, 1.0) if alignment > BASIS_EPSILON else 0.0


func _demand(air: Dictionary) -> Dictionary:
	var groups := super._demand(air)
	meter(groups)
	return groups


func run(body, boundary: int, events: Callable, measure: Callable) -> bool:
	reference = body.reference
	_adopt(body)
	var ok := advance_to_tick(boundary, 0.0, events, Callable(), measure)
	body._adopt(self)
	return ok
