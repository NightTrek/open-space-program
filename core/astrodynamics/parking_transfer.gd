extends RefCounted
## Physical sibling transfer from a body-centred parking state. A trial
## departs, crosses the moving origin, coasts to a separate correction and
## circularizes at measured periapsis. This module owns no active commands.
const Departure = preload("res://core/astrodynamics/departure.gd")
const Transfer = Departure.Transfer
const Aim = Transfer.Aim
const F = Transfer.F
const G = Departure.G
const Coast = Transfer.Coast

enum Status {
	SEARCHING, OK, INVALID_REQUEST, PROVIDER_ERROR, UNCERTAIN, STALE, CANCELLED,
	NO_ESCAPE, NO_TRANSFER, INSUFFICIENT_FUEL, UNKNOWN_BUDGET
}


class Request:
	# The window supplies parent tracks and timing grids. Its waits refer
	# to the parking burn. Durations start at the actual outward crossing.
	var window: Transfer.Request
	var parking := {}
	var children: Array[Transfer.Body] = []
	var arrival_children: Array[Transfer.Body] = []
	var drive := {}
	var iterations := 0
	var velocity_tolerance_mps := NAN
	var correction_fraction := NAN
	# Choose the sense relative to the source before ejection. At the
	# measured boundary and stellar correction, continue in the new
	# parent-frame direction even if ejection reversed the orbital pole.
	var follow_release := false


class Candidate:
	var release: Departure.Release
	var boundary: Transfer.Candidate
	var cruise: Transfer.Candidate
	var iterations: int
	var velocity_error_mps: float
	var required_mps: float
	var arrival_s: float
	var nodes: Array


class Result:
	var revision := ""
	var status := Status.SEARCHING
	var reason := ""
	var selected: Candidate
	var candidates: Array[Candidate] = []
	var rejected: Dictionary[Departure.Status, int] = {}
	var parent_rejected: Dictionary[Transfer.Rejection, int] = {}
	var launches := 0
	var exits := 0
	var preview := {}
	var deficit_mps := 0.0

	# A fresh dictionary is handed to rehearsal. Budget failures remain
	# inspectable but never produce a ready-to-fly proposal.
	func rehearsal(snapshot: String) -> Dictionary:
		if status != Status.OK or snapshot != revision:
			return {}
		return preview.duplicate(true)

	func stop(code: Status, message: String) -> Result:
		status = code
		reason = message
		selected = null
		candidates.clear()
		preview.clear()
		return self


var _q: Request
var _w: Transfer.Request
var _source: Transfer.Body
var _parking: Coast
var _age := 0.0
var _phase := 0.0
var _result := Result.new()


static func solve(request: Request) -> Result:
	var job = new()
	return job._run(request)


static func _settings(source: Transfer.Request) -> Transfer.Request:
	var q := Transfer.Request.new()
	q.frame = source.frame
	q.parent_mu = source.parent_mu
	q.parent_radius_m = source.parent_radius_m
	q.parent_sphere_m = source.parent_sphere_m
	q.revision = source.revision
	q.current_revision = source.current_revision
	q.cancel = source.cancel
	q.target = source.target
	q.others.assign(source.others)
	q.periapsis_m = source.periapsis_m
	q.pole = source.pole
	q.iterations = source.iterations
	q.tolerance_m = source.tolerance_m
	q.tolerance_s = source.tolerance_s
	q.max_uncertainty_m = source.max_uncertainty_m
	q.branch = source.branch
	q.objective = source.objective
	return q


static func _track(track: Transfer.Body, shift := 0.0) -> Transfer.Body:
	if not track:
		return null
	var snapshot := Transfer.Body.new(track.bounds, track.local, track.split_local)
	if shift != 0.0:
		snapshot.split_local = func(epoch, t): return track.sample(epoch, shift + t)
	snapshot.mu = track.mu
	snapshot.radius_m = track.radius_m
	return snapshot


