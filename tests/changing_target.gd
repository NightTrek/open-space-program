extends "res://tests/program.gd"
# A scheduled departure invalidates a local encounter prediction, even when
# neither the targeting vessel nor the common clock has changed.
const Fleet = preload("res://core/program/fleet.gd")


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(app)
	await process_frame
	var f: Fleet = app.world
	for i in 2:
		check("target_carrier_%d" % i, f.add(Fleet.Route.carrier()), true)
		check("target_orbit_%d" % i, f.command("target", 150000.0 + 50000.0 * i), true)
		check("target_launch_%d" % i, f.command("launch"), true)
	f.advance(1200)
	app.set_rate(0.0)
	app.show_page("Home")
	await click("Nav/Map")
	await click("Map/Plan")
	await click("Plan/NextTarget")
	check("selected_departing", f.targets[1], 0)
	await click("Plan/Solve")
	var panel = app.panels.Plan
	check("compatible", panel.result.get("ok", false), true)
	await click("Nav/Routes")
	await click("Routes/Prev")
	await click("Routes/Skein")
	await click("Routes/Depart")
	check("scheduled", f.route().active(), true)
	await click("Routes/Next")
	await click("Nav/Map")
	await click("Map/Plan")
	check("no_prediction", panel.result.get("ok", false), false)
	check("mixed_frame", f.rendezvous().ok, false)
	check("target_visible", f.target_name().contains("Meridian"), true)
	check("unsupported", panel.get_node("Solve").disabled, true)
	check("no_approach", panel.get_node("Approach").disabled, true)
	await capture("remote_target")
	await click("Plan/Add")
	await click("Plan/Preview")
	check("custom", panel.result.get("ok", false), true)
	check("no_claim", panel.result.get("closest", {}).is_empty(), true)
	await click("Plan/PrevTarget")
	check("loom", f.targets[1], Fleet.LOOM)
	check("new_target", panel.get_node("Solve").disabled, false)
	check("retained", panel.nodes.size() > 0, true)
	print("DONE ", count)
	quit(1 if failed else 0)
