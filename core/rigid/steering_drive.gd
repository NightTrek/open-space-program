extends "res://core/rigid/craft.gd"
## Short-lived actuator adapter. The live solver owns fuel, spool response,
## gimbals, inertial coupling and gravity. Only a consenting pilot gives us
## independent control of already lit monopropellant valves.
var independent := false
var valves := {}


func _init(body) -> void:
	super(body._library)


func _demand(air: Dictionary) -> Dictionary:
	var groups := super._demand(air)
	if not independent or not _layout.has_lit_motor():
		return groups
	var available := Propulsion.demand(_layout.feed, {"throttle": 1.0}, air, _library)
	for id in available:
		var group: Dictionary = available[id]
		if not group.motors or group.motors[0].a.d.propellant != "mono":
			continue
		var lit := []
		for m in group.motors:
			m.target = valves.get(str(m.a.r.id), 0.0)
			if m.target > 0.0 or m.a.r.spool > 0.0:
				lit.append(m)
		group.motors = lit
		groups[id] = group
	return groups


func _can_burn() -> bool:
	if not independent:
		return super._can_burn()
	for g in _demand(O.sample(state)).values():
		if g.stock > 0.0 and g.motors:
			return true
	return false


static func steer(craft, turn: Array) -> void:
	var c: Dictionary = craft.state.controls
	if c.pitch != turn[0] or c.roll != turn[1] or c.yaw != -turn[2] or c.damping != 0.0:
		c.pitch = turn[0]
		c.roll = turn[1]
		c.yaw = -turn[2]
		c.damping = 0.0
		craft.state.coast = {}


static func release(body) -> void:
	steer(body, F.ZERO)
	body._readouts()


func _connect_body(body, use_valves: bool, demands: Dictionary) -> void:
	_adopt(body)
	reference = body.reference
	independent = use_valves
	valves = demands


func refresh_valves(body, demands: Dictionary) -> void:
	_connect_body(body, true, demands)
	_readouts()


func integrate(body, use_valves: bool, demands: Dictionary, tick: int, phase: float, observer: Callable) -> bool:
	_connect_body(body, use_valves, demands)
	var ok := advance_to_tick(tick, phase, observer)
	if ok:
		body._adopt(self)
	return ok
