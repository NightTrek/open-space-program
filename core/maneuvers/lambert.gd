extends RefCounted
## Single-revolution-boundary Lambert solution. Choose the sense of travel
## nearest the current orbital pole. All positions are relative to one body.
const F = preload("res://core/rigid/frame.gd")
const G = preload("res://core/maneuvers/geometry.gd")


# Hypergeometric series in Battin's expression. The parabolic neighbourhood
# otherwise subtracts two nearly identical time terms and loses precision.
static func _series(z: float) -> float:
	var sum := 1.0
	var term := 1.0
	var k := 0
	while true:
		term *= z * (3.0 + k) / (2.5 + k)
		var total := term + sum
		if total == sum:
			break
		sum = total
		k += 1
	return sum


static func _time(x: float, y: float, lambda: float) -> float:
	var q := 1.0 - x * x
	if absf(q) < 0.125:
		var eta := y - lambda * x
		var z := 0.5 * (1.0 - lambda - x * eta)
		return eta * ((2.0 / 3.0) * eta * eta * _series(z) + 2.0 * lambda)
	var psi := acos(clampf(x * y + lambda * q, -1.0, 1.0)) if q > 0 else asinh((y - x * lambda) * sqrt(-q))
	return (psi / sqrt(absf(q)) - x + lambda * y) / q


static func _y(x: float, lambda: float) -> float:
	return sqrt(maxf(0.0, 1.0 - lambda * lambda * (1.0 - x * x)))


static func _root(time: float, lambda: float) -> float:
	var lo := -1.0
	var hi := 1.0
	while _time(hi, _y(hi, lambda), lambda) > time:
		hi *= 2.0
		if not is_finite(hi * hi):
			return INF
	while true:
		var middle := 0.5 * (hi + lo)
		if middle == hi or middle == lo:
			break
		var cost := _time(middle, _y(middle, lambda), lambda)
		if cost > time:
			lo = middle
		else:
			hi = middle
	return hi


static func solve(p: Array, v: Array, target: Array, seconds: float, mu: float) -> Dictionary:
	var r := F.norm(p)
	var end := F.norm(target)
	if r <= 0.0 or end <= 0.0 or seconds <= 0.0 or mu <= 0.0:
		return {}
	var chord := F.norm(F.add(target, p, -1.0))
	if chord == 0.0:
		# Return to the same point after one period. The current departure
		# heading fixes the otherwise undetermined orbital plane.
		var a := pow(mu * (seconds / TAU) ** 2, 1.0 / 3.0)
		var squared := mu * (2.0 / r - 1.0 / a)
		if squared <= 0.0 or F.norm(v) == 0:
			return {}
		var velocity := F.scale(G.unit(v), sqrt(squared))
		return {"launch": velocity, "arrival": velocity}
	var semiperimeter := 0.5 * (r + end + chord)
	var reference: Array = G.axes(p, v).normal
	var h := F.cross(p, target)
	var normal := G.unit(h)
	var lambda := sqrt(maxf(0.0, 1.0 - chord / semiperimeter))
	if F.norm(h) <= 8.0 * 2.220446049250313e-16 * r * end:
		normal = reference
	elif F.dot(reference, normal) < 0.0:
		normal = F.scale(normal, -1.0)
		lambda = -lambda
	var duration := sqrt(2.0 * mu / semiperimeter ** 3) * seconds
	if not is_finite(duration) or duration <= 0.0:
		return {}
	var x := _root(duration, lambda)
	if not is_finite(x):
		return {}
	var y := _y(x, lambda)
	var gamma := sqrt(0.5 * mu * semiperimeter)
	var rho := clampf((r - end) / chord, -1.0, 1.0)
	var sigma := sqrt(maxf(0.0, 1.0 - rho * rho))
	var vr0 := gamma * ((lambda * y - x) - rho * (lambda * y + x)) / r
	var vr1 := -gamma * ((lambda * y - x) + rho * (lambda * y + x)) / end
	var momentum := gamma * sigma * (y + lambda * x)
	var u := G.unit(p)
	var w := G.unit(target)
	return {"launch": F.add(F.scale(u, vr0), F.cross(normal, u), momentum / r),
		"arrival": F.add(F.scale(w, vr1), F.cross(normal, w), momentum / end)}
