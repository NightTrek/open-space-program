extends "res://tests/mount_input.gd"
## A press belongs to the visible planner. Leaving it before mouse-up
## must not run the range clock, change the schedule or affect a restore.
var deck
var planner
var saved: Dictionary


func _shortcut(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = code in [KEY_S, KEY_O]
		event.pressed = down
		root.push_input(event, true)


func _open(tag: String) -> void:
	# Revisit the same powered flight even if a previous exit moved time.
	_shortcut(KEY_O)
	await process_frame
	await press(KEY_N)
	planner = deck.pages.current
	check(tag + ".open", planner != null and planner.name == "Planner" and planner.is_visible_in_tree()
		and app.session.snapshot() == saved and deck.rate == 0.0 and not deck.busy(), true)


func _edit(tag: String) -> void:
	var field: LineEdit = planner.ui.fields.Forward
	await text_in(String(app.get_path_to(field)), "1.25")
	await press(KEY_ESCAPE)
	check(tag + ".field", not field.has_focus() and deck.pages.current == planner
		and planner.dirty and planner.editing.forward_mps == 1.25, true)


func _cancel(tag: String, id: String, key: Key) -> void:
	await _open(tag)
	if not planner:
		return
	if id in ["Apply", "Arm"]:
		await _edit(tag)
	if id == "Arm":
		await click(String(app.get_path_to(planner.ui.buttons.Apply)))
		check(tag + ".queued", planner.reading.nodes.size() == 1 and not planner.reading.armed, true)
	var old = app.session
	var before: Dictionary = old.snapshot().duplicate(true)
	var button: Button = planner.ui.buttons[id]
	var at := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	var activations := []
	var observe := func(): activations.append(true)
	button.pressed.connect(observe)
	await _mouse(at, true)
	check(tag + ".held", button.is_pressed() and button.is_hovered() and activations.is_empty(), true)
	_shortcut(key)
	check(tag + ".closed", [app.page, deck.pages.current == null, planner.is_visible_in_tree()],
		["Centre" if key == KEY_F1 else "Range", true, false])
	# A hidden button can fire during the shortcut itself. Read the clock
	# and both sessions before any physics tick or physical release.
	check(tag + ".cancel", [activations.size(), deck.rate, deck.busy(), old.snapshot() == before],
		[0, 0.0, false, true])
	await process_frame
	await _mouse(at, false)
	await physics_frame
	await process_frame
	button.pressed.disconnect(observe)
	check(tag + ".release", [activations.size(), deck.rate, deck.busy(), old.snapshot() == before],
		[0, 0.0, false, true])
	if key == KEY_O:
		check(tag + ".restored", app.session != old and deck.session == app.session
			and app.session.snapshot() == saved, true)
	if key == KEY_F1:
		await press(KEY_F1)


func _deliberate() -> void:
	await _open("burn_exit.intent")
	if not planner:
		return
	await _edit("burn_exit.intent")
	var arm: Button = planner.ui.buttons.Arm
	check("burn_exit.intent.empty", arm.disabled, true)
	var at: Vector2 = planner.ui.buttons.Apply.get_global_rect().get_center()
	var away := Vector2(-90, 0)
	await _mouse(at, true)
	await _move(at + away, away)
	await _move(at, -away)
	await _mouse(at, false)
	var queue = app.session.line.burns()
	var rows: Array = queue.snapshot().nodes
	check("burn_exit.intent.once", rows.size() == 1 and rows[0].forward_mps == 1.25
		and not queue.active() and not arm.disabled, true)
	arm.grab_focus()
	check("burn_exit.intent.focus", arm.has_focus(true), true)
	await press(KEY_ENTER)
	check("burn_exit.intent.arm", queue.active(), true)
	await press(KEY_ENTER)
	check("burn_exit.intent.disarm", queue.active(), false)
	await press(KEY_ESCAPE)
	var state: Dictionary = app.session.line.active().state
	check("burn_exit.intent.back", [deck.pages.current == null, state.stage, state.elapsed_s, deck.rate],
		[true, 1, 2.0, 0.0])


func run() -> void:
	check("burn_exit.start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://burn-exit-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var path: String = app.slot + ".workshop"
	check("burn_exit.fresh", FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"), false)
	if failed:
		quit(1)
		return
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	await press(KEY_Z)
	await press(KEY_ENTER)
	deck.advance(2.0)
	while deck.busy():
		await process_frame
	await press(KEY_X)
	var state: Dictionary = app.session.line.active().state
	check("burn_exit.live", [state.stage, state.elapsed_s, deck.rate], [1, 2.0, 0.0])
	saved = app.session.snapshot().duplicate(true)
	_shortcut(KEY_S)
	check("burn_exit.checkpoint", FileAccess.file_exists(app.slot + ".workshop"), true)
	await _cancel("burn_exit.play", "Play", KEY_ESCAPE)
	await _cancel("burn_exit.step", "Advance", KEY_N)
	await _cancel("burn_exit.centre", "Play", KEY_F1)
	await _cancel("burn_exit.add", "Apply", KEY_ESCAPE)
	await _cancel("burn_exit.arm", "Arm", KEY_N)
	await _cancel("burn_exit.restore_arm", "Arm", KEY_O)
	await _cancel("burn_exit.restore_play", "Play", KEY_O)
	await _deliberate()
	check("burn_exit.single", FileAccess.file_exists(path + ".bak"), false)
	check("burn_exit.cleanup", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
