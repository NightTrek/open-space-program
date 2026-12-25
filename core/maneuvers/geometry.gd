extends RefCounted
## Double precision, planet-centred inertial vectors. At the launch meridian
## +Y is radial, -Z is east and -X is the positive orbital pole.
const F = preload("res://core/rigid/frame.gd")
const Orbit = preload("res://core/rigid/orbit.gd")


static func unit(v: Array) -> Array:
	var length := F.norm(v)
	return [v[0] / length, v[1] / length, v[2] / length] if length > 0 else F.ZERO.duplicate()


static func axes(p: Array, v: Array) -> Dictionary:
	var outward := unit(p)
	var pole := F.cross(p, v)
	if F.norm(pole) == 0:
		# A purely radial orbit has no unique pole. Match Coast's convention.
		var ref := [-1.0, 0.0, 0.0] if absf(outward[0]) < 0.9 else [0.0, 0.0, 1.0]
		pole = F.cross(outward, F.cross(ref, outward))
	var normal := unit(pole)
	return {"forward": unit(F.cross(normal, outward)), "outward": outward, "normal": normal}


static func vector(frame: Dictionary, item: Dictionary) -> Array:
	return F.add(F.add(F.scale(frame.forward, item.forward_mps), frame.outward, item.outward_mps),
		frame.normal, item.normal_mps)


static func terms(frame: Dictionary, epoch: float, delta: Array) -> Dictionary:
	return {"epoch_s": epoch, "forward_mps": F.dot(frame.forward, delta),
		"outward_mps": F.dot(frame.outward, delta), "normal_mps": F.dot(frame.normal, delta)}


static func sample(p: Array, v: Array, at: float, now: float) -> Dictionary:
	return {"epoch_s": at, "time_s": at - now, "position_m": p.duplicate(), "velocity_mps": v.duplicate()}


static func point(s: Dictionary, now: float) -> Dictionary:
	return sample(s.position_m, s.velocity_mps, s.elapsed_s, now)


static func marker(row: Dictionary, at: Dictionary) -> Dictionary:
	var result := at.duplicate(true)
	result.merge(row)
	result.axes = axes(at.position_m, at.velocity_mps)
	return result


static func orbit(s: Dictionary) -> Dictionary:
	var e := Orbit.elements(s.position_m, s.velocity_mps, s.environment)
	var kind := "Ellipse"
	if s.environment.mu == 0.0:
		kind = "Linear"
	elif e.eccentricity == null or e.eccentricity >= 1.0:
		kind = "Parabola" if e.eccentricity == 1.0 else "Hyperbola"
	elif e.eccentricity < 1e-12:
		kind = "Circular"
	return {"kind": kind, "peri_m": e.periapsis_m, "apo_m": e.apoapsis_m,
		"period_s": e.period_s, "inclination_deg": e.inclination_deg, "eccentricity": e.eccentricity}


static func reject(message: String) -> Dictionary:
	return {"ok": false, "reason": message}


static func trace(label: String) -> Dictionary:
	return {"ok": true, "reason": "", "status": label, "points": [], "nodes": [],
		"companion": [], "events": [], "closest": {}, "orbit": {}, "fuel_kg": 0.0}
