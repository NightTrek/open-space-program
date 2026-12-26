extends RefCounted
## Physical diagnostics on accepted half steps, independent of the plot
## times. Keep the first closing-to-opening reversal independently of
## the smallest observed separation for every selected mass.
const Step = preload("res://core/astrodynamics/restricted_step.gd")
const Field = Step.Field
const F = Field.F

var nearest := []
var first_minima := []
var _closing_at_join := []
var contact := {}
var _field: Field
var _step: Step
var _dt: float
var _dx: float
var _observed: Dictionary


func _init(field: Field, time_tolerance_s: float, position_tolerance_m: float, observed := {}) -> void:
	_field = field
	_observed = observed
	_dt = time_tolerance_s
	_dx = position_tolerance_m


func _at(i: int, t: float) -> Dictionary:
	var data := _field.at(t)
	if not data:
		return {}
	var y := _step.at(t) if _step else Field.ZERO
	var reading := Field.relative(data, y, i)
	var body := _field.bodies[i]
	var distance := F.norm(reading.position_m)
	var speed := F.norm(reading.velocity_mps)
	var slope := F.dot(reading.position_m, reading.velocity_mps)
	if not is_finite(distance + speed + absf(slope)):
		_field.stop("precision", "Relative motion exceeds numerical range.")
		return {}
	reading.merge({"body_key": body.key, "time_s": t, "epoch_s": _field.origin_s + (_field.epoch_offset_s + t),
		"distance_m": distance, "speed_mps": speed, "slope": slope, "altitude_m": distance - body.radius_m,
		"origin_distance_m": F.norm(data.origins[i].position_m),
		"ephemeris_uncertainty_m": body.uncertainty_m if body.bounded else null,
		"closure_mps": -slope / distance if distance else 0.0, "bracket_s": 0.0, "kind": "sample"})
	return reading


func start() -> void:
	for i in _field.bodies.size():
		var point := _at(i, 0.0)
		if not point:
			return
		var body := _field.bodies[i]
		point.kind = "endpoint"
		nearest.append(point)
		first_minima.append({})
		_closing_at_join.append(false)
		if body.radius_m > 0.0 and point.altitude_m <= 0.0 and not contact:
			contact = point
			contact.kind = "collision"
		elif not point.distance_m and body.mu:
			_field.stop("unavailable", "The initial state is at a point gravity singularity.")
			return


func _keep(i: int, point: Dictionary) -> void:
	if point and point.distance_m < nearest[i].distance_m:
		nearest[i] = point


func _minimum(i: int, point: Dictionary) -> void:
	if not point:
		return
	point.kind = "minimum"
	if not first_minima[i] and point.time_s > 0.0:
		first_minima[i] = point
	if point.time_s == nearest[i].time_s:
		nearest[i] = point
	else:
		_keep(i, point)


# For a reversal use d(|p|²/2)/dt. For surface contact keep the
# first interior witness. Do not lose the local clock at a late epoch.
func _root(i: int, left: Dictionary, right: Dictionary, surface: bool) -> Dictionary:
	while true:
		var width: float = right.time_s - left.time_s
		var mid: float = left.time_s + width * 0.5
		if mid <= left.time_s or mid >= right.time_s or (width <= _dt and width * maxf(left.speed_mps, right.speed_mps) <= _dx):
			var result: Dictionary = (right if surface or absf(right.slope) <= absf(left.slope) else left).duplicate()
			result.kind = "collision" if surface else "minimum"
			result.bracket_s = width
			return result
		var point := _at(i, mid)
		if not point:
			return {}
		var before: bool = point.altitude_m > 0.0 if surface else point.slope < 0.0
		if before:
			left = point
		else:
			right = point
	return {}


static func _chord(a: Array, b: Array) -> float:
	var d := F.add(b, a, -1.0)
	var square := F.dot(d, d)
	if not square:
		return F.norm(a)
	var u := clampf(-F.dot(a, d) / square, 0.0, 1.0)
	return F.norm(F.add(a, d, u))


# A chord can hide a complete visit inside one plotted interval. Refine
# any possible surface crossing before publishing later observations.
# A grazing enclosure that still lacks an inside witness is explicit.
func _surface(i: int, left: Dictionary, end: Dictionary, acceleration: float) -> Dictionary:
	var radius: float = _field.bodies[i].radius_m
	if not radius:
		return {}
	var pending := [end]
	while pending and not _field.stopped():
		var right: Dictionary = pending.back()
		var inside: bool = right.altitude_m <= 0.0
		var width: float = right.time_s - left.time_s
		var bend := acceleration * width * width / 8.0
		if not inside and _chord(left.position_m, right.position_m) > radius + bend:
			left = pending.pop_back()
			continue
		# An inside endpoint can follow an entire earlier visit. Isolate
		# the first inbound branch before bisecting a surface crossing.
		var simple := not _needs_split(left, right, acceleration, true)
		var small := width <= _dt and bend <= _dx
		if inside and (simple or (small and width * maxf(left.speed_mps, right.speed_mps) <= _dx)):
			return _root(i, left, right, true)
		if simple and left.slope < 0.0 and right.slope > 0.0:
			var bottom := _root(i, left, right, false)
			if not bottom:
				return {}
			if bottom.altitude_m <= 0.0:
				return _root(i, left, bottom, true)
		var mid: float = left.time_s + width * 0.5
		if mid <= left.time_s or mid >= right.time_s or (small and not inside):
			var witness := left if left.distance_m <= right.distance_m else right
			var possible := witness.duplicate()
			possible.kind = "unresolved"
			possible.bracket_s = width
			return possible
		var point := _at(i, mid)
		if not point:
			return {}
		pending.append(point)
	return {}


