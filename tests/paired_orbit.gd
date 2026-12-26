extends "res://tests/propellant_day.gd"
## Fly a blank-sheet two-stage design with two fuels and separately stored
## oxygen. Each phase resumes from the actual workshop file in a new process.


# Store only the test's reference readings outside the production save. An
# independent process must reconstruct the actual flight from Nav/Restore.
const FORECAST := "user://waypost-rehearsal.bin"
var _planner


func _upper() -> void:
	if not await _build("Waypost", ["propane_160", "oxygen_160", "highwind_160"]):
		return
	await click("Workshop/Inspector/Stages")
	await click("Workshop/Inspector/Later")
	check("upper.ignition", app.session.library.bench.item(4).stage, 1)
	await click("Workshop/Inspector/Attach")
	await click("Workshop/Browse/ClearFilters")
	if not await _attach("split_225", 1):
		return
	await click("Nav/Save")
	check("upper.saved", FileAccess.file_exists(app.slot + ".workshop"), true)


func _lower() -> void:
	await click("Nav/Restore")
	var plan = app.session.library.bench
	check("lower.resumed", plan.item(plan.selected).get("part_id"), "split_225")
	if failed:
		return
	await click("Workshop/Browse/Sets")
	await click("Workshop/Overlay/cinderleaf_225")
	var hardware := ["ethanol_225", "oxygen_225", "cinderleaf_225"]
	for i in 3:
		await click("Workshop/Browse/Part%d" % i)
		await click("Workshop/Inspector/Below")
		await text_in("Workshop/Inspector/Ignition", "0")
		await click("Workshop/Inspector/Commit")
		check("lower.attach." + hardware[i], plan.item(plan.selected).part_id, hardware[i])
	await click("Workshop/Frame")
	var stats: Dictionary = app.panels.Workshop.stats
	check("lower.mass", absf(stats.mass_kg - 14713.03) < 1e-8, true)
	check("lower.clear", stats.problems, [])
	check("lower.stages", stats.stages.size(), 2)
	if failed:
		return
	check("lower.first", absf(stats.stages[0].burn_s - 100.0) < 1e-8, true)
	check("lower.second", absf(stats.stages[1].burn_s - 50.0) < 1e-8, true)
	await capture("paired_stack")
	await click("Workshop/Analysis")
	await click("Workshop/Overlay/Feeds")
	var label := "Workshop/Overlay/FeedCard/Title"
	check("lower.forecast", app.get_node(label).text.contains("Cinderleaf"), true)
	await click("Workshop/Overlay/NextPage")
	check("upper.forecast", app.get_node(label).text.contains("Highwind"), true)
	await click("Workshop/Overlay/PrevPage")
	check("lower.return", app.get_node(label).text.contains("Cinderleaf"), true)
	await click("Workshop/Overlay/Close")
	await click("Workshop/Fly")
	line = app.session.line
	check("paired.launch", app.page, "Range")
	check("paired.stock", line.active().propellants().contents_kg,
		{"ethanol": 4000.0, "propane": 600.0, "oxygen": 7800.0})
	await click("Range/Power/Guide")
	await click("Range/Time/Speed0")
	check("paired.guidance", line.computer().active(), true)
	await click("Nav/Save")


