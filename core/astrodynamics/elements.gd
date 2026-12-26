extends RefCounted
## Osculating measurements in the current body frame. Angles increase
## about the -X pole from the +Y epoch meridian or specified orbital axis.
## Absent angles and periods remain null instead of inventing a direction.
const Coast = preload("res://core/projection/coast.gd")
const F = preload("res://core/rigid/frame.gd")
const NORTH := [-1.0, 0.0, 0.0]
const MERIDIAN := [0.0, 1.0, 0.0]
const ROUND_OFF := 64.0 * Coast.Universal.EPS


static func _angle(origin: Array, ray: Array, axis: Array) -> float:
	var t := atan2(F.dot(axis, F.cross(origin, ray)), F.dot(origin, ray))
	return 0.0 if absf(t) <= ROUND_OFF else rad_to_deg(fposmod(t, TAU))


static func _tilt(axis: Array, other: Array) -> float:
	return rad_to_deg(atan2(F.norm(F.cross(axis, other)), F.dot(axis, other)))


static func read(state: Dictionary) -> Dictionary:
	var c := Coast.new()
	if not c.read(state):
		return {}
	return describe(c, Coast.Orbit.environment(state.environment).mu)


static func describe(c: Coast, mu: float) -> Dictionary:
	if not c or not c.initial or not is_finite(mu) or mu < 0.0:
		return {}
	var p: Array = c.initial.position_m
	var v: Array = c.initial.velocity_mps
	var radius := F.norm(p)
	var h := F.cross(p, v)
	var hmag := F.norm(h)
	var out := {"kind": c.kind, "inclination_deg": null, "raan_deg": null,
		"argument_deg": null, "true_anomaly_deg": null, "mean_anomaly_deg": null,
		"longitude_deg": null, "argument_latitude_deg": null, "peri_longitude_deg": null,
		"eccentricity": c.eccentricity, "period_s": null, "energy_m2ps2": null,
		"momentum_m2ps": h, "peri_m": c.peri_m, "apo_m": c.apo_m,
		"axis_m": null, "semilatus_m": null, "excess_mps": null, "departure": []}
	if mu == 0.0 or c.eccentricity == null:
		return out
	var alpha := 2.0 / radius - F.dot(v, v) / mu
	if c.kind == "Parabola":
		alpha = 0.0
	out.energy_m2ps2 = -0.5 * mu * alpha
	out.semilatus_m = hmag * hmag / mu
	if alpha != 0.0:
		out.axis_m = 1.0 / alpha
	if alpha <= 0.0:
		out.excess_mps = sqrt(-mu * alpha)
	if hmag == 0.0:
		out.kind = "Radial"
		if alpha <= 0.0 and F.dot(p, v) > 0.0:
			out.departure = F.scale(p, 1.0 / radius)
		return out
	var plane := c.normal
	out.period_s = c.period_s
	out.inclination_deg = _tilt(NORTH, plane)
	var node := F.cross(NORTH, plane)
	var inclined := F.norm(node) > ROUND_OFF
	if inclined:
		node = F.scale(node, 1.0 / F.norm(node))
		out.raan_deg = _angle(MERIDIAN, node, NORTH)
		out.argument_latitude_deg = _angle(node, p, plane)
	else:
		out.longitude_deg = _angle(MERIDIAN, p, NORTH)
	if c.eccentricity == 0.0:
		return out
	var peri := F.add(F.scale(F.cross(v, h), 1.0 / mu), p, -1.0 / radius)
	peri = F.add(peri, plane, -F.dot(peri, plane))
	peri = F.scale(peri, 1.0 / F.norm(peri))
	if inclined:
		out.argument_deg = _angle(node, peri, plane)
	else:
		out.peri_longitude_deg = _angle(MERIDIAN, peri, NORTH)
	out.true_anomaly_deg = _angle(peri, p, plane)
	if alpha > 0.0:
		var E: float
		if c.eccentricity < 0.5:
			var t := deg_to_rad(out.true_anomaly_deg)
			E = atan2(sqrt(alpha) * hmag / sqrt(mu) * sin(t), c.eccentricity + cos(t))
		else:
			E = atan2(F.dot(p, v) * sqrt(alpha / mu), 1.0 - alpha * radius)
		# M = (1-e) E + e (E-sin E). Near escape evaluate both
		# small terms directly, using 1-e = periapsis radius / a.
		var q: float = out.semilatus_m / (1.0 + c.eccentricity)
		var mean := Coast.Universal._time(E, alpha * q, c.eccentricity, 1.0, 1.0)
		out.mean_anomaly_deg = rad_to_deg(fposmod(mean, TAU))
	else:
		# h v∞ / μ = sqrt(e² - 1), including almost radial escapes
		# whose eccentricity has rounded to exactly one.
		var cosine: float = -1.0 / c.eccentricity
		var sine: float = hmag * out.excess_mps / (mu * c.eccentricity)
		out.departure = F.add(F.scale(peri, cosine), F.cross(plane, peri), sine)
	return out


static func nodes(c: Coast, target_normal: Array) -> Dictionary:
	if not c or c.inclination_deg == null or c.eccentricity == null or not F.valid(target_normal):
		return {}
	var length := F.norm(target_normal)
	if length == 0:
		return {}
	var other := F.scale(target_normal, 1.0 / length)
	var result := {"inclination_deg": _tilt(other, c.normal), "ascending": {}, "descending": {}}
	var line := F.cross(other, c.normal)
	if F.norm(line) > ROUND_OFF:
		# For this sign, (h × r) · target_normal is positive.
		result.ascending = c.on_ray(line)
		result.descending = c.on_ray(F.scale(line, -1.0))
	return result
