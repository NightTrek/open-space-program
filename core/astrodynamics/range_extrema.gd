extends RefCounted
## Chronological extrema of the distance between two piecewise smooth
## motions. Each smooth pair supplies its own relative acceleration bound.
const Arc = preload("res://core/astrodynamics/relative_arc.gd")
const Hermite = Arc.Relative.Hermite
const Powered = Arc.Relative.Powered

var reason := ""
var cancelled := false
var _first: float
var _last: float
var _time_tolerance: float
var _distance_tolerance: float
var _cancel: Callable
var _arc: Arc
var _witness_low := {}
var _witness_high := {}
var _start := {}
var _end := {}
var _prior := {}
var _neutral := {}
var _turns := []
var _stationary := []
var _windows := []
var _roundoff := 0.0
var _resolution := 0.0


func _init(first: float, last: float, time_tolerance_s: float, distance_tolerance_m: float, cancel: Callable) -> void:
	_first = first
	_last = last
	_time_tolerance = time_tolerance_s
	_distance_tolerance = distance_tolerance_m
	_cancel = cancel


static func failure(message: String, stopped := false) -> Dictionary:
	return {"ok": false, "cancelled": stopped, "reason": message, "closest": {}, "farthest": {},
		"extrema": [], "stationary": [], "unresolved": []}


func _at(t: float) -> Dictionary:
	if reason:
		return {}
	if _cancel.is_valid() and _cancel.call():
		cancelled = true
		reason = "Relative search cancelled."
		return {}
	var reading := _arc.sample(t)
	if not reading:
		reason = "Missing or invalid state within the relative interval."
	else:
		_roundoff = maxf(_roundoff, reading.uncertainty_m)
		if not _witness_low or reading.distance_m < _witness_low.distance_m:
			_witness_low = reading
		if not _witness_high or reading.distance_m > _witness_high.distance_m:
			_witness_high = reading
	return reading


# Opposite signs of r·v bracket a turn. A vanishing separation needs
# no special case. Avoid dividing the slope by distance at contact.
func _root(a: Dictionary, b: Dictionary) -> Dictionary:
	while not reason:
		var t: float = a.time_s + (b.time_s - a.time_s) * 0.5
		if t == a.time_s or t == b.time_s:
			return a if absf(a.slope) <= absf(b.slope) else b
		var point := _at(t)
		if not point or point.slope == 0.0:
			return point
		if signf(a.slope) == signf(point.slope):
			a = point
		else:
			b = point
	return {}


# Record only sign reversals. A horizontal inflection, stationary interval
# or an endpoint on its own does not establish an isolated approach.
func _visit(point: Dictionary, stationary := false) -> void:
	if not point:
		return
	if point.time_s == _first:
		_start = point
	_end = point
	if stationary or absf(point.slope) <= point.slope_error:
		if not _neutral or (not _neutral.has("stationary_until_s") and absf(point.slope) < absf(_neutral.slope)):
			_neutral = point
		return
	if _prior and signf(_prior.slope) != signf(point.slope):
		var kind := "minimum" if _prior.slope < 0.0 else "maximum"
		if _neutral.has("stationary_until_s"):
			_neutral.kind = kind
		else:
			var turn := _neutral
			if not turn:
				turn = point if _prior.time_s == point.time_s else _root(_prior, point)
			elif turn.time_s == point.time_s:
				turn = point
			if turn and _first < turn.time_s and turn.time_s < _last:
				var event := turn.duplicate()
				event.interior = true
				event.kind = kind
				_turns.append(event)
	_prior = point
	_neutral = {}


# Retain a whole physically constant interval, including when its
# incoming and outgoing slopes make it the global minimum.
func _level(left: Dictionary, right: Dictionary) -> void:
	if _stationary and _stationary.back().stationary_until_s == left.time_s:
		_neutral = _stationary.back()
	else:
		_neutral = left.duplicate()
		_neutral.kind = "stationary"
		_stationary.append(_neutral)
	_neutral.stationary_until_s = right.time_s
	if _neutral.time_s == _first:
		_start = _neutral
	_end = right


