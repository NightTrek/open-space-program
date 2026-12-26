extends RefCounted
## Detached scalar targeting for the optional gravity study. A solution
## reproduces the first observed interior minimum at the requested body.
## It says nothing about later hazards, propellant or the live flight.
const Chart = preload("res://core/astrodynamics/coast_comparison.gd")
const Intervals = preload("res://core/astrodynamics/aim_intervals.gd")
const Forecast = Chart.Forecast
const Frames = Chart.Frames
const F = Chart.F
const EPS = Forecast.Coast.Universal.EPS


## Candidate speeds replace just the chosen component of settings. Keep
## the caller's frozen forecast, body selection, split epoch and numerical
## tolerances throughout. Call progress once for each distinct trial.
static func solve(frames: Frames.Context, path: Forecast, primary_key: Variant, target_key: Variant,
		settings: Dictionary, request: Dictionary, cancel := Callable(), progress := Callable()) -> Dictionary:
	var job := Study.new()
	if (cancel.is_valid() and cancel.get_argument_count() != 0) \
			or (progress.is_valid() and progress.get_argument_count() != 1):
		return job.finish("invalid_request", "Expected cancel() and progress(trial).")
	if not request.get("axis") in ["forward", "outward", "normal"] or not F.whole(request.get("intervals")) \
			or request.intervals < 1:
		return job.finish("invalid_request", "Select an axis and a positive whole number of intervals.")
	for key in ["lower_mps", "upper_mps", "target_altitude_m", "altitude_tolerance_m", "speed_tolerance_mps"]:
		if not F.number(request.get(key)):
			return job.finish("invalid_request", "Use finite speeds, altitude and tolerances.")
	if request.target_altitude_m < 0.0 or request.altitude_tolerance_m <= 0.0 \
			or request.speed_tolerance_mps <= 0.0 or request.lower_mps > request.upper_mps \
			or not is_finite(float(request.upper_mps) - float(request.lower_mps)):
		return job.finish("invalid_request", "Use ordered speeds, nonnegative altitude and positive tolerances.")
	if not frames or not frames.has(primary_key) or not frames.has(target_key):
		return job.finish("invalid_comparison", "Choose a primary and target in the same edition.")
	job.cancel = cancel
	job.progress = progress
	if job.stopped():
		return job.finish("cancelled", "Aim cancelled.")
	job.path = Chart.snapshot(path, primary_key)
	if not job.path:
		return job.finish("invalid_comparison", "A solved flight forecast is required.")
	job.frames = frames
	job.primary = primary_key.duplicate()
	job.target = target_key.duplicate()
	job.request = request.duplicate(true)
	job.component = request.axis + "_mps"
	job.settings = Chart.defaults(job.path).merged(settings.duplicate(true), true)
	if F.number(job.settings.start_s) and job.settings.start_s > job.path.end_s:
		return job.finish("invalid_comparison", "Choose a starting instant within the flight forecast.")
	if not F.number(job.settings[job.component]) or not F.whole(job.settings.samples) or job.settings.samples < 0:
		return job.finish("invalid_comparison", "Use a finite starting offset and a nonnegative whole sample count.")
	return job.run()


