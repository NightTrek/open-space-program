extends "res://tests/astrodynamics/atlas_delay.gd"
## Inspect the same Orra proposal over three live schedules. Only the armed
## order at T+431 s can use fuel during the twelve seconds we actually fly.
const Record = preload("res://client/storage/local_record.gd")
const SLOT := "user://advance-fleet.json"
const ORDER := {"id": "node-1", "epoch_s": 431.0, "forward_mps": 30.0, "outward_mps": 0.0, "normal_mps": 0.0}
const WARNING := "Advance the live fleet on its current orders. Armed burns can fire. This proposal clears."
const PLAIN := "Advance the live range clock to the pin."
const CORRECT := "Correct Delay or choose a new pin to advance. Now clears the pin."
var mode := ""
var ship
var fuel := 0.0
var review: Button
var live: Label


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("fleet." + mode + "." + id, actual, expected)


func _start_fleet() -> bool:
	if mode == "empty":
		await _parking()
		if failed:
			return false
		app.slot = SLOT
		await click("Nav/Save")
	else:
		check("scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
		if failed:
			return false
		await scene_changed
		await process_frame
		app = current_scene
		app.slot = SLOT
		for down in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_O
			key.ctrl_pressed = not OS.has_feature("macos")
			key.meta_pressed = OS.has_feature("macos")
			key.pressed = down
			root.push_input(key, true)
			await process_frame
		check("restore", app.page, "Range")
		if app.page != "Range":
			return false
		line = app.session.line
		deck = app.panels.Range
		await press(KEY_F3)
	ship = line.active()
	fuel = ship.state.fuel_kg
	check("parking.save", Record.read(SLOT + ".workshop") == app.session.snapshot() and ship.state.name == "Spire"
		and line.clock_s == 420.0 and ship.state.tick == 50400 and line.burns().snapshot().nodes.is_empty(), true)
	if mode != "empty":
		await _open()
		await _replace("epoch", _path("Epoch"), "431")
		await _replace("forward", _path("Forward"), "30")
		await press(KEY_ENTER)
		await _wait()
		if mode == "armed":
			await _desk("Arm")
		await _desk("Return")
	owner = line.control_owner()
	schedule = line.burns().snapshot()
	flight = app.session.snapshot()
	check("orders", schedule.nodes, [] if mode == "empty" else [ORDER])
	check("authority", [owner, line.burns().active(), schedule.history],
		["burn" if mode == "armed" else "manual", mode == "armed", []])
	return not failed


func _unchanged() -> bool:
	return line.active() == ship and line.control_owner() == owner and line.clock_s == 420.0 \
		and ship.state.tick == 50400 and ship.state.fuel_kg == fuel and deck.rate == 0.0 and not deck.busy() \
		and app.session.snapshot() == flight and line.burns().snapshot() == schedule and jumps.is_empty()


func _advice(tag: String) -> void:
	# The short warning can span multiple lines or labels beside Advance.
	var copy := advance.text
	var fits := true
	var occupied := [advance.get_global_rect(), atlas.console.get_node("Play").get_global_rect()]
	for item in atlas.console.find_children("*", "Label", true, false):
		var label := item as Label
		if not label.is_visible_in_tree() or label.text.is_empty():
			continue
		var text := label.text.to_lower()
		if label != live and not ("proposal" in text or "armed" in text or "fleet" in text or "orders" in text or "fire" in text):
			continue
		copy += " " + label.text
		var area := label.get_global_rect()
		fits = fits and root.get_visible_rect().encloses(area) and label.get_visible_line_count() == label.get_line_count()
		for rect in occupied:
			fits = fits and not rect.intersects(area)
		occupied.append(area)
		if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var font := label.get_theme_font("font")
			var size := label.get_theme_font_size("font_size")
			for row in label.text.split("\n"):
				fits = fits and font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= area.size.x
	var words := " " + " ".join(copy.to_lower().replace("\n", " ").split(" ", false))
	var orders := " live fleet" in words or " current orders" in words or " live orders" in words
	var armed := (" armed burns can fire" in words or " armed burns may fire" in words) and " no armed" not in words
	var clears := " proposal clears" in words or " clears proposal" in words or " clears the proposal" in words
	if not (orders and armed and clears):
		print("Advance guidance at ", tag, " ", copy)
	check(tag + ".available", _unchanged() and atlas.solution == offer and atlas.can_jump() and not advance.disabled
		and advance.is_visible_in_tree() and atlas.plot.burn_label == "Proposal", true)
	check(tag + ".fit", fits, true)
	check(tag + ".guidance", [orders, armed, clears], [true, true, true])
	check(tag + ".tooltip", advance.get_tooltip(advance.size / 2), WARNING)
	check(tag + ".speech", advance.accessibility_description, WARNING)


func _inspect_offer() -> void:
	_advice("arrival")
	if mode == "armed":
		await capture("advance_fleet_orra")
	await click(PANEL + "Review")
	planner = deck.get_node("Planner")
	await _wait()
	check("review.open", deck.pages.current == planner and planner.solution == offer
		and planner.reading.nodes == schedule.nodes and commands == ["review"] and _unchanged(), true)
	await press(KEY_ESCAPE)
	await _chart("return")
	check("review.retained", atlas.solution == offer and not review.disabled and _unchanged(), true)
	await _pin("short", "12", 12.0)
	await _replace("invalid", PANEL + "Time", "-1")
	await press(KEY_ENTER)
	check("invalid.blocked", [advance.disabled, atlas.delay_error, delay_field.accessibility_description,
		advance.tooltip_text, advance.accessibility_description], [true, INVALID, INVALID, CORRECT, CORRECT])
	if atlas.delay_s() == 12.0:
		_tap(PANEL + "Advance")
	await process_frame
	check("invalid.retained", _unchanged() and atlas.solution == offer and atlas.cursor_s == 12.0
		and atlas.warning == INVALID and commands == ["review"], true)
	await _pin("repair", "12", 12.0)
	_advice("repair")
	if mode == "armed":
		await capture("advance_fleet_before")


func _fly_to_pin() -> void:
	# Never send a real click to the months-away capture pin.
	var bounded: bool = atlas.cursor_s == 12.0 and atlas.delay_s() == 12.0 and not delay_field.has_focus()
	check("bounded", bounded, true)
	if not bounded:
		return
	var point := advance.get_global_rect().get_center()
	_edge(point, true)
	await process_frame
	check("held", advance.is_pressed() and atlas.solution == offer and _unchanged() and commands == ["review"], true)
	if atlas.delay_s() != 12.0:
		return
	_edge(point, false)
	check("request", [jumps, deck._goal, deck.busy(), line.clock_s], [[12.0], 432.0, true, 420.0])
	check("release", atlas.running and atlas.solution.is_empty() and review.disabled and ship.state.tick == 50400
		and line.burns().snapshot() == schedule, true)
	check("running.help", [live.text, advance.tooltip_text, advance.accessibility_description],
		["Live flight   ·   Running", PLAIN, PLAIN])
	await _wait()
	await physics_frame
	await process_frame
	check("after.clock", [line.clock_s, atlas.clock_s, ship.state.tick, ship.state.partial_tick, deck.rate, deck.busy()],
		[432.0, 432.0, 51840, 0.0, 0.0, false])
	check("after.flight", deck.pages.current == atlas and line.active() == ship and atlas.ship == ship
		and line.control_owner() == owner and System.primary(ship.state.environment) == "vela", true)
	check("after.cleared", atlas.solution.is_empty() and review.disabled and atlas.proposed.burns.size() == schedule.nodes.size()
		and atlas.plot.burn_label == ("" if mode == "empty" else "Schedule"), true)
	check("after.help", [live.text, advance.tooltip_text, advance.accessibility_description],
		["Live flight   ·   Paused", PLAIN, PLAIN])
	var queue := line.burns().view(ship)
	check("after.original", [queue.nodes, queue.armed, queue.history], [schedule.nodes, mode == "armed", []])
	if mode == "armed":
		check("after.firing", queue.progress.get("id") == ORDER.id and queue.progress.get("started_s") == 431.0
			and queue.progress.get("used_kg", 0.0) > 0.0 and ship.state.fuel_kg < fuel, true)
		await capture("advance_fleet_after")
	else:
		check("after.coast", line.burns().snapshot() == schedule and ship.state.fuel_kg == fuel, true)
	check("after.once", [commands, jumps], [["review", "advance"], [12.0]])


func _journey() -> void:
	mode = OS.get_cmdline_user_args()[0].trim_prefix("advance_")
	if not await _start_fleet():
		return
	await _find_orra()
	if not offer:
		return
	advance = atlas.console.get_node("Advance")
	delay_field = atlas.console.get_node("Time")
	review = atlas.console.get_node("Review")
	live = atlas.console.get_node("Live")
	atlas.advance.connect(func(seconds): jumps.append(seconds))
	check("future", offer.nodes.front().epoch_s > 432.0 and atlas.cursor_s == offer.arrival_s - 420.0
		and atlas.orbit_snapshot().get("primary") == "orra" and review.text == "Review 3 burns", true)
	# The two lines above the time controls must fit their rows after
	# the theme has resolved its minimum label heights.
	var hint: Label = atlas.console._delay_hint
	check("rows", Rect2(31, 638, 491, 20).encloses(hint.get_rect())
		and Rect2(547, 638, 346, 20).encloses(live.get_rect())
		and hint.get_visible_line_count() == 1 and live.get_visible_line_count() == 1
		and hint.mouse_filter == Control.MOUSE_FILTER_IGNORE and live.mouse_filter == Control.MOUSE_FILTER_IGNORE, true)
	await _inspect_offer()
	await _fly_to_pin()
