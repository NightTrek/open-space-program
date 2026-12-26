extends "res://tests/astrodynamics/parking_preview.gd"
## A stock Dart parked at Orra with a fractional clock phase. Check
## every retained timing cell against the actual patched orbit chart.
const Survey = preload("res://core/astrodynamics/parking_survey.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const CLOCK := 10782000.003125
const REV := "demo:return:1"


func verify_path(job: Survey, actor: Trial.Craft, path: Survey.Path) -> String:
	var estimate := job.offer(path, REV)
	if not estimate.ok or estimate.finite or estimate.nodes.size() != 3 or not estimate.converged:
		return "estimate"
	if absf(estimate.escape_s - path.escape_s) > 1e-6 or absf(estimate.encounter_s - path.encounter_s) > 1e-6 \
			or absf(estimate.arrival_s - path.capture_s) > 1e-6 or estimate.nodes[0].epoch_s != path.departure_s:
		return "clock"
	if absf(estimate.nodes[1].epoch_s - path.escape_s - path.duration_s * job.correction_fraction) > 1e-6:
		return "correction"
	if absf(path.required_mps - path.departure_mps - path.correction_mps - path.capture_mps) > 1e-6:
		return "cost"
	var trace := Trial.Forecast.new()
	if not trace.build(actor.state, CLOCK, estimate.arrival_s + 200.0, estimate.nodes):
		return "projection"
	if trace.burns.map(func(item): return item.primary) != ["orra", "star", "vela"]:
		return "frames"
	var exit := trace.events.filter(func(item): return item.kind == "ESCAPE")
	var entry := trace.events.filter(func(item): return item.kind == "ENCOUNTER")
	if exit.size() != 1 or entry.size() != 1 \
			or absf(exit[0].time_s - path.departure_s - path.escape_duration_s) > 1e-5 \
			or absf(entry[0].time_s - exit[0].time_s - path.duration_s) > job.request.tolerance_s:
		return "crossings"
	var central := trace.at(0.5 * (estimate.nodes[1].epoch_s + estimate.encounter_s))
	var pole := F.cross(central.position_m, central.velocity_mps)
	if (path.branch == Transfer.Branch.NEAREST) != (pole[0] < 0.0):
		return "sense"
	if absf(trace.total_delta_mps - path.required_mps) > 1e-6:
		return "impulses"
	if absf(estimate.periapsis_m - 150000.0) > job.request.tolerance_m:
		return "arrival"
	return ""


func run() -> void:
	var actor := configure("orra", 120000.0)
	actor.reference = Reference.new(10782000.0)
	check("survey.phase", actor.advance(0.003125), true)
	var raw := actor.snapshot()
	var input := actor.state.duplicate(true)
	var drive := Trial.Drive.read(actor)
	var job := Survey.new()
	check("survey.return", job.prepare(input, CLOCK, "vela", 150000.0, drive, REV), true)
	if not job.request:
		return
	input.position_m[1] = 0.0
	drive.available_mps = 0.0
	check("survey.frame", job.request.frame, "star")
	check("survey.source", job.request.source, "orra")
	check("survey.destination", job.request.target.bounds.destination, "vela")
	check("survey.epoch", job.request.epoch_s, 10782000.0)
	check("survey.budget", job.available_mps, Trial.Drive.read(actor).available_mps)
	var grid := job.suggest(0.0, 7, 5)
	check("survey.guess", not grid.is_empty(), true)
	if not grid:
		return
	var waits := Survey.axis(grid.wait_s, grid.step_s, 7)
	var spans := Survey.axis(grid.duration_s, grid.stride_s, 5)
	var seen := {}
	var first := []
	var start := Time.get_ticks_usec()
	var update := func(cell: Dictionary):
		if not first:
			first.append([cell.column, cell.row, Time.get_ticks_usec() - start])
		if cell.total == 35 and cell.completed == seen.size() + 1 and cell.revision == REV:
			seen[Vector2i(cell.column, cell.row)] = cell.paths.size()
		cell.paths.clear()
	var result := job.scan(waits, spans, Callable(), false, func(): return REV, update) as Survey.Grid
	print("RETURN GRID seconds ", (Time.get_ticks_usec() - start) * 1e-6, " first ", first)
	check("survey.status", result.status, Transfer.Status.OK)
	check("survey.matches", result.matches(REV), true)
	check("survey.attempted", result.attempted, 70)
	check("survey.updates", seen.size(), 35)
	check("survey.center", first and first[0].slice(0, 2) == [3, 2], true)
	check("survey.cells", result.cells.size(), 35)
	check("survey.directions", result.candidates.size() > 35, true)
	if not result.selected:
		print(result.reason)
		return
	var failures := []
	var budget := 0
	var opposite := 0
	var unique := {}
	var score := INF
	var count_paths := 0
	for cell in result.cells:
		if cell.paths.size() == seen.get(Vector2i(cell.column, cell.row)):
			count_paths += cell.paths.size()
	for path in result.candidates:
		var issue := verify_path(job, actor, path)
		if issue:
			failures.append(issue)
		unique[Vector3i(waits.find(path.departure_s), spans.find(path.duration_s), path.branch)] = true
		score = minf(score, path.required_mps)
		if path.branch == Transfer.Branch.OPPOSITE:
			opposite += 1
		if path.required_mps > job.available_mps:
			var view := job.offer(path, REV)
			if view.ok and view.deficit_mps > 0.0 and not Trial.prepare(actor, CLOCK, view).ok:
				budget += 1
	check("survey.unique", unique.size(), result.candidates.size())
	check("survey.summary", count_paths, result.candidates.size())
	check("survey.replayed", failures, [])
	check("survey.opposite", opposite > 0, true)
	check("survey.costly", budget, opposite)
	check("survey.best", result.selected.required_mps, score)
	check("survey.affordable", score < job.available_mps, true)
	var best := job.offer(result.selected, REV)
	best.nodes.clear()
	check("survey.detached", job.offer(result.selected, REV).nodes.size(), 3)
	check("survey.flight", actor.snapshot() == raw, true)
	check("survey.partial", actor.state.partial_tick, 0.375)
	var fast := job.search(waits.slice(2, 5), spans.slice(0, 2), Callable(), true)
	var first_time := INF
	for path in fast.candidates:
		first_time = minf(first_time, path.capture_s)
	check("survey.soonest", fast.selected != null and fast.selected.capture_s == first_time, true)
	check("survey.identity", job.offer(result.selected, "old").ok, false)
	job.correction_fraction = 0.4
	check("survey.settings", job.offer(result.selected, REV).ok, false)
	var revised := job.search(PackedFloat64Array([waits[3]]), PackedFloat64Array([spans[0]]))
	check("survey.revised", revised.matches(REV), true)
	if revised.selected:
		var fresh := job.offer(revised.selected, REV)
		check("survey.adjusted", fresh.nodes[1].epoch_s - fresh.escape_s, 0.4 * spans[0], 1e-6)
		check("survey.again", job.prepare(actor.state, CLOCK, "vela", 150000.0, Trial.Drive.read(actor), REV), true)
		check("survey.obsolete", job.offer(revised.selected, REV).ok, false)


func _initialize() -> void:
	run()
	print("DONE ", count)
	quit(1 if failed else 0)