# The difference of two Hermite pieces in a common frame is a cubic.
# Sample between consecutive stationary points to distinguish peaks,
# troughs and repeated roots that leave the direction unchanged.
func _cubic(left: Dictionary, right: Dictionary) -> void:
	var dt: float = right.time_s - left.time_s
	var previous: float = left.time_s
	var roots := Hermite.stationary(left.relative, right.relative, dt)
	roots.append(1.0)
	for u in roots:
		var t: float = right.time_s if u == 1.0 else left.time_s + u * dt
		var mid := previous + (t - previous) * 0.5
		if previous < mid and mid < t and (roots.size() > 1 or not left.closure_mps or not right.closure_mps):
			_visit(_at(mid))
		if u < 1.0 and previous < t and t < right.time_s:
			_visit(_at(t), true)
		if reason:
			return
		previous = t
	_visit(right)


func _window(a: Dictionary, b: Dictionary, low: float, high: float) -> void:
	if _windows and _windows.back().last_s == a.time_s:
		var previous: Dictionary = _windows.back()
		previous.last_s = b.time_s
		previous.minimum_m = minf(previous.minimum_m, low)
		previous.maximum_m = maxf(previous.maximum_m, high)
	else:
		_windows.append({"first_s": a.time_s, "last_s": b.time_s, "minimum_m": low, "maximum_m": high})
	var window: Dictionary = _windows.back()
	window.variation_m = window.maximum_m - window.minimum_m
	_resolution = maxf(_resolution, window.variation_m)


# Bound the sign of g'' over the entire interval, including negative
# curvature at a distant maximum. g''' = 3 v·a + r·j. In any projection a
# Hermite cubic matches both endpoints and their slopes, so the third
# derivative of its error vanishes somewhere by Rolle's theorem. Bound
# the remaining jerk by the fourth derivative times the interval width.
func _strict_bend(left: Dictionary, right: Dictionary, dt: float, distance: float,
		speed: float, acceleration: float) -> bool:
	if not is_finite(_arc.fourth_mps4) or dt <= 0.0:
		return false
	var change: float = absf(right.slope - left.slope) - left.slope_error - right.slope_error
	var other := 1.5 * dt * dt * speed * acceleration
	if change <= other:
		return false
	# k is the coefficient of u³ in the Hermite curve for u in [0,1].
	# Compute one half of dt² times the jerk bound without dividing by
	# dt³. Include the propagated endpoint errors in both p and v.
	var square := 0.0
	for i in 3:
		var k: float = dt * (left.velocity_mps[i] + right.velocity_mps[i]) \
			- 2.0 * (right.position_m[i] - left.position_m[i])
		square += k * k
	var noise: float = dt * (left.uncertainty_mps + right.uncertainty_mps) \
		+ 2.0 * (left.uncertainty_m + right.uncertainty_m)
	var scaled := 3.0 * (sqrt(square) + noise) / dt + 0.5 * _arc.fourth_mps4 * dt * dt * dt
	# A Lipschitz function differs from its interval mean by at most
	# half its Lipschitz constant times dt, including either endpoint.
	return change > other + distance * scaled


# For g = |r|²/2, g' = r·v and g'' = |v|² + r·a. A strict lower
# bound g'' > 0 admits at most one minimum. An upper bound on |g''|
# proves some intervals monotone and bounds the interpolation remainder.
func _bounded(left: Dictionary, end: Dictionary) -> void:
	var pending := [end]
	var block := {"acceleration_mps2": _arc.acceleration_mps2, "fourth_mps4": _arc.fourth_mps4}
	while pending and not reason:
		var right: Dictionary = pending.back()
		var dt: float = right.time_s - left.time_s
		var a := _arc.acceleration_mps2
		if is_finite(_arc.fourth_mps4) and dt * dt > 0.0:
			a = Powered.acceleration(block, left, right)
		var bend := a * dt * dt * 0.125
		var near := minf(left.distance_m, right.distance_m)
		var far := maxf(left.distance_m, right.distance_m)
		var outer := far + maxf(left.uncertainty_m, right.uncertainty_m)
		var speed_error := maxf(left.uncertainty_mps, right.uncertainty_mps)
		var low := maxf(0.0, maxf(left.speed_mps, right.speed_mps) - speed_error - a * dt)
		var high := minf(left.speed_mps, right.speed_mps) + speed_error + a * dt
		var curvature := high * high + (outer + bend) * a
		if _arc.rotating:
			curvature = minf(curvature, _arc.rotating.curvature(outer, dt))
		var slope := maxf(absf(left.slope) - left.slope_error, absf(right.slope) - right.slope_error)
		if slope > curvature * dt or low * low > (outer + bend) * a \
				or _strict_bend(left, right, dt, outer + bend, high, a):
			_visit(right)
			left = pending.pop_back()
			continue
		var mid: float = left.time_s + dt * 0.5
		var deviation := 0.25 * curvature * dt * dt
		# Rationalize sqrt(x + h) - sqrt(x - h) at large separation.
		var lower := sqrt(maxf(0.0, near * near - deviation))
		var upper := sqrt(far * far + deviation)
		var width := (far - near) + deviation / (upper + far) if upper else 0.0
		if near:
			width += minf(near, deviation / (near + lower))
		var flat: bool = not left.closure_mps and not right.closure_mps
		var floor_m := maxf(_distance_tolerance, left.uncertainty_m + right.uncertainty_m)
		if mid <= left.time_s or mid >= right.time_s or ((dt <= _time_tolerance or flat) and width <= floor_m):
			if not is_finite(width):
				reason = "Range curvature exceeds the precision of this clock interval."
				return
			_window(left, right, lower, upper)
			if mid > left.time_s and mid < right.time_s:
				_visit(_at(mid))
			_visit(right)
			left = pending.pop_back()
		else:
			pending.append(_at(mid))


