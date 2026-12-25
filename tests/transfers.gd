extends "res://tests/program.gd"
# Fly a real finite-burn transfer; the second process never sees the preview.


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://test-transfers.json"
	root.add_child(app)
	await process_frame
	if not app.has_node("Map/Plan"):
		check("planner_open", false, true)
		quit(1)
		return
	var phase := OS.get_cmdline_user_args()[0]
	match phase:
		"plot":
			await click("Home/Launch")
			await click("Flight/Jump")
			await click("Nav/Map")
			await click("Map/Plan")
			check("planner_open", app.page, "Plan")
			var before: Dictionary = app.world.snapshot()
			await click("Plan/Add")
			check("node", app.panels.Plan.nodes.size(), 1)
			await click("Plan/Preview")
			check("forecast", app.panels.Plan.result.ok, true)
			check("no_mutation", app.world.snapshot() == before, true)
			await click("Plan/Remove")
			check("removed", app.panels.Plan.nodes.size(), 0)
			await click("Plan/Solve")
			check("solution", app.panels.Plan.result.get("reason", ""), "")
			check("predicted_nodes", app.panels.Plan.nodes.size() >= 2, true)
			check("orbit_unchanged", app.world.snapshot() == before, true)
			await capture("transfer")
			await click("Plan/Commit")
			check("pending", app.world.queue().pending(), true)
			await click("Plan/Step")
			check("ignition", app.world.queue().active, true)
			await click("Nav/Save")
			check("plan_saved", FileAccess.file_exists(app.slot), true)
		"rendezvous":
			await click("Nav/Restore")
			if not app.world.active():
				check("loaded", false, true)
				quit(1)
				return
			check("burn_restored", app.world.queue().active, true)
			await click("Nav/Map")
			await click("Map/Plan")
			await click("Plan/Finish")
			check("completed", app.world.queue().pending(), false)
			var rel: Dictionary = app.world.relative()
			check("one_km", absf(rel.distance_m - 1000.0) < 1.0, true)
			check("speed", rel.relative_mps < 0.01, true)
			check("spent", app.world.active().state.burned_kg > 0, true)
			check("cargo", app.world.exchange.cargo_g(app.world.pod_tag(0)), 200000)
			await capture("stand-off")
			await click("Nav/Save")
			check("arrival_saved", FileAccess.file_exists(app.slot), true)
		_:
			check("unknown_stage", phase, "plot or rendezvous")
	print("DONE ", count)
	quit(1 if failed else 0)
