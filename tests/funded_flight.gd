extends "res://tests/mission.gd"
## Fleet instruments and accounts continue across five application restarts.


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://test-funded-flight.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()[0]
	var f = app.world
	if phase != "grant_build":
		await click("Nav/Restore")
		check("loaded", f.campaign.state.started, true)
		if not f.campaign.state.started:
			quit(1)
			return
	match phase:
		"grant_build":
			await click("Nav/Yard")
			await click("Yard/Bay/Mounts")
			for id in ["sprit", "mirror", "Apply"]:
				await click("Yard/Bay/Fittings/" + id)
			check("boosters", f.draft.stages[0].get("attachments", []).size(), 2)
			await click("Yard/Bay/Expand")
			await click("Nav/Home")
			await click("Home/Campaign")
			await click("Campaign/Start")
			await click("Campaign/Procurement")
			await click("Campaign/Order")
			check("reserve", f.campaign.state.committed_mcr, 825500)
			check("no_ship", f.ships.size(), 0)
			await capture("grant_build")
			await checkpoint()
		"grant_collect":
			await click("Home/Campaign")
			await click("Campaign/Procurement")
			await click("Campaign/JumpReady")
			await click("Campaign/Collect")
			check("pickup", f.ships.size(), 1)
			check("reserved_spent", f.campaign.state.committed_mcr, 0)
			check("cost", f.campaign.state.spent_mcr, 825500)
			await click("Campaign/Services")
			await click("Campaign/Book")
			await click("Campaign/NextOffer")
			await click("Campaign/NoDeadline")
			await click("Campaign/Book")
			check("two_jobs", f.campaign.state.jobs.size(), 2)
			await capture("grant_jobs")
			await click("Campaign/GoHome")
			await click("Home/Crew")
			await click("Crew/Board")
			await click("Crew/Pilot")
			await click("Nav/Flight")
			await click("Flight/Guide")
			await click("Flight/Separation")
			await click("Separation/Advance60")
			for i in 4:
				await click("Separation/Advance5")
			await click("Separation/Linked")
			await click("Separation/Queue")
			check("pending", f.active().state.release_queue.size(), 1)
			check("intact", f.active().state.fragments.size(), 0)
			await capture("grant_armed")
			await checkpoint()
		"grant_stage":
			check("pilot", f.crew.pilot("flight-1"), "nara")
			await click("Nav/Flight")
			await click("Flight/Separation")
			await click("Separation/Fire")
			check("release", f.active().state.fragments.size(), 2)
			await click("Separation/Track")
			await click("Separation/Advance5")
			check("coast", app.panels.Separation.tracking, true)
			await capture("grant_follow")
			await checkpoint()
		"grant_recover":
			check("already_split", f.active().state.fragments.size(), 2)
			await click("Nav/Flight")
			await click("Flight/Separation")
			await click("Separation/Advance1000")
			check("orbit", f.active().state.phase, "orbit")
			check("both_recovered", f.active().state.fragments.slice(0, 2).all(func(p): return p.phase == "landed"), true)
			check("earned", f.campaign.state.earned_mcr, 920000)
			await capture("grant_parts")
			await click("Separation/Flight")
			await click("Flight/Return")
			await click("Flight/Jump")
			check("home", f.active().state.phase, "landed")
			check("payout", f.campaign.state.earned_mcr, 1160000)
			await checkpoint()
		"grant_settle":
			await click("Home/Campaign")
			await click("Campaign/Accounts")
			await click("Campaign/Inspect")
			check("inspection", f.campaign.state.rebates_mcr > 0, true)
			check("settled", f.campaign.state.earned_mcr, 1160000)
			check("returned", f.crew.location("nara"), "flight-1")
			await capture("grant_rebate")
			await click("Campaign/Timeline")
			await capture("grant_journal")
			await checkpoint()
		_:
			check("phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
