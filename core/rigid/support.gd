extends RefCounted
## A player-requested deck restraint or recovery anchor. The command records
## both restraint impulses instead of ending flight or erasing an impact.
const F = preload("res://core/rigid/frame.gd")
const Contact = preload("res://core/rigid/contact.gd")


static func grounded(s: Dictionary, rows: Dictionary, mass: Dictionary) -> bool:
	return _supported(s, rows, mass, false)


static func _supported(s: Dictionary, rows: Dictionary, mass: Dictionary, restoring: bool) -> bool:
	if not s.environment.surface:
		return false
	var radius := F.norm(s.position_m)
	var normal := F.vector(F.rotate(F.conjugate(s.attitude_q), F.scale(s.position_m, 1.0 / radius)))
	var height: float = radius - s.environment.radius_m
	var gear: float = s.controls.gear
	var lowest := Contact.clearance(rows, mass, normal, gear)
	if restoring and gear == 0.0:
		# Older saves accepted a restraint with every contact stowed.
		# Keep those poses readable without allowing new anchors in air.
		if lowest == INF:
			return true
		# Gear can retract after capture. The anchor records the pose, not
		# the gear setting. Deployed geometry includes the fixed hull.
		gear = 1.0
		lowest = Contact.clearance(rows, mass, normal, gear)
	# Preserve the original projection for manual restraints and old saves.
	if _touching(height, lowest):
		return true
	# Contact.solve normalizes after conversion to Vector3. A captured hull
	# can rest on that plane even if the raw projection leaves a tiny gap.
	return s.secured and _touching(height, Contact.clearance(rows, mass, normal.normalized(), gear))


static func _touching(height: float, lowest: float) -> bool:
	# Positions are doubles. Local catalogue dimensions are Godot floats.
	return is_finite(lowest) and height + lowest <= 1.2e-7 * maxf(1.0, absf(lowest))


static func engage(s: Dictionary, mass: Dictionary) -> void:
	var spin: Array = s.environment.rotation_rps
	var v := F.cross(spin, s.position_m)
	var w := F.rotate(F.conjugate(s.attitude_q), spin)
	s.anchor = {"tick": s.tick, "p": s.position_m, "q": s.attitude_q,
		"impulse_ns": F.scale(F.add(v, s.velocity_mps, -1.0), mass.kg),
		"angular_nms": F.apply(mass.tensor, F.add(w, s.angular_rps, -1.0))}
	s.velocity_mps = v
	s.angular_rps = w
	# Calm support. Any aerodynamic load is resolved from the held pose
	# when the body refreshes its air and control-surface measurements.
	var r := F.norm(s.position_m)
	s.ground_n = maxf(0.0, mass.kg * (s.environment.mu / (r * r) - F.dot(v, v) / r))
	s.coast = {}
	s.secured = true


## Inertial newtons exerted by the entire restraint on the craft.
## A deck-fixed centre has acceleration Ω × v. Its reaction balances
## gravity and the wind load, including the lateral component of lift.
static func reaction(s: Dictionary) -> Dictionary:
	if not s or not s.secured:
		return {}
	var radius := F.norm(s.position_m)
	var up := F.scale(s.position_m, 1.0 / radius)
	var centripetal := F.cross(s.environment.rotation_rps, s.velocity_mps)
	var demand := F.add(centripetal, up, s.environment.mu / (radius * radius))
	var aero := F.rotate(s.attitude_q, s.aero_body_n)
	var force := F.add(F.scale(demand, s.mass_kg), aero, -1.0)
	var normal := F.dot(up, force)
	return {"force_n": force, "normal_n": normal, "lateral_n": F.add(force, up, -normal)}


static func release(s: Dictionary) -> void:
	if s.secured and s.analysis.passive.has("wind"):
		s.analysis.passive = {}
	s.secured = false
	s.anchor = {}


static func coast(s: Dictionary, ticks: int) -> void:
	s.tick += ticks
	var a: Dictionary = s.anchor
	var dt: float = (s.tick - a.tick) / float(s.hz)
	var spin: Array = s.environment.rotation_rps
	var q := F.spin(F.IDENTITY, spin, dt)
	s.position_m = F.rotate(q, a.p)
	s.attitude_q = F.spin(a.q, F.rotate(F.conjugate(a.q), spin), dt)
	s.velocity_mps = F.cross(spin, s.position_m)
	s.angular_rps = F.rotate(F.conjugate(s.attitude_q), spin)


static func valid(s: Dictionary, rows: Dictionary, mass: Dictionary) -> bool:
	if not s.get("secured") is bool or not s.get("secure_on_contact") is bool or not s.get("anchor") is Dictionary:
		return false
	if not s.secured:
		return s.anchor.is_empty()
	var a: Dictionary = s.anchor
	if not s.coast.is_empty() or not F.whole(a.get("tick")) or a.tick < 0 or a.tick > s.tick:
		return false
	if not F.valid(a.get("q"), 4) or not F.valid(a.get("p")) or not F.valid(a.get("impulse_ns")):
		return false
	if not F.valid(a.get("angular_nms")) or not _supported(s, rows, mass, true):
		return false
	var trial := s.duplicate()
	coast(trial, 0)
	if F.norm(F.add(trial.position_m, s.position_m, -1.0)) > 1e-5:
		return false
	for field in ["velocity_mps", "angular_rps", "attitude_q"]:
		for i in s[field].size():
			if absf(s[field][i] - trial[field][i]) > 1e-8:
				return false
	return true
