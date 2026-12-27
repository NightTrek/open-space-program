extends RefCounted
## Relative flow at each part includes its rotational point velocity.
const Layout := preload("res://core/rigid/layout.gd")
const F = preload("res://core/rigid/frame.gd")


static func axes(controls: Dictionary, angular: Array) -> Vector3:
	var stick := Vector3(controls.pitch, controls.roll, -controls.yaw)
	if controls.damping > 0.0:
		for i in 3:
			if stick[i] == 0.0:
				stick[i] = clampf(-angular[i] * controls.damping * 2.0, -1.0, 1.0)
	return stick


static func _deflect(kind: String, axis: Vector3, flap: float, normal: Vector3, x: float) -> float:
	# Positive pitch lifts the nose. Positive roll lowers the starboard wing.
	# A 180° rotation of a mirrored wing reverses its geometric normal.
	var pitch := -axis.x
	var roll := -axis.y * signf(x)
	match kind:
		"pitch": return pitch * signf(normal.z)
		"roll": return roll * signf(normal.z)
		"flap": return flap * signf(normal.z)
		"yaw": return axis.z * signf(normal.x)
		"elevon": return clampf(pitch + roll, -1.0, 1.0) * signf(normal.z)
	return 0.0


static func _surface(a: Layout.Member, d: Layout.Surface, axis: Vector3, flap: float, direction: Vector3,
		pressure: float, out: Dictionary) -> Vector3:
	var n := d.normal
	var chord := d.chord
	var deflection := _deflect(d.control, axis, flap, n, a.p.x) * d.deflect_rad
	var scale := direction.dot(chord)
	var normal := direction.dot(n)
	var angle := atan2(-normal, absf(scale)) + deflection
	var linear: float = angle * d.cl_alpha
	var ratio: float = absf(linear / d.cl_max) if d.cl_max > 0.0 else 0.0
	# Small incidence has the authored slope. Saturation is continuous,
	# followed by loss of attached lift and rising broadside drag.
	var cl := linear / sqrt(sqrt(1.0 + ratio ** 4)) * cos(angle) ** 2 if d.cl_max > 0.0 else 0.0
	var cd: float = d.cd0 + cl * cl / d.induced + 1.15 * sin(angle) ** 2
	var f := (n - direction * normal).normalized()
	var useful := scale * scale + normal * normal
	out.peak_ratio = maxf(out.peak_ratio, ratio)
	return (f * cl * useful - direction * cd) * (pressure * d.area_m2)


static func _body(a: Layout.Member, direction: Vector3, pressure: float) -> Vector3:
	var v := a.inverse_basis * direction
	var drag := a.forward_drag if v.y >= 0 else a.reverse_drag
	var front := drag * absf(v.y)
	# Cross-flow loading on the projected sides. Each drag component
	# opposes local motion, including spin about the centre of mass.
	var side := Vector3(a.side_x * absf(v.x) * v.x, 0.0, a.side_z * absf(v.z) * v.z)
	return (-direction * front - a.basis * side * 0.82) * pressure


static func evaluate(rows: Dictionary, mass: Dictionary, s: Dictionary, air: Dictionary,
		axis: Vector3, dt: float, trace := {}) -> Dictionary:
	var members: Array[Layout.Member] = []
	if air.rho > 0.0 or s.controls.parachute:
		for a in rows.values():
			members.append(Layout.Member.new(a))
	return forces(members, mass, s, air, axis, dt, trace)


## For a frozen body the change in air-relative kinetic energy from a held
## load is -h P + h² Q/2. Refresh before the quadratic term exceeds 1/256
## of the dissipated work. Resolve the rotation of the sampled force too.
static func interval(members: Array[Layout.Member], mass: Dictionary, s: Dictionary,
		air: Dictionary, axis: Vector3, dt: float) -> Dictionary:
	var requested := dt
	var result := _estimate(members, mass, s, air, axis, dt)
	# Canopy drag depends on the square of the fraction reached at the
	# end of this step. A shorter step can expose a glancing side load.
	# Recheck both the duration and direction before committing anything.
	while result.changed_canopy and result.dt < dt:
		var next: float = result.dt
		if dt < requested:
			# Repeated rejection must make progress even near a crossover.
			next = minf(next, 0.5 * dt)
		if requested - next == requested:
			result.dt = dt
			result.fixed_direction = true
			break
		dt = next
		result = _estimate(members, mass, s, air, axis, dt)
	return result


