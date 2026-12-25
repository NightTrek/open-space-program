extends RefCounted
## Unilateral impulses at actual hull and suspension points. An implicit
## spring constraint supports gear compression. The floor never pulls down.
const Structure = preload("res://core/rigid/structure.gd")
const F = preload("res://core/rigid/frame.gd")


class Motion:
	var v: Vector3
	var w: Vector3


class Axis:
	var n: Vector3
	var delta: Vector3
	var turn: Vector3
	var lever: Vector3
	var inverse: float
	var lambda := 0.0

	func _init(r: Vector3, direction: Vector3, mass: Dictionary) -> void:
		n = direction
		delta = n / mass.kg
		lever = r.cross(n)
		turn = F.vector(F.apply(mass.inverse, F.array(lever)))
		inverse = 1.0 / mass.kg + lever.dot(turn)


class Constraint:
	var normal: Axis
	var along: Axis
	var across: Axis
	var gamma := 0.0
	var speed: float
	var along_mu := 0.65
	var side_mu := 0.65
	var part: int
	var point: Vector3


static func clearance(rows: Dictionary, mass: Dictionary, normal: Vector3, gear: float) -> float:
	var lowest := INF
	for a in rows.values():
		if not a.d.gear.is_empty() and gear == 0.0:
			continue
		for point in a.contacts:
			lowest = minf(lowest, normal.dot(point - mass.at))
	return lowest


static func _constraint(row: Dictionary, r: Vector3, n: Vector3, gap: float,
		mass: Dictionary, controls: Dictionary, dt: float) -> Constraint:
	var gear: Dictionary = row.d.gear
	var forward: Vector3 = row.b.y if not gear.is_empty() else Vector3.UP
	var tangent := n.cross(forward)
	if tangent.length_squared() < 1e-10:
		tangent = n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.BACK)
	tangent = tangent.normalized()
	var c := Constraint.new()
	c.normal = Axis.new(r, n, mass)
	c.along = Axis.new(r, tangent.cross(n), mass)
	c.across = Axis.new(r, tangent, mass)
	c.speed = -gap / dt
	if not gear.is_empty():
		var stiffness: float = gear.spring_n_m
		var b: float = gear.damper_ns_m + dt * stiffness
		if b > 0.0:
			c.gamma = 1.0 / (dt * b)
			c.speed = -gap * stiffness / b
		c.along_mu = lerpf(gear.rolling_mu, gear.brake_mu, controls.brake)
		c.side_mu = gear.lateral_mu
	return c


static func _impulse(motion: Motion, row: Axis, target: float, lower: float, upper: float,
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
	var radius := F.norm(s.position_m)
	var h: float = radius - s.environment.radius_m
	if h > reach or not s.environment.surface:
		return
	var radial := F.scale(s.position_m, 1.0 / radius)
	var inverse := F.conjugate(s.attitude_q)
	var up := F.vector(F.rotate(inverse, radial)).normalized()
	var spin := F.cross(s.environment.rotation_rps, s.position_m)
	var v := F.vector(F.rotate(inverse, F.add(s.velocity_mps, spin, -1.0)))
	var w := F.vector(F.add(s.angular_rps, F.rotate(inverse, s.environment.rotation_rps), -1.0))
	var motion := Motion.new()
	motion.v = v
	motion.w = w
	var contacts: Array[Constraint] = []
	var speed := 0.0
	var center: Vector3 = mass.at
	var lowest := INF
	for a in rows.values():
		if not a.d.gear.is_empty() and s.controls.gear == 0.0:
			continue
		var travel: float = a.d.gear.get("stroke_m", 0.0)
		for point: Vector3 in a.contacts:
			var r := point - center
			var gap := h + up.dot(r)
			# The impulse loop changes motion only. Its final penetration
			# correction uses this same pre-impulse clearance and travel.
			lowest = minf(lowest, gap + travel)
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
	if lowest < 0.0:
		s.position_m = F.add(s.position_m, radial, -lowest)
