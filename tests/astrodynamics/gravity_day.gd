extends "res://tests/atlas_day.gd"
## Compare a predicted impact with a commanded, finite-burn transfer. All
## entries come from sandbox controls, including the diagnostic offset.
const STUDY := "Range/Atlas/Gravity/"
const LOGBOOK := "user://gravity-day.receipt"
var instrument


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "GRAVITY." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://gravity-day.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()
	if phase.has("gravity_firing"):
		await _firing()
	elif phase.has("gravity_witness"):
		await _witness()
	elif phase.has("gravity_arrival"):
		await _arrival()
	else:
		await _trial()
	print("DONE ", count)
	quit(1 if failed else 0)


func _settle_study() -> void:
	while atlas.working():
		await process_frame
	await process_frame


func _open_study(record_entry: bool) -> Dictionary:
	var neighbor := FileAccess.open(app.slot, FileAccess.WRITE)
	neighbor.store_string(NEIGHBOR)
	neighbor.close()
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("ascent", line.computer().status, "Orbit established")
	check("origin", line.active().state.name, "Spire")
	check("clock", line.clock_s, 420.0)
	if not await _chart("search"):
		return {}
	var initial := line.snapshot()
	await click(PANEL + "Transfer")
	await click(PANEL + "Find")
	check("window", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		print(atlas.warning)
		return {}
	var offer: Dictionary = atlas.solution.duplicate(true)
	var pin: float = atlas.cursor_s
	check("target", offer.destination, "skein")
	check("impulses", offer.nodes.size(), 2)
	check("coast", not offer.finite, true)
	check("eligible", not app.get_node(PANEL + "Gravity").disabled, true)
	if record_entry:
		await inspect("gravity_entry")
	await click(PANEL + "Gravity")
	instrument = deck.get_node_or_null("Atlas/Gravity")
	check("opened", instrument and instrument.is_visible_in_tree() and not atlas.console.visible, true)
	if failed:
		return {}
	await _settle_study()
	return {"initial": initial, "offer": offer, "pin": pin}


func _trial() -> void:
	var start := await _open_study(true)
	if not start:
		return
	var initial: Dictionary = start.initial
	var offer: Dictionary = start.offer
	var pin: float = start.pin
	var report: Dictionary = instrument.result
	check("partial", report.get("status", ""), "collision")
	if not report.get("contact"):
		print(instrument.get_node("Notice").text)
		return
	check("epoch", report.start_s, atlas.prediction().legs[1].start_s)
	check("contact.body", report.contact.body_key, atlas.frames.key("skein"))
	check("contact.time", absf(report.contact.elapsed_s - 5003.24277) < 0.001, true)
	check("contact.coverage", report.contact.time_s, report.last_s)
	var point: Dictionary = report.contact.point
	check("contact.two_body", point.two_body.altitude_m > 390000, true)
	check("contact.atlas", point.forecast.altitude_m > 345000, true)
	check("contact.selected", absf(point.altitude_m) < 0.02, true)
	check("contact.bounded", report.bounded_motion, true)
	check("contact.delta", point.forecast_separation_m > 300000, true)
	var witness_s: float = report.contact.epoch_s
	print("OBSERVED impact ", witness_s, " s, restricted altitude ", point.altitude_m, " m, atlas ", point.forecast.altitude_m, " m, Kepler ", point.two_body.altitude_m, " m")
	await inspect("gravity_contact")
	await text_in(STUDY + "Forward", "-10")
	check("edit.clears", instrument.result.is_empty(), true)
	await click(STUDY + "Run")
	await _settle_study()
	var adjusted: Dictionary = instrument.result
	check("edit.clear", adjusted.get("ok", false), true)
	if not adjusted.get("closest"):
		print(instrument.get_node("Notice").text)
		return
	var pass_m: float = adjusted.closest.altitude_m
	check("edit.altitude", absf(pass_m - 112416.839) < 0.05, true)
	check("edit.time", absf(adjusted.closest.elapsed_s - 5482.74069) < 0.001, true)
	check("edit.impulse", absf(System.F.norm(adjusted.adjustment_mps) - 10.0) < 1e-10, true)
	await inspect("gravity_flyby")
	await click(STUDY + "Accuracy")
	await text_in(STUDY + "Settings/Samples", "2")
	await click(STUDY + "Settings/Apply")
	await _settle_study()
	var sparse: Dictionary = instrument.result
	check("edit.sparse", sparse.get("ok", false), true)
	if failed:
		return
	check("edit.independent", sparse.closest.altitude_m, pass_m)
	check("edit.mesh", sparse.steps, adjusted.steps)
	check("edit.fewer_marks", sparse.points.size() < adjusted.points.size(), true)
	await click(STUDY + "Bodies")
	var extras := []
	for box in instrument.get_node("Settings/Sources/Rows").get_children():
		if box.get_meta("body_id") in ["orra", "star"]:
			extras.append(str(app.get_path_to(box)))
	check("extras.choices", extras.size(), 2)
	for path in extras:
		await click(path)
	await click(STUDY + "Settings/Apply")
	await _settle_study()
	var many: Dictionary = instrument.result
	check("extras.applied", many.get("ok", false), true)
	if failed:
		return
	check("extras.sources", many.perturber_keys.size(), 3)
	check("extras.moon", many.target_key, atlas.frames.key("skein"))
	check("extras.changed", absf(many.closest.altitude_m - pass_m) > 10, true)
	print("OBSERVED adjusted ", pass_m, " m at ", adjusted.closest.elapsed_s, " s, extra sources ", many.closest.altitude_m, " m")
	await click(STUDY + "Reset")
	await _settle_study()
	check("reset.nominal", instrument.result.get("status", ""), "collision")
	check("reset.clear", instrument.result.get("perturber_keys", []), [atlas.frames.key("skein")])
	await click(STUDY + "Back")
	check("dismiss", not instrument.visible and atlas.plot.visible, true)
	check("map.pin", atlas.cursor_s, pin)
	check("map.pristine", atlas.solution == offer, true)
	check("map.no_action", line.snapshot() == initial, true)
	check("map.no_plan", line.burns().view(line.active()).nodes.is_empty(), true)
	if not failed:
		await _authorize(witness_s, initial)


func _authorize(witness_s: float, initial: Dictionary) -> void:
	await click(PANEL + "Refine")
	await _settle_study()
	var live: Dictionary = atlas.solution.duplicate(true)
	check("finite.rehearsal", live.get("finite", false), true)
	if not live.get("finite", false):
		return
	var at_contact: Dictionary = atlas.prediction().at(witness_s - atlas.prediction().world_s)
	check("finite.body", at_contact.get("primary", ""), "skein")
	check("finite.clear", at_contact.get("altitude_m", 0.0) > 0.0, true)
	print("OBSERVED finite rehearsal at diagnostic contact ", at_contact.altitude_m, " m")
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	check("planner.open", planner and planner.visible and not atlas.visible, true)
	if not planner:
		return
	await _wait()
	check("planner.untouched", line.snapshot() == initial, true)
	check("planner.measured", planner.trace.get("measured", false), true)
	await _desk("UsePair")
	check("planner.unarmed", not line.burns().active(), true)
	check("planner.commands", planner.reading.nodes.size(), 2)
	check("planner.schedule", planner.reading.nodes.front().epoch_s, live.nodes.front().epoch_s)
	await _desk("Arm")
	check("planner.active", line.burns().active(), true)
	await click("Nav/Save")
	var file := FileAccess.open(LOGBOOK, FileAccess.WRITE)
	file.store_string(JSON.stringify({"kg": line.active().state.fuel_kg, "cost": live.fuel_kg,
		"end": live.arrival_s, "pe": live.periapsis_m, "ap": live.apoapsis_m,
		"witness_s": witness_s, "altitude_m": at_contact.altitude_m}, "", true, true))
	file.close()


func _firing() -> void:
	if not await _restore("fire"):
		return
	check("fire.armed", line.burns().active(), true)
	await _open()
	await _desk("ToNode")
	await text_in(_path("Interval"), "7.125")
	await _desk("Advance")
	check("fire.power", line.active().state.thrust_n > 0.0, true)
	check("fire.injection", planner.reading.progress.achieved_mps > 0, true)
	await click("Nav/Save")


func _witness() -> void:
	if not await _restore("coast"):
		return
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LOGBOOK))
	check("coast.engine", line.active().state.thrust_n > 0.0, true)
	var jump := String.num(expected.witness_s - line.clock_s, 10)
	await _advance(jump)
	var interval: LineEdit = app.get_node("Range/Time/Interval")
	check("coast.interval", interval.text, jump)
	check("coast.visible", interval.get_scroll_offset(), 0.0)
	check("coast.full_precision", interval.tooltip_text.contains(jump), true)
	var s: Dictionary = line.active().state
	check("coast.when", absf(line.clock_s - expected.witness_s) < 1e-7, true)
	check("coast.primary", line.primary_id(), "skein")
	check("coast.one", line.burns().view(line.active()).history.size(), 1)
	check("coast.active", line.burns().active(), true)
	check("coast.flight", s.contact_count == 0 and s.altitude_m > 0, true)
	var motion: float = System.F.norm(s.velocity_mps) / s.hz
	check("coast.measurement", absf(s.altitude_m - expected.altitude_m) <= motion + 0.001, true)
	print("OBSERVED live height at diagnostic contact ", s.altitude_m, " m, nominal ", expected.altitude_m, " m, one tick ", motion, " m")
	await click("Range/Map")
	check("coast.chart", deck.chart.primary_name, "Skein")
	await inspect("gravity_witness")
	await click("Nav/Save")


func _arrival() -> void:
	if not await _restore("capture"):
		return
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LOGBOOK))
	await _advance(str(ceilf(expected.end - line.clock_s + 4500.0)))
	var s: Dictionary = line.active().state
	check("capture.primary", line.primary_id(), "skein")
	check("capture.orbit", s.phase, "orbit")
	check("capture.ap", absf(s.apoapsis_m - expected.ap) < 1.0, true)
	check("capture.pe", absf(s.periapsis_m - expected.pe) < 1.0, true)
	check("capture.cost", absf(expected.kg - s.fuel_kg - expected.cost) < 0.00001, true)
	check("capture.receipts", line.burns().view(line.active()).history.size(), 2)
	check("capture.done", line.burns().status, "Maneuver complete")
	check("capture.released", line.current().primary_key(1).body_id, "vela")
	print("OBSERVED flown ", expected.kg - s.fuel_kg, " kg to ", s.periapsis_m, " x ", s.apoapsis_m, " m")
	await click("Nav/Save")
	await click("Nav/Backup")
	check("capture.backup", app.session.line.burns().active(), true)
	await click("Nav/Restore")
	check("capture.resumed", app.session.line.active().state.period_s, s.period_s)
	check("capture.storage", _separate(), true)