func _climb() -> void:
	await click("Nav/Restore")
	line = app.session.line
	check("ascent.resumed", line.active() and line.computer().active(), true)
	if failed:
		return
	# Guide starts playback. The number of physics ticks before Pause
	# depends on the display. Visit the same ascent epoch on every run.
	await _jump(String.num(105.0 - line.clock_s, 16))
	check("ascent.epoch", line.clock_s, 105.0)
	check("ascent.craft_epoch", line.active().state.elapsed_s, 105.0)
	check("ascent.departure", line.current().events.any(func(e): return e.kind == "Liftoff"), true)
	check("ascent.split", line.current().events.any(func(e): return e.kind == "Separated"), true)
	check("ascent.pieces", line.pieces().size(), 2)
	if failed:
		return
	var live = line.active()
	var retired = line.pieces()[1]
	var balance: Dictionary = live.propellants().contents_kg
	check("ascent.powered", live.state.thrust_n > 0.0 and live.state.altitude_m > 60000.0, true)
	check("ascent.first_empty", retired.state.fuel_kg < 1e-7, true)
	check("ascent.no_ethanol", not balance.has("ethanol"), true)
	check("ascent.ratio", absf(balance.propane * 3.0 - balance.oxygen) < 1e-8, true)
	check("ascent.using_upper", balance.propane > 0.0 and balance.propane < 600.0, true)
	check("ascent.conserved", absf(line.mass_kg() + live.state.burned_kg - 4713.03) < 1e-7, true)
	await capture("paired_release")
	await click("Nav/Save")


func _insert() -> void:
	await click("Nav/Restore")
	line = app.session.line
	check("insert.resumed", line.active() and line.computer().active(), true)
	check("insert.retained", line.pieces().size(), 2)
	if failed:
		return
	await _jump("500")
	var state: Dictionary = line.active().state
	check("insert.status", line.computer().status, "Orbit established")
	check("insert.safe", state.periapsis_m > 80000.0, true)
	check("insert.near_target", absf(state.periapsis_m - 150000.0) < 3000.0 and
		absf(state.apoapsis_m - 150000.0) < 3000.0, true)
	check("insert.coasting", state.thrust_n, 0.0)
	check("insert.remaining", state.fuel_kg > 900.0 and state.fuel_kg < 950.0, true)
	var balance: Dictionary = line.active().propellants().contents_kg
	check("insert.ratio", absf(balance.propane * 3.0 - balance.oxygen) < 1e-8, true)
	check("insert.conserved", absf(line.mass_kg() + state.burned_kg - 4713.03) < 1e-7, true)
	await click("Range/Measure")
	await click("Range/Report/Propellants")
	await click("Range/Report/Focus1")
	check("insert.upper", app.get_node("Range/Report/Mixtures/FeedCard/Title").text.contains("Highwind"), true)
	check("insert.balanced", app.get_node("Range/Report/Mixtures/FeedCard/Limiting").text.contains("Balanced"), true)
	await capture("paired_reserve")
	await click("Range/Report/Close")
	await click("Range/Map")
	check("insert.chart", app.panels.Range.chart.visible, true)
	await capture("paired_orbit")
	await click("Nav/Save")
	await click("Nav/Restore")
	check("insert.reloaded", app.session.line.active().propellants().contents_kg, balance)


func _settle() -> void:
	await process_frame
	while app.panels.Range.busy() or (_planner.visible and _planner.busy()):
		await process_frame


func _path(id: String) -> String:
	return str(app.get_path_to(_planner.find_child(id, true, false)))


func _desk(id: String) -> void:
	await click(_path(id))
	await _settle()


func _open_desk(tag: String) -> bool:
	await click("Nav/Restore")
	line = app.session.line
	check(tag + ".restored", app.page, "Range")
	if failed:
		return false
	check(tag + ".craft", line.active().state.name, "Waypost")
	check(tag + ".paused", app.panels.Range.rate, 0.0)
	await press(KEY_N)
	_planner = app.get_node_or_null("Range/Planner")
	check(tag + ".open", _planner and _planner.is_visible_in_tree(), true)
	if failed:
		return false
	await _settle()
	return true


