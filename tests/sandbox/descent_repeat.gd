extends "res://tests/descent/descent_arm.gd"
## Repeat the same saved Skein approach through the standalone input path.
## Repeats from a hold that crossed Arm must not reclaim manual control.
var draft_queue := {}
var release_tick := {}


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("descent_repeat." + id, actual, expected)


func _protected(tag: String, armed: Dictionary) -> void:
	var queue := line.burns().snapshot()
	var s: Dictionary = line.active().state
	check(tag, [line.control_owner(), queue.status, queue.run.get("phase"),
		queue.run.get("stamp") == Record.stamp(s), s.controls.pitch, panel.steering_keys(line.active()),
		panel.get_node("Arm").text, line.current().events.back().kind, app.session.snapshot() == armed,
		s.tick, s.stage, s.fuel_kg == fuel_kg, line.clock_s, deck.rate, deck.busy()],
		["burn", "Armed", "waiting", true, 1.0, [], "Cancel burns", "Maneuvers armed", true,
		1170, 1, true, 9.75, 0.0, false])


func _manual_pitch(tag: String, pitch: float, keys: Array) -> void:
	check(tag, [line.control_owner(), line.active().state.controls.pitch, panel.steering_keys(line.active()),
		line.burns().snapshot() == draft_queue, line.current().events.back().kind, line.clock_s,
		line.active().state.tick, deck.rate], ["manual", pitch, keys, true, "Manual control", 9.75, 1170, 0.0])


func _following_tick(tag: String) -> void:
	# Let the real burn controller replace its initial stamp, before ignition.
	await text_in(ROOT + "Interval", "0.008333333333333333")
	await click(ROOT + "Advance")
	await _wait()
	var s: Dictionary = line.active().state
	var queue := line.burns().snapshot()
	check(tag + ".tick", [line.clock_s, s.tick, s.partial_tick, s.stage, line.pieces().size(),
		s.fuel_kg == fuel_kg, deck.rate, deck.busy()], [1171.0 / 120.0, 1171, 0.0, 1, 1, true, 0.0, false])
	check(tag + ".controller", [line.control_owner(), line.burns().active(), queue.nodes == nodes,
		queue.history.is_empty(), queue.run.get("tick"), queue.run.get("id"), queue.run.get("started_s"),
		queue.run.get("stamp") == Record.stamp(s)], ["burn", true, true, true, 1171, nodes[0].id, -1.0, true])
	if tag == "release":
		release_tick = app.session.snapshot()
	else:
		check(tag + ".same_flight", app.session.snapshot() == release_tick, true)


func _reverse() -> void:
	var previous: int = line.current().events.size()
	key(KEY_S, true)
	_manual_pitch("reverse.takeover", -1.0, [KEY_S])
	var turned: Dictionary = app.session.snapshot()
	check("reverse.event", line.current().events.size() - previous, 1)
	key(KEY_W, true)
	check("reverse.duplicate", app.session.snapshot() == turned and panel.steering_keys(line.active()) == [KEY_S], true)
	key(KEY_W, false)
	check("reverse.late", app.session.snapshot() == turned and panel.steering_keys(line.active()) == [KEY_S], true)
	key(KEY_S, false)
	_manual_pitch("reverse.neutral", 0.0, [])


func _cancel_press(tag: String, armed: Dictionary) -> void:
	var button: Button = panel.get_node("Arm")
	var event := InputEventMouseButton.new()
	event.position = button.get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	check(tag + ".down", button.is_pressed() and button.text == "Cancel burns", true)
	var fresh := tag == "cancel_fresh"
	if fresh:
		key(KEY_W, false)
		_protected(tag + ".released", armed)
	key(KEY_W, true)
	await process_frame
	if fresh:
		_manual_pitch(tag + ".takeover", 1.0, [KEY_W])
	else:
		_protected(tag + ".duplicate", armed)
	check(tag + ".pressed", button.is_pressed(), not fresh)
	var before_up: Dictionary = app.session.snapshot()
	event.button_mask = 0
	event.pressed = false
	root.push_input(event, true)
	await process_frame
	# Only a live Cancel press should act. An interrupted press must not rearm.
	check(tag + ".acted", app.session.snapshot() != before_up, not fresh)
	_manual_pitch(tag + ".up", 1.0 if fresh else 0.0, [KEY_W] if fresh else [])
	key(KEY_W, false)
	_manual_pitch(tag + ".neutral", 0.0, [])


