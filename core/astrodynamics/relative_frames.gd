extends RefCounted
## Frame-aware observations and pass times relative to one shared epoch.
## Durations are expressed in seconds, independently of plot tessellation.
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
const Arc = preload("res://core/astrodynamics/relative_arc.gd")
const Search = preload("res://core/astrodynamics/range_extrema.gd")
const Forecast = Arc.Relative.Forecast
const F = Frames.F


class Track:
	var context: Frames.Context
	var epoch_s: float
	var first_s := -INF
	var last_s := INF
	var pieces: Array[Arc.Piece] = []

	func _init(frames: Frames.Context, epoch: float) -> void:
		context = frames
		epoch_s = epoch

	# A maneuver publishes its outgoing velocity at the instant of the
	# impulse. During a search each side uses its own smooth piece.
	func index_at(t: float) -> int:
		var lo := 0
		var hi := pieces.size()
		while lo + 1 < hi:
			var mid := (lo + hi) >> 1
			if pieces[mid].first_s <= t:
				lo = mid
			else:
				hi = mid
		return lo


var _frames: Frames.Context
var _epoch_s: float


func _init(context: Frames.Context, epoch_s: float) -> void:
	_frames = context
	_epoch_s = epoch_s


func _known(key: Variant) -> bool:
	return _frames and _frames.has(key) and is_finite(_epoch_s)


func body(key: Variant) -> Track:
	if not _known(key):
		return null
	var piece := Arc.Piece.new()
	piece.key = _frames.key(key.body_id)
	piece.is_body = true
	piece.polynomial = true
	piece.first_s = -INF
	piece.last_s = INF
	var track := Track.new(_frames, _epoch_s)
	track.pieces.append(piece)
	return track


## The sampler evaluates a local position and velocity at (epoch_s, t).
## The caller bounds local acceleration over the whole supplied interval.
func vessel(primary: Variant, first_s: float, last_s: float, split_local: Callable,
		acceleration_mps2: float, uncertainty_m := 0.0) -> Track:
	if not _known(primary) or not is_finite(_epoch_s + first_s) or not is_finite(_epoch_s + last_s) \
			or last_s < first_s or not split_local.is_valid() or split_local.get_argument_count() != 2 \
			or not is_finite(acceleration_mps2) or acceleration_mps2 < 0.0 \
			or not is_finite(uncertainty_m) or uncertainty_m < 0.0:
		return null
	var piece := Arc.Piece.new()
	piece.key = _frames.key(primary.body_id)
	piece.first_s = first_s
	piece.last_s = last_s
	piece.split_local = split_local
	if split_local.get_object() is RefCounted:
		piece.provider = split_local.get_object()
	piece.acceleration_mps2 = acceleration_mps2
	piece.uncertainty_m = uncertainty_m
	piece.polynomial = acceleration_mps2 == 0.0
	piece.fourth_mps4 = 0.0 if piece.polynomial else INF
	var track := Track.new(_frames, _epoch_s)
	track.first_s = first_s
	track.last_s = last_s
	track.pieces.append(piece)
	return track


func _accept(track: Track) -> bool:
	return track and track.context == _frames and track.epoch_s == _epoch_s and not track.pieces.is_empty()


func read(observer: Track, target: Track, t: float) -> Dictionary:
	if not _accept(observer) or not _accept(target) or not is_finite(t) \
			or t < maxf(observer.first_s, target.first_s) or t > minf(observer.last_s, target.last_s):
		return {}
	var a := observer.pieces[observer.index_at(t)]
	var b := target.pieces[target.index_at(t)]
	if not _known(a.key) or not _known(b.key):
		return {}
	return Arc.new(_frames, _epoch_s, a, b).sample(t)


## Use the native states of the physical legs. An explicit offset carries
## sub-tick start differences even when world_s has rounded to the epoch.
func forecast(path: Forecast, initial_primary: Variant, start_s: Variant = null) -> Track:
	if not path or not path.legs or not _known(initial_primary) or not _known(path.initial_key()) \
			or path.primary != initial_primary.body_id:
		return null
	var lag: Variant = path.world_s - _epoch_s if start_s == null else start_s
	if not F.number(lag) or not is_finite(_epoch_s + lag) or not is_finite(_epoch_s + lag + path.end_s):
		return null
	var track := Track.new(_frames, _epoch_s)
	track.first_s = lag
	track.last_s = lag + path.end_s
	for leg in path.legs:
		var key := _frames.key(leg.primary)
		if not key or not _append(track, key, leg.coast, lag + leg.start_s, lag + leg.finish_s, leg.duration_s):
			return null
	return track


