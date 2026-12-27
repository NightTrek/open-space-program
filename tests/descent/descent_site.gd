extends "res://tests/descent/controls.gd"
## Drive the shipped Descent page. Marks, reviews and submitted commands
## must compare exactly, even when several inputs print the same number.
const Ground = preload("res://core/descent/ground.gd")
const LAT := "12.3456789123"
const LON := "721.12345678912"


func _fields() -> Array:
	return [panel.get_node("Latitude").text, panel.get_node("Longitude").text]


func _set_site(north: String, east: String) -> void:
	await text_in(ROOT + "Latitude", north)
	await text_in(ROOT + "Longitude", east)
	await click(ROOT + "Set")


func _entry() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	var before := line.snapshot()
	if not await open_page("site"):
		return
	check("site.free", not panel.aiming and panel.get_global_rect() == Rect2(0, 76, 1280, 724), true)
	await _set_site(LAT, LON)
	var site := Ground.site(deg_to_rad(LAT.to_float()), deg_to_rad(LON.to_float()))
	var reading: Dictionary = panel.reading.site.duplicate(true)
	check("site.direct", panel._target, site)
	check("site.display", _fields(), ["12.3456789", "1.1234568"])
	await click(ROOT + "Set")
	check("site.confirm", panel._target, site)
	await click(ROOT + "Set")
	check("site.repeat", panel._target == site and panel.reading.site == reading, true)
	check("site.paused", line.snapshot() == before, true)

	await _set_site(LAT, LON)
	await text_in(ROOT + "Latitude", "-")
	check("site.editing", _fields(), ["-", "1.1234568"])
	check("site.focus", root.gui_get_focus_owner() == panel.get_node("Latitude"), true)
	await press(KEY_ESCAPE)
	check("site.escape", panel.visible and not panel.get_node("Latitude").has_focus(), true)
	await click(ROOT + "Set")
	check("site.numeric", panel.issue, "Enter numeric latitude and longitude in degrees.")
	check("site.invalid", panel._target == site and _fields() == ["-", "1.1234568"], true)
	await text_in(ROOT + "Latitude", "91")
	await press(KEY_ENTER)
	check("site.enter", panel.visible and not panel.get_node("Latitude").has_focus(), true)
	await click(ROOT + "Set")
	check("site.limit", panel.issue, "Check latitude (−90° to 90°) and longitude.")
	check("site.refused", panel._target == site and _fields() == ["91", "1.1234568"], true)
	await text_in(ROOT + "Latitude", "12.3456789")
	await click(ROOT + "Set")
	check("site.restored", panel._target == site and panel.issue.is_empty(), true)

	await _set_site(LAT, LON)
	await text_in(ROOT + "Latitude", "-7.000000012")
	await click(ROOT + "Set")
	check("site.edit_latitude", panel._target.lat_rad, deg_to_rad("-7.000000012".to_float()))
	check("site.keep_longitude", panel._target.lon_rad, site.lon_rad)
	var north: float = panel._target.lat_rad
	await text_in(ROOT + "Longitude", "181.123456789")
	await click(ROOT + "Set")
	var west := Ground.site(north, deg_to_rad("181.123456789".to_float()))
	check("site.edit_longitude", panel._target.lon_rad, west.lon_rad)
	check("site.keep_latitude", panel._target.lat_rad, north)
	check("site.wrapped", panel._target, west)

	await _set_site("-0.000000012", "-0.000000082")
	check("site.zero_north", _fields(), ["0.0000000", "-0.0000001"])
	check("site.signs", panel._target.lat_rad < 0 and panel._target.lon_rad < 0, true)
	var tiny: Dictionary = panel._target.duplicate(true)
	await click(ROOT + "Set")
	check("site.zero_exact", panel._target, tiny)
	await _set_site("-0.000000082", "-0.000000012")
	check("site.zero_east", _fields(), ["-0.0000001", "0.0000000"])
	check("site.size", Vector2i(root.get_visible_rect().size), Vector2i(1280, 800))
	await inspect("descent_site")
	await _set_site("-0", "-0.0")
	check("site.explicit_zero", _fields(), ["0.0000000", "0.0000000"])

	var centre: Vector2 = panel.chart.get_global_rect().get_center()
	await mark(centre + Vector2(89, -61), MOUSE_BUTTON_LEFT)
	var selected: Dictionary = panel._target.duplicate(true)
	check("site.map", selected.lat_rad > 0 and selected.lon_rad > 0, true)
	await click(ROOT + "Set")
	check("site.map_confirm", panel._target, selected)
	await click(ROOT + "Here")
	check("site.here", panel._target, Ground.site(panel.reading.track.lat_rad, panel.reading.track.lon_rad))
	await click(ROOT + "Clear")
	check("site.cleared", panel._target.is_empty() and _fields() == ["", ""], true)
	check("site.unchanged", line.snapshot() == before, true)


