extends "res://tests/sandbox/departure_repeat.gd"
## On X11 a fresh press buffered with the preceding release can arrive as
## an echo. Compare it with the same flight driven by an ordinary press.


func _arm(tag: String) -> Dictionary:
	if not await _start(tag):
		return {}
	_key(KEY_W, true)
	_manual(tag + ".down", 1.0, [KEY_W])
	await click(PATH + "Guide")
	var armed: Dictionary = app.session.snapshot()
	_guided(tag + ".guide", armed)
	return armed


func _tap(tag: String, echo: bool, hold := true) -> Dictionary:
	var armed := await _arm(tag)
	if not armed:
		return {}
	var frame := Engine.get_process_frames()
	var prior: int = line.current().events.size()
	_key(KEY_W, true, true)
	_key(KEY_W, true)
	_guided(tag + ".held", armed)
	_key(KEY_W, false)
	_guided(tag + ".up", armed)
	_key(KEY_S, true, true)
	_guided(tag + ".other_key", armed)
	_key(KEY_W, true, echo)
	_manual(tag + ".fresh", 1.0, [KEY_W])
	var fresh: Dictionary = app.session.snapshot()
	_key(KEY_W, true, true)
	check(tag + ".once", [line.current().events.size() - prior, line.current().events.back().kind,
		app.session.snapshot() == fresh], [1, "Manual control", true])
	check(tag + ".batch", Engine.get_process_frames() == frame, true)
	if hold:
		await process_frame
		_manual(tag + ".sustained", 1.0, [KEY_W])
	_key(KEY_W, false)
	_manual(tag + ".neutral", 0.0, [])
	return {"armed": armed, "fresh": fresh, "neutral": app.session.snapshot()}


func _ignore(tag: String) -> void:
	var armed := await _arm(tag)
	if not armed:
		return
	_key(KEY_W, false)
	match tag:
		"later":
			await process_frame
			await process_frame
		"shortcut":
			var event := InputEventKey.new()
			event.keycode = KEY_W
			event.pressed = true
			event.echo = true
			event.ctrl_pressed = true
			root.push_input(event, true)
		"editing":
			var field: LineEdit = page.get_node("Interval")
			field.grab_focus()
			field.select_all()
			_key(KEY_W, true, true)
			check(tag + ".typed", [field.has_focus(), field.text], [true, "w"])
			field.release_focus()
		"focus":
			root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_key(KEY_W, true, true)
	_guided(tag + ".ignored", armed)
	_key(KEY_W, false)
	_key(KEY_W, true)
	_manual(tag + ".ordinary", 1.0, [KEY_W])
	_key(KEY_W, false)
	_manual(tag + ".neutral", 0.0, [])


func run() -> void:
	var ordinary := await _tap("plain_tap", false)
	var echoed := await _tap("echoed_tap", true)
	var short_tap := await _tap("short_tap", true, false)
	_compare("recovered_tap", ordinary, echoed)
	_compare("quick_tap", ordinary, short_tap)
	for tag in ["later", "shortcut", "editing", "focus"]:
		await _ignore(tag)
	print("DONE ", count)
	quit(1 if failed else 0)
