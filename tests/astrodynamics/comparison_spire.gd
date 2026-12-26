extends "res://tests/astrodynamics/restricted_spire.gd"
## Flight and two-body prediction differ once the nominal route changes
## primary. The restricted trace carries the measured minimum on its own
## clock even when the viewer asks for only two regular chart points.
const Comparison = preload("res://core/astrodynamics/coast_comparison.gd")
var frames := Frames.vela()
var home := frames.key("vela")
var moon := frames.key("skein")


func observe(path: Forecast, settings: Dictionary, impact: bool) -> void:
	var prefix := "chart.contact" if impact else "chart.pass"
	var prior := settings.duplicate(true)
	var source := Comparison.snapshot(path, home)
	var worker := Thread.new()
	var run := func(): return Comparison.sample(frames, source, home, moon, settings)
	check(prefix + ".worker", worker.start(run), OK)
	var report: Dictionary = worker.wait_to_finish()
	check(prefix + ".status", report.status, "collision" if impact else "ok")
	check(prefix + ".complete", report.ok, not impact)
	if not report.points:
		print(report.reason)
		return
	var initial := path.at(settings.start_s)
	var speed := F.norm(initial.velocity_mps)
	initial.velocity_mps = F.scale(initial.velocity_mps, 1.0 + settings.forward_mps / speed)
	var reference := _direct(initial, impact, 0.5)
	var near: Dictionary = report.closest
	var row: Dictionary = near.point
	check(prefix + ".included", row in report.points, true)
	check(prefix + ".timestamp", near.time_s, near.point.time_s)
	check(prefix + ".relative_time", near.elapsed_s, reference.time_s, 1e-4)
	check(prefix + ".from_start", near.time_s, report.start_s + near.elapsed_s)
	check(prefix + ".origin", near.epoch_s, report.origin_s + near.time_s)
	check(prefix + ".body", near.body_key, moon)
	check(prefix + ".range", near.altitude_m, reference.altitude_m, 0.01)
	check(prefix + ".closest", row.altitude_m, near.altitude_m)
	check(prefix + ".velocity", row.relative_speed_mps, near.speed_mps)
	check(prefix + ".position", row.relative_position_m, near.position_m)
	check(prefix + ".direction", row.relative_velocity_mps, near.velocity_mps)
	check(prefix + ".precision", near.bracket_s <= prior.time_tolerance_s, true)
	check(prefix + ".bounded", near.bounded_motion, true)
	check(prefix + ".estimate", near.estimated_within_tolerance, report.estimated_within_tolerance)
	check(prefix + ".local", near.max_local_m, report.max_local_m)
	check(prefix + ".local_speed", near.max_local_mps, report.max_local_mps)
	check(prefix + ".first", report.points.front().time_s, prior.start_s)
	check(prefix + ".terminal", report.points.back().time_s, report.last_s)
	check(prefix + ".speed", F.norm(report.points.front().velocity_mps), speed + prior.forward_mps, 1e-10)
	check(prefix + ".untouched", report.points.front().forecast.speed_mps, speed, 1e-10)
	check(prefix + ".transition", "transition" in report.warning_codes, true)
	check(prefix + ".forecast_frame", row.forecast.primary_key, moon)
	check(prefix + ".restricted_frame", row.primary_key, home)
	var native := path.at(near.time_s)
	check(prefix + ".native", row.forecast.relative_position_m, native.position_m)
	check(prefix + ".native_velocity", row.forecast.relative_velocity_mps, native.velocity_mps)
	check(prefix + ".distinct", absf(row.two_body.altitude_m - row.forecast.altitude_m) > 10000.0, true)
	check(prefix + ".referenced", row.forecast_separation_m, F.norm(F.add(near.position_m, native.position_m, -1.0)), 1e-8)
	check(prefix + ".settings", settings == prior, true)
	if impact:
		check(prefix + ".partial", report.last_s < report.requested_last_s, true)
		check(prefix + ".touch", report.contact.point == report.points.back(), true)
		check(prefix + ".inside", report.contact.altitude_m <= 0.0, true)
		check(prefix + ".stop", report.contact.time_s, report.last_s)
	else:
		check(prefix + ".clean", report.contact, {})
		check(prefix + ".interior", row.time_s < report.last_s and row.time_s > report.start_s, true)
		check(prefix + ".covered", report.last_s, report.requested_last_s)
		check(prefix + ".capture", report.points.back().forecast.altitude_m, 120000.0, 0.05)
		check(prefix + ".warning", "command" in report.warning_codes, true)
		check(prefix + ".added", report.points.size() > 2, true)


func _initialize() -> void:
	var book := Workshop.new()
	var line := book.line
	check("chart.rollout", book.rollout(), true)
	check("chart.guide", line.guide(150000.0), true)
	check("chart.advance", line.advance_to(420.0), true)
	check("chart.status", line.computer().status, "Orbit established")
	var before := line.snapshot()
	var craft = line.active()
	var route := WindowSolver.solve(craft.state, line.clock_s, "skein", 120000.0)
	check("chart.proposal", route.ok, true)
	if route.ok:
		var path := Forecast.new()
		check("chart.plan", path.build(craft.state, line.clock_s, route.arrival_s + 2000.0, route.nodes), true)
		var settings := Comparison.defaults(path)
		var first := Comparison.departure(path)
		check("chart.impulse", first.ok and first.kind == "impulse", true)
		check("chart.exact", first.time_s, path.legs[1].start_s)
		check("chart.outbound", first.velocity_mps, path.legs[1].coast.initial.velocity_mps)
		check("chart.start", settings.start_s, first.time_s)
		check("chart.until_next", settings.duration_s, route.nodes[1].epoch_s - route.nodes[0].epoch_s, 1e-9)
		_epoch = path.world_s + settings.start_s
		observe(path, settings, true)
		observe(path, settings.merged({"forward_mps": -10.0, "samples": 2}, true), false)
		var transfer: float = path.legs[2].start_s
		var inside := Comparison.sample(frames, path, home, home, {"start_s": transfer,
			"duration_s": 1.0, "samples": 4, "perturber_keys": [home, frames.root()]})
		check("chart.mixed", inside.ok, true)
		check("chart.active", inside.primary_key, moon)
		check("chart.frame", inside.frame_key, moon)
		check("chart.previous", inside.initial_key, home)
		check("chart.native", inside.points.front().position_m, path.at(transfer).position_m)
	check("chart.unchanged", before == line.snapshot(), true)
	finish()