func _program() -> void:
	if not await _open_desk("draft"):
		return
	var initial: Dictionary = line.active().snapshot()
	var propellant: Dictionary = line.active().propellants()
	check("draft.conserved", absf(propellant.contents_kg.propane * 3.0 - propellant.contents_kg.oxygen) < 1e-8, true)
	check("draft.usable", absf(_planner.reading.usable_kg - line.active().state.fuel_kg) < 1e-8, true)
	await text_in(_path("Epoch"), "680")
	await text_in(_path("Forward"), "40")
	await text_in(_path("Normal"), "9")
	await _desk("Apply")
	check("draft.added", _planner.reading.nodes.size(), 1)
	if failed:
		return
	var node: Dictionary = _planner.reading.nodes.front()
	check("draft.vector", [node.epoch_s, node.forward_mps, node.outward_mps, node.normal_mps], [680.0, 40.0, 0.0, 9.0])
	var ideal: float = line.active().state.mass_kg * (1.0 - exp(-41.0 / 3500.0))
	check("draft.instantaneous", absf(_planner.trace.fuel_kg - ideal) < 1e-8, true)
	await text_in(_path("Horizon"), "100")
	await _desk("Preview")
	check("draft.physical", _planner.physical, true)
	check("draft.arrival", _planner.trace.status, "Maneuver complete")
	check("draft.clean", line.active().snapshot() == initial, true)
	check("draft.no_debit", line.active().propellants() == propellant, true)
	check("draft.no_events", line.burns().view(line.active()).history.size(), 0)
	if failed:
		return
	var trace: Dictionary = _planner.trace
	var result: Dictionary = trace.history.front()
	check("draft.goal", absf(result.achieved_mps - 41.0) < 1e-4, true)
	check("draft.overhead", trace.fuel_kg > ideal and trace.fuel_kg < _planner.reading.usable_kg, true)
	check("draft.proof", trace.fuel_kg, result.used_kg)
	check("draft.impulse", trace.impulse_ns > 0.0, true)
	check("draft.propane", absf(propellant.contents_kg.propane - trace.propellants.contents_kg.propane -
		trace.fuel_kg * 0.25) < 1e-9, true)
	check("draft.oxygen", absf(propellant.contents_kg.oxygen - trace.propellants.contents_kg.oxygen -
		trace.fuel_kg * 0.75) < 1e-9, true)
	check("draft.tilt", trace.orbit.inclination_deg > 0.1, true)
	check("draft.higher", trace.orbit.apo_m > 220000.0, true)
	await capture("paired_rehearsal")
	var file := FileAccess.open(FORECAST, FileAccess.WRITE)
	file.store_var({"receipt": result, "forecast": trace.orbit, "initial": propellant.contents_kg,
		"burned_kg": initial.burned_kg, "impulse_ns": initial.impulse_ns,
		"predicted_ns": trace.impulse_ns, "final": trace.propellants.contents_kg})
	file.close()
	await _desk("Arm")
	check("draft.armed", line.burns().active(), true)
	await click("Nav/Save")


func _fire() -> void:
	if not await _open_desk("restart"):
		return
	check("restart.armed", _planner.reading.armed, true)
	check("restart.untouched", _planner.reading.progress.used_kg, 0.0)
	await _desk("ToNode")
	check("restart.epoch", line.clock_s, 680.0)
	# Save three physical ticks into a six-tick steering interval.
	await text_in(_path("Interval"), "0.375")
	await _desk("Advance")
	var live: Dictionary = _planner.reading.progress
	check("restart.burning", _planner.reading.status, "Firing")
	check("restart.thrust", line.active().state.thrust_n > 0.0, true)
	check("restart.actual", live.achieved_mps > 0.0 and live.left_mps > 0.0, true)
	check("restart.time", line.clock_s, 680.375)
	check("restart.charged", live.used_kg > 0.0, true)
	var supplies: Dictionary = line.active().propellants()
	check("restart.both", supplies.flow_kg_s.propane > 0 and supplies.flow_kg_s.oxygen > 0, true)
	check("restart.ratio", absf(supplies.flow_kg_s.propane * 3.0 - supplies.flow_kg_s.oxygen) < 1e-10, true)
	var q: float = line.active().state.thrust_n / 168000.0
	check("restart.at_part_load", q > 0.0 and q < 1.0, true)
	check("restart.loss", absf(line.active().state.flow_kg_s - 48.0 * q * (1.0 + 0.18 * (1.0 - q))) < 1e-10, true)
	await _desk("Results")
	await capture("paired_live")
	await click("Nav/Save")


