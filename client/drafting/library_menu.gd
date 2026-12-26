extends RefCounted
## Presentation only. The overlay still owns focus and dispatches the same
## actions to the builder. Design IDs refer to files, never to examples.
const UI = preload("res://client/program/palette.gd")
const PANEL := Rect2(140, 40, 1000, 638)
const ROW := Color("444b51")
const FRAME := Color("292e33")
const LIME := Color("bcf181")
const AMBER := Color("ffca64")
const PAPER := Color("dee5e8")


static func _paint(button: Button, fill := ROW, ink := UI.TEXT) -> void:
	UI.paint(button, fill, ink)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state) as StyleBoxFlat
		style.set_corner_radius_all(4)
		style.border_color = style.bg_color.lightened(0.20) if state != "pressed" else UI.DARK
		style.border_width_top = 1
		style.shadow_color = Color("101214a0")
		style.shadow_size = 1
		style.shadow_offset = Vector2(0, 1)
	var ring := UI.box(Color.TRANSPARENT, 4, AMBER)
	ring.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", ring)


static func _name(value: String) -> String:
	# Godot also treats NEL, line separator and paragraph separator as breaks.
	var title := value
	for separator in ["\r", "\n", "\u000b", "\u000c", "\u0085", "\u2028", "\u2029"]:
		title = title.replace(separator, " ")
	title = title.strip_edges()
	return title if title else "Untitled"


static func _rule(desk, rect: Rect2) -> void:
	var line := ColorRect.new()
	line.position = rect.position
	line.size = rect.size
	line.color = Color("586168")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk.add_child(line)
	desk._items.append(line)


static func _saved(desk, i: int, id: int, craft: Dictionary) -> void:
	var title := _name(craft.name)
	var bay := "Aircraft" if craft.bay == "horizontal" else "Vertical"
	var count: int = craft.parts.size()
	var parts := "%d part%s" % [count, "" if count == 1 else "s"]
	var editing: bool = id == desk.library.current
	var button: Button = desk._button("Open%d" % i, Rect2(166, 184 + 68 * i, 528, 62), "",
		desk._take.bind("recall", id))
	var info := "%02d   /   %s bay   ·   %s" % [id, bay, parts]
	button.accessibility_name = "Open %s, %s" % [title, info] + (", Editing" if editing else "")
	button.tooltip_text = button.accessibility_name
	_paint(button, Color("394f35") if editing else ROW)
	UI.text(button, Rect2(16, 5, 394, 27), title, 18)
	UI.text(button, Rect2(16, 32, 494, 23), info, 14, PAPER)
	if editing:
		UI.text(button, Rect2(420, 6, 90, 25), "Editing", 15, LIME, true)


static func _designs(desk, first: int) -> void:
	desk._line("My designs", Rect2(166, 135, 250, 36), UI.TEXT, false, 20).name = "Saved"
	var copy: Button = desk._button("Duplicate", Rect2(530, 134, 164, 38), "Save a new copy",
		desk._take.bind("copy", 0), true)
	_paint(copy, Color("426022"))
	copy.tooltip_text = "Keep a separate design in this workshop. Use Save to keep the workshop on disk."
	var keys: Array = desk.library.files.keys()
	if keys.is_empty():
		desk._line("No designs filed yet", Rect2(166, 206, 500, 33), UI.TEXT, false, 18).name = "Empty"
		desk._line("Choose Save a new copy to keep this craft here.\nUse Save in the workshop to keep it between visits.",
			Rect2(166, 244, 514, 66), UI.SUB)
		return
	for i in mini(5, keys.size() - first):
		var id: int = keys[first + i]
		_saved(desk, i, id, desk.library.files[id])
	if keys.size() > 5:
		desk._button("PrevPage", Rect2(166, 532, 120, 38), "‹   Previous", desk._turn.bind(-5)).disabled = first == 0
		var text := "%d – %d   of   %d" % [first + 1, mini(first + 5, keys.size()), keys.size()]
		var page: Label = desk._line(text, Rect2(288, 532, 284, 38), UI.SUB)
		page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desk._button("NextPage", Rect2(574, 532, 120, 38), "Next   ›", desk._turn.bind(5)).disabled = first + 5 >= keys.size()


