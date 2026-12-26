extends "res://core/astrodynamics/survey.gd"
## Compare sibling transfers. The user controls the parking wait and
## the time from the actual outward crossing to destination ingress.
## Survey's public types also serve the existing moon chart.
const Planner = preload("res://core/astrodynamics/parking_transfer.gd")
# A new preparation or course edit retires previous offers, even if a
# caller reused its external flight revision. No token owns an actor.
var _identity: RefCounted
var correction_fraction := 0.5:
	set(value):
		if correction_fraction != value:
			correction_fraction = value
			_identity = RefCounted.new()
var release_iterations := 5:
	set(value):
		if release_iterations != value:
			release_iterations = value
			_identity = RefCounted.new()
var velocity_tolerance_mps := 1e-6:
	set(value):
		if velocity_tolerance_mps != value:
			velocity_tolerance_mps = value
			_identity = RefCounted.new()
var follow_release := true:
	set(value):
		if follow_release != value:
			follow_release = value
			_identity = RefCounted.new()
var _phase_s := 0.0


class Path extends Search.Candidate:
	var source: String
	var escape_s: float
	var escape_duration_s: float
	var correction_mps: float
	var correction_fraction: float
	var deficit_mps: float
	var _identity: RefCounted
	var _preview: Dictionary


class Grid extends Search.Result:
	var cells: Array[Dictionary] = []


func prepare(state: Dictionary, clock_s: float, destination: String, height_m: float,
		drive: Dictionary, revision: String) -> bool:
	_identity = RefCounted.new()
	request = null
	reason = ""
	available_mps = 0.0
	if not revision or not is_finite(clock_s) or not state.get("environment") is Dictionary:
		return _reject("Choose a flight with a known orbital frame.")
	var source := System.primary(state.environment)
	var origin := track(source)
	var target := track(destination)
	if not origin or not target or source == destination or origin.bounds.source != target.bounds.source:
		return _reject("Choose distinct worlds orbiting the same parent.")
	var peri := target.radius_m + height_m
	if not is_finite(peri) or peri <= target.radius_m or peri >= target.bounds.sphere_m:
		return _reject("Choose a capture altitude above the surface and inside the destination sphere.")
	_orbit = Coast.new()
	var phase: Variant = state.get("partial_tick", 0.0)
	if not _orbit.read(state) or not _orbit.period_s or _orbit.inclination_deg == null \
			or F.norm(state.position_m) >= origin.bounds.sphere_m or F.norm(state.position_m) <= origin.radius_m:
		return _reject("Start in a bound parking orbit inside the departure sphere.")
	if not F.number(phase) or phase < 0.0 or phase >= 1.0 or ((phase or state.has("tick") or state.has("hz")) \
			and (not F.whole(state.get("tick")) or not F.whole(state.get("hz")) or state.tick < 0 or state.hz <= 0)):
		return _reject("Check the flight clock and fractional tick.")
	for key in ["available_mps", "exhaust_mps"]:
		if drive.has(key) and (not F.number(drive[key]) or drive[key] < 0.0):
			return _reject("Check the active stage budget.")
	_clock_s = clock_s
	_phase_s = phase / float(state.get("hz", 1.0))
	_height_m = height_m
	available_mps = drive.get("available_mps", 0.0)
	_drive = {"available_mps": available_mps, "exhaust_mps": drive.get("exhaust_mps", 0.0)}
	var w := _parent_window(source, target, peri, revision)
	var captured := Planner.from_flight(w, state, clock_s, _drive)
	request = captured.window
	_state = captured.parking
	return true


static func _parent_window(source: String, target: Search.Body, peri: float, revision: String) -> Search.Request:
	var w := Search.Request.new()
	w.frame = target.bounds.source
	w.source = source
	w.target = target
	w.parent_mu = System.BODIES[w.frame].mu
	w.parent_radius_m = System.BODIES[w.frame].radius_m
	w.parent_sphere_m = System.sphere(w.frame)
	w.periapsis_m = peri
	w.revision = revision
	for id in System.BODIES:
		if System.BODIES[id].parent == w.frame and id != target.bounds.destination:
			w.others.append(track(id))
	w.iterations = 64
	w.tolerance_m = 0.01
	w.tolerance_s = 0.0001
	w.branch = Search.Branch.BOTH
	return w


