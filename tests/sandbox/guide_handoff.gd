extends "res://tests/program.gd"
## Once Guide takes the controls, a repeated down from the same hold
## cannot take them back. A release and a new press can share one frame.
const Record = preload("res://client/storage/local_record.gd")
const GUIDE := "Range/Power/Guide"
const TARGET := "Range/Power/Target"
const HUD_GUIDE := "FlightView/Exterior/Guide"
var deck
var pad: Dictionary


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("guide_handoff." + id, actual, expected)


func _edge(code: Key, down: bool, echo := false, shortcut := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.echo = echo
	event.ctrl_pressed = shortcut and not OS.has_feature("macos")
	event.meta_pressed = shortcut and OS.has_feature("macos")
	if down and not shortcut:
		if code >= KEY_A and code <= KEY_Z:
			event.unicode = code + 32
		elif code >= KEY_0 and code <= KEY_9:
			event.unicode = code
	root.push_input(event, true)


func _tap(code: Key, shortcut := false) -> void:
	_edge(code, true, false, shortcut)
	_edge(code, false, false, shortcut)


# No frame between Guide and Pause. The first physics tick could stage.
func _click(path: String) -> void:
	var item: Control = app.get_node_or_null(path)
	if not item or not item.is_visible_in_tree() or (item is Button and item.disabled):
		check("unavailable." + path, false, true)
		return
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = item.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)


func _restore(tag: String, compact := false) -> void:
	var previous = app.session
	_tap(KEY_O, true)
	if app.get_node("FlightView").visible != compact:
		_tap(KEY_F3)
	await process_frame
	await process_frame
	check(tag + ".pad", [app.session != previous, app.session.snapshot() == pad, deck.rate,
		app.get_node(GUIDE).is_visible_in_tree(), app.get_node(HUD_GUIDE).is_visible_in_tree()],
		[true, true, 0.0, not compact, compact])


func _clock(tag: String, rate := 0.0) -> void:
	var line = app.session.line
	var ship: Dictionary = line.active().state
	check(tag + ".clock", [ship.tick, line.clock_s, ship.stage, line.pieces().size(), deck.rate,
		deck.busy(), line.burns().snapshot() == pad.line.flights[0].burns], [0, 0.0, 0, 1, rate, false, true])


func _manual(tag: String, pitch := 0.0, roll := 0.0, yaw := 0.0) -> void:
	var line = app.session.line
	var c: Dictionary = line.active().state.controls
	check(tag, [line.control_owner(), line.computer().active(), c.pitch, c.roll, c.yaw],
		["manual", false, pitch, roll, yaw])


func _guided(tag: String, accepted: Dictionary, rate := 0.0) -> void:
	var line = app.session.line
	var pilot = line.computer()
	check(tag, [line.control_owner(), pilot.active(), pilot.state.get("target_m"), app.session.snapshot() == accepted],
		["ascent", true, 150000.0, true])
	_clock(tag, rate)


func _guide(tag: String, compact := false, pause_now := true) -> Dictionary:
	_click(HUD_GUIDE if compact else GUIDE)
	var line = app.session.line
	check(tag + ".accepted", [line.control_owner(), line.computer().active(), deck.rate], ["ascent", true, 1.0])
	# The pilot inherits the live sticks until its first update.
	var accepted: Dictionary = app.session.snapshot().duplicate(true)
	if pause_now:
		_click("FlightView/Top/Pause" if compact else "Range/Time/Speed0")
	_guided(tag + ".start", accepted, 0.0 if pause_now else 1.0)
	return accepted