func inspect(step: Step, acceleration: float) -> void:
	_step = step
	var until := step.last_s
	var pairs := []
	for i in _field.bodies.size():
		var left := _at(i, step.first_s)
		var right := _at(i, until)
		if not left or not right:
			return
		var hit := _surface(i, left, right, acceleration + _field.bodies[i].acceleration_mps2)
		if hit and (not contact or hit.time_s < until):
			contact = hit
			until = hit.time_s
		pairs.append([left, right])
	# If multiple bodies were approached, exclude all post-contact
	# positions for every body, irrespective of identifier ordering.
	for i in pairs.size():
		var left: Dictionary = pairs[i][0]
		var right: Dictionary = pairs[i][1]
		if right.time_s > until:
			right = _at(i, until)
		if not right:
			return
		var body := _field.bodies[i]
		var bound: float = acceleration + body.acceleration_mps2 if body.key == _observed and body.bounded else 0.0
		_turns(i, left, right, bound)
		_keep(i, right)


# A smooth coast can still contain several turns relative to a moving
# target. Bound q' = v² + r·a where q = r·v. A positive lower bound
# means at most one reversal. A zero of q would require at least the
# sum of the endpoint magnitudes in total variation. Once chord error
# is within the spatial request, interior deviations are unresolved.
func _needs_split(left: Dictionary, right: Dictionary, a: float, surface := false) -> bool:
	var h: float = right.time_s - left.time_s
	var bend := a * h * h / 8.0
	if not a or (not surface and bend <= _dx):
		return false
	var radius := maxf(left.distance_m, right.distance_m) + bend
	var slow := maxf(0.0, minf(left.speed_mps, right.speed_mps) - a * h * 0.5)
	if slow * slow > radius * a:
		return false
	var fast := maxf(left.speed_mps, right.speed_mps) + a * h * 0.5
	return absf(left.slope) + absf(right.slope) <= h * (fast * fast + radius * a)


func _turns(i: int, left: Dictionary, end: Dictionary, a: float) -> void:
	var pending := [end]
	while pending and not _field.stopped():
		var right: Dictionary = pending.back()
		if a and _needs_split(left, right, a):
			var t: float = left.time_s + 0.5 * (right.time_s - left.time_s)
			if t <= left.time_s or t >= right.time_s:
				_field.stop("precision", "The elapsed clock cannot resolve a possible interior approach.")
				return
			var point := _at(i, t)
			if not point:
				return
			pending.append(point)
			continue
		if right.slope > 0.0:
			if left.slope < 0.0:
				_minimum(i, _root(i, left, right, false))
			elif left.slope == 0.0 and _closing_at_join[i]:
				# Exact roots at a join need the slope on both sides.
				_minimum(i, left)
		_closing_at_join[i] = left.slope < 0.0 and right.slope == 0.0
		left = pending.pop_back()


# No perturbing bodies. The conic has an exact periapsis and a direct
# radius crossing, even if the request spans millions of revolutions.
func analytic(last: float) -> void:
	var orbit := _field.orbit
	var body := _field.bodies[0]
	var best := INF
	var hit := INF
	if body.mu:
		if orbit.events.has("PE"):
			best = orbit.events.PE.time_s
			if best == 0.0 and orbit.period_s != null:
				best = orbit.period_s
		if body.radius_m:
			hit = orbit.crossing_time(body.radius_m, false)
	else:
		var first: Dictionary = nearest[0]
		if first.speed_mps:
			best = -first.slope / (first.speed_mps * first.speed_mps)
			var r := F.norm(F.add(first.position_m, first.velocity_mps, best))
			if body.radius_m and r <= body.radius_m and best > 0.0:
				hit = best - sqrt((body.radius_m - r) * (body.radius_m + r)) / first.speed_mps
	if hit <= last:
		contact = _at(0, hit)
		if contact:
			contact.kind = "collision"
			_keep(0, contact)
		return
	if best > 0.0 and best < last:
		_minimum(0, _at(0, best))
	_keep(0, _at(0, last))


func finish(last: float) -> void:
	for i in nearest.size():
		var point: Dictionary = nearest[i]
		if point.kind == "sample" and point.time_s == last:
			point.kind = "endpoint"
		if contact and point.body_key == contact.body_key:
			# A later unresolved surface interval can leave an earlier
			# flyby as the closest state. Preserve its own event bracket.
			if is_same(first_minima[i], point):
				first_minima[i] = point.duplicate()
			point.kind = contact.kind
			point.bracket_s = contact.bracket_s
	first_minima = first_minima.filter(func(event): return event and event.time_s < last)
