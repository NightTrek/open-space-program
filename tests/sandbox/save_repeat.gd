extends "res://tests/sandbox/guide_handoff.gd"
## Repeated Save requests can replace the last distinct backup even when
## neither the primary file nor the paused, guided flight appears to change.
var folder := ""
var saves := 0
var modifier := KEY_META if OS.has_feature("macos") else KEY_CTRL


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("save_repeat." + id, actual, expected)


func _observe(action: String) -> void:
	if action == "Save":
		saves += 1


func _begin(tag: String) -> void:
	# Always restore the untouched pad. Give each gesture its own file pair.
	app.slot = folder + "/start"
	await _restore(tag)
	app.slot = folder + "/" + tag
	_click("Nav/Save")
	var file: String = app.slot + ".workshop"
	check(tag + ".seed", [Record.read(file) == pad, FileAccess.file_exists(file + ".bak")], [true, false])
	saves = 0


func _recover(tag: String, accepted: Dictionary, pitch: float) -> void:
	var file: String = app.slot + ".workshop"
	var backup = Record.read(file + ".bak")
	var twice := tag == "taps"
	check(tag + ".writes", [saves, Record.read(file) == accepted, backup == pad, backup == accepted],
		[2 if twice else 1, true, not twice, twice])
	# Test both readers against what was actually written. A wrong rotation
	# above must not masquerade as a second, independent restore failure.
	var previous = app.session
	_click("Nav/Backup")
	var line = app.session.line
	var guided: bool = backup == accepted
	check(tag + ".backup", [app.session != previous, app.session.snapshot() == backup,
		line.control_owner(), line.computer().active(), line.active().state.controls.pitch,
		line.active().state.tick, line.clock_s, deck.rate, deck.busy()],
		[true, true, "ascent" if guided else "manual", guided, pitch if guided else 0.0, 0, 0.0, 0.0, false])
	previous = app.session
	_tap(KEY_O, true)
	check(tag + ".latest", [app.session != previous, app.session.line.active().state.controls.pitch,
		Record.read(file + ".bak") == backup, Record.read(file) == accepted], [true, pitch, true, true])
	_guided(tag + ".restored", accepted)
	_cleanup(tag)


func _cleanup(tag: String) -> void:
	var file := ProjectSettings.globalize_path(app.slot + ".workshop")
	check(tag + ".cleanup", [DirAccess.remove_absolute(file), DirAccess.remove_absolute(file + ".bak")], [OK, OK])


func _typing() -> void:
	var field: LineEdit = deck.get_node("Time/Interval")
	var before := field.text
	_click("Range/Time/Interval")
	_tap(KEY_END)
	_edge(KEY_S, true)
	_edge(KEY_S, true)
	_edge(KEY_S, false)
	check("typing.text", [field.has_focus(), field.text, saves], [true, before + "ss", 0])
	_tap(KEY_ESCAPE)


func _gesture(tag: String) -> void:
	await _begin(tag)
	# A steering hold can become a shortcut without a prior S release.
	var carried := tag == "carried"
	if carried:
		_edge(KEY_S, true)
	var pitch := -1.0 if carried else 0.0
	_manual(tag + ".prior", pitch)
	var accepted := _guide(tag)
	if tag == "typing":
		_typing()
	var frame := Engine.get_process_frames()
	_edge(modifier, true, false, true)
	var before := saves
	_edge(KEY_S, true, false, true)
	var file: String = app.slot + ".workshop"
	check(tag + ".first", [before, saves, Record.read(file) == accepted, Record.read(file + ".bak") == pad,
		app.session.snapshot() == accepted], [0, 1, true, true, true])
	match tag:
		"duplicate", "carried":
			_edge(KEY_S, true, false, true)
		"echo":
			_edge(KEY_S, true, true, true)
		"taps":
			_edge(KEY_S, false, false, true)
			_edge(KEY_S, true, false, true)
		"repress":
			_edge(modifier, false)
			_edge(modifier, true, false, true)
			_edge(KEY_S, true, false, true)
	var bare := tag in ["modifier_up", "carried"]
	if bare:
		_edge(modifier, false)
		_edge(KEY_S, true)
	var at_release := saves
	_edge(KEY_S, false, false, not bare)
	if not bare:
		_edge(modifier, false)
	check(tag + ".release", [saves == at_release, Engine.get_process_frames() == frame], [true, true])
	_guided(tag + ".released", accepted)
	if bare:
		_edge(KEY_S, true)
		_manual(tag + ".fresh", -1.0)
		_edge(KEY_S, false)
		_manual(tag + ".neutral")
	_recover(tag, accepted, pitch)


func _manual_release() -> void:
	# Unlike a Guide handoff, a Save must leave the active stick its key-up.
	await _begin("steering")
	_edge(KEY_S, true)
	_manual("steering.down", -1.0)
	_edge(modifier, true, false, true)
	_edge(KEY_S, true, false, true)
	_manual("steering.saved", -1.0)
	_edge(KEY_S, false, false, true)
	_edge(modifier, false)
	_manual("steering.released")
	var file: String = app.slot + ".workshop"
	check("steering.once", [saves, Record.read(file) is Dictionary, Record.read(file + ".bak") == pad],
		[1, true, true])
	_clock("steering")
	_cleanup("steering")


func run() -> void:
	check("start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	folder = "user://save-repeat-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	check("private", DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)), OK)
	if failed:
		quit(1)
		return
	app.slot = folder + "/start"
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	pad = app.session.snapshot().duplicate(true)
	app.nav.action.connect(_observe)
	_tap(KEY_S, true)
	var original: String = app.slot + ".workshop"
	check("spire", [app.session.line.active().state.name, saves, Record.read(original) == pad], ["Spire", 1, true])
	for tag: String in ["duplicate", "carried", "echo", "taps", "modifier_up", "repress", "typing"]:
		await _gesture(tag)
	await _manual_release()
	check("original", [Record.read(original) == pad, FileAccess.file_exists(original + ".bak")], [true, false])
	check("remove", DirAccess.remove_absolute(ProjectSettings.globalize_path(original)), OK)
	check("empty", DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
