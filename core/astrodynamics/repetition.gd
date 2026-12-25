extends RefCounted
## Conservative exclusions for a spacecraft on a repeating conic and a
## child on a circular orbit. No exclusion ever supplies a crossing time.
const System = preload("res://core/astrodynamics/system.gd")
const Coast = preload("res://core/projection/coast.gd")
const F = System.F
const ROUND_OFF := 64.0 * System.EPS


# To enter a sphere of radius S moving in the equator at radius R, the
# absolute sine of latitude must not exceed S/R. In the orbital plane
# this restricts the argument of latitude to windows around the nodes.
# Bound the radial denominator 1 + e·u over both windows, with u the
# radial unit vector. A miss here holds for every relative phase.
static func reachable(c: Coast, id: String) -> bool:
	var b: Dictionary = System.BODIES[id]
	var r: float = b.orbit_m
	var edge := System.sphere(id) + System.uncertainty(id)
	var p: Array = c.initial.position_m
	if c.inclination_deg == null:
		return absf(p[0]) <= edge / r * F.norm(p)
	var node := F.cross([-1.0, 0.0, 0.0], c.normal)
	var tilt := F.norm(node)
	if tilt <= edge / r:
		return true
	node = F.scale(node, 1.0 / tilt)
	var width := edge / (r * tilt)
	var mu: float = System.BODIES[b.parent].mu
	var v: Array = c.initial.velocity_mps
	var h := F.cross(p, v)
	var e := F.add(F.scale(F.cross(v, h), 1.0 / mu), p, -1.0 / F.norm(p))
	var along := absf(F.dot(e, node))
	var across := absf(F.dot(e, F.cross(c.normal, node)))
	var deviation := along * (1.0 - sqrt(1.0 - width ** 2)) + across * width + ROUND_OFF
	var latus := F.dot(h, h) / mu
	var low := latus / (r + edge) - 1.0 - deviation
	var high := latus / (r - edge) - 1.0 + deviation
	return (low <= along and along <= high) or (low <= -along and -along <= high)


# Search convergents of the period ratio for a repeating block of q
# spacecraft laps and p body laps. Cover all later blocks by inflating
# the first block's clearance by the maximum accumulated phase slip.
# A close pass in this larger envelope always requires the full search.
static func envelope(c: Coast, id: String, epoch_s: float, end: float) -> Dictionary:
	var rate := System.rate(id)
	var b: Dictionary = System.BODIES[id]
	var turns: float = end / c.period_s
	var x: float = c.period_s * rate / TAU
	var p0 := 0.0
	var p1 := 1.0
	var q0 := 1.0
	var q1 := 0.0
	while is_finite(x):
		var coefficient := floorf(x)
		var p := coefficient * p1 + p0
		var q := coefficient * q1 + q0
		# Only try a block that repeats at least as often as the
		# number of laps required to inspect it.
		if q * q > turns or 2.0 * q > turns:
			break
		var span: float = q * c.period_s
		var slip := absf(span * rate - p * TAU) * (end / span)
		var peri := maxf(c.radius_m, c.radius_m + c.peri_m)
		var speed: float = rate * b.orbit_m + sqrt(2.0 * System.BODIES[b.parent].mu / peri)
		var rounding := ROUND_OFF * (absf(epoch_s) + end + span) * speed
		var margin: float = slip * b.orbit_m + rounding
		if margin <= System.sphere(id):
			return {"span_s": span, "margin_m": margin}
		if x == coefficient:
			break
		p0 = p1
		p1 = p
		q0 = q1
		q1 = q
		x = 1.0 / (x - coefficient)
	return {}
