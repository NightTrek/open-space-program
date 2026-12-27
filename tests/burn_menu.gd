extends "res://tests/burn_day.gd"
## On Spire, put a different burn first in the forecast and in the live queue.
const ATLAS := "Range/Atlas/Console/"


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("menu." + id, actual, expected)


func _page(title: String) -> bool:
	var ui = planner.ui
	for name in ui.TABS:
		var button: Button = ui.buttons[name]
		var selected: bool = name == title
		var mark := button.get_node_or_null("Selection") as ColorRect
		if not mark or mark.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return false
		if selected != ui.pages[name].visible or selected != mark.is_visible_in_tree():
			return false
		if selected != button.button_pressed or selected != button.accessibility_name.contains("selected"):
			return false
		if not button.get_global_rect().encloses(mark.get_global_rect()) or not mark.size.x > 0:
			return false
		if not _help(button, name) or button.text != name:
			return false
	return ui.current == title


func _help(button: Button, term: String) -> bool:
	var tip := button.get_tooltip(button.size * 0.5)
	return tip.contains(term) and tip == button.accessibility_description


func _fits() -> bool:
	var label: Label = planner.ui.labels.guidance
	var font := label.get_theme_font("font")
	var px := label.get_theme_font_size("font_size")
	var extent := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	var area := label.get_global_rect()
	return extent.x <= area.size.x and extent.y <= area.size.y and area.end.y <= 786 \
		and not area.intersects(planner.ui.buttons.Arm.get_global_rect())


func _primary(button: Button) -> bool:
	return button.get_theme_stylebox("normal").bg_color == planner.ui.UI.PRIMARY


func _entries(rows: Array) -> Array:
	return rows.map(func(row): return [row.id, row.epoch_s, row.forward_mps])


func _draft(epoch: String, amount: String) -> void:
	await text_in(_path("Epoch"), epoch)
	await text_in(_path("Forward"), amount)
	await press(KEY_ESCAPE)
	await _wait()


func _edit() -> void:
	var ui = planner.ui
	var first: String = ui.labels.guidance.text
	var initially_disabled: bool = ui.buttons.Arm.disabled
	await capture("burn_menu_draft")
	await _draft("500", "30")
	await _desk("Apply")
	await _desk("NewBurn")
	await _draft("540", "20")
	var adding: String = ui.labels.guidance.text
	await _desk("Apply")
	var saved: Dictionary = line.burns().snapshot()
	await _draft("480", "12.5")
	check("prepared", _entries(saved.nodes), [["node-1", 500.0, 30.0], ["node-2", 540.0, 20.0]])
	check("proposal", _entries(planner.proposed()), [["node-2", 480.0, 12.5], ["node-1", 500.0, 30.0]])
	check("edit.action", ui.labels.guidance.text.get_slice("\n", 1), "Forecast edit only. Choose Update burn to apply.")
	check("edit.scheduled", ui.labels.guidance.text.get_slice("\n", 0), "First scheduled   ·   T+500.00 s   ·   30.000 m/s")
	check("edit.fit", _fits(), true)
	check("edit.action_help", _help(ui.buttons.Apply, "Update burn"), true)
	check("edit.arm_help", _help(ui.buttons.Arm, "Update burn") and _help(ui.buttons.Arm, "T+500.00 s"), true)
	check("edit.priority", _primary(ui.buttons.Apply) and not _primary(ui.buttons.Arm), true)
	check("draft.action", initially_disabled and first.contains("Add burn"), true)
	check("draft.add", adding.contains("Add burn") and adding.contains("forecast"), true)
	check("burn.page", _page("Burn"), true)
	check("edit.pending", planner.dirty and line.burns().snapshot() == saved, true)
	await capture("burn_menu_edit")
	await click("Nav/Save")
	var restored = app.Workshop.new()
	var loaded: bool = app.Checkpoint.read(app.slot + ".workshop", restored)
	check("save.queue", loaded and restored.line.burns().snapshot() == saved, true)
	check("save.clock", loaded and restored.line.clock_s == 420.0, true)
	check("save.draft", planner.dirty and planner.editing.epoch_s == 480.0, true)
	await _desk("Arm")
	check("original.armed", [planner.reading.armed, planner.reading.active_id, line.clock_s], [true, "node-1", 420.0])
	check("original.nodes", line.burns().snapshot().nodes, saved.nodes)
	check("original.disarm", ui.buttons.Arm.text == "Disarm" and _help(ui.buttons.Arm, "before ignition"), true)
	check("original.keeps_edit", planner.dirty and ui.labels.guidance.text.contains("Update burn"), true)
	await _desk("Arm")
	check("original.disarmed", not line.burns().active() and line.burns().snapshot().nodes == saved.nodes, true)
	await text_in(_path("Epoch"), "bad")
	await _desk("Apply")
	check("invalid.warning", ui.labels.hint.text, "Use finite components and a nonnegative burn epoch.")
	check("invalid.unchanged", line.burns().snapshot().nodes, saved.nodes)
	await text_in(_path("Epoch"), "480")
	await press(KEY_ENTER)
	await _wait()
	check("updated", _entries(planner.reading.nodes), [["node-2", 480.0, 12.5], ["node-1", 500.0, 30.0]])
	check("updated.quiet", not planner.dirty and not line.burns().active() and line.clock_s == 420.0, true)
	check("updated.arm", _help(ui.buttons.Arm, "T+480.00 s") and _primary(ui.buttons.Arm)
		and not _primary(ui.buttons.Apply) and ui.labels.guidance.text.contains("Arm schedule"), true)


