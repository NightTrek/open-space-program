extends RefCounted
## Optional unpowered comparison in one physically translating primary.
## The spacecraft does not move the prescribed bodies. Every frame shares
## parallel inertial axes and the same split epoch. No game state is owned.
const Approach = preload("res://core/astrodynamics/restricted_approach.gd")
const Step = Approach.Step
const Field = Step.Field
const Frames = Field.Frames
const F = Field.F


## Acceleration of the spacecraft minus acceleration of the primary due
## to one perturber. Both input vectors are relative to that primary.
static func tide_mps2(mu: float, position_m: Array, perturber_m: Array) -> Array:
	if not is_finite(mu) or mu < 0.0 or not F.valid(position_m) or not F.valid(perturber_m):
		return []
	var gap := F.add(perturber_m, position_m, -1.0)
	var a := Field.tide(mu, position_m, perturber_m, gap)
	return a.duplicate() if F.valid(a) else []


static func _failure(tag: String, reason: String) -> Dictionary:
	return {"ok": false, "status": tag, "reason": reason, "cancelled": tag == "cancelled",
		"points": [], "approaches": [], "first_approaches": [], "contact": {}}


## Supply ascending elapsed seconds from the initial state, and positive
## absolute tolerances for the embedded position and velocity residuals
## and the time brackets of approach estimates. A selected instant in
## a longer forecast retains its offset from epoch_s until sampling.
## An optional observed body receives additional checks for reversals
## inside a single accepted half step, independently of chart density.
static func compare(frames: Frames.Context, primary_key: Variant, perturber_keys: Array, epoch_s: float,
		state: Dictionary, times_s: Array, position_tolerance_m: float, velocity_tolerance_mps: float,
		time_tolerance_s: float, cancel := Callable(), epoch_offset_s := 0.0, observed_key: Variant = null) -> Dictionary:
	if not frames or not frames.has(primary_key) or not frames.has(state.get("frame_key", primary_key)) \
			or not F.valid(state.get("position_m")) or not F.valid(state.get("velocity_mps")) \
			or not is_finite(epoch_s + epoch_offset_s) or not times_s or (cancel.is_valid() and cancel.get_argument_count() != 0):
		return _failure("invalid", "Supply a framed initial state, a finite epoch and observation times.")
	for value in [position_tolerance_m, velocity_tolerance_mps, time_tolerance_s]:
		if not is_finite(value) or value <= 0.0:
			return _failure("invalid", "Supply finite positive position, velocity and time tolerances.")
	var job := Comparison.new()
	if observed_key != null:
		if not frames.has(observed_key) or (observed_key != primary_key and observed_key not in perturber_keys):
			return _failure("invalid", "Observe a body included in this coast.")
		job.observed = frames.key(observed_key.body_id)
	job.field.cancel = cancel
	job.field.epoch_offset_s = epoch_offset_s
	var prior := -INF
	for t in times_s:
		if job.field.stopped():
			return _failure(job.field.status, job.field.reason)
		if not F.number(t) or t < 0.0 or t <= prior or not is_finite(epoch_s + (epoch_offset_s + t)):
			return _failure("invalid", "Use strictly increasing finite offsets at or after the initial state.")
		prior = t
	job.field.prepare(frames, primary_key, perturber_keys, epoch_s, state)
	if job.field.stopped():
		return _failure(job.field.status, job.field.reason)
	job.run(times_s, position_tolerance_m, velocity_tolerance_mps, time_tolerance_s)
	if job.field.stopped():
		return _failure(job.field.status, job.field.reason)
	return job.result()


