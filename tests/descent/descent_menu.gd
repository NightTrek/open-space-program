extends "res://tests/descent/controls.gd"
## Follow the next rehearsal through the live range without replacing its schedule.
const UI = preload("res://client/program/palette.gd")


func _action_style(id: String, title: String, primary: bool) -> void:
	var button: Button = panel.get_node("Simulate")
	var face := button.get_theme_stylebox("normal") as StyleBoxFlat
	var ring := button.get_theme_stylebox("focus") as StyleBoxFlat
	check(id, [button.text, button.disabled, face.bg_color, button.get_theme_color("font_color"), ring.border_color],
		[title, false, UI.PRIMARY if primary else UI.EDGE, UI.DARK if primary else UI.TEXT,
			UI.DARK if primary else UI.FOCUS])


func _choice(id: String) -> bool:
	for key in ["Free", "Aim"]:
		var button: Button = panel.get_node(key)
		if not button.toggle_mode or button.button_pressed != (id == key) or \
				button.accessibility_name.contains("selected") != (id == key):
			return false
	return true


func _cue(id: String) -> bool:
	for key in ["Free", "Aim"]:
		var button: Button = panel.get_node(key)
		var mark := button.get_node_or_null("Selection") as ColorRect
		if not mark or mark.is_visible_in_tree() != (id == key):
			return false
		if mark.visible and (mark.mouse_filter != Control.MOUSE_FILTER_IGNORE or mark.size.y < 2
				or not button.get_global_rect().grow(-3).encloses(mark.get_global_rect())):
			return false
	return true


func _hover(id: String) -> bool:
	var button: Button = panel.get_node(id)
	var motion := InputEventMouseMotion.new()
	motion.position = button.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)
	return root.gui_get_hovered_control() == button and _cue(id)


func _settle() -> void:
	while panel.working():
		await process_frame


func _pad() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	var before := line.snapshot().duplicate(true)
	if not await open_page("menu"):
		return
	var trial: Button = panel.get_node("Simulate")
	var aim: Button = panel.get_node("Aim")
	check("menu.start", [line.active().state.name, deck.rate, deck.busy(), panel.aiming], ["Spire", 0.0, false, false])
	await capture("descent_free")
	check("menu.free_initial", _choice("Free") and _cue("Free"), true)
	_action_style("menu.free_secondary", "Rehearse", false)
	await click(ROOT + "Here")
	var site: Dictionary = panel.reading.site.duplicate(true)
	check("menu.marked", not site.is_empty() and panel.reading.target.distance_m == 0.0, true)
	await click(ROOT + "Free")
	await press(KEY_TAB)
	check("menu.tab", aim.has_focus(), true)
	await press(KEY_ENTER)
	check("menu.aim", panel.aiming and aim.has_focus(), true)
	await capture("descent_aim")
	check("menu.aim_hint", trial.tooltip_text, "On a copy, adjust the release burn toward the marked site.")
	check("menu.aim_description", trial.accessibility_description, trial.tooltip_text)
	_action_style("menu.aim_secondary", "Rehearse", false)
	check("menu.aim_selected", _choice("Aim"), true)
	check("menu.aim_focus", _hover("Aim") and aim.has_focus() and _cue("Aim"), true)
	check("menu.aim_next", panel.get_node("Report").text, "Next rehearsal   ·   Aim at site")
	check("menu.mode_tips", aim.accessibility_description == aim.tooltip_text
		and aim.tooltip_text.contains("mark") and aim.tooltip_text.contains("release time")
		and panel.get_node("Free").accessibility_description.contains("comparison"), true)
	await press(KEY_ENTER)
	check("menu.repeat", _choice("Aim") and panel.aiming and aim.has_focus(), true)
	await click(ROOT + "Free")
	check("menu.free", _choice("Free") and not panel.aiming and panel.get_node("Free").has_focus(), true)
	check("menu.free_hint", trial.tooltip_text, "Fly a copy. The mark is for comparison only.")
	check("menu.free_description", trial.accessibility_description, trial.tooltip_text)
	check("menu.free_focus", _hover("Free") and _cue("Free"), true)
	check("menu.free_next", panel.get_node("Report").text, "Next rehearsal   ·   Free site")
	check("menu.preserved", site == panel.reading.site and before == line.snapshot() and not panel.working(), true)


