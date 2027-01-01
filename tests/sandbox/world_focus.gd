extends "res://tests/sandbox/world_keys.gd"
## A pan can retire a keyboard target before the mouse comes up.
## Keep confirmation on the map unless the pilot chose to release focus.
const START := Vector2(260, 470)
const NEAR := Vector2(340, 470)
const FAR := Vector2(860, 470)


func _pan_world(mode: String, key: Key) -> void:
	var tag := "world_focus." + mode
	var pointer := mode == "pointer"
	var free := pointer or mode == "escape"
	var short_pan := mode == "short"
	var quick := mode == "quick"
	await _pad_scene(tag)
	var fleet = app.session.line
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var help: Button = view.get_node("Help")
	var scale: Button = view.get_node("Worlds/Scale")
	var orra: Button = view.get_node("Worlds/Orra")
	var ship: Button = view.get_node("Ship")
	var calls := []
	var commands := []
	orra.pressed.connect(calls.append.bind("Orra"))
	ship.pressed.connect(calls.append.bind("Ship"))
	deck.get_node("Power").request.connect(func(id, _value): commands.append(id))

	await press(KEY_M)
	await process_frame
	if pointer:
		await click(WIDE + "Help")
	else:
		await _reach(help, [])
		if _focused(help):
			await press(KEY_ENTER)
		await press(KEY_TAB)
	var ready: bool = view.is_visible_in_tree() and help.text == "Done" and scale.text == "All worlds" \
		and scale.is_visible_in_tree() and (pointer or _focused(scale)) and fleet.active().state.stage == 0
	check(tag + ".menu", ready, true)
	if not ready:
		return
	if pointer:
		await click(WIDE + "Worlds/Scale")
	else:
		await press(KEY_ENTER)
	await _point(START)
	if not pointer:
		await press(KEY_TAB)
	var origin := orra.get_global_rect().get_center()
	var wide: bool = scale.text == "Vela system" and orra.is_visible_in_tree() and _placed(orra.get_parent(), "orra") \
		and root.gui_get_hovered_control() == view.get_node("Plot") and (pointer or _focused(orra))
	check(tag + ".wide", wide, true)
	if not wide:
		return
	if mode == "escape":
		await press(KEY_ESCAPE)
	if free:
		check(tag + ".free", root.gui_get_focus_owner() == null, true)
	if mode == "enter":
		await capture("world_focus_orra")
		await process_frame

	await _mouse(START, true)
	check(tag + ".down", chart._drag == MOUSE_BUTTON_LEFT and (root.gui_get_focus_owner() == null if free else _focused(orra)), true)
	await _move(NEAR, NEAR - START)
	await process_frame
	check(tag + ".near", orra.is_visible_in_tree() and orra.get_global_rect().get_center().is_equal_approx(origin + NEAR - START) \
		and (root.gui_get_focus_owner() == null if free else _focused(orra)), true)
	var stop := NEAR if short_pan else FAR
	if quick:
		# Deliver the last motion and the release before the next layout.
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = stop
		motion.relative = stop - NEAR
		root.push_input(motion, true)
	elif not short_pan:
		await _move(stop, stop - NEAR)
		await process_frame
	var held := root.gui_get_focus_owner()
	await _mouse(stop, false)
	await process_frame
	check(tag + ".pan", [orra.is_visible_in_tree(), chart._drag, calls, commands, deck.rate],
		[short_pan, MOUSE_BUTTON_NONE, [], [], 0.0])
	var target: Button = null if free else (orra if short_pan else ship)
	check(tag + ".focus", [held == (orra if quick else target), root.gui_get_focus_owner() == target, target == null or _focused(target)],
		[true, true, true])
	if mode == "enter":
		await capture("world_focus_panned")
		await process_frame

	check(tag + ".before", [fleet.active().state.stage, fleet.clock_s, app.session.snapshot() == before],
		[0, 0.0, true])
	# Send both key edges before any clock update. Stop even an unexpected Play.
	if quick:
		await _pad(JOY_BUTTON_A)
	else:
		_key_now(key)
	var page = deck.pages.current
	var transfer: bool = page != null and page.name == "Atlas" and page.target_id == "orra" and page.console.section == "Transfer"
	var centered: bool = chart.project(chart.coast.initial).is_equal_approx(chart.CENTRE)
	var expected := [] if free else (["Orra"] if short_pan else ["Ship"])
	check(tag + ".target", [calls, commands, transfer, centered, deck.rate],
		[expected, [], short_pan, not free and not short_pan, 1.0 if free else 0.0])
	if deck.rate != 0.0:
		_key_now(KEY_SPACE)
	check(tag + ".flight", [fleet.active().state.stage, fleet.clock_s, deck.rate, app.session.snapshot() == before],
		[0, 0.0, 0.0, true])
	if transfer:
		await press(KEY_ESCAPE)
	await process_frame
	check(tag + ".settled", [view.is_visible_in_tree(), deck.pages.current == null, app.session.snapshot() == before],
		[true, true, true])


