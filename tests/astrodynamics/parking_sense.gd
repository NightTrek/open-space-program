extends "res://tests/astrodynamics/parking_preview.gd"
## Follow each physical outward release without applying a second
## reversal to the parent-centred Lambert reference velocity.


func run() -> void:
	var actor := configure("vela", 150000.0)
	var q := request(actor, 525.0, "orra", 120000.0, 0.4, 16)
	var waits := q.window.departures_s
	q.window.departures_s = PackedFloat64Array([waits[10]])
	q.window.branch = Transfer.Branch.OPPOSITE
	check("sense.default", q.follow_release, false)
	q.follow_release = true
	var out := Planner.solve(q)
	check("sense.retro", out.status, Planner.Status.INSUFFICIENT_FUEL)
	if not out.selected:
		print("REJECTED ", out.reason)
		return
	var candidate := out.selected
	var c := candidate.cruise
	var normal := F.cross(c.initial.position_m, F.add(c.initial.velocity_mps, c.departure_delta_mps))
	check("sense.normal", normal[0] > 0.0, true)
	check("sense.boundary", candidate.boundary.branch, Transfer.Branch.NEAREST)
	check("sense.continue", c.branch, Transfer.Branch.NEAREST)
	check("sense.fuel", out.deficit_mps, candidate.required_mps - q.drive.available_mps, 1e-8)
	check("sense.no_live", out.rehearsal(q.window.revision).is_empty(), true)
	q.window.branch = Transfer.Branch.BOTH
	q.window.departures_s.append(waits[12])
	var both := Planner.solve(q)
	check("sense.both", both.status, Planner.Status.OK)
	check("sense.kept", both.candidates.any(func(path): return path.required_mps == candidate.required_mps), true)
	check("sense.distinct", both.selected.required_mps < candidate.required_mps, true)
	var chart := Trial.Forecast.new()
	check("sense.chart", chart.build(actor.state, 525.0, out.preview.arrival_s + 200.0, out.preview.nodes), true)
	check("sense.frames", chart.burns.map(func(item): return item.primary), ["vela", "star", "orra"])
	check("sense.low", chart.legs.back().coast.peri_m, 120000.0, 0.01)
	check("sense.high", chart.legs.back().coast.apo_m, 120000.0, 0.01)


func _initialize() -> void:
	run()
	print("DONE ", count)
	quit(1 if failed else 0)
