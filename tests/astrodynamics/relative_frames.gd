extends "res://tests/astrodynamics/navigation_ephemeris.gd"
## Eccentric anomaly supplies independent turn epochs and distances.
## Matching constants and coincident origins do not imply shared motion.
const Motion = preload("res://core/astrodynamics/relative_frames.gd")
const LEAD := 17.125
const STEP_S := 1e-7
const STEP_M := 1e-6


func moving_twins() -> void:
	var frames := Frames.create("relative", 12, DATE, twins())
	var map := Motion.new(frames, PERI_S - LEAD)
	var observer := map.body(frames.key("companion"))
	var target := map.body(frames.key("twin"))
	var reading := map.read(observer, target, LEAD)
	check("relative.velocity", reading.velocity_mps, F.scale(moon(PERI_S).velocity_mps, -2.0))
	check("relative.position", reading.position_m, F.ZERO)
	check("relative.coincident", reading.distance_m, 0.0)
	check("relative.zero", reading.closure_mps, 0.0)
	check("relative.before", map.read(observer, target, LEAD - 0.125).closure_mps > 0.0, true)
	check("relative.after", map.read(observer, target, LEAD + 0.125).closure_mps < 0.0, true)
	var at := map.read(observer, target, 112.9)
	var back := map.read(target, observer, 112.9)
	check("relative.reversed_p", at.position_m, F.scale(back.position_m, -1.0))
	check("relative.reversed_v", at.velocity_mps, F.scale(back.velocity_mps, -1.0))
	check("relative.same_closure", at.closure_mps, back.closure_mps)
	check("relative.epoch", at.epoch_s, PERI_S - LEAD + 112.9)
	check("relative.origin", at.origin_s, PERI_S - LEAD)
	check("relative.date", at.date_origin, DATE)
	check("relative.source", at.source_key, frames.key("companion"))
	check("relative.target", at.target_key, frames.key("twin"))
	# E and -E produce a separation of 2 b |sin E|. The first
	# maximum occurs at mean anomaly pi/2 - e, not a quarter period.
	var n := sqrt(MU / A ** 3)
	var period := TAU / n
	var events := [0.0, (PI * 0.5 - E) / n, PI / n, (1.5 * PI + E) / n, period]
	var maximum := 2.0 * A * sqrt(1.0 - E * E)
	var result := map.extrema(observer, target, 0.0, period + LEAD * 2.0, STEP_S, STEP_M)
	check("relative.found", result.ok, true)
	check("relative.all", result.extrema.size(), events.size())
	check("relative.earliest", result.closest.time_s, LEAD, 1e-8)
	check("relative.farthest", result.farthest.distance_m, maximum, 1e-6)
	check("relative.earliest_peak", result.farthest.time_s, events[1] + LEAD, 1e-8)
	for i in mini(events.size(), result.extrema.size()):
		var event: Dictionary = result.extrema[i]
		var tag := "relative.turn.%d" % i
		check(tag + ".time", event.time_s, events[i] + LEAD, 1e-8)
		check(tag + ".distance", event.distance_m, maximum if i % 2 else 0.0, 1e-6)
		check(tag + ".interior", event.interior, true)
		check(tag + ".kind", event.kind, "maximum" if i % 2 else "minimum")
	var clipped := map.extrema(observer, target, LEAD + 1.0, LEAD + 2.0, STEP_S, STEP_M)
	check("relative.endpoint", clipped.closest.time_s, LEAD + 1.0)
	check("relative.endpoint_kind", clipped.closest.interior, false)
	check("relative.none", clipped.extrema, [])
	var later := map.closest(observer, target, LEAD + 1.0, period + LEAD, STEP_S, STEP_M)
	check("relative.next", later.time_s, PI / n + LEAD, 1e-8)


