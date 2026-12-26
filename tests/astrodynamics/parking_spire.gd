extends "res://tests/astrodynamics/parking_preview.gd"
## Launch, compare, rehearse and independently fly the selected three
## burns. No initial position, attitude or propellant is installed.
const Workshop = preload("res://core/flightline/workshop.gd")
const Survey = preload("res://core/astrodynamics/parking_survey.gd")
const Capture = preload("res://core/astrodynamics/capture_search.gd")
const Finite = Capture.Finite
const REV := "demo:spire:1"
const TARGET := 120000.0


func fly(actor: Trial.Craft, clock: float, plan: Dictionary) -> void:
	var craft := Trial.Drive.clone(actor)
	var chart := Trial.Forecast.new()
	var age: float = actor.state.tick / float(actor.state.hz)
	var duration: float = plan.arrival_s + 4500.0 - age
	check("spire.chart", chart.rehearse(actor.state, clock, duration, plan), true)
	check("spire.frames", chart.burns.map(func(row): return row.primary), ["vela", "star", "orra"])
	var queue := Trial.Queue.new()
	check("spire.stage", queue.command(craft, "replace", {"nodes": plan.nodes}), true)
	check("spire.arm", queue.command(craft, "arm"), true)
	var receipts := []
	var on_event := func(kind, _time):
		if kind.begins_with("Maneuver complete"):
			var s := craft.state
			receipts.append({"position_m": s.position_m.duplicate(), "velocity_mps": s.velocity_mps.duplicate(),
				"epoch_s": s.tick / float(s.hz), "primary": System.primary(s.environment)})
	check("spire.run", queue.advance(craft, duration, on_event), true)
	check("spire.receipts", receipts.size(), 3)
	check("spire.traces", plan.firings.map(func(row): return row.back()) == receipts, true)
	check("spire.target", System.primary(craft.state.environment), "orra")
	check("spire.low", craft.state.periapsis_m, TARGET, Finite.AIM_M)
	check("spire.high", craft.state.apoapsis_m, TARGET, Finite.AIM_M)
	var spent := 0.0
	for command in queue.snapshot().history:
		spent += command.spent_mps
	check("spire.dv", spent, plan.required_mps, 1e-8)
	check("spire.propellant", craft.state.burned_kg - actor.state.burned_kg, plan.fuel_kg, 1e-6)
	var end := chart.at(chart.end_s)
	check("spire.position", F.norm(F.add(craft.state.position_m, end.position_m, -1.0)), 0.0, 0.02)
	check("spire.velocity", F.norm(F.add(craft.state.velocity_mps, end.velocity_mps, -1.0)), 0.0, 1e-4)


func run() -> void:
	var book := Workshop.new()
	var line := book.line
	check("spire.rollout", book.rollout(), true)
	check("spire.guide", line.guide(150000.0), true)
	check("spire.launch", line.advance_to(420.0), true)
	check("spire.guided", line.computer().status, "Orbit established")
	var actor: Trial.Craft = line.active()
	check("spire.hardware", actor.state.name, "Spire")
	var before := line.snapshot()
	var job := Survey.new()
	check("spire.prepare", job.prepare(actor.state, line.clock_s, "orra", TARGET, Trial.Drive.read(actor), REV), true)
	var settings := job.suggest(0.0, 7, 5)
	check("spire.fields", settings.has_all(["wait_s", "step_s", "duration_s", "stride_s"]), true)
	if not settings:
		return
	# Match the atlas field round trip, including the last decimal.
	for key in settings:
		settings[key] = String.num(settings[key], 10).to_float()
	var waits := Survey.axis(settings.wait_s, settings.step_s, 7)
	var spans := Survey.axis(settings.duration_s, settings.stride_s, 5)
	var started := Time.get_ticks_usec()
	var times := []
	var progress := func(_cell): times.append(Time.get_ticks_usec() - started)
	var result := job.scan(waits, spans, Callable(), false, func(): return REV, progress)
	check("spire.grid", result.matches(REV), true)
	check("spire.trials", result.attempted, 70)
	check("spire.progress", times.size(), 35)
	if not result.selected or not times:
		print(result.reason)
		return
	print("SPIRE GRID ", result.candidates.size(), " paths. Seconds to first ", times.front() * 1e-6,
		" and last ", times.back() * 1e-6, ". Minimum ", result.selected.required_mps)
	check("spire.minimum", result.selected.required_mps < job.available_mps, true)
	var both := []
	var selected: Survey.Path
	for candidate in result.candidates:
		if candidate.departure_s == waits[3] and candidate.duration_s == spans[4]:
			both.append(candidate.branch)
			if candidate.branch == Transfer.Branch.NEAREST:
				selected = candidate
	check("spire.alternate", both, [Transfer.Branch.NEAREST, Transfer.Branch.OPPOSITE])
	if not selected:
		return
	var plan := job.offer(selected, REV)
	check("spire.plan", plan.ok and plan.nodes.size() == 3 and not plan.finite, true)
	check("spire.available", selected.deficit_mps, 0.0)
	check("spire.departure", plan.nodes[0].epoch_s - actor.state.elapsed_s, waits[3], 1e-7)
	check("spire.escape", plan.escape_s - plan.nodes[0].epoch_s, selected.escape_duration_s, 1e-7)
	check("spire.crossing", plan.encounter_s - plan.escape_s, spans[4], job.request.tolerance_s)
	check("spire.total", plan.arrival_s - actor.state.elapsed_s, selected.capture_s, 1e-7)
	check("spire.calculated", selected.escape_duration_s > 0.0 and selected.capture_s > waits[3] + spans[4], true)
	check("spire.fuel", plan.fuel_kg, Trial.Drive.cost(actor.state.mass_kg, plan.required_mps,
		Trial.Drive.read(actor).exhaust_mps), 1e-8)
	check("spire.original", before == line.snapshot(), true)
	var measured := Capture.refine(actor, line.clock_s, plan, PackedFloat64Array([0.5, 0.75]), func(): return false)
	check("spire.measured", measured.ok, true)
	if not measured.ok:
		print(measured.reason)
		return
	check("spire.converged", measured.converged, true)
	check("spire.speed", measured.speed_mps, 0.0, Finite.MATCH_MPS)
	check("spire.altitude", measured.distance_m, 0.0, Finite.AIM_M)
	check("spire.budget", measured.required_mps < job.available_mps, true)
	check("spire.burns", measured.firings.size(), 3)
	fly(actor, line.clock_s, measured)
	check("spire.pristine", before == line.snapshot(), true)


func _initialize() -> void:
	run()
	print("DONE ", count)
	quit(1 if failed else 0)
