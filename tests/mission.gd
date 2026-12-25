extends "res://tests/program.gd"
# One program across independently controllable sea, air, space and radio views.


func checkpoint() -> void:
	await click("Nav/Save")
	var state = app.Archive.read(app.slot)
	check("written", app.Fleet.new().restore(state), true)
	check("time", absf(state.clock_s - app.world.clock_s) < 1e-8, true)


func number(path: String, digits: String) -> void:
	var field: LineEdit = app.get_node(path)
	field.grab_focus()
	field.select_all()
	for ch in digits:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = ch.unicode_at(0)
			event.unicode = event.keycode
			event.pressed = down
			root.push_input(event, true)
	await process_frame


func pilot(seconds: String) -> void:
	await number("Air/Seconds", seconds)
	await click("Air/Jump")
	while app.panels.Air.pending_seconds > 0.0:
		await physics_frame
	await process_frame


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://test-mixed-mission.json"
	root.add_child(app)
	await process_frame
	if not app.has_node("Home/Airfield"):
		check("airfield", false, true)
		quit(1)
		return
	var f = app.world
	var phase := OS.get_cmdline_user_args()[0]
	if phase != "air_manifest":
		await click("Nav/Restore")
		check("aircraft_on_disk", f.aircraft.size() > 0, true)
		if f.aircraft.is_empty():
			quit(1)
			return
	match phase:
		"air_manifest":
			await click("Home/Airfield")
			check("page", app.page, "Airfield")
			await click("Airfield/Prepare")
			check("ready", f.air.active().state.secured, true)
			check("manifest", f.exchange.cargo_g("air-1"), 500000)
			await click("Airfield/Book")
			check("escrow", f.exchange.totals().escrow_mcr, 1500000)
			await capture("airfield")
			await click("Airfield/Cockpit")
			await click("Air/Guide")
			await pilot("45")
			check("en_route", f.air.active().state.surface, "air")
			check("no_port", f.air_port(0), "")
			check("plane_time", f.clock_s, 45.0)
			await capture("island_run")
			await checkpoint()
		"air_handover":
			check("in_air", f.air.active().state.surface, "air")
			await click("Home/Launch")
			await click("Flight/Jump")
			check("progress", app.get_node("Progress").visible, true)
			await capture("mixed_flight")
			await click("Progress/Pause")
			var stopped: float = f.clock_s
			check("stopped", not app.get_node("Progress").visible and stopped > 45.0 and stopped < 545.1, true)
			await physics_frame
			await physics_frame
			check("held", f.clock_s, stopped)
			check("resume_point", app.Fleet.new().restore(f.snapshot()), true)
			await click("Flight/Jump")
			while app.has_node("Progress") and app.get_node("Progress").visible:
				await physics_frame
			check("orbits", f.active().state.phase, "orbit")
			check("plane_landed", f.air_port(0), "shoal")
			check("tied_down", f.air.active().state.secured, true)
			check("synchronized", absf(f.air.active().state.elapsed_s - f.clock_s) < 0.01, true)
			await click("Nav/Home")
			await click("Home/Airfield")
			await click("Airfield/Trade")
			check("next_destination", app.panels.Trade._destination, "cairn")
			await type_digits("Trade/DeliveryKg", "125")
			await click("Trade/Deliver")
			check("partial", f.exchange.state.balance_mcr.carrier, 375000)
			check("onboard", f.air.active().state.payload_kg, 375.0)
			check("separate", f.cargo_kg(0), 200.0)
			await capture("air_trade")
			await click("Trade/GoFlight")
			check("air_view", app.page, "Air")
			await click("Air/Deliver")
			check("paid", f.exchange.state.balance_mcr.carrier, 1500000)
			check("landed_delivery", f.exchange.port_mass_g("shoal"), 500000)
			await click("Nav/Home")
			await click("Home/Relay")
			await click("Relay/Antenna")
			await click("Relay/Observe")
			await click("Relay/Jump60")
			check("queue", f.network.state.nodes["flight-1"].queue.size(), 1)
			check("offline", f.network.state.received.size(), 0)
			await capture("air_relay")
			await checkpoint()
		"air_receipt":
			check("paid_once", f.exchange.state.balance_mcr.carrier, 1500000)
			await click("Home/Relay")
			var message: String = f.network.state.nodes["flight-1"].queue.front()
			await click("Relay/Antenna")
			await click("Relay/GoRoutes")
			await number("Routes/Seconds", "24000")
			await click("Routes/Advance")
			await click("Nav/Home")
			await click("Home/Relay")
			check("received", f.network.state.received, [message])
			check("network_time", f.network.state.clock_s, f.clock_s)
			await capture("relay_receipt")
			await click("Nav/Home")
			await click("Home/Airfield")
			await click("Airfield/Cockpit")
			await click("Air/Return")
			await pilot("220")
			check("home", f.air_port(0), "cairn")
			check("no_cargo", f.exchange.cargo_g("air-1"), 0)
			check("empty", f.air.active().state.payload_kg, 0.0)
			await capture("air_return")
			await checkpoint()
		"air_loss":
			await click("Home/Airfield")
			await click("Airfield/Cockpit")
			await click("Air/New")
			check("new_plane", f.aircraft.size(), 2)
			await click("Air/Guide")
			await pilot("45")
			await click("Air/Drills")
			await click("Air/Power")
			await click("Air/Jettison")
			await pilot("65")
			check("sea", f.air.active().state.surface, "water")
			check("lost", f.air.active().state.lost_hardware_kg, 120.0)
			await capture("air_loss")
			await click("Air/Recover")
			check("aboard_tender", f.exchange.port_mass_g("tender"), 500000)
			check("no_extra_cash", f.exchange.state.balance_mcr.carrier, 1500000)
			await checkpoint()
		"air_rescue":
			check("rescue", f.air.active().state.recovered_kg, 500.0)
			check("tender_stock", f.exchange.port_mass_g("tender"), 500000)
			await click("Home/Airfield")
			await click("Airfield/Cockpit")
			await click("Air/Prev")
			check("previous_plane", f.air.selected, 0)
			check("back_at_dock", f.air_port(0), "cairn")
			await click("Air/Next")
			await click("Air/Drills")
			await click("Air/Power")
			await click("Air/Return")
			await pilot("28")
			check("sea_departure", f.air.active().state.surface, "air")
			check("flight_retained", f.active().state.phase, "orbit")
			await capture("water_takeoff")
		_:
			check("phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
