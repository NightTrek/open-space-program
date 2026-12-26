extends RefCounted
## Opt-in point-mass transfers within one parent frame. The caller supplies
## all bodies, time samples, accuracy requirements and snapshot provenance.
## No flight state, catalogue, order queue or existing planner is modified.
const Aim = preload("res://core/astrodynamics/transfer_aim.gd")
const Encounter = preload("res://core/astrodynamics/encounter.gd")
const Coast = Encounter.Coast
const F = Coast.F

enum Status { OK, INVALID_REQUEST, PROVIDER_ERROR, UNCERTAIN, STALE, CANCELLED, NO_SOLUTION }
enum Objective { DELTA_V, EARLIEST_CAPTURE }
enum Branch { NEAREST, OPPOSITE, BOTH }
enum Rejection {
	CONTACT, ESCAPE, EARLIER_ENCOUNTER, INVALID_RELEASE, NO_ARC, NO_OFFSET, ITERATIONS,
	MISS, CAPTURE, TOLERANCE
}


class Body:
	var bounds: Dictionary
	var local: Callable
	var split_local: Callable
	var mu := NAN
	var radius_m := NAN

	func _init(envelope: Dictionary, absolute: Callable, precise := Callable()) -> void:
		bounds = envelope.duplicate(true)
		local = absolute
		split_local = precise

	func valid(frame: String) -> bool:
		if not split_local.is_valid() and not local.is_valid():
			return false
		if bounds.get("source") != frame or not bounds.get("destination") is String \
				or not bounds.destination or bounds.destination == frame:
			return false
		for field in ["near_m", "far_m", "acceleration_mps2", "uncertainty_m", "sphere_m"]:
			if not F.number(bounds.get(field)) or bounds[field] < 0.0:
				return false
		return bounds.near_m <= bounds.far_m and bounds.sphere_m > 0.0

	func uncertainty() -> float:
		return bounds.uncertainty_m + 32.0 * Aim.EPS * bounds.far_m

	func sample(epoch: float, dt: float) -> Dictionary:
		var s: Variant = split_local.call(epoch, dt) if split_local.is_valid() else local.call(epoch + dt)
		if not s is Dictionary or not F.valid(s.get("position_m")) or not F.valid(s.get("velocity_mps")):
			return {}
		var r := F.norm(s.position_m)
		return s if r >= bounds.near_m - uncertainty() and r <= bounds.far_m + uncertainty() else {}


class Request:
	var revision := ""
	var current_revision: Callable
	var cancel: Callable
	var epoch_s := NAN
	var frame := ""
	var parent_mu := NAN
	var parent_radius_m := NAN
	var parent_sphere_m := INF
	# Provide either an initial parent-centred vessel state or a callback
	# for a prepared sibling escape. The latter must include release_mps.
	var initial := {}
	var source := ""
	var release: Callable
	var target: Body
	var others: Array[Body] = []
	var periapsis_m := NAN
	var pole := Aim.NORTH.duplicate()
	var departures_s := PackedFloat64Array()
	var durations_s := PackedFloat64Array()
	var iterations := 0
	var tolerance_m := NAN
	var tolerance_s := NAN
	var max_uncertainty_m := INF
	var objective := Objective.DELTA_V
	var branch := Branch.NEAREST


class Candidate:
	var branch: Branch
	var revision: String
	var frame: String
	var destination: String
	var departure_s: float
	var duration_s: float
	var encounter_s: float
	var capture_s: float
	var release_mps: float
	var departure_mps: float
	var capture_mps: float
	var required_mps: float
	var departure_delta_mps: Array
	var capture_delta_mps: Array
	var initial: Dictionary
	var entry: Dictionary
	var low: Dictionary
	var iterations: int
	var aim_error_m: float
	var encounter_error_s: float
	var endpoint_error_m: float
	var periapsis_m: float
	var periapsis_error_m: float
	var uncertainty_m: float


class Result:
	var revision := ""
	var status := Status.NO_SOLUTION
	var reason := "No tested path meets these conditions."
	var selected: Candidate
	var candidates: Array[Candidate] = []
	var attempted := 0
	var rejected: Dictionary[Rejection, int] = {}
	var blocking_body := ""

	func matches(snapshot: String) -> bool:
		return status == Status.OK and revision == snapshot

	func reject(code: Rejection, body := "") -> void:
		rejected[code] = rejected.get(code, 0) + 1
		if body and not blocking_body:
			blocking_body = body

	func stop(code: Status, message: String) -> Result:
		status = code
		reason = message
		selected = null
		candidates.clear()
		return self