## Use the represented physics tick for conic calculations. The clock
## also contains a fractional tick that has not yet been integrated.
static func from_flight(window: Transfer.Request, state: Dictionary, clock_s: float, drive: Dictionary) -> Request:
	var q := Request.new()
	if not window:
		return q
	q.window = _settings(window)
	q.window.source = window.source
	q.window.target = _track(window.target)
	q.window.others.clear()
	for body in window.others:
		q.window.others.append(_track(body))
	q.window.pole = window.pole.duplicate()
	q.window.departures_s = window.departures_s.duplicate()
	q.window.durations_s = window.durations_s.duplicate()
	q.window.epoch_s = clock_s
	if F.number(state.get("hz")) and state.hz > 0.0 and F.number(state.get("partial_tick")):
		q.window.epoch_s -= state.partial_tick / float(state.hz)
	for key in ["position_m", "velocity_mps", "environment", "tick", "hz", "partial_tick", "elapsed_s", "mass_kg"]:
		if state.has(key):
			q.parking[key] = state[key]
	q.parking = q.parking.duplicate(true)
	q.drive = drive.duplicate(true)
	return q


func _validate() -> String:
	if not _q or not _q.window:
		return "Supply a sibling transfer window."
	_w = _q.window
	if not _w.source or not _w.frame or not _w.revision or not is_finite(_w.epoch_s) \
			or _w.initial or _w.release.is_valid():
		return "Use the parking state as the sole departure state."
	if not _w.target or not _w.target.valid(_w.frame) or not is_finite(_w.target.mu + _w.target.radius_m) \
			or _w.target.mu <= 0.0 or _w.target.radius_m <= 0.0 or not is_finite(_w.periapsis_m) \
			or _w.periapsis_m <= _w.target.radius_m or _w.periapsis_m >= _w.target.bounds.sphere_m:
		return "Invalid destination or capture radius."
	if not is_finite(_w.parent_mu + _w.parent_radius_m) or _w.parent_mu <= 0.0 or _w.parent_radius_m <= 0.0 \
			or not _w.parent_sphere_m > _w.parent_radius_m or not _w.max_uncertainty_m >= 0.0:
		return "Invalid parent field or ephemeris uncertainty."
	if _q.iterations <= 0 or _w.iterations <= 0 or not F.valid(_w.pole) or not F.norm(_w.pole) > 0.0 \
			or not is_finite(_q.velocity_tolerance_mps + _w.tolerance_m + _w.tolerance_s) \
			or _q.velocity_tolerance_mps <= 0.0 or _w.tolerance_m <= 0.0 or _w.tolerance_s <= 0.0:
		return "Supply positive solver budgets and tolerances."
	if not (_q.correction_fraction > 0.0 and _q.correction_fraction < 1.0):
		return "Place the correction strictly between escape and ingress."
	var ids := {_w.target.bounds.destination: true}
	for b in _w.others:
		if not b or not b.valid(_w.frame) or ids.has(b.bounds.destination):
			return "Supply distinct sibling tracks in the parent frame."
		ids[b.bounds.destination] = true
		if b.bounds.destination == _w.source:
			_source = b
	if not _source or not F.valid(_q.parking.get("velocity_mps")):
		return "Supply the parking state and the source body's track."
	var local := {_w.source: _q.children, _w.target.bounds.destination: _q.arrival_children}
	for parent in local:
		for b in local[parent]:
			if not b or not b.valid(parent) or ids.has(b.bounds.destination):
				return "Invalid local child or duplicate identifier."
			ids[b.bounds.destination] = true
	var s := _q.parking
	if s.has("environment") and (not s.environment is Dictionary or s.environment.get("mu") != _source.mu \
			or s.environment.get("radius_m") != _source.radius_m):
		return "The flight environment does not match the departure body."
	_parking = Departure.arc(_source, s, s.velocity_mps)
	if not _parking or _parking.period_s == null or _parking.inclination_deg == null \
			or F.norm(s.position_m) >= _source.bounds.sphere_m or F.norm(s.position_m) <= _source.radius_m:
		return "Start on a bound flight above the surface and inside the departure sphere."
	if s.has("tick") or s.has("hz"):
		if not F.whole(s.get("tick")) or not F.whole(s.get("hz")) or s.tick < 0 or s.hz <= 0 \
				or not F.number(s.get("partial_tick", 0.0)) or s.get("partial_tick", 0.0) < 0.0 \
				or s.get("partial_tick", 0.0) >= 1.0:
			return "Invalid flight tick or fractional phase."
		_age = s.tick / float(s.hz)
		_phase = s.get("partial_tick", 0.0) / float(s.hz)
	elif F.number(s.get("elapsed_s", 0.0)) and s.get("elapsed_s", 0.0) >= 0.0:
		_age = s.get("elapsed_s", 0.0)
	else:
		return "Invalid flight clock."
	if _w.departures_s.is_empty() or _w.durations_s.is_empty():
		return "Supply parking waits and parent transfer durations."
	var last := 0.0
	for delay in _w.departures_s:
		last = maxf(last, delay)
		if not is_finite(delay + _w.epoch_s) or delay < _phase:
			return "Parking burns must follow the current flight time."
	for dt in _w.durations_s:
		if dt <= 0.0 or not is_finite(_w.epoch_s + last + dt) or not is_finite(_age + last + dt):
			return "Invalid parent travel duration."
	for key in ["available_mps", "exhaust_mps"]:
		if _q.drive.has(key) and (not F.number(_q.drive[key]) or _q.drive[key] < 0.0):
			return "Invalid active stage budget."
	return ""


