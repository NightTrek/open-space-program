extends RefCounted
## Instantaneous inelastic latch. The hardware keeps its measured pose.
## Resolve the combined centre and inertia in a frame attached to A, or
## to the prescribed receiver when its reaction is supported externally.
const Craft = preload("res://core/rigid/craft.gd")
const Ports = preload("res://core/berthing/ports.gd")
const F = Craft.F


static func _member(s: Dictionary, origin: Array, inverse: Array) -> Dictionary:
	return {"q": Ports.compose(inverse, s.attitude_q),
		"r": F.rotate(inverse, F.add(s.position_m, origin, -1.0)), "kg": s.mass_kg}


static func _inertia(s: Dictionary, piece: Dictionary) -> Array:
	var cols := []
	for axis in [Ports.X, Ports.Y, Ports.Z]:
		var local := F.rotate(F.conjugate(piece.q), axis)
		var column := F.rotate(piece.q, F.apply(s.inertia_kg_m2, local))
		var translation := F.cross(piece.r, F.cross(axis, piece.r))
		cols.append(F.add(column, translation, s.mass_kg))
	return [cols[0][0], cols[1][1], cols[2][2], cols[1][0], cols[2][0], cols[2][1]]


static func _motion(s: Dictionary, piece: Dictionary, inverse: Array, velocity: Array) -> Dictionary:
	var relative := F.rotate(inverse, F.add(s.velocity_mps, velocity, -1.0))
	var spin := F.apply(s.inertia_kg_m2, s.angular_rps)
	var momentum := F.add(F.rotate(piece.q, spin), F.cross(piece.r, relative), s.mass_kg)
	return {"h": momentum, "tensor": _inertia(s, piece), "wheels": F.rotate(piece.q, s.wheel_nms),
		"energy": 0.5 * (s.mass_kg * F.dot(relative, relative) + F.dot(spin, s.angular_rps))}


static func prepare(a: Craft, b: Craft, fixed: bool, projected := {}) -> Dictionary:
	var x := a.state
	var y: Dictionary = projected if projected else b.state
	var share: float = y.mass_kg / (x.mass_kg + y.mass_kg)
	var q: Array = y.attitude_q if fixed else x.attitude_q
	var inverse := F.conjugate(q)
	var origin: Array = y.position_m if fixed else F.add(x.position_m, F.add(y.position_m, x.position_m, -1.0), share)
	var v: Array = y.velocity_mps if fixed else F.add(x.velocity_mps, F.add(y.velocity_mps, x.velocity_mps, -1.0), share)
	var first := _member(x, origin, inverse)
	var second := _member(y, origin, inverse)
	var left := _motion(x, first, inverse, v)
	var right := _motion(y, second, inverse, v)
	var tensor := []
	for i in 6:
		tensor.append(right.tensor[i] if fixed else left.tensor[i] + right.tensor[i])
	var wheels: Array = right.wheels if fixed else F.add(left.wheels, right.wheels)
	var mass := {"tensor": tensor, "inverse": F.inverse(tensor)}
	var spin := F.add(left.h, right.h)
	var w: Array = y.angular_rps if fixed else F.apply(mass.inverse, spin)
	var lost: float = left.energy + right.energy - 0.5 * F.dot(spin, w)
	if fixed:
		var dv := F.add(F.rotate(inverse, F.add(x.velocity_mps, v, -1.0)), F.cross(w, first.r), -1.0)
		var dw := F.add(x.angular_rps, F.rotate(F.conjugate(first.q), w), -1.0)
		lost = 0.5 * (x.mass_kg * F.dot(dv, dv) + F.dot(dw, F.apply(x.inertia_kg_m2, dw)))
	return {"first": first, "second": second, "p": origin, "v": v, "epoch": x.tick, "mass": mass,
		"q": q, "w": w, "wheels": wheels, "turn_tick": x.tick, "lost_j": maxf(0.0, lost),
		"target_tick": y.tick, "target_phase": y.partial_tick}


