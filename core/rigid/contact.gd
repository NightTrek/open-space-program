extends RefCounted
## Unilateral impulses at actual hull and suspension points. An implicit
## spring constraint supports gear compression. The floor never pulls down.
const Rows := preload("res://core/rigid/contact_rows.gd")
const Structure = preload("res://core/rigid/structure.gd")
const F = preload("res://core/rigid/frame.gd")


class Motion:
	var v: Vector3
	var w: Vector3


static func clearance(rows: Dictionary, mass: Dictionary, normal: Vector3, gear: float) -> float:
	var lowest := INF
	for a in rows.values():
		if not a.d.gear.is_empty() and gear == 0.0:
			continue
		for point in a.contacts:
			lowest = minf(lowest, normal.dot(point - mass.at))
	return lowest


# Seed the normal multipliers together. At a nearly symmetric landing, a
# zero initial guess loads the first foot in isolation, exciting a roll
# that a finite number of sequential impulses does not fully remove.
static func _share_support(motion: Motion, contacts: Rows, up: Vector3, mass: Dictionary) -> void:
	var normal_speed := up.dot(motion.v)
	var mean := Vector3.ZERO
	for i in contacts.points.size():
		if normal_speed + contacts.lever[i * 3].dot(motion.w) >= 0.0:
			# One or more feet are lifting. Keep the individual solve.
			return
		mean += contacts.points[i]
	if normal_speed >= 0.0:
		return
	mean /= contacts.points.size()
	# Stopping linear and angular momentum requires a centre of pressure
	# within the footprint. A separating plane along the required offset
	# identifies tipping impacts that should keep the individual solve.
	var spin := F.vector(F.apply(mass.tensor, F.array(motion.w)))
	var couple: Vector3 = (mean - mass.at).cross(motion.v * mass.kg) - spin
	# Compare the offset times the stopping impulse to avoid dividing by
	# a nearly zero closing speed. This only tests the initial guess.
	var direction := up.cross(couple)
	var extent := 0.0
	for i in contacts.points.size():
		extent = maxf(extent, (contacts.points[i] - mean).dot(direction))
	if extent * (-normal_speed * mass.kg) < direction.length_squared():
		return
	var arm := contacts.lever_sum / contacts.points.size()
	var rate := F.vector(F.apply(mass.inverse, F.array(arm)))
	# Effective inverse mass of the rigid patch at its pressure centre.
	var speed := -(normal_speed + arm.dot(motion.w))
	var impulse: float = maxf(0.0, speed / (1.0 / mass.kg + arm.dot(rate)))
	for i in contacts.points.size():
		contacts.impulse[i * 3] = impulse / contacts.points.size()
	motion.v += up * (impulse / mass.kg)
	motion.w += rate * impulse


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
	var contacts: Rows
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
			if not contacts:
				contacts = Rows.new(mass)
			contacts.add(a, point, r, up, gap, s.controls, dt, not trace.is_empty())
	if not contacts:
		return
	# An axial landing on a flat symmetric base has an exact simultaneous
	# solution. A point-by-point solver otherwise introduces a fictitious
	# roll from whichever support point happens to be processed first.
	var centered := w == Vector3.ZERO and v.cross(up) == Vector3.ZERO
	var sprung := contacts.sprung
	centered = centered and not sprung and contacts.lever_sum == Vector3.ZERO
	if centered:
		for i in contacts.points.size():
			contacts.impulse[i * 3] = speed * mass.kg / contacts.points.size()
		motion.v = v + up * speed
	elif not sprung and contacts.points.size() > 1:
		_share_support(motion, contacts, up, mass)
	# Iterations refine the same simultaneous contact constraints. They do
	# not add elapsed time, motor work or another gravitational impulse.
	if not centered:
		contacts.iterate(motion)
	for i in contacts.points.size():
		s.ground_n += contacts.impulse[i * 3] / dt
		s.contact_count += int(contacts.impulse[i * 3] > 0)
		if not trace.is_empty():
			var k := i * 3
			var impulse := contacts.n[k] * contacts.impulse[k] + contacts.n[k + 2] * contacts.impulse[k + 2] \
				+ contacts.n[k + 1] * contacts.impulse[k + 1]
			var id := contacts.parts[i]
			Structure.contact(trace[id], rows[id], contacts.points[i], impulse, dt)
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
