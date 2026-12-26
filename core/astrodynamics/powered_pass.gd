extends RefCounted
## Merge the physical knot sequences of an active firing and its target
## in range time. No plot coordinates or rendering intervals enter here.
const System = preload("res://core/astrodynamics/system.gd")
const Hermite = preload("res://core/astrodynamics/hermite.gd")
const F = System.F


# Frame translation cancels common ancestors. Each remaining circular
# ephemeris has acceleration n² r and fourth derivative n⁴ r.
static func _translation(a: String, b: String) -> Dictionary:
	var bound := {"distance": 0.0, "acceleration": 0.0, "fourth": 0.0}
	if a == b:
		return bound
	if not System.BODIES.has(a) or not System.BODIES.has(b):
		return {}
	var terms := {}
	for start in [a, b]:
		var id: String = start
		while System.BODIES[id].parent:
			if terms.has(id):
				terms.erase(id)
			else:
				terms[id] = true
			id = System.BODIES[id].parent
	for id in terms:
		var rate := System.rate(id)
		bound.distance += System.BODIES[id].orbit_m
		bound.acceleration += rate ** 2 * System.BODIES[id].orbit_m
		bound.fourth += rate ** 4 * System.BODIES[id].orbit_m
	return bound


# A receding escape cannot improve a measured range once its radius
# exceeds that range plus the entire remaining target envelope.
static func _departure(a: Dictionary, b: Dictionary, offset: float, reach: float) -> float:
	if not a.has("coast") or a.get("polynomial", false) or a.coast.period_s != null:
		return INF
	if b.has("coast"):
		if b.coast.apo_m == null:
			return INF
		reach += b.coast.apo_m + b.coast.radius_m
	if a.radius > reach:
		return -INF
	return offset + a.start_s + a.coast.crossing_time(reach, true)


# A cubic's fourth derivative vanishes. For a conic, differentiate
# -μr/r³ twice and bound all terms at the smallest possible radius.
static func _fourth(arc: Dictionary) -> float:
	if not arc.has("coast") or arc.get("polynomial", false):
		return 0.0
	return conic_fourth(arc.coast.initial, arc.radius, arc.mu)


## Bound the fourth derivative of a two-body position on radii >= r.
static func conic_fourth(origin: Dictionary, r: float, mu: float) -> float:
	var r0 := F.norm(origin.position_m)
	var speed2 := F.dot(origin.velocity_mps, origin.velocity_mps) + maxf(0.0, 2.0 * mu * (1.0 / r - 1.0 / r0))
	return 2.0 * mu * mu / r ** 5 + 24.0 * mu * speed2 / r ** 4


static func _schedule(arc: Dictionary, offset: float, first: float, last: float) -> Array:
	if not arc.has("coast") or arc.coast.kind == "Linear":
		return [{"end_s": last, "acceleration_mps2": 0.0}]
	if not arc.get("polynomial", false):
		return [{"end_s": last, "acceleration_mps2": arc.mu / arc.radius ** 2}]
	var result := []
	var pieces: Array = arc.coast.intervals()
	for i in pieces.size():
		var until := last if i == pieces.size() - 1 else minf(last, offset + arc.start_s + pieces[i].end_s)
		if until > first:
			result.append({"end_s": until, "acceleration_mps2": pieces[i].acceleration_mps2})
		if until == last:
			break
	return result


static func intervals(a: Dictionary, b: Dictionary, lag: float, first: float, last: float, best_m: float) -> Array:
	var shift := _translation(a.primary, b.primary)
	if not shift:
		return []
	last = minf(last, _departure(a, b, 0.0, best_m + shift.distance))
	last = minf(last, _departure(b, a, lag, best_m + shift.distance))
	if last <= first:
		return []
	var exact: bool = a.primary == b.primary and a.get("polynomial", false) \
		and (b.get("polynomial", false) or not b.has("coast"))
	var fourth: float = _fourth(a) + _fourth(b) + shift.fourth
	var own := _schedule(a, 0.0, first, last)
	var peer := _schedule(b, lag, first, last)
	var result := []
	var i := 0
	var j := 0
	while i < own.size() and j < peer.size():
		var until := minf(own[i].end_s, peer[j].end_s)
		result.append({"end_s": until, "polynomial": exact, "fourth_mps4": fourth,
			"acceleration_mps2": own[i].acceleration_mps2 + peer[j].acceleration_mps2 + shift.acceleration})
		i += int(own[i].end_s == until)
		j += int(peer[j].end_s == until)
	return result


# For nearly stationary relative motion the two inertial accelerations
# almost cancel. Let E be the error from a cubic through the relative
# endpoints. For any direction E and E' vanish at both ends, so E'' has
# two zeros by Rolle's theorem and |E''| <= max|E''''| dt²/2.
static func acceleration(block: Dictionary, left: Dictionary, right: Dictionary) -> float:
	var dt: float = right.time_s - left.time_s
	var limit: float = block.acceleration_mps2
	if minf(left.speed_mps, right.speed_mps) > limit * dt:
		return limit
	var model := Hermite.segment(left.relative, right.relative, dt)
	var rounding: float = 6.0 * (left.uncertainty_m + right.uncertainty_m) / dt ** 2 \
		+ 6.0 * maxf(left.relative.uncertainty_mps, right.relative.uncertainty_mps) / dt
	return minf(limit, model.max_acceleration + 0.5 * block.fourth_mps4 * dt ** 2 + rounding)
