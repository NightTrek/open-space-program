extends "res://tests/mount_input.gd"
## Engineering reuses six buttons as the catalogue scrolls. A press on
## one part must never preview or drag the next occupant of its row.
const FIRST := "flask"
const SECOND := "mooring_long"
const SHIFT := Vector2(26, 0)
var bay
var shelf
var row
var point: Vector2
var choices := []
var original: Dictionary


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("catalogue_hold." + id, actual, expected)


func _unchanged() -> bool:
	return app.page == "Workshop" and app.session.line.flights.is_empty() \
		and app.session.line.clock_s == 0.0 and app.session.snapshot() == original


func _selection() -> Array:
	return [choices.duplicate(), shelf.picked, bay.inspector.choice, row.chosen, root.gui_is_dragging()]


func _tanks() -> void:
	var category: OptionButton = shelf.get_node("Category")
	await click("Workshop/Browse/Category")
	var menu := category.get_popup()
	for i in menu.item_count:
		var index := menu.get_focused_item()
		if not menu.visible or (index >= 0 and menu.get_item_text(index) == "Tanks"):
			break
		await press(KEY_DOWN)
	if menu.visible:
		await press(KEY_ENTER)
	await type_digits("Workshop/Browse/Search", "")
	for ch in "tank":
		for down in [true, false]:
			var key := InputEventKey.new()
			key.keycode = ch.to_upper().unicode_at(0)
			key.unicode = ch.unicode_at(0)
			key.pressed = down
			root.push_input(key, true)
	await process_frame


func _wheel(direction: MouseButton, held := true) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = direction
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _hover() -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = point
	root.push_input(hover, true)
	await process_frame


func _press_first(tag: String) -> void:
	# Retire any preview after recording its result, including a failed case.
	if shelf.picked:
		await press(KEY_ESCAPE)
	choices.clear()
	await _hover()
	if shelf.start:
		await _wheel(MOUSE_BUTTON_WHEEL_UP, false)
	var targeted: bool = root.gui_get_hovered_control() == row
	await _mouse(point, true)
	check(tag + ".down", [targeted, row.is_pressed(), row.part.id, shelf.start, _selection(), _unchanged()],
		[true, true, FIRST, 0, [[], "", "", false, false], true])


func _hold(tag: String, direction := MOUSE_BUTTON_WHEEL_DOWN) -> void:
	await _press_first(tag)
	await _wheel(direction)
	var top := direction == MOUSE_BUTTON_WHEEL_UP
	check(tag + ".scroll", [shelf.start, row.part.id, _selection()],
		[0 if top else 6, FIRST if top else SECOND, [[], "", "", false, false]])


func _click_case() -> void:
	await _hold("click")
	await _mouse(point, false)
	check("click.no_swap", _selection(), [[], "", "", false, false])
	if shelf.picked:
		await press(KEY_ESCAPE)
	choices.clear()
	await _mouse(point, true)
	await _mouse(point, false)
	check("click.fresh", _selection(), [[SECOND], SECOND, SECOND, true, false])
	await press(KEY_ESCAPE)
	check("keyboard.focus", [row.has_focus(), shelf.picked, row.part.id], [true, "", SECOND])
	choices.clear()
	if row.has_focus():
		await press(KEY_ENTER)
	check("keyboard.enter", _selection(), [[SECOND], SECOND, SECOND, true, false])


func _end_drag() -> void:
	if root.gui_is_dragging():
		await press(KEY_ESCAPE)
	await _mouse(point + SHIFT, false)


func _drag_case() -> void:
	await _hold("drag")
	await _move(point + SHIFT, SHIFT)
	check("drag.no_swap", [root.gui_is_dragging(), root.gui_get_drag_data()], [false, null])
	await _end_drag()
	check("drag.release", _selection(), [[], "", "", false, false])
	await _hover()
	await _mouse(point, true)
	await _move(point + SHIFT, SHIFT)
	check("drag.fresh", [root.gui_is_dragging(), root.gui_get_drag_data()],
		[true, {"source": "hardware", "part_id": SECOND}])
	await _end_drag()
	check("drag.cancel", _selection(), [[], "", "", false, false])