var _q: Request
var _result := Result.new()
var _bodies: Array[Body] = []
var _park: Coast
var _sibling: Body


static func solve(request: Request) -> Result:
	var run = new()
	return run._search(request)


static func _arc(state: Dictionary, mu: float, radius: float) -> Coast:
	var c := Coast.new()
	var environment := {"mu": mu, "radius_m": radius, "density_kg_m3": 0.0, "pressure_pa": 0.0}
	if not c.read({"position_m": state.get("position_m"), "velocity_mps": state.get("velocity_mps"),
			"environment": environment}):
		return null
	return c


func _validate() -> String:
	if not _q or not _q.frame or not _q.revision or not is_finite(_q.epoch_s):
		return "Supply a frame, snapshot revision and epoch."
	if not is_finite(_q.parent_mu + _q.parent_radius_m) or _q.parent_mu <= 0.0 \
			or _q.parent_radius_m <= 0.0 or not _q.parent_sphere_m > _q.parent_radius_m:
		return "Invalid parent field."
	if not _q.target or not _q.target.valid(_q.frame):
		return "Invalid destination ephemeris or bounds."
	var target := _q.target
	if not is_finite(target.mu + target.radius_m + _q.periapsis_m) or target.mu <= 0.0 \
			or target.radius_m <= 0.0 or _q.periapsis_m <= target.radius_m or _q.periapsis_m >= target.bounds.sphere_m:
		return "Choose a periapsis above the surface and inside the destination sphere."
	if not F.valid(_q.pole) or not F.norm(_q.pole) > 0.0 or not is_finite(F.norm(_q.pole)):
		return "Supply a finite, nonzero reference pole."
	if _q.iterations <= 0 or not is_finite(_q.tolerance_s + _q.tolerance_m) \
			or _q.tolerance_s <= 0.0 or _q.tolerance_m <= 0.0 or not _q.max_uncertainty_m >= 0.0:
		return "Supply positive iteration and accuracy budgets."
	if _q.departures_s.is_empty() or _q.durations_s.is_empty():
		return "Supply departure offsets and flight durations."
	var latest := 0.0
	for delay in _q.departures_s:
		latest = maxf(latest, delay)
		if delay < 0.0 or not is_finite(_q.epoch_s + delay):
			return "Invalid departure offset."
	for dt in _q.durations_s:
		if dt <= 0.0 or not is_finite(dt + _q.tolerance_s + latest) \
				or not is_finite(_q.epoch_s + latest + dt + _q.tolerance_s):
			return "Invalid flight duration."
	_bodies.append(target)
	var ids := {target.bounds.destination: true}
	for b in _q.others:
		if not b or not b.valid(_q.frame) or ids.has(b.bounds.destination):
			return "All supplied bodies must be distinct children of the same parent."
		ids[b.bounds.destination] = true
		_bodies.append(b)
		if b.bounds.destination == _q.source:
			_sibling = b
	if _q.release.is_valid():
		if not _sibling or _q.initial:
			return "Pair a prepared release with its moving source body."
	else:
		_park = _arc(_q.initial, _q.parent_mu, _q.parent_radius_m)
		if _q.source or not _park:
			return "Supply a parent-centred vessel state or a prepared release."
	return ""


func _stopped() -> bool:
	if _result.status != Status.NO_SOLUTION:
		return true
	if _q.cancel.is_valid() and _q.cancel.call():
		_result.stop(Status.CANCELLED, "Cancelled")
	elif _q.revision != _result.revision or (_q.current_revision.is_valid() \
			and _q.current_revision.call() != _result.revision):
		_result.stop(Status.STALE, "The vessel or ephemeris snapshot changed.")
	return _result.status != Status.NO_SOLUTION


func _better(a: Candidate, b: Candidate) -> bool:
	if _q.objective == Objective.EARLIEST_CAPTURE and a.capture_s != b.capture_s:
		return a.capture_s < b.capture_s
	if a.required_mps != b.required_mps:
		return a.required_mps < b.required_mps
	if a.capture_s != b.capture_s:
		return a.capture_s < b.capture_s
	if a.departure_s != b.departure_s:
		return a.departure_s < b.departure_s
	if a.duration_s != b.duration_s:
		return a.duration_s < b.duration_s
	return a.branch < b.branch


