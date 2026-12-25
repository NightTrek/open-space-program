extends RefCounted
## Between time-matched positions, use the endpoint velocities too. The
## stationary points of a cubic Hermite separation have a quintic equation.
const F = preload("res://core/rigid/frame.gd")


static func _value(coefficients: Array, t: float) -> float:
	var answer := 0.0
	for i in range(coefficients.size() - 1, -1, -1):
		answer = answer * t + coefficients[i]
	return answer


# Split at derivative roots to get monotone intervals. Bisect crossings
# until the adjacent representable doubles admit no better parameter.
static func _roots(poly: Array) -> Array:
	while poly and poly.back() == 0.0:
		poly.pop_back()
	if poly.size() < 2:
		return []
	if poly.size() == 2:
		var root: float = -poly[0] / poly[1]
		return [root] if root > 0.0 and root < 1.0 else []
	var derivative := []
	for i in range(1, poly.size()):
		derivative.append(poly[i] * i)
	var answer := []
	var a := 0.0
	for b in _roots(derivative) + [1.0]:
		var lo := a
		var hi: float = b
		var f := _value(poly, lo)
		var g := _value(poly, hi)
		if f == 0.0 and a > 0.0:
			answer.append(a)
		if f != 0.0 and g != 0.0 and signf(f) != signf(g):
			while true:
				var x := 0.5 * (lo + hi)
				if x == lo or x == hi:
					break
				var y := _value(poly, x)
				if y == 0.0:
					lo = x
					break
				if signf(f) == signf(y):
					lo = x
				else:
					hi = x
			answer.append(lo)
		a = b
	return answer


static func _curve(a: Dictionary, b: Dictionary, span: float) -> Array:
	var difference := F.add(b.position_m, a.position_m, -1.0)
	var u := F.scale(a.velocity_mps, span)
	var v := F.scale(b.velocity_mps, span)
	return [a.position_m, u, F.add(F.add(F.scale(difference, 3.0), u, -2.0), v, -1.0),
		F.add(F.add(u, v), difference, -2.0)]


static func _at(c: Array, t: float) -> Array:
	return F.add(c[0], F.add(c[1], F.add(c[2], c[3], t), t), t)


static func _consider(best: Dictionary, source: Dictionary, p: Array, separation: Array,
		velocity: Array, offset := 0.0) -> Dictionary:
	var distance := F.norm(separation)
	if best and distance >= best.distance_m:
		return best
	return {"position_m": p.duplicate(), "target_m": F.add(p, separation), "distance_m": distance,
		"speed_mps": F.norm(velocity), "time_s": source.time_s + offset, "epoch_s": source.epoch_s + offset}


static func closest(points: Array, companion: Array) -> Dictionary:
	var best := {}
	for i in mini(points.size(), companion.size()):
		var a: Dictionary = points[i]
		var b: Dictionary = companion[i]
		best = _consider(best, a, a.position_m, F.add(b.position_m, a.position_m, -1.0),
			F.add(b.velocity_mps, a.velocity_mps, -1.0))
		if i == 0 or a.time_s <= points[i - 1].time_s:
			continue
		var start: Dictionary = points[i - 1]
		var span: float = a.time_s - start.time_s
		var path := _curve(start, a, span)
		var delta := _curve(companion[i - 1], b, span)
		for j in 4:
			delta[j] = F.add(delta[j], path[j], -1.0)
		var poly := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		for j in 4:
			for k in range(1, 4):
				poly[j + k - 1] += k * F.dot(delta[j], delta[k])
		for u in _roots(poly):
			var speed := F.scale(F.add(delta[1], F.add(F.scale(delta[2], 2.0), delta[3], 3.0 * u), u), 1.0 / span)
			best = _consider(best, start, _at(path, u), _at(delta, u), speed, u * span)
	return best
