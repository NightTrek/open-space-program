extends "res://tests/drafting_ui.gd"
## Boot the shipping sandbox for each phase. All simulation changes must
## originate in viewport events on the running player's own controls.
const ROOT := "Range/Docking/"
const FORM := ROOT + "Pairing/"
const PILOT := ROOT + "Flight/Console/"
var deck


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "DOCK_DAY." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://dock-day.json"
	root.add_child(app)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if args else "dock_setup"
	check(phase + ".boot", app.name, "Sandbox")
	check(phase + ".workshop", app.page, "Workshop")
	if not failed:
		match phase:
			"dock_setup": await _setup()
			"dock_contact": await _contact()
			"dock_release": await _release()
			"dock_live": await _live()
			_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _setup() -> void:
	await click("Workshop/Fly")
	check("setup.range", app.page, "Range")
	line = app.session.line
	deck = app.panels.Range
	var untouched: Dictionary = app.session.snapshot()
	await click("Range/Flights")
	check("setup.practice_entry", app.has_node("Range/Report/Rehearse"), true)
	check("setup.live_entry", app.has_node("Range/Report/Live"), true)
	if failed:
		return
	await capture("docking_flights")
	await click("Range/Report/Live")
	check("setup.live_unavailable", app.get_node(FORM + "Confirm").disabled, true)
	await capture("docking_unavailable")
	await press(KEY_ESCAPE)
	check("setup.same_flight", untouched == app.session.snapshot(), true)
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	check("setup.panel", app.get_node(FORM).is_visible_in_tree(), true)
	check("setup.preview_paused", deck.rate == 0.0 and not deck.busy(), true)
	check("setup.sole_view", not deck.sky.visible and not deck.chart.visible, true)
	check("setup.can_prepare", app.get_node(FORM + "Confirm").disabled, false)
	await inspect("docking_pairing")
	await press(KEY_M)
	await press(KEY_Z)
	await press(KEY_SPACE)
	check("setup.no_input_leak", untouched == app.session.snapshot(), true)
	await click(FORM + "ChaserNext")
	check("setup.no_jets", app.get_node(FORM + "Jets").disabled, true)
	await click(FORM + "ChaserNext")
	check("setup.bench_has_no_collar", app.get_node(FORM + "Confirm").disabled, true)
	await click(FORM + "ChaserPrev")
	await click(FORM + "ChaserPrev")
	await click(FORM + "Jets")
	check("setup.cold", app.get_node(FORM).preview.view().jet_count, 0)
	await click(FORM + "Jets")
	check("setup.hot", app.get_node(FORM).preview.view().jet_count, 8)
	await click(FORM + "TargetPortNext")
	check("setup.rear_port", app.get_node(FORM).preview.view().b.id, 6)
	await click(FORM + "TargetPortPrev")
	await text_in(FORM + "Gap", "bad")
	check("setup.invalid", app.get_node(FORM + "Confirm").disabled, true)
	await text_in(FORM + "Gap", "40")
	await press(KEY_ESCAPE)
	check("setup.no_side_effects", untouched == app.session.snapshot(), true)
	await click(FORM + "Confirm")
	check("setup.working_pair", line.berth_ids(), [2, 3])
	check("setup.entries", line.flights.size(), 3)
	check("setup.unmodified", line.flights[0].snapshot() == untouched.line.flights[0], true)
	check("setup.no_time", line.clock_s, 0.0)
	check("setup.live_panel", app.get_node(ROOT + "Flight").is_visible_in_tree(), true)
	await press(KEY_G)
	check("setup.guide", line.berthing().view().mode, "guide")
	check("setup.gear", line.active().state.controls.gear, 1.0)
	await _step("5.015625")
	check("setup.at", line.clock_s, 5.015625)
	var interval: LineEdit = app.get_node(PILOT + "Interval")
	var width := interval.get_theme_font("font").get_string_size(interval.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, interval.get_theme_font_size("font_size")).x
	check("setup.interval_visible", width + interval.get_theme_stylebox("normal").get_minimum_size().x <= interval.size.x, true)
	check("setup.phase", line.active().state.partial_tick, 0.875)
	check("setup.closing", line.berthing().view().gap_m < 40.0, true)
	await inspect("docking_inbound")
	await click("Nav/Save")
	check("setup.written", FileAccess.file_exists(app.slot + ".workshop"), true)


func _step(seconds: String) -> void:
	await text_in(PILOT + "Interval", seconds)
	await click(PILOT + "Advance")
	while deck.busy():
		await process_frame
	await process_frame


func _tap(path: String) -> void:
	var button: Button = app.get_node(path)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)


func _restore(tag: String) -> bool:
	await click("Nav/Restore")
	check(tag + ".restored", app.page, "Range")
	if app.page != "Range":
		return false
	deck = app.panels.Range
	line = app.session.line
	check(tag + ".stopped", not deck.busy() and deck.rate == 0.0, true)
	check(tag + ".isolated", FileAccess.file_exists(app.slot), false)
	check(tag + ".focus", line.focus, 0)
	return true


