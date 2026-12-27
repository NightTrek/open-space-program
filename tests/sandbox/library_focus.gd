extends "res://tests/sandbox_day.gd"
## A header action may leave a dialog open. A subsequent key must never
## reach the bay controls behind it, even if a save or restore fails.
const FILES := "Workshop/Files"
const SHEET := "Workshop/Overlay"
var menu: Control
var original: Dictionary


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("library_focus." + id, actual, expected)


func _inside(previous: Control = null, mode := "Files") -> bool:
	var owner := root.gui_get_focus_owner()
	return menu.is_visible_in_tree() and menu.get("mode") == mode and owner is Button \
		and menu.is_ancestor_of(owner) and owner.is_visible_in_tree() and not owner.disabled and owner != previous


func _reverse_tab() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _stay_open() -> void:
	var session = app.session
	check("fresh", not FileAccess.file_exists(app.slot + ".workshop"), true)
	await click(FILES)
	# No checkpoint, backup or active flight, and the same bay is already open.
	for target in ["Restore", "Backup", "Range", "Workshop"]:
		await click("Nav/" + target)
		check(target + ".focus", _inside(), true)
		var before := root.gui_get_focus_owner()
		await press(KEY_DOWN)
		check(target + ".down", _inside(before), true)
	check("unchanged", app.session == session and session.snapshot() == original, true)
	await press(KEY_ESCAPE)
	check("dismiss", not menu.visible and app.get_node(FILES).has_focus(), true)


func _focus_target(previous: Control = null) -> String:
	var owner := root.gui_get_focus_owner()
	if _inside(previous):
		return "Library"
	return str(app.get_path_to(owner)) if owner else "None"


func _drag_off_save(id: String) -> void:
	var save: Button = app.get_node("Nav/Save")
	var at := save.get_global_rect().get_center()
	var outside := at + Vector2(0, save.size.y * 2)
	# Move onto Save, press it, drag into the workshop, then release.
	for down in [true, false]:
		var motion := InputEventMouseMotion.new()
		motion.position = at if down else outside
		if not down:
			motion.relative = outside - at
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
		await process_frame
		var button := InputEventMouseButton.new()
		button.position = motion.position
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		if down:
			button.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(button, true)
		await process_frame
		if down:
			check(id + ".pressed", save.is_pressed(), true)
	check(id + ".cancelled", not save.is_pressed() and not FileAccess.file_exists(app.slot + ".workshop"), true)


func _cancelled_save() -> void:
	await click(FILES)
	for key in [KEY_DOWN, KEY_TAB]:
		var id := "cancel." + OS.get_keycode_string(key)
		await _drag_off_save(id)
		check(id + ".focus", _focus_target(), "Library")
		for i in (3 if key == KEY_TAB else 1):
			var before := root.gui_get_focus_owner()
			await press(key)
			check(id + ".move%d" % i, _focus_target(before), "Library")
	await press(KEY_ESCAPE)
	check("cancel.dismiss", not menu.visible and app.get_node(FILES).has_focus(), true)
	await click("Nav/Workshop")
	check("cancel.header_click", app.get_node("Nav/Workshop").has_focus(), true)
	await press(KEY_TAB)
	check("cancel.header_keyboard", app.get_node("Nav/Range").has_focus(), true)
	var commands := []
	app.nav.action.connect(func(id): commands.append(id), CONNECT_ONE_SHOT)
	await press(KEY_ENTER)
	check("cancel.header_activation", commands, ["Range"])


func _visible_enter(id: String, mode := "Files") -> void:
	var activated := []
	if _inside(null, mode):
		var target := root.gui_get_focus_owner() as Button
		target.pressed.connect(func(): activated.append(true))
	await press(KEY_ENTER)
	check(id, activated, [true])


