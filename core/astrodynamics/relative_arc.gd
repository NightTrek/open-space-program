extends RefCounted
## Simultaneous target-minus-observer motion on one pair of smooth pieces.
## Origin shifts, local positions and velocities share parallel inertial axes.
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
const Relative = preload("res://core/astrodynamics/relative.gd")
const Coast = Relative.Forecast.Coast
const F = Relative.F
const ROUND_OFF := Relative.ROUND_OFF


class Piece:
	var key: Dictionary
	var first_s: float
	var last_s: float
	var is_body := false
	var split_local: Callable
	var provider: RefCounted
	var coast: Coast
	var start_s := 0.0
	var duration_s := 0.0
	var acceleration_mps2 := 0.0
	var uncertainty_m := 0.0
	var fourth_mps4 := 0.0
	var polynomial := false
	var orbit := {}

	func sample(epoch: float, dt: float) -> Dictionary:
		if is_body:
			return {"position_m": F.ZERO, "velocity_mps": F.ZERO}
		if coast:
			return coast.at(clampf(dt - start_s, 0.0, duration_s))
		if split_local.is_valid():
			var state: Variant = split_local.call(epoch, dt)
			if state is Dictionary and F.valid(state.get("position_m")) and F.valid(state.get("velocity_mps")):
				return state
		return {}


var acceleration_mps2 := 0.0
var fourth_mps4 := 0.0
var polynomial := false
var constant := false
var rotating: Relative.CoOrbital
var _frames: Frames.Context
var _epoch_s: float
var _observer: Piece
var _target: Piece
var _links := []
var _uncertainty_m := 0.0


func _init(frames: Frames.Context, epoch_s: float, a: Piece, b: Piece) -> void:
	_frames = frames
	_epoch_s = epoch_s
	_observer = a
	_target = b
	acceleration_mps2 = a.acceleration_mps2 + b.acceleration_mps2
	fourth_mps4 = a.fourth_mps4 + b.fourth_mps4
	_uncertainty_m = a.uncertainty_m + b.uncertainty_m
	# Cancel common ancestors by ID within this edition. Two equal
	# gravitational parameters do not imply a common centre of motion.
	var terms := {}
	for piece in [a, b]:
		var key: Dictionary = piece.key
		while key and key != frames.root():
			if terms.has(key.body_id):
				terms.erase(key.body_id)
			else:
				terms[key.body_id] = {"key": key, "sign": -1.0 if piece == a else 1.0}
			key = frames.parent(key)
	_links = terms.values()
	var fixed_radius := true
	for link in _links:
		var bounds := frames.motion_bounds(link.key)
		if not bounds:
			acceleration_mps2 = INF
			fixed_radius = false
			continue
		acceleration_mps2 += bounds.acceleration_mps2
		_uncertainty_m += bounds.uncertainty_m
		fixed_radius = fixed_radius and bounds.near_m == bounds.far_m
		if bounds.acceleration_mps2:
			fourth_mps4 += bounds.get("fourth_mps4", INF)
	polynomial = a.polynomial and b.polynomial and fourth_mps4 == 0.0
	constant = a == b or (a.is_body and b.is_body and _links.size() <= 1 and fixed_radius)
	if not _links:
		if a.orbit and b.orbit:
			var comparison := Relative.CoOrbital.new()
			if comparison.prepare(a.orbit, b.orbit):
				rotating = comparison
		elif a.is_body and b.coast and b.coast.kind == "Circular":
			constant = true
		elif b.is_body and a.coast and a.coast.kind == "Circular":
			constant = true


func sample(t: float) -> Dictionary:
	if not is_finite(_epoch_s + t):
		return {}
	var observer := _observer.sample(_epoch_s, t)
	var target := _target.sample(_epoch_s, t)
	if not observer or not target:
		return {}
	var position := Frames.VectorSum.new()
	var velocity := Frames.VectorSum.new()
	position.add(observer.position_m, -1.0)
	position.add(target.position_m, 1.0)
	velocity.add(observer.velocity_mps, -1.0)
	velocity.add(target.velocity_mps, 1.0)
	var length := F.norm(observer.position_m) + F.norm(target.position_m)
	var scale := F.norm(observer.velocity_mps) + F.norm(target.velocity_mps)
	for link in _links:
		var origin := _frames.local(link.key, _epoch_s, t)
		if not origin:
			return {}
		position.add(origin.position_m, link.sign)
		velocity.add(origin.velocity_mps, link.sign)
		length += F.norm(origin.position_m)
		scale += F.norm(origin.velocity_mps)
	var p := position.total()
	var v := velocity.total()
	var r := F.norm(p)
	var speed := F.norm(v)
	var uncertainty := _uncertainty_m + ROUND_OFF * length
	var tolerance := ROUND_OFF * scale
	var slope := F.dot(p, v)
	var noise := uncertainty * (speed + tolerance) + tolerance * r
	if not is_finite(r + speed + noise + absf(slope)):
		return {}
	var closure := -slope / r if r and absf(slope) > noise else 0.0
	return {"time_s": t, "epoch_s": _epoch_s + t, "origin_s": _epoch_s, "date_origin": _frames.date_origin,
		"primary": _observer.key.body_id, "source_key": _observer.key.duplicate(), "target_key": _target.key.duplicate(),
		"position_m": p, "velocity_mps": v, "speed_mps": speed, "distance_m": r, "closure_mps": closure,
		"uncertainty_m": uncertainty, "uncertainty_mps": tolerance, "slope": slope, "slope_error": noise,
		"interior": false, "relative": {"position_m": p, "velocity_mps": v, "uncertainty_mps": tolerance}}


# On the same oriented ellipse let 2m be the smaller mean anomaly
# separation, 2h the eccentric anomaly separation and p the mean of the
# eccentric anomalies. Then m = h - e cos(p) sin(h) and squared range
# is 4a² [sin²(h) - (h-m)²]. At p = 0 or pi, h has an extremum.
# Maxima away from those apsides satisfy h - sin(h) cos(h) = m.
func cycle(first: float, last: float) -> Dictionary:
	if not rotating or not rotating.symmetry(_observer.orbit, _target.orbit, first, last, 0.0):
		return {}
	var period: float = _observer.coast.period_s
	var e: float = _observer.coast.eccentricity
	var gap: float = _target.orbit.peri_s - _observer.orbit.peri_s
	gap -= roundf(gap / period) * period
	if not gap:
		return {"constant": true}
	var centre: float = _observer.orbit.peri_s + 0.5 * gap
	var m := PI * absf(gap) / period
	var low := acos(e)
	var half := period * 0.5
	if m <= low - e * sin(low):
		return {"period_s": period, "centre_s": centre, "turns": [0.0, half], "initial": "maximum"}
	# The left side is nondecreasing on [0, pi/2]. Existence requires
	# cos(h) <= e. Reflect the peak about the next symmetric position.
	var high := 0.5 * PI
	while true:
		var mid := 0.5 * (low + high)
		if mid == low or mid == high:
			break
		if mid - sin(mid) * cos(mid) < m:
			low = mid
		else:
			high = mid
	var p := acos(clampf(cos(high) / e, -1.0, 1.0))
	var shift := (p - e * sin(p) * cos(high)) * period / TAU
	if not (0.0 < shift and shift < half):
		return {}
	return {"period_s": period, "centre_s": centre, "turns": [0.0, shift, half, period - shift],
		"initial": "minimum"}
