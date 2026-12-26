extends "res://tests/astrodynamics/restricted_coast.gd"
## With two impulses the reference starts at the outgoing velocity
## and the flight changes again at the end of the selected coast.
const Comparison = preload("res://core/astrodynamics/coast_comparison.gd")
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const CLOCK := 615.25
const FIRST := 1.125
const SECOND := 141.375
const NODES := [
	{"epoch_s": FIRST, "forward_mps": 50.0, "outward_mps": 100.0, "normal_mps": 20.0},
	{"epoch_s": SECOND, "forward_mps": -12.0, "outward_mps": -13.0, "normal_mps": 21.0}]
var frames := Frames.vela()
var home := frames.key("vela")
var moon := frames.key("skein")


func initial_state() -> Dictionary:
	return {"position_m": [0.0, 1750000.0, 0.0], "velocity_mps": [0.0, 0.0, -3700.0],
		"environment": Frames.System.environment("vela")}


func plan() -> Forecast:
	var path := Forecast.new()
	assert(path.build(initial_state(), CLOCK, 180.0, NODES))
	return path


func detached() -> void:
	var path := plan()
	var outgoing := path.at(FIRST)
	var stored := Comparison.snapshot(path, home)
	assert(path.build(initial_state(), CLOCK, 180.0))
	check("overlay.rebuilt", stored.at(FIRST).velocity_mps, outgoing.velocity_mps)


func scheduled() -> void:
	var path := plan()
	var entry := Comparison.departure(path)
	var settings := Comparison.defaults(path)
	check("overlay.departure", entry.ok and entry.kind == "impulse", true)
	check("overlay.instant", entry.time_s, FIRST)
	check("overlay.outgoing", entry.velocity_mps, path.at(FIRST).velocity_mps)
	check("overlay.default_start", settings.start_s, FIRST)
	check("overlay.default_span", settings.duration_s, SECOND - FIRST)
	var source := Comparison.snapshot(path, home)
	var before := source.at(FIRST)
	var data := Comparison.sample(frames, source, home, home, settings)
	check("overlay.ok", data.ok, true)
	if not data.ok:
		print(data.reason)
		return
	check("overlay.coverage", data.last_s, SECOND)
	check("overlay.duration", data.duration_s, settings.duration_s)
	check("overlay.first_boundary", data.points.front().boundary, "impulse")
	check("overlay.next_boundary", data.points.back().boundary, "impulse")
	check("overlay.exact", data.evaluations, 0)
	check("overlay.size", data.points.size(), settings.samples)
	check("overlay.moon_missing", moon in data.omitted_keys, true)
	check("overlay.model", "gravity" in data.warning_codes and "model" in data.warning_codes, true)
	check("overlay.ignored", "command" in data.warning_codes, true)
	check("overlay.same", data.points.all(func(p): return p.separation_m == 0.0), true)
	check("overlay.before", data.points.front().forecast.velocity_mps, before.velocity_mps)
	check("overlay.next_burn", data.points.back().forecast.velocity_mps, path.at(SECOND).velocity_mps)
	check("overlay.burn_difference", data.points.back().forecast_velocity_difference_mps,
		sqrt(12.0 ** 2 + 13.0 ** 2 + 21.0 ** 2), 1e-8)
	check("overlay.unedited", source.at(FIRST), before)
	data.points.front().forecast.position_m[0] = 4e6
	data.points.front().two_body.velocity_mps[1] = 0.0
	data.frame_key.version += 1
	check("overlay.detached", source.at(FIRST), before)
	check("overlay.key", home, frames.key("vela"))


