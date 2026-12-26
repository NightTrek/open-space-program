extends RefCounted
## First intersection of the rotating support hull and the spherical surface
## during a passive coast. The tangent plane at the centre of mass matches
## the contact solver. Neither the live body nor a live clock is advanced.
const Craft = preload("res://core/rigid/craft.gd")
const Coast = preload("res://core/projection/coast.gd")
const F = Craft.F
var _ship: Craft
var _reach := 0.0
var _spin_bound := 0.0
var _radial_bound := 0.0
var _sweep_bound := 0.0
var _analytic := false
var _q := []
var model := "fixed"
var path := Coast.new()


static func gap(ship: Craft, point: Dictionary, attitude: Array) -> float:
	var p: Array = point.position_m
	var radius := F.norm(p)
	var local := F.rotate(F.conjugate(attitude), F.scale(p, 1.0 / radius))
	return radius - ship.state.environment.radius_m + ship.clearance(F.vector(local))


func prepare(ship: Craft) -> bool:
	_ship = ship
	var s := ship.state
	if not path.read(s, ship.launch_epoch_s()):
		return false
	_q = s.attitude_q
	var extent2 := 0.0
	for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		var limit := maxf(absf(ship.clearance(axis)), absf(ship.clearance(-axis)))
		extent2 += limit * limit
	if not is_finite(extent2):
		return false
	_reach = sqrt(extent2)
	# F.free_turn is also the solver's exact free rotation during a coast.
	# Hold the current pose and flag it when no analytic top is available.
	_analytic = not F.free_turn(_q, s.angular_rps, s.inertia_kg_m2, s.wheel_nms, 0.0).is_empty()
	model = "free" if _analytic else "fixed"
	_spin_bound = 0.0
	if _analytic and s.angular_rps != F.ZERO:
		var inv := F.inverse(s.inertia_kg_m2)
		var twice_energy := F.dot(s.angular_rps, F.apply(s.inertia_kg_m2, s.angular_rps))
		# The largest eigenvalue of inverse inertia is bounded by its trace.
		_spin_bound = sqrt(twice_energy * (inv[0]+inv[1]+inv[2]))
	var h := F.norm(F.cross(s.position_m, s.velocity_mps))
	var r := path.radius_m
	var rate := h / (r*r)
	_sweep_bound = _reach * (rate + _spin_bound)
	# In the contact window R <= radius <= R + reach. Bound the
	# inward acceleration mu/radius² - h²/radius³ from above by
	# taking the largest attraction and the smallest outward term.
	# Omitting the latter makes low circular passes nearly tick scans.
	var outer := r + _reach
	_radial_bound = maxf(0.0, s.environment.mu / (r*r) - h*h / (outer*outer*outer))
	return true


func _pose(seconds: float) -> Array:
	if _spin_bound == 0:
		return _q
	var s := _ship.state
	return F.free_turn(_q, s.angular_rps, s.inertia_kg_m2, s.wheel_nms, seconds)[0]


func _windows() -> Array:
	var r := path.radius_m + _reach
	var now: Dictionary = path.initial
	if path.kind == "Linear":
		var speed: float = now.speed_mps
		if speed == 0.0:
			return [[0.0, TAU / F.norm(_ship.state.angular_rps)]] if now.altitude_m <= _reach and _spin_bound > 0 else []
		var t := -F.dot(now.position_m, now.velocity_mps) / (speed * speed)
		var closest := F.norm(F.add(now.position_m, now.velocity_mps, t))
		if closest > r:
			return []
		var dt := sqrt((r - closest) * (r + closest)) / speed
		return [[maxf(0.0, t - dt), path.horizon(t + dt)]] if t + dt > 0.0 else []
	if path.peri_m == null or path.peri_m > _reach:
		return []
	var start := path.crossing_time(r, false)
	var end := path.crossing_time(r, true)
	var horizon := path.span_s
	if now.altitude_m > _reach:
		return [[start, minf(end, horizon)]] if start <= horizon else []
	# A flight starting low and climbing can enter the envelope again
	# during the same orbit. Do not iterate every tick in between.
	if end < start and end < horizon:
		var windows := [[0.0, end]]
		if start < horizon:
			windows.append([start, horizon])
		return windows
	return [[0.0, minf(horizon, end)]]


func _root(left: float, above: float, upper: Dictionary, below: float) -> Dictionary:
	# Weighted false position keeps the first known crossing in its
	# bracket. When curvature pins one endpoint, halve its interpolation
	# weight. If rounding leaves the interval unchanged, bisect instead.
	var right: float = upper.time_s
	var side := 0
	while left < right and below < 0.0:
		var t := left + (right-left)*above/(above-below)
		if t <= left or t >= right:
			t = left + (right-left)*0.5
			if t <= left or t >= right:
				break
		var point := path.at(t)
		var d := gap(_ship, point, _pose(t))
		if d <= 0.0:
			upper = point
			right = t
			below = d
			if side < 0:
				above *= 0.5
			side = -1
		else:
			left = t
			above = d
			if side > 0:
				below *= 0.5
			side = 1
	return upper


func _first(start: float, end: float) -> Dictionary:
	var t := start
	var previous := start
	var above := 0.0
	var step: float = 1.0 / _ship.state.hz
	while t <= end:
		var p := path.at(t)
		if not p:
			break
		var distance := gap(_ship, p, _pose(t))
		if distance <= 0.0:
			return _root(previous, above, p, distance)
		above = distance
		if t == end:
			break
		# The gap closes no faster than the radial approach plus the
		# angular sweeps of the craft and the local vertical. Bound the
		# radial acceleration to bracket the next possible contact.
		var radial := F.dot(p.velocity_mps, p.position_m) / F.norm(p.position_m)
		var approach := _sweep_bound + maxf(-radial, 0.0)
		var divisor := approach + sqrt(approach*approach + 2.0*_radial_bound*distance)
		if divisor == 0.0:
			break
		previous = t
		t = minf(t + maxf(step, 2.0*distance/divisor), end)
		if t == previous:
			break
	return {}


func first() -> Dictionary:
	for interval in _windows():
		var hit := _first(interval[0], interval[1])
		if hit:
			return hit
	return {}