func mixed() -> void:
	var frames := Frames.create("relative", 15, DATE, definition())
	var map := Motion.new(frames, PERI_S - LEAD)
	var normal := F.cross(axis, across)
	var speed := [37.125, -54.75, 4.0]
	var launch := F.scale(axis, NEAR)
	var offset := F.scale(normal, 31.0)
	var a := func(_epoch: float, t: float):
		return {"position_m": F.add(launch, speed, t), "velocity_mps": speed}
	var b := func(_epoch: float, t: float):
		return {"position_m": F.add(offset, speed, t), "velocity_mps": speed}
	var period := TAU * sqrt(A ** 3 / MU)
	var own := map.vessel(frames.root(), 0.0, period, a, 0.0)
	var peer := map.vessel(frames.key("companion"), 0.125, 0.8 * period, b, 0.0)
	var result := map.extrema(own, peer, -10.0, period, STEP_S, STEP_M)
	check("relative.mixed_found", result.ok, true)
	check("relative.shared_first", result.first_s, 0.125)
	check("relative.shared_last", result.last_s, 0.8 * period)
	check("relative.shared_turns", result.extrema.size(), 2)
	check("relative.mixed_time", result.closest.time_s, LEAD, 1e-8)
	check("relative.mixed_near", result.closest.distance_m, 31.0, 1e-8)
	check("relative.mixed_velocity", F.norm(F.add(result.closest.velocity_mps, moon(PERI_S).velocity_mps, -1.0)), 0.0, 1e-8)
	check("relative.mixed_peak", result.farthest.time_s, LEAD + 0.5 * period, 1e-8)
	check("relative.mixed_far", result.farthest.distance_m, sqrt(31.0 ** 2 + 4.0 * A ** 2), 1e-6)
	check("relative.before_peer", map.read(own, peer, 0.0), {})
	var inward := map.read(own, peer, LEAD - 0.25)
	var h := 0.00001
	var prior := map.read(own, peer, inward.time_s - h)
	var later := map.read(own, peer, inward.time_s + h)
	check("relative.distance_derivative", (prior.distance_m - later.distance_m) / (2.0 * h), inward.closure_mps, 1e-4)
	var gradient := F.scale(F.add(later.position_m, prior.position_m, -1.0), 0.5 / h)
	check("relative.velocity_derivative", F.norm(F.add(gradient, inward.velocity_mps, -1.0)), 0.0, 1e-4)


func split_clock() -> void:
	var epoch := 9007199254740992.0
	var dt := 0.000125
	var frames := Frames.create("late", 32, DATE, definition())
	var map := Motion.new(frames, epoch)
	var p: Array = moon_split(epoch, dt).position_m
	var fixed := func(_epoch: float, _t: float): return {"position_m": p, "velocity_mps": F.ZERO}
	var target := map.body(frames.key("companion"))
	var own := map.vessel(frames.root(), 0.0, 3.0 * dt, fixed, 0.0)
	var near := map.closest(own, target, 0.0, 3.0 * dt, 1e-10, 1e-7)
	check("relative.rounded", epoch + dt, epoch)
	check("relative.late_epoch", near.epoch_s, epoch)
	check("relative.late_time", near.time_s, dt, 1e-11)
	check("relative.late_distance", near.distance_m, 0.0, 1e-7)
	check("relative.late_motion", map.read(own, target, 0.0).distance_m > 0.2, true)


func narrow_passes() -> void:
	# Three radial oscillations in a tick. The derivative signs and
	# positions match at both endpoints, hiding all six turns.
	var frames := Frames.create("short", 2, DATE, definition())
	var map := Motion.new(frames, PERI_S)
	var horizon := 1.0 / 120.0
	var frequency := 3.0 * TAU / horizon
	var phase := PI * 0.25
	var amplitude := 0.000125
	var oscillation := func(_epoch: float, t: float):
		var theta := frequency * t + phase
		return {"position_m": [0.0, 1.1e6 + amplitude * cos(theta), 0.0],
			"velocity_mps": [0.0, -amplitude * frequency * sin(theta), 0.0]}
	var peer := map.vessel(frames.root(), 0.0, horizon, oscillation, amplitude * frequency ** 2)
	var report := map.extrema(map.body(frames.root()), peer, 0.0, horizon, 1e-10, 1e-7)
	check("relative.pulses", report.extrema.size(), 6)
	check("relative.first_pulse", report.closest.time_s, (PI - phase) / frequency, 1e-11)
	for i in mini(report.extrema.size(), 6):
		var event: Dictionary = report.extrema[i]
		var tag := "relative.pulse.%d" % i
		check(tag + ".time", event.time_s, ((i + 1) * PI - phase) / frequency, 1e-11)
		check(tag + ".kind", event.kind, "maximum" if i % 2 else "minimum")
		check(tag + ".range", event.distance_m, 1.1e6 + (amplitude if i % 2 else -amplitude), 1e-8)


func _initialize() -> void:
	orient()
	moving_twins()
	mixed()
	split_clock()
	narrow_passes()
	print("DONE ", count)
	quit(1 if failed else 0)
