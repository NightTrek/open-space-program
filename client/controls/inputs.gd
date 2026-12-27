extends RefCounted
## Shared input styling. Each page owns parsing and validation.
const UI = preload("res://client/program/palette.gd")


static func field(host: Control, id: String, rect: Rect2, hint: String, initial := "", points := 15) -> LineEdit:
	var box := LineEdit.new()
	box.name = id
	box.position = rect.position
	box.size = rect.size
	box.placeholder_text = hint
	box.text = initial
	box.add_theme_constant_override("minimum_character_width", 1)
	box.select_all_on_focus = true
	box.add_theme_font_size_override("font_size", points)
	box.add_theme_color_override("font_color", UI.TEXT)
	box.add_theme_color_override("font_uneditable_color", UI.SUB)
	box.add_theme_color_override("font_placeholder_color", UI.SUB)
	box.add_theme_color_override("selection_color", UI.PRIMARY)
	box.add_theme_color_override("font_selected_color", UI.DARK)
	for key in ["focus", "normal", "read_only"]:
		var shape := UI.focus_ring(UI.DARK) if key == "focus" else UI.box(UI.DARK, 4, UI.RIM)
		shape.content_margin_left = 9
		shape.content_margin_right = 7
		box.add_theme_stylebox_override(key, shape)
	host.add_child(box)
	return box


static func style_popup(popup: PopupMenu) -> void:
	popup.add_theme_font_size_override("font_size", 15)
	popup.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 4, UI.RIM))
	popup.add_theme_stylebox_override("hover", UI.box(UI.ACTION, 3))
	popup.add_theme_color_override("font_color", UI.TEXT)
	popup.add_theme_color_override("font_hover_color", UI.TEXT)


static func picker(host: Control, id: String, rect: Rect2, labels: Array, target: Callable) -> OptionButton:
	var box := OptionButton.new()
	box.name = id
	box.position = rect.position
	box.size = rect.size
	box.fit_to_longest_item = false
	box.clip_text = true
	box.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.add_theme_font_size_override("font_size", 14)
	var popup := box.get_popup()
	style_popup(popup)
	for label in labels:
		box.add_item(label)
	UI.paint(box, UI.EDGE, UI.TEXT)
	box.item_selected.connect(target)
	host.add_child(box)
	return box


## Keep keyboard and directional focus inside the current dialog.
static func focus_order(controls: Array) -> void:
	for i in controls.size():
		var b: Control = controls[i]
		var previous := b.get_path_to(controls[i - 1])
		var next := b.get_path_to(controls[(i + 1) % controls.size()])
		b.focus_previous = previous
		b.focus_next = next
		b.focus_neighbor_top = previous
		b.focus_neighbor_bottom = next
		b.focus_neighbor_left = previous
		b.focus_neighbor_right = next


## Modal pages can reveal or disable parts of the tab order as data
## arrives. Skip unavailable controls without leaking focus to the range.
static func cycle(order: Array[Control], current: Control, backwards: bool) -> void:
	var direction := -1 if backwards else 1
	var start := order.find(current)
	if start < 0 and backwards:
		start = 0
	for i in order.size():
		var field: Control = order[posmod(start + direction * (i + 1), order.size())]
		if not field.is_visible_in_tree() or field.focus_mode == Control.FOCUS_NONE:
			continue
		if field is BaseButton and field.disabled:
			continue
		field.grab_focus()
		return
