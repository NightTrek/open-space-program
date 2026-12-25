extends "res://tests/sandbox_day.gd"
## Build two rockets from the blank sandbox through the shipping controls.
## Each phase starts another Godot process sharing just the disposable save.


func _build(vehicle: String, hardware: Array, show_sets := false) -> bool:
	await click("Nav/New")
	await text_in("Workshop/Title", vehicle)
	if not await _attach("pod", 0):
		return false
	await click("Workshop/Browse/Sets")
	check("set.visible", app.panels.Workshop.popup.visible, true)
	if failed:
		return false
	if show_sets:
		await capture("propellant_sets")
	await click("Workshop/Overlay/" + hardware[2])
	var panel = app.panels.Workshop
	check("set.filtered", panel.shelf.results.map(func(p): return p.id), hardware)
	check("set.no_auto_build", app.session.library.bench.resolved().parts.size(), 1)
	if failed:
		return false
	for i in 3:
		await click("Workshop/Browse/Part%d" % i)
		await click("Workshop/Inspector/Below")
		await click("Workshop/Inspector/Commit")
		var bench = app.session.library.bench
		check("set.attach." + hardware[i], bench.item(bench.selected).part_id, hardware[i])
	await click("Workshop/Frame")
	check("set.powered", panel.stats.engines, 1)
	check("set.lift", panel.stats.twr > 1.0, true)
	check("set.clear", panel.stats.problems, [])
	return not failed


func _launch() -> void:
	if not await _build("Daybreak", ["ethanol_160", "oxygen_160", "cinderleaf_160"], true):
		return
	await click("Workshop/Browse/Part2")
	await click("Workshop/Browse/Details")
	check("card.motor", app.panels.Workshop.popup.record.id, "cinderleaf_160")
	await capture("propellant_specs")
	await click("Workshop/Overlay/Close")
	# Adjust only the fuel tank, then inspect the projected excess oxygen.
	await click("Workshop/Inspector/Prev")
	await click("Workshop/Inspector/Prev")
	await click("Workshop/Inspector/Adjust")
	await text_in("Workshop/Inspector/Fill", "50")
	await click("Workshop/Inspector/Apply")
	var plan = app.session.library.bench
	check("fill.independent", [plan.item(2).fill, plan.item(3).fill], [0.5, 1.0])
	check("fill.estimate", absf(app.panels.Workshop.stats.burn_s - 30.0) < 1e-8, true)
	await capture("propellant_balancing")
	await click("Workshop/Analysis")
	await click("Workshop/Overlay/Feeds")
	check("fill.feed_card", app.panels.Workshop.popup.mode, "Feeds")
	check("fill.leftover", app.get_node("Workshop/Overlay/FeedCard/Amount1").text.contains("900.00"), true)
	await capture("propellant_cutoff")
	await click("Workshop/Overlay/Close")
	await click("Workshop/SaveDesign")
	await click("Workshop/Fly")
	check("deck.open", app.page, "Range")
	line = app.session.line
	await click("Range/Power/Full")
	await click("Range/Power/Stage")
	await _jump("5")
	var craft = line.active()
	check("deck.liftoff", craft.state.vertical_mps > 0.0 and craft.state.contact_count == 0, true)
	check("deck.departed", line.current().events.any(func(e): return e.kind == "Liftoff"), true)
	check("deck.usage", craft.state.fuel_kg < 2400.0 and craft.state.thrust_n > 0.0, true)
	await click("Range/Measure")
	await click("Range/Report/Propellants")
	check("sensors.components", app.get_node("Range/Report/Mixtures").is_visible_in_tree(), true)
	await capture("propellant_stores")
	await click("Range/Report/Focus1")
	check("sensors.motor", app.get_node("Range/Report/Mixtures/FeedCard/Title").text.contains("Cinderleaf"), true)
	check("sensors.oxygen", app.get_node("Range/Report/Mixtures/FeedCard/Rate1").text.contains("30.00"), true)
	await capture("propellant_firing")
	await click("Range/Report/Loads")
	check("sensors.return", app.get_node("Range/Report/Analyze").is_visible_in_tree(), true)
	await click("Range/Report/Close")
	await click("Nav/Save")
	check("save.powered", FileAccess.file_exists(app.slot + ".workshop"), true)


