extends "res://tests/descent/controls.gd"
## Real sandbox launch, transfer, rehearsal, manual acceptance, powered
## approach and first physical contact. Save/restart while engines run.
const PATH := "Range/Atlas/Console/"
const DATA := "user://descent-observed.bin"
const Ground = preload("res://core/descent/ground.gd")


func _orbit() -> void:
	var sentinel := FileAccess.open(app.slot, FileAccess.WRITE)
	sentinel.store_string(NEIGHBOR)
	sentinel.close()
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("ascent.stock", line.active().state.name, "Spire")
	check("ascent.release", line.pieces().size(), 2)
	check("ascent.guidance", line.computer().status, "Orbit established")
	await click("Range/Map")
	await click("Range/Chart/System")
	await click(PATH + "Transfer")
	await click(PATH + "Find")
	await click(PATH + "Refine")
	var map = deck.get_node("Atlas")
	while map.working():
		await process_frame
	check("ascent.offer", map.solution.get("finite", false), true)
	if not map.solution.get("finite", false):
		return
	var end: float = map.solution.arrival_s
	await click(PATH + "Review")
	planner = deck.get_node("Planner")
	await _wait()
	await _desk("UsePair")
	await _desk("Arm")
	await _desk("Return")
	await _advance(str(ceilf(end + 4500.0) - line.clock_s))
	var craft = line.active()
	check("capture.orbit", craft.state.phase, "orbit")
	check("capture.peri", absf(craft.state.periapsis_m - 120000.0) < 1000.0, true)
	check("capture.apo", absf(craft.state.apoapsis_m - 120000.0) < 1000.0, true)
	check("capture.complete", line.burns().status, "Maneuver complete")
	check("capture.receipts", line.burns().view(craft).history.size(), 2)
	check("capture.airless", craft.state.density_kg_m3, 0.0)
	await click("Nav/Save")
	check("capture.neighbor", _separate(), true)


func _step(seconds: String) -> void:
	await text_in(ROOT + "Interval", seconds)
	await click(ROOT + "Advance")
	await _wait()


func _next() -> void:
	await click(ROOT + "Next")
	await _wait()


func _aim() -> void:
	# Use the same real transfer checkpoint as the free-site journey,
	# but keep the flight and selected mark private to this process.
	if not await _restore("aim") or not await open_page("aim"):
		return
	var initial := line.snapshot()
	check("aim.default", panel.aiming, false)
	await click(ROOT + "Aim")
	check("aim.chosen", panel.aiming, true)
	await click(ROOT + "Simulate")
	check("aim.no_target", not panel.working() and panel.proposal.is_empty(), true)
	await click(ROOT + "Free")
	check("aim.free", panel.aiming, false)
	await click(ROOT + "Aim")
	var chart = panel.get_node("Survey")
	await mark(chart.get_global_rect().get_center()+Vector2(45, -25), MOUSE_BUTTON_LEFT)
	var site: Dictionary = panel.reading.site
	check("aim.cross", absf(panel.reading.target.cross_m) > 10000.0, true)
	await click(ROOT + "Simulate")
	await mark(chart.get_global_rect().get_center()+Vector2(70, 30), MOUSE_BUTTON_LEFT)
	while panel.working():
		await process_frame
	check("aim.stale", panel.proposal.is_empty() and not panel.accepted, true)
	await mark(chart.get_global_rect().get_center()+Vector2(45, -25), MOUSE_BUTTON_LEFT)
	await click(ROOT + "Simulate")
	while panel.working():
		await process_frame
	check("aim.verified", panel.proposal.get("ok", false), true)
	if not panel.proposal:
		print(panel.issue)
		return
	var estimate: Dictionary = panel.proposal
	check("aim.no_commands", initial == line.snapshot(), true)
	check("aim.point", estimate.target.up, site.up)
	check("aim.measured", estimate.miss.distance_m < 10.0, true)
	check("aim.off_plane", absf(estimate.nodes[0].normal_mps) > 1.0, true)
	check("aim.along", absf(estimate.miss.along_m) < 10.0, true)
	check("aim.across", absf(estimate.miss.cross_m) < 10.0, true)
	check("aim.display", panel.get_node("Analysis").text.contains("Cross"), true)
	await inspect("descent_target")
	await click(ROOT + "Use")
	check("aim.unarmed", not line.burns().active(), true)
	await click(ROOT + "Arm")
	check("aim.arm", line.burns().active(), true)
	await click(ROOT + "Touch")
	await _wait()
	var s: Dictionary = line.active().state
	check("aim.clock", absf(s.elapsed_s - estimate.arrival_s) < 1e-8, true)
	check("aim.completed", line.burns().status, "Maneuver complete")
	check("aim.contact", s.contact_count > 0 and not s.secured, true)
	check("aim.impact", s.impact_mps > 0 and s.impact_mps < 1.0, true)
	check("aim.verified_speed", absf(s.impact_mps-estimate.impact_mps) < 1e-5, true)
	var miss: float = Ground.offset(panel.reading.track, site).distance_m
	check("aim.replay", absf(miss-estimate.miss.distance_m) < 0.0001, true)
	check("aim.physical", miss < 10.0, true)
	print("Verified targeted landing   ", s.elapsed_s, " s   ", s.impact_mps, " m/s   ",
		miss, " m miss    ", estimate.miss.cross_m, " m cross-range")