## One independently propagated arc begins at first_s. The caller uses
## the identified primary's gravitational parameter to solve its motion.
func coast(primary: Variant, curve: Arc.Coast, first_s: float, last_s: float) -> Track:
	if not _known(primary) or not curve or not is_finite(_epoch_s + first_s) or not is_finite(_epoch_s + last_s):
		return null
	var track := Track.new(_frames, _epoch_s)
	track.first_s = first_s
	track.last_s = last_s
	var key := _frames.key(primary.body_id)
	return track if _append(track, key, curve, first_s, last_s, last_s - first_s) else null


func _piece(key: Dictionary, curve: Arc.Coast, first: float, last: float, duration: float) -> Arc.Piece:
	var piece := Arc.Piece.new()
	piece.key = key
	piece.coast = curve
	piece.start_s = first
	piece.duration_s = duration
	piece.first_s = first
	piece.last_s = last
	return piece


func _append(track: Track, key: Dictionary, curve: Arc.Coast, first: float, last: float, duration: float) -> bool:
	if not curve or not curve.kind or not is_finite(duration) or duration < 0.0 or last < first \
			or (duration > 0.0 and first == last) or (duration and duration > curve.horizon(duration)):
		return false
	if curve.kind == "Firing" and last > first:
		var start := first
		var knots: Array = curve.intervals()
		for i in knots.size():
			var stop := last if i == knots.size() - 1 else minf(last, first + knots[i].end_s)
			if stop <= start:
				return false
			var fired := _piece(key, curve, first, stop, duration)
			fired.first_s = start
			fired.acceleration_mps2 = knots[i].acceleration_mps2
			fired.polynomial = true
			track.pieces.append(fired)
			if stop == last:
				return true
			start = stop
		return false
	var piece := _piece(key, curve, first, last, duration)
	if curve.kind == "Linear" or first == last:
		piece.polynomial = true
	else:
		var mu: float = _frames.body(key).mu
		if not mu or curve.peri_m == null:
			return false
		var near := curve.radius_m + float(curve.peri_m)
		if curve.solid:
			near = maxf(near, curve.radius_m)
		if near <= 0.0:
			# A radial trajectory is concave up to contact.
			var end := curve.at(duration)
			if not end:
				return false
			near = minf(F.norm(curve.initial.position_m), F.norm(end.position_m))
		if near <= 0.0:
			return false
		piece.acceleration_mps2 = mu / near ** 2
		piece.fourth_mps4 = Arc.Relative.Powered.conic_fourth(curve.initial, near, mu)
		piece.orbit = {"coast": curve, "radius": near, "mu": mu, "normal": curve.normal}
		if curve.period_s != null and curve.events.has("PE"):
			piece.orbit.peri_s = first + curve.events.PE.time_s
	track.pieces.append(piece)
	return true


## Search the closed common interval in this clock. Empty overlaps and
## incomplete bounds are distinct from a pass whose closest point is an
## endpoint. Only physical leg boundaries or measured knots split arcs.
func extrema(observer: Track, target: Track, first_s: float, last_s: float, time_tolerance_s: float,
		distance_tolerance_m: float, cancel := Callable()) -> Dictionary:
	if not _accept(observer) or not _accept(target) or not is_finite(first_s) or not is_finite(last_s) \
			or not is_finite(time_tolerance_s) or time_tolerance_s <= 0.0 \
			or not is_finite(distance_tolerance_m) or distance_tolerance_m <= 0.0:
		return Search.failure("Supply tracks on this clock and positive finite search tolerances.")
	var first := maxf(first_s, maxf(observer.first_s, target.first_s))
	var last := minf(last_s, minf(observer.last_s, target.last_s))
	if last < first or not is_finite(last - first):
		return Search.failure("No finite common interval.")
	var search := Search.new(first, last, time_tolerance_s, distance_tolerance_m, cancel)
	var t := first
	while true:
		var a := observer.pieces[observer.index_at(t)]
		var b := target.pieces[target.index_at(t)]
		if not _known(a.key) or not _known(b.key):
			return Search.failure("Unknown primary in a relative track.")
		var end := minf(last, minf(a.last_s, b.last_s))
		if end < t or (end == t and t != last):
			return Search.failure("A physical piece does not cover the requested interval.")
		search.include(Arc.new(_frames, _epoch_s, a, b), t, end)
		if search.reason or t == last:
			break
		t = end
	return search.result()


func closest(observer: Track, target: Track, first_s: float, last_s: float, time_tolerance_s: float,
		distance_tolerance_m: float, cancel := Callable()) -> Dictionary:
	return extrema(observer, target, first_s, last_s, time_tolerance_s, distance_tolerance_m, cancel).closest
