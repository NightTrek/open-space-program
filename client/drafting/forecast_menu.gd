extends RefCounted
## Only the workshop frame and navigation belong here. The flight deck
## and the workshop keep using the same motor and stage readings.
const UI = preload("res://client/program/palette.gd")
const Sheet = preload("res://client/drafting/library_menu.gd")
const WIDTH := 504
const LEFT := (1280 - WIDTH) / 2


# Keep the shortcuts local to the visible overflow hint. Closing the sheet
# or moving to a different forecast removes the handler with the hint.
class ScrollHint extends Label:
	var scroll: ScrollContainer
	var pitch: float

	func _unhandled_key_input(event: InputEvent) -> void:
		if not is_visible_in_tree() or not event.pressed or event.get_modifiers_mask():
			return
		var focus := get_viewport().gui_get_focus_owner()
		if focus and not get_parent().is_ancestor_of(focus):
			return
		# Snap to whole rows in either direction, including after a wheel
		# movement or the partial page at the bottom of the list.
		var first := scroll.scroll_vertical / pitch
		var page := floori(scroll.size.y / pitch)
		match event.keycode:
			KEY_PAGEDOWN: scroll.scroll_vertical = roundi((floori(first) + page) * pitch)
			KEY_PAGEUP: scroll.scroll_vertical = roundi((ceili(first) - page) * pitch)
			KEY_HOME: scroll.scroll_vertical = 0
			KEY_END: scroll.scroll_vertical = roundi(scroll.get_v_scroll_bar().max_value)
			_: return
		get_viewport().set_input_as_handled()


static func _rule(desk, y: float) -> void:
	var line := ColorRect.new()
	line.position = Vector2(LEFT, y)
	line.size = Vector2(WIDTH, 1)
	line.color = Color("454c52")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk.add_child(line)
	desk._items.append(line)


static func frame(desk, title: String, height: int) -> Vector2:
	var top := floorf((desk.size.y - height) * 0.5)
	desk._panel.position = Vector2(LEFT - 32, top)
	desk._panel.size = Vector2(WIDTH + 64, height)
	var surface := UI.box(Sheet.FRAME, 12, Color("555d64"))
	surface.shadow_color = Color("05070880")
	surface.shadow_size = 16
	surface.shadow_offset = Vector2(0, 6)
	desk._panel.add_theme_stylebox_override("panel", surface)
	desk._head.position = Vector2(LEFT, top + 14)
	desk._head.size.x = 246
	desk._head.add_theme_font_size_override("font_size", 25)
	desk._head.text = title
	desk._subtitle.position = Vector2(LEFT, top + 56)
	desk._subtitle.size.x = WIDTH
	desk._subtitle.add_theme_color_override("font_color", Sheet.MUTED)
	var back: Button = desk._button("Back", Rect2(LEFT + 250, top + 14, 164, 40),
		"‹   Flight estimates", desk._change.bind("Analysis"))
	Sheet._paint(back, Color.TRANSPARENT, Sheet.LIME)
	var close: Button = desk.get_node("Close")
	close.position = Vector2(LEFT + WIDTH - 82, top + 14)
	close.size = Vector2(82, 40)
	Sheet._paint(close)
	_rule(desk, top + 94)
	return Vector2(LEFT, top + 108)


static func motors(desk, y: float, first: int, total: int) -> void:
	_rule(desk, y - 12)
	var previous: Button = desk._button("PrevPage", Rect2(LEFT, y, 116, 40), "‹   Previous", desk._turn.bind(-1))
	var next: Button = desk._button("NextPage", Rect2(LEFT + WIDTH - 116, y, 116, 40), "Next   ›", desk._turn.bind(1))
	previous.disabled = first == 0
	next.disabled = first + 1 == total
	var count := "%d of %d" % [first + 1, total]
	var page: Label = desk._line(count, Rect2(LEFT + 116, y, WIDTH - 232, 40), Sheet.MUTED, false, 15)
	page.name = "Page"
	page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for button in [previous, next]:
		Sheet._paint(button, Color.TRANSPARENT, Sheet.LIME)
		button.accessibility_description = "Motor " + count + ". " + desk.get_node("FeedCard/Title").text


static func stages(desk, y: float, card: Control, count: int) -> void:
	_rule(desk, y - 12)
	var inspect: Button = desk._button("Feeds", Rect2(LEFT + WIDTH - 226, y, 226, 40),
		"Inspect motors and feeds   ›", desk._change.bind("Feeds"))
	Sheet._paint(inspect, Color.TRANSPARENT, Sheet.LIME)
	var details: Button = card.add_details()
	if details:
		desk._items.append(details)
	var scroll: ScrollContainer = card.get_node("Stages")
	var rows: Control = scroll.get_node("Rows")
	if rows.custom_minimum_size.y <= scroll.size.y:
		return
	var hint := ScrollHint.new()
	hint.name = "ScrollHint"
	hint.scroll = scroll
	hint.pitch = rows.custom_minimum_size.y / count
	hint.position = Vector2(LEFT, y)
	hint.size = Vector2(WIDTH - 234, 40)
	hint.text = "Page Up / Page Down to scroll"
	hint.tooltip_text = "Scroll by stage. Home and End go to the first and last stages."
	hint.mouse_filter = Control.MOUSE_FILTER_PASS
	hint.accessibility_description = hint.tooltip_text
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Sheet.MUTED)
	desk.add_child(hint)
	desk._items.append(hint)
