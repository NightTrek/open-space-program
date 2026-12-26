extends RefCounted
## Publish the same epoch in the display frame and relative to the body
## of interest. Form small range vectors without going through a distant
## plotting origin. Neither the chart density nor the chosen frame feeds
## back into the integration.
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
const F = Frames.F

var cancelled := false
var _frames: Frames.Context
var _path: Forecast
var _frame: Dictionary
var _target: Dictionary
var _radius: float
var _cancel: Callable
var _warnings := []
var _codes := []


func _init(frames: Frames.Context, path: Forecast, frame: Dictionary, target: Dictionary, cancel: Callable) -> void:
	_frames = frames
	_path = path
	_frame = frame
	_target = target
	_radius = frames.body(target).radius_m
	_cancel = cancel


func _stopped() -> bool:
	if not cancelled and _cancel.is_valid():
		cancelled = _cancel.call()
	return cancelled


func _motion(point: Dictionary, relative: Dictionary) -> Dictionary:
	var distance := F.norm(relative.position_m)
	var speed := F.norm(relative.velocity_mps)
	var closure := -F.dot(relative.position_m, relative.velocity_mps) / distance if distance else 0.0
	if not is_finite(distance + speed + absf(closure)):
		return {}
	point.merge({"relative_position_m": relative.position_m, "relative_velocity_mps": relative.velocity_mps,
		"speed_mps": F.norm(point.velocity_mps), "relative_speed_mps": speed, "distance_m": distance,
		"altitude_m": distance - _radius, "closure_mps": closure})
	return point


func _channel(state: Dictionary, source: Dictionary, t: float) -> Dictionary:
	var chart := _frames.convert(state.position_m, state.velocity_mps, source, _frame, _path.world_s, t)
	var relative := _frames.convert(state.position_m, state.velocity_mps, source, _target, _path.world_s, t)
	if not chart or not relative:
		return {}
	if state.has("remainder_m"):
		chart.position_m = F.add(chart.position_m, state.remainder_m)
		relative.position_m = F.add(relative.position_m, state.remainder_m)
	chart.primary_key = source
	return _motion(chart, relative)


func _reading(raw: Dictionary, primary: Dictionary, t: float, nearest: Dictionary) -> Dictionary:
	var body := _frames.state(_target, _frame, _path.world_s, t)
	var reference := _channel(raw.two_body, primary, t)
	if not body or not reference:
		return {}
	# Add the independently integrated correction after translating
	# the two-body solution to each frame. At the measured minimum retain
	# the original range vector used to determine the event.
	var relative := {"position_m": F.add(reference.relative_position_m, raw.delta_position_m),
		"velocity_mps": F.add(reference.relative_velocity_mps, raw.delta_velocity_mps)}
	if raw.time_s == nearest.time_s:
		relative = nearest
	var point := raw.duplicate()
	point.position_m = F.add(reference.position_m, point.delta_position_m)
	point.velocity_mps = F.add(reference.velocity_mps, point.delta_velocity_mps)
	if not _motion(point, relative):
		return {}
	point.two_body = reference
	point.forecast = {}
	point.primary_key = primary
	point.target_position_m = body.position_m
	point.target_velocity_mps = body.velocity_mps
	point.target_radius_m = _radius
	point.elapsed_s = raw.time_s
	point.time_s = t
	point.epoch_s = _path.world_s + t
	if t <= _path.end_s:
		var native := _path.at(t)
		if not native:
			return {}
		var original := _channel(native, _frames.key(native.primary), t)
		if not original:
			return {}
		point.forecast = original
		point.forecast_separation_m = F.norm(F.add(point.relative_position_m, original.relative_position_m, -1.0))
		point.forecast_velocity_difference_mps = F.norm(F.add(point.relative_velocity_mps,
			original.relative_velocity_mps, -1.0))
	return point


func _warn(code: String, message: String) -> void:
	if code not in _codes:
		_codes.append(code)
		_warnings.append(message)


func _diagnostics(result: Dictionary, boundaries: Dictionary) -> bool:
	if result.starts_in_firing:
		_warn("firing", "Coasting from a measured firing omits its remaining thrust.")
	for t in boundaries:
		if t > result.duration_s:
			continue
		if boundaries[t].kind == "transition":
			_warn("transition", "The flight changes primary. This comparison keeps its starting primary.")
		elif t > 0.0 and boundaries[t].kind in ["ignition", "impulse"]:
			_warn("command", "Later burns affect only the original flight forecast.")
	if result.last_s > _path.end_s:
		_warn("coverage", "The original flight forecast ends before this coast.")
	if not result.estimated_within_tolerance:
		_warn("accuracy", "The accumulated error estimate exceeds the local request.")
	if not result.bounded_motion:
		_warn("unbounded", "Some body motion lacks bounds. Surface checks are estimates.")
	var pending := [_frames.root()]
	var omitted := []
	while pending:
		if _stopped():
			return false
		var key: Dictionary = pending.pop_back()
		pending.append_array(_frames.children(key))
		if key != result.primary_key and key not in result.perturber_keys and _frames.body(key).mu:
			omitted.append(key)
	if omitted:
		_warn("gravity", "Gravity omits " + ", ".join(omitted.map(func(k): return k.body_id)) + ".")
	_warn("model", "Diagnostic coast only. Thrust, drag and terrain are omitted.")
	result.omitted_keys = omitted
	result.warnings = _warnings
	result.warning_codes = _codes
	return true


func complete(result: Dictionary, boundaries: Dictionary) -> bool:
	var by_time := {}
	for point in result.points:
		by_time[point.time_s] = point
	var nearest := {}
	var records: Array = result.approaches.duplicate()
	if result.contact:
		# An analytic or initial surface event can also be the primary's
		# nearest record. Translate each distinct dictionary only once.
		if not records.any(func(item): return is_same(item, result.contact)):
			records.append(result.contact)
	for item in records:
		by_time[item.time_s] = item.point
		if item.body_key == _target:
			nearest = item
	if not nearest:
		return false
	result.first_approach = {}
	for item in result.first_approaches:
		if item.body_key == _target:
			result.first_approach = item
		if not records.any(func(record): return is_same(record, item)):
			records.append(item)
			by_time[item.time_s] = item.point
	var times := by_time.keys()
	times.sort()
	var points := []
	for elapsed in times:
		if _stopped():
			return false
		var edge: Dictionary = boundaries.get(elapsed, {})
		var t: float = edge.get("time_s", result.start_s + elapsed)
		var first: Dictionary = result.first_approach
		var witness := first if first and first.time_s == elapsed else nearest
		var reading := _reading(by_time[elapsed], result.primary_key, t, witness)
		if not reading:
			return false
		reading.boundary = edge.get("kind", "")
		points.append(reading)
		by_time[elapsed] = reading
	for item in records:
		item.point = by_time[item.time_s]
		item.elapsed_s = item.time_s
		item.time_s = item.point.time_s
		item.epoch_s = item.point.epoch_s
		item.relative_speed_mps = item.speed_mps
		for field in ["bounded_motion", "estimated_within_tolerance", "max_local_m", "max_local_mps"]:
			item[field] = result[field]
	result.duration_s = result.last_s
	result.last_s = points.back().time_s
	result.points = points
	result.closest = nearest
	result.frame_key = _frame
	result.target_key = _target
	result.target_radius_m = _radius
	return _diagnostics(result, boundaries)