# Shared-ellipse geometry resolves times even when the uncertainty
# band on r·v covers a complete turn near an apsis.
func _repeat(left: Dictionary, right: Dictionary, cycle: Dictionary) -> void:
	var period: float = cycle.period_s
	var base: float = cycle.centre_s + floorf((left.time_s - cycle.centre_s) / period) * period
	var lap := 0
	var start := base
	while start < right.time_s and not reason:
		var kind: String = cycle.initial
		for delta in cycle.turns:
			var t: float = start + delta
			if left.time_s < t and t < right.time_s:
				var turn := _at(t)
				if not turn:
					return
				turn.kind = kind
				turn.interior = true
				turn.analytic = true
				_turns.append(turn)
			kind = "maximum" if kind == "minimum" else "minimum"
		lap += 1
		var next := base + lap * period
		if next <= start:
			reason = "The chosen clock cannot distinguish two successive revolutions."
			return
		start = next
	_prior = {}
	_neutral = {}
	_visit(right)


func include(arc: Arc, first: float, last: float) -> void:
	_arc = arc
	var left := _at(first)
	if not left:
		return
	_visit(left)
	if last == first:
		return
	if not is_finite(arc.acceleration_mps2):
		reason = "An unmatched frame has no certified motion bounds."
		return
	var right := _at(last)
	if not right:
		return
	var cycle := arc.cycle(first, last)
	if arc.constant or cycle.get("constant", false) or (arc.polynomial and left.position_m == right.position_m \
			and not left.speed_mps and not right.speed_mps):
		_level(left, right)
	elif cycle:
		_repeat(left, right, cycle)
	elif arc.polynomial:
		_cubic(left, right)
	else:
		_bounded(left, right)


func result() -> Dictionary:
	if reason or not _start or not _end:
		return failure(reason if reason else "No shared observation interval.", cancelled)
	var near := _start
	var far := _start
	var candidates := _turns + _stationary
	candidates.sort_custom(func(a, b): return a.time_s < b.time_s)
	candidates.append(_end)
	for point in candidates:
		# A proven apsis can be closer than an endpoint by less than
		# one measured bit. Prefer its timing when they are indistinct.
		var proven: bool = point.get("analytic", false)
		var lower: float = point.distance_m - near.distance_m
		var upper: float = point.distance_m - far.distance_m
		var low_error: float = point.uncertainty_m + near.uncertainty_m
		var high_error: float = point.uncertainty_m + far.uncertainty_m
		if lower < -low_error or (proven and point.kind == "minimum" and not near.interior and lower <= low_error):
			near = point
		if upper > high_error or (proven and point.kind == "maximum" and not far.interior and upper >= -high_error):
			far = point
	# If derivative uncertainty obscured a change in direction, still
	# return a better measured range without inventing an isolated turn.
	if _witness_low.distance_m < near.distance_m - _witness_low.uncertainty_m - near.uncertainty_m:
		near = _witness_low
	if _witness_high.distance_m > far.distance_m + _witness_high.uncertainty_m + far.uncertainty_m:
		far = _witness_high
	return {"ok": true, "cancelled": false, "reason": "", "first_s": _first, "last_s": _last,
		"closest": near, "farthest": far, "extrema": _turns, "stationary": _stationary, "unresolved": _windows,
		"uncertainty_m": _roundoff, "resolution_m": _resolution}
