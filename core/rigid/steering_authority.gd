extends RefCounted
## Read-only estimates over one guidance interval. Moments are body XYZ
## about the live mass centre, positive by the right-hand rule.
const F = preload("res://core/rigid/frame.gd")
const O = preload("res://core/rigid/orbit.gd")
const Propulsion = preload("res://core/rigid/propulsion.gd")
const AXES := [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]

var wheel_nm := 0.0
var wheel_capacity := 0.0
var gimbal_nm := 0.0
var jet_count := 0
var jet_fuel_kg := 0.0
var jets := []
var signature := []
var positive := F.ZERO.duplicate()
var negative := F.ZERO.duplicate()
var bias := F.ZERO
var jet_force := F.ZERO
var columns := []
var _wheels := []
var _gimbals := []
var _at: Vector3
var _dt: float


func _init(craft, independent: bool, dt: float) -> void:
	_at = F.vector(craft.state.com_m)
	_dt = dt
	# Keep the sampled rotor momenta separate from the next physical
	# step. A stored preview must not evolve with the vehicle.
	for a in craft._layout.wheels.values():
		_wheels.append({"h": a.r.wheel_nms.duplicate(), "torque_nm": a.d.specs.torque_nm,
			"capacity_nms": a.d.specs.momentum_nms})
		wheel_nm += a.d.specs.torque_nm
		wheel_capacity += a.d.specs.momentum_nms
		signature.append(a.r.id)
	if craft._layout.has_lit_motor():
		_propulsion(craft, independent)
	var neutral := _gimbal(F.ZERO)
	bias = F.add(bias, neutral)
	for i in 3:
		var axis: Array = AXES[i]
		var plus := F.add(_gimbal(axis), neutral, -1.0)
		var minus := F.add(_gimbal(F.scale(axis, -1.0)), neutral, -1.0)
		var response := F.scale(F.add(plus, minus, -1.0), 0.5)
		gimbal_nm = maxf(gimbal_nm, F.norm(response))
		columns.append(F.add(response, axis, wheel_nm))
		positive[i] = maxf(0.0, plus[i] + _wheel(axis)[i])
		negative[i] = minf(0.0, minus[i] + _wheel(F.scale(axis, -1.0))[i])
		for jet in jets:
			positive[i] += maxf(0.0, jet.moment[i])
			negative[i] += minf(0.0, jet.moment[i])


func _propulsion(craft, independent: bool) -> void:
	var s: Dictionary = craft.state
	var air := O.sample(s)
	var running := Propulsion.demand(craft._layout.feed, s.controls, air, craft._library)
	for g in running.values():
		if g.stock <= 0.0:
			continue
		# Respect a predicted cutoff even within this short interval. A
		# secondary mixture may continue when the first outlet runs dry.
		var span := Propulsion.duration({"group": g}, _dt)
		for m in g.motors:
			if independent and m.a.d.propellant == "mono":
				continue
			var n: float = m.perf.thrust_n * Propulsion._effective(m, span) / _dt
			if m.a.d.engine.gimbal_rad > 0.0 and n > 0.0:
				# Thrust has already been integrated for the interval. Only
				# the pose and nozzle geometry are needed for new deflections.
				var pose := {"b": m.a.b, "p": m.a.p, "d": {"engine": m.a.d.engine.duplicate(true)}}
				_gimbals.append({"motor": {"a": pose}, "n": n})
				signature.append(m.a.r.id)
			else:
				bias = F.add(bias, _moment(m, Vector3.ZERO), n)
	var full := Propulsion.demand(craft._layout.feed, {"throttle": 1.0}, air, craft._library)
	for g in full.values():
		if not g.motors or g.motors[0].a.d.propellant != "mono":
			continue
		jet_fuel_kg += g.stock
		jet_count += g.motors.size()
		if not independent or g.stock <= 0.0:
			continue
		var span := Propulsion.duration({"group": g}, _dt)
		for m in g.motors:
			var nozzle := Propulsion._vector(m, _at, Vector3.ZERO)
			var unit := F.array(nozzle[1])
			var arm := F.cross(F.array(nozzle[0]), unit)
			var n: float = m.perf.thrust_n / _dt
			var full_n := n * Propulsion._effective(m, span)
			m.target = 0.0
			var residual := n * Propulsion._effective(m, span)
			jet_force = F.add(jet_force, unit, residual)
			bias = F.add(bias, arm, residual)
			var gain := maxf(0.0, full_n - residual)
			jets.append({"id": str(m.a.r.id), "force": F.scale(unit, gain),
				"moment": F.scale(arm, gain), "arm_m": F.norm(arm)})
			signature.append(m.a.r.id)


func _moment(motor: Dictionary, axes: Vector3) -> Array:
	var nozzle := Propulsion._vector(motor, _at, axes)
	return F.cross(F.array(nozzle[0]), F.array(nozzle[1]))


func _gimbal(turn: Array) -> Array:
	var total := F.ZERO
	for g in _gimbals:
		total = F.add(total, _moment(g.motor, F.vector(turn)), g.n)
	return total


func _wheel(turn: Array) -> Array:
	var total := F.ZERO
	for wheel in _wheels:
		var h: Array = wheel.h
		var capacity: float = wheel.capacity_nms
		var next := F.add(h, turn, -wheel.torque_nm * _dt)
		if F.norm(next) > capacity:
			next = F.scale(next, capacity / F.norm(next))
		total = F.add(total, F.add(h, next, -1.0), 1.0 / _dt)
	return total


func applied(turn: Array) -> Array:
	return F.add(F.add(bias, _wheel(turn)), F.add(_gimbal(turn), _gimbal(F.ZERO), -1.0))


func available() -> bool:
	return positive != F.ZERO or negative != F.ZERO


## Installed actuators from the last sample may since have run dry.
## Verify identity, activation and type separately from current thrust.
static func installed(craft, actuator_ids: Array, valve_ids: Array) -> bool:
	var known := {}
	for id in actuator_ids:
		if not F.whole(id) or known.has(int(id)) or not craft._rows.has(int(id)):
			return false
		var a: Dictionary = craft._rows[int(id)]
		if not craft._layout.wheels.has(int(id)) and (not a.r.enabled or not a.r.lit or a.d.engine.is_empty()):
			return false
		known[int(id)] = true
	for id in valve_ids:
		if not known.has(id) or craft._rows[id].d.propellant != "mono":
			return false
	return true
