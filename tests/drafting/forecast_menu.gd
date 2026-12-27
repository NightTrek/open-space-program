extends "res://tests/drafting/estimate_menu.gd"
## Follow the real estimates buttons and read the complete visible stage rows.
const Sheet = preload("res://client/drafting/library_menu.gd")


func _frame_fits() -> bool:
	if not _layout().is_empty() or desk._panel.get_theme_stylebox("panel").bg_color != Sheet.FRAME:
		return false
	for item in desk.get_children():
		if item is Button and item.is_visible_in_tree() and not item.disabled:
			var ring: StyleBoxFlat = item.get_theme_stylebox("focus")
			if ring.border_color != Sheet.AMBER or ring.border_width_top < 2:
				return false
	return true


func _motors() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await click(ANALYSIS)
	var reading: Dictionary = desk.record.duplicate(true)
	await click(MENU + "Geometry")
	await click(MENU + "Feeds")
	check("forecast.focus", _focused("Close") and _read("FeedCard/Title").contains("Towline"), true)
	check("forecast.next", await _tab_to("NextPage"), true)
	await capture("forecast_spire")
	await press(KEY_ENTER)
	check("forecast.forward", [_focused("PrevPage"), _read("FeedCard/Title").contains("Kite"),
		_read("Page"), _read("Subtitle").contains("Event 1")], [true, true, "2 of 2", true])
	check("forecast.frame", _frame_fits(), true)
	await capture("forecast_upper")
	check("forecast.previous", await _tab_to("PrevPage"), true)
	await press(KEY_ENTER)
	check("forecast.reverse", [_focused("NextPage"), _read("FeedCard/Title").contains("Towline"),
		_read("Page"), _read("Subtitle").contains("Vela")], [true, true, "1 of 2", true])
	await click(MENU + "Back")
	check("forecast.back", _focused("Feeds") and desk.get_node("Geometry").button_pressed, true)
	await press(KEY_TAB)
	await press(KEY_ENTER)
	check("vacuum.focus", _focused("Close") and desk.has_node("Budget"), true)
	check("vacuum.frame", _frame_fits() and not desk.has_node("ScrollHint"), true)
	var budget: Dictionary = reading.vacuum
	check("vacuum.units", [_read("Budget/Total"), _read("Budget/Usable"), _read("Budget/Trapped"),
		_read("Budget/Stages/Rows/Delta1")], ["%.0f m/s" % budget.dv_mps, "%.2f kg" % budget.usable_kg,
		"%.2f kg" % budget.trapped_kg, "%.0f m/s" % budget.stages[1].dv_mps])
	await capture("forecast_vacuum")
	await click(MENU + "Feeds")
	await click(MENU + "Back")
	check("vacuum.link", _focused("Vacuum") and desk.get_node("Geometry").button_pressed, true)
	await click(MENU + "Close")
	check("forecast.read_only", not desk.visible and app.session.snapshot() == before and desk.record == reading, true)


func _short() -> void:
	await click("Nav/New")
	await click(ANALYSIS)
	await click(MENU + "Feeds")
	check("forecast.empty", _read("Subtitle").contains("No motors") and not desk.has_node("FeedCard")
		and _frame_fits(), true)
	await press(KEY_TAB)
	check("forecast.empty_back", _focused("Back"), true)
	await press(KEY_ENTER)
	await click(MENU + "Vacuum")
	check("vacuum.empty", _read("Budget/Total") == "0 m/s" and not desk.has_node("ScrollHint"), true)
	await press(KEY_ESCAPE)
	var plan = app.session.library.bench
	check("forecast.one_build", plan.place("pod") and plan.place("drum", plan.selected)
		and plan.place("kite", plan.selected), true)
	app.get_node("Workshop").rebuilt()
	await click(ANALYSIS)
	await click(MENU + "Feeds")
	check("forecast.one", _read("FeedCard/Title").contains("Kite") and not desk.has_node("NextPage")
		and not desk.has_node("PrevPage") and _frame_fits(), true)
	await click(MENU + "Close")
	check("forecast.dismiss", not desk.visible, true)
	await click("Workshop/Inspector/Adjust")
	await click("Workshop/Inspector/Enabled")
	await click(ANALYSIS)
	await click(MENU + "Feeds")
	check("forecast.isolated", _read("FeedCard/Status"), "Engine isolated")
	await click(MENU + "Back")
	await click(MENU + "Vacuum")
	check("vacuum.trapped", _read("Budget/Trapped"), "5700.00 kg")
	await click(MENU + "Close")
	await click("Workshop/Inspector/Enabled")
	check("vacuum.second_motor", plan.place("kite", plan.selected), true)
	app.get_node("Workshop").rebuilt()
	await click(ANALYSIS)
	await click(MENU + "Vacuum")
	check("vacuum.simultaneous", _read("Budget/Stages/Rows/Motors0") == "2 × Kite"
		and _read("Budget/Assumptions").contains("Opposing thrust cancels"), true)
	await click(MENU + "Close")


