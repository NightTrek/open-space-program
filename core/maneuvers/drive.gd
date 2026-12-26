extends RefCounted
## Read-only adapter to the active propulsion regions and flywheels.
## Isolated tanks, disabled motors and unlit stages have no active budget.
const Craft = preload("res://core/rigid/craft.gd")
const Bank = preload("res://core/maneuvers/bank.gd")
const F = Craft.F


static func clone(source: Craft) -> Craft:
	var copy := Craft.new(source._library)
	if not copy.restore(source.snapshot()):
		return null
	copy.reference = source.reference
	return copy


static func read(craft: Craft) -> Dictionary:
	var s := craft.state
	var controls: Dictionary = s.controls.duplicate()
	controls.throttle = 1.0
	var groups := Craft.Propulsion.demand(craft._rows, controls, Craft.O.sample(s), craft._library)
	Bank.meter(groups)
	var result := {"thrust_n": 0.0, "gross_n": 0.0, "flow_kg_s": 0.0, "wheel_nm": 0.0, "wheel_capacity_nms": 0.0,
		"gimbal_rad": 0.0, "gimbal_nm": 0.0, "usable_kg": 0.0, "available_mps": 0.0,
		"exhaust_mps": 0.0, "solid": false, "spool_s": 0.0, "direction": [0.0, 1.0, 0.0]}
	for a in craft._rows.values():
		if a.r.enabled:
			result.wheel_nm += a.d.specs.get("torque_nm", 0.0)
			result.wheel_capacity_nms += a.d.specs.get("momentum_nms", 0.0)
	var force := F.ZERO
	for group in groups.values():
		if group.stock <= 0.0 or group.motors.is_empty():
			continue
		var feeding := false
		for motor in group.motors:
			if motor.target <= 0.0:
				continue
			feeding = true
			var a: Dictionary = motor.a
			var e: Dictionary = a.d.engine
			var r := F.add(F.add(a.r.p_m, F.rotate(a.r.q, F.array(e.point_m))), s.com_m, -1.0)
			var direction := F.rotate(a.r.q, F.array(e.direction))
			var rating: float = motor.perf.thrust_n * motor.target
			force = F.add(force, direction, rating)
			var arm := absf(F.dot(r, direction)) * sin(e.gimbal_rad)
			result.solid = result.solid or a.d.propellant == "solid"
			result.gross_n += rating
			result.flow_kg_s += motor.perf.flow_kg_s * motor.target
			result.gimbal_nm += arm * rating
			result.gimbal_rad += e.gimbal_rad * rating
			result.spool_s = maxf(result.spool_s, e.get("spool_s", 0.0))
		if feeding:
			result.usable_kg += group.stock
	var net := F.norm(force)
	if net > Bank.BASIS_EPSILON * result.gross_n:
		result.thrust_n = net
		result.direction = F.scale(force, 1.0 / net)
	if result.flow_kg_s > 0 and result.usable_kg > 0:
		result.gimbal_rad /= result.gross_n
		result.exhaust_mps = result.thrust_n / result.flow_kg_s
		result.available_mps = result.exhaust_mps * log(s.mass_kg / (s.mass_kg - result.usable_kg))
	return result


static func cost(mass: float, speed: float, exhaust: float) -> float:
	return mass * (1.0 - exp(-speed / exhaust)) if exhaust > 0 else 0.0


static func set_input(craft: Craft, key: String, value: float) -> void:
	if craft.state.controls[key] != value:
		craft.command(key, value)


static func neutral(craft: Craft) -> void:
	craft.command("cut")
	for key in ["pitch", "roll", "yaw", "damping"]:
		set_input(craft, key, 0.0)
