extends "res://tests/program.gd"
# Exercise the combined yard, fleet and economic ledger through the real UI.
func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://test-dispatch.json"
	root.add_child(app)
	await process_frame
	if not app.has_node("Nav/Trade") or not app.has_node("Home/Prepare"):
		check("cargo_controls", false, true)
		quit(1)
		return
	var f = app.world
	var phase := OS.get_cmdline_user_args()[0]
	match phase:
		"manifest":
			await click("Home/Prepare")
			check("deck", app.page, "Trade")
			var s: Dictionary = f.active().state
			check("on_pad", s.phase, "pad")
			var tag: String = f.pod_tag(0)
			check("tag", f.exchange.cargo_g(tag), 200000)
			var before: float = s.mass_kg
			await click("Trade/Unload")
			check("empty", f.exchange.cargo_g(tag), 0)
			check("lighter", f.active().state.mass_kg, before - 200.0)
			await click("Trade/Refill")
			check("heavier", f.active().state.mass_kg, before)
			await click("Trade/Accept")
			check("contract", f.exchange.state.contracts.size(), 1)
			check("escrow", f.exchange.totals().escrow_mcr, 600000)
			check("no_payment", f.exchange.state.balance_mcr.carrier, 0)
			await capture("shipment")
			await click("Nav/Flight")
			await click("Flight/Guide")
			await click("Flight/Jump")
			check("lift", f.active().state.phase, "orbit")
			check("away", f.exchange.state.pods[tag].port, "")
			await click("Nav/Trade")
			check("no_sale", f.exchange.state.balance_mcr.carrier, 0)
			await click("Nav/Save")
			check("dispatch_disk", FileAccess.file_exists(app.slot), true)
		"transit":
			await click("Nav/Restore")
			if not f.active():
				check("restore_dispatch", false, true)
				quit(1)
				return
			check("contract_saved", f.exchange.state.contracts.size(), 1)
			check("cargo_saved", f.exchange.cargo_g(f.pod_tag(0)), 200000)
			await click("Nav/Trade")
			await click("Trade/Workshop")
			await capture("workshop")
			await click("Trade/Market")
			await capture("market")
			await click("Nav/Map")
			await click("Map/Plan")
			await click("Plan/Solve")
			await click("Plan/Commit")
			await click("Plan/Finish")
			check("cargo_arrival", absf(f.relative().distance_m - 1000.0) < 1.0, true)
			check("still_escrow", f.exchange.totals().escrow_mcr, 600000)
			await click("Nav/Save")
			check("checkpoint", FileAccess.file_exists(app.slot), true)
		"berth":
			await click("Nav/Restore")
			if not app.has_node("Plan/Approach") or not f.active():
				check("approach_controls", false, true)
				quit(1)
				return
			await click("Nav/Map")
			await click("Map/Plan")
			await click("Plan/Approach")
			check("approach_view", app.page, "Port")
			check("active", f.pair().active, true)
			if not f.pair().active:
				quit(1)
				return
			check("guide", f.pair().state.guided, true)
			await click("Port/Coast")
			check("manual_coast", f.pair().state.mode, "coast")
			await click("Port/Guide")
			await click("Port/Step10")
			check("consumption", f.pair().state.fuel_kg > 0, true)
			check("station_present", app.has_node("Port/Station"), true)
			check("station_chosen", app.get_node("Port/Station").loom.visible, true)
			await capture("approach")
			await click("Nav/Save")
			check("approach_saved", FileAccess.file_exists(app.slot), true)
		"unload":
			await click("Nav/Restore")
			if not f.active() or not f.pair().active:
				check("resumed_approach", false, true)
				quit(1)
				return
			await click("Nav/Flight")
			check("resumed_view", app.page, "Port")
			await click("Port/Jump")
			check("attached", f.pair().state.locked, true)
			check("physical_port", f.port(0), "loom")
			check("aboard", f.exchange.cargo_g(f.pod_tag(0)), 200000)
			check("attached_camera", app.get_node("Port/Station").chaser.visible, true)
			await capture("locked")
			await click("Port/Trade")
			await type_digits("Trade/DeliveryKg", "150")
			await click("Trade/Deliver")
			check("partial_cash", f.exchange.state.balance_mcr.carrier, 450000)
			check("partial_inventory", f.exchange.cargo_g(f.pod_tag(0)), 50000)
			check("partial_mass", f.loom.state.mass_kg, 100150.0)
			await capture("partial")
			await click("Nav/Log")
			check("mass_ledger", app.panels.Log.has_method("transferred_kg"), true)
			if not app.panels.Log.has_method("transferred_kg"):
				quit(1)
				return
			check("lock_advisory", app.panels.Log.status_text(), f.pair().state.advisory)
			check("net_delivery", absf(app.panels.Log.transferred_kg() + 150.0) < 0.0001, true)
			await capture("freight_log")
			await click("Nav/Save")
			check("partial_saved", FileAccess.file_exists(app.slot), true)
		"return_trip":
			await click("Nav/Restore")
			if not f.active() or not f.pair().active:
				check("restore_joint", false, true)
				quit(1)
				return
			check("restore_joint", f.pair().state.locked, true)
			await click("Nav/Trade")
			await click("Trade/Deliver")
			check("full_cash", f.exchange.state.balance_mcr.carrier, 600000)
			check("clear", f.exchange.totals().escrow_mcr, 0)
			check("arrival_mass", f.loom.state.mass_kg, 100200.0)
			check("closed", app.get_node("Trade/Deliver").disabled or not app.get_node("Trade/Deliver").visible, true)
			await click("Trade/History")
			await capture("history")
			await click("Nav/Flight")
			await click("Port/Undock")
			check("released", f.pair().state.locked, false)
			await click("Port/Free")
			check("controls_back", app.page, "Flight")
			await click("Flight/Return")
			await click("Flight/Jump")
			check("landed", f.active().state.phase, "landed")
			check("lighter_pod", f.active().state.mass_kg, 700.0)
			check("receipt_kept", f.exchange.state.balance_mcr.carrier, 600000)
			await click("Nav/Save")
			await click("Nav/Restore")
			check("return_saved", f.active().state.phase, "landed")
			check("persisted_cash", f.exchange.state.balance_mcr.carrier, 600000)
			await click("Nav/Log")
			check("returned_empty", absf(app.panels.Log.transferred_kg() + 200.0) < 0.0001, true)
		_:
			check("unknown_stage", phase, "freight journey")
	print("DONE ", count)
	quit(1 if failed else 0)
