extends RefCounted
## Presentation only. The overlay still owns focus and dispatches the same
## actions to the builder. Design IDs refer to files, never to examples.
const UI = preload("res://client/program/palette.gd")
const PANEL := Rect2(240, 36, 800, 648)
const LEFT := PANEL.position.x + 32
const WIDTH := PANEL.size.x - 64
const ROW_HEIGHT := 56
const PAGE_SIZE := 5
const FRAME := Color("262a2e")
const MUTED := Color("bac4ca")
const LIME := Color("bcf181")
const AMBER := Color("ffcb62")


static func _paint(button: Button, fill := Color.TRANSPARENT, ink := UI.TEXT) -> void:
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, ink)
	button.add_theme_color_override("font_disabled_color", Color("9ba5ab"))
	button.add_theme_stylebox_override("normal", UI.box(fill, 6))
	button.add_theme_stylebox_override("hover", UI.box(Color("3c4349"), 6))
	button.add_theme_stylebox_override("pressed", UI.box(Color("191c1f"), 6))
	button.add_theme_stylebox_override("disabled", UI.box(Color.TRANSPARENT, 6))
	var ring := UI.box(Color.TRANSPARENT, 6, AMBER)
	ring.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", ring)


static func _name(value: String) -> String:
	# Godot also treats NEL, line separator and paragraph separator as breaks.
	var title := value
	for separator in ["\r", "\n", "\u000b", "\u000c", "\u0085", "\u2028", "\u2029"]:
		title = title.replace(separator, " ")
	title = title.strip_edges()
	return title if title else "Untitled"


static func _rule(desk, y: float) -> void:
	var line := ColorRect.new()
	line.position = Vector2(LEFT, y)
	line.size = Vector2(WIDTH, 1)
	line.color = Color("454c52")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk.add_child(line)
	desk._items.append(line)


static func _saved(desk, i: int, id: int, y: float, id_width: float) -> void:
	var craft: Dictionary = desk.library.files[id]
	var title := _name(craft.name)
	var bay := "Aircraft" if craft.bay == "horizontal" else "Vertical"
	var count: int = craft.parts.size()
	var parts := "%d part%s" % [count, "" if count == 1 else "s"]
	var editing: bool = id == desk.library.current
	var button: Button = desk._button("Open%d" % i, Rect2(LEFT, y, WIDTH, ROW_HEIGHT - 2), "",
		desk._take.bind("recall", id))
	var info := "%s bay   ·   %s" % [bay, parts]
	button.accessibility_name = "Open %s, %02d   /   %s" % [title, id, info] + (", Editing" if editing else "")
	button.tooltip_text = button.accessibility_name
	_paint(button, Color("303f32") if editing else Color.TRANSPARENT)
	var x := id_width + 32
	UI.text(button, Rect2(x, 2, WIDTH - x - 112, 27), title, 18)
	UI.text(button, Rect2(x, 30, WIDTH - x - 112, 22), info, 14, MUTED)
	UI.text(button, Rect2(14, 0, id_width, 54), "%02d" % id, 16, MUTED, true)
	if editing:
		UI.text(button, Rect2(WIDTH - 110, 0, 90, 54), "Editing", 15, LIME, true)
	else:
		UI.text(button, Rect2(WIDTH - 48, 0, 28, 54), "›", 22, MUTED, true)