func _release() -> void:
	if not await _restore("parking") or not await open_page("parking"):
		return
	var craft = line.active()
	check("parking.primary", panel.reading.primary, "skein")
	check("parking.pass", panel.reading.status, "clear")
	check("parking.drift", panel.reading.track.horizontal_mps > 500, true)
	check("parking.anchor_off", craft.state.secure_on_contact, false)
	await click(ROOT + "Anchor")
	check("parking.anchor_commanded", craft.state.secure_on_contact, true)
	var before := line.snapshot()
	_tap(ROOT + "Simulate")
	_tap(ROOT + "Simulate")
	while panel.working():
		await process_frame
	check("parking.cancelled", panel.proposal, {})
	check("parking.no_input", line.snapshot() == before, true)
	check("parking.ready", panel.get_node("Simulate").text, "Rehearse")
	var chart = panel.get_node("Survey")
	await mark(chart.get_global_rect().get_center()+Vector2(45, -25), MOUSE_BUTTON_LEFT)
	await click(ROOT + "Simulate")
	while panel.working():
		await process_frame
	check("parking.preview", panel.proposal.get("ok", false), true)
	if not panel.proposal:
		print(panel.issue)
		return
	var result: Dictionary = panel.proposal
	check("parking.read_only", line.snapshot() == before, true)
	check("parking.count", result.nodes.size(), 3)
	check("parking.estimated", result.impact_mps < 1.0 and result.horizontal_mps < 0.5, true)
	check("parking.schedule_empty", line.burns().view(craft).nodes.size(), 0)
	await inspect("descent_orbit")
	await click(ROOT + "Use")
	check("parking.accepted", panel.accepted, true)
	check("parking.draft", line.burns().view(craft).nodes.size(), 3)
	check("parking.still_manual", line.burns().active(), false)
	check("parking.no_thrust", craft.state.thrust_n, 0.0)
	await click(ROOT + "Arm")
	check("parking.armed", line.burns().active(), true)
	check("parking.epoch", craft.state.elapsed_s, before.flights[0].bodies[0].tick/float(craft.state.hz))
	var expected := FileAccess.open(DATA, FileAccess.WRITE)
	expected.store_var(result)
	expected.close()
	await _next()
	check("parking.trigger", craft.state.elapsed_s, result.nodes.front().epoch_s)
	await _step("1.375")
	check("release.burning", craft.state.thrust_n > 0, true)
	check("release.running", line.burns().active(), true)
	check("release.ignited", line.burns().view(craft).progress.achieved_mps > 0.0, true)
	await click("Nav/Save")