func _forecast() -> void:
	var ui = planner.ui
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await _desk("Target")
	await _desk("Fit")
	await press(KEY_TAB)
	check("target.focus", ui.buttons.Burn.has_focus() and _page("Target"), true)
	await press(KEY_ENTER)
	check("burn.key", _page("Burn"), true)
	await press(KEY_ENTER)
	check("burn.repeat", _page("Burn"), true)
	await _desk("Target")
	check("target.unavailable", ui.buttons.Solve.disabled, true)
	# Both clicks are synchronous so a fast worker cannot finish between them.
	_tap(_path("Preview"))
	check("forecast.active", planner.working(), true)
	check("forecast.stop", ui.buttons.Preview.text == "Stop forecast" and _help(ui.buttons.Preview, "Stop"), true)
	check("forecast.other", ui.buttons.Solve.text == "Stop forecast" and _help(ui.buttons.Solve, "Stop")
		and ui.buttons.Solve.disabled, true)
	_tap(_path("Preview"))
	check("forecast.cancel", not planner.working() and ui.labels.hint.text == "Forecast cancelled.", true)
	check("forecast.restore", ui.buttons.Preview.text == "Rehearse" and _help(ui.buttons.Preview, "Rehearse")
		and ui.buttons.Solve.text == "Plot transfer" and _help(ui.buttons.Solve, "companion"), true)
	await _wait()
	check("forecast.passive", app.session.snapshot() == before, true)


func _offer() -> void:
	await _desk("Return")
	if not deck.chart.visible:
		await click("Range/Map")
	await click("Range/Chart/System")
	await click(ATLAS + "Transfer")
	await click(ATLAS + "Find")
	var old: Dictionary = line.burns().snapshot()
	await click(ATLAS + "Review")
	await _wait()
	var ui = planner.ui
	check("offer.real", planner.solution.get("destination", ""), "skein")
	check("offer.page", _page("Target"), true)
	check("offer.ready", ui.buttons.UsePair.text == "Use both burns" and not ui.buttons.UsePair.disabled, true)
	check("offer.action", ui.labels.guidance.text.contains("Use both burns") and _fits(), true)
	check("offer.help", _help(ui.buttons.Arm, "Use both burns") and _help(ui.buttons.UsePair, "Replace"), true)
	check("offer.priority", _primary(ui.buttons.UsePair) and not _primary(ui.buttons.Arm), true)
	check("offer.unchanged", line.burns().snapshot() == old and not line.burns().active(), true)
	await capture("burn_menu_transfer")
	var offer: Array = planner.solution.nodes.duplicate(true)
	await _desk("UsePair")
	check("offer.adopted", _page("Burn") and not line.burns().active() and line.clock_s == 420.0, true)
	check("offer.nodes", planner.reading.nodes.map(func(row): return row.epoch_s), offer.map(func(row): return row.epoch_s))
	await _desk("Undo")
	check("offer.reverted", line.burns().snapshot().nodes, old.nodes)


func _execute() -> void:
	var ui = planner.ui
	await text_in(_path("Horizon"), "120")
	await press(KEY_ESCAPE)
	await _wait()
	await _desk("Arm")
	check("updated.armed", [planner.reading.active_id, line.clock_s], ["node-2", 420.0])
	check("updated.waiting", _help(ui.buttons.Arm, "before ignition") and ui.labels.guidance.text.contains("T+480.00 s")
		and _fits(), true)
	await capture("burn_menu_armed")
	await _desk("ToNode")
	await text_in(_path("Interval"), "0.5")
	await _desk("Advance")
	check("live.clock", line.clock_s, 480.5)
	check("live.node", planner.reading.active_id, "node-2")
	check("live.engine", planner.firing() and planner.reading.progress.used_kg > 0.0, true)
	check("live.hint", ui.labels.hint.text.contains("Engine firing"), true)
	await _desk("Results")
	check("live.results", _page("Results") and ui.labels.goal.text == "12.500 m/s", true)
	check("live.action", _help(ui.buttons.Arm, "Interrupt") and ui.labels.guidance.text.contains("Disarm")
		and _fits(), true)
	await capture("burn_menu_firing")
	await _desk("Arm")
	check("live.interrupt", not line.burns().active() and line.clock_s == 480.5, true)
	check("live.record", planner.reading.history.back().outcome, "Interrupted")
	check("live.tail", _entries(planner.reading.nodes), [["node-1", 500.0, 30.0]])
	check("live.restore", ui.buttons.Arm.text == "Arm schedule" and _help(ui.buttons.Arm, "T+500.00 s"), true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://burn-menu.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	line = app.session.line
	deck = app.panels.Range
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("orbit", [line.active().state.name, line.clock_s, line.computer().status], ["Spire", 420.0, "Orbit established"])
	await press(KEY_N)
	planner = deck.get_node("Planner")
	await _wait()
	await _edit()
	await _forecast()
	await _offer()
	await _execute()
	print("DONE ", count)
	quit(1 if failed else 0)