static func _motion_at(body: Craft, piece: Dictionary, p: Array, v: Array, q: Array, w: Array, at: int,
		move := true) -> void:
	var s := body.state
	var before: int = s.tick
	if move:
		s.position_m = F.add(p, F.rotate(q, piece.r))
		s.attitude_q = Ports.compose(q, piece.q)
		s.tick = at
	s.velocity_mps = F.add(v, F.rotate(q, F.cross(w, piece.r)))
	s.angular_rps = F.rotate(F.conjugate(piece.q), w)
	s.coast = {}
	Craft.Analysis.passive(s, body._rows, before)
	body._readouts()


static func latch(j: Dictionary, a: Craft, b: Craft, fixed: bool) -> float:
	var before: Array = a.state.velocity_mps
	_motion_at(a, j.first, j.p, j.v, j.q, j.w, a.state.tick, false)
	if not fixed:
		_motion_at(b, j.second, j.p, j.v, j.q, j.w, b.state.tick, false)
	return a.state.mass_kg * F.norm(F.add(a.state.velocity_mps, before, -1.0))


static func _stride(j: Dictionary, hz: int) -> int:
	var wheel_rate := F.norm(F.apply(j.mass.inverse, j.wheels))
	var speed := F.norm(j.w) + wheel_rate
	return maxi(1, floori(minf(0.002 * hz / maxf(speed, 1e-14), 9.0e18)))


static func _turn(j: Dictionary, at: int, hz: int) -> Array:
	var span: int = at - j.turn_tick
	var exact := F.free_turn(j.q, j.w, j.mass.tensor, j.wheels, span / float(hz))
	if exact:
		return exact
	# Compare against the fastest angular scale. Commit only complete
	# midpoint intervals so picture rate cannot change the rotation history.
	while span > 0:
		var step := _stride(j, hz)
		var dt := mini(span, step) / float(hz)
		var pose := F.turn(j.q, j.w, F.ZERO, j.mass, dt, j.wheels, j.wheels)
		if span < step:
			return pose
		j.q = pose[0]
		j.w = pose[1]
		j.turn_tick += step
		span -= step
	return [j.q, j.w]


static func _frame(j: Dictionary, a: Craft, at: int) -> Dictionary:
	var count: int = at - j.epoch
	var hz: int = a.state.hz
	var elapsed := count / float(hz)
	var position := F.add(j.p, j.v, elapsed)
	var velocity: Array = j.v
	var env: Dictionary = a.state.environment
	if env.mu > 0 and count:
		var arc := Craft.O.arc(j.p, j.v, env, hz, count)
		if not arc or arc[0] != count:
			return {}
		position = arc[1]
		velocity = arc[2]
	var spin := _turn(j, at, hz)
	return {"p": position, "v": velocity, "q": spin[0], "w": spin[1]}


static func coast(j: Dictionary, a: Craft, b: Craft, at: int, hit := {}) -> bool:
	var frame: Dictionary
	if hit:
		# The new origin translates. The body axes, relative orientation
		# and angular momentum are continuous through the boundary.
		var spin := _turn(j, at, a.state.hz)
		frame = {"p": hit.position_m, "v": hit.velocity_mps, "q": spin[0], "w": spin[1]}
	else:
		frame = _frame(j, a, at)
	if not frame:
		return false
	var count: int = at - j.epoch
	var elapsed := count / float(a.state.hz)
	a.state.partial_tick = 0.0
	_motion_at(a, j.first, frame.p, frame.v, frame.q, frame.w, at)
	var target_age: float = (count if a.state.hz == b.state.hz else elapsed * b.state.hz) + j.target_phase
	var whole := floori(target_age)
	b.state.partial_tick = target_age - whole
	if 1.0 - b.state.partial_tick <= 1e-10:
		whole += 1
		b.state.partial_tick = 0.0
	_motion_at(b, j.second, frame.p, frame.v, frame.q, frame.w, j.target_tick + whole)
	if hit:
		j.p = frame.p
		j.v = frame.v
		j.q = frame.q
		j.w = frame.w
		j.turn_tick = at
		j.epoch = at
		j.target_tick = b.state.tick
		j.target_phase = b.state.partial_tick
	return true