func _stopped() -> bool:
	if _result.status != Status.SEARCHING:
		return true
	if _w.cancel.is_valid() and _w.cancel.call():
		_result.stop(Status.CANCELLED, "Cancelled")
	elif _w.revision != _result.revision or (_w.current_revision.is_valid() \
			and _w.current_revision.call() != _result.revision):
		_result.stop(Status.STALE, "The vessel or ephemeris snapshot changed.")
	return _result.status != Status.SEARCHING


func _rejected(code: Departure.Status) -> void:
	_result.rejected[code] = _result.rejected.get(code, 0) + 1
	if code == Departure.Status.PROVIDER_ERROR:
		_result.stop(Status.PROVIDER_ERROR, "Missing source or child ephemeris.")
	elif code == Departure.Status.INVALID:
		_result.stop(Status.INVALID_REQUEST, "Invalid physical release state.")


func _run(request: Request) -> Result:
	_q = request
	var error := _validate()
	if error:
		return _result.stop(Status.INVALID_REQUEST, error)
	_result.revision = _w.revision
	for body in [_w.target] + _w.others + _q.children + _q.arrival_children:
		if body.uncertainty() > _w.max_uncertainty_m:
			return _result.stop(Status.UNCERTAIN, "An ephemeris exceeds the requested position uncertainty.")
	for wait in _w.departures_s:
		if _stopped():
			return _result
		var check := Departure.clear_path(_parking, _source, _w.epoch_s, 0.0, wait, _q.children, _stopped)
		if check.status != Departure.Status.OK:
			_rejected(check.status)
			continue
		var sphere: float = _source.bounds.sphere_m
		if _parking.apo_m + _source.radius_m > sphere * (1.0 + 32.0 * Aim.EPS) \
				and _parking.crossing_time(sphere, true) <= wait:
			_rejected(Departure.Status.NO_EXIT)
			continue
		var start := _parking.at(wait)
		for dt in _w.durations_s:
			if _stopped():
				return _result
			_guide(start, wait, dt)
	if _stopped():
		return _result
	if not _result.exits:
		return _result.stop(Status.NO_ESCAPE, "No tested departure clears the source sphere.")
	if not _result.candidates:
		return _result.stop(Status.NO_TRANSFER, "No tested escape reaches the requested capture.")
	return _rank()


func _guide(start: Dictionary, wait: float, dt: float) -> void:
	var origin := _source.sample(_w.epoch_s, wait)
	var target := _w.target.sample(_w.epoch_s + wait, Departure.remainder(_w.epoch_s, wait) + dt)
	if not origin or not target:
		_result.stop(Status.PROVIDER_ERROR, "Missing departure or destination ephemeris.")
		return
	# A centre-to-centre Lambert arc supplies only an initial direction.
	# Each subsequent evaluation uses the measured exit time and states.
	var branches := [Transfer.Branch.NEAREST, Transfer.Branch.OPPOSITE] \
		if _w.branch == Transfer.Branch.BOTH else [_w.branch]
	for branch in branches:
		var v: Array = origin.velocity_mps
		if branch == Transfer.Branch.OPPOSITE:
			v = F.scale(G.axes(origin.position_m, v).forward, -1.0)
		var guide := Aim.Lambert.solve(origin.position_m, v, target.position_m, dt, _w.parent_mu)
		if not guide:
			continue
		var goal := F.add(guide.launch, origin.velocity_mps, -1.0)
		for launch in Departure.velocities(start.position_m, start.velocity_mps, goal,
				_source.bounds.sphere_m, _source.mu):
			if _stopped():
				return
			_shoot(start, wait, dt, goal, launch)


