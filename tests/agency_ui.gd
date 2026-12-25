extends "res://tests/mission.gd"
# Five processes, one slot. Every operation below uses the player controls.


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://test-agency-program.json"
	root.add_child(app)
	await process_frame
	if not app.has_node("Home/Crew"):
		check("crew_control", false, true)
		quit(1)
		return
	var f = app.world
	var phase := OS.get_cmdline_user_args()[0]
	if phase != "watch_board":
		await click("Nav/Restore")
		check("program_on_disk", f.ships.size(), 1)
		if f.ships.is_empty():
			quit(1)
			return
	match phase:
		"watch_board":
			await click("Home/Prepare")
			await click("Nav/Home")
			await click("Home/Airfield")
			await click("Airfield/PrevCargo")
			await click("Airfield/Prepare")
			check("empty_hull", f.air.active().state.payload_kg, 0.0)
			await click("Nav/Home")
			await capture("watch_desk")
			await click("Home/Crew")
			await click("Crew/Take")
			await click("Crew/Board")
			check("kit", f.crew.state.gear.kit.holder, "nara")
			check("sailor", f.crew.location("nara"), "flight-1")
			await click("Crew/Next")
			await click("Crew/Transfer")
			check("holding", f.crew.state.pending.nara.target, "air-1")
			await capture("watch_transfer")
			await checkpoint()
		"watch_rescue":
			await click("Home/Crew")
			check("recall_target", app.panels.Crew.target, "air-1")
			await click("Crew/Complete")
			check("changed", f.crew.location("nara"), "air-1")
			await click("Crew/Eva")
			await click("Crew/Distress")
			await click("Crew/Prev")
			await click("Crew/Crew1")
			await click("Crew/Board")
			await click("Crew/Pilot")
			check("rescue_pilot", f.crew.pilot("flight-1"), "elio")
			await click("Crew/Crew0")
			await click("Crew/Rescue")
			check("safe", f.crew.location("nara"), "flight-1")
			check("first_rescue", f.crew.state.people.elio.rescues, 1)
			check("cleared", f.crew.state.people.nara.distress, false)
			await click("Crew/Crew1")
			await click("Crew/Disembark")
			await click("Crew/Crew0")
			check("gear", f.crew.mass_kg("flight-1"), 112.0)
			await click("Crew/Pilot")
			await capture("watch_rescue")
			await click("Crew/Desk")
			await click("Home/Research")
			await click("Research/Record")
			await click("Research/Jump60")
			await click("Research/Record")
			await click("Research/Jump60")
			await click("Research/CurateAll")
			await click("Research/Publish")
			check("forecast", f.research.state.publications.has("forecast"), true)
			await capture("watch_forecast")
			await checkpoint()
		"watch_release":
			check("crew_helm", f.crew.pilot("flight-1"), "nara")
			check("published", f.research.state.publications.has("forecast"), true)
			await click("Home/Services")
			await click("Services/New")
			await click("Services/Vehicle")
			check("line_plane", app.panels.Services.draft.tag, "air-1")
			await click("Services/Guidance")
			await click("Services/Apply")
			check("delegate", f.services.has_delegate(), true)
			await click("Services/NextEvent")
			while app.progress.visible:
				await physics_frame
			await process_frame
			check("controller", f.services.controller("air-1"), "line-1")
			await number("Services/JumpSpan", "45")
			await click("Services/Jump")
			while app.progress.visible:
				await physics_frame
			await process_frame
			check("airborne", f.air.active().state.surface, "air")
			check("loaded", f.exchange.cargo_g("air-1"), 100000)
			await capture("watch_release")
			await checkpoint()
		"watch_paid":
			check("service_again", f.services.controller("air-1"), "line-1")
			await click("Home/Services")
			await number("Services/JumpSpan", "520")
			await click("Services/Jump")
			while app.progress.visible:
				await physics_frame
			await process_frame
			check("paid", f.exchange.state.balance_mcr.carrier, 300000)
			check("sold", f.exchange.port_mass_g("shoal"), 100000)
			check("returned", f.air_port(0), "cairn")
			await capture("watch_paid")
			await click("Services/Pause")
			check("paused", f.services.state.routes["line-1"].enabled, false)
			await click("Services/Desk")
			await click("Home/Research")
			await click("Research/JumpLull")
			check("empty_battery", app.panels.Research.get_node("Record").disabled, true)
			await click("Research/GoRelay")
			await click("Relay/Recharge")
			check("shore_charge", f.network.state.nodes["flight-1"].charge_j, 36000.0)
			check("shore_draw", f.exchange.state.ports.cairn.energy_j, 324000)
			await capture("watch_shore")
			await click("Relay/GoFlight")
			await click("Flight/Guide")
			await click("Nav/Home")
			await click("Home/Research")
			await click("Research/Jump1")
			await click("Research/Record")
			await click("Research/Jump60")
			await click("Research/CurateAll")
			await click("Research/PaperTrial")
			await click("Research/Publish")
			check("trial", f.research.state.publications.has("trial"), true)
			await capture("watch_trial")
			await checkpoint()
		"watch_survey":
			check("published_twice", f.research.state.publications.size(), 2)
			check("one_payment", f.exchange.state.balance_mcr.carrier, 300000)
			await click("Home/Research")
			await click("Research/History")
			await capture("watch_history")
			await click("Nav/Flight")
			await click("Flight/Jump")
			check("pilot_orbit", f.active().state.phase, "orbit")
			await click("Nav/Home")
			await click("Home/Crew")
			check("crew_flight", f.crew.state.people.nara.pilot_s > 0.0, true)
			check("pilot_aboard", f.crew.pilot("flight-1"), "nara")
			await capture("watch_orbit")
		_:
			check("phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
