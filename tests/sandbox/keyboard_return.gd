extends SceneTree
## Exercise the project entry scene. Every change of focus comes from the
## player controls, including the first Tab and the return from a modal.
const BAY := "Workshop/"
const PANEL := BAY + "Overlay/"
const PAD := PANEL + "Pad/"
const SHELF := BAY + "Assemblies/"
const INTERVAL := "Range/Time/Interval"
var app
var count := 0
var failed := false
var step := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(id: String, actual: Variant, expected: Variant, trace := {}) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	var result := {"id": "KEYBOARD." + id, "ok": ok, "actual": actual, "expected": expected}
	result.merge(trace)
	print("CASE ", JSON.stringify(result))


func _vessel() -> Dictionary:
	var line = app.session.line
	var reading := {"flights": line.flights.size(), "clock_s": line.clock_s}
	if line.active():
		var state: Dictionary = line.active().state
		reading.merge({"id": line.current().id, "piece": line.focus, "name": state.name, "phase": state.phase,
			"stage": state.stage, "fuel_kg": state.fuel_kg, "throttle": state.controls.throttle,
			"yaw": state.controls.yaw, "rate": app.panels.Range.rate})
	return reading


func _observe() -> Dictionary:
	var node := root.gui_get_focus_owner()
	return {"page": app.page, "bay": app.session.library.bench.bay, "vessel": _vessel(),
		"site": app.session.launch_site().key.body_id,
		"focus": str(app.get_path_to(node)) if node else "none",
		"text": node.text if node is LineEdit else null}


func _event(code: Key, reverse := false, character := "") -> Dictionary:
	var trace := {"before": _observe(), "key": ("Shift+" if reverse else "") + OS.get_keycode_string(code)}
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.shift_pressed = reverse
		event.pressed = down
		if down and character:
			event.unicode = character.unicode_at(0)
		root.push_input(event, true)
		await process_frame
		if down:
			# A flight axis could return to zero at key-up.
			trace.pressed = _vessel()
	trace.after = _observe()
	step += 1
	return trace


func _key(code: Key, target: String, reverse := false, text := "") -> void:
	var trace := await _event(code, reverse, text.right(1))
	var prior: Dictionary = trace.before.vessel
	var actual := {"focus": trace.after.focus, "unchanged": trace.pressed == prior and trace.after.vessel == prior}
	var expected := {"focus": target, "unchanged": true}
	if text:
		actual.text = trace.after.text
		expected.text = text
	_check("step_%03d.%s" % [step, trace.key], actual, expected, trace)


func _tabs(prefix: String, names: Array, reverse := false) -> void:
	for control in names:
		await _key(KEY_TAB, prefix + control, reverse)


func _capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	_check("render." + tag, frame.save_png("res://reports/keyboard_" + tag + ".png"), OK)


func _edit(tag: String, index: int, digit: String) -> void:
	var before: Dictionary = app.session.snapshot()
	await _key(KEY_ENTER, PANEL + "Site%d" % index)
	for next in range(index + 1, 3):
		await _key(KEY_TAB, PANEL + "Site%d" % next)
	await _key(KEY_TAB, PANEL + "EditPad")
	await _key(KEY_ENTER, PAD + "Latitude")
	_check(tag + ".fresh", _observe().text, "0")
	await _key(digit.unicode_at(0), PAD + "Latitude", false, digit)
	await _key(KEY_TAB, PAD + "Longitude")
	await _key(KEY_TAB, PAD + "Latitude", true)
	_check(tag + ".retained", _observe().text, digit)
	if index == 0:
		await _capture(tag)
	await _key(KEY_ENTER, PAD + "Longitude")
	await _key(KEY_ESCAPE, PANEL + "EditPad")
	_check(tag + ".parent", app.panels.Workshop.popup.mode, "Sites")
	await _key(KEY_ESCAPE, BAY + "Site")
	_check(tag + ".closed", app.panels.Workshop.popup.visible, false)
	_check(tag + ".cancelled", app.session.snapshot() == before, true)


func _select(index: int, body: String) -> void:
	var design: Dictionary = app.session.library.bench.snapshot()
	await _key(KEY_ENTER, PANEL + "Site%d" % (1 - index))
	await _key(KEY_TAB, PANEL + "Site%d" % index, index == 0)
	await _key(KEY_ENTER, BAY + "Site")
	_check(body + ".selected", app.session.launch_site().key.body_id, body)
	_check(body + ".design", app.session.library.bench.snapshot() == design, true)