func _interrupted(tag: String, key: Key, return_held := false) -> void:
	await _press_first(tag)
	var presses := []
	var record := func(): presses.append(row.part.id)
	row.pressed.connect(record)
	await press(key)
	check(tag + ".hidden", [app.page, bay.is_visible_in_tree(), row.is_visible_in_tree(), row.part.id],
		["Centre" if key == KEY_F1 else "Workshop", key != KEY_F1, false, FIRST])
	# Hiding a control can synthesize a release before our pointer comes up.
	check(tag + ".no_activation", [presses, _selection()], [[], [[], "", "", false, false]])
	var after_hide := _selection()
	var activations := presses.size()
	if return_held:
		await press(key)
	await _move(point + SHIFT, SHIFT)
	check(tag + ".motion", [row.is_visible_in_tree(), root.gui_is_dragging(), root.gui_get_drag_data()],
		[return_held, false, null])
	await _end_drag()
	if not return_held:
		await press(key)
	row.pressed.disconnect(record)
	# A second activation on motion, release or return is a separate failure.
	check(tag + ".back", [row.is_visible_in_tree(), row.part.id, row.is_pressed(), key != KEY_F1 or row.has_focus(),
		presses.size() == activations, _selection() == after_hide, _unchanged()], [true, FIRST, false, true, true, true, true])


func _return_case() -> void:
	await _interrupted("centre_release", KEY_F1)
	await _interrupted("centre_return", KEY_F1, true)
	await _interrupted("floor_release", KEY_F2)
	# A preview completed before F1 should still be there on return.
	await _press_first("return_click")
	await _mouse(point, false)
	var preview := [[FIRST], FIRST, FIRST, true, false]
	check("return_click.choose", _selection(), preview)
	await press(KEY_F1)
	await press(KEY_F1)
	check("return_click.settled", [_selection(), _unchanged()], [preview, true])
	await press(KEY_ESCAPE)
	choices.clear()
	check("return_click.escape", [row.has_focus(), _selection()], [true, [[], "", "", false, false]])
	if row.has_focus():
		await press(KEY_ENTER)
	check("return_click.enter", _selection(), preview)
	await _press_first("return_drag")
	await _move(point + SHIFT, SHIFT)
	check("return_drag.payload", [root.gui_is_dragging(), root.gui_get_drag_data()],
		[true, {"source": "hardware", "part_id": FIRST}])
	await _end_drag()
	check("return_drag.cancel", [_selection(), _unchanged()], [[[], "", "", false, false], true])


func run() -> void:
	check("phase", Array(OS.get_cmdline_user_args()), ["catalogue_hold"])
	check("scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://catalogue-hold-%d.json" % OS.get_process_id()
	bay = app.panels.Workshop
	shelf = bay.shelf
	original = app.session.snapshot().duplicate(true)
	await click("AssemblyFloor/Toolbar/Engineering")
	check("ready", [shelf.is_visible_in_tree(), bay.library.bench.title, _unchanged()], [true, "Spire", true])
	await _tanks()
	check("filter", [shelf.category, shelf.get_node("Search").text, shelf.results.size()], ["Tanks", "tank", 93])
	row = shelf.get_node("Part0")
	point = row.get_global_rect().get_center()
	shelf.choose.connect(choices.append)
	await _click_case()
	await _drag_case()
	# Going away and back still interrupted the press. A wheel tick at the
	# beginning of the list leaves the original part in place throughout.
	await _hold("roundtrip")
	await _wheel(MOUSE_BUTTON_WHEEL_UP)
	check("roundtrip.page", [shelf.start, row.part.id], [0, FIRST])
	await _mouse(point, false)
	check("roundtrip.no_swap", _selection(), [[], "", "", false, false])
	await _hold("edge", MOUSE_BUTTON_WHEEL_UP)
	await _mouse(point, false)
	check("edge.choose", _selection(), [[FIRST], FIRST, FIRST, true, false])
	check("unchanged", _unchanged(), true)
	await _return_case()
	print("DONE ", count)
	quit(1 if failed else 0)
