extends "res://tests/flightline.gd"
## Follow the actual assembled rocket through staging, switch the selected body,
## archive during a burn and a coast, and intercept controls without teleporting.


func _initialize() -> void:
	var line := Line.new()
	var designs := Library.new()
	check("guide_empty", line.guide(150000.0), false)
	check("guide_launch", line.launch(designs.bench.snapshot()), true)
	check("guide_nan", line.guide(NAN), false)
	check("guide_150", line.guide(150000.0), true)
	check("guide_origin", line.computer().active(), true)
	check("guide_state", line.advance(3.125), true)
	reopen(line, "guide_burn")
	var saved := line.snapshot()
	var bad := saved.duplicate(true)
	bad.flights[0].pilot.program.tick += 2
	check("guide_stale", line.restore(bad), false)
	check("guide_retain", line.snapshot() == saved, true)
	check("guide_reject", line.command("roll", 1.1), false)
	check("guide_continue", line.computer().active(), true)
	check("guide_instrument", line.command("analysis", 1), true)
	check("guide_instrument_active", line.computer().active(), true)
	check("guide_manual", line.command("cut"), true)
	check("guide_cancelled", line.computer().active(), false)
	check("guide_no_power", line.active().state.controls.throttle, 0.0)
	check("guide_reload", line.restore(saved), true)
	check("guide_coast", line.advance(216.875), true)
	check("guide_keep_booster", line.pieces().size(), 2)
	check("guide_tracking", line.select(0, 1), true)
	check("guide_spent", line.computer() == null, true)
	check("guide_no_primary", line.guide(150000), false)
	reopen(line, "guide_secondary")
	check("guide_follow", line.advance(151.0), true)
	check("guide_both_epochs", line.active().state.elapsed_s, 371.0, 1e-8)
	check("guide_return", line.select(0), true)
	check("guide_complete", line.computer().status, "Orbit established")
	check("guide_level", line.active().state.phase, "orbit")
	check("guide_periapsis", line.active().state.periapsis_m, 150000, 300.0)
	check("guide_apoapsis", line.active().state.apoapsis_m, 150000, 300.0)
	var flown: Array = line.current().events
	var prior := 0.0
	var ordered := true
	var stages := 0
	var separated := 0
	for event in flown:
		if event.time < prior:
			ordered = false
		prior = event.time
		if event.kind.begins_with("Stage "):
			stages += 1
		if event.kind == "Separated":
			separated += 1
	check("guide_order", ordered, true)
	check("guide_stages", stages, 2)
	check("guide_releases", separated, 1)
	reopen(line, "guide_finished")
	var alternate := Line.new()
	check("guide_other_restore", alternate.restore(saved), true)
	check("guide_batch", alternate.advance(367.875), true)
	check("guide_events", alternate.current().events == flown, true)
	check("guide_replay", alternate.active().state.periapsis_m, line.active().state.periapsis_m, 1e-5)
	print("DONE ", count)
	quit(1 if failed else 0)
