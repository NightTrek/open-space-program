extends RefCounted
## Select provably sufficient turns of long relative orbital motion.
## Every surviving time interval is searched on the actual trajectories.
const System = preload("res://core/astrodynamics/system.gd")
const F = System.F
const ROUND_OFF := 64.0 * System.EPS
var _before := []
var _after := []
var _pending := []
var _center := 0.0
var _period := 0.0
var _half := 0.0
var _offset := 0.0
var _step := 0.0
var _tolerance := 0.0


static func _signed_turn(x: float) -> float:
	return x - roundf(x)


# Minimize |offset + index * step| modulo one turn. After mirroring
# negative drift, a closest point is either an endpoint or adjacent to
# an integer crossing k. The crossing indices (k-offset)/step themselves
# form an arithmetic progression, with at most half as many intervals.
# Take remainders before dividing to preserve tiny resonant drifts.
static func nearest(step: float, offset: float, count: float) -> float:
	step = _signed_turn(step)
	if count <= 1.0 or step == 0.0:
		return 0.0
	offset = _signed_turn(offset) * signf(step)
	step = absf(step)
	var last := offset + (count - 1.0) * step
	var low := ceilf(offset)
	var crossings := floorf(last) - low + 1.0
	var choices := []
	if crossings > 0.0:
		var k := low + nearest(fmod(1.0, step) / step, fmod(low - offset, step) / step, crossings)
		var lower := floorf((k - offset) / step)
		choices.append(lower)
		choices.append(lower + 1.0)
	choices.append(count - 1.0)
	var best := 0.0
	var distance := absf(offset)
	for index in choices:
		if 0.0 <= index and index < count:
			var phase: float = offset + step * index
			var error := absf(_signed_turn(phase))
			if error < distance - 4.0 * System.EPS * maxf(1.0, absf(phase)):
				distance = error
				best = index
	return best


static func _term(p: Array, rate: float, signum: float) -> Dictionary:
	return {"radius": F.norm(p), "phase": atan2(-p[2], p[1]) + (PI if signum < 0 else 0.0),
		"rate": rate, "error_m": 0.0}


# A point on an ellipse differs from its mean-anomaly circle by at
# most a[e + |E-M| + (1-sqrt(1-e²))], with |E-M| <= e. Include the
# rotation from the orbital plane to the equator by bounding the change
# of the two unit basis vectors. This is only an exclusion envelope.
static func _flight(arc: Dictionary, side: float, t: float) -> Dictionary:
	var c = arc.coast
	if c.period_s == null or c.inclination_deg == null or c.normal[0] == 0.0:
		return {}
	var signum := -signf(c.normal[0])
	var rate: float = signum * TAU / c.period_s
	if c.kind == "Circular" and absf(c.normal[1]) + absf(c.normal[2]) <= ROUND_OFF:
		var point: Dictionary = c.at(clampf(t - arc.start_s, 0.0, arc.duration_s))
		return _term(point.position_m, rate, side)
	var origin: Dictionary = c.initial if c.kind == "Circular" else c.events.get("PE", {})
	if not origin:
		return {}
	var axis := F.scale(origin.position_m, 1.0 / F.norm(origin.position_m))
	var angle := atan2(-axis[2], axis[1])
	var plane := [0.0, cos(angle), -sin(angle)]
	var lateral := F.cross([-signum, 0.0, 0.0], plane)
	var dx := F.add(plane, axis, -1.0)
	var dy := F.add(lateral, F.cross(c.normal, axis), -1.0)
	var tilt := sqrt(F.dot(dx, dx) + F.dot(dy, dy))
	var e: float = c.eccentricity
	var radius: float = c.radius_m + (c.apo_m + c.peri_m) * 0.5
	var phase: float = angle + rate * fmod(t - arc.start_s - origin.time_s, c.period_s)
	return {"radius": radius, "phase": phase + (PI if side < 0 else 0.0), "rate": rate,
		"error_m": radius * (tilt + 2.0 * e + e * e / (1.0 + sqrt(maxf(0.0, 1.0 - e * e))))}


static func _terms(a: Dictionary, b: Dictionary, epoch: float, lag: float, first: float) -> Array:
	var result := []
	var origins := {}
	for item in [[a, -1.0, first], [b, 1.0, first - lag]]:
		var leg: Dictionary = item[0]
		var side: float = item[1]
		var id: String = leg.primary
		if not System.BODIES.has(id):
			return []
		if leg.has("coast"):
			var term := _flight(leg, side, item[2])
			if not term:
				return []
			result.append(term)
		while System.BODIES[id].parent:
			origins[id] = side + origins.get(id, 0.0)
			id = System.BODIES[id].parent
	for id in origins:
		if origins[id]:
			result.append(_term(System.local(id, epoch + first).position_m, System.rate(id), origins[id]))
	return result


func _turns(fast: float, alpha: float, slow: float, beta: float, first: float, last: float) -> float:
	var rate := absf(fast)
	if not rate:
		return 0.0
	_period = TAU / rate
	var center := fposmod(-alpha * signf(fast), TAU) / rate
	if center < _period * 0.5:
		center += _period
	_center = first + center
	var start := _center - _period * 0.5
	var count := floorf((last - start) / _period)
	if count < 2.0:
		return 0.0
	_step = slow / rate
	_offset = (beta + center * slow) / TAU
	var finish := start + count * _period
	_before = [first, start] if start > first else []
	_after = [finish, last] if finish < last else []
	return count


