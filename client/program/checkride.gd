extends RefCounted
## Runs only on explicit -- --self-test. Exercise the exported PCK and GUI
## without using, replacing or restoring any existing program checkpoint.


static func run(app: Control) -> void:
	var tree := app.get_tree()
	var path := "user://checkride-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	app.slot = path
	app.panels.Training.slot = path + ".freight"
	var steps := [
		["Home/Vertical", "Workshop"], ["Workshop/Fly", "Range"],
		["Range/Power/Full", "Range"], ["Range/Power/Stage", "Range"],
		["Range/Time/Jump", "Range"], ["Range/Map", "Range"],
		["Nav/Save", "Range"], ["Nav/Home", "Home"],
		["Home/Horizontal", "Workshop"], ["Nav/Restore", "Range"],
		["Range/Flights", "Range"], ["Range/Report/Focus0", "Range"], ["Nav/Home", "Home"],
		["Home/Campaign", "Campaign"], ["Campaign/Start", "Campaign"], ["Campaign/GoHome", "Home"],
		["Home/Crew", "Crew"], ["Crew/Take", "Crew"], ["Crew/Desk", "Home"],
		["Home/Services", "Services"], ["Services/Desk", "Home"],
		["Home/Research", "Research"], ["Research/History", "Research"], ["Nav/Home", "Home"],
		["Nav/Yard", "Yard"], ["Nav/Home", "Home"], ["Home/Prepare", "Trade"],
		["Trade/Accept", "Trade"], ["Nav/Flight", "Flight"], ["Flight/Separation", "Separation"],
		["Separation/Flight", "Flight"], ["Flight/Guide", "Flight"],
		["Flight/Jump", "Flight", "orbit"], ["Nav/Map", "Map"], ["Map/Plan", "Plan"],
		["Plan/Solve", "Plan"], ["Plan/Commit", "Plan"], ["Plan/Step", "Plan"],
		["Nav/Save", "Plan"], ["Nav/Restore", "Home", "orbit"],
		["Nav/Map", "Map"], ["Map/Plan", "Plan"], ["Plan/Finish", "Plan"],
		["Plan/Approach", "Port"], ["Port/Jump", "Port"], ["Port/Trade", "Trade"],
		["Trade/Deliver", "Trade"], ["Nav/Flight", "Port"], ["Port/Undock", "Port"],
		["Port/Free", "Flight"], ["Flight/Return", "Flight"], ["Flight/Jump", "Flight", "landed"],
		["Nav/Log", "Log"], ["Nav/Routes", "Routes"], ["Routes/SurveyShip", "Routes", "pad"],
		["Nav/Flight", "Flight"], ["Flight/Guide", "Flight"], ["Flight/Jump", "Flight"],
		["Flight/Jump", "Flight", "orbit"], ["Nav/Routes", "Routes"], ["Routes/Skein", "Routes"],
		["Routes/Depart", "Routes"], ["Routes/Midway", "Routes"], ["Nav/Save", "Routes"],
		["Nav/Restore", "Home"], ["Nav/Routes", "Routes"], ["Routes/Arrive", "Routes"],
		["Routes/Descend", "Routes"], ["Routes/Arrive", "Surface"], ["Surface/Jump", "Surface"],
		["Surface/Eva", "Surface"], ["Surface/Survey", "Surface"], ["Surface/Sample", "Surface"],
		["Surface/Beacon", "Surface"], ["Nav/Save", "Surface"], ["Nav/Restore", "Home"],
		["Nav/Flight", "Surface"], ["Surface/Board", "Surface"],
		["Nav/Home", "Home"], ["Home/Relay", "Relay"], ["Relay/Antenna", "Relay"],
		["Relay/Observe", "Relay"], ["Nav/Home", "Home"], ["Home/Airfield", "Airfield"],
		["Airfield/Prepare", "Airfield"], ["Airfield/Book", "Airfield"],
		["Airfield/Cockpit", "Air"], ["Air/Guide", "Air"], ["Air/Jump", "Air"],
		["Air/Deliver", "Air"], ["Nav/Save", "Air"], ["Nav/Restore", "Home"],
		["Nav/Training", "Training"], ["Training/Pilot", "Training"],
		["Training/Entry", "Training"], ["Training/Trim", "Training"],
		["Training/Glide", "Training"], ["Training/Brake", "Training"],
		["Training/Settle", "Training"], ["Training/Tick", "Training"],
		["Training/Advance", "Training"]]
	var failure := ""
	var saved_at := 0.0
	var test_flight := {}
	await tree.process_frame
	for i in steps.size():
		var id: String = steps[i][0]
		var button := app.get_node_or_null(id) as Button
		if not button or not button.is_visible_in_tree() or button.disabled:
			failure = "Unavailable control " + id
			break
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = button.get_global_rect().get_center()
			click.pressed = down
			tree.root.push_input(click, true)
			await tree.process_frame
		if app.page != steps[i][1]:
			failure = "Page after " + id
			break
		if id == "Home/Horizontal" and app.spaces.lookup("Workshop").session.library.bench.bay != "horizontal":
			failure = "Horizontal bay not selected"
			break
		if id == "Range/Time/Jump":
			while app.panels.Range.busy():
				await tree.physics_frame
			await tree.process_frame
			var prototype = app.panels.Range.session.line.active()
			if not prototype or prototype.state.altitude_m <= 0 or prototype.state.thrust_n <= 0:
				failure = "No powered ascent from the workshop"
				break
		if app.page == "Range":
			var workshop = app.panels.Range.session
			if id == "Nav/Save":
				test_flight = workshop.snapshot()
				if not FileAccess.file_exists(path + ".workshop") or FileAccess.file_exists(path):
					failure = "Test flight checkpoint isolation"
					break
			if id == "Nav/Restore" and (workshop.snapshot() != test_flight or app.world.clock_s != 0.0):
				failure = "Workshop state not restored"
				break
			continue
		if id == "Air/Jump":
			while app.panels.Air.pending_seconds > 0.0:
				await tree.physics_frame
			await tree.process_frame
			if app.world.air_port(0) != "shoal":
				failure = "Island approach"
				break
		if id == "Nav/Save":
			if not FileAccess.file_exists(path):
				failure = "Program file missing"
				break
			saved_at = app.world.clock_s
			app.world = preload("res://core/program/fleet.gd").new()
		if id == "Nav/Restore" and not is_equal_approx(app.world.clock_s, saved_at):
			failure = "Program clock not restored"
			break
		if id == "Trade/Deliver" and (app.world.exchange.state.balance_mcr.carrier != 600000
				or app.world.loom.state.mass_kg != 100200.0):
			failure = "Cargo or settlement missing at Loom"
			break
		if steps[i].size() == 3:
			var expected: String = steps[i][2]
			if not app.world.active() or app.world.active().state.phase != expected:
				failure = "Vehicle state after " + id
				break
	if failure.is_empty() and (not app.world.trip() or app.world.trip().state.phase != "landed"
			or app.world.trip().state.stowed_kg != 0.8 or app.world.trip().state.beacon.is_empty()
			or app.world.site.surveys.size() != 1 or app.world.exchange.state.balance_mcr.carrier != 2100000):
		failure = "Surface record or escrow lost"
	if failure.is_empty() and (app.world.aircraft.size() != 1 or app.world.air_port(0) != "shoal"
			or app.world.exchange.port_mass_g("shoal") != 500000 or app.world.air.active().state.payload_kg != 0.0):
		failure = "Flight or cargo lost at Shoal"
	if failure.is_empty() and (app.world.network.state.observations.size() != 2
			or app.world.network.state.nodes["flight-2"].queue.is_empty()):
		failure = "Missing observation or radio queue"
	if failure.is_empty() and app.panels.Training.mission.next_action() != "complete":
		failure = "Training settlement"
	if failure.is_empty() and app.world.crew.state.gear.kit.holder != "nara":
		failure = "Missing repair kit"
	if failure.is_empty() and app.world.campaign.state.assets.size() != 2:
		failure = "Missing commissioning receipts"
	for slot in [path, path + ".workshop", path + ".freight"]:
		for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
			if FileAccess.file_exists(slot + suffix):
				DirAccess.remove_absolute(slot + suffix)
	if failure:
		push_error(failure)
		tree.quit(1)
	else:
		print("SELF-TEST PASS | both bays, powered test flight, separate saves, crew, tools, services, research, launch, burn restore, rendezvous, docking, payment, splashdown, transfer, EVA, sample restore, radio, aircraft delivery, training")
		tree.quit(0)