static func _estimate(members: Array[Layout.Member], mass: Dictionary, s: Dictionary,
		air: Dictionary, axis: Vector3, dt: float) -> Dictionary:
	var load := forces(members, mass, s, air, axis, dt, {}, true)
	load.dt = dt
	load.fixed_direction = false
	if load.force == Vector3.ZERO and load.torque == Vector3.ZERO:
		return load
	var force := F.array(load.force)
	var moment := F.array(load.torque)
	var loss := -F.dot(force, F.array(air.flow)) - F.dot(moment, load.spin)
	if loss <= 0.0:
		return load
	var acceleration := F.apply(mass.inverse, moment)
	var rate: float = (F.dot(force, force) / mass.kg + F.dot(moment, acceleration)) / loss
	var sweep := F.norm(s.angular_rps) + sqrt(F.norm(acceleration))
	var step := 1.0 / maxf(128.0 * rate, 32.0 * sweep)
	if step > 0.0 and step < dt and dt - step < dt:
		# Share the remaining time between enough samples to respect the
		# bound. Taking the full limit first can leave a short last solve
		# and make a wheel leave and regain contact during rotation.
		load.dt = minf(step, dt / ceilf(dt / step))
	# For grazing flow even a small turn can point a passive load along
	# the motion. Retain the sampled direction when the estimated change
	# of work rate on turning through half a step exceeds half the loss.
	load.fixed_direction = load.dt * sweep * air.speed * F.norm(force) >= loss
	return load


static func forces(members: Array[Layout.Member], mass: Dictionary, s: Dictionary, air: Dictionary,
		axis: Vector3, dt: float, trace := {}, predict := false) -> Dictionary:
	var out := {"force": Vector3.ZERO, "torque": Vector3.ZERO, "peak_ratio": 0.0}
	if predict:
		out.changed_canopy = false
	if air.rho <= 0.0 and not s.controls.parachute:
		return out
	var planet := F.rotate(F.conjugate(s.attitude_q), s.environment.rotation_rps)
	var spin := F.add(s.angular_rps, planet, -1.0)
	if predict:
		out.spin = spin
	var angular := F.vector(spin)
	var total := Vector3.ZERO
	var torque := Vector3.ZERO
	var at: Vector3 = mass.at
	var flow: Vector3 = air.flow
	var rho: float = air.rho
	var gear_down: bool = s.controls.gear != 0.0
	for a in members:
		if a.gear and not gear_down:
			continue
		var r := a.p - at
		var v := flow + angular.cross(r)
		var speed2 := v.length_squared()
		var canopy: float = a.r.canopy if a.chute else 0.0
		if a.chute and dt > 0.0:
			if s.controls.parachute and a.r.enabled and air.rho > 0.0 and speed2 > 0.0:
				canopy = minf(1.0, canopy + dt / a.specs.inflate_s)
			elif not s.controls.parachute:
				canopy = 0.0
			if predict:
				out.changed_canopy = out.changed_canopy or a.r.canopy != canopy
			else:
				a.r.canopy = canopy
		if speed2 == 0.0:
			continue
		var pressure := 0.5 * rho * speed2
		var direction := v / sqrt(speed2)
		var force := Vector3.ZERO
		if a.surfaces.is_empty():
			force = _body(a, direction, pressure)
		else:
			var effective := axis if a.r.enabled else Vector3.ZERO
			for surface in a.surfaces:
				force += _surface(a, surface, effective, s.controls.flap if a.r.enabled else 0.0,
					direction, pressure, out)
		if a.chute and canopy > 0.0:
			force -= direction * (pressure * a.specs.area_m2 * a.specs.cd * canopy ** 2)
		if not trace.is_empty():
			trace[a.r.id].force += force
		total += force
		torque += r.cross(force)
	out.force = total
	out.torque = torque
	return out
