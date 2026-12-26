extends "res://tests/astrodynamics/finite_departure.gd"
## Compare alternatives from an actual workshop vehicle with a tilted
## parking plane. Exercise the same impulse replay as the live atlas.
const SOURCE := "res://core/astrodynamics/survey.gd"
const REV := "flight:2/091"
const EPOCH := 10782000.003125


func _initialize() -> void:
	check("matrix.source", ResourceLoader.exists(SOURCE), true)
	if not failed:
		_scan(load(SOURCE))
	print("DONE ", count)
	quit(1 if failed else 0)


func _parked(tilt: float) -> Craft:
	var book := Library.new()
	book.example("dart")
	var actor := Craft.new()
	var speed := sqrt(2.4e13 / 1750000.0)
	var state := {"position_m": [0.0, 1750000.0, 0.0], "velocity_mps":
		[speed * sin(tilt), 0.0, -speed * cos(tilt)]}
	assert(actor.configure(book.bench.resolved(), state), actor.reason)
	actor.stage()
	assert(actor.advance(0.003125))
	return actor


func _scan(survey) -> void:
	var actor := _parked(0.12)
	var original := actor.snapshot()
	var drive := Queue.Drive.read(actor)
	var orbit := WindowSolver.Coast.new()
	assert(orbit.read(actor.state))
	var mission = survey.new()
	check("matrix.prepare", mission.prepare(actor.state, EPOCH, "skein", 120000.0, drive, REV), true)
	if failed:
		print(mission.reason)
		return
	check("matrix.epoch", mission.request.epoch_s, 10782000.0)
	check("matrix.origin", mission.request.frame, "vela")
	check("matrix.id", mission.request.target.bounds.destination, "skein")
	check("matrix.outer", mission.request.parent_sphere_m, WindowSolver.System.sphere("vela"))
	var start: Dictionary = mission.suggest(0.0, 7, 5)
	check("matrix.guess", not start.is_empty(), true)
	if failed:
		return
	var waits: PackedFloat64Array = survey.axis(start.wait_s, start.step_s, 7)
	var flights: PackedFloat64Array = survey.axis(start.duration_s, start.stride_s, 5)
	check("matrix.entries", [waits.size(), flights.size()], [7, 5])
	check("matrix.representable", survey.axis(1e22, 0.1, 2).is_empty(), true)
	check("matrix.invalid", survey.axis(-1.0, 1.0, 2).is_empty(), true)
	check("matrix.zero", survey.axis(0.0, 0.0, 2).is_empty(), true)
	check("matrix.one", survey.axis(120.0, 15.0, 1), PackedFloat64Array([120.0]))
	var epoch: Dictionary = mission.request.target.sample(EPOCH, 0.125)
	var local := WindowSolver.System.local("skein", EPOCH + 0.125)
	check("matrix.pose", F.norm(F.add(epoch.position_m, local.position_m, -1.0)), 0.0, 1e-5)
	var result = mission.search(waits, flights)
	print("GRID ", start, " ", result.reason, " tried ", result.attempted, " retained ", result.candidates.size(), " rejected ", result.rejected)
	check("matrix.options", result.candidates.size() > 1, true)
	if failed:
		return
	check("matrix.both", result.attempted, 70)
	var best = result.selected
	check("matrix.best", best.required_mps, result.candidates[0].required_mps)
	check("matrix.available", mission.available_mps, drive.available_mps)
	var eligible := 0
	var minimum := INF
	var earliest := INF
	for path in result.candidates:
		var proposal: Dictionary = mission.offer(path, REV)
		if not proposal.ok:
			print("replay failure ", proposal.reason, " ", path.departure_s, " ", path.duration_s)
			continue
		minimum = minf(minimum, proposal.required_mps)
		earliest = minf(earliest, proposal.arrival_s)
		if proposal.nodes.size() == 2 and proposal.destination == "skein" and proposal.converged \
				and absf(proposal.required_mps - path.required_mps) < 1e-7:
			eligible += 1
	check("matrix.all_replay", eligible, result.candidates.size())
	check("matrix.minimum", best.required_mps, minimum, 1e-7)
	check("matrix.stale", mission.offer(best, "other").ok, false)
	var a: Dictionary = mission.offer(best, REV)
	if not a.ok:
		print(a.reason)
		return
	check("matrix.epoch1", a.nodes[0].epoch_s, best.departure_s)
	check("matrix.epoch2", a.arrival_s, best.capture_s, 1e-7)
	check("matrix.normal", absf(a.nodes[0].normal_mps) > 0.0, true)
	check("matrix.peri", a.periapsis_m, 120000.0, 0.001)
	check("matrix.partial", actor.state.partial_tick, 0.375)
	check("matrix.pristine", actor.snapshot() == original, true)
	check("matrix.armed", a.finite, false)
	var cancel := func(): return true
	var cancelled = mission.search(waits, flights, cancel)
	check("matrix.cancel", cancelled.status, survey.Search.Status.CANCELLED)
	check("matrix.forgot", cancelled.selected == null and not cancelled.candidates, true)
	var later = mission.search(waits, flights, Callable(), true)
	check("matrix.earliest", later.selected.capture_s, earliest, 1e-7)
	var stale = mission.search(waits, flights, Callable(), false, func(): return "flight:2/092")
	check("matrix.obsolete", stale.status, survey.Search.Status.STALE)
	check("matrix.stale_empty", not stale.candidates, true)
	check("matrix.new", mission.prepare(actor.state, EPOCH, "skein", 90000.0, drive, "a"), true)
	check("matrix.swapped", mission.offer(best, REV).ok, false)
	check("matrix.no_self", mission.prepare(actor.state, EPOCH, "vela", 90000.0, drive, "a"), false)
	check("matrix.no_stale", mission.request == null, true)
	check("matrix.no_unknown", mission.prepare(actor.state, EPOCH, "unknown", 90000.0, drive, "a"), false)
	check("matrix.no_other_parent", mission.prepare(actor.state, EPOCH, "orra", 90000.0, drive, "a"), false)
	check("matrix.no_contact", mission.prepare(actor.state, EPOCH, "skein", 0.0, drive, "a"), false)
	check("matrix.no_escape", mission.prepare(actor.state, EPOCH, "skein", 10000000.0, drive, "a"), false)
	check("matrix.no_data", mission.prepare({}, EPOCH, "skein", 120000.0, drive, "a"), false)