static func _rotation(q: Variant) -> bool:
	return F.valid(q, 4) and absf(F.dot(q, q) + q[3] * q[3] - 1.0) <= 1e-8


static func _matches(piece: Dictionary, s: Dictionary, frame: Dictionary) -> bool:
	var d := F.add(F.add(frame.p, F.rotate(frame.q, piece.r)), s.position_m, -1.0)
	var v := F.add(F.add(frame.v, F.rotate(frame.q, F.cross(frame.w, piece.r))), s.velocity_mps, -1.0)
	var q := Ports.compose(F.conjugate(s.attitude_q), Ports.compose(frame.q, piece.q))
	var w := F.add(F.rotate(F.conjugate(piece.q), frame.w), s.angular_rps, -1.0)
	return F.norm(d) <= 1e-5 and F.norm(v) <= 1e-7 and F.norm(q) <= 1e-8 and F.norm(w) <= 1e-9


static func valid(j: Dictionary, a: Craft, b: Craft, fixed: bool) -> bool:
	if j.size() != 13 or not _rotation(j.get("q")) or not j.get("mass") is Dictionary:
		return false
	for key in ["p", "v", "w", "wheels"]:
		if not F.valid(j.get(key)) or not F.vector(j[key]).is_finite():
			return false
	if F.norm(j.p) == 0.0 or not F.number(j.get("lost_j")) or j.lost_j < 0:
		return false
	for key in ["epoch", "turn_tick", "target_tick"]:
		if not F.whole(j.get(key)) or j[key] < 0.0:
			return false
	if not F.number(j.get("target_phase")) or j.target_phase < 0.0 or j.target_phase >= 1.0:
		return false
	if j.epoch > j.turn_tick or j.turn_tick > a.state.tick or j.target_tick > b.state.tick:
		return false
	var age_a: float = (a.state.tick - j.epoch + a.state.partial_tick) / a.state.hz
	var age_b: float = (b.state.tick - j.target_tick + b.state.partial_tick - j.target_phase) / b.state.hz
	if absf(age_a - age_b) > 1e-9 + 1e-14 * maxf(age_a, age_b):
		return false
	for key in ["first", "second"]:
		var piece = j.get(key)
		var state := a.state if key == "first" else b.state
		if not piece is Dictionary or piece.size() != 3 or piece.get("kg") != state.mass_kg:
			return false
		if not _rotation(piece.get("q")) or not F.valid(piece.get("r")):
			return false
	var rebuilt := _inertia(b.state, j.second)
	var wheels := F.rotate(j.second.q, b.state.wheel_nms)
	var centre := F.scale(j.second.r, j.second.kg)
	if not fixed:
		var added := _inertia(a.state, j.first)
		for i in 6:
			rebuilt[i] += added[i]
		wheels = F.add(wheels, F.rotate(j.first.q, a.state.wheel_nms))
		centre = F.add(centre, j.first.r, j.first.kg)
	if F.norm(centre) > 1e-6 * (j.first.kg + j.second.kg) or wheels != j.wheels:
		return false
	if j.mass != {"tensor": rebuilt, "inverse": F.inverse(rebuilt)} or j.mass.inverse.is_empty():
		return false
	# A stored partial interval never requires replaying an untrusted
	# number of integration blocks. Closed-form rotation has no blocks.
	var span: int = a.state.tick - j.turn_tick
	if span >= _stride(j, a.state.hz) and not F.free_turn(j.q, j.w, rebuilt, wheels, span / float(a.state.hz)):
		return false
	var frame := _frame(j.duplicate(true), a, a.state.tick)
	return not frame.is_empty() and _matches(j.first, a.state, frame) and _matches(j.second, b.state, frame)