func _search(request: Request) -> Result:
	_q = request
	var error := _validate()
	if error:
		return _result.stop(Status.INVALID_REQUEST, error)
	_result.revision = _q.revision
	for body in _bodies:
		if body.uncertainty() > _q.max_uncertainty_m:
			return _result.stop(Status.UNCERTAIN, "An ephemeris exceeds the requested position uncertainty.")
	var branches := [Branch.NEAREST, Branch.OPPOSITE] if _q.branch == Branch.BOTH else [_q.branch]
	for delay in _q.departures_s:
		if _stopped():
			return _result
		var start := _start(delay)
		if not start:
			continue
		var epoch := _q.epoch_s + delay
		for dt in _q.durations_s:
			if _stopped():
				return _result
			var body := _q.target.sample(epoch, _remainder(epoch, delay) + dt)
			if not body:
				return _result.stop(Status.PROVIDER_ERROR, "No destination state at the requested ingress.")
			for branch in branches:
				if _stopped():
					return _result
				_result.attempted += 1
				_attempt(start, body, delay, dt, branch)
	if _stopped() or not _result.candidates:
		return _result
	_result.candidates.sort_custom(_better)
	_result.selected = _result.candidates.front()
	_result.status = Status.OK
	_result.reason = ""
	return _result


# TwoSum keeps the rounding remainder of the absolute release time.
# Apply it to both endpoint targeting and the independent crossing sweep.
func _remainder(epoch: float, delay: float) -> float:
	var b := epoch - _q.epoch_s
	return (_q.epoch_s - (epoch - b)) + (delay - b)


func _scan(c: Coast, body: Body, delay: float, dt: float) -> Dictionary:
	var epoch := _q.epoch_s + delay
	var low := _remainder(epoch, delay)
	var read := func(at: float, t: float):
		return {} if _stopped() else body.sample(at, low + t)
	var scan := Encounter.scan(c, _q.parent_mu, epoch, 0.0, dt, body.bounds, body.local, read)
	if _stopped():
		return {}
	if not scan.ok:
		_result.stop(Status.PROVIDER_ERROR, scan.reason)
	return scan.event


func _clear(c: Coast, delay: float, dt: float, skip: Body = null) -> bool:
	var start := F.norm(c.initial.position_m)
	if start <= _q.parent_radius_m or (c.events.has("CONTACT") and c.events.CONTACT.time_s <= dt):
		_result.reject(Rejection.CONTACT)
		return false
	if is_finite(_q.parent_sphere_m):
		# A tangency at apoapsis has no outward crossing. Allow for
		# roundoff when the parent state is rebuilt from the stored burn.
		var edge := _q.parent_sphere_m * (1.0 + 32.0 * Aim.EPS)
		var crosses: bool = c.apo_m == null or c.apo_m + c.radius_m > edge
		if start > edge or (crosses and c.crossing_time(_q.parent_sphere_m, true) <= dt):
			_result.reject(Rejection.ESCAPE)
			return false
	for body in _bodies:
		if body == skip:
			continue
		var hit := _scan(c, body, delay, dt)
		if _result.status != Status.NO_SOLUTION:
			return false
		if hit:
			_result.reject(Rejection.EARLIER_ENCOUNTER, body.bounds.destination)
			return false
	return true


func _start(delay: float) -> Dictionary:
	if _park:
		if not _clear(_park, 0.0, delay):
			return {}
		var state := _park.at(delay)
		if not state:
			_result.reject(Rejection.NO_ARC)
		return state
	var data: Variant = _q.release.call(_q.epoch_s, delay)
	if not data is Dictionary or not F.valid(data.get("position_m")) or not F.valid(data.get("velocity_mps")) \
			or not F.number(data.get("release_mps")) or data.release_mps < 0.0:
		_result.stop(Status.PROVIDER_ERROR, "Missing prepared escape state or cost.")
		return {}
	var origin := _sibling.sample(_q.epoch_s, delay)
	if not origin:
		_result.stop(Status.PROVIDER_ERROR, "No state for the departure body.")
		return {}
	var p := F.add(data.position_m, origin.position_m, -1.0)
	var v := F.add(data.velocity_mps, origin.velocity_mps, -1.0)
	if absf(F.norm(p) - _sibling.bounds.sphere_m) > _sibling.uncertainty() or F.dot(p, v) <= 0.0:
		_result.reject(Rejection.INVALID_RELEASE, _q.source)
		return {}
	return data.duplicate(true)