func _result() -> void:
	if not await _open_desk("receipt"):
		return
	var file := FileAccess.open(FORECAST, FileAccess.READ)
	var reference: Dictionary = file.get_var()
	file.close()
	var spent: float = _planner.reading.progress.used_kg
	check("receipt.burning", line.active().state.thrust_n > 0.0 and spent > 0.0, true)
	check("receipt.tick", line.clock_s, 680.375)
	var saved: Dictionary = line.active().snapshot()
	await text_in(_path("Horizon"), "20")
	await _desk("Preview")
	check("receipt.rehearsed", _planner.physical and _planner.trace.status == "Maneuver complete", true)
	check("receipt.held", line.active().snapshot() == saved, true)
	check("receipt.to_go", absf(_planner.trace.fuel_kg + spent - reference.receipt.used_kg) < 1e-9, true)
	check("receipt.remaining_impulse", absf(_planner.trace.impulse_ns + saved.impulse_ns -
		reference.impulse_ns - reference.predicted_ns) < 1e-7, true)
	if failed:
		return
	await text_in(_path("Interval"), "20")
	await _desk("Advance")
	check("receipt.done", _planner.reading.armed, false)
	check("receipt.once", _planner.reading.history.size(), 1)
	if failed:
		return
	var event: Dictionary = _planner.reading.history.front()
	var state: Dictionary = line.active().state
	var remaining: Dictionary = line.active().propellants().contents_kg
	check("receipt.status", event.outcome, "Maneuver complete")
	check("receipt.impulse_vector", event.delta_mps, reference.receipt.delta_mps)
	check("receipt.impulse_ns", state.impulse_ns - reference.impulse_ns, reference.predicted_ns)
	check("receipt.both_supplies", remaining, reference.final)
	check("receipt.end", event.ended_s, reference.receipt.ended_s)
	check("receipt.forecast_cost", event.used_kg, reference.receipt.used_kg)
	check("receipt.spent", absf(state.burned_kg - reference.burned_kg - event.used_kg) < 1e-9, true)
	check("receipt.propane", absf(reference.initial.propane - remaining.propane - event.used_kg * 0.25) < 1e-9, true)
	check("receipt.oxygen", absf(reference.initial.oxygen - remaining.oxygen - event.used_kg * 0.75) < 1e-9, true)
	check("receipt.apoapsis", absf(state.apoapsis_m - reference.forecast.apo_m) < 1e-5, true)
	check("receipt.periapsis", absf(state.periapsis_m - reference.forecast.peri_m) < 1e-5, true)
	check("receipt.inclination", absf(state.inclination_deg - reference.forecast.inclination_deg) < 1e-9, true)
	check("receipt.coasting", state.thrust_n, 0.0)
	check("receipt.held_stage", line.pieces()[1].state.fuel_kg < 1e-7, true)
	await _desk("Results")
	await capture("paired_receipt")
	await _desk("Return")
	await click("Nav/Save")
	await click("Nav/Restore")
	var reopened = app.session.line
	check("receipt.persisted", reopened.burns().view(reopened.active()).history.front() == event, true)
	check("receipt.tanks", reopened.active().propellants().contents_kg, remaining)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://paired-orbit.json"
	root.add_child(app)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if not args.is_empty() else "paired_upper"
	check(phase + ".boot", app.name, "Sandbox")
	match phase:
		"paired_upper": await _upper()
		"paired_lower": await _lower()
		"paired_climb": await _climb()
		"paired_insert": await _insert()
		"paired_program": await _program()
		"paired_fire": await _fire()
		"paired_result": await _result()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