func _brake(result: Dictionary) -> void:
	if not await _restore("brake") or not await open_page("brake"):
		return
	var craft = line.active()
	check("brake.resume", craft.state.thrust_n > 0 and line.burns().active(), true)
	await _next()
	check("brake.trigger", absf(craft.state.elapsed_s - result.nodes[1].epoch_s) < 1e-8, true)
	check("brake.history", line.burns().view(craft).history.size(), 3)
	check("brake.approach", panel.reading.status, "approach")
	check("brake.hull", panel.reading.gap_m < panel.reading.track.altitude_m, true)
	check("brake.sink", panel.reading.track.vertical_mps < -400.0, true)
	var before := line.snapshot()
	await text_in(ROOT + "Latitude", "%.8f" % rad_to_deg(result.site.lat_rad))
	await text_in(ROOT + "Longitude", "%.8f" % rad_to_deg(result.site.lon_rad))
	await click(ROOT + "Set")
	check("brake.measured", panel.reading.contact.miss.distance_m > 0.0, true)
	check("brake.still_armed", before == line.snapshot(), true)
	await _step("1.375")
	check("brake.firing", craft.state.thrust_n > 0, true)
	check("brake.deceleration", panel.reading.powered, true)
	check("brake.caveat", panel.get_node("Uncertainty").text.contains("burns omitted"), true)
	await inspect("descent_braking")
	await click("Nav/Save")


func _trim(result: Dictionary) -> void:
	if not await _restore("trim") or not await open_page("trim"):
		return
	var craft = line.active()
	check("trim.resume", craft.state.thrust_n > 0 and line.burns().active(), true)
	await _next()
	check("trim.trigger", absf(craft.state.elapsed_s - result.nodes[2].epoch_s) < 1e-8, true)
	check("trim.history", line.burns().view(craft).history.size(), 4)
	check("trim.clearance", panel.reading.gap_m > 0.0 and panel.reading.gap_m < 50.0, true)
	check("trim.vertical", absf(panel.reading.track.vertical_mps) < 20.0, true)
	check("trim.horizontal", panel.reading.track.horizontal_mps < 1.0, true)
	check("trim.close", panel.reading.contact.time_s < 2.0, true)
	await inspect("descent_trim")
	await _step("0.125")
	check("trim.firing", craft.state.thrust_n > 0, true)
	check("trim.unrestrained", craft.state.secured, false)
	await click("Nav/Save")


func _arrive(result: Dictionary) -> void:
	if not await _restore("arrival") or not await open_page("arrival"):
		return
	var craft = line.active()
	check("arrival.active", craft.state.thrust_n > 0 and line.burns().active(), true)
	await _step("3")
	var actual: Dictionary = craft.state
	check("arrival.complete", line.burns().status, "Maneuver complete")
	check("arrival.cutoff", actual.thrust_n, 0.0)
	check("arrival.history", line.burns().view(craft).history.size(), 5)
	check("arrival.contact", actual.contact_count > 0, true)
	check("arrival.anchor", actual.secured, true)
	check("arrival.below_one", actual.impact_mps > 0.0 and actual.impact_mps < 1.0, true)
	check("arrival.measured", absf(result.impact_mps - actual.impact_mps) < 1e-5, true)
	check("arrival.fuel", absf(actual.fuel_kg - result.remaining_kg) < 1e-5, true)
	check("arrival.ground", panel.reading.status, "grounded")
	check("arrival.still", panel.reading.track.speed_mps < 1e-6, true)
	check("arrival.epoch", absf(actual.anchor.tick/float(actual.hz) - result.arrival_s) < 1e-8, true)
	var offset := Ground.offset(panel.reading.track, result.site)
	check("arrival.prediction", offset.distance_m < 0.01, true)
	check("arrival.consumed", actual.burned_kg > result.propellant_kg, true)
	print("Verified landing   ", result.arrival_s, " s   ", actual.impact_mps, " m/s   ",
		actual.fuel_kg, " kg remaining   ", offset.distance_m, " m replay miss")
	await inspect("descent_secured")
	await click("Nav/Save")
	await click("Nav/Restore")
	line = app.session.line
	check("arrival.saved", line.active().state.secured, true)
	check("arrival.peak", line.active().state.impact_mps, actual.impact_mps)
	check("arrival.untouched", _separate(), true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://descent-flight.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()[0]
	var result := {}
	if phase not in ["descent_orbit", "descent_aim", "descent_release"]:
		if not FileAccess.file_exists(DATA):
			check("arrival.missing", false, true)
			quit(1)
			return
		result = FileAccess.open(DATA, FileAccess.READ).get_var()
	match phase:
		"descent_orbit": await _orbit()
		"descent_aim": await _aim()
		"descent_release": await _release()
		"descent_brake": await _brake(result)
		"descent_trim": await _trim(result)
		"descent_ground": await _arrive(result)
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