func plotting() -> void:
	var path := plan()
	var settings := {"start_s": 12.5, "duration_s": 199.875, "samples": 9, "forward_mps": -10.0,
		"normal_mps": 11.5, "outward_mps": 7.25, "frame_key": frames.root()}
	var result := Comparison.sample(frames, path, home, moon, settings)
	check("overlay.star", result.ok, true)
	if not result.ok:
		print(result.reason)
		return
	check("overlay.start", result.start_s, settings.start_s)
	check("overlay.end", result.last_s, settings.start_s + settings.duration_s)
	check("overlay.forecast_end", result.forecast_end_s, path.end_s)
	check("overlay.horizon", "coverage" in result.warning_codes, true)
	check("overlay.beyond", result.points.back().forecast, {})
	check("overlay.start_frame", result.initial_key, home)
	check("overlay.primary", result.primary_key, home)
	check("overlay.frame", result.frame_key, frames.root())
	check("overlay.target", result.target_key, moon)
	check("overlay.radius", result.target_radius_m, frames.body(moon).radius_m)
	check("overlay.speed_axis", F.dot(result.axes.forward, result.adjustment_mps), settings.forward_mps, 1e-12)
	check("overlay.outward_axis", F.dot(result.axes.outward, result.adjustment_mps), settings.outward_mps, 1e-12)
	check("overlay.normal_axis", F.dot(result.axes.normal, result.adjustment_mps), settings.normal_mps, 1e-12)
	var original := path.at(settings.start_s)
	check("overlay.speed_edit", F.dot(result.axes.forward, original.velocity_mps), F.norm(original.velocity_mps), 1e-10)
	check("overlay.perpendicular", F.dot(result.axes.outward, original.velocity_mps), 0.0, 1e-10)
	check("overlay.local_pole", F.dot(result.axes.normal, original.position_m), 0.0, 1e-8)
	check("overlay.radius_positive", F.dot(result.axes.outward, original.position_m) > 0.0, true)
	var local := Comparison.sample(frames, path, home, moon, settings.merged({"frame_key": home}, true))
	check("overlay.physical_steps", result.steps, local.steps)
	var coordinates := 0.0
	var motion := 0.0
	var rotation := 0.0
	var range_error := 0.0
	var previous := -1.0
	var marks := []
	for i in result.points.size():
		var p: Dictionary = result.points[i]
		var q: Dictionary = local.points[i]
		assert(p.time_s > previous)
		previous = p.time_s
		if p.boundary or p.time_s == path.end_s:
			marks.append(p.time_s)
		var target := frames.state(moon, frames.root(), CLOCK, p.time_s)
		coordinates = maxf(coordinates, F.norm(F.add(target.position_m, p.target_position_m, -1.0)))
		motion = maxf(motion, F.norm(F.add(target.velocity_mps, p.target_velocity_mps, -1.0)))
		for channel in [[p, q], [p.two_body, q.two_body], [p.forecast, q.forecast]]:
			var a: Dictionary = channel[0]
			var b: Dictionary = channel[1]
			if not a:
				assert(p.time_s > path.end_s and not b)
				continue
			var mapped := frames.convert(b.position_m, b.velocity_mps, home, frames.root(), CLOCK, p.time_s)
			coordinates = maxf(coordinates, F.norm(F.add(mapped.position_m, a.position_m, -1.0)))
			motion = maxf(motion, F.norm(F.add(mapped.velocity_mps, a.velocity_mps, -1.0)))
			rotation = maxf(rotation, F.norm(F.add(a.relative_velocity_mps, b.relative_velocity_mps, -1.0)))
			range_error = maxf(range_error, absf(a.altitude_m + p.target_radius_m - b.distance_m))
			range_error = maxf(range_error, F.norm(F.add(a.relative_position_m, b.relative_position_m, -1.0)))
	check("overlay.marks", marks, [SECOND, path.end_s])
	check("overlay.chart_position", coordinates, 0.0, 1e-5)
	check("overlay.chart_velocity", motion, 0.0, 1e-10)
	check("overlay.relative_motion", rotation, 0.0)
	check("overlay.relative_range", range_error, 0.0, 1e-9)
	check("overlay.closest", result.closest.point in result.points, true)
	check("overlay.closest_time", result.closest.time_s, result.closest.point.time_s)
	check("overlay.closest_distance", result.closest.distance_m, result.closest.point.distance_m)


func _initialize() -> void:
	detached()
	scheduled()
	plotting()
	finish()