## Start an independent search from the same observation. A previous
## worker may still be unwinding its cancelled Lambert or escape solve.
func retime(fraction: float) -> RefCounted:
	if not request or not is_finite(fraction) or not (fraction > 0.0 and fraction < 1.0):
		return null
	var copy = get_script().new()
	copy.correction_fraction = fraction
	copy.release_iterations = release_iterations
	copy.velocity_tolerance_mps = velocity_tolerance_mps
	copy.follow_release = follow_release
	if not copy.prepare(_state, _clock_s, request.target.bounds.destination, _height_m, _drive, request.revision):
		return null
	return copy


func suggest(earliest_s: float, columns: int, rows: int) -> Dictionary:
	if not request or not is_finite(earliest_s) or earliest_s < 0.0 or columns < 1 or rows < 1:
		return {}
	var to: String = request.target.bounds.destination
	# Use the last solved vehicle tick for both the chart and its grid.
	# Already accumulated fractional time cannot be reassigned to a burn.
	earliest_s = maxf(earliest_s, _phase_s)
	var hint := WindowSolver.solve(_state, _clock_s, to, _height_m, earliest_s, _drive)
	var delay := earliest_s
	var r: float = System.BODIES[request.source].orbit_m
	var a: float = 0.5 * (r + request.target.bounds.near_m)
	var dt := PI * sqrt(a ** 3 / request.parent_mu)
	var stride := dt / (3.0 * rows)
	if hint.ok:
		delay = hint.nodes.front().epoch_s - _orbit.epoch_s
		dt = hint.encounter_s - hint.escape_s
		stride = (hint.escape_s - hint.nodes.front().epoch_s) / rows
	var step: float = _orbit.period_s / (columns * 8.0)
	var x := minf(floorf(maxf(0.0, delay - earliest_s) / step), floorf(columns * 0.5))
	var y := minf(ceilf(dt / stride) - 1.0, floorf(rows * 0.5))
	return {"wait_s": maxf(earliest_s, delay - x * step), "step_s": step,
		"duration_s": dt - y * stride, "stride_s": stride}


func _job(cancel: Callable, earliest: bool, current: Callable) -> Planner.Request:
	var q := Planner.from_flight(request, _state, _clock_s, _drive)
	var w := q.window
	w.cancel = cancel
	w.current_revision = current
	w.objective = Search.Objective.EARLIEST_CAPTURE if earliest else Search.Objective.DELTA_V
	q.correction_fraction = correction_fraction
	q.iterations = release_iterations
	q.velocity_tolerance_mps = velocity_tolerance_mps
	q.follow_release = follow_release
	for id in System.BODIES:
		var parent: String = System.BODIES[id].parent
		if parent == w.source:
			q.children.append(track(id))
		if parent == w.target.bounds.destination:
			q.arrival_children.append(track(id))
	return q


# Window.preview independently replays all three impulses in the same
# frames as the atlas, including its contact and atmosphere boundaries.
func _preview(route: Planner.Candidate, initial: Dictionary, hit: Dictionary) -> Dictionary:
	var departure := route.release
	var cruise := route.cruise
	var local := WindowSolver.Patch.arc(cruise.entry.position_m, cruise.entry.velocity_mps,
		cruise.destination, cruise.entry.epoch_s)
	if not initial or not local or not local.events.has("PE"):
		return G.reject("No reachable periapsis on this approach.")
	var flight := {"initial": initial, "time_s": departure.wait_s, "hit": hit, "coast": local,
		"velocity_mps": F.add(initial.velocity_mps, departure.impulse_mps),
		"middle": route.nodes[1], "middle_mps": cruise.departure_mps,
		"escape_s": _orbit.epoch_s + departure.wait_s + departure.duration_s}
	return WindowSolver.preview(_state, _clock_s, _orbit, cruise.destination, _height_m, _drive, flight)