static func _designs(desk, first: int, y: float) -> void:
	desk._line("My designs", Rect2(LEFT, y, 250, 38), UI.TEXT, false, 19).name = "Saved"
	var copy: Button = desk._button("Duplicate", Rect2(LEFT + WIDTH - 160, y, 160, 38), "Save a new copy",
		desk._take.bind("copy", 0))
	_paint(copy, Color("34462e"), LIME)
	var instructions := "Choose “%s” to add this design to the Library.\n" % copy.text + \
		"Save from the top bar to keep the entire workshop on disk."
	copy.accessibility_name = copy.text
	copy.accessibility_description = instructions
	copy.tooltip_text = instructions
	y += 44
	var keys: Array = desk.library.files.keys()
	if keys.is_empty():
		desk._line("No designs filed yet", Rect2(LEFT, y + 8, WIDTH, 30), UI.TEXT, false, 17).name = "Empty"
		desk._line(instructions, Rect2(LEFT, y + 40, WIDTH, 54), MUTED, false, 15)
		return
	# Reserve the number separately so even an ellipsized name identifies its file.
	var font: Font = desk._head.get_theme_font("font")
	var last_number := "%02d" % (desk.library.next - 1)
	var id_width := ceilf(font.get_string_size(last_number, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) + 2
	for i in mini(PAGE_SIZE, keys.size() - first):
		_saved(desk, i, keys[first + i], y + i * ROW_HEIGHT, id_width)
	if keys.size() > PAGE_SIZE:
		y += PAGE_SIZE * ROW_HEIGHT + 2
		var prev: Button = desk._button("PrevPage", Rect2(LEFT, y, 116, 38), "‹   Previous", desk._turn.bind(-PAGE_SIZE))
		prev.disabled = first == 0
		_paint(prev)
		var text := "%d – %d   of   %d" % [first + 1, mini(first + PAGE_SIZE, keys.size()), keys.size()]
		var page: Label = desk._line(text, Rect2(LEFT + 116, y, WIDTH - 232, 38), MUTED, false, 15)
		page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var next: Button = desk._button("NextPage", Rect2(LEFT + WIDTH - 116, y, 116, 38), "Next   ›", desk._turn.bind(PAGE_SIZE))
		next.disabled = first + PAGE_SIZE >= keys.size()
		_paint(next)


static func _badge(button: Button, key: String) -> void:
	# Original profiles. The name and role also identify each example.
	var ink := MUTED
	button.draw_set_transform(Vector2(1, 10), 0, Vector2(0.55, 0.55))
	if key == "swift":
		button.draw_colored_polygon(PackedVector2Array([Vector2(12, 31), Vector2(18, 19), Vector2(23, 19),
			Vector2(24, 27), Vector2(31, 27), Vector2(26, 10), Vector2(32, 10), Vector2(43, 26),
			Vector2(51, 27), Vector2(59, 31), Vector2(51, 35), Vector2(43, 36), Vector2(32, 52),
			Vector2(26, 52), Vector2(31, 35), Vector2(24, 35), Vector2(23, 43), Vector2(18, 43)]), ink)
		return
	var nose := 15 if key == "dart" else 8
	button.draw_colored_polygon(PackedVector2Array([Vector2(30, nose + 10), Vector2(35, nose),
		Vector2(40, nose + 10), Vector2(40, 43), Vector2(30, 43)]), ink)
	button.draw_rect(Rect2(32, 45, 6, 5), ink)
	if key != "dart":
		button.draw_rect(Rect2(30, 26, 10, 3), FRAME)
		for x in [23, 42]:
			button.draw_rect(Rect2(x, 32, 5, 15), ink)
	if key == "courier":
		button.draw_rect(Rect2(26, 15, 18, 8), AMBER)


static func _create(desk, y: float) -> void:
	_rule(desk, y)
	desk._line("New design", Rect2(LEFT, y + 9, 108, 38), MUTED)
	var x := LEFT + 112
	_paint(desk._button("BlankRocket", Rect2(x, y + 9, 144, 38), "+  New rocket", desk._take.bind("blank", "vertical")))
	_paint(desk._button("BlankPlane", Rect2(x + 148, y + 9, 144, 38), "+  New plane", desk._take.bind("blank", "horizontal")))
	y += 52
	desk._line("Examples", Rect2(LEFT, y, 108, 54), MUTED).name = "Examples"
	var examples := {"dart": "Test rocket", "spire": "Two-stage rocket", "swift": "Research jet", "courier": "Skein return"}
	for key: String in examples:
		var width := 180 if key == "spire" else 148
		var button: Button = desk._button(key.capitalize(), Rect2(x, y, width, 54), "", desk._take.bind("example", key))
		_paint(button)
		button.accessibility_name = "Start from %s example, %s" % [key.capitalize(), examples[key]]
		button.tooltip_text = button.accessibility_name
		button.draw.connect(_badge.bind(button, key))
		UI.text(button, Rect2(38, 4, width - 42, 24), key.capitalize(), 16)
		UI.text(button, Rect2(38, 28, width - 42, 22), examples[key], 14, MUTED)
		x += width


static func _recovery(desk, y: float) -> void:
	_rule(desk, y)
	var warning := "Replace the entire workshop, including all flights, with the prior save."
	desk._line(warning, Rect2(LEFT, y + 12, 550, 40), MUTED, false, 14)
	var backup: Button = desk._button("Backup", Rect2(LEFT + WIDTH - 150, y + 12, 150, 40), "Load prior save",
		desk._take.bind("backup", 0))
	_paint(backup, Color.TRANSPARENT, AMBER)
	backup.accessibility_name = backup.text + ". " + warning
	backup.tooltip_text = warning


static func populate(desk, first: int) -> void:
	var library = desk.library
	# Keep both page controls stationary when turning to a shorter final page.
	var count: int = library.files.size()
	var trim := (PAGE_SIZE - clampi(count, 2, PAGE_SIZE)) * ROW_HEIGHT
	if count <= PAGE_SIZE:
		trim += 48
	var top := PANEL.position.y + trim * 0.5
	desk._shade.color = Color("090c10ac")
	desk._panel.position.y = top
	desk._panel.size.y = PANEL.size.y - trim
	var sheet := UI.box(FRAME, 12, Color("555d64"))
	sheet.shadow_color = Color("05070880")
	sheet.shadow_size = 16
	sheet.shadow_offset = Vector2(0, 6)
	desk._panel.add_theme_stylebox_override("panel", sheet)
	var state := "Unfiled"
	if library.current:
		state = "Editing %02d" % library.current
		if library.dirty():
			state += "   ·   Unsaved changes"
	desk._head.text = "Design library"
	desk._head.position = Vector2(LEFT, top + 10)
	desk._head.add_theme_font_size_override("font_size", 25)
	desk._subtitle.text = state + "   /   " + _name(library.bench.title)
	desk._subtitle.position = Vector2(LEFT, top + 48)
	desk._subtitle.add_theme_color_override("font_color", LIME)
	var assemblies: Button = desk._button("Assemblies", Rect2(LEFT + WIDTH - 204, top + 23, 114, 40), "Assemblies",
		desk._take.bind("assemblies", 0))
	_paint(assemblies)
	assemblies.tooltip_text = "Save a group of parts or place a saved assembly."
	var close: Button = desk.get_node("Close")
	close.position = Vector2(LEFT + WIDTH - 82, top + 23)
	close.size = Vector2(82, 40)
	_paint(close)
	_rule(desk, top + 84)
	_designs(desk, first, top + 92)
	var bottom := top + PANEL.size.y - trim
	_create(desk, bottom - 182)
	_recovery(desk, bottom - 65)