# is_visible_in_tree alone counts clipped labels. A row is readable only
# when its whole panel, including the second line, fits in the viewport.
func _visible_stages(scroll: ScrollContainer) -> Array:
	var result := []
	var rows := scroll.get_node("Rows")
	for panel in rows.get_children():
		if not panel is Panel or not scroll.get_global_rect().encloses(panel.get_global_rect()):
			continue
		for title in rows.get_children():
			if title is Label and title.text.begins_with("Stage ") and title.is_visible_in_tree() \
					and panel.get_global_rect().has_point(title.get_global_rect().get_center()):
				result.append(title.text.trim_prefix("Stage ").to_int())
				break
	return result


func _pages(scroll: ScrollContainer, key: Key) -> Array:
	var visited := []
	var stages := []
	while scroll.scroll_vertical not in visited:
		visited.append(scroll.scroll_vertical)
		for index in _visible_stages(scroll):
			if index not in stages:
				stages.append(index)
		await press(key)
		await process_frame
	stages.sort()
	return stages


func _wheel_down(scroll: ScrollContainer) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_DOWN
		event.position = scroll.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _seven() -> void:
	await click("Nav/New")
	var plan = app.session.library.bench
	var ready: bool = plan.place("pod")
	for i in 7:
		ready = ready and plan.place("kite", plan.selected, "bottom", {"stage": i * 2})
	app.get_node("Workshop").rebuilt()
	await process_frame
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await click(ANALYSIS)
	var reading: Dictionary = desk.record.duplicate(true)
	var expected: Array = reading.vacuum.stages.map(func(stage): return stage.index)
	check("vacuum.fixture", [ready, expected], [true, [0, 2, 4, 6, 8, 10, 12]])
	await click(MENU + "NextPage")
	await click(MENU + "NextWarning")
	await click(MENU + "Geometry")
	var warning := _read("Warning")
	check("vacuum.keyboard", await _tab_to("Vacuum"), true)
	await press(KEY_ENTER)
	await process_frame
	var scroll: ScrollContainer = desk.get_node("Budget/Stages")
	check("vacuum.start", _visible_stages(scroll), [0, 2])
	check("vacuum.page_down", await _pages(scroll, KEY_PAGEDOWN), expected)
	check("vacuum.final", _visible_stages(scroll), [10, 12])
	check("vacuum.hint", _read("ScrollHint").contains("Page Up") and _read("ScrollHint").contains("Page Down")
		and _frame_fits(), true)
	var hint := desk.get_node_or_null("ScrollHint") as Label
	check("vacuum.endpoints", hint and _hover(hint) and hint.get_tooltip().contains("Home and End")
		and hint.accessibility_description == hint.get_tooltip(), true)
	await capture("forecast_last_stages")
	await press(KEY_TAB)
	check("vacuum.page_up", await _pages(scroll, KEY_PAGEUP), expected)
	check("vacuum.first", _focused("Back") and scroll.scroll_vertical == 0, true)
	await _wheel_down(scroll)
	check("vacuum.wheel", scroll.scroll_vertical > 0, true)
	check("vacuum.mixed", await _pages(scroll, KEY_PAGEDOWN), expected.slice(1))
	await press(KEY_HOME)
	check("vacuum.home", _visible_stages(scroll), [0, 2])
	await press(KEY_END)
	check("vacuum.end", _visible_stages(scroll), [10, 12])
	await press(KEY_ENTER)
	check("vacuum.restore", _focused("Vacuum") and _events(3) and _read("Warning") == warning
		and desk.get_node("Geometry").button_pressed, true)
	await click(MENU + "Feeds")
	await click(MENU + "NextPage")
	check("forecast.middle", _focused("NextPage"), true)
	await click(MENU + "Back")
	check("forecast.restore", _focused("Feeds") and _events(3) and _read("Warning") == warning
		and desk.get_node("Geometry").button_pressed, true)
	await press(KEY_ESCAPE)
	check("vacuum.read_only", not desk.visible and app.session.snapshot() == before and desk.record == reading, true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://forecast-menu.json"
	root.add_child(app)
	await process_frame
	desk = app.panels.Workshop.popup
	await _motors()
	await _short()
	await _seven()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