func _orbit_fixture() -> bool:
	# Start the second sandbox at a 120 km circular Skein orbit, using the
	# three parts and tank fill from the physical landing tests. All setup
	# finishes before the sandbox enters the tree or accepts user input.
	var plan: Library.Plan = app.session.library.bench
	if not plan.new_design("vertical", "Survey") or not plan.place("pod") \
		or not plan.place("drum", 1, "bottom", {"fill": 0.3}) or not plan.place("kite", 2):
		return false
	var key := Line.Origins.HOME.duplicate()
	key.body_id = "skein"
	if not app.session.select_site(key) or not app.session.rollout():
		return false
	var env := Line.Origins.environment(key)
	var radius: float = env.radius_m + 120000.0
	var speed := sqrt(env.mu / radius)
	var angle := deg_to_rad(32.0)
	return app.session.line.active().configure(plan.resolved(), {"environment": env,
		"position_m": [0.0, radius, 0.0], "velocity_mps": [-sin(angle) * speed, 0.0, -cos(angle) * speed]})


func _idle() -> void:
	while panel.working():
		await process_frame


func _aimed() -> void:
	await click("Nav/Range")
	deck = app.panels.Range
	line = app.session.line
	if not await open_page("site_aim"):
		return
	await click(ROOT + "Stage")
	check("site_aim.orbit", panel.reading.primary == "skein" and panel.reading.status == "clear"
		and panel.reading.drive.thrust_n > 0 and deck.rate == 0.0, true)
	var initial := line.snapshot()
	# Dispatch in one frame so these checks do not race worker completion.
	_tap(ROOT + "Simulate")
	_tap(ROOT + "Here")
	check("site_aim.free_mark", panel.working() and not panel._worker.cancelled(), true)
	_tap(ROOT + "Simulate")
	await _idle()
	check("site_aim.cancel", panel.issue, "Rehearsal cancelled.")
	await click(ROOT + "Aim")
	_tap(ROOT + "Simulate")
	_tap(ROOT + "Clear")
	check("site_aim.cancel_change", panel.working() and panel._worker.cancelled(), true)
	await _idle()
	check("site_aim.stale", panel.proposal.is_empty() and not panel.accepted and line.snapshot() == initial, true)

	await _set_site("3.250000012", "4.000000013")
	var site: Dictionary = panel._target.duplicate(true)
	var fields := _fields()
	check("site_aim.mark", panel.aiming and fields == ["3.2500000", "4.0000000"], true)
	_tap(ROOT + "Simulate")
	_tap(ROOT + "Set")
	check("site_aim.in_progress", panel.working() and not panel._worker.cancelled(), true)
	_tap(ROOT + "Simulate")
	await _idle()
	await _set_site("3.250000012", "4.000000013")
	await click(ROOT + "Simulate")
	await _idle()
	check("site_aim.reviewed", panel.proposal.get("ok", false), true)
	if panel.proposal.is_empty():
		print(panel.issue)
		return
	var plan: Dictionary = panel.proposal.duplicate(true)
	var review = panel._review
	# The monitor and then the solver each build their own local frame.
	# Compare each complete site at its own longitude normalization step.
	var reading := Ground.site(site.lat_rad, site.lon_rad)
	check("site_aim.reading", panel.reading.site, reading)
	check("site_aim.target", plan.target, Ground.site(reading.lat_rad, reading.lon_rad))
	await text_in(ROOT + "Latitude", "bad")
	await click(ROOT + "Set")
	check("site_aim.invalid", panel._target == site and panel.proposal == plan and _fields() == ["bad", fields[1]], true)
	await text_in(ROOT + "Latitude", fields[0])
	await click(ROOT + "Set")
	check("site_aim.restored", panel.proposal == plan and panel._review == review and panel._target == site, true)
	check("site_aim.untouched", line.snapshot() == initial, true)
	if panel.proposal.is_empty():
		return
	await click(ROOT + "Use")
	var scheduled := line.snapshot()
	var queue := line.burns().view(line.active())
	check("site_aim.loaded", panel.accepted and not queue.armed and not queue.nodes.is_empty(), true)
	await click(ROOT + "Set")
	check("site_aim.confirmed", panel.accepted and panel.proposal == plan and panel._review == review
		and panel._target == site and panel.issue.is_empty() and line.snapshot() == scheduled, true)

	# The last digit changes the real target but the seven-place display is identical.
	await text_in(ROOT + "Longitude", "4.000000014")
	await click(ROOT + "Set")
	check("site_aim.changed", panel._target.lat_rad == site.lat_rad and panel._target.lon_rad != site.lon_rad
		and _fields() == fields, true)
	check("site_aim.invalidated", not panel.accepted and panel.proposal.is_empty() and panel._review == null, true)
	check("site_aim.warning", panel.issue, "The mark changed. Scheduled burns keep their original commands.")
	check("site_aim.schedule", line.snapshot() == scheduled and line.burns().view(line.active()) == queue, true)


func run() -> void:
	var phase := OS.get_cmdline_user_args()[0]
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://descent-site.json"
	if phase == "descent_site_aim":
		check("site_aim.fixture", _orbit_fixture(), true)
	if not failed:
		root.add_child(app)
		await process_frame
		match phase:
			"descent_site_entry": await _entry()
			"descent_site_aim": await _aimed()
			_: check("site.unknown", phase, "known phase")
	print("DONE ", count)
	quit(1 if failed else 0)
