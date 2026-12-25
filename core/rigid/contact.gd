extends RefCounted
## Unilateral impulses at actual hull and suspension points. An implicit
## spring constraint supports gear compression. The floor never pulls down.
const Structure = preload("res://core/rigid/structure.gd")
const F = preload("res://core/rigid/frame.gd")


static func clearance(rows: Dictionary, mass: Dictionary, normal: Vector3, gear: float) -> float:
	var lowest := INF
	for a in rows.values():
		if not a.d.gear.is_empty() and gear == 0.0:
			continue
		for point in a.contacts:
			lowest = minf(lowest, normal.dot(point - mass.at))
	return lowest


static func _axis(r: Vector3, n: Vector3, mass: Dictionary) -> Dictionary:
	var lever := r.cross(n)
	var turn := F.vector(F.apply(mass.inverse, F.array(lever)))
	return {"n": n, "delta": n / mass.kg, "turn": turn, "lever": lever,
		"inverse": 1.0 / mass.kg + lever.dot(turn), "lambda": 0.0}


static func _constraint(row: Dictionary, r: Vector3, n: Vector3, gap: float,
		mass: Dictionary, controls: Dictionary, dt: float) -> Dictionary:
	var gear: Dictionary = row.d.gear
	var forward: Vector3 = row.b.y if not gear.is_empty() else Vector3.UP
	var tangent := n.cross(forward)
	if tangent.length_squared() < 1e-10:
		tangent = n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.BACK)
	tangent = tangent.normalized()
	var c := {"normal": _axis(r, n, mass), "along": _axis(r, tangent.cross(n), mass),
		"across": _axis(r, tangent, mass), "gamma": 0.0, "speed": -gap / dt,
		"along_mu": 0.65, "side_mu": 0.65}
	if not gear.is_empty():
		var stiffness: float = gear.spring_n_m
		var b: float = gear.damper_ns_m + dt * stiffness
		if b > 0.0:
			c.gamma = 1.0 / (dt * b)
			c.speed = -gap * stiffness / b
		c.along_mu = lerpf(gear.rolling_mu, gear.brake_mu, controls.brake)
		c.side_mu = gear.lateral_mu
	return c


static func _impulse(motion: Dictionary, row: Dictionary, target: float, lower: float, upper: float,
		compliance := 0.0) -> void:
	var current: float = row.n.dot(motion.v) + row.lever.dot(motion.w)
	var step: float = (target - current - compliance * row.lambda) / (row.inverse + compliance)
	var accepted := clampf(row.lambda + step, lower, upper)
	motion.v += row.delta * (accepted - row.lambda)
	motion.w += row.turn * (accepted - row.lambda)
	row.lambda = accepted


static func solve(s: Dictionary, rows: Dictionary, mass: Dictionary, dt: float, reach: float, trace := {}) -> void:
	var supported: bool = s.contact_count > 0
	s.ground_n = 0.0
	s.contact_count = 0
	var h: float = F.norm(s.position_m) - s.environment.radius_m
	if h > reach or not s.environment.surface:
		return
	var radial := F.scale(s.position_m, 1.0 / F.norm(s.position_m))
	var inverse := F.conjugate(s.attitude_q)
	var up := F.vector(F.rotate(inverse, radial)).normalized()
	var spin := F.cross(s.environment.rotation_rps, s.position_m)
	var v := F.vector(F.rotate(inverse, F.add(s.velocity_mps, spin, -1.0)))
	var w := F.vector(F.add(s.angular_rps, F.rotate(inverse, s.environment.rotation_rps), -1.0))
	var motion := {"v": v, "w": w}
	var contacts := []
	var speed := 0.0
	for a in rows.values():
		if not a.d.gear.is_empty() and s.controls.gear == 0.0:
			continue
		for point in a.contacts:
			var r: Vector3 = point - mass.at
			var gap := h + up.dot(r)
			if gap > 0.0:
				continue
			speed = maxf(speed, -up.dot(v + w.cross(r)))
			# Penetration from a fast collision is a geometric correction,
			# not elastic energy. Avoid converting it to a rebound impulse.
			var item := _constraint(a, r, up, gap, mass, s.controls, dt)
			if a.d.gear.is_empty():
				item.speed = 0.0
			if not trace.is_empty():
				item.part = a.r.id
				item.point = point
			contacts.append(item)
	if contacts.is_empty():
		return
	# An axial landing on a flat symmetric base has an exact simultaneous
	# solution. A point-by-point solver otherwise introduces a fictitious
	# roll from whichever support point happens to be processed first.
	var centered := w == Vector3.ZERO and v.cross(up) == Vector3.ZERO
	var lever_sum := Vector3.ZERO
	var sprung := false
	for c in contacts:
		sprung = sprung or c.gamma > 0.0
		lever_sum += c.normal.lever
	centered = centered and not sprung and lever_sum == Vector3.ZERO
	if centered:
		for c in contacts:
			c.normal.lambda = speed * mass.kg / contacts.size()
		motion.v = v + up * speed
	# Iterations refine the same simultaneous contact constraints. They do
	# not add elapsed time, motor work or another gravitational impulse.
	for iteration in (0 if centered else 10):
		for c in contacts:
			_impulse(motion, c.normal, c.speed, 0.0, INF, c.gamma)
			var side: float = c.side_mu * c.normal.lambda
			var along: float = c.along_mu * c.normal.lambda
			_impulse(motion, c.across, 0.0, -side, side)
			_impulse(motion, c.along, 0.0, -along, along)
	for c in contacts:
		s.ground_n += c.normal.lambda / dt
		s.contact_count += int(c.normal.lambda > 0)
		if not trace.is_empty():
			var impulse: Vector3 = c.normal.n * c.normal.lambda + c.along.n * c.along.lambda + c.across.n * c.across.lambda
			Structure.contact(trace[c.part], rows[c.part], c.point, impulse, dt)
	if s.contact_count:
		s.impact_mps = maxf(speed, s.impact_mps)
		var dv := F.rotate(s.attitude_q, F.array(motion.v - v))
		s.velocity_mps = F.add(s.velocity_mps, dv)
		if supported and sprung:
			# The suspension supports the aircraft over the entire interval.
			# Include its half-kick in the drift as for gravity and thrust.
			s.position_m = F.add(s.position_m, dv, dt * 0.5)
		s.angular_rps = F.add(s.angular_rps, F.array(motion.w - w))
	var gap := INF
	for a in rows.values():
		if not a.d.gear.is_empty() and s.controls.gear == 0.0:
			continue
		var travel: float = a.d.gear.get("stroke_m", 0.0)
		for point in a.contacts:
			gap = minf(gap, h + up.dot(point - mass.at) + travel)
	if gap < 0.0:
		s.position_m = F.add(s.position_m, radial, -gap)
