extends RefCounted
## Resolve moving gravity boundaries inside one measured rigid substep.
## Propulsion, wheel work and mass changes were measured once upstream.
## Only the translation is repeated, with the appropriate central body.
const System = preload("res://core/astrodynamics/system.gd")
const Orbit = System.Orbit
const F = System.F


# The kick-drift-kick position at offset t, with the step's external
# velocity increment and centre migration distributed linearly, is
# p + (v + Δcentre/dt)t + (gravity + Δv/dt)t²/2. Use that exact drift
# for roots. Physical velocity at a switch still includes BOTH kicks.
class Drift:
	var position: Array
	var tangent: Array
	var acceleration: Array
	var epoch: float
	var elapsed: float
	var local_epoch: float

	func _init(state: Dictionary, dv: Array, shift: Array, epoch_s: float, dt: float, offset_s := 0.0) -> void:
		position = state.position_m
		tangent = F.add(state.velocity_mps, shift, 1.0 / dt)
		acceleration = F.add(Orbit.gravity(position, state.environment.mu), dv, 1.0 / dt)
		epoch = epoch_s
		elapsed = offset_s

	# A translation across one parent-child edge depends on one period.
	# Reduce the origin before adding tiny offsets. Adding them to a long
	# mission clock first can invent a grazing visit many micrometres deep.
	static func phase_epoch(id: String, origin: float) -> float:
		return fmod(origin, TAU / System.rate(id))

	# Positive clearance is the current side of either boundary.
	func _at(t: float, id: String, signum: float, radius: float) -> Dictionary:
		var p := F.add(position, F.add(tangent, acceleration, 0.5 * t), t)
		var v := F.add(tangent, acceleration, t)
		if signum > 0.0:
			var body := System.local(id, local_epoch + t)
			p = F.add(p, body.position_m, -1.0)
			v = F.add(v, body.velocity_mps, -1.0)
		var r := F.norm(p)
		return {"t": t, "r": r, "speed": F.norm(v), "slope": signum * F.dot(p, v),
			"clearance": signum * (r - radius)}

	func _root(lo: float, hi: float, id: String, side: float, radius: float) -> float:
		while true:
			var t := lo + (hi - lo) * 0.5
			if t == lo or t == hi:
				return hi
			if _at(t, id, side, radius).clearance <= 0.0:
				hi = t
			else:
				lo = t
		return hi

	# Bound the second derivative of signed squared clearance / 2 by
	# |v|² + |r||a|. Its linear interpolation error is at most B dt²/8.
	# Monotone intervals have at most one crossing. Visit earlier intervals
	# first, including visits with both endpoints on the original side.
	func _edge(id: String, side: float, radius: float, dt: float) -> float:
		var limit := F.norm(acceleration)
		var slack := System.uncertainty(id)
		if side > 0.0:
			local_epoch = phase_epoch(id, epoch) + elapsed
			limit += System.BODIES[id].orbit_m * System.rate(id) ** 2
		var left := _at(0.0, id, side, radius)
		var pending := [_at(dt, id, side, radius)]
		var exterior := 0.0
		while pending:
			var right: Dictionary = pending.back()
			var span: float = right.t - left.t
			var speed := minf(left.speed, right.speed) + span * limit
			var far := maxf(left.r, right.r) + span * span * limit * 0.125
			var bound := speed * speed + far * limit
			var g := minf(left.clearance * (left.r + radius), right.clearance * (right.r + radius))
			if g <= 0.25 * bound * span ** 2 + 2.0 * radius * slack:
				var inward: bool = minf(left.slope, right.slope) < -bound * span
				var outward: bool = maxf(left.slope, right.slope) > bound * span
				if inward and right.clearance <= 0.0:
					# A tangency can sample a few ulps inside. Require a
					# resolved penetration or enough motion to prove one.
					if right.clearance < -slack or right.slope ** 2 > 4.0 * radius * slack * bound:
						return _root(exterior, right.t, id, side, radius)
				if not inward and not outward:
					var mid: float = left.t + 0.5 * span
					if left.t < mid and mid < right.t and speed * span > slack:
						pending.append(_at(mid, id, side, radius))
						continue
			left = pending.pop_back()
			if left.clearance > 0.0:
				exterior = left.t
		return INF

	func first(source: String, dt: float) -> Dictionary:
		var radius := F.norm(position)
		var travel := dt * (F.norm(tangent) + 0.5 * dt * F.norm(acceleration))
		var hit := INF
		var destination := ""
		var parent: String = System.BODIES[source].parent
		if parent and radius + travel >= System.sphere(source) - System.uncertainty(source):
			hit = _edge(source, -1.0, System.sphere(source), dt)
			destination = parent
		for id in System.BODIES:
			var body: Dictionary = System.BODIES[id]
			if body.parent != source or absf(radius - body.orbit_m) > travel + System.sphere(id) + System.uncertainty(id):
				continue
			var t := _edge(id, 1.0, System.sphere(id), minf(dt, hit))
			if t < hit:
				hit = t
				destination = id
		return {"time_s": hit, "destination": destination} if is_finite(hit) else {}


static func advance(p: Array, v: Array, environment: Dictionary, epoch_s: float,
		dt: float, dv: Array, shift: Array) -> Dictionary:
	var source := System.primary(environment)
	if not source or dt <= 0.0:
		return {}
	var state := {"position_m": p, "velocity_mps": v, "environment": environment, "crossings": []}
	var elapsed := 0.0
	while elapsed < dt:
		var remaining := dt - elapsed
		var motion := Drift.new(state, dv, shift, epoch_s, remaining, elapsed)
		var hit := motion.first(source, remaining)
		if not hit or elapsed + hit.time_s <= elapsed:
			if not state.crossings:
				return {}
			Orbit.translate(state, dv, shift, remaining)
			break
		var fraction: float = hit.time_s / remaining
		var impulse := F.scale(dv, fraction)
		var offset := F.scale(shift, fraction)
		Orbit.translate(state, impulse, offset, hit.time_s)
		elapsed += hit.time_s
		var child: String = source if System.BODIES[source].parent == hit.destination else hit.destination
		var at := Drift.phase_epoch(child, epoch_s) + elapsed
		var next := System.convert(state.position_m, state.velocity_mps, source, hit.destination, at)
		state.crossings.append({"source": source, "destination": hit.destination, "time_s": elapsed})
		source = hit.destination
		state.position_m = next.position_m
		state.velocity_mps = next.velocity_mps
		state.environment = System.environment(source)
		dv = F.add(dv, impulse, -1.0)
		shift = F.add(shift, offset, -1.0)
	return state