func _complete(index: float) -> bool:
	_pending = [[index, 1.0]]
	_tolerance = 0.5
	_half = _period * 0.5
	return true


# For two inclined circles use arguments u,v from the common node and
# mutual inclination I. Twice the dot product of their unit directions
# equals (1-cos I) cos(u+v) + (1+cos I) cos(u-v). Both coefficients
# are nonnegative, so the same connected-sublevel proof applies to the
# fast phase u+v and the slow phase u-v, including retrograde motion.
func _inclined(a: Dictionary, b: Dictionary, epoch: float, lag: float, first: float, last: float) -> bool:
	var node := F.cross(a.normal, b.normal)
	if F.norm(node) <= ROUND_OFF:
		return false
	var p: Array = a.coast.at(clampf(first - a.start_s, 0.0, a.duration_s)).position_m
	var q: Array = b.coast.at(clampf(first - lag - b.start_s, 0.0, b.duration_s)).position_m \
		if b.has("coast") else System.state(b.satellite, epoch + first, a.primary).position_m
	var u := atan2(F.dot(p, F.cross(a.normal, node)), F.dot(p, node))
	var v := atan2(F.dot(q, F.cross(b.normal, node)), F.dot(q, node))
	var count := _turns(a.rate + b.rate, u + v, a.rate - b.rate, u - v, first, last)
	return count > 0.0 and _complete(nearest(_step, _offset, count))


# In the frame of the largest term, write the vector as
# R - A exp(iα) - B exp(iβ), with R >= A+B. In one full fast turn
# -π <= α <= π, every range sublevel is connected and symmetric. Indeed
# |R-A exp(iα)|-B increases with |α| and the admissible β form one arc
# about arg(R-A exp(iα)). Its image in β - (β'/α') α modulo 2π is
# therefore an arc about zero or the whole circle. The complete turn
# whose central phase is closest to zero attains the global minimum.
# Search that turn and both unpaired end pieces, preserving the horizon.
func prepare(a: Dictionary, b: Dictionary, epoch: float, lag: float, first: float, last: float) -> bool:
	if a.primary == b.primary:
		return a.get("rate", 0.0) and b.get("rate", 0.0) and _inclined(a, b, epoch, lag, first, last)
	var terms := _terms(a, b, epoch, lag, first)
	if terms.size() != 3:
		return false
	var envelope := 0.0
	var rounding := 0.0
	for term in terms:
		envelope += term.error_m
		rounding += ROUND_OFF * term.radius * (1.0 + absf(term.rate) * (absf(epoch) + last))
	terms.sort_custom(func(x, y): return x.radius > y.radius)
	var base: Dictionary = terms.pop_front()
	if base.radius < terms[0].radius + terms[1].radius:
		return false
	for vector in terms:
		vector.rate -= base.rate
		vector.phase -= base.phase + PI
	terms.sort_custom(func(x, y): return absf(x.rate) > absf(y.rate))
	var fast: Dictionary = terms[0]
	var slow: Dictionary = terms[1]
	var count := _turns(fast.rate, fast.phase, slow.rate, slow.phase, first, last)
	if not count:
		return false
	var index := nearest(_step, _offset, count)
	if envelope == 0.0:
		return _complete(index)
	# At the selected alignment α = 0, the circle range gives an
	# attainable upper bound plus the envelope. Add the envelope again
	# for a conservative comparison against the other circles.
	var r: float = base.radius
	var floor_m: float = r - fast.radius - slow.radius
	var angle := PI * _signed_turn(_offset + _step * index)
	var upper := sqrt(floor_m ** 2 + 4.0 * (r - fast.radius) * slow.radius * sin(angle) ** 2)
	var excess := upper - floor_m + 2.0 * (envelope + rounding)
	var alpha := _angle_limit(r, fast.radius, excess)
	var beta := _angle_limit(r, slow.radius, excess)
	_tolerance = (beta + absf(_step) * alpha) / TAU + ROUND_OFF * count
	if _tolerance >= 0.5:
		return false
	_half = alpha / absf(fast.rate)
	_pending = [[0.0, count]]
	return true


# |R - A exp(iα)| - B bounds the range from below. Invert that
# inequality for the permitted departure from alignment.
static func _angle_limit(radius: float, arm: float, excess: float) -> float:
	var squared := excess * (excess + 2.0 * (radius - arm)) / (4.0 * radius * arm)
	return 2.0 * asin(sqrt(clampf(squared, 0.0, 1.0)))


# Search integer blocks in chronological order. Retain the two partial
# turns and every complete turn that could beat the bounded candidate.
func next() -> Array:
	if _before:
		var head := _before
		_before = []
		return head
	while _pending:
		var block: Array = _pending.pop_back()
		var offset: float = _offset + block[0] * _step
		var candidate := nearest(_step, offset, block[1])
		if absf(_signed_turn(offset + candidate * _step)) > _tolerance:
			continue
		if block[1] == 1.0:
			var center: float = _center + block[0] * _period
			return [center - _half, center + _half]
		var left := floorf(block[1] * 0.5)
		_pending.append([block[0] + left, block[1] - left])
		_pending.append([block[0], left])
	var tail := _after
	_after = []
	return tail
