extends RefCounted
## A detached snapshot of a parking orbit, the available stage and all
## sibling tracks. Search never holds the live craft or its burn queue.
const WindowSolver = preload("res://core/astrodynamics/window.gd")
const Search = preload("res://core/astrodynamics/moving_transfer.gd")
const Coast = WindowSolver.Coast
const System = WindowSolver.System
const F = System.F
const G = WindowSolver.G

var request: Search.Request
var available_mps := 0.0
var reason := ""
var _state := {}
var _clock_s: float
var _drive := {}
var _orbit: Coast
var _height_m: float


## The original system is circular. Keep the special case here, outside
## the solver accepting arbitrary inclined, eccentric ephemerides.
static func track(id: String) -> Search.Body:
	var body: Dictionary = System.BODIES.get(id, {})
	if not body or not body.parent:
		return null
	var period := TAU / System.rate(id)
	var local := func(epoch: float): return System.local(id, epoch)
	var split := func(epoch: float, dt: float):
		return System.local(id, fmod(epoch, period) + fmod(dt, period))
	var bounds := {"source": body.parent, "destination": id, "sphere_m": System.sphere(id),
		"near_m": body.orbit_m, "far_m": body.orbit_m, "uncertainty_m": 0.0,
		"acceleration_mps2": System.BODIES[body.parent].mu / (body.orbit_m * body.orbit_m)}
	var child := Search.Body.new(bounds, local, split)
	child.mu = body.mu
	child.radius_m = body.radius_m
	return child


func _reject(message: String) -> bool:
	reason = message
	return false


func prepare(state: Dictionary, clock_s: float, destination: String, height_m: float,
		drive: Dictionary, revision: String) -> bool:
	request = null
	reason = ""
	available_mps = 0.0
	if not revision or not is_finite(clock_s) or not state.get("environment") is Dictionary:
		return _reject("Choose a flight with a known orbital frame.")
	var frame := System.primary(state.environment)
	var target := track(destination)
	if not frame or not target or target.bounds.source != frame:
		return _reject("Compare routes to a moon of the current primary. Use Find for other routes.")
	var peri := target.radius_m + height_m
	if not is_finite(peri) or peri <= target.radius_m or peri >= target.bounds.sphere_m:
		return _reject("Choose a capture altitude above the surface and within the destination sphere.")
	_orbit = Coast.new()
	var phase: Variant = state.get("partial_tick", 0.0)
	if not _orbit.read(state) or not _orbit.period_s or not F.number(phase) \
			or phase < 0.0 or phase >= 1.0 or (phase and not state.has_all(["tick", "hz"])):
		return _reject("Compare routes from a bound parking orbit.")
	_state = {}
	for key in ["position_m", "velocity_mps", "environment", "tick", "hz", "partial_tick", "elapsed_s", "mass_kg"]:
		if state.has(key):
			_state[key] = state[key]
	_state = _state.duplicate(true)
	_clock_s = clock_s
	_height_m = height_m
	available_mps = drive.get("available_mps", 0.0)
	_drive = {"available_mps": available_mps, "exhaust_mps": drive.get("exhaust_mps", 0.0)}
	request = _window(frame, target, peri, revision)
	return true


func _window(frame: String, target: Search.Body, peri: float, revision: String) -> Search.Request:
	var state := _state
	var clock_s := _clock_s
	var phase: float = state.get("partial_tick", 0.0)
	var q := Search.Request.new()
	q.revision = revision
	q.epoch_s = clock_s - phase / float(state.get("hz", 1.0))
	q.frame = frame
	q.parent_mu = state.environment.mu
	# Forecast stops at the atmospheric boundary. A route entering the
	# gas cannot be scored as an unpowered two-body arc through the air.
	q.parent_radius_m = state.environment.radius_m + System.Orbit.boundary(state.environment)
	q.parent_sphere_m = System.sphere(frame)
	q.initial = {"position_m": _state.position_m, "velocity_mps": _state.velocity_mps}
	q.target = target
	q.periapsis_m = peri
	for id in System.BODIES:
		if id != target.bounds.destination and System.BODIES[id].parent == frame:
			q.others.append(track(id))
	q.iterations = 64
	q.tolerance_m = 0.0001
	q.tolerance_s = 0.000001
	q.branch = Search.Branch.BOTH
	return q


## Anchor the display on a current window where possible. If the orbit
## has no circular alignment, offer nearby timing samples on a half-ellipse.
func suggest(earliest_s: float, columns: int, rows: int) -> Dictionary:
	if not request or not is_finite(earliest_s) or earliest_s < 0.0 or columns < 1 or rows < 1:
		return {}
	var to: String = request.target.bounds.destination
	var hint := WindowSolver.solve(_state, _clock_s, to, _height_m, earliest_s, _drive)
	var r: float = request.target.bounds.near_m
	var a := 0.5 * (F.norm(_state.position_m) + r)
	var dt := PI * sqrt(a*a*a / request.parent_mu)
	var delay := earliest_s
	if hint.ok:
		delay = hint.nodes[0].epoch_s - _orbit.epoch_s
		dt = hint.encounter_s - hint.nodes[0].epoch_s
	var step: float = _orbit.period_s / (columns * 8.0)
	var stride := dt / (rows * 3.0)
	# Keep the best known departure on an actual column even near zero.
	var available := floorf(maxf(0.0, delay - earliest_s) / step)
	var dx := minf(available, floorf(columns * 0.5))
	return {"wait_s": maxf(earliest_s, delay - dx * step), "step_s": step,
		"duration_s": dt - floorf(rows * 0.5) * stride, "stride_s": stride}


static func axis(start: float, step: float, entries: int) -> PackedFloat64Array:
	var values := PackedFloat64Array()
	if start < 0.0 or step <= 0.0 or not is_finite(start + step) or entries <= 0:
		return values
	for i in entries:
		var value := start + i * step
		if not is_finite(value) or (i and value <= values[i - 1]):
			return PackedFloat64Array()
		values.append(value)
	return values


func search(waits: PackedFloat64Array, durations: PackedFloat64Array, cancel := Callable(),
		earliest := false, current := Callable()) -> Search.Result:
	if not request:
		return Search.Result.new().stop(Search.Status.INVALID_REQUEST, reason)
	# A cancelled job can finish beside its replacement. All job-specific
	# inputs live on this local request, never on a shared mutable template.
	var q := _window(request.frame, request.target, request.periapsis_m, request.revision)
	q.departures_s = waits.duplicate()
	q.durations_s = durations.duplicate()
	q.objective = Search.Objective.EARLIEST_CAPTURE if earliest else Search.Objective.DELTA_V
	q.current_revision = current
	q.cancel = cancel
	return Search.solve(q)


func offer(path: Search.Candidate, revision: String) -> Dictionary:
	if not request or not path or request.revision != revision or path.revision != revision \
			or path.frame != request.frame or path.destination != request.target.bounds.destination:
		return G.reject("The flight or target changed. Compare the updated routes.")
	var hit := path.entry
	var local := WindowSolver.Patch.arc(hit.position_m, hit.velocity_mps, path.destination, hit.epoch_s)
	if not local or not local.events.has("PE"):
		return G.reject("The selected arrival has no physical periapsis.")
	var velocity := F.add(path.initial.velocity_mps, path.departure_delta_mps)
	var flight := {"initial": path.initial, "time_s": path.departure_s, "velocity_mps": velocity,
		"coast": local, "hit": hit}
	return WindowSolver.preview(_state, _clock_s, _orbit, path.destination, _height_m, _drive, flight)
