extends "res://tests/astrodynamics/parking_spire.gd"
## Start with a real guided launch and the same displayed grid values as
## the atlas. Scan from departure through capture on a detached worker.
const Report = preload("res://core/astrodynamics/pass_report.gd")
const Frames = Report.Frames


func passage(actor: Trial.Craft, clock: float, plan: Dictionary) -> void:
	var chart := Trial.Forecast.new()
	var age: float = actor.state.tick / float(actor.state.hz)
	var duration: float = plan.arrival_s + 4500.0 - age
	var finite: bool = plan.finite
	var tag := "report.measured" if finite else "report.impulsive"
	var ready := chart.rehearse(actor.state, clock, duration, plan) if finite else chart.build(actor.state, clock, duration, plan.nodes)
	check(tag + ".chart", ready, true)
	if not ready:
		return
	var before := chart.burns.duplicate(true)
	var first: float = chart.legs.front().finish_s - 1.0
	var frames := Frames.vela()
	var home := frames.key("vela")
	var target := frames.key("orra")
	var sample := func():
		return Report.sample(frames, chart, home, target, null, 0.0, first, duration, 0.02, 1.0, 13)
	var thread := Thread.new()
	check(tag + ".thread", thread.start(sample), OK)
	var report: Dictionary = thread.wait_to_finish()
	check(tag + ".observed", report.ok, true)
	if not report.ok:
		print(report.reason)
		return
	check(tag + ".coverage", report.last_s - report.first_s > 8.0e6, true)
	check(tag + ".window", not report.clipped, true)
	check(tag + ".launch", report.points.front().source_key, home)
	check(tag + ".arrival", report.points.back().source_key, target)
	check(tag + ".target", report.closest.target_key, target)
	check(tag + ".closest", report.closest.distance_m - System.BODIES.orra.radius_m, TARGET, Finite.AIM_M)
	var markers := []
	var changed := []
	var position := 0.0
	var velocity := 0.0
	for point in report.points:
		var actual := chart.at(point.time_s, "orra")
		position = maxf(position, F.norm(F.add(actual.position_m, point.position_m)))
		velocity = maxf(velocity, F.norm(F.add(actual.velocity_mps, point.velocity_mps)))
		for boundary in point.boundaries:
			markers.append(boundary.kind)
			if boundary.kind == "transition":
				changed.append([boundary.from_key.body_id, boundary.to_key.body_id])
	check(tag + ".boundaries", markers, ["ignition", "cutoff", "transition", "ignition", "cutoff",
		"transition", "ignition", "cutoff"] if finite else ["impulse", "transition", "impulse", "transition", "impulse"])
	check(tag + ".primaries", changed, [["vela", "star"], ["star", "orra"]])
	check(tag + ".position", position, 0.0, 0.0001)
	check(tag + ".velocity", velocity, 0.0, 1e-7)
	check(tag + ".read_only", before == chart.burns, true)


func _initialize() -> void:
	var book := Workshop.new()
	var line := book.line
	check("report.rollout", book.rollout(), true)
	check("report.guide", line.guide(150000.0), true)
	check("report.launch", line.advance_to(420.0), true)
	check("report.orbit", line.computer().status, "Orbit established")
	var actor: Trial.Craft = line.active()
	var before := line.snapshot()
	var job := Survey.new()
	check("report.ready", job.prepare(actor.state, line.clock_s, "orra", TARGET, Trial.Drive.read(actor), REV), true)
	var settings := job.suggest(0.0, 7, 5)
	for key in settings:
		settings[key] = String.num(settings[key], 10).to_float()
	var waits := Survey.axis(settings.wait_s, settings.step_s, 7)
	var spans := Survey.axis(settings.duration_s, settings.stride_s, 5)
	var result := job.search(PackedFloat64Array([waits[3]]), PackedFloat64Array([spans[4]]))
	check("report.cell", result.matches(REV) and result.selected != null, true)
	if result.selected:
		var plan := job.offer(result.selected, REV)
		check("report.proposal", plan.ok, true)
		passage(actor, line.clock_s, plan)
		var measured := Capture.refine(actor, line.clock_s, plan, PackedFloat64Array([0.5, 0.75]), func(): return false)
		check("report.rehearsal", measured.ok and measured.converged, true)
		if measured.ok:
			passage(actor, line.clock_s, measured)
	check("report.detached", before == line.snapshot(), true)
	print("DONE ", count)
	quit(1 if failed else 0)
