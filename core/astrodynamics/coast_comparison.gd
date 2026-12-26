extends RefCounted
## Detached diagnostic from a chosen forecast instant. The adjusted
## Kepler and restricted solutions share one starting state. The original
## flight forecast retains all its own maneuvers and changes of primary.
const Plot = preload("res://core/astrodynamics/comparison_points.gd")
const Restricted = preload("res://core/astrodynamics/restricted_coast.gd")
const Forecast = Plot.Forecast
const Frames = Restricted.Frames
const F = Frames.F
const G = Forecast.G


class Frozen extends Forecast:
	var caller_key := {}
	var published_key := {}

	# Carry the original edition through a snapshot of a snapshot.
	# Inferring identity from the leg's name would relabel a foreign
	# or explicitly isolated prediction as the current Vela edition.
	func initial_key() -> Dictionary:
		return published_key.duplicate()


static func _valid(path: Forecast) -> bool:
	if not path or not path.legs or not is_finite(path.world_s + path.end_s):
		return false
	var t := 0.0
	for leg in path.legs:
		if not leg is Dictionary or not leg.get("primary") is String or not leg.get("coast") is Forecast.Coast \
				or not leg.coast.kind or leg.get("start_s") != t or not F.number(leg.get("finish_s")) \
				or leg.finish_s < t or not F.number(leg.get("duration_s")) or leg.duration_s < 0.0:
			return false
		t = leg.finish_s
	return t == path.end_s and path.primary == path.legs.front().primary


## Capture before starting a worker. Forecast.build and rehearse replace
## their solved segments. Retain the immutable segments and copy the
## timeline without carrying command objects or a live flight into a job.
static func snapshot(path: Forecast, primary_key := {}) -> Forecast:
	if not _valid(path):
		return null
	var frozen := Frozen.new()
	frozen.primary = path.primary
	frozen.world_s = path.world_s
	frozen.elapsed_s = path.elapsed_s
	frozen.end_s = path.end_s
	frozen.total_delta_mps = path.total_delta_mps
	frozen.published_key = path.initial_key().duplicate()
	frozen.caller_key = primary_key.duplicate()
	if path is Frozen and path.caller_key:
		frozen.caller_key = path.caller_key.duplicate()
	for leg in path.legs:
		frozen.legs.append({"primary": leg.primary, "coast": leg.coast, "start_s": leg.start_s,
			"finish_s": leg.finish_s, "duration_s": leg.duration_s})
	return frozen


static func _edge(before: Dictionary, after: Dictionary) -> String:
	if before.primary != after.primary:
		return "transition"
	if after.coast.kind == "Firing":
		return "ignition"
	if before.coast.kind == "Firing":
		return "cutoff"
	return "impulse"


## The physical leg boundary has the exact elapsed time of the impulse.
## A burn marker computed from two large flight ages can be rounded.
static func departure(path: Forecast) -> Dictionary:
	if _valid(path):
		for i in range(1, path.legs.size()):
			var leg: Dictionary = path.legs[i]
			if _edge(path.legs[i - 1], leg) == "impulse":
				var start := path.at(leg.start_s)
				if start:
					start.merge({"ok": true, "reason": "", "leg": i, "kind": "impulse"})
					return start
	return {"ok": false, "reason": "The prediction contains no scheduled impulse."}


## Advisory viewer values. A caller can replace every value, including
## the interval and sample count. Numerical steps are independent.
static func defaults(path: Forecast) -> Dictionary:
	var first := departure(path)
	var start: float = first.get("time_s", 0.0)
	var last := path.end_s if _valid(path) else 0.0
	if first.ok:
		for i in range(first.leg + 1, path.legs.size()):
			var after: Dictionary = path.legs[i]
			if after.start_s > start and _edge(path.legs[i - 1], after) in ["impulse", "ignition"]:
				last = after.start_s
				break
	return {"start_s": start, "duration_s": last - start, "samples": 129,
		"position_tolerance_m": 0.01, "velocity_tolerance_mps": 1e-5, "time_tolerance_s": 1e-5,
		"forward_mps": 0.0, "outward_mps": 0.0, "normal_mps": 0.0}


# A speed edit is tangent to the actual trajectory. Resolve the remaining
# two components perpendicular to that tangent, preserving handedness.
static func _basis(position: Array, velocity: Array) -> Dictionary:
	var axes := G.axes(position, velocity)
	if F.norm(velocity):
		axes.forward = G.unit(velocity)
		axes.outward = G.unit(F.cross(axes.forward, axes.normal))
	return axes


static func _failure(tag: String, reason: String) -> Dictionary:
	return {"ok": false, "status": tag, "reason": reason, "cancelled": tag == "cancelled",
		"points": [], "approaches": [], "first_approaches": [], "first_approach": {}, "closest": {},
		"contact": {}, "warnings": [], "warning_codes": []}


static func _stop(cancel: Callable) -> bool:
	return cancel.is_valid() and cancel.call()


static func _cancelled() -> Dictionary:
	return _failure("cancelled", "Coast comparison cancelled.")


