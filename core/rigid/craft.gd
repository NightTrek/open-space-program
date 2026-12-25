extends "res://core/rigid/body.gd"
## Six-axis active flight. Commands change actuators, never velocity or pose.
var _retry_coast := false


func _piece(parts: Array, impulse: Array, at: Array):
	var piece = get_script().new(_library)
	piece.state = snapshot()
	var s: Dictionary = piece.state
	s.parts = parts.duplicate(true)
	s.contact_count = 0
	s.ground_n = 0.0
	s.coast = {}
	Support.release(s)
	if not piece._rebuild():
		return null
	var kg: Dictionary = piece._mass
	var offset := F.add(kg.center, _mass.center, -1.0)
	var dv := F.add(F.cross(s.angular_rps, offset), impulse, 1.0 / kg.kg)
	var angular_impulse := F.cross(F.add(at, kg.center, -1.0), impulse)
	s.position_m = F.add(s.position_m, F.rotate(s.attitude_q, offset))
	s.velocity_mps = F.add(s.velocity_mps, F.rotate(s.attitude_q, dv))
	s.angular_rps = F.add(s.angular_rps, F.apply(kg.inverse, angular_impulse))
	s.burned_kg = 0.0
	for a in piece._rows.values():
		s.burned_kg += a.d.fuel_kg * a.r.fill - a.r.fuel_kg
	Analysis.subset(piece._rows, s)
	piece._readouts()
	return piece


# Detach a connected subtree. Impulse is expressed in body N s at the
# released connector. The receiver and donor both retain their own COM.
func detach(ids: Array, impulse_ns := []):
	if ids.is_empty() or ids.size() >= _rows.size() or (not impulse_ns.is_empty() and not F.valid(impulse_ns)):
		return null
	var chosen := {}
	for id in ids:
		if not F.whole(id) or not _rows.has(int(id)) or chosen.has(int(id)):
			return null
		chosen[int(id)] = true
	var root := 0
	var left := []
	var right := []
	for r in state.parts:
		if not chosen.has(r.id):
			if chosen.has(r.parent):
				return null
			left.append(r)
		else:
			if r.parent == 0:
				return null
			var copy: Dictionary = r.duplicate(true)
			if not chosen.has(r.parent):
				if root:
					return null
				root = r.id
				copy.parent = 0
				copy.released = _rows[root].d.specs.has("release_ns")
			right.append(copy)
	if not root:
		return null
	var at: Array = _rows[root].r.p_m
	var impulse := F.ZERO if impulse_ns.is_empty() else impulse_ns
	var fragment = _piece(right, impulse, at)
	var remaining = _piece(left, F.scale(impulse, -1.0), at)
	if fragment == null or remaining == null:
		return null
	fragment.state.impulse_ns = 0.0
	_adopt(remaining)
	return fragment


func stage() -> Array:
	if state.is_empty() or state.stage == -1:
		return []
	Support.release(state)
	var selected: int = state.stage
	var collars := []
	for a in _rows.values():
		if a.r.stage != selected or not a.r.enabled:
			continue
		if not a.d.engine.is_empty():
			a.r.lit = true
		if a.r.parent != 0 and a.d.specs.has("release_ns") and not a.r.released:
			collars.append(a)
	# If multiple release branches nest, detach the innermost child first.
	collars.sort_custom(func(a, b): return a.depth > b.depth if a.depth != b.depth else a.r.id < b.r.id)
	var emitted := []
	for a in collars:
		var parent: Dictionary = _rows[a.r.parent]
		var line := F.add(a.r.p_m, parent.r.p_m, -1.0)
		var distance := F.norm(line)
		if distance == 0.0:
			line = F.rotate(a.r.q, [0.0, -1.0, 0.0])
			distance = 1.0
		var kick := F.scale(line, a.d.specs.release_ns / distance)
		var detached = detach(Assembly.children(_rows, a.r.id), kick)
		if detached:
			emitted.append(detached)
	state.coast = {}
	_readouts()
	return emitted


# Retain a common vacuum epoch across saves and display frames. The
# propagator returns a shorter whole-tick span before atmospheric entry.
func _coast(ticks: int) -> int:
	var s := state
	if F.norm(s.position_m) < s.environment.radius_m + O.Flight.ATMOSPHERE_M or _can_burn():
		return 0
	var wheel := Wheels.drive(_rows, Airframe.axes(s.controls, s.angular_rps), 0.0)
	if wheel.torque != F.ZERO:
		return 0
	var a: Dictionary = s.coast
	if a.is_empty():
		a = {"p": s.position_m, "v": s.velocity_mps, "tick": s.tick, "q": s.attitude_q, "w": s.angular_rps}
	var previous: int = s.tick - a.tick
	var result := O.arc(a.p, a.v, s.environment, s.hz, previous + ticks)
	if result.is_empty() or result[0] <= previous:
		return 0
	var span: int = result[0] - previous
	var dt := 1.0 / float(s.hz)
	var free := F.free_turn(a.get("q", s.attitude_q), a.get("w", s.angular_rps),
		_mass.tensor, wheel.before, (result[0] if a.has("q") else span) * dt)
	if free:
		s.attitude_q = free[0]
		s.angular_rps = free[1]
	else:
		for i in span:
			var turn := F.turn(s.attitude_q, s.angular_rps, F.ZERO, _mass, dt, wheel.before, wheel.before)
			s.attitude_q = turn[0]
			s.angular_rps = turn[1]
	s.coast = a
	s.position_m = result[1]
	s.velocity_mps = result[2]
	s.tick += span
	Analysis.passive(s, _rows, s.tick - span)
	return span