func _save_and_activate() -> void:
	await click(FILES)
	await click("Nav/Save")
	check("saved", _inside() and FileAccess.file_exists(app.slot + ".workshop"), true)
	# The original sequence reached Vertical, then Horizontal behind the
	# sheet. Check the actual visible button without fixing the menu order.
	for i in 4:
		var before := root.gui_get_focus_owner()
		await press(KEY_TAB)
		check("tab%d" % i, _inside(before), true)
	check("before_enter", app.session.snapshot() == original, true)
	await _visible_enter("visible_enter")
	var session = app.session
	await click(FILES)
	await click("Nav/Restore")
	check("restored", app.session != session and app.session.snapshot() == original, true)
	check("closed", not menu.visible and app.get_node(FILES).has_focus(), true)


func _navigation() -> void:
	await click(FILES)
	await press(KEY_TAB)
	var owner := root.gui_get_focus_owner()
	await _shortcut(KEY_S)
	check("shortcut", _inside() and owner.has_focus() and FileAccess.file_exists(app.slot + ".workshop.bak"), true)
	await click("Nav/Save")
	owner = root.gui_get_focus_owner()
	await _reverse_tab()
	check("reverse", _inside(owner), true)
	for direction in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		await click("Nav/Save")
		owner = root.gui_get_focus_owner()
		await press(direction)
		check(OS.get_keycode_string(direction), _inside(owner), true)
	owner = root.gui_get_focus_owner()
	await press(KEY_F1)
	check("centre", app.page, "Centre")
	await press(KEY_F1)
	check("returned", _inside() and owner.has_focus(), true)
	await press(KEY_ESCAPE)
	check("launcher", not menu.visible and app.get_node(FILES).has_focus(), true)
	check("navigation", app.session.snapshot() == original, true)


func _dialog(opener: String, mode: String) -> void:
	app.slot = "user://focus-%s.json" % mode
	await click(opener)
	await _drag_off_save(mode)
	check(mode + ".cancel_focus", _inside(null, mode), true)
	var owner := root.gui_get_focus_owner()
	await press(KEY_DOWN)
	check(mode + ".down", _inside(owner, mode), true)
	owner = root.gui_get_focus_owner()
	await press(KEY_F1)
	check(mode + ".centre", app.page, "Centre")
	await press(KEY_F1)
	check(mode + ".returned", _inside(null, mode) and owner.has_focus(), true)
	await press(KEY_ESCAPE)
	await click("Nav/Workshop")
	check(mode + ".dismiss", not menu.visible and app.get_node("Nav/Workshop").has_focus(), true)

	await click(opener)
	await click("Nav/Save")
	check(mode + ".saved", _inside(null, mode) and FileAccess.file_exists(app.slot + ".workshop"), true)
	for i in 4:
		owner = root.gui_get_focus_owner()
		await press(KEY_TAB)
		check(mode + ".tab%d" % i, _inside(owner, mode), true)
	await _visible_enter(mode + ".visible_enter", mode)
	await click("Nav/Restore")
	check(mode + ".restored", not menu.visible and app.session.snapshot() == original, true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://library-focus.json"
	root.add_child(app)
	await process_frame
	menu = app.get_node(SHEET)
	original = app.session.snapshot().duplicate(true)
	await _stay_open()
	await _cancelled_save()
	await _save_and_activate()
	await _navigation()
	await _dialog("Workshop/Analysis", "Analysis")
	await click("Workshop/Browse/Part0")
	await _dialog("Workshop/Browse/Details", "Details")
	await _dialog("Workshop/Browse/Sets", "Sets")
	await _dialog("Workshop/Site", "Sites")
	await click("Workshop/Site")
	await click(SHEET + "/EditPad")
	await text_in(SHEET + "/Pad/Latitude", "12.5")
	await press(KEY_TAB)
	check("pad_field", menu.get_node("Pad/Longitude").has_focus(), true)
	check("pad_draft", menu.get_node("Pad/Latitude").text, "12.5")
	await click("Nav/Save")
	check("pad_save", menu.get_node("Pad/Longitude").has_focus() and
		menu.get_node("Pad/Latitude").text == "12.5" and app.session.snapshot() == original, true)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