class Study:
	var path: Forecast
	var frames: Frames.Context
	var primary: Dictionary
	var target: Dictionary
	var settings: Dictionary
	var request: Dictionary
	var component: String
	var cancel: Callable
	var progress: Callable
	var _cache := {}
	var _trials := []
	var _solutions := []
	var _unresolved := 0
	var _unavailable := 0
	var _forces := 0
	var _failure := ""
	var _reason := ""
	var _intervals := Intervals.new()

	func stopped() -> bool:
		if not _failure and cancel.is_valid() and cancel.call():
			_failure = "cancelled"
			_reason = "Aim cancelled."
		return not _failure.is_empty()

	func finish(status: String, reason: String) -> Dictionary:
		var discard := status == "cancelled"
		return {"ok": status == "solved", "status": status, "reason": reason, "cancelled": discard,
			"solutions": [], "selected": {}, "settings": {}, "comparison": {}, "trials": [] if discard else _trials,
			"unresolved": _unresolved, "unresolved_intervals": _intervals.unresolved_intervals,
			"evaluations": _trials.size(), "force_evaluations": _forces}

	func _compare(options: Dictionary) -> Dictionary:
		var report := Chart.sample(frames, path, primary, target, options, cancel)
		_forces += report.get("evaluations", 0)
		# A velocity can exhaust a provider's coverage while a shorter
		# sibling trajectory contains a usable observation and contact.
		if report.status == "unavailable":
			_unavailable += 1
		if report.cancelled or report.status == "invalid":
			_failure = "cancelled" if report.cancelled else "invalid_comparison"
			_reason = report.reason
		return report

	func _classify(offset: float, report: Dictionary) -> Dictionary:
		var trial := {"offset_mps": offset, "status": "unresolved", "reason": report.reason, "matched": false}
		var event: Dictionary = report.first_approach
		if not event:
			var witness: Dictionary = report.contact if report.contact else report.closest
			if witness:
				trial.merge({"body_key": witness.body_key, "time_s": witness.time_s, "elapsed_s": witness.elapsed_s})
			if report.status == "collision":
				trial.status = "contact"
			elif report.ok and not report.bounded_motion:
				trial.reason = "Body motion lacks bounds for this approach."
			elif report.ok:
				trial.status = "endpoint"
				trial.reason = "No interior approach was measured before the coast ended."
			return trial
		trial.merge({"body_key": event.body_key, "time_s": event.time_s, "elapsed_s": event.elapsed_s,
			"later_contact": report.status == "collision", "later_status": report.status})
		if event.kind != "minimum" or event.elapsed_s <= 0.0 or event.elapsed_s >= report.duration_s:
			trial.reason = "The observation does not resolve an interior minimum."
			return trial
		if not event.bounded_motion or event.ephemeris_uncertainty_m == null:
			trial.reason = "Body motion lacks bounds for this approach."
			return trial
		# The mesh difference estimates accumulated trajectory error.
		# Allow separately for the time bracket and ephemeris uncertainty.
		# This estimate does not bound modelling error or hidden reversals.
		# A small difference of two distant coordinates can retain the
		# rounding error of both original positions.
		var scale_m: float = event.distance_m + report.target_radius_m + 2.0 * event.origin_distance_m
		var uncertainty: float = event.error_estimate_m + event.ephemeris_uncertainty_m \
				+ event.speed_mps * event.bracket_s + 32.0 * EPS * scale_m
		var residual: float = event.altitude_m - float(request.target_altitude_m)
		var matched: bool = absf(residual) + uncertainty <= request.altitude_tolerance_m
		if not is_finite(uncertainty + absf(residual)) or event.bracket_s > settings.time_tolerance_s \
				or (event.altitude_m <= uncertainty and report.target_radius_m > 0.0) \
				or (not matched and absf(residual) <= uncertainty):
			trial.reason = "The numerical estimate cannot resolve this clearance."
			return trial
		trial.status = "pass"
		trial.reason = report.reason if report.contact else ""
		trial.matched = matched
		trial.merge({"altitude_m": event.altitude_m, "residual_m": residual, "uncertainty_m": uncertainty,
			"bracket_s": event.bracket_s, "estimated_within_tolerance": event.estimated_within_tolerance})
		return trial

	func _probe(offset: float) -> Dictionary:
		if stopped():
			return {}
		if _cache.has(offset):
			return _cache[offset]
		var options := settings.duplicate()
		options.samples = 2
		options[component] = offset
		var report := _compare(options)
		if stopped():
			return {}
		var trial := _classify(offset, report)
		_trials.append(trial)
		_cache[offset] = trial
		if trial.matched:
			_solutions.append(trial)
		elif trial.status == "unresolved":
			_unresolved += 1
		if progress.is_valid():
			progress.call(trial.duplicate(true))
		return {} if stopped() else trial

	func _nearer(a: Dictionary, b: Dictionary) -> bool:
		var x := absf(a.offset_mps - settings[component])
		var y := absf(b.offset_mps - settings[component])
		if x != y:
			return x < y
		return a.offset_mps < b.offset_mps

	func run() -> Dictionary:
		if not _intervals.search(request, _probe) or stopped():
			return finish(_failure, _reason)
		if not _solutions:
			if _unavailable == _trials.size():
				return finish("invalid_comparison", _trials.front().reason)
			if _unresolved or _intervals.unresolved_intervals or _trials.front().status != "pass":
				return finish("unresolved", "No measured match. Some sampled approaches or intervals remain unresolved.")
			return finish("outside_bracket", "The sampled passes did not bracket the requested altitude.")
		_solutions.sort_custom(_nearer)
		var selected: Dictionary = _solutions.front()
		var options := settings.duplicate(true)
		options[component] = selected.offset_mps
		var report := _compare(options)
		if stopped():
			return finish(_failure, _reason)
		# Verify the candidate at caller density. Never promote a fitted
		# value or a stale result if a provider changed during the job.
		if _classify(selected.offset_mps, report) != selected:
			return finish("unresolved", "The selected approach changed during the full comparison.")
		var result := finish("solved", "")
		result.solutions = _solutions
		result.selected = selected
		result.settings = options
		result.comparison = report
		return result