# Compare the same second down with and without an intervening release
# on the bare Deck. The first hold started in Descent before Arm.
func _after_escape(tag: String, armed: Dictionary) -> void:
	var reopen := tag.begins_with("page_")
	var fresh := tag.ends_with("_fresh")
	var ship = line.active()
	var previous: int = line.current().events.size()
	await press(KEY_ESCAPE)
	check(tag + ".deck", [app.page, deck.pages.current == null, panel.is_visible_in_tree(),
		deck.sky.is_visible_in_tree(), deck.get_node("Report").is_visible_in_tree(),
		root.gui_get_focus_owner() is LineEdit, app.session.snapshot() == armed],
		["Range", true, false, true, false, false, true])
	var frame := Engine.get_process_frames()
	if fresh:
		key(KEY_W, false)
		check(tag + ".released", app.session.snapshot() == armed and deck._held.is_empty(), true)
	if reopen:
		if not await open_page(tag + ".back"):
			return
		_protected(tag + ".returned", armed)
		frame = Engine.get_process_frames()
	for down in [true, false]:
		key(KEY_W, down)
		var edge := tag + (".down" if down else ".up")
		if fresh:
			_manual_pitch(edge, 1.0 if down else 0.0, [KEY_W] if down and reopen else [])
			check(edge + ".owner", [deck._held.get(KEY_W) == ship, deck.held_axes(app.session),
				line.current().events.size() - previous], [down and not reopen, ["pitch"] if down else [], 1])
		else:
			check(edge, [line.control_owner(), line.burns().active(), app.session.snapshot() == armed,
				deck._held.keys(), panel.steering_keys(ship)], ["burn", true, true, [], []])
	check(tag + ".settled", [Engine.get_process_frames() == frame, line.active() == ship, deck._held.keys(),
		ship.state.tick, ship.state.stage, ship.state.fuel_kg == fuel_kg, line.clock_s, deck.rate, deck.busy()],
		[true, true, [], 1170, 1, true, 9.75, 0.0, false])


func _trial(tag: String) -> void:
	if not await _load_saved(tag, draft) or not await open_page(tag):
		return
	if tag == "refused":
		# Withdraw the draft during a real click with W and S down.
		_rejected()
		key(KEY_W, true)
		check("refused.fresh", [line.control_owner(), line.active().state.controls.pitch,
			panel.steering_keys(line.active()), line.burns().active()], ["manual", 1.0, [KEY_W], false])
		key(KEY_W, false)
		check("refused.released", [line.active().state.controls.pitch, panel.steering_keys(line.active())], [0.0, []])
		return
	var armed := await _arm(tag, true)
	await process_frame
	await process_frame
	_protected(tag + ".waiting", armed)
	if tag.begins_with("deck_") or tag.begins_with("page_"):
		await _after_escape(tag, armed)
		return
	if tag in ["cancel_repeat", "cancel_fresh"]:
		await _cancel_press(tag, armed)
		return
	var frame := Engine.get_process_frames()
	if tag == "reverse":
		_reverse()
	else:
		if tag in ["echo", "repeat"]:
			var event := InputEventKey.new()
			event.keycode = KEY_W
			event.pressed = true
			event.echo = tag == "echo"
			root.push_input(event, true)
			_protected(tag + ".duplicate", armed)
		key(KEY_W, false)
		_protected(tag + ".released", armed)
		if tag == "fresh":
			key(KEY_W, true)
			_manual_pitch(tag + ".takeover", 1.0, [KEY_W])
			key(KEY_W, false)
			_manual_pitch(tag + ".neutral", 0.0, [])
	check(tag + ".same_frame", Engine.get_process_frames() == frame, true)
	if tag in ["release", "echo", "repeat"]:
		await _following_tick(tag)


func run() -> void:
	check("boot", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	app = current_scene
	app.slot = "user://descent-repeat-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	await process_frame
	var path: String = app.slot + ".workshop"
	check("slot", FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"), false)
	if not failed and await _approach():
		draft_queue = line.burns().snapshot()
		for tag in ["release", "echo", "repeat", "fresh", "reverse", "cancel_repeat", "cancel_fresh", "refused"]:
			await _trial(tag)
		for tag in ["deck_repeat", "deck_fresh", "page_repeat", "page_fresh"]:
			await _trial(tag)
		check("draft.intact", Local.read(path) == draft, true)
		check("cleanup", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