static func sample(frames: Frames.Context, path: Forecast, primary_key: Variant, target_key: Variant,
		settings: Dictionary, cancel := Callable()) -> Dictionary:
	if not frames or not frames.has(primary_key) or not frames.has(target_key) \
			or (cancel.is_valid() and cancel.get_argument_count() != 0):
		return _failure("invalid", "Choose the starting primary and a target in the same system edition.")
	if _stop(cancel):
		return _cancelled()
	if not _valid(path):
		return _failure("unavailable", "A solved flight forecast is required.")
	var published := path.initial_key()
	if not frames.has(published) or published.body_id != path.primary:
		return _failure("invalid", "The published prediction has no matching primary in this edition.")
	if path.primary != primary_key.body_id or (path is Frozen and path.caller_key and
			(not frames.has(path.caller_key) or path.caller_key.body_id != path.primary)):
		return _failure("invalid", "The initial prediction frame or edition has changed.")
	var request := defaults(path).merged(settings, true)
	for key in ["start_s", "duration_s", "position_tolerance_m", "velocity_tolerance_mps", "time_tolerance_s",
			"forward_mps", "outward_mps", "normal_mps"]:
		if not F.number(request[key]):
			return _failure("invalid", "Use finite times, tolerances and velocity changes.")
	var start: float = request.start_s
	var duration: float = request.duration_s
	if not F.whole(request.samples) or request.samples < 0 or duration < 0.0 or start < 0.0 \
			or not is_finite(path.world_s + (start + duration)):
		return _failure("invalid", "Choose a nonnegative start, span and whole sample count.")
	if start > path.end_s:
		return _failure("unavailable", "Choose a starting instant within the flight forecast.")
	if duration and start + duration == start:
		return _failure("precision", "The forecast clock cannot distinguish the requested endpoints.")
	var boundaries := {}
	var index := 0
	for i in path.legs.size():
		if _stop(cancel):
			return _cancelled()
		var leg: Dictionary = path.legs[i]
		var body := frames.body(frames.key(leg.primary))
		# Forecast solves its named arcs with System's own gravity. A
		# later edition may deliberately reuse a name or surface radius.
		var solved: Dictionary = Forecast.System.BODIES.get(leg.primary, {})
		if not body or leg.coast.radius_m != body.radius_m or (solved and solved.mu != body.mu):
			return _failure("invalid", "The forecast and the supplied frames disagree on a flight primary.")
		if leg.start_s <= start:
			index = i
		# Subtracting the selected start and adding it back can land
		# one ulp before a burn. Retain the exact source stamp as well.
		var delay: float = leg.start_s - start
		if i and delay >= 0.0 and delay <= duration:
			boundaries[delay] = {"time_s": leg.start_s, "kind": _edge(path.legs[i - 1], leg)}
	var end := path.end_s - start
	if end <= duration and not boundaries.has(end):
		boundaries[end] = {"time_s": path.end_s, "kind": ""}
	var requested_last: float = boundaries[duration].time_s if boundaries.has(duration) else start + duration
	var active: Dictionary = path.legs[index]
	var initial := path.at(start)
	if not initial or active.coast.kind == "Grounded":
		return _failure("unavailable", "Choose an airborne state with a solved trajectory.")
	var primary := frames.key(active.primary)
	var frame: Variant = request.get("frame_key", primary)
	var target := frames.key(target_key.body_id)
	var bodies: Variant = request.get("perturber_keys", [] if primary == target else [target])
	if not frames.has(frame) or not bodies is Array or (target != primary and not bodies.any(
			func(item): return frames.has(item) and item.body_id == target.body_id)):
		return _failure("invalid", "Choose a frame in this edition and include the observed target in the comparison.")
	var axes := _basis(initial.position_m, initial.velocity_mps)
	var adjustment := G.vector(axes, request)
	var state := {"position_m": initial.position_m, "velocity_mps": F.add(initial.velocity_mps, adjustment)}
	var times := {0.0: true}
	times[duration] = true
	for t in boundaries:
		times[t] = true
	var n := int(request.samples)
	for i in range(1, n - 1):
		if _stop(cancel):
			return _cancelled()
		times[duration * (i / float(n - 1))] = true
	var sorted := times.keys()
	sorted.sort()
	var result := Restricted.compare(frames, primary, bodies, path.world_s, state, sorted,
		request.position_tolerance_m, request.velocity_tolerance_mps, request.time_tolerance_s, cancel, start, target)
	if not result.ok and result.status not in ["collision", "unresolved"]:
		return _failure(result.status, result.reason)
	var plot := Plot.new(frames, path, frames.key(frame.body_id), target, cancel)
	result.merge({"start_s": start, "requested_last_s": requested_last, "forecast_end_s": path.end_s,
		"initial_key": frames.key(primary_key.body_id), "axes": axes, "adjustment_mps": adjustment,
		"starts_in_firing": active.coast.kind == "Firing", "samples": n})
	if not plot.complete(result, boundaries):
		if plot.cancelled:
			return _cancelled()
		return _failure("unavailable", "A required frame or prediction sample is unavailable.")
	return result
