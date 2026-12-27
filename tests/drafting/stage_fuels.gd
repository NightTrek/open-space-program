extends "res://tests/drafting/forecast_menu.gd"
## Exercise both users of the stage card through the viewport while paused.
const Plan = preload("res://core/drafting/plan.gd")
const Wire = preload("res://core/storage/wire.gd")
const REPORT := "Range/Report/"
const MIX := REPORT + "Mixtures/"
const BOOSTER := {"Kerosene": ["5555.56 kg", "0.00 kg"], "Oxygen": ["14444.44 kg", "0.00 kg"]}
const UPPER := {"Kerosene": ["1583.33 kg", "0.00 kg"], "Oxygen": ["4116.67 kg", "0.00 kg"]}
const ALDER := ["pod", "hydrogen_225", "oxygen_225", "sundew_225", "split_320",
	"methane_320", "oxygen_320", "juniper_320"]
var _first_issue := {}
var _activations := 0


func _joy(code: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _count_press() -> void:
	_activations += 1


func _pad_advance(tag: String, path: String, direction: JoyButton, expected: String) -> void:
	var action: Button = app.get_node(path + "StageFuels")
	action.pressed.connect(_count_press)
	await _joy(direction)
	check(tag + ".pad.focus", action.has_focus(), true)
	var before := _activations
	if action.has_focus():
		await _joy(JOY_BUTTON_A)
	var title := app.get_node_or_null(path + "Budget/Breakdown/Stage") as Label
	check(tag + ".pad.once", [_activations - before, action.has_focus(),
		title.text if title and title.is_visible_in_tree() else ""], [1, true, expected])


func _reverse_tab() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _cancel(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	for down in [true, false]:
		var motion := InputEventMouseMotion.new()
		motion.position = at if down else at + Vector2(0, 85)
		if not down:
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			motion.relative = motion.position - at
		root.push_input(motion, true)
		await process_frame
		var event := InputEventMouseButton.new()
		event.position = motion.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _available(path: String) -> bool:
	var action := app.get_node_or_null(path + "StageFuels") as Button
	var card: Control = app.get_node(path + "Budget")
	return action and action.is_visible_in_tree() and not action.disabled and action.focus_mode == Control.FOCUS_ALL \
		and card.size == Vector2(504, 402) and card.get_global_rect().encloses(action.get_global_rect()) \
		and action.text.begins_with("Stage ") and action.text.contains("propellants") and _fits(action) \
		and action.accessibility_name == action.text


func _issue(key: String, actual: Variant) -> bool:
	if not _first_issue:
		_first_issue[key] = actual
	return false


func _details(path: String, stage: String, expected: Dictionary) -> bool:
	var card: Control = app.get_node(path + "Budget")
	var panel := card.get_node_or_null("Breakdown") as Control
	var action: Button = app.get_node(path + "StageFuels")
	if not panel or not panel.is_visible_in_tree() or not action.has_focus() or not _fits(action) \
			or action.accessibility_name != action.text:
		return _issue("action", [panel != null, action.has_focus(), action.text, _fits(action)])
	var spoken := action.accessibility_description
	var visible := {}
	var rects := [action.get_global_rect()]
	for label in panel.get_children():
		if not label is Label or not label.visible:
			continue
		var rect: Rect2 = label.get_global_rect()
		if not _fits(label) or not card.get_global_rect().encloses(rect):
			return _issue("fit", [label.text, rect, card.get_global_rect()])
		for taken in rects:
			if taken.intersects(rect):
				return _issue("overlap", [label.text, rect, taken])
		rects.append(rect)
		visible[str(label.name)] = label.text
	if visible.get("Stage") != stage or not spoken.begins_with("Showing " + stage + ".") or visible.get("Usable") != "Usable" \
			or visible.get("Trapped") != "Trapped":
		return _issue("headers", [stage, visible, spoken])
	var actual := {}
	for i in expected.size():
		var name = visible.get("Species%d" % i)
		var amounts := [visible.get("Usable%d" % i), visible.get("Trapped%d" % i)]
		if not name or not spoken.contains("%s. Usable %s. Trapped %s." % [name, amounts[0], amounts[1]]):
			return _issue("description", [visible, spoken])
		actual[name] = amounts
	return (actual == expected and visible.size() == 3 + 3 * expected.size()) or _issue("amounts", [expected, visible])


func _paging_hover(path: String, stage: String) -> bool:
	var usage: Label = app.get_node(path + "Budget/Stages/Rows/Usable0")
	var action: Button = app.get_node(path + "StageFuels")
	return _hover(usage) and usage.get_tooltip().contains("Kerosene   5555.56 kg") \
		and usage.get_tooltip().contains("Oxygen   14444.44 kg") and _hover(action) \
		and _details(path, stage, BOOSTER) and action.get_tooltip(action.size * 0.5).is_empty()


func _spire_details() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await click(ANALYSIS)
	var report: Dictionary = desk.record.duplicate(true)
	await click(MENU + "Geometry")
	await click(MENU + "Vacuum")
	check("spire.action", _available(MENU), true)
	if _available(MENU):
		var action: Button = desk.get_node("StageFuels")
		var usage: Label = desk.get_node("Budget/Stages/Rows/Usable0")
		check("spire.hover", _hover(usage) and usage.tooltip_text.contains("Kerosene   5555.56 kg")
			and usage.tooltip_text.contains("Oxygen   14444.44 kg"), true)
		await _reverse_tab()
		check("spire.reverse", action.has_focus(), true)
		await press(KEY_ENTER)
		check("spire.first", _details(MENU, "Stage 0  ·  1 of 2", BOOSTER)
			and action.text.begins_with("Next") and action.text.contains("Stage 1"), true)
		check("spire.paging_hover", _paging_hover(MENU, "Stage 0  ·  1 of 2"), true)
		await _cancel(action)
		check("spire.cancel", _details(MENU, "Stage 0  ·  1 of 2", BOOSTER), true)
		await _cancel(app.get_node("Nav/Save"))
		check("spire.header_cancel", not FileAccess.file_exists(app.slot + ".workshop")
			and desk.has_node("Budget/Breakdown"), true)
		await click("Nav/Save")
		check("spire.saved", FileAccess.file_exists(app.slot + ".workshop") and desk.has_node("Budget/Breakdown"), true)
		await click(MENU + "StageFuels")
		check("spire.second", _details(MENU, "Stage 1  ·  2 of 2", UPPER) and action.text.contains("assumptions"), true)
		await press(KEY_SPACE)
		check("spire.assumptions", _available(MENU) and not _read("Budget/Assumptions").is_empty()
			and _fits(desk.get_node("Budget/Residual"))
			and not action.accessibility_description.contains("4116.67"), true)
		await press(KEY_TAB)
		check("spire.loop", _focused("Close"), true)
		await _pad_advance("spire", MENU, JOY_BUTTON_DPAD_UP, "Stage 0  ·  1 of 2")
		await click(MENU + "Back")
		check("spire.return", _focused("Vacuum") and desk.get_node("Geometry").button_pressed, true)
	await press(KEY_ESCAPE)
	check("spire.unchanged", not desk.visible and app.session.snapshot() == before and desk.record == report, true)


func _sensors() -> void:
	await click("Range/Measure")
	await click(REPORT + "Propellants")
	await click(MIX + "Vacuum")


func _edges(id: String, above: String, below: String, tag := "flight") -> void:
	var button: Button = app.get_node(MIX + id)
	var expected := {KEY_LEFT: "Focus0", KEY_UP: above, KEY_RIGHT: "Close", KEY_DOWN: below, KEY_TAB: below}
	for key in expected:
		if not button.has_focus():
			# A cancelled click refocuses the same live control without
			# advancing a reading or leaving the report.
			await _cancel(button)
		var ready := button.has_focus()
		await press(key)
		var focus := root.gui_get_focus_owner()
		var path := str(app.get_path_to(focus)) if focus and app.is_ancestor_of(focus) else ""
		check("%s.%s.%s" % [tag, id, OS.get_keycode_string(key)],
			[ready, path], [true, REPORT + expected[key]])


func _flight_details() -> void:
	await click("Workshop/Fly")
	await click("Range/Power/Stage")
	var line = app.session.line
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var state: Dictionary = line.active().state.duplicate(true)
	await _sensors()
	var data: Dictionary = app.get_node(MIX.trim_suffix("/"))._data.duplicate(true)
	check("flight.action", _available(MIX) and app.get_node(MIX + "Stores").has_focus(), true)
	if _available(MIX):
		await press(KEY_TAB)
		await press(KEY_ENTER)
		check("flight.current", _details(MIX, "Stage 0  ·  Now  ·  1 of 2", BOOSTER), true)
		check("flight.paging_hover", _paging_hover(MIX, "Stage 0  ·  Now  ·  1 of 2"), true)
		await _edges("StageFuels", "Mixtures/Stores", "Close")
		await click(MIX + "StageFuels")
		check("flight.next", _details(MIX, "Stage 1  ·  2 of 2", UPPER), true)
		await _reverse_tab()
		await press(KEY_ENTER)
		check("flight.return", app.get_node(MIX + "Vacuum").has_focus() and not app.has_node(MIX + "StageFuels"), true)
		await _edges("Vacuum", "Propellants", "Close")
		await click(MIX + "Vacuum")
		await _edges("Stores", "Propellants", "Mixtures/StageFuels")
		await press(KEY_ENTER)
		var button: Button = app.get_node(MIX + "StageFuels")
		check("flight.reopen", _details(MIX, "Stage 0  ·  Now  ·  1 of 2", BOOSTER), true)
		await _reverse_tab()
		await _pad_advance("flight", MIX, JOY_BUTTON_DPAD_DOWN, "Stage 1  ·  2 of 2")
		var title := button.text
		await click(REPORT + "Loads")
		var before_pad := _activations
		var loads: Button = app.get_node(REPORT + "Loads")
		if loads.has_focus():
			await _joy(JOY_BUTTON_A)
		check("flight.pad.covered", [loads.has_focus(), button.is_visible_in_tree(),
			_activations - before_pad, button.text == title], [true, false, 0, true])
		await press(KEY_ENTER)
		check("flight.hidden", not button.is_visible_in_tree() and button.text == title, true)
		await click(REPORT + "Propellants")
		await click(REPORT + "Focus1")
		check("flight.motor", app.has_node(MIX + "FeedCard") and not app.has_node(MIX + "StageFuels"), true)
	await press(KEY_ESCAPE)
	check("flight.unchanged", not app.get_node("Range/Report").visible and app.session.snapshot() == before
		and line.active().state == state and app.get_node(MIX.trim_suffix("/"))._data == data, true)
	check("flight.paused", [line.clock_s, app.panels.Range.rate, line.active().state.fuel_kg,
		line.active().state.controls], [0.0, 0.0, 25700.0, state.controls])
	await click("Range/Power/Stage")
	await _sensors()
	check("flight.upper_action", _available(MIX), true)
	if _available(MIX):
		var details: Button = app.get_node(MIX + "StageFuels")
		details.pressed.connect(_count_press)
		var on_stores: bool = app.get_node(MIX + "Stores").has_focus()
		var start := _activations
		if on_stores:
			await _joy(JOY_BUTTON_A)
		check("flight.pad.other", [on_stores, _activations - start], [true, 0])
		# If the platform maps A to ui_accept, All stores can open normally.
		if app.has_node(MIX + "Vacuum"):
			await click(MIX + "Vacuum")
		await click(MIX + "StageFuels")
		check("flight.retained", _details(MIX, "Stage 1  ·  Now", UPPER)
			and not app.has_node(MIX + "Budget/Stages/Rows/Delta1"), true)
	await press(KEY_ESCAPE)
	await click("Nav/Workshop")


func _build(parts: Array, stages := {}) -> bool:
	await click("Nav/New")
	var plan = app.session.library.bench
	for i in parts.size():
		if not plan.place(parts[i], plan.selected, "bottom", {"stage": stages.get(i, 0)}):
			return false
	app.panels.Workshop.rebuilt()
	await process_frame
	return true


func _mixed(collar: String) -> void:
	var crossfeed := collar == "flume_225"
	var parts := ALDER.duplicate()
	parts[4] = collar
	check(collar + ".built", await _build(parts, {3: 1, 4: 1}), true)
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await click(ANALYSIS)
	await click(MENU + "Vacuum")
	check(collar + ".action", _available(MENU), true)
	if _available(MENU):
		if crossfeed:
			var trapped: Label = desk.get_node("Budget/Stages/Rows/Trapped0")
			check("crossfeed.hover", _hover(trapped) and trapped.tooltip_text == "Oxygen   4695.65 kg", true)
		await click(MENU + "StageFuels")
		check(collar + ".lower", _details(MENU, "Stage 0  ·  1 of 2", {"Methane": ["6750.00 kg", "0.00 kg"],
			"Oxygen": ["21600.00 kg", "4695.65 kg" if crossfeed else "0.00 kg"]}), true)
		await press(KEY_ENTER)
		var upper := {"Hydrogen": ["1000.00 kg", "0.00 kg"], "Oxygen": ["6000.00 kg", "0.00 kg"]}
		if crossfeed:
			upper = {"Hydrogen": ["217.39 kg", "782.61 kg"], "Oxygen": ["1304.35 kg", "0.00 kg"]}
		check(collar + ".upper", _details(MENU, "Stage 1  ·  2 of 2", upper), true)
	await press(KEY_ESCAPE)
	check(collar + ".unchanged", not desk.visible and app.session.snapshot() == before, true)


func _empty(tag: String) -> void:
	await click(ANALYSIS)
	await click(MENU + "Vacuum")
	var card: Control = desk.get_node("Budget")
	check(tag, not desk.has_node("StageFuels") and card.get_children().all(func(n):
		return not n is Label or not n.text.contains("Hover")), true)
	await _reverse_tab()
	check(tag + ".loop", _focused("Feeds"), true)
	await press(KEY_ESCAPE)


func _limited() -> void:
	await click("Nav/New")
	await _empty("empty")
	check("limited.build", await _build(["pod", "drum", "kite", "kite"]), true)
	await click(ANALYSIS)
	await click(MENU + "Vacuum")
	check("limited.action", _available(MENU), true)
	if _available(MENU):
		await click(MENU + "StageFuels")
		check("limited.group", _read("Budget/Stages/Rows/Motors0") == "2 × Kite"
			and _details(MENU, "Stage 0", UPPER), true)
	await press(KEY_ESCAPE)
	check("isolated.build", await _build(["pod", "drum", "kite"]), true)
	await click("Workshop/Inspector/Adjust")
	await click("Workshop/Inspector/Enabled")
	await _empty("isolated")
	check("isolated.trapped", desk.record.vacuum.trapped_kg, 5700.0)
	check("dry.build", await _build(["pod", "kite"]), true)
	await _empty("dry")


func _dry_flight() -> void:
	# Roll out the same tankless Kite inspected in the workshop.
	await click("Workshop/Fly")
	var line = app.session.line
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var state: Dictionary = line.active().state.duplicate(true)
	await _sensors()
	var stores := app.get_node_or_null(MIX + "Stores") as Button
	check("dry.flight", stores and stores.is_visible_in_tree() and stores.has_focus()
		and not app.has_node(MIX + "StageFuels") and app.get_node(MIX + "Budget/Usable").text == "0.00 kg", true)
	if stores:
		await _edges("Stores", "Propellants", "Close", "dry")
		await _cancel(stores)
		var ready := stores.has_focus()
		await _joy(JOY_BUTTON_DPAD_DOWN)
		check("dry.pad", ready and app.get_node(REPORT + "Close").has_focus(), true)
		await _cancel(stores)
		if stores.has_focus():
			await press(KEY_ENTER)
		var vacuum := app.get_node_or_null(MIX + "Vacuum") as Button
		check("dry.return", vacuum and vacuum.is_visible_in_tree() and vacuum.has_focus()
			and not app.has_node(MIX + "Budget"), true)
	await press(KEY_ESCAPE)
	check("dry.inert", not app.get_node("Range/Report").visible and line.clock_s == 0.0
		and app.panels.Range.rate == 0.0 and line.active().state == state and app.session.snapshot() == before, true)
	await click("Nav/Workshop")


func _long_stage() -> void:
	var number := 9007199254740991
	check("long.build", await _build(["pod", "drum", "kite", "split_160", "cask", "towline"],
		{2: number, 3: number}), true)
	var plan: Dictionary = app.session.library.bench.snapshot()
	var copy := Plan.new()
	check("long.roundtrip", copy.restore(Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(plan)))))
		and copy.snapshot() == plan, true)
	await click(ANALYSIS)
	await click(MENU + "Vacuum")
	await click(MENU + "StageFuels")
	var action: Button = desk.get_node("StageFuels")
	check("long.action", _details(MENU, "Stage 0  ·  1 of 2", BOOSTER)
		and action.text.contains("Stage %d propellants" % number) and _fits(action), true)
	await press(KEY_ENTER)
	check("long.title", _details(MENU, "Stage %d  ·  2 of 2" % number, UPPER), true)
	await press(KEY_ESCAPE)