func _resume() -> void:
	await click("Nav/Restore")
	check("restore.page", app.page, "Range")
	line = app.session.line
	var craft = line.active()
	if not craft:
		return
	check("restore.tick", craft.state.tick, 600)
	check("restore.name", craft.state.name, "Daybreak")
	check("restore.burning", craft.state.thrust_n > 0.0, true)
	var before: Dictionary = craft.propellants().contents_kg
	check("restore.ratio", absf((1800.0 - before.oxygen) / (600.0 - before.ethanol) - 1.5) < 1e-9, true)
	await click("Range/Power/Cut")
	await _jump("1")
	check("cut.no_draw", craft.propellants().contents_kg, before)
	await click("Range/Power/Full")
	await _jump("1")
	check("restart.both", craft.propellants().contents_kg.oxygen < before.oxygen and
		craft.propellants().contents_kg.ethanol < before.ethanol, true)
	await _jump("26")
	check("stop.starved", craft.state.starved and craft.state.thrust_n == 0.0, true)
	check("stop.fuel", craft.state.parts[1].fuel_kg, 0.0)
	check("stop.oxidizer", absf(craft.state.parts[2].fuel_kg - 900.0) < 1e-7, true)
	check("stop.burned", absf(craft.state.burned_kg - 1500.0) < 1e-7, true)
	check("stop.event", line.current().events.any(func(e): return e.kind == "Fuel depleted"), true)
	await click("Range/Measure")
	await click("Range/Report/Propellants")
	await click("Range/Report/Focus1")
	check("stop.explained", app.get_node("Range/Report/Mixtures/FeedCard/Status").text.contains("Ethanol"), true)
	await capture("propellant_starvation")
	await click("Range/Report/Close")
	await click("Nav/Save")


func _second() -> void:
	await click("Nav/Restore")
	line = app.session.line
	check("restore.starved", line.active() and line.active().state.starved, true)
	if failed:
		return
	await click("Nav/Workshop")
	if not await _build("Foxglove", ["ethanol_125", "nitrous_125", "bellvine_125"]):
		return
	await click("Workshop/Inspector/Prev")
	await click("Workshop/Inspector/Adjust")
	await click("Workshop/Inspector/Enabled")
	check("nitrous.isolated", app.panels.Workshop.stats.thrust_n, 0.0)
	check("nitrous.remedy", app.panels.Workshop._status.text.contains("Nitrous oxide"), true)
	await click("Workshop/Undo")
	check("nitrous.reconnected", app.panels.Workshop.stats.thrust_n > 0.0, true)
	await click("Workshop/Fly")
	check("second.launch", line.flights.size(), 2)
	await click("Range/Power/Guide")
	await click("Range/Time/Speed0")
	await _jump("5")
	var craft = line.active()
	check("second.guidance", line.computer().active(), true)
	check("second.name", craft.state.name, "Foxglove")
	check("second.liftoff", craft.state.vertical_mps > 0.0 and craft.state.contact_count == 0, true)
	check("second.departed", line.current().events.any(func(e): return e.kind == "Liftoff"), true)
	var remaining: Dictionary = craft.propellants().contents_kg
	check("second.chemistry", remaining.has("nitrous") and not remaining.has("oxygen"), true)
	check("second.ratio", absf((1800.0 - remaining.nitrous) / (400.0 - remaining.ethanol) - 4.5) < 1e-8, true)
	check("second.first_retained", absf(line.flights[0].bodies[0].state.fuel_kg - 900.0) < 1e-7, true)
	await capture("propellant_guidance")
	await click("Nav/Save")
	await click("Nav/Restore")
	check("second.both_saved", app.session.line.flights.size(), 2)
	check("second.exact_restore", app.session.line.active().propellants().contents_kg, remaining)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://propellant-day.json"
	root.add_child(app)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if not args.is_empty() else "propellant_launch"
	check(phase + ".boot", app.name, "Sandbox")
	match phase:
		"propellant_launch": await _launch()
		"propellant_resume": await _resume()
		"propellant_second": await _second()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