func _panel() -> void:
	await _restore("panel")
	_edge(KEY_W, true)
	_manual("panel.down", 1.0)
	var accepted := _guide("panel")
	await process_frame
	_edge(KEY_W, true)
	_guided("panel.repeat", accepted)
	_edge(KEY_W, false)
	_guided("panel.release", accepted)

	await _restore("running")
	_edge(KEY_Q, true)
	_manual("running.down", 0.0, 0.0, -1.0)
	var frame := Engine.get_process_frames()
	accepted = _guide("running", false, false)
	_edge(KEY_Q, true, true)
	_guided("running.echo", accepted, 1.0)
	_edge(KEY_Q, true)
	_guided("running.repeat", accepted, 1.0)
	_edge(KEY_Q, false)
	_guided("running.release", accepted, 1.0)
	_click("Range/Time/Speed0")
	check("running.frame", [Engine.get_process_frames(), deck.rate], [frame, 0.0])


func _compact() -> void:
	await _restore("compact", true)
	_edge(KEY_D, true)
	_manual("compact.down", 0.0, 1.0)
	var accepted := _guide("compact", true)
	_edge(KEY_D, true)
	_guided("compact.repeat", accepted)
	_edge(KEY_D, false)
	_guided("compact.release", accepted)

	await _restore("tap", true)
	_edge(KEY_A, true)
	_manual("tap.down", 0.0, -1.0)
	accepted = _guide("tap", true)
	var frame := Engine.get_process_frames()
	_edge(KEY_A, false)
	_guided("tap.release", accepted)
	_edge(KEY_A, true)
	_manual("tap.fresh", 0.0, -1.0)
	_edge(KEY_A, false)
	_manual("tap.neutral")
	check("tap.frame", Engine.get_process_frames(), frame)
	_clock("tap")


func _other_keys() -> void:
	await _restore("opposite", true)
	_edge(KEY_W, true)
	_edge(KEY_E, true)
	_manual("opposite.down", 1.0, 0.0, 1.0)
	_guide("opposite", true)
	_edge(KEY_S, true)
	_manual("opposite.fresh", -1.0)
	var before: Dictionary = app.session.snapshot().duplicate(true)
	# Both old holds must stay harmless even after authority changes.
	for code in [KEY_W, KEY_E]:
		var tag := "opposite." + ("pitch" if code == KEY_W else "yaw")
		_edge(code, true)
		check(tag + ".repeat", app.session.snapshot() == before, true)
		_edge(code, false)
		check(tag + ".release", app.session.snapshot() == before, true)
	_edge(KEY_S, false)
	_manual("opposite.neutral")
	_clock("opposite")

	await _restore("axis")
	_edge(KEY_E, true)
	_manual("axis.down", 0.0, 0.0, 1.0)
	_guide("axis")
	_edge(KEY_D, true)
	_manual("axis.fresh", 0.0, 1.0)
	_edge(KEY_E, false)
	_manual("axis.release", 0.0, 1.0)
	_edge(KEY_D, false)
	_manual("axis.neutral")
	_clock("axis")

	await _restore("hidden")
	_edge(KEY_D, true)
	_edge(KEY_Q, true)
	_manual("hidden.down", 0.0, 1.0, -1.0)
	var accepted := _guide("hidden")
	_tap(KEY_F1)
	check("hidden.centre", [app.page, deck.is_visible_in_tree()], ["Centre", false])
	_edge(KEY_Q, false)
	_tap(KEY_F1)
	check("hidden.back", [app.page, deck.is_visible_in_tree()], ["Range", true])
	_guided("hidden.return", accepted)
	_edge(KEY_Q, true)
	_manual("hidden.fresh", 0.0, 0.0, -1.0)
	before = app.session.snapshot().duplicate(true)
	_edge(KEY_D, true)
	check("hidden.repeat", app.session.snapshot() == before, true)
	_edge(KEY_D, false)
	_edge(KEY_Q, false)
	_manual("hidden.neutral")
	_clock("hidden")


