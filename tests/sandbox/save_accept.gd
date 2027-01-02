extends "res://tests/program.gd"
## A duplicate accept on Save all can rotate the backup twice even when
## the primary workshop and the notice both look correct.
const Record = preload("res://client/storage/local_record.gd")
var actions := []
var edges := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("save_accept." + id, actual, expected)


func _key(code: Key, down: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.echo = echo
	event.shift_pressed = code == KEY_TAB
	if code in [KEY_S, KEY_N]:
		event.ctrl_pressed = not OS.has_feature("macos")
		event.meta_pressed = OS.has_feature("macos")
	if down and code == KEY_SPACE:
		event.unicode = 32
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _observe(event: InputEvent) -> void:
	if event is InputEventKey:
		edges.append([event.keycode, event.pressed, event.echo])


func _workshop(tag: String, code: Key) -> void:
	check(tag + ".boot", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	app = current_scene
	app.slot = "user://save-accept-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	actions.clear()
	app.nav.action.connect(actions.append)
	await process_frame
	var file: String = app.slot + ".workshop"
	var backup := file + ".bak"
	var fresh := not FileAccess.file_exists(file) and not FileAccess.file_exists(backup)
	check(tag + ".fresh", fresh, true)
	if not fresh:
		return
	_tap(KEY_F2)
	await process_frame
	for i in 3:
		_tap(KEY_TAB)
		await process_frame
	var save: Button = app.get_node("Nav/Save")
	var spire: Dictionary = app.session.snapshot().duplicate(true)
	_tap(KEY_S)
	_tap(KEY_N)
	await process_frame
	var edited: Dictionary = app.session.snapshot().duplicate(true)
	check(tag + ".ready", [app.page, save.has_focus(true), edited != spire, Record.read(file) == spire,
		actions.count("Save")], ["Workshop", true, true, true, 1])

	edges.clear()
	_key(code, true)
	check(tag + ".first", [actions.count("Save"), Record.read(file) == edited, Record.read(backup) == spire], [2, true, true])
	_key(code, true, true)
	check(tag + ".echo", actions.count("Save"), 2)
	_key(code, true)
	_key(code, false)
	check(tag + ".received", edges, [[code, true, false], [code, true, true], [code, true, false], [code, false, false]])
	check(tag + ".held", [actions.count("Save"), Record.read(file) == edited, Record.read(backup) == spire], [2, true, true])
	# Release and re-press in the same frame. This time the backup must rotate.
	var prior := actions.count("Save")
	_tap(code)
	check(tag + ".tap", [actions.count("Save") - prior, Record.read(file) == edited, Record.read(backup) == edited], [1, true, true])
	check(tag + ".cleanup", [DirAccess.remove_absolute(ProjectSettings.globalize_path(file)),
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))], [OK, OK])


func run() -> void:
	root.window_input.connect(_observe)
	await _workshop("enter", KEY_ENTER)
	await _workshop("keypad", KEY_KP_ENTER)
	await _workshop("space", KEY_SPACE)
	root.window_input.disconnect(_observe)
	await type_digits("Workshop/Browse/Search", "")
	var field: LineEdit = app.get_node("Workshop/Browse/Search")
	var prior := field.text
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, false)
	check("typing", [field.has_focus(), field.text], [true, prior + "  "])
	print("DONE ", count)
	quit(1 if failed else 0)