# Classify the actual post-correction orbit relative to the source
# planet. The nearest direction after a retrograde escape can itself
# be retrograde relative to the planet.
func _path(q: Planner.Request, route: Planner.Candidate) -> Path:
	var w := q.window
	var departure := route.release
	var cruise := route.cruise
	var initial := _orbit.at(departure.wait_s)
	var hit := cruise.entry.duplicate(true)
	hit.time_s = departure.duration_s + cruise.encounter_s
	var preview := _preview(route, initial, hit)
	if not preview.ok:
		return null
	var p := Path.new()
	var source := System.local(w.source, departure.anchor_s)
	var pole := F.cross(source.position_m, source.velocity_mps)
	var velocity := F.add(cruise.initial.velocity_mps, cruise.departure_delta_mps)
	var transfer := F.cross(cruise.initial.position_m, velocity)
	p.branch = Search.Branch.NEAREST if F.dot(pole, transfer) >= 0.0 else Search.Branch.OPPOSITE
	p.revision = w.revision
	p.source = w.source
	p.frame = w.frame
	p.destination = cruise.destination
	p.departure_s = departure.wait_s
	p.escape_duration_s = departure.duration_s
	p.escape_s = p.departure_s + p.escape_duration_s
	p.duration_s = w.durations_s[0]
	p.encounter_s = p.escape_s + cruise.encounter_s
	p.capture_s = p.escape_s + cruise.capture_s
	p.initial = initial
	p.entry = hit
	p.low = cruise.low
	p.departure_delta_mps = departure.impulse_mps
	p.capture_delta_mps = cruise.capture_delta_mps
	p.release_mps = departure.state.release_mps
	p.departure_mps = p.release_mps
	p.correction_mps = cruise.departure_mps
	p.correction_fraction = q.correction_fraction
	p.capture_mps = cruise.capture_mps
	p.required_mps = preview.required_mps
	p.deficit_mps = maxf(0.0, p.required_mps - available_mps)
	p.periapsis_m = cruise.periapsis_m
	p.periapsis_error_m = cruise.periapsis_error_m
	p.iterations = route.iterations
	p.aim_error_m = cruise.aim_error_m
	p.encounter_error_s = cruise.encounter_error_s
	p.endpoint_error_m = cruise.endpoint_error_m
	p.uncertainty_m = cruise.uncertainty_m
	p._identity = _identity
	preview.merge({"revision": w.revision, "deficit_mps": p.deficit_mps, "correction_fraction": q.correction_fraction})
	p._preview = preview
	return p


func offer(path: Search.Candidate, revision: String) -> Dictionary:
	if not request or not path is Path or path._identity != _identity or path.revision != revision \
			or request.revision != revision or path.source != request.source \
			or path.destination != request.target.bounds.destination:
		return G.reject("The flight or course has changed. Compare the updated routes.")
	return path._preview.duplicate(true)


static func _earlier(a: Search.Candidate, b: Search.Candidate, earliest: bool) -> bool:
	if earliest and a.capture_s != b.capture_s:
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


static func _index(i: int, n: int) -> int:
	# Visit the alignment first, then its nearest neighbors.
	return (n >> 1) + ((i >> 1) if i % 2 == 0 else -((i + 1) >> 1))


static func _stop(result: Grid, status: Search.Status, message: String) -> Search.Result:
	result.cells.clear()
	return result.stop(status, message)