func _modal() -> void:
	var design: Dictionary = app.session.library.bench.snapshot()
	await _key(KEY_ENTER, PANEL + "Close")
	await _key(KEY_TAB, PANEL + "Assemblies")
	await _key(KEY_ENTER, SHELF + "Name")
	await _key(KEY_K, SHELF + "Name", false, "k")
	await _key(KEY_ENTER, SHELF + "Place")
	var saved: Dictionary = app.session.snapshot()
	_check("modal.saved", app.session.library.assembly_index().size(), 1)
	await _key(KEY_TAB, SHELF + "Remove")
	await _key(KEY_ENTER, SHELF + "Cancel")
	var shade: Control = app.get_node_or_null(SHELF + "Shade")
	_check("modal.open", shade and shade.is_visible_in_tree(), true)
	await _key(KEY_TAB, SHELF + "Confirm")
	await _key(KEY_TAB, SHELF + "Cancel", true)
	await _capture("modal")
	await _key(KEY_ESCAPE, SHELF + "Remove")
	_check("modal.closed", is_instance_valid(shade) and not shade.is_visible_in_tree(), true)
	await _key(KEY_ESCAPE, BAY + "Files")
	_check("modal.kept", app.session.snapshot() == saved, true)
	_check("modal.design", app.session.library.bench.snapshot() == design, true)


func _assembly() -> void:
	var bench = app.session.library.bench
	_check("start", [app.page, bench.bay, bench.title, app.session.launch_site().key.body_id, app.session.line.flights.size()],
		["Workshop", "vertical", "Spire", "vela", 0])
	await _tabs(BAY, ["Vertical", "Horizontal", "Title", "Undo", "Redo", "Files", "SaveDesign", "Resume", "Site"])
	await _edit("spire_vela", 0, "7")
	await _select(1, "skein")
	await _edit("spire_skein", 1, "8")
	await _tabs(BAY, ["Resume", "SaveDesign", "Files"], true)
	await _modal()
	await _tabs(BAY, ["Redo", "Undo", "Title", "Horizontal"], true)
	await _key(KEY_ENTER, BAY + "Horizontal")
	_check("aircraft", [app.session.library.bench.bay, app.session.library.bench.title], ["horizontal", "Swift"])
	await _tabs(BAY, ["Title", "Undo", "Redo", "Files", "SaveDesign", "Resume", "Site"])
	await _edit("swift_skein", 1, "5")
	await _select(0, "vela")
	await _edit("swift_vela", 0, "6")
	await _tabs(BAY, ["Resume", "SaveDesign", "Files", "Redo", "Undo", "Title", "Horizontal", "Vertical"], true)
	await _key(KEY_ENTER, BAY + "Vertical")
	_check("rocket", [app.session.library.bench.bay, app.session.library.bench.title], ["vertical", "Spire"])
	await _tabs(BAY, ["Horizontal", "Title", "Undo", "Redo", "Files", "SaveDesign", "Resume", "Site", "Fly"])


func _to_assembly() -> void:
	await _key(KEY_TAB, "Range/Camera")
	await _tabs("Nav/", ["Backup", "Restore", "Save", "Range", "Workshop"], true)


func _flight() -> void:
	var rollout := await _event(KEY_ENTER)
	var line = app.session.line
	_check("rollout", [app.page, line.flights.size(), line.clock_s], ["Range", 1, 0.0], rollout)
	if not line.active() or app.page != "Range":
		return
	_check("pad", [line.active().state.name, line.active().state.stage, line.active().state.phase], ["Spire", 0, "pad"])
	var paused: Dictionary = app.session.snapshot()
	await _to_assembly()
	await _key(KEY_TAB, "Nav/Centre", true)
	await _tabs("Range/Time/", ["Pilot", "Jump", "Interval"], true)
	await _key(KEY_2, INTERVAL, false, "2")
	# E also commands yaw. Check key-down as well as key-up while editing.
	await _key(KEY_E, INTERVAL, false, "2e")
	await _key(KEY_1, INTERVAL, false, "2e1")
	await _key(KEY_TAB, "Range/Time/Jump")
	await _key(KEY_TAB, INTERVAL, true)
	await _capture("interval")
	await _key(KEY_ENTER, "none")
	_check("flight.submitted", app.get_node(INTERVAL).text, "2e1")
	await _to_assembly()
	await _key(KEY_TAB, "Nav/Centre", true)
	await _tabs("Range/Time/", ["Pilot", "Jump", "Interval"], true)
	await _key(KEY_3, INTERVAL, false, "3")
	await _key(KEY_ESCAPE, "none")
	_check("flight.unchanged", app.session.snapshot() == paused, true)
	# Short repro on a fresh startup: Tab to Roll out, Enter, Tab to Camera,
	# Shift+Tab back to Assembly, Enter. The flight is paused throughout.
	await _to_assembly()
	await _capture("return_before")
	var action := await _event(KEY_ENTER)
	var actual := {"on_press": action.pressed.get("stage"), "on_release": action.after.vessel.get("stage"),
		"same_session": app.session.snapshot() == paused}
	_check("return.no_stage", actual, {"on_press": 0, "on_release": 0, "same_session": true}, action)
	_check("return.destination", app.page, "Workshop")
	await _capture("return_after")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args and args[0] != "keyboard_return":
		_check("phase", args[0], "keyboard_return")
		print("DONE ", count)
		quit(1)
		return
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://keyboard-return.json"
	root.add_child(app)
	await process_frame
	await _assembly()
	await _flight()
	print("DONE ", count)
	quit(1 if failed else 0)