func _contact() -> void:
	if not await _restore("contact"):
		return
	check("contact.age", line.clock_s, 5.015625)
	check("contact.guidance", line.berthing().view().mode, "guide")
	check("contact.slots", line.berth_ids(), [2, 3])
	var before := line.berthing().snapshot()
	await click("Range/Flights")
	await click("Range/Report/Focus2")
	check("contact.follow", line.current().id, 3)
	await click("Range/Flights")
	await click("Range/Report/Resume")
	check("contact.modal", app.get_node(PILOT + "Ports").is_visible_in_tree(), true)
	await click(PILOT + "Ports")
	check("contact.ports", app.get_node(ROOT + "Flight/Picker").visible, true)
	await press(KEY_ESCAPE)
	await press(KEY_C)
	check("contact.look", app.get_node(ROOT + "Flight").camera_name(), "Port")
	check("contact.read_only", line.berthing().snapshot() == before, true)
	await _step("12.5")
	var session := line.berthing()
	var state := session.view()
	check("contact.achieved", state.locked, true)
	check("contact.epoch", line.clock_s, 17.515625)
	check("contact.compressed", state.gap_m <= 0.0, true)
	check("contact.source", state.used_kg > 1.0, true)
	check("contact.disabled", app.get_node(PILOT + "Guide").disabled, true)
	check("contact.can_release", app.get_node(PILOT + "Release").disabled, false)
	await click(PILOT + "Exterior")
	await inspect("docking_locked")
	await press(KEY_ESCAPE)
	check("contact.inspect", deck.sky.visible, true)
	await click("Range/Flights")
	check("contact.protected", app.get_node("Range/Report/Retire").disabled, true)
	check("contact.cannot_drop", app.get_node("Range/Report/End").visible, false)
	await click("Range/Report/Resume")
	var frozen: Dictionary = app.session.snapshot()
	await click("Nav/Save")
	if not await _restore("contact.reload"):
		return
	check("contact.handoff", not app.get_node(ROOT.trim_suffix("/")).visible, true)
	check("contact.same", app.session.snapshot() == frozen, true)
	check("contact.distinct", line.berthing() != session, true)


func _release() -> void:
	if not await _restore("release"):
		return
	check("release.started_locked", line.berthing().view().locked, true)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	await click("Range/Flights")
	await click("Range/Report/Retire")
	await click("Range/Report/Retire")
	check("release.retire", line.flights.size(), 2)
	check("release.index", line.selected, 0)
	check("release.number", line.current().id, 2)
	check("release.label", app.nav._focus.text, "Flight 02   /   Primary   ·   Vela")
	await click("Range/Flights")
	await click("Range/Report/Resume")
	check("release.stable", line.berth_ids(), [2, 3])
	await click(PILOT + "Release")
	check("release.new_state", line.berthing().view().locked, false)
	check("release.velocity", line.berthing().view().closure_mps < 0.0, true)
	await _step("8")
	check("release.distance", line.berthing().view().gap_m > 1.0, true)
	await click(PILOT + "Return")
	check("release.survives_return", line.berth_ids(), [2, 3])
	await click("Range/Flights")
	check("release.end_enabled", app.get_node("Range/Report/End").is_visible_in_tree(), true)
	await capture("docking_departure")
	await click("Range/Report/End")
	check("release.independent", line.berthing() == null and line.berthing(3) == null, true)
	check("release.preserved", line.flights.size(), 2)
	await click("Nav/Save")


func _live() -> void:
	if not await _restore("live"):
		return
	check("live.independent", line.berthing() == null, true)
	check("live.survivors", line.flights.size(), 2)
	check("live.epoch", line.clock_s, 25.515625)
	var before := line.snapshot()
	var physical := line.companions()
	await press(KEY_M)
	await click("Range/Flights")
	await click("Range/Report/Live")
	check("live.available", not app.get_node(FORM + "Confirm").disabled, true)
	var preview = app.get_node(FORM).preview
	check("live.see_actual", preview.primary == physical[0] and preview.target == physical[1], true)
	check("live.distance", preview.view().gap_m > 1.0, true)
	await click(FORM + "TargetPortNext")
	check("live.alternate", app.get_node(FORM).preview.view().b.id, 6)
	await click(FORM + "TargetPortPrev")
	await click(FORM + "ChaserNext")
	check("live.self", app.get_node(FORM + "Confirm").disabled, true)
	await click(FORM + "ChaserPrev")
	check("live.unchanged", before == line.snapshot(), true)
	await inspect("docking_live")
	await click(FORM + "Confirm")
	check("live.no_artifacts", line.flights.size(), 2)
	check("live.active", line.berth_ids(), [2, 3])
	check("live.same_articles", line.companions() == physical, true)
	for i in 2:
		var s: Dictionary = physical[i].state
		for key in ["position_m", "velocity_mps", "angular_rps", "attitude_q", "parts", "burned_kg", "tick", "partial_tick"]:
			check("live.%d.%s" % [i,key], s[key] == before.flights[i].bodies[0][key], true)
	await click(PILOT + "Right")
	check("live.steer", line.berthing().view().controls.right, 1.0)
	await _step("0.125")
	check("live.paid", line.berthing().view().used_kg > 0.0, true)
	await click(PILOT + "Zero")
	check("live.zero", line.berthing().view().controls.right, 0.0)
	await press(KEY_H)
	check("live.hold", line.berthing().view().mode, "hold")
	var epoch := line.clock_s
	await text_in(PILOT + "Interval", "42")
	_tap(PILOT + "Advance")
	check("live.pending", deck.busy(), true)
	_tap(PILOT + "Return")
	await process_frame
	check("live.no_background_jump", not deck.busy() and line.clock_s == epoch, true)
	check("live.return", deck.chart.visible and not deck.sky.visible, true)
	await click("Range/Flights")
	await click("Range/Report/Resume")
	await click("Nav/Workshop")
	check("live.leave", app.page, "Workshop")
	await click("Nav/Range")
	check("live.resume", line.berthing().view().mode, "hold")
	check("live.paused", not deck.busy() and deck.rate == 0.0, true)
