extends RefCounted
## Search the requested grid for sampled sign changes and turning points.
## The evaluator may return a contact, an endpoint or an unresolved trace.
## Only an observed pass supplies a signed residual. An empty record stops
## the entire calculation, including refinement of the remaining cells.

var unresolved_intervals := 0
var _speed_tolerance: float
var _probe: Callable


func search(request: Dictionary, probe: Callable) -> bool:
	_speed_tolerance = request.speed_tolerance_mps
	_probe = probe
	var lo: float = request.lower_mps
	var hi: float = request.upper_mps
	var n := int(request.intervals)
	var grid := []
	var first: Dictionary = probe.call(lo)
	if not first:
		return false
	grid.append(first)
	if lo == hi:
		return true
	for i in n:
		var x := hi if i == n - 1 else lo + (hi - lo) * ((i + 1) / float(n))
		if x <= grid.back().offset_mps:
			unresolved_intervals += 1
			break
		var point: Dictionary = probe.call(x)
		if not point:
			return false
		grid.append(point)
	if grid.back().offset_mps < hi:
		var last: Dictionary = probe.call(hi)
		if not last:
			return false
		grid.append(last)
	for i in grid.size() - 1:
		if not _cell(grid[i], grid[i + 1]):
			return false
	for i in range(1, grid.size() - 1):
		if not _turn(grid[i - 1], grid[i], grid[i + 1]):
			return false
	return true


# Bisect a gap from the side with a measured flyby. For a collision
# adjacent to an already low pass there is no evidence of a rise toward
# the requested altitude. Leave the gap explicitly unresolved.
static func _worth_probing(a: Dictionary, b: Dictionary) -> bool:
	if a.matched or b.matched:
		return false
	if a.status == "pass" and b.status == "pass":
		return signf(a.residual_m) != signf(b.residual_m)
	var pass_by := a if a.status == "pass" else b
	var gap := b if a.status == "pass" else a
	return pass_by.status == "pass" and (gap.status == "endpoint" or (gap.status == "contact" and
		(gap.body_key != pass_by.body_key or pass_by.residual_m > 0.0)))


# Secant interpolation is only a trial. If the last interpolation
# removed less than half the interval, force the next split at midpoint.
# This ensures progress even at jumps between different encounter times.
func _cell(a: Dictionary, b: Dictionary) -> bool:
	var pending := [[a, b, false]]
	while pending:
		var pair: Array = pending.pop_back()
		var left: Dictionary = pair[0]
		var right: Dictionary = pair[1]
		if not _worth_probing(left, right):
			if left.status != "pass" or right.status != "pass":
				unresolved_intervals += 1
			continue
		var width: float = right.offset_mps - left.offset_mps
		var x: float = left.offset_mps + 0.5 * width
		if not pair[2] and left.status == "pass" and right.status == "pass":
			var weight: float = left.residual_m / (left.residual_m - right.residual_m)
			var cut: float = left.offset_mps + width * weight
			if cut > left.offset_mps and cut < right.offset_mps:
				x = cut
		if width <= _speed_tolerance or x <= left.offset_mps or x >= right.offset_mps:
			unresolved_intervals += 1
			continue
		var trial: Dictionary = _probe.call(x)
		if not trial:
			return false
		if trial.matched:
			continue
		# A discontinuity can split a sign bracket into two separate
		# transitions. Never interpolate between the passes across it.
		pending.append([trial, right, right.offset_mps - x > 0.5 * width])
		pending.append([left, trial, x - left.offset_mps > 0.5 * width])
	return true


# Three valid samples on the same side of the goal can hide a grazing
# solution or two crossings. Probe the vertex of a local quadratic and
# keep a bracket around the observed extremum. No fitted value is a pass.
func _turn(left: Dictionary, best: Dictionary, right: Dictionary) -> bool:
	for item in [left, best, right]:
		if item.status != "pass" or item.matched or signf(item.residual_m) != signf(left.residual_m):
			return true
	var sense := signf(best.residual_m)
	if absf(best.residual_m) > minf(absf(left.residual_m), absf(right.residual_m)) \
			or (best.residual_m == left.residual_m and best.residual_m == right.residual_m):
		return true
	var split := false
	while right.offset_mps - left.offset_mps > _speed_tolerance:
		var l: float = left.offset_mps - best.offset_mps
		var r: float = right.offset_mps - best.offset_mps
		var yl: float = left.residual_m - best.residual_m
		var yr: float = right.residual_m - best.residual_m
		var denominator := l * yr - r * yl
		var x: float = best.offset_mps
		if not split and denominator:
			x += 0.5 * (l * l * yr - r * r * yl) / denominator
		if not is_finite(x) or x == best.offset_mps or x <= left.offset_mps or x >= right.offset_mps:
			x = best.offset_mps + 0.5 * (l if -l > r else r)
		if x == best.offset_mps or x <= left.offset_mps or x >= right.offset_mps:
			unresolved_intervals += 1
			break
		var trial: Dictionary = _probe.call(x)
		if not trial:
			return false
		if trial.matched:
			return true
		if trial.status != "pass" or signf(trial.residual_m) != sense:
			return _cell(left, trial) and _cell(trial, right)
		if absf(trial.residual_m) < absf(best.residual_m):
			if x < best.offset_mps:
				right = best
			else:
				left = best
			best = trial
		elif x < best.offset_mps:
			left = trial
		else:
			right = trial
		split = right.offset_mps - left.offset_mps > 0.5 * (r - l)
	return true
