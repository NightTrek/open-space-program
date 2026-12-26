extends RefCounted
## When two almost synchronous spacecraft fly together, inertial speeds
## are a very loose bound on how quickly the range can change. Distances
## and their derivatives are the same in a uniformly rotating frame.
const F = preload("res://core/rigid/frame.gd")
const ROUND_OFF := 64.0 * preload("res://core/flight/escape.gd").EPS
var _speed := 0.0
var _speed_gradient := 0.0
var _acceleration := 0.0
var _acceleration_gradient := 0.0
var _same := false


# For unit radius vector u and orbit normal n the velocity hodograph is
# v = k n × (e + u), with k = μ / |h|. A circular ephemeris has e = 0.
static func _shape(body: Dictionary) -> Dictionary:
	if not body.has("coast"):
		return {"p": body.radius, "e": F.ZERO, "far": body.radius}
	var c = body.coast
	if c.apo_m == null or c.inclination_deg == null:
		return {}
	var position: Array = c.initial.position_m
	var velocity: Array = c.initial.velocity_mps
	var h := F.cross(position, velocity)
	var e := F.add(F.scale(F.cross(velocity, h), 1.0 / body.mu), position, -1.0 / F.norm(position))
	return {"p": F.dot(h, h) / body.mu, "e": e, "far": c.radius_m + c.apo_m}


func prepare(a: Dictionary, b: Dictionary) -> bool:
	_same = false
	if a.mu != b.mu:
		return false
	var one := _shape(a)
	var two := _shape(b)
	if not one or not two:
		return false
	var e := maxf(F.norm(one.e), F.norm(two.e)) + ROUND_OFF
	if e >= 1.0:
		return false
	var mu: float = a.mu
	var near := minf(a.radius, b.radius)
	var far := maxf(one.far, two.far)
	var dn := F.norm(F.add(a.normal, b.normal, -1.0))
	var de := F.norm(F.add(one.e, two.e, -1.0))
	_same = dn <= ROUND_OFF and de <= ROUND_OFF and absf(one.p - two.p) <= ROUND_OFF * near
	dn += ROUND_OFF
	de += ROUND_OFF
	# |Δu| <= separation / near. The equation r(1 + e·u) = p
	# bounds |Δr| by a constant plus a term linear in separation.
	var dr := (absf(one.p - two.p) + far * de) / (1.0 - e)
	var dr_gradient := far * e / (near * (1.0 - e))
	var low := sqrt(mu / maxf(one.p, two.p))
	var high := sqrt(mu / minf(one.p, two.p))
	var spin := (low + high) / (near + far)
	# Subtract spin × position from both velocities. Rotation about
	# a.normal leaves the transverse coefficient k - spin * r.
	var offset := maxf(absf(high - spin * near), absf(low - spin * far))
	_speed = (high - low) * (1.0 + e) + high * (de + dn * (1.0 + e)) + spin * dr
	_speed_gradient = offset / near + spin * dr_gradient
	# Central acceleration, centrifugal acceleration and Coriolis.
	var residual := maxf(absf(spin * spin - mu / near ** 3), absf(spin * spin - mu / far ** 3))
	var gradient := 3.0 * mu * far / near ** 4
	_acceleration = gradient * dr + spin * spin * far * dn + 2.0 * spin * _speed
	_acceleration_gradient = residual + gradient * dr_gradient + 2.0 * spin * _speed_gradient
	return true


# Two points on the same ellipse have a fixed mean-anomaly difference
# 2m. Let 2h be their eccentric-anomaly difference. Their squared range
# is 4a² [sin²(h) - (h - m)²], concave in h. Its minima therefore occur
# at the extrema of h, when the points are symmetric about an apsis.
func symmetry(a: Dictionary, b: Dictionary, first: float, last: float, lag: float) -> Array:
	if not _same or not a.has("peri_s") or not b.has("peri_s"):
		return []
	var period: float = a.coast.period_s
	if absf(period - b.coast.period_s) * maxf(1.0, last / period) > ROUND_OFF * period:
		return []
	var center: float = (a.peri_s + b.peri_s + lag) * 0.5
	var t := first + fposmod(center - first, period * 0.5)
	return [t, t + period * 0.5]


# If |a| <= A + B d, then the chord bound d <= max(endpoints) + |a| dt²/8
# bounds the whole interval whenever B dt²/8 < 1.
func curvature(distance: float, dt: float) -> float:
	var step := dt * dt * 0.125
	var weight := 1.0 - _acceleration_gradient * step
	if weight <= 0.0:
		return INF
	var far := (distance + _acceleration * step) / weight
	var speed := _speed + _speed_gradient * far
	return speed * speed + far * (_acceleration + _acceleration_gradient * far)
