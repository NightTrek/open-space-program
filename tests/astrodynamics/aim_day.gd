extends "res://tests/astrodynamics/gravity_day.gd"
## Use the same physical ascent as the longer journey. Request a closest
## altitude through the visible search controls and replay the result
## independently of the search worker. No burn is queued or flown.
const AIM := STUDY + "Aiming/"


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("aim." + id, actual, expected)


func _trial() -> void:
	var start := await _open_study(false)
	if not start:
		return
	check("original", instrument.result.get("status", ""), "collision")
	check("entry", instrument.has_node("Aim"), true)
	if failed:
		return
	var original: Dictionary = instrument.result.duplicate(true)
	await click(STUDY + "Aim")
	var search = instrument.get_node_or_null("Aiming")
	check("open", search and search.is_visible_in_tree(), true)
	if failed:
		return
	check("initial_disabled", search.get_node("Preview").disabled, true)
	await text_in(AIM + "Intervals", "3.5")
	await click(AIM + "Run")
	check("whole", search.get_node("Intervals").has_focus() and not search.working(), true)
	await text_in(AIM + "Intervals", "2")
	await text_in(AIM + "Altitude", "120")
	await text_in(AIM + "Tolerance", "0.1")
	await text_in(AIM + "Low", "-14")
	await text_in(AIM + "High", "0")
	await click(AIM + "Run")
	check("started", search.working() or not search.result.is_empty(), true)
	await _settle_study()
	var report: Dictionary = search.result
	check("status", report.get("status", ""), "solved")
	if not report.get("ok", false):
		print("UNAVAILABLE ", search.get_node("Reason").text)
		return
	var hit: Dictionary = report.selected.duplicate(true)
	check("altitude_bound", absf(hit.altitude_m - 120000.0) + hit.uncertainty_m <= 0.1, true)
	check("offset", absf(hit.offset_mps + 10.3826437) < 0.00001, true)
	check("time", absf(hit.elapsed_s - 5491.39272) < 0.001, true)
	check("bracket", report.trials.all(func(row): return -14.0 <= row.offset_mps and row.offset_mps <= 0.0), true)
	check("contact", report.trials.any(func(row): return row.status == "contact"), true)
	check("measured", report.trials.all(func(row): return row.status != "contact" or not row.matched), true)
	check("review", not search.get_node("Preview").disabled, true)
	check("study_unchanged", instrument.result == original, true)
	check("no_command", line.snapshot() == start.initial, true)
	await inspect("aim_solved")
	print("OBSERVED offset ", hit.offset_mps, " m/s, altitude ", hit.altitude_m, " m, after ", hit.elapsed_s,
		" s, ", report.trials.size(), " trials, error estimate ", hit.uncertainty_m, " m")
	var replay: Dictionary = report.comparison.first_approach.duplicate(true)
	await click(AIM + "Preview")
	await _settle_study()
	check("reviewed", not search.visible and instrument.is_visible_in_tree(), true)
	check("result", instrument.result.get("ok", false), true)
	if not instrument.result.get("ok", false):
		print("UNAVAILABLE ", instrument.get_node("Notice").text)
		return
	var first: Dictionary = instrument.result.first_approach
	check("full_precision", first.altitude_m, hit.altitude_m)
	check("fresh", first.altitude_m, replay.altitude_m)
	check("same_pass", first.elapsed_s, hit.elapsed_s)
	check("display", absf(instrument.get_node("Forward").text.to_float() - hit.offset_mps) < 0.000001, true)
	check("commands", not line.burns().active() and line.burns().view(line.active()).nodes.is_empty(), true)
	await click(STUDY + "Height")
	await click(STUDY + "Event")
	await inspect("aim_height")
	await click(STUDY + "Back")
	check("return", atlas.console.is_visible_in_tree(), true)
	check("pin", atlas.cursor_s, start.pin)
	check("proposal", atlas.solution == start.offer, true)
	check("isolated", line.snapshot() == start.initial, true)
	check("save", _separate(), true)
