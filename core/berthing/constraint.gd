extends RefCounted
## Outside a passive two-body coast, solve each assembly with its own
## propulsion, drag, contact and thermal model. Project their new momenta
## onto the shared six-axis motion after each physical step.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const Ports = preload("res://core/berthing/ports.gd")
const Joint = preload("res://core/berthing/joint.gd")
const Phase = preload("res://core/berthing/phase.gd")
const Frames = Phase.Frames


static func _vacuum_end(j: Dictionary, a: Craft, b: Craft, end: int) -> int:
	var s := a.state
	if a._can_burn() or b._can_burn() or s.secured or b.state.secured:
		return s.tick
	var env: Dictionary = s.environment
	var reach := maxf(F.norm(j.first.r) + a._reach, F.norm(j.second.r) + b._reach)
	if env.mu > 0.0:
		var arc := Craft.O.arc(j.p, j.v, env, s.hz, end - j.epoch, reach)
		return j.epoch + arc[0] if arc else s.tick
	# A gravity-free straight path can still enter the atmosphere.
	var limit: float = env.radius_m + Craft.O.boundary(env, reach)
	var radial := F.dot(j.p, j.v)
	var speed2 := F.dot(j.v, j.v)
	var above := F.dot(j.p, j.p) - limit * limit
	if above <= 0.0:
		return s.tick
	var d := radial * radial - speed2 * above
	if radial < 0.0 and d > 0.0:
		var seconds := above / (sqrt(d) - radial)
		return j.epoch + floori(seconds * s.hz) if seconds * s.hz < end - j.epoch else end
	return end


static func _shift(piece: Dictionary, prior: Array, s: Dictionary) -> void:
	var displacement := F.rotate(piece.q, F.add(s.com_m, prior, -1.0))
	piece.r = F.add(piece.r, displacement)
	piece.kg = s.mass_kg


static func _momentum(s: Dictionary, p: Array, v: Array) -> Array:
	var spin := F.add(F.apply(s.inertia_kg_m2, s.angular_rps), s.wheel_nms)
	var orbit := F.cross(F.add(s.position_m, p, -1.0), F.add(s.velocity_mps, v, -1.0))
	return F.add(F.rotate(s.attitude_q, spin), orbit, s.mass_kg)


static func _rotate(j: Dictionary, h: Array, previous: Array, rate: Array, dt: float) -> void:
	var guess := F.spin(previous, rate, dt)
	var angular := rate
	for i in 3:
		var spin := F.add(F.rotate(F.conjugate(guess), h), j.wheels, -1.0)
		angular = F.apply(j.mass.inverse, spin)
		guess = F.spin(previous, F.add(rate, angular), dt * 0.5)
	j.q = guess
	j.w = F.apply(j.mass.inverse, F.add(F.rotate(F.conjugate(guess), h), j.wheels, -1.0))


static func _integrate(j: Dictionary, a: Craft, b: Craft, fixed: bool, primary_events: Callable,
		target_events: Callable, offset_s: float) -> bool:
	var x := a.state
	var y := b.state
	var qa := Ports.compose(x.attitude_q, F.conjugate(j.first.q))
	var w := F.rotate(j.first.q, x.angular_rps)
	var prior_a: Array = x.com_m
	var prior_b: Array = y.com_m
	var at: int = x.tick + 1
	# Individual force samples must use a single inertial origin. An
	# assembly straddling a boundary changes field at the combined COM.
	var source := a.reference
	var peer := b.reference
	a.reference = null
	b.reference = null
	var ok := a.advance_to_tick(at, 0.0, primary_events) \
		and Phase.follow(b, at - 1, at, x.hz, offset_s, target_events)
	a.reference = source
	b.reference = peer
	if not ok:
		return false
	_shift(j.first, prior_a, x)
	_shift(j.second, prior_b, y)
	var share: float = 1.0 if fixed else y.mass_kg / (x.mass_kg + y.mass_kg)
	var centre := F.add(j.first.r, F.add(j.second.r, j.first.r, -1.0), share)
	j.first.r = F.add(j.first.r, centre, -1.0)
	j.second.r = F.add(j.second.r, centre, -1.0)
	j.p = F.add(x.position_m, F.add(y.position_m, x.position_m, -1.0), share)
	j.v = F.add(x.velocity_mps, F.add(y.velocity_mps, x.velocity_mps, -1.0), share)
	j.epoch = at
	j.turn_tick = at
	j.target_tick = y.tick
	j.target_phase = y.partial_tick
	var tensor := Joint._inertia(y, j.second)
	j.wheels = F.rotate(j.second.q, y.wheel_nms)
	if not fixed:
		var added := Joint._inertia(x, j.first)
		for i in 6:
			tensor[i] += added[i]
		j.wheels = F.add(j.wheels, F.rotate(j.first.q, x.wheel_nms))
	j.mass = {"tensor": tensor, "inverse": F.inverse(tensor)}
	if fixed:
		j.q = y.attitude_q
		j.w = y.angular_rps
	else:
		var h := F.add(_momentum(x, j.p, j.v), _momentum(y, j.p, j.v))
		_rotate(j, h, qa, w, 1.0 / x.hz)
	if source:
		var hit := source.integrated(j.p, j.v, x.environment, at / float(x.hz))
		if hit:
			Frames.shared(a, b, hit, offset_s, primary_events, target_events)
			j.p = hit.position_m
			j.v = hit.velocity_mps
	# A deck restraint is local to one free assembly. Its impulse is
	# already included in the projection. It cannot anchor a detached pose.
	if x.secured:
		Craft.Support.release(x)
	Joint._motion_at(a, j.first, j.p, j.v, j.q, j.w, at)
	if not fixed:
		if y.secured:
			Craft.Support.release(y)
		Joint._motion_at(b, j.second, j.p, j.v, j.q, j.w, y.tick)
	return true


static func advance(j: Dictionary, a: Craft, b: Craft, end: int, fixed: bool,
		primary_events := Callable(), target_events := Callable(), offset_s := 0.0) -> bool:
	while a.state.tick < end:
		var free := _vacuum_end(j, a, b, end)
		if free > a.state.tick:
			# Query the retained epoch so a large warp sees even a whole
			# lunar flyby between samples. Stop at its first boundary.
			var hit := {}
			if a.reference:
				var anchor := {"p": j.p, "v": j.v, "tick": j.epoch}
				hit = a.reference.coast(anchor, a.state.environment, a.state.hz, free - j.epoch)
			if hit:
				free = j.epoch + hit.ticks
				if free < a.state.tick:
					return false
				Frames.shared(a, b, hit, offset_s, primary_events, target_events)
			if not Joint.coast(j, a, b, free, hit):
				return false
		elif not _integrate(j, a, b, fixed, primary_events, target_events, offset_s):
			return false
	return true