func _many_species() -> void:
	# None of these separate feeds can supply a Kite. All four species
	# remain with the vehicle and must be readable within the same stage.
	check("stores.build", await _build(["pod", "ethanol_160", "propane_160", "oxygen_160",
		"nitrous_160", "kite"]), true)
	await click(ANALYSIS)
	await click(MENU + "Vacuum")
	check("stores.action", _available(MENU), true)
	if _available(MENU):
		await click(MENU + "StageFuels")
		check("stores.first", _details(MENU, "Stage 0  ·  1 of 2", {"Ethanol": ["0.00 kg", "1200.00 kg"],
			"Propane": ["0.00 kg", "600.00 kg"], "Oxygen": ["0.00 kg", "1800.00 kg"]})
			and desk.get_node("StageFuels").text.begins_with("More"), true)
		await press(KEY_ENTER)
		check("stores.last", _details(MENU, "Stage 0  ·  2 of 2", {"Nitrous oxide": ["0.00 kg", "5400.00 kg"]}), true)
	await press(KEY_ESCAPE)


func _overflow() -> void:
	var parts := ["pod"]
	var stages := {}
	for i in range(6, -1, -1):
		parts.append_array(["drum", "kite"])
		stages[parts.size() - 1] = 2 * i
		if i:
			stages[parts.size()] = 2 * i
			parts.append("split_160")
	check("sparse.build", await _build(parts, stages), true)
	await click(ANALYSIS)
	await click(MENU + "NextPage")
	await click(MENU + "Geometry")
	await click(MENU + "Vacuum")
	var scroll: ScrollContainer = desk.get_node("Budget/Stages")
	check("sparse.action", _available(MENU), true)
	if _available(MENU):
		check("sparse.tab", await _tab_to("StageFuels"), true)
		for i in 7:
			await press(KEY_ENTER)
			check("sparse.%d" % i, _details(MENU, "Stage %d  ·  %d of 7" % [2 * i, i + 1], UPPER)
				and 2 * i in _visible_stages(scroll), true)
		var title := "Stage 12  ·  7 of 7"
		var action: Button = desk.get_node("StageFuels")
		await press(KEY_HOME)
		check("sparse.home", _visible_stages(scroll) == [0, 2] and _details(MENU, title, UPPER)
			and action.text.contains("assumptions"), true)
		await _wheel_down(scroll)
		check("sparse.wheel", scroll.scroll_vertical > 0 and _details(MENU, title, UPPER), true)
		await press(KEY_END)
		check("sparse.end", _visible_stages(scroll) == [10, 12] and _details(MENU, title, UPPER)
			and action.text.contains("assumptions"), true)
	await click(MENU + "Back")
	check("sparse.return", _focused("Vacuum") and _events(3) and desk.get_node("Geometry").button_pressed, true)
	await press(KEY_ESCAPE)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://stage-fuels.json"
	root.add_child(app)
	await process_frame
	desk = app.panels.Workshop.popup
	await _spire_details()
	var saved := FileAccess.get_file_as_bytes(app.slot + ".workshop")
	await _flight_details()
	await _mixed("split_320")
	await _mixed("flume_225")
	await _limited()
	await _dry_flight()
	await _long_stage()
	await _many_species()
	await _overflow()
	check("inspection.readings", _first_issue, {})
	check("inspection.save", not saved.is_empty() and FileAccess.get_file_as_bytes(app.slot + ".workshop") == saved, true)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