func _click_chart(at: Vector2, button: MouseButton, twice: bool) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = button
		if down:
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		event.pressed = down
		event.double_click = twice and down
		root.push_input(event, true)


func _fit_world(surface: String, button: MouseButton, immediate: bool) -> void:
	var tag := "world_focus.fit_" + surface.to_lower()
	var orbit := surface == "Ruler"
	if orbit:
		await _start(tag)
	else:
		await _pad_scene(tag)
		await press(KEY_M)
		await process_frame
	var fleet = app.session.line
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var help: Button = view.get_node("Help")
	var scale: Button = view.get_node("Worlds/Scale")
	var orra: Button = view.get_node("Worlds/Orra")
	var ship: Button = view.get_node("Ship")
	var target: Control = view.get_node(surface)
	await _reach(help, [])
	if _focused(help):
		await press(KEY_ENTER)
	await press(KEY_TAB)
	var ready := _focused(scale) and scale.text == "All worlds"
	check(tag + ".menu", ready, true)
	if not ready:
		return
	await press(KEY_ENTER)
	# With Help closed Fit hides the whole layer, not just the label.
	await _reach(help, [])
	if _focused(help):
		await press(KEY_ENTER)
	var at: Vector2 = target.get_global_rect().get_center() if orbit else START
	await _point(at)
	await _reach(orra, [])
	var wide: bool = _focused(orra) and help.text == "Help" and chart.zoom < 1.0 \
		and _placed(orra.get_parent(), "orra") and root.gui_get_hovered_control() == target
	check(tag + ".wide", wide, true)
	if not wide:
		return

	var calls := []
	orra.pressed.connect(calls.append.bind("Orra"))
	ship.pressed.connect(calls.append.bind("Ship"))
	deck.get_node("Power").request.connect(func(id, _value): calls.append(id))
	var zoom: float = chart.zoom
	_click_chart(at, button, false)
	check(tag + ".single", [_focused(orra), chart.zoom, calls], [true, zoom, []])
	_click_chart(at, button, true)
	# Enter can follow the second click before the next process frame.
	var returned := _focused(ship)
	if not immediate:
		await process_frame
		await process_frame
	check(tag + ".fit", [chart.zoom, chart._pan, chart._drag, calls], [1.0, Vector2.ZERO, MOUSE_BUTTON_NONE, []])
	check(tag + ".focus", [returned, _focused(ship), orra.is_visible_in_tree()], [true, true, false])
	_key_now(KEY_ENTER)
	check(tag + ".target", [calls, deck.pages.current == null, chart.project(chart.coast.initial).is_equal_approx(chart.CENTRE)],
		[["Ship"], true, true])
	check(tag + ".flight", [fleet.active().state.stage, fleet.clock_s, deck.rate, app.session.snapshot() == before],
		[_stage if orbit else 0, 420.0 if orbit else 0.0, 0.0, true])


func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://reports")
	await _pan_world("short", KEY_ENTER)
	await _pan_world("pointer", KEY_SPACE)
	await _pan_world("escape", KEY_SPACE)
	await _pan_world("enter", KEY_ENTER)
	await _pan_world("space", KEY_SPACE)
	await _pan_world("quick", KEY_NONE)
	await _fit_world("Plot", MOUSE_BUTTON_LEFT, false)
	await _fit_world("Ruler", MOUSE_BUTTON_RIGHT, true)
	print("DONE ", count)
	quit(1 if failed else 0)