func _cell(q: Planner.Request, entry: Planner.Result, result: Grid, x: int, y: int, total: int) -> Dictionary:
	result.attempted += 2 if q.window.branch == Search.Branch.BOTH else 1
	for code in entry.parent_rejected:
		result.rejected[code] = result.rejected.get(code, 0) + entry.parent_rejected[code]
	# Several local launch roots can share a parent-frame sense. Keep
	# one replayable representative of each sense for this chart cell.
	var earliest := q.window.objective == Search.Objective.EARLIEST_CAPTURE
	var paths := {}
	for choice in entry.candidates:
		var p := _path(q, choice)
		if p and (not paths.has(p.branch) or _earlier(p, paths[p.branch], earliest)):
			paths[p.branch] = p
	var cell := {"revision": result.revision, "column": x, "row": y, "completed": result.cells.size() + 1,
		"total": total, "status": entry.status, "reason": entry.reason, "paths": []}
	for path in paths.values():
		result.candidates.append(path)
		cell.paths.append({"branch": path.branch, "required_mps": path.required_mps, "capture_s": path.capture_s,
			"escape_s": path.escape_s, "escape_duration_s": path.escape_duration_s, "encounter_s": path.encounter_s,
			"correction_mps": path.correction_mps, "deficit_mps": path.deficit_mps})
	if entry.candidates and not paths:
		cell.status = Planner.Status.NO_TRANSFER
		cell.reason = "No trajectory replayed through the expected frames."
	return cell


func search(waits: PackedFloat64Array, durations: PackedFloat64Array, cancel := Callable(),
		earliest := false, current := Callable()) -> Search.Result:
	return scan(waits, durations, cancel, earliest, current)


## Each update is a detached record of one completed cell. Dispatch
## progress on the worker, then check the revision again before adoption.
func scan(waits: PackedFloat64Array, durations: PackedFloat64Array, cancel := Callable(),
		earliest := false, current := Callable(), progress := Callable()) -> Search.Result:
	var result := Grid.new()
	if not request:
		return _stop(result, Search.Status.INVALID_REQUEST, reason if reason else "Choose a parking orbit first.")
	if waits.is_empty() or durations.is_empty():
		return _stop(result, Search.Status.INVALID_REQUEST, "Supply a timing grid.")
	for delay in waits:
		if delay < _phase_s or not is_finite(delay):
			return _stop(result, Search.Status.INVALID_REQUEST, "Choose departures at or after the flight clock.")
	for duration in durations:
		if duration <= 0.0 or not is_finite(duration):
			return _stop(result, Search.Status.INVALID_REQUEST, "Choose positive finite coast durations.")
	var token := _identity
	result.revision = request.revision
	var revision := func():
		if token != _identity or not request or request.revision != result.revision:
			return ""
		return current.call() if current.is_valid() else request.revision
	var q := _job(cancel, earliest, revision)
	var delays := waits.duplicate()
	var spans := durations.duplicate()
	for j in spans.size():
		var y := _index(j, spans.size())
		for i in delays.size():
			var x := _index(i, delays.size())
			q.window.departures_s = PackedFloat64Array([delays[x]])
			q.window.durations_s = PackedFloat64Array([spans[y]])
			var entry := Planner.solve(q)
			match entry.status:
				Planner.Status.CANCELLED: return _stop(result, Search.Status.CANCELLED, entry.reason)
				Planner.Status.STALE: return _stop(result, Search.Status.STALE, entry.reason)
				Planner.Status.INVALID_REQUEST: return _stop(result, Search.Status.INVALID_REQUEST, entry.reason)
				Planner.Status.PROVIDER_ERROR: return _stop(result, Search.Status.PROVIDER_ERROR, entry.reason)
				Planner.Status.UNCERTAIN: return _stop(result, Search.Status.UNCERTAIN, entry.reason)
			var cell := _cell(q, entry, result, x, y, delays.size() * spans.size())
			result.cells.append(cell)
			if progress.is_valid():
				progress.call(cell.duplicate(true))
			if cancel.is_valid() and cancel.call():
				return _stop(result, Search.Status.CANCELLED, "Cancelled")
			if revision.call() != result.revision:
				return _stop(result, Search.Status.STALE, "The flight or course changed.")
	if result.candidates:
		result.candidates.sort_custom(_earlier.bind(earliest))
		result.selected = result.candidates.front()
		result.status = Search.Status.OK
		result.reason = ""
	return result