func _orbit() -> void:
	await press(KEY_L)
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	var s: Dictionary = line.active().state
	check("high.orbit", [line.computer().status, s.phase, s.density_kg_m3], ["Orbit established", "orbit", 0.0])
	var before := line.snapshot().duplicate(true)
	if not await open_page("high"):
		return
	check("high.world", [panel.reading.primary, panel.reading.atmosphere], ["vela", true])
	_action_style("high.secondary", "Rehearse", false)
	check("high.notice", panel.get_node("Notice").text,
		"This world has an atmosphere. Coast and braking estimates omit drag. Rehearsal requires an airless world.")
	var limit: String = panel.get_node("Uncertainty").text
	check("high.coast", limit.contains("drag omitted") and limit.contains("terrain is visual only"), true)
	await capture("descent_vela")
	if not panel.get_node("Clear").disabled:
		await click(ROOT + "Clear")
	await click(ROOT + "Aim")
	await click(ROOT + "Simulate")
	check("high.no_mark", panel.get_node("Notice").text, "Mark a landing site first.")
	await click(ROOT + "Here")
	# Inspect the live action before the main thread collects the refusal.
	_tap(ROOT + "Simulate")
	_action_style("high.cancel", "Cancel", true)
	await _settle()
	check("high.refusal", panel.get_node("Notice").text, "This rehearsal assumes an airless surface.")
	_action_style("high.return", "Rehearse", false)
	check("high.unchanged", line.snapshot() == before and not panel.proposal and not panel.accepted, true)


func _cancel(site: Dictionary) -> void:
	var before := line.snapshot().duplicate(true)
	var trial: Button = panel.get_node("Simulate")
	# Cancel before the main thread joins even a very short rehearsal.
	_tap(ROOT + "Simulate")
	check("trial.busy", [panel.working(), trial.text, trial.disabled], [true, "Cancel", false])
	_action_style("trial.cancel", "Cancel", true)
	check("trial.hint", trial.tooltip_text, "Cancel the rehearsal. Keep the live flight and scheduled burns unchanged.")
	check("trial.description", trial.accessibility_description, trial.tooltip_text)
	_tap(ROOT + "Simulate")
	check("trial.stopping", panel.get_node("Notice").text, "Cancelling rehearsal…")
	await _settle()
	check("trial.stopped", panel.get_node("Notice").text, "Rehearsal cancelled.")
	check("trial.ready", [trial.text, trial.accessibility_description, trial.has_focus()],
		["Rehearse", "Fly a copy. The mark is for comparison only.", true])
	_action_style("trial.primary", "Rehearse", true)
	check("trial.preserves", site == panel.reading.site and line.snapshot() == before and not panel.proposal, true)


func _hop() -> void:
	# A short vertical flight gives the planner a real airless approach.
	await click("Workshop/Site")
	await click("Workshop/Overlay/Site1")
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await click("Range/Power/Stage")
	await click("Range/Power/Full")
	await _advance("0.75")
	await click("Range/Power/Cut")
	await _advance("9")
	if not await open_page("hop"):
		return
	var before := line.snapshot().duplicate(true)
	check("hop.approach", [panel.reading.primary, panel.reading.atmosphere, panel.reading.status],
		["skein", false, "approach"])
	var delay: LineEdit = panel.get_node("Delay")
	check("hop.retained", [delay.editable, delay.text], [false, "30"])
	check("hop.delay", delay.tooltip_text.contains("approach") and delay.tooltip_text.contains("no release delay")
		and delay.tooltip_text == delay.accessibility_description, true)
	await click(ROOT + "Here")
	var site: Dictionary = panel.reading.site.duplicate(true)
	await click(ROOT + "Aim")
	await click(ROOT + "Simulate")
	await _settle()
	check("hop.refused", panel.get_node("Notice").text, "Site targeting starts on an orbit clear of the surface.")
	await click(ROOT + "Free")
	await _cancel(site)
	await click(ROOT + "Simulate")
	await _settle()
	check("hop.rehearsed", panel.issue, "")
	check("hop.offer", panel.proposal.get("ok", false) and not panel.accepted, true)
	check("hop.unchanged", line.snapshot() == before and panel.reading.site == site and not deck.busy(), true)
	if not panel.proposal:
		return
	check("hop.trial", panel.get_node("Footprint").text.begins_with("Trial"), true)
	check("hop.trial_burn", [panel.proposal.nodes.size(), panel.get_node("Report").text.get_slice("   ·   ", 0)],
		[1, "1 burn"])
	await capture("descent_trial")
	await click(ROOT + "Use")
	check("hop.draft", panel.accepted and not line.burns().active()
		and panel.get_node("Footprint").text.begins_with("Draft"), true)
	await click(ROOT + "Arm")
	check("hop.armed", line.burns().active() and panel.get_node("Simulate").disabled
		and panel.get_node("Free").disabled and panel.get_node("Aim").disabled, true)
	check("hop.locked", _choice("Free") and _cue("Free")
		and panel.get_node("Footprint").text.begins_with("Armed"), true)
	check("hop.armed_burn", [line.burns().view(line.active()).nodes.size(),
		panel.get_node("Report").text.get_slice("   ·   ", 0)], [1, "1 burn"])
	await capture("descent_armed")
	await click(ROOT + "Manual")
	check("hop.manual", [line.control_owner(), line.burns().active(), deck.rate, line.clock_s],
		["manual", false, 0.0, 9.75])


func _fresh(id: String) -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://descent-menu-" + id + ".json"
	root.add_child(app)
	await process_frame


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	await _fresh("vela")
	await _pad()
	await _orbit()
	app.queue_free()
	await process_frame
	await _fresh("skein")
	await _hop()
	print("DONE ", count)
	quit(1 if failed else 0)