# The flight desk can change before the key comes up. These pages
# handle steering themselves, including downs with a new modifier.
func _page(tag: String, key: Key, title: String) -> void:
	await _restore(tag)
	_edge(KEY_W, true)
	_manual(tag + ".down", 1.0)
	var accepted := _guide(tag)
	_tap(key)
	await process_frame
	await process_frame
	var page = deck.pages.current
	check(tag + ".page", page != null and page.name == title and page.is_visible_in_tree()
		and not root.gui_get_focus_owner() is LineEdit, true)
	_guided(tag + ".visit", accepted)
	_edge(KEY_W, true)
	_guided(tag + ".repeat", accepted)
	var modifier := KEY_META if OS.has_feature("macos") else KEY_CTRL
	_edge(modifier, true, false, true)
	_guided(tag + ".modifier", accepted)
	_edge(KEY_W, true, false, true)
	_guided(tag + ".modified", accepted)
	_edge(KEY_W, false, false, true)
	_edge(modifier, false)
	_guided(tag + ".release", accepted)
	_edge(KEY_W, true)
	_manual(tag + ".fresh", 1.0)
	_edge(KEY_W, false)
	_manual(tag + ".neutral")
	_clock(tag)
	_tap(KEY_ESCAPE)
	check(tag + ".back", deck.pages.current == null, true)


func _target(text: String) -> void:
	_click(TARGET)
	_tap(KEY_A, true)
	for ch in text:
		_tap(ch.to_upper().unicode_at(0))
	_tap(KEY_ESCAPE)
	check("target." + text, [app.get_node(TARGET).text, app.get_node(TARGET).has_focus()], [text, false])


func _rejected() -> void:
	await _restore("reject")
	for text: String in ["x", "0"]:
		var tag := "reject." + text
		_target(text)
		_edge(KEY_W, true)
		_manual(tag + ".down", 1.0)
		_edge(KEY_S, true)
		_manual(tag + ".opposed")
		var held: Dictionary = app.session.snapshot().duplicate(true)
		_click(GUIDE)
		var hint := "desired orbital altitude" if text == "x" else "positive orbital altitude"
		check(tag + ".rejected", app.nav._message.visible and hint in app.nav._message.text
			and app.session.snapshot() == held, true)
		_edge(KEY_W, false)
		_manual(tag + ".remaining", -1.0)
		_edge(KEY_S, false)
		_manual(tag + ".neutral")
		_clock(tag)
	_target("150")


func _save_and_type(file: String) -> void:
	await _restore("edit")
	_edge(KEY_S, true)
	_edge(KEY_A, true)
	_manual("edit.down", -1.0, -1.0)
	var accepted := _guide("edit")
	_tap(KEY_S, true)
	check("edit.saved", Record.read(file) == accepted and Record.read(file + ".bak") == pad, true)
	_guided("edit.shortcut", accepted)
	var field: LineEdit = deck.get_node("Time/Interval")
	var before := field.text
	_click("Range/Time/Interval")
	_tap(KEY_END)
	_edge(KEY_A, true)
	_edge(KEY_A, true)
	_edge(KEY_A, false)
	check("edit.typing", [field.has_focus(), field.text], [true, before + "aa"])
	_tap(KEY_ESCAPE)
	_guided("edit.field", accepted)
	_edge(KEY_A, true)
	_manual("edit.fresh", 0.0, -1.0)
	_edge(KEY_A, false)
	_manual("edit.neutral")
	_clock("edit.end")


func run() -> void:
	check("start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://guide-handoff-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file: String = app.slot + ".workshop"
	check("fresh", FileAccess.file_exists(file) or FileAccess.file_exists(file + ".bak"), false)
	if failed:
		quit(1)
		return
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	pad = app.session.snapshot().duplicate(true)
	check("spire", [app.session.line.active().state.name, pad.line.flights.size()], ["Spire", 1])
	_clock("spire")
	_tap(KEY_S, true)
	check("checkpoint", Record.read(file) == pad, true)
	await _panel()
	await _compact()
	await _other_keys()
	await _page("departure", KEY_H, "Departure")
	await _page("descent", KEY_L, "Descent")
	await _rejected()
	await _save_and_type(file)
	check("backup.cleanup", DirAccess.remove_absolute(ProjectSettings.globalize_path(file + ".bak")), OK)
	check("cleanup", DirAccess.remove_absolute(ProjectSettings.globalize_path(file)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