class Comparison:
	var field := Field.new()
	var observed := {}
	var passes: Approach
	var _dx: float
	var _dv: float
	var _dt: float
	var _times: Array
	var _points := []
	var _fine := Field.ZERO
	var _coarse := Field.ZERO
	var _t := 0.0
	var _end: float
	var _next := INF
	var _steps := 0
	var _rejected := 0
	var _max_local_m := 0.0
	var _max_local_mps := 0.0
	var _max_estimate_m := 0.0
	var _max_estimate_mps := 0.0

	# A fifth-order mesh halved at each step has leading global error
	# 1/32 as large. Track the raw disagreement too. Interpolation and
	# sensitive encounters can invalidate that asymptotic ratio.
	func _error(a: Array, b: Array) -> Dictionary:
		var dp := F.norm(F.add(a, b, -1.0))
		var dv := F.norm(F.add(a.slice(3), b.slice(3), -1.0))
		_max_estimate_m = maxf(_max_estimate_m, dp / 31.0)
		_max_estimate_mps = maxf(_max_estimate_mps, dv / 31.0)
		return {"mesh_difference_m": dp, "mesh_difference_mps": dv,
			"error_estimate_m": dp / 31.0, "error_estimate_mps": dv / 31.0}

	# Estimate the trajectory error at the measured event's timestamp.
	# Its separate bracket_s describes only the temporal root search.
	func _approach_errors(half: Step = null, full: Step = null) -> void:
		var records := passes.nearest.duplicate()
		records.append_array(passes.first_minima)
		if passes.contact:
			records.append(passes.contact)
		for point in records:
			if point and not point.has("error_estimate_m"):
				var a := half.at(point.time_s) if half else Field.ZERO
				var b := full.at(point.time_s) if full else Field.ZERO
				var estimate := _error(a, b)
				point.merge(estimate)
				point.point = _reading(point.time_s, a, estimate)

	func _reading(t: float, y: Array, estimate: Dictionary) -> Dictionary:
		var data := field.at(t)
		if not data:
			return {}
		var initial: Dictionary = data.reference
		var offset := field.epoch_offset_s + t
		var nominal := field.supplied if not t else field.frames.convert(initial.position_m,
			initial.velocity_mps, field.primary, field.frame, field.origin_s, offset)
		if not nominal:
			field.stop("unavailable", "The requested output frame is unavailable at an observation.")
			return {}
		if initial.has("remainder_m"):
			if field.frame == field.primary:
				nominal.remainder_m = initial.remainder_m
			else:
				nominal.position_m = F.add(nominal.position_m, initial.remainder_m)
		var dp := y.slice(0, 3)
		var dv := y.slice(3)
		var point := {"time_s": t, "epoch_s": field.origin_s + offset, "position_m": F.add(nominal.position_m, dp),
			"velocity_mps": F.add(nominal.velocity_mps, dv), "two_body": nominal, "delta_position_m": dp,
			"delta_velocity_mps": dv, "separation_m": F.norm(dp), "speed_difference_mps": F.norm(dv)}
		if not F.valid(point.position_m) or not F.valid(point.velocity_mps) \
				or not is_finite(point.separation_m + point.speed_difference_mps):
			field.stop("precision", "The observation exceeds numerical range.")
			return {}
		point.merge(estimate)
		return point

	func _publish(until: float, half: Step = null, full: Step = null) -> void:
		while _points.size() < _times.size() and _times[_points.size()] <= until:
			var t: float = _times[_points.size()]
			var y := half.at(t) if half else Field.ZERO
			var point := _reading(t, y, _error(y, full.at(t) if full else Field.ZERO))
			if not point:
				return
			_points.append(point)

	func _advance() -> void:
		field.restart_step()
		var data := field.at(_t)
		if not data:
			return
		var limits := field.geometry(data, _fine)
		if not limits:
			return
		var last := minf(_end, _t + minf(_next, limits.step_s))
		var middle := _t + 0.5 * (last - _t)
		if middle <= _t or middle >= last:
			field.stop("precision", "The elapsed clock cannot resolve a smaller comparison step.")
			return
		var full := Step.new()
		var first := Step.new()
		var second := Step.new()
		if not full.advance(field, _coarse, _t, last) or not first.advance(field, _fine, _t, middle) \
				or not second.advance(field, first.finish, middle, last):
			return
		var error_m := maxf(full.residual_m, maxf(first.residual_m, second.residual_m))
		var error_mps := maxf(full.residual_mps, maxf(first.residual_mps, second.residual_mps))
		var ratio := maxf(error_m / _dx, error_mps / _dv)
		# The embedded fourth-order defect scales as h^5. Leave a
		# numerical safety margin when predicting the next trial.
		_next = 0.9 * (last - _t) * pow(ratio, -0.2) if ratio else INF
		if ratio > 1.0:
			_rejected += 1
			if _t + _next >= last:
				field.stop("precision", "The elapsed clock cannot shorten a rejected step.")
			return
		_steps += 1
		_max_local_m = maxf(_max_local_m, error_m)
		_max_local_mps = maxf(_max_local_mps, error_mps)
		for half in [first, second]:
			passes.inspect(half, limits.acceleration_mps2)
			if field.stopped():
				return
			_approach_errors(half, full)
			_t = passes.contact.time_s if passes.contact else half.last_s
			_publish(_t, half, full)
			if passes.contact or field.stopped():
				return
		_fine = second.finish
		_coarse = full.finish
		_error(_fine, _coarse)

	func run(times: Array, dx: float, dv: float, dt: float) -> void:
		_times = times
		_dx = dx
		_dv = dv
		_dt = dt
		_end = times.back()
		passes = Approach.new(field, dt, dx, observed)
		passes.start()
		if field.stopped():
			return
		_approach_errors()
		_publish(0.0)
		if field.bodies.size() == 1 and not passes.contact:
			passes.analytic(_end)
			_approach_errors()
			_t = passes.contact.time_s if passes.contact else _end
			_publish(_t)
		while _t < _end and not passes.contact and not field.stopped():
			_advance()
		passes.finish(_t)

	func result() -> Dictionary:
		var contact := passes.contact
		var status: String = contact.kind if contact else "ok"
		var reason := ""
		if contact:
			reason = "Coast reached the spherical surface." if status == "collision" else "Surface clearance is unresolved."
		return {"ok": not contact, "status": status, "reason": reason, "cancelled": false,
			"origin_s": field.origin_s, "epoch_offset_s": field.epoch_offset_s,
			"date_origin": field.frames.date_origin, "last_s": _t,
			"primary_key": field.primary, "frame_key": field.frame, "bounded_motion": field.bounded_motion,
			"perturber_keys": field.bodies.slice(1).map(func(b): return b.key),
			"points": _points, "approaches": passes.nearest, "first_approaches": passes.first_minima, "contact": contact,
			"translation_error_m": field.translation_error_m, "translation_error_mps": field.translation_error_mps,
			"position_tolerance_m": _dx, "velocity_tolerance_mps": _dv, "time_tolerance_s": _dt,
			"steps": _steps, "rejected": _rejected, "evaluations": field.evaluations,
			"ephemeris_samples": field.ephemeris_samples, "max_local_m": _max_local_m,
			"max_local_mps": _max_local_mps, "max_estimate_m": _max_estimate_m,
			"max_estimate_mps": _max_estimate_mps,
			"estimated_within_tolerance": _max_estimate_m <= _dx and _max_estimate_mps <= _dv}
