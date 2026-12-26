extends RefCounted
## Cubic motion with the measured displacement and endpoint velocities.
## The independent variable u runs from zero to one over a physical interval.
const F = preload("res://core/rigid/frame.gd")
const ROUND_OFF := 64.0 * preload("res://core/flight/escape.gd").EPS


static func segment(a: Dictionary, b: Dictionary, seconds: float) -> Dictionary:
	# Work with displacements even in the stellar frame.
	var d := F.add(b.position_m, a.position_m, -1.0)
	var slope := F.scale(a.velocity_mps, seconds)
	var q := F.add(F.add(F.scale(d, 3.0), slope, -2.0), b.velocity_mps, -seconds)
	var k := F.add(F.add(slope, b.velocity_mps, seconds), d, -2.0)
	# Acceleration is affine in u. Its norm is bounded by the larger
	# endpoint value, including any curvature between the recorded ticks.
	var maximum := 2.0 * maxf(F.norm(q), F.norm(F.add(q, k, 3.0))) / (seconds * seconds)
	return {"slope": slope, "q": q, "k": k, "max_acceleration": maximum}


static func _value(coefficients: Array, t: float) -> float:
	var y := 0.0
	for i in range(coefficients.size() - 1, -1, -1):
		y = y * t + coefficients[i]
	return y


static func _bisect(coefficients: Array, left: float, right: float, sign_at_left: float) -> float:
	while true:
		var t := left + (right - left) * 0.5
		if t == left or t == right:
			return t
		var value := _value(coefficients, t)
		if value == 0.0:
			return t
		if signf(value) == sign_at_left:
			left = t
		else:
			right = t
	return left


# Isolate every real root inside (0,1). The derivative partitions a
# polynomial into monotone intervals. Retain a common critical root at
# working precision, including a flat or repeated point of closest pass.
static func _roots(c: Array) -> Array:
	while c.size() > 1 and c.back() == 0.0:
		c.pop_back()
	if c.size() == 1:
		return []
	if c.size() == 2:
		var x: float = -c[0] / c[1]
		return [x] if 0.0 < x and x < 1.0 else []
	var derivative := []
	var tail := 0.0
	for i in range(1, c.size()):
		derivative.append(c[i] * i)
		tail += absf(c[i])
	if absf(c[0]) > tail:
		return []
	var uncertainty := ROUND_OFF * (absf(c[0]) + tail)
	var points := _roots(derivative)
	points.append(1.0)
	var left := 0.0
	var before: float = c[0]
	var result := []
	for right in points:
		var value := _value(c, right)
		if absf(value) <= uncertainty:
			value = 0.0
			if right < 1.0:
				result.append(right)
		elif before and signf(before) != signf(value):
			result.append(_bisect(c, left, right, signf(before)))
		left = right
		before = value
	return result


## Stationary range epochs within a smooth interval. The relative
## displacement is itself cubic, so d(|r|²/2)/du = r·r' is a quintic.
static func stationary(a: Dictionary, b: Dictionary, seconds: float) -> Array:
	var arc := segment(a, b, seconds)
	var p: Array = a.position_m
	var v: Array = arc.slope
	var q: Array = arc.q
	var k: Array = arc.k
	return _roots([F.dot(p, v), F.dot(v, v) + 2.0 * F.dot(p, q),
		3.0 * (F.dot(p, k) + F.dot(v, q)), 4.0 * F.dot(v, k) + 2.0 * F.dot(q, q),
		5.0 * F.dot(q, k), 3.0 * F.dot(k, k)])
