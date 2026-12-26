extends "res://core/rigid/craft.gd"
## A temporary actuator adapter over the same assembly and state. Only the
## valve demands differ. The solver integrates each mount's finite response,
## propellant pool, changing inertia, wheel momentum and six-axis forces.
var valves := {}


static func activate(body) -> bool:
	var found := false
	for a in body._layout.motors:
		if a.d.propellant == "mono":
			a.r.lit = true
			found = true
	if found:
		body.command("cut")
	return found


static func report(body, face: Dictionary) -> Dictionary:
	var bank := capability(body)
	var notices: Array[String] = []
	var authority_n := {}
	var installed := 0
	var loaded := 0.0
	for a in body._layout.feed.values():
		if a.d.propellant == "mono":
			installed += int(not a.d.engine.is_empty())
			loaded += a.r.fuel_kg
	if not face:
		notices.append("Select an exposed Haven collar.")
	if not installed:
		notices.append("This vehicle has no enabled monopropellant thrusters.")
	elif bank.jets.is_empty():
		notices.append("Activate the attitude jets to use their separate valves.")
	elif bank.fuel_kg <= 0.0:
		notices.append("The active thrusters cannot reach any propellant.")
	if bank.wheel_nm == 0.0:
		notices.append("The vehicle relies on off-centre thrust for rotation.")
	for axis in [["right", "left", [1.0, 0.0, 0.0]], ["forward", "back", [0.0, 1.0, 0.0]],
			["up", "down", [0.0, 0.0, 1.0]]]:
		var unit := F.rotate(face.get("rotation", F.IDENTITY), axis[2])
		authority_n[axis[0]] = authority(bank, unit)
		authority_n[axis[1]] = authority(bank, F.scale(unit, -1.0))
	if bank.fuel_kg > 0.0 and authority_n.values().has(0.0):
		notices.append("One or more directions lack direct jet thrust.")
	return {"installed_jets": installed, "jet_count": bank.jets.size(), "fuel_kg": bank.fuel_kg,
		"loaded_kg": loaded, "wheel_nm": bank.wheel_nm, "authority_n": authority_n, "notices": notices}


func _can_burn() -> bool:
	return not valves.is_empty() or super._can_burn()


func _demand(air: Dictionary) -> Dictionary:
	if valves.is_empty():
		return super._demand(air)
	var groups := Propulsion.demand(_layout.feed, {"throttle": 1.0}, air, _library)
	for g in groups.values():
		var motors := []
		for m in g.motors:
			var a: Dictionary = m.a
			if a.d.propellant == "mono":
				m.target = valves.get(str(a.r.id), 0.0)
			elif a.d.propellant != "solid":
				m.target = state.controls.throttle
			if m.target > 0.0 or a.r.spool > 0.0:
				motors.append(m)
		g.motors = motors
	return groups


static func capability(body) -> Dictionary:
	var bank := {"fuel_kg": 0.0, "jets": [], "wheel_nm": 0.0, "arm_m": 0.0}
	var s: Dictionary = body.state
	var groups := Propulsion.demand(body._layout.feed, {"throttle": 1.0}, O.sample(s), body._library)
	for g in groups.values():
		if not g.motors or g.motors[0].a.d.propellant != "mono":
			continue
		bank.fuel_kg += g.stock
		for m in g.motors:
			var r: Dictionary = m.a.r
			var e: Dictionary = m.a.d.engine
			var unit := F.rotate(r.q, F.array(e.direction))
			var at := F.add(F.add(r.p_m, s.com_m, -1.0), F.rotate(r.q, F.array(e.point_m)))
			var arm := F.cross(at, unit)
			bank.arm_m = maxf(bank.arm_m, F.norm(arm))
			bank.jets.append({"id": str(r.id), "unit": unit, "arm": arm, "n": m.perf.thrust_n if g.stock > 0 else 0.0})
	for a in body._layout.wheels.values():
		bank.wheel_nm += a.d.specs.torque_nm
	return bank


static func authority(bank: Dictionary, axis: Array) -> float:
	var total := 0.0
	for jet in bank.jets:
		total += maxf(0.0, F.dot(jet.unit, axis) * jet.n)
	return total


# Bounded least squares in the body frame. Moments divided by the largest
# jet arm have force units. Coordinate relaxation cannot exceed motor rating.
static func allocate(bank: Dictionary, force: Array, moment: Array) -> Dictionary:
	var left := force
	var spin := moment if bank.wheel_nm == 0.0 else F.ZERO
	var reactions := F.ZERO
	var scale: float = 1.0 / (bank.arm_m * bank.arm_m) if bank.arm_m > 0.0 else 0.0
	var output := {}
	for iteration in 16:
		var change := 0.0
		for j in bank.jets:
			if j.n <= 0.0:
				continue
			var previous: float = output.get(j.id, 0.0) * j.n
			var offset := (F.dot(left, j.unit) + scale * F.dot(spin, j.arm)) / (1.0 + scale * F.dot(j.arm, j.arm))
			var current := clampf(previous + offset, 0.0, j.n)
			var delta := current - previous
			if delta == 0.0:
				continue
			left = F.add(left, j.unit, -delta)
			spin = F.add(spin, j.arm, -delta)
			reactions = F.add(reactions, j.arm, delta)
			change = maxf(change, absf(delta))
			if current > 0.0:
				output[j.id] = current / j.n
			else:
				output.erase(j.id)
		if change < 1e-8:
			break
	return {"valves": output, "reaction": reactions}


func run(body, demand: Dictionary, end_tick: int, observer := Callable()) -> bool:
	_adopt(body)
	reference = body.reference
	valves = demand.valves
	var turn: Array = demand.turn
	if state.controls.pitch != turn[0] or state.controls.roll != turn[1] or state.controls.yaw != -turn[2]:
		state.controls.pitch = turn[0]
		state.controls.roll = turn[1]
		state.controls.yaw = -turn[2]
		state.coast = {}
	var ok := advance_to_tick(end_tick, 0.0, observer)
	body._adopt(self)
	return ok
