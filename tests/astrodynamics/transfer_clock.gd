extends "res://tests/cruise_day.gd"
## The displayed epochs belong to the ship. Delay counts from the last
## solved tick, even when both readings refer to the same capture.
const CLOCK := "TransferClock/"
const NAMES := ["Depart", "Correct", "Capture"]
const TIP := "T+ is time since rollout. Days round to the nearest minute. Seconds show hundredths."
const DAYS := ["≈ 22d 12h 14m", "≈ 75d 11h 53m", "≈ 126d 08h 03m"]
const SECONDS := ["1944841.28 s", "6522761.03 s", "10915369.57 s"]


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("transfer." + id, actual, expected)


func _times() -> Array:
	var result := []
	for id in NAMES:
		var value := atlas.console.get_node_or_null(CLOCK + id) as Label
		if value and value.is_visible_in_tree():
			result.append(value.text)
	return result


func _fits() -> bool:
	var bounds := Rect2(942, 354, 308, 90)
	var used: Array[Rect2] = []
	for item in atlas.console.get_node("TransferClock").get_children():
		if not item.is_visible_in_tree():
			continue
		var rect: Rect2 = item.get_global_rect()
		var font: Font = item.get_theme_font("font")
		var px: int = item.get_theme_font_size("font_size")
		var width := font.get_string_size(item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if width > rect.size.x or not bounds.encloses(rect):
			return false
		for other in used:
			if rect.intersects(other):
				return false
		used.append(rect)
	return true


# AccessKit exposes a label's visible text. The focusable Units button
# also needs the exact epochs while the labels are rounded to minutes.
func _speech(nodes: Array) -> String:
	var result := TIP
	var names := ["Depart", "Capture"] if nodes.size() == 2 else NAMES
	for i in nodes.size():
		result += " %s, T plus %.2f seconds." % [names[i], nodes[i].epoch_s]
	return result + " Enter changes units. Space controls the flight clock."


func _long_pair() -> void:
	# A short first leg can precede a multi-day arrival. Exercise this
	# presentation independently of which routes the solver returns.
	var clock := preload("res://client/atlas/transfer_clock.gd").new()
	root.add_child(clock)
	var units: Button = clock.get_node("Units")
	var nodes := [{"epoch_s": 135.25}, {"epoch_s": 86401.02}]
	clock.present({"nodes": nodes, "finite": false, "destination": "skein"})
	check("clock.pair.days", [units.is_visible_in_tree(), units.accessibility_description], [true, _speech(nodes)])
	units.pressed.emit()
	check("clock.pair.seconds", [units.text, units.accessibility_description], ["Show days", _speech(nodes)])
	clock.present({})
	check("clock.pair.clear", units.accessibility_description, "")
	clock.free()


func _short(tag: String) -> void:
	await click(PANEL + "Find")
	check(tag + ".two", atlas.solution.get("nodes", []).size(), 2)
	if not atlas.solution:
		return
	var expected: Array = atlas.solution.nodes.map(func(n): return "%.2f s" % n.epoch_s)
	check(tag + ".short", _times(), expected)
	var units := atlas.console.get_node_or_null(CLOCK + "Units") as Button
	check(tag + ".quiet", units != null and not units.is_visible_in_tree(), true)
	check(tag + ".quiet_speech", units.accessibility_description, "")


func _read(orbit_span: String) -> void:
	var clock = atlas.console.get_node_or_null("TransferClock")
	check("clock.days", _times(), DAYS)
	if not clock:
		return
	var units: Button = clock.get_node("Units")
	check("clock.size", _fits(), true)
	check("clock.tip", units.tooltip_text, TIP)
	check("clock.days_speech", units.accessibility_description, _speech(atlas.solution.nodes))
	check("clock.toggle", units.flat and units.text == "Show seconds" and units.is_visible_in_tree(), true)
	for i in NAMES.size():
		var value: Label = clock.get_node(NAMES[i])
		check("clock.speech." + NAMES[i], value.accessibility_name,
			"%s, T plus %.2f seconds since rollout" % [NAMES[i], atlas.solution.nodes[i].epoch_s])
		check("clock.key." + NAMES[i], clock.get_node(NAMES[i] + "Key").text, NAMES[i] + "   T+")
	var before: Dictionary = atlas.solution.duplicate(true)
	var delay: float = atlas.cursor_s
	var fields := ["Time", "Span", "Altitude", "Earliest"]
	var original := fields.map(func(id): return atlas.console.get_node(id).text)
	check("clock.delay", "%.2f" % delay, "10914949.57")
	check("clock.epoch", delay == before.nodes.back().epoch_s - line.active().state.elapsed_s, true)
	await inspect("transfer_days")
	await click(PANEL + CLOCK + "Units")
	check("clock.seconds", _times(), SECONDS)
	check("clock.seconds_speech", units.accessibility_description, _speech(before.nodes))
	check("clock.return", units.text, "Show days")
	check("clock.seconds_fit", _fits(), true)
	await inspect("transfer_seconds")
	atlas.console.get_node("Compare").grab_focus()
	await press(KEY_TAB)
	check("clock.tab", units.has_focus(true), true)
	await press(KEY_ENTER)
	check("clock.enter", _times(), DAYS)
	check("clock.fields", fields.map(func(id): return atlas.console.get_node(id).text), original)
	check("clock.passive", atlas.pinned and atlas.cursor_s == delay and atlas.solution == before, true)
	check("clock.short", clock.readable(86399.99), "86399.99 s")
	check("clock.day", clock.readable(86400.0), "≈ 1d 00h 00m")
	check("clock.before", clock.readable(172769.99), "≈ 1d 23h 59m")
	check("clock.carry", clock.readable(172770.0), "≈ 2d 00h 00m")
	await click(PANEL + "Orbit")
	check("clock.orbit", _times(), [])
	await click(PANEL + "Target")
	check("clock.target", _times(), [])
	await click(PANEL + "Transfer")
	check("clock.restore", _times(), DAYS)
	await click(PANEL + CLOCK + "Units")
	await text_in(PANEL + "Earliest", "1")
	await press(KEY_ENTER)
	check("clock.clear", not atlas.solution and _times().is_empty() and not units.is_visible_in_tree(), true)
	check("clock.stale", clock.get_node("Correct").accessibility_name, "")
	check("clock.clear_speech", units.accessibility_description, "")
	await press(KEY_ESCAPE)
	await click("Range/Chart/System")
	await click(PANEL + "Transfer")
	check("clock.reopen", _times(), [])
	check("clock.reopen_speech", units.accessibility_description, "")
	# Restore the local forecast before asking for the next moon pass.
	# The outgoing transfer spans thousands of parking orbits.
	await text_in(PANEL + "Span", orbit_span)
	await press(KEY_ENTER)
	check("clock.local_span", atlas.span_s, orbit_span.to_float())
	atlas.choose_target("skein")
	await _short("clock.again")
	check("clock.two_fit", _fits(), true)


func _compare() -> void:
	await click(PANEL + "Transfer")
	var orbit_span: String = atlas.console.get_node("Span").text
	await _short("clock.moon")
	if not await _target_orra():
		return
	await click(PANEL + "Compare")
	var routes = atlas.get_node("Routes")
	while routes.working():
		await process_frame
	await click("Range/Atlas/Routes/Grid/Cell31")
	if routes.get_node("Direction").text != "Prograde":
		await click("Range/Atlas/Routes/Alternate")
	await click("Range/Atlas/Routes/Preview")
	check("clock.three", atlas.solution.get("nodes", []).size(), 3)
	if atlas.solution:
		await _read(orbit_span)


func _pointer(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = at
	event.pressed = down
	root.push_input(event, true)
	await process_frame


func _leave(tag: String, code: Key, units: Button, calls: Array) -> void:
	var readings := _times()
	var previous = atlas.ship
	var speech := _speech(atlas.solution.nodes)
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var at := units.get_global_rect().get_center()
	calls.clear()
	await _pointer(at, true)
	check(tag + ".held", units.is_pressed() and calls.is_empty(), true)
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = code == KEY_O
		event.pressed = down
		root.push_input(event, true)
	check(tag + ".exit", [app.page, deck.pages.current == null, deck.rate, deck.busy(), calls.size()],
		["Centre" if code == KEY_F1 else "Range", true, 0.0, false, 0])
	await _pointer(at, false)
	if code == KEY_F1:
		await press(KEY_F1)
	check(tag + ".released", calls.is_empty() and not units.is_pressed() and deck.chart.is_visible_in_tree()
		and app.session.snapshot() == before and deck.rate == 0.0 and not deck.busy(), true)
	await click("Range/Chart/System")
	if code == KEY_O:
		check(tag + ".restored", atlas.ship != previous and atlas.ship == app.session.line.active()
			and not atlas.solution and not units.is_visible_in_tree() and _times().is_empty(), true)
	else:
		check(tag + ".reopen", _times(), readings)
	check(tag + ".speech", units.accessibility_description, "" if code == KEY_O else speech)


func _held_units() -> void:
	atlas.choose_target("orra")
	await click(PANEL + "Find")
	var units: Button = atlas.console.get_node(CLOCK + "Units")
	check("clock.offer", atlas.solution.get("ok", false) and units.is_visible_in_tree(), true)
	check("clock.offer_speech", units.accessibility_description, _speech(atlas.solution.nodes))
	var calls := []
	units.pressed.connect(func(): calls.append(true))
	var at := units.get_global_rect().get_center()
	await _pointer(at, true)
	check("clock.replace.held", units.is_pressed() and calls.is_empty(), true)
	# Deliver a different real solution before the pointer comes up.
	atlas.find_window(130000.0, 1.0)
	check("clock.replace.offer", atlas.solution.get("target_altitude_m"), 130000.0)
	check("clock.replace.speech", units.accessibility_description, _speech(atlas.solution.nodes))
	var readings := _times()
	await _pointer(at, false)
	check("clock.replace.release", calls.is_empty() and _times() == readings and units.text == "Show seconds", true)
	await click(PANEL + CLOCK + "Units")
	check("clock.replace.click", [calls.size(), units.text], [1, "Show days"])
	await _leave("clock.escape", KEY_ESCAPE, units, calls)
	await _leave("clock.map", KEY_M, units, calls)
	await _leave("clock.centre", KEY_F1, units, calls)
	await _leave("clock.load", KEY_O, units, calls)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://transfer-clock.json"
	root.add_child(app)
	await process_frame
	await _lift()
	if await _chart("clock"):
		var before: Dictionary = line.snapshot()
		await _compare()
		check("clock.flight", before == line.snapshot() and not deck.busy() and deck.rate == 0.0, true)
		await _held_units()
	_long_pair()
	print("DONE ", count)
	quit(1 if failed else 0)