func _step(max_dt: float, observer: Callable, at: float) -> float:
	var s := state
	var grounded: bool = s.contact_count > 0 or (s.tick == 0 and Support.grounded(s, _rows, _mass))
	var prior := _mass
	var air := O.sample(s)
	var axes := Airframe.axes(s.controls, s.angular_rps)
	var groups := Propulsion.demand(_rows, s.controls, air, _library)
	var dt := Propulsion.duration(groups, max_dt)
	var trace := {}
	var initial_rates: Array = s.angular_rps
	if s.analysis.enabled:
		trace = Analysis.Structure.begin(_rows)
		air.center = prior.at
		var planet := F.rotate(F.conjugate(s.attitude_q), s.environment.rotation_rps)
		air.rotation = F.vector(F.add(initial_rates, planet, -1.0))
	var burn := Propulsion.fire(groups, prior, axes, dt, trace)
	var aero := Airframe.evaluate(_rows, prior, s, air, axes, dt, trace)
	var torque := F.add(burn.torque, F.array(aero.torque))
	var force := F.add(burn.body, F.array(aero.force))
	var delta := F.ZERO
	var midpoint := prior
	if burn.used > 0.0:
		_mass = Assembly.properties(_rows)
		delta = F.add(_mass.center, prior.center, -1.0)
		var tensor := []
		for i in 6:
			tensor.append(0.5 * (prior.tensor[i] + _mass.tensor[i]))
		midpoint = {"tensor": tensor, "inverse": F.inverse(tensor)}
		torque = F.add(torque, F.cross(delta, force), -0.5)
	var wheel := Wheels.drive(_rows, axes, dt)
	var turn := F.turn(s.attitude_q, s.angular_rps, torque, midpoint, dt, wheel.before, wheel.after)
	var mass_factor: float = dt / (prior.kg - 0.5 * burn.used)
	if burn.used > 1e-7 * prior.kg:
		mass_factor = dt * log(prior.kg / _mass.kg) / burn.used
	var dv := F.rotate(turn[2], F.scale(force, mass_factor))
	O.translate(s, dv, F.rotate(turn[2], delta), dt)
	if burn.used > 0.0:
		var angular := F.add(s.angular_rps, turn[1])
		s.velocity_mps = F.add(s.velocity_mps, F.rotate(turn[2], F.cross(angular, delta)), 0.5)
	s.attitude_q = turn[0]
	s.angular_rps = turn[1]
	s.impulse_ns += burn.thrust * dt
	s.burned_kg += burn.used
	Contact.solve(s, _rows, _mass, dt, _reach, trace)
	if s.analysis.enabled:
		Analysis.step(s, _rows, trace, air, initial_rates, dt, at + dt, not grounded and s.contact_count > 0)
	_retry_coast = _retry_coast or burn.depleted or (air.rho > 0.0 and F.norm(s.position_m) >= s.environment.radius_m + O.Flight.ATMOSPHERE_M)
	if observer.is_valid():
		if burn.depleted:
			observer.call("Fuel depleted", at + dt)
		if grounded != (s.contact_count > 0):
			observer.call("Touchdown" if s.contact_count else "Liftoff", at + dt)
	return dt


func advance(seconds: float, on_event := Callable()) -> bool:
	if state.is_empty() or not is_finite(seconds) or seconds < 0:
		return _reject("Choose a finite nonnegative flight interval.")
	var s := state
	var pending: float = seconds * s.hz
	if not is_finite(pending) or pending >= 9223372036854775808.0:
		return _reject("This interval exceeds the integer tick representation.")
	var whole := floori(pending)
	# Separate the complete ticks before adding the saved fractional
	# phase. A whole-second jump cannot round away an earlier partial tick.
	var phase: float = pending - whole + s.partial_tick
	if phase >= 1.0 or 1.0 - phase <= 1e-10:
		whole += 1
		phase = maxf(0.0, phase - 1.0)
	if whole > 0x7fffffffffffffff - s.tick:
		return _reject("The resulting epoch exceeds the integer tick representation.")
	s.partial_tick = phase
	var quantum := 1.0 / float(s.hz)
	_retry_coast = true
	while whole > 0:
		if s.secured:
			Support.coast(s, whole)
			Analysis.passive(s, _rows, s.tick - whole)
			break
		if _retry_coast:
			_retry_coast = false
			whole -= _coast(whole)
			if not whole:
				break
		s.coast = {}
		var left := quantum
		while left > 0.0:
			var epoch: float = s.tick * quantum + (quantum - left)
			left -= _step(left, on_event, epoch)
		s.tick += 1
		whole -= 1
		if s.secure_on_contact and s.contact_count > 0 and not _can_burn():
			Support.engage(s, _mass)
			if on_event.is_valid():
				on_event.call("Secured", s.tick * quantum)
	_readouts()
	reason = ""
	return true
