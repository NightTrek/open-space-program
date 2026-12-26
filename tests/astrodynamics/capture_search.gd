extends "res://tests/astrodynamics/parking_preview.gd"
## Physically rehearse a sibling transfer. The ordinary final residual
## correction on this approach steps past the optimal cutoff velocity.
const Search = preload("res://core/astrodynamics/capture_search.gd")
const Finite = Search.Finite
const Reference = preload("res://core/astrodynamics/reference.gd")
const CLOCK := 10782000.0
const TARGET := 150000.0


func fly(actor: Trial.Craft, measured: Dictionary) -> void:
	var path := Trial.Forecast.new()
	var until: float = measured.arrival_s + 4500.0
	check("capture.chart", path.rehearse(actor.state, CLOCK, until, measured), true)
	check("capture.frames", path.burns.map(func(item): return item.primary), ["orra", "star", "vela"])
	check("capture.firings", path.events.filter(func(item): return item.kind == "CUTOFF").size(), 3)
	var orders := Trial.Queue.new()
	check("capture.nodes", orders.command(actor, "replace", {"nodes": measured.nodes}), true)
	check("capture.armed", orders.command(actor, "arm"), true)
	var start_fuel: float = actor.state.burned_kg
	var receipts := []
	var record := func(kind, _time):
		if kind.begins_with("Maneuver complete"):
			var s := actor.state
			receipts.append({"position_m": s.position_m.duplicate(), "velocity_mps": s.velocity_mps.duplicate(),
				"epoch_s": s.tick / float(s.hz), "primary": System.primary(s.environment)})
	check("capture.advance", orders.advance(actor, until, record), true)
	check("capture.receipts", receipts.size(), 3)
	if receipts.size() != 3:
		return
	var history: Array = orders.snapshot().history
	var spent := 0.0
	for k in 3:
		var trace: Array = measured.firings[k]
		check("capture.command" + str(k), trace.front().command == measured.nodes[k], true)
		check("capture.cutoff" + str(k), trace.back() == receipts[k], true)
		spent += history[k].spent_mps
	check("capture.dv", spent, measured.required_mps, 1e-8)
	check("capture.mass", actor.state.burned_kg - start_fuel, measured.fuel_kg, 1e-6)
	check("capture.primary", System.primary(actor.state.environment), "vela")
	check("capture.low", actor.state.periapsis_m, TARGET, Finite.AIM_M)
	check("capture.high", actor.state.apoapsis_m, TARGET, Finite.AIM_M)
	var end := path.at(path.end_s)
	check("capture.position", F.norm(F.add(actor.state.position_m, end.position_m, -1.0)), 0.0, 0.02)
	check("capture.velocity", F.norm(F.add(actor.state.velocity_mps, end.velocity_mps, -1.0)), 0.0, 1e-4)


func run() -> void:
	var actor := configure("orra", 120000.0)
	actor.reference = Reference.new(CLOCK)
	var initial := actor.snapshot()
	var q := request(actor, CLOCK, "vela", TARGET, 0.5, 16)
	var proposal := Planner.solve(q).rehearsal(q.window.revision)
	check("capture.preview", proposal.get("ok"), true)
	if not proposal:
		return
	var before := proposal.duplicate(true)
	var scales := PackedFloat64Array([0.0, 0.5, 0.5, 0.75, 1.5])
	var measured := Search.refine(actor, CLOCK, proposal, scales, func(): return false)
	check("capture.physical", measured.ok, true)
	check("capture.untouched", actor.snapshot() == initial, true)
	check("capture.estimate", proposal == before, true)
	if not measured.ok:
		print(measured.reason)
		return
	check("capture.speed", measured.speed_mps, 0.0, Finite.MATCH_MPS)
	check("capture.altitude", measured.distance_m, 0.0, Finite.AIM_M)
	check("capture.converged", measured.converged, true)
	check("capture.detached", bytes_to_var(var_to_bytes(measured)) == measured, true)
	var review: Dictionary = measured.capture_search
	check("capture.before_speed", review.baseline.speed_mps > Finite.MATCH_MPS, true)
	check("capture.before_distance", review.baseline.distance_m, 0.0, Finite.AIM_M)
	check("capture.improved", review.improved, true)
	check("capture.winner", review.selected_scale, 0.75)
	check("capture.scales", review.attempts.map(func(item): return item.scale), [0.5, 0.75])
	if review.attempts.size() != 2:
		return
	var half: Dictionary = review.attempts[0]
	var selected: Dictionary = review.attempts[1]
	check("capture.first", half.ok and half.score > 1.0 and half.score < review.baseline.score, true)
	check("capture.last", selected.ok and selected.score <= 1.0, true)
	check("capture.selection", selected.distance_m > half.distance_m and selected.speed_mps < half.speed_mps, true)
	check("capture.measured", selected.speed_mps, measured.speed_mps, 1e-12)
	check("capture.apsides", selected.distance_m, maxf(absf(measured.periapsis_m - TARGET),
		absf(measured.apoapsis_m - TARGET)), 1e-9)
	fly(actor, measured)


func _initialize() -> void:
	run()
	print("DONE ", count)
	quit(1 if failed else 0)