func _shoot(start: Dictionary, wait: float, dt: float, goal: Array, velocity: Array) -> void:
	var best: Candidate
	var last := INF
	for i in _q.iterations:
		if _stopped():
			return
		_result.launches += 1
		var release := Departure.fly(_source, start, velocity, _w.epoch_s, wait, _q.children, _stopped)
		if release.status != Departure.Status.OK:
			_rejected(release.status)
			break
		var error := F.norm(F.add(release.local.velocity_mps, goal, -1.0))
		if error > _q.velocity_tolerance_mps or release.radius_error_m > _w.tolerance_m:
			break
		_result.exits += 1
		var boundary := _project(release, dt, false)
		if not boundary:
			break
		# This hypothetical impulse is a targeting residual. Recompute
		# from the real uncorrected coast for the actual three-node plan.
		var gap := boundary.departure_mps
		if gap >= last:
			break
		last = gap
		var cruise := _project(release, dt, true)
		if cruise:
			var option := _candidate(start, release, boundary, cruise, error, i + 1)
			if not best or _better(option, best):
				best = option
		if gap <= _q.velocity_tolerance_mps or i + 1 == _q.iterations:
			break
		goal = F.add(release.local.velocity_mps, boundary.departure_delta_mps)
		# Follow the same continuous local departure branch.
		var near := INF
		var next := []
		for v in Departure.velocities(start.position_m, start.velocity_mps, goal,
				_source.bounds.sphere_m, _source.mu):
			var distance := F.norm(F.add(v, velocity, -1.0))
			if distance < near:
				near = distance
				next = v
		if not next:
			break
		velocity = next
	if best and not _stopped():
		_result.candidates.append(best)


func _project(release: Departure.Release, dt: float, delayed: bool) -> Transfer.Candidate:
	var q := _settings(_w)
	if _q.follow_release:
		q.branch = Transfer.Branch.NEAREST
	if delayed:
		var correction := dt * _q.correction_fraction
		# The parent coast starts on the measured sphere. Rounding its
		# initial epoch can falsely put the vehicle inside the source.
		q.epoch_s = release.anchor_s + release.offset_s
		var shift := Departure.remainder(release.anchor_s, release.offset_s)
		if shift != 0.0:
			q.target = _track(_w.target, shift)
			q.others.clear()
			for track in _w.others:
				q.others.append(_track(track, shift))
		q.initial = release.state
		q.departures_s.append(correction)
		q.durations_s.append(dt - correction)
	else:
		q.epoch_s = release.anchor_s
		q.source = _w.source
		q.release = func(_epoch, _wait): return release.state
		q.departures_s.append(release.offset_s)
		q.durations_s.append(dt)
	var result := Transfer.solve(q)
	for code in result.rejected:
		_result.parent_rejected[code] = _result.parent_rejected.get(code, 0) + result.rejected[code]
	match result.status:
		Transfer.Status.OK:
			if not delayed:
				return result.selected
			var best: Transfer.Candidate
			var remaining: float = _q.drive.get("available_mps", INF) - release.state.release_mps
			for path in result.candidates:
				if not _arrival_clear(release, path):
					continue
				if path.required_mps <= remaining:
					return path
				if not best or path.required_mps < best.required_mps:
					best = path
			return best
		Transfer.Status.PROVIDER_ERROR:
			_result.stop(Status.PROVIDER_ERROR, result.reason)
		Transfer.Status.INVALID_REQUEST:
			_result.stop(Status.INVALID_REQUEST, result.reason)
		Transfer.Status.UNCERTAIN:
			_result.stop(Status.UNCERTAIN, result.reason)
		Transfer.Status.CANCELLED:
			_result.stop(Status.CANCELLED, result.reason)
		Transfer.Status.STALE:
			_result.stop(Status.STALE, result.reason)
	return null


func _arrival_clear(release: Departure.Release, path: Transfer.Candidate) -> bool:
	if not _q.arrival_children:
		return true
	var c := Departure.arc(_w.target, path.entry, path.entry.velocity_mps)
	if not c:
		return false
	var epoch := release.anchor_s + release.offset_s
	var shift := Departure.remainder(release.anchor_s, release.offset_s)
	shift += Departure.remainder(epoch, path.encounter_s)
	var passed := Departure.clear_path(c, _w.target, epoch + path.encounter_s, shift,
		path.low.time_s, _q.arrival_children, _stopped)
	if passed.status != Departure.Status.OK:
		_rejected(passed.status)
		return false
	return true


