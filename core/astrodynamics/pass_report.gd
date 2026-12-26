extends RefCounted
## Detached map observations. The physical search sees the full common
## interval. Plot sampling happens afterwards and never decides a pass.
const Motion = preload("res://core/astrodynamics/relative_frames.gd")
const BodyArc = preload("res://core/astrodynamics/pass_arc.gd")
const Frames = Motion.Frames
const Forecast = Motion.Forecast
const F = Frames.F


static func _failure(status: String, reason: String) -> Dictionary:
	return {"ok": false, "status": status, "reason": reason, "cancelled": status == "cancelled",
		"points": [], "events": [], "closest": {}, "farthest": {}, "extrema": [], "stationary": [],
		"unresolved": []}


static func _ready(frames: Frames.Context, path: Forecast, key: Variant) -> bool:
	if not path or not path.legs or not frames.has(key) or not frames.has(path.initial_key()) \
			or path.primary != key.body_id or not is_finite(path.world_s):
		return false
	var start := 0.0
	for leg in path.legs:
		if not leg is Dictionary or not leg.get("primary") is String or not frames.key(leg.primary) \
				or not leg.get("coast") is Forecast.Coast or not F.number(leg.get("duration_s")) \
				or not F.number(leg.get("finish_s")) or leg.get("start_s") != start or leg.finish_s < start:
			return false
		start = leg.finish_s
	return start == path.end_s and path.legs.front().primary == path.primary


## A target without a peer forecast is a body. With a peer, target_key
## identifies its primary at peer_offset_s, relative to path.world_s.
static func sample(frames: Frames.Context, path: Forecast, primary_key: Variant, target_key: Variant,
		peer: Forecast, peer_offset_s: float, first_s: float, last_s: float, time_tolerance_s: float,
		distance_tolerance_m: float, plot_samples: int, cancel := Callable()) -> Dictionary:
	if not frames or not frames.ok or not frames.has(primary_key) or not frames.has(target_key) \
			or not is_finite(first_s) or not is_finite(last_s) or last_s < first_s or not is_finite(peer_offset_s) \
			or not is_finite(time_tolerance_s) or not is_finite(distance_tolerance_m) \
			or time_tolerance_s <= 0.0 or distance_tolerance_m <= 0.0 or plot_samples < 0 \
			or (cancel.is_valid() and cancel.get_argument_count() != 0):
		return _failure("invalid", "Check the system edition, observation interval and sampling precision.")
	var plot := Plot.new()
	plot.cancel = cancel
	if plot.stopped():
		return _failure("cancelled", "Pass report cancelled.")
	if not _ready(frames, path, primary_key) or (peer and not _ready(frames, peer, target_key)):
		return _failure("unavailable", "A forecast is missing or its physical legs disagree with the declared primary.")
	plot.motion = Motion.new(frames, path.world_s)
	plot.source = plot.motion.forecast(path, primary_key, 0.0)
	plot.target = plot.motion.forecast(peer, target_key, peer_offset_s) if peer else plot.motion.body(target_key)
	if not plot.source or not plot.target:
		return _failure("unavailable", "The requested trajectories have no usable motion envelope.")
	plot.first = maxf(first_s, maxf(plot.source.first_s, plot.target.first_s))
	plot.last = minf(last_s, minf(plot.source.last_s, plot.target.last_s))
	if plot.last < plot.first:
		return _failure("no_overlap", "The two trajectories have no shared coverage in this interval.")
	var result := plot.search(time_tolerance_s, distance_tolerance_m)
	if not result.ok:
		return _failure("cancelled" if result.cancelled else "unavailable", result.reason)
	plot.boundaries(frames, path, 0.0, "source")
	if peer:
		plot.boundaries(frames, peer, peer_offset_s, "target")
	if not plot.fill(result, plot_samples, time_tolerance_s, distance_tolerance_m):
		if plot.cancelled:
			return _failure("cancelled", "Pass report cancelled.")
		return _failure("unavailable", "A chart point is missing within the shared interval.")
	result.merge({"status": "ok", "points": plot.points, "events": plot.events, "origin_s": path.world_s,
		"primary_key": frames.key(primary_key.body_id), "target_key": frames.key(target_key.body_id),
		"target_kind": "vessel" if peer else "body", "date_origin": frames.date_origin,
		"clipped": plot.first != first_s or plot.last != last_s})
	return result


