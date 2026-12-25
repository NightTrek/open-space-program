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


static func forces(members: Array[Layout.Member], mass: Dictionary, s: Dictionary, air: Dictionary,
		axis: Vector3, dt: float, trace := {}) -> Dictionary:
	var out := {"force": Vector3.ZERO, "torque": Vector3.ZERO, "peak_ratio": 0.0}
	if air.rho <= 0.0 and not s.controls.parachute:
		return out
	var planet := F.rotate(F.conjugate(s.attitude_q), s.environment.rotation_rps)
	var angular := F.vector(F.add(s.angular_rps, planet, -1.0))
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
		if a.chute and dt > 0.0:
			if s.controls.parachute and a.r.enabled and air.rho > 0.0 and speed2 > 0.0:
				a.r.canopy = minf(1.0, a.r.canopy + dt / a.specs.inflate_s)
			elif not s.controls.parachute:
				a.r.canopy = 0.0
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
		if a.chute and a.r.canopy > 0.0:
			force -= direction * (pressure * a.specs.area_m2 * a.specs.cd * a.r.canopy ** 2)
		if not trace.is_empty():
			trace[a.r.id].force += force
		total += force
		torque += r.cross(force)
	out.force = total
	out.torque = torque
	return out
