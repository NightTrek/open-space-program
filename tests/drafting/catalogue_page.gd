extends "res://tests/program.gd"
## Wheel navigation must keep an idle keyboard choice usable on a short
## last page, without carrying a press over to a different part.
const FIRST := ["swift_cockpit", "snipe", "spindrift", "petrel", "fulmar", "gannet"]
const LAST := ["cormorant"]
const STAGES := [0, 0, 0, 1, 1, 0, 0]
var bay
var shelf
var first
var bench
var original: Dictionary
var choices := []
var presses := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("catalogue_page." + id, actual, expected)


func _send(event: InputEventFromWindow) -> void:
	event.window_id = root.get_window_id()
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(code: Key, down: bool, unicode := 0, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.unicode = unicode if down else 0
	event.shift_pressed = shift
	event.pressed = down
	_send(event)


func _tap(code: Key, unicode := 0, shift := false) -> void:
	for down in [true, false]:
		_key(code, down, unicode, shift)
		await process_frame


func _move(control: Control, offset := Vector2.ZERO) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform() * (control.get_global_rect().get_center() + offset)
	event.global_position = event.position
	event.relative = event.position - root.get_final_transform() * root.get_mouse_position()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0
	_send(event)
	await process_frame


func _button(control: Control, button: MouseButton, down: bool, offset := Vector2.ZERO) -> void:
	var event := InputEventMouseButton.new()
	event.position = root.get_final_transform() * (control.get_global_rect().get_center() + offset)
	event.global_position = event.position
	event.button_index = button
	var held := down if button == MOUSE_BUTTON_LEFT else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	event.pressed = down
	_send(event)


func _click(control: Control) -> void:
	await _move(control)
	for down in [true, false]:
		_button(control, MOUSE_BUTTON_LEFT, down)
		await process_frame


func _owner() -> Array:
	var focus := root.gui_get_focus_owner()
	return [str(app.get_path_to(focus)), focus.has_focus(true)] if focus else ["", false]


func _rows() -> Array:
	return shelf._rows.filter(func(row): return row.is_visible_in_tree()).map(func(row): return row.part.id)


func _intact() -> bool:
	var stages := []
	for id in range(1, 8):
		stages.append(bench.item(id).get("stage", -1))
	return app.page == "Workshop" and bay.library.bench == bench and bench.selected == 6 and stages == STAGES \
		and not bench.can_undo() and not bench.can_redo() and app.session.snapshot() == original \
		and app.session.line.flights.is_empty() and app.session.line.clock_s == 0.0


func _idle() -> bool:
	return choices.is_empty() and presses.is_empty() and not shelf.picked and not bay.inspector.choice \
		and bay.inspector.candidate.is_empty() and not bay._placing and not shelf.get_node("CancelHint").visible \
		and shelf._rows.all(func(row): return not row.is_pressed() and not row.chosen) \
		and not root.gui_is_dragging() and root.gui_get_drag_data() == null and _intact()


func _pressed(row: Button) -> void:
	presses.append(str(row.name))


func _open(tag: String, tabs: int) -> void:
	check(tag + ".scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://catalogue-page-%s-%d.json" % [tag, OS.get_process_id()]
	original = app.session.snapshot().duplicate(true)
	bay = app.panels.Workshop
	bench = bay.library.bench
	shelf = bay.shelf
	first = shelf.get_node("Part0")
	choices.clear()
	presses.clear()
	shelf.choose.connect(choices.append)
	for row in shelf._rows:
		row.pressed.connect(_pressed.bind(row))
	await _click(app.get_node("AssemblyFloor/Toolbar/Engineering"))
	check(tag + ".spire", [shelf.is_visible_in_tree(), bench.title, bench.item(6).part_id,
		bench.snapshot().parts.size(), _intact()], [true, "Spire", "cask", 7, true])
	var search: LineEdit = shelf.get_node("Search")
	await _click(search)
	for ch in "cockpit":
		await _tap(ch.to_upper().unicode_at(0), ch.unicode_at(0))
	await process_frame
	check(tag + ".filter", [search.has_focus(), search.text, shelf.category, shelf.propellant, shelf.pinned,
		shelf.results.map(func(part): return part.id), shelf.start, _rows()], [true, "cockpit", "", "", false, FIRST + LAST, 0, FIRST])
	for i in tabs:
		await _tap(KEY_TAB)
	await _move(first)
	# From Search, cross Pinned, Category and Fuel before entering the rows.
	var target := "Part5" if tabs == 9 else "Part0"
	check(tag + ".start", [_owner(), root.gui_get_hovered_control() == first, _idle()],
		[["Workshop/Browse/" + target, true], true, true])


func _wheel(direction: MouseButton) -> Array:
	_button(first, direction, true)
	var edge := _owner()
	await process_frame
	_button(first, direction, false)
	await process_frame
	return edge


func _page(tag: String, down: bool, target: String) -> void:
	var owner: Array = ["Workshop/Browse/" + target, true] if target else ["", false]
	var edge := await _wheel(MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP)
	check(tag + ".edge", edge, owner)
	check(tag + ".settled", _owner(), owner)
	check(tag + ".page", [shelf.start, _rows(), shelf.get_node("ClearFilters").text,
		first.accessibility_name.begins_with(first.part.name + ", "), _idle()],
		[6 if down else 0, LAST if down else FIRST, "Clear   ·   7–7 of 7" if down else "Clear   ·   1–6 of 7", true, true])


func _preview(tag: String, id: String) -> void:
	# Exercise unowned Enter on the original build, never a different button.
	if root.gui_get_focus_owner() in [null, first]:
		await _tap(KEY_ENTER)
	await process_frame
	check(tag + ".enter", [presses, choices, shelf.picked, bay.inspector.choice, first.chosen,
		bay._placing, not bay.inspector.candidate.is_empty(), shelf.get_node("CancelHint").visible],
		[["Part0"], [id], id, id, true, true, true, true])
	check(tag + ".safe", [_intact(), root.gui_is_dragging(), Input.is_key_pressed(KEY_ENTER)], [true, false, false])


func _picture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var rect := Rect2i(first.get_global_rect())
	var centre := rect.get_center()
	var style := first.get_theme_stylebox("focus") as StyleBoxFlat
	var ring := style != null and Rect2i(Vector2i.ZERO, image.get_size()).encloses(rect)
	for x in [rect.position.x + 1, rect.end.x - 2]:
		ring = ring and image.get_pixel(x, centre.y).to_html(false) == style.border_color.to_html(false)
	check("last.outline", [image.get_size(), ring], [Vector2i(1280, 800), true])
	check("render.cormorant", image.save_png("res://reports/catalogue_cormorant.png"), OK)


func _controls() -> void:
	await _open("controls", 4)
	var down := true
	for name in ["Fuel", "Category", "Pinned", "Search"]:
		await _tap(KEY_TAB, 0, true)
		check(name + ".before", _owner(), ["Workshop/Browse/" + name, true])
		await _page(name, down, name)
		down = not down
	# Submitting the unchanged design name deliberately leaves no focus.
	await _click(bay.get_node("Title"))
	await _tap(KEY_ENTER)
	await _move(first)
	check("pointer.before", _owner(), ["", false])
	await _page("pointer", true, "")
	# Keep Next enabled on both pages by clearing the filter.
	await _click(shelf.get_node("ClearFilters"))
	var next: Button = shelf.get_node("Next")
	var visited := []
	while not next.has_focus() and _owner() not in visited:
		visited.append(_owner())
		await _tap(KEY_TAB)
	check("pager.before", [_owner(), next.disabled, shelf.start], [["Workshop/Browse/Next", true], false, 0])
	if next.has_focus():
		await _tap(KEY_ENTER)
	await _move(first)
	check("pager.next", [_owner(), next.disabled, shelf.start], [["Workshop/Browse/Next", true], false, 6])
	var edge := await _wheel(MOUSE_BUTTON_WHEEL_UP)
	check("pager.return", [edge, _owner(), shelf.start, _idle()],
		[["Workshop/Browse/Next", true], ["Workshop/Browse/Next", true], 0, true])


func _held() -> void:
	await _open("held", 9)
	var gannet = shelf.get_node("Part5")
	var released := []
	gannet.button_up.connect(func(): released.append(gannet.part.get("id", "")))
	_key(KEY_ENTER, true)
	await process_frame
	check("held.down", [gannet.is_pressed(), Input.is_action_pressed("ui_accept")], [true, true])
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check("held.retired", [_rows(), Input.is_key_pressed(KEY_ENTER), released, _idle()], [LAST, true, ["gannet"], true])
	_key(KEY_ENTER, false)
	await process_frame
	check("held.release", [Input.is_action_pressed("ui_accept"), _idle()], [false, true])
	await _wheel(MOUSE_BUTTON_WHEEL_UP)
	_button(first, MOUSE_BUTTON_LEFT, true)
	await process_frame
	check("drag.down", [first.part.id, first.is_pressed()], ["swift_cockpit", true])
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check("drag.retired", [_rows(), Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), _idle()], [LAST, true, true])
	await _move(first, Vector2(26, 0))
	check("drag.motion", [root.gui_is_dragging(), root.gui_get_drag_data()], [false, null])
	_button(first, MOUSE_BUTTON_LEFT, false, Vector2(26, 0))
	await process_frame
	check("drag.release", [Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), _idle()], [false, true])


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	check("phase", Array(OS.get_cmdline_user_args()), ["catalogue_page"])
	await _open("last", 9)
	await _page("last", true, "Part0")
	await _picture()
	await _preview("last", "cormorant")
	await _open("survivor", 4)
	await _page("survivor", true, "Part0")
	await _page("reverse", false, "Part0")
	await _preview("reverse", "swift_cockpit")
	await _controls()
	await _held()
	print("DONE ", count)
	quit(1 if failed else 0)
