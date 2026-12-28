extends "res://tests/astrodynamics/atlas_selection.gd"
## Follow the flight and keyboard picker from atlas_selection. A complete
## value in a LineEdit can still lose its last digit on the screen.


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("fields." + id, actual, expected)


func inspect(tag: String) -> void:
	await super.inspect("atlas_time_" + tag.trim_prefix("atlas_pick_"))


func _content(edit: LineEdit) -> Rect2:
	var area := Rect2(Vector2.ZERO, edit.size)
	var styles := ["normal"]
	if edit.has_focus():
		styles.append("focus")
	for key in styles:
		var style := edit.get_theme_stylebox(key)
		area = area.intersection(Rect2(style.get_offset(), edit.size - style.get_minimum_size()))
	var icon := edit.right_icon
	if edit.clear_button_enabled and not edit.text.is_empty():
		icon = edit.get_theme_icon("clear")
	if icon:
		area.size.x -= icon.get_width()
	var visible := edit.get_global_transform_with_canvas() * area
	var parent := edit.get_parent()
	while parent:
		if parent is Control and parent.clip_contents:
			visible = visible.intersection(parent.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, parent.size))
		parent = parent.get_parent()
	return visible.intersection(root.get_visible_rect())


func _measure(edit: LineEdit, text: String) -> Vector2:
	var font := edit.get_theme_font("font")
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, edit.get_theme_font_size("font_size"))


func _fits(edit: LineEdit) -> bool:
	var available := _content(edit).size
	var needed := _measure(edit, edit.text)
	if edit.has_focus():
		needed.x += edit.get_theme_constant("caret_width")
	return edit.is_visible_in_tree() and edit.editable and edit.get_theme_font_size("font_size") >= 15 \
		and edit.get_scroll_offset() == 0.0 \
		and needed.x <= available.x and needed.y <= available.y


# Sample inside the first or last digit cell, away from the preceding digit
# and the field rim. A single bright column could just be the caret.
func _digit(frame: Image, edit: LineEdit, last: bool) -> bool:
	var area := _content(edit)
	var width := _measure(edit, edit.text).x
	var origin := area.position.x
	if edit.alignment == HORIZONTAL_ALIGNMENT_CENTER:
		origin = area.get_center().x - width * 0.5
	elif edit.alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		origin = area.end.x - width
	var boundary := origin + _measure(edit, edit.text.left(-1 if last else 1)).x
	var start := maxf(area.position.x, (boundary if last else origin) + 1.0)
	var end := minf(area.end.x, origin + width if last else boundary)
	var columns := 0
	for x in range(ceili(start), floori(end)):
		for y in range(ceili(area.position.y) + 2, floori(area.end.y) - 2):
			var pixel := frame.get_pixel(x, y)
			if mini(pixel.r8, mini(pixel.g8, pixel.b8)) >= 128:
				columns += 1
				break
	return columns >= 3


func _observe(tag: String, edit: LineEdit, text: String, caret := -1) -> void:
	check(tag + ".reading", edit.text, text)
	check(tag + ".cursor", not edit.has_focus() if caret < 0 else
		edit.has_focus() and not edit.has_selection() and edit.caret_column == caret, true)
	check(tag + ".fit", _fits(edit), true)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		# With a moving caret check the opposite end of the value.
		check(tag + ".ink", frame.get_size() == Vector2i(1280, 800)
			and (caret == 0 or _digit(frame, edit, false))
			and (caret == text.length() or _digit(frame, edit, true)), true)


func _exercise(tag: String, id: String, seconds: float) -> void:
	var edit: LineEdit = atlas.console.get_node(id)
	var text := String.num(seconds, 4)
	await _observe(tag + ".idle", edit, text)
	await type_digits(PANEL + id, "")
	check(tag + ".click", root.gui_get_focus_owner() == edit, true)
	if not edit.has_focus():
		return
	await press(KEY_HOME)
	await _observe(tag + ".home", edit, text, 0)
	await press(KEY_END)
	await _observe(tag + ".end", edit, text, text.length())
	_type(KEY_A, true)
	await process_frame
	check(tag + ".select", edit.get_selected_text(), text)
	_type(KEY_5)
	await process_frame
	check(tag + ".edit", edit.has_focus() and edit.text == "5", true)
	await press(KEY_ESCAPE)
	check(tag + ".cancel", not edit.has_focus() and edit.text == text and deck.pages.current == atlas, true)


func _timeline_fits() -> bool:
	var occupied: Array[Rect2] = []
	for id in ["Time", "Now", "Span", "Advance", "Play"]:
		var item: Control = atlas.console.get_node(id)
		var rect := item.get_global_rect()
		if not item.is_visible_in_tree() or not root.get_visible_rect().encloses(rect):
			return false
		for previous in occupied:
			if previous.intersects(rect):
				return false
		occupied.append(rect)
	return true


func _review_fields(tag: String) -> void:
	var delay: float = atlas.cursor_s
	var span: float = atlas.span_s
	var pilot: Dictionary = line.computer().snapshot().duplicate(true)
	await _exercise(tag + ".delay", "Time", delay)
	await _exercise(tag + ".span", "Span", span)
	check(tag + ".restored", atlas.pinned and atlas.cursor_s == delay and atlas.span_s == span
		and atlas.solution == offer and line.computer().snapshot() == pilot, true)
	_passive(tag + ".after")


func _journey() -> void:
	await _parking()
	if failed or not await _chart("local"):
		return
	if not await _replace("inspect", PANEL + "Time", "123"):
		return
	await press(KEY_ENTER)
	check("local.pin", [atlas.pinned, atlas.cursor_s, atlas.primary], [true, 123.0, "vela"])
	await _review_fields("local")
	await click(PANEL + "Now")
	check("local.now", [atlas.pinned, atlas.cursor_s], [false, 0.0])
	await press(KEY_ESCAPE)
	await _find_orra()
	if failed:
		return
	for i in BURNS.size():
		if not await _choose(i):
			return
		await _review_fields(BURNS[i].to_lower())
	check("capture.separate", _timeline_fits(), true)
	check("capture.lengths", [String.num(atlas.cursor_s, 4).length(), String.num(atlas.span_s, 4).length()], [13, 13])
	await click(PANEL + "Now")
	check("reset", not atlas.pinned and atlas.cursor_s == 0.0 and _neutral()
		and atlas.solution == offer and choices == rows, true)
	_passive("reset")
