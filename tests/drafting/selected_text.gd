extends "res://tests/drafting/menu_style.gd"
## Sample the selected text in three real fields and preserve native editing.
const SHELF := "Workshop/Assemblies/"
const DEPART := "Range/Departure/"


func _key(code: Key, shortcut := false, unicode := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = shortcut and not OS.has_feature("macos")
		event.meta_pressed = shortcut and OS.has_feature("macos")
		event.unicode = unicode
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _type(copy: String) -> void:
	for letter in copy:
		await _key(letter.to_upper().unicode_at(0), false, letter.unicode_at(0))


func _click_field(field: LineEdit) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = field.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _pixels(tag: String, field: LineEdit) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var file := "selected_" + tag + ".png"
	check(tag + ".png", frame.save_png("res://reports/" + file), OK)
	# All three strings fit without scrolling. Exclude the caret at either
	# edge and sample the centre of the text band, away from the focus ring.
	var rect := Rect2i(field.get_global_rect())
	var left := rect.position.x + roundi(field.get_theme_stylebox("normal").content_margin_left)
	var font := field.get_theme_font("font")
	var width := floori(font.get_string_size(field.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		field.get_theme_font_size("font_size")).x)
	var y := rect.get_center().y
	var paper := frame.get_pixel(rect.end.x - 40, y)
	var pixels := {}
	var mark := paper
	var peak := 0
	for x in range(left + 2, left + width - 2):
		for row in range(y - 7, y + 7):
			var color := frame.get_pixel(x, row)
			pixels[color] = pixels.get(color, 0) + 1
			if pixels[color] > peak:
				peak = pixels[color]
				mark = color
	# The most common colour is the highlight. Count the glyph interiors
	# independently so that a single pixel or caret cannot pass this test.
	var ink := mark
	var cores := 0
	for color in pixels:
		if _contrast(color, mark) >= 4.5:
			cores += pixels[color]
		if _contrast(color, mark) > _contrast(ink, mark):
			ink = color
	print("SELECTION ", tag, " ", ink.to_html(), " on ", mark.to_html(),
		" over ", paper.to_html(), "  ratios ", _contrast(ink, mark), " ", _contrast(mark, paper))
	check(tag + ".pixels_text", cores >= 4, true)
	check(tag + ".pixels_mark", peak > (width - 4) * 14 / 3.0 and _contrast(mark, paper) >= 3.0, true)


func _selection(tag: String, field: LineEdit, text: String) -> void:
	check(tag + ".selected", [field.is_visible_in_tree(), field.has_focus(), field.editable,
		field.select_all_on_focus, field.text, field.get_selected_text()], [true, true, true, true, text, text])
	var ring := field.get_theme_stylebox("focus") as StyleBoxFlat
	var paper: Color = field.get_theme_stylebox("normal").bg_color.blend(ring.bg_color)
	var mark := paper.blend(field.get_theme_color("selection_color"))
	var ink := field.get_theme_color("font_selected_color")
	check(tag + ".selected_text", _contrast(ink, mark) >= 4.5, true)
	check(tag + ".selection", _contrast(mark, paper) >= 3.0, true)
	check(tag + ".focus", ring.border_width_top >= 2 and ring.border_color == UI.FOCUS and
		_contrast(ring.border_color, paper) >= 3.0, true)
	check(tag + ".plain", _contrast(field.get_theme_color("font_color"), paper) >= 4.5 and
		_contrast(field.get_theme_color("font_placeholder_color"), paper) >= 4.5, true)
	if DisplayServer.get_name() != "headless":
		await _pixels(tag, field)


func _assemblies() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await click("Workshop/Files")
	await click("Workshop/Overlay/Assemblies")
	var title: LineEdit = app.get_node(SHELF + "Name")
	var search: LineEdit = app.get_node(SHELF + "Search")
	await _selection("name", title, "Cask")
	await _type("test")
	check("name.replaced", title.text, "test")
	await _key(KEY_F, true)
	await _type("tank")
	await _key(KEY_F, true)
	await _selection("search", search, "tank")
	await _type("pod")
	check("search.replaced", search.text, "pod")
	await press(KEY_ESCAPE)
	check("search.escape", not search.is_visible_in_tree() and app.get_node("Workshop/Files").has_focus(), true)
	check("assembly.unchanged", app.session.snapshot() == before and app.session.library.assembly_index().is_empty(), true)


func _height() -> void:
	await click("Workshop/Fly")
	await press(KEY_H)
	var field: LineEdit = app.get_node(DEPART + "Height")
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await _click_field(field)
	await _key(KEY_A, true)
	await _selection("height", field, "150")
	await _type("155")
	check("height.replaced", field.text, "155")
	await press(KEY_ESCAPE)
	check("height.escape", field.is_visible_in_tree() and not field.has_focus() and field.text == "155", true)
	check("height.unchanged", app.session.snapshot() == before, true)
	await click(DEPART + "Guide")
	check("height.locked", not field.editable and app.session.line.computer().active(), true)
	var armed: Dictionary = app.session.snapshot().duplicate(true)
	var target := field.text
	await _click_field(field)
	await _key(KEY_A, true)
	await _type("9")
	check("height.protected", not field.editable and field.text == target and target.to_float() == 155.0, true)
	check("height.paused", app.session.snapshot() == armed and app.session.line.clock_s == 0.0
		and app.panels.Range.rate == 0.0, true)


func run() -> void:
	# Match logical field bounds to image pixels on a scaled desktop.
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://selected-text.json"
	root.add_child(app)
	await process_frame
	await _assemblies()
	await _height()
	check("no_save", not FileAccess.file_exists(app.slot + ".workshop"), true)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