# Build one ordered row per distinct double-precision offset. A maneuver,
# extremum and plot sample can occupy that same instant.
class Plot:
	var motion: Motion
	var source: Motion.Track
	var target: Motion.Track
	var first: float
	var last: float
	var cancel: Callable
	var cancelled := false
	var points := []
	var events := []
	var _marks := {}

	func stopped() -> bool:
		if not cancelled and cancel.is_valid():
			cancelled = cancel.call()
		return cancelled

	func search(dt: float, dx: float) -> Dictionary:
		if not target.pieces[0].is_body:
			return motion.extrema(source, target, first, last, dt, dx, cancel)
		var searcher := Motion.Search.new(first, last, dt, dx, cancel)
		var t := first
		while true:
			var piece := source.pieces[source.index_at(t)]
			var end := minf(last, piece.last_s)
			if end < t or (end == t and t < last):
				return Motion.Search.failure("Missing motion within the observation interval.")
			var arc := BodyArc.new(source.context, source.epoch_s, piece, target.pieces[0])
			searcher.include(arc, t, end)
			if searcher.reason or t == last:
				break
			t = end
		return searcher.result()

	func mark(t: float) -> Dictionary:
		if not _marks.has(t):
			_marks[t] = {"boundaries": [], "until_s": t}
		return _marks[t]

	func boundaries(frames: Frames.Context, path: Forecast, offset: float, owner: String) -> void:
		for i in range(1, path.legs.size()):
			if stopped():
				return
			var before: Dictionary = path.legs[i - 1]
			var after: Dictionary = path.legs[i]
			var t: float = offset + after.start_s
			if first <= t and t <= last:
				var kind := "impulse"
				if before.primary != after.primary:
					kind = "transition"
				elif after.coast.kind == "Firing":
					kind = "ignition"
				elif before.coast.kind == "Firing":
					kind = "cutoff"
				var body := target.pieces[0]
				if kind == "impulse" and body.is_body and body.key.body_id == before.primary and first < t and t < last:
					var turn := BodyArc.impulse_turn(before, after, frames.body(body.key).mu)
					if turn:
						mark(t).kind = turn
						mark(t).interior = true
				mark(t).boundaries.append({"owner": owner, "kind": kind, "from_key": frames.key(before.primary),
					"to_key": frames.key(after.primary)})

	func _windows(result: Dictionary, dt: float, dx: float) -> bool:
		# A terminal search cell can contain a sign reversal bracketed
		# within both requested tolerances. Retain all original bounds
		# while keeping wider and directionless windows visibly separate.
		var uncertain := []
		var i := 0
		for window in result.unresolved:
			if stopped():
				return false
			while i < result.extrema.size() and result.extrema[i].time_s < window.first_s:
				i += 1
			var turn: bool = i < result.extrema.size() and result.extrema[i].time_s <= window.last_s
			var isolated: bool = turn and (i + 1 == result.extrema.size() or result.extrema[i + 1].time_s > window.last_s)
			if isolated and window.variation_m <= dx:
				var when: float = result.extrema[i].time_s
				if maxf(when - window.first_s, window.last_s - when) <= dt:
					continue
			uncertain.append(window)
			var start := mark(window.first_s)
			start.until_s = window.last_s
			start.unresolved = true
			mark(window.last_s)
			while i < result.extrema.size() and result.extrema[i].time_s <= window.last_s:
				var item := mark(result.extrema[i].time_s)
				item.unresolved = true
				item.until_s = window.last_s
				i += 1
		result.windows = result.unresolved
		result.unresolved = uncertain
		return true

	func _tag(row: Dictionary, info: Dictionary, dx: float) -> String:
		if info.has("stationary_until_s"):
			return "stationary"
		if info.get("unresolved", false):
			return "unresolved"
		if row.endpoint:
			return "endpoint"
		if row.interior:
			if row.uncertainty_m > dx:
				return "estimate"
			return "pass" if row.kind == "minimum" else "peak"
		if info.get("estimate", false):
			return "estimate"
		return "boundary" if row.boundaries else "sample"

	func fill(result: Dictionary, n: int, dt: float, dx: float) -> bool:
		mark(first)
		mark(last)
		for edge in [result.closest, result.farthest]:
			mark(edge.time_s).estimate = true
		for event in result.extrema:
			if stopped():
				return false
			var turn := mark(event.time_s)
			turn.interior = true
			turn.kind = event.kind
		for level in result.stationary:
			if stopped():
				return false
			var interval := mark(level.time_s)
			interval.stationary_until_s = level.stationary_until_s
			interval.until_s = level.stationary_until_s
			interval.kind = level.kind
			mark(level.stationary_until_s)
		if not _windows(result, dt, dx):
			return false
		if first < last:
			for i in range(1, n - 1):
				if stopped():
					return false
				mark(first + (last - first) * (i / float(n - 1)))
		var times := _marks.keys()
		times.sort()
		for t in times:
			if stopped():
				return false
			var row := motion.read(source, target, t)
			if not row:
				return false
			var info: Dictionary = _marks[t]
			row.merge(info, true)
			row.endpoint = t == first or t == last
			row.tag = _tag(row, info, dx)
			row.verified_pass = row.tag == "pass"
			row.estimate = row.tag == "estimate"
			row.unresolved = row.tag == "unresolved"
			points.append(row)
			if row.tag != "sample":
				events.append(row)
			_marks[t] = row
		result.closest = _marks[result.closest.time_s]
		result.farthest = _marks[result.farthest.time_s]
		result.extrema = points.filter(func(p): return p.interior)
		result.stationary = result.stationary.map(func(item): return _marks[item.time_s])
		return not stopped()