func _attempt(start: Dictionary, body: Dictionary, delay: float, dt: float, branch: Branch) -> void:
	var target := _q.target
	var seed := start
	if branch == Branch.OPPOSITE:
		# Lambert chooses the pole nearest this reference velocity. Reverse
		# the directed tangent even if the actual velocity is purely radial.
		var tangent: Array = Aim.G.axes(start.position_m, start.velocity_mps).forward
		seed = {"position_m": start.position_m, "velocity_mps": F.scale(tangent, -1.0)}
	var scale := maxf(F.norm(start.position_m), F.norm(body.position_m))
	var tolerance := minf(32.0 * Aim.EPS * scale, _q.tolerance_m)
	var aim := Aim.solve(seed, body, dt, _q.parent_mu, target.bounds.sphere_m,
		_q.periapsis_m, target.mu, _q.pole, _q.iterations, tolerance, _stopped)
	if aim.status != Aim.Status.CONVERGED:
		match aim.status:
			Aim.Status.NO_ARC: _result.reject(Rejection.NO_ARC)
			Aim.Status.NO_OFFSET: _result.reject(Rejection.NO_OFFSET)
			Aim.Status.ITERATIONS: _result.reject(Rejection.ITERATIONS)
		return
	var arc := _arc({"position_m": start.position_m, "velocity_mps": aim.launch},
		_q.parent_mu, _q.parent_radius_m)
	if not arc:
		_result.reject(Rejection.NO_ARC)
		return
	var hit := _scan(arc, target, delay, dt + _q.tolerance_s)
	if _result.status != Status.NO_SOLUTION:
		return
	if not _clear(arc, delay, hit.get("time_s", dt), target):
		return
	if not hit:
		_result.reject(Rejection.MISS)
		return
	if hit.time_s < dt - _q.tolerance_s:
		_result.reject(Rejection.EARLIER_ENCOUNTER, target.bounds.destination)
		return
	_capture(start, delay, dt, aim, hit, branch)


func _capture(start: Dictionary, delay: float, dt: float, aim: Aim.Shot, hit: Dictionary,
		branch: Branch) -> void:
	var target := _q.target
	var local := _arc(hit, target.mu, target.radius_m)
	if not local or not local.events.has("PE") or F.dot(hit.position_m, hit.velocity_mps) >= 0.0:
		_result.reject(Rejection.CAPTURE)
		return
	var low: Dictionary = local.events.PE
	var offer := Candidate.new()
	offer.endpoint_error_m = F.norm(F.add(hit.position_m, aim.point, -1.0))
	offer.encounter_error_s = absf(hit.time_s - dt)
	offer.periapsis_m = F.norm(low.position_m)
	offer.periapsis_error_m = absf(offer.periapsis_m - _q.periapsis_m)
	if offer.endpoint_error_m > _q.tolerance_m or offer.periapsis_error_m > _q.tolerance_m \
			or offer.encounter_error_s > _q.tolerance_s:
		_result.reject(Rejection.TOLERANCE)
		return
	offer.branch = branch
	offer.revision = _result.revision
	offer.frame = _q.frame
	offer.destination = target.bounds.destination
	offer.departure_s = delay
	offer.duration_s = dt
	offer.encounter_s = delay + hit.time_s
	offer.capture_s = offer.encounter_s + low.time_s
	offer.release_mps = start.get("release_mps", 0.0)
	offer.departure_delta_mps = F.add(aim.launch, start.velocity_mps, -1.0)
	offer.departure_mps = F.norm(offer.departure_delta_mps)
	var circular := sqrt(target.mu / offer.periapsis_m)
	offer.capture_delta_mps = F.scale(low.velocity_mps, circular / low.speed_mps - 1.0)
	offer.capture_mps = F.norm(offer.capture_delta_mps)
	offer.required_mps = offer.release_mps + offer.departure_mps + offer.capture_mps
	offer.initial = start.duplicate(true)
	offer.entry = hit
	offer.low = low
	offer.iterations = aim.iterations
	offer.aim_error_m = aim.residual_m
	offer.uncertainty_m = target.uncertainty()
	_result.candidates.append(offer)