static func _badge(button: Button, key: String) -> void:
	# Original side profiles. The name and role also identify each example.
	var ink := LIME
	if key == "swift":
		button.draw_colored_polygon(PackedVector2Array([Vector2(12, 31), Vector2(18, 19), Vector2(23, 19),
			Vector2(24, 27), Vector2(31, 27), Vector2(26, 10), Vector2(32, 10), Vector2(43, 26),
			Vector2(51, 27), Vector2(59, 31), Vector2(51, 35), Vector2(43, 36), Vector2(32, 52),
			Vector2(26, 52), Vector2(31, 35), Vector2(24, 35), Vector2(23, 43), Vector2(18, 43)]), ink)
		return
	var nose := 15 if key == "dart" else 8
	button.draw_colored_polygon(PackedVector2Array([Vector2(30, nose + 10), Vector2(35, nose),
		Vector2(40, nose + 10), Vector2(40, 43), Vector2(30, 43)]), ink)
	button.draw_rect(Rect2(32, 45, 6, 5), PAPER)
	if key != "dart":
		button.draw_rect(Rect2(30, 26, 10, 3), ROW)
		for x in [23, 42]:
			button.draw_rect(Rect2(x, 32, 5, 15), PAPER)
	if key == "courier":
		button.draw_rect(Rect2(26, 15, 18, 8), AMBER)


static func _create(desk) -> void:
	desk._line("New design", Rect2(746, 135, 368, 36), UI.TEXT, false, 20)
	desk._button("BlankRocket", Rect2(746, 184, 178, 46), "+  New rocket", desk._take.bind("blank", "vertical"))
	desk._button("BlankPlane", Rect2(936, 184, 178, 46), "+  New plane", desk._take.bind("blank", "horizontal"))
	desk._line("Start from an example", Rect2(746, 248, 368, 36), UI.TEXT, false, 20).name = "Examples"
	var examples := {"dart": "Test rocket", "spire": "Two-stage rocket", "swift": "Research jet", "courier": "Skein return"}
	var y := 296
	for key: String in examples:
		var button: Button = desk._button(key.capitalize(), Rect2(746, y, 368, 62), "", desk._take.bind("example", key))
		_paint(button, ROW)
		button.accessibility_name = "Start from %s example, %s" % [key.capitalize(), examples[key]]
		button.tooltip_text = button.accessibility_name
		button.draw.connect(_badge.bind(button, key))
		UI.text(button, Rect2(75, 5, 265, 27), key.capitalize(), 18)
		UI.text(button, Rect2(75, 32, 265, 23), examples[key], 14, PAPER)
		y += 70


static func populate(desk, first: int) -> void:
	var library = desk.library
	var state := "Unfiled"
	if library.current:
		state = "Editing %02d" % library.current
		if library.dirty():
			state += "   ·   Unsaved changes"
	desk._head.text = "Design library"
	desk._subtitle.text = state + "   /   " + _name(library.bench.title)
	var assemblies: Button = desk._button("Assemblies", Rect2(770, 63, 154, 40), "Assemblies",
		desk._take.bind("assemblies", 0))
	assemblies.tooltip_text = "Save a group of parts or place a saved assembly."
	var close: Button = desk.get_node("Close")
	close.position = Vector2(936, 63)
	close.size = Vector2(178, 40)
	desk._panel.add_theme_stylebox_override("panel", UI.box(FRAME, 7, Color("778087")))
	desk._subtitle.add_theme_color_override("font_color", LIME)
	_rule(desk, Rect2(166, 123, 948, 1))
	_rule(desk, Rect2(719, 138, 1, 432))
	_designs(desk, first)
	_create(desk)
	_rule(desk, Rect2(166, 588, 948, 1))
	desk._line("Recover the entire workshop, including all flights.", Rect2(166, 609, 685, 42), PAPER)
	var backup: Button = desk._button("Backup", Rect2(914, 609, 200, 42), "Load prior save", desk._take.bind("backup", 0))
	_paint(backup, Color("513e27"), AMBER)
	for button in [close, assemblies, desk.get_node("BlankRocket"), desk.get_node("BlankPlane"),
			desk.get_node_or_null("PrevPage"), desk.get_node_or_null("NextPage")]:
		if button:
			_paint(button)
	backup.tooltip_text = "Replace the workshop and all flights with the previous checkpoint."