func _candidate(start: Dictionary, release: Departure.Release, boundary: Transfer.Candidate,
		cruise: Transfer.Candidate, error: float, iterations: int) -> Candidate:
	var option := Candidate.new()
	option.release = release
	option.boundary = boundary
	option.cruise = cruise
	option.velocity_error_mps = error
	option.iterations = iterations
	option.required_mps = release.state.release_mps + cruise.departure_mps + cruise.capture_mps
	var launch := _age + release.wait_s
	var exit := launch + release.duration_s
	option.arrival_s = exit + cruise.capture_s
	option.nodes = [
		G.terms(G.axes(start.position_m, start.velocity_mps), launch, release.impulse_mps),
		G.terms(G.axes(cruise.initial.position_m, cruise.initial.velocity_mps),
			exit + cruise.departure_s, cruise.departure_delta_mps),
		G.terms(G.axes(cruise.low.position_m, cruise.low.velocity_mps), option.arrival_s, cruise.capture_delta_mps)]
	return option


func _better(a: Candidate, b: Candidate) -> bool:
	var available: float = _q.drive.get("available_mps", INF)
	var sufficient := a.required_mps <= available
	if sufficient != (b.required_mps <= available):
		return sufficient
	if sufficient and _w.objective == Transfer.Objective.EARLIEST_CAPTURE and a.arrival_s != b.arrival_s:
		return a.arrival_s < b.arrival_s
	if a.required_mps != b.required_mps:
		return a.required_mps < b.required_mps
	if a.arrival_s != b.arrival_s:
		return a.arrival_s < b.arrival_s
	return a.release.wait_s < b.release.wait_s


func _rank() -> Result:
	_result.candidates.sort_custom(_better)
	var offer: Candidate = _result.candidates.front()
	_result.selected = offer
	_result.status = Status.OK
	var available: Variant = _q.drive.get("available_mps")
	if available == null:
		_result.status = Status.UNKNOWN_BUDGET
		_result.reason = "Supply the active stage budget to rehearse this transfer."
	elif offer.required_mps > available:
		_result.status = Status.INSUFFICIENT_FUEL
		_result.deficit_mps = offer.required_mps - available
		_result.reason = "The active stage is short by %.1f m/s." % _result.deficit_mps
	var fuel: Variant = null
	var exhaust: float = _q.drive.get("exhaust_mps", 0.0)
	if exhaust > 0.0 and F.number(_q.parking.get("mass_kg")) and _q.parking.mass_kg > 0.0:
		fuel = _q.parking.mass_kg * (1.0 - exp(-offer.required_mps / exhaust))
	var exit := _age + offer.release.wait_s + offer.release.duration_s
	var cruise := offer.cruise
	var final := F.add(cruise.low.velocity_mps, cruise.capture_delta_mps)
	var circular := sqrt(_w.target.mu / cruise.periapsis_m)
	var speed_error := absf(F.norm(final) - circular)
	var converged := speed_error <= _q.velocity_tolerance_mps \
		and offer.velocity_error_mps <= _q.velocity_tolerance_mps \
		and cruise.periapsis_error_m <= _w.tolerance_m and cruise.encounter_error_s <= _w.tolerance_s
	_result.preview = {"ok": _result.status == Status.OK, "reason": _result.reason,
		"revision": _result.revision, "origin": _w.source, "destination": cruise.destination,
		"nodes": offer.nodes.duplicate(true), "escape_s": exit, "encounter_s": exit + cruise.encounter_s,
		"arrival_s": offer.arrival_s, "target_altitude_m": _w.periapsis_m - _w.target.radius_m,
		"periapsis_m": cruise.periapsis_m - _w.target.radius_m, "approach_mps": cruise.low.speed_mps,
		"distance_m": cruise.periapsis_error_m, "speed_mps": speed_error,
		"required_mps": offer.required_mps, "available_mps": available, "fuel_kg": fuel,
		"deficit_mps": _result.deficit_mps, "finite": false, "converged": converged}
	return _result
