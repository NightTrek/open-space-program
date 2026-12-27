extends ScrollContainer
## The next stage is closest to the command button. Later hardware stacks
## upwards and scrolls, with every fitted identity in the description.
const Sequence = preload("res://client/sandbox/flight_stages/sequence.gd")
const UI = preload("res://client/program/palette.gd")
const ACCENT := Color("ffca60")
const METAL := Color("b6c4ce")
const GLASS := Color("101c23ef")
const BOTTOM := 690.0
const LIMIT := 494.0
var _rows := Control.new()
var _stamp := []
var _pending := []
var _show_keys := false
var next_action := ""


func _ready() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	vertical_scroll_mode = SCROLL_MODE_AUTO
	_rows.mouse_filter = MOUSE_FILTER_IGNORE
	_rows.draw.connect(_paint)
	add_child(_rows)


func present(craft, stage: Button, locked: bool) -> void:
	var s: Dictionary = craft.state
	stage.disabled = locked or s.stage < 0
	var stamp := [s.stage, locked]
	for p in s.parts:
		stamp.append([p.id, p.parent, p.part_id, p.enabled, p.stage, p.lit, p.released])
	# Space fires the selected button. Show this only while it has
	# keyboard or controller focus, without rebuilding the scroll list.
	var focused := stage.has_focus() and not stage.disabled
	var changed := stamp != _stamp
	if changed or focused != _show_keys:
		_show_keys = focused
		var command := "Stage %02d" % s.stage if s.stage >= 0 else "Stages complete"
		stage.add_theme_font_size_override("font_size", 14 if focused else 18)
		stage.text = command + "\nEnter or Space" if focused else command
	if not changed:
		return
	_stamp = stamp
	_pending = Sequence.groups(craft)
	next_action = _next_action(locked)
	stage.tooltip_text = "No more engines or separators to activate."
	visible = not _pending.is_empty()
	if _pending.is_empty():
		stage.accessibility_description = stage.tooltip_text
		tooltip_text = ""
		accessibility_description = ""
		return
	var height := 0.0
	for group in _pending:
		height += _height(group)
	var descriptions := PackedStringArray()
	for group in _pending:
		var lines := PackedStringArray()
		for event in group.events:
			lines.append("%s %s  #%d" % ["Release" if event.release else "Light", event.name, event.id])
		descriptions.append("Stage %02d   ·   " % group.stage + ", ".join(lines))
	stage.tooltip_text = "Release the docking joint in Flights first." if locked else descriptions[0] + "   ·   Enter"
	stage.accessibility_description = stage.tooltip_text
	if not locked:
		stage.accessibility_description += ". When focused, Space also stages. Esc clears focus."
	tooltip_text = "\n".join(descriptions)
	accessibility_description = tooltip_text
	_rows.custom_minimum_size = Vector2(168, height)
	position = Vector2(10, BOTTOM - minf(height, LIMIT))
	size = Vector2(194, minf(height, LIMIT))
	_rows.queue_redraw()
	set_deferred("scroll_vertical", ceili(height))


func _next_action(locked: bool) -> String:
	if locked:
		return "Staging locked"
	if _pending.is_empty():
		return "Stages complete"
	# Sequence groups put all ignitions before any releases.
	var events: Array = _pending[0].events
	var action := "Ignite"
	if events.back().release:
		action = "Release" if events.front().release else "Ignite + release"
	return "Next %02d   %s" % [_pending[0].stage, action]


func ignition_first() -> bool:
	return not _pending.is_empty() and not _pending[0].events.any(func(event): return event.release)


func _height(group: Dictionary) -> float:
	return 16.0 + group.events.size() * 25.0


func _paint() -> void:
	var y := _rows.size.y
	var font := get_theme_default_font()
	for i in _pending.size():
		var group: Dictionary = _pending[i]
		var h := _height(group)
		y -= h
		var metal := ACCENT if i == 0 else METAL
		_rows.draw_style_box(UI.box(GLASS, 9, metal if i == 0 else Color("52616b")), Rect2(0, y, 166, h - 5))
		_rows.draw_string(font, Vector2(8, y + 24), "%02d" % group.stage, HORIZONTAL_ALIGNMENT_CENTER, 30, 16, metal)
		_rows.draw_line(Vector2(42, y + 6), Vector2(42, y + h - 11), Color("4c5b68"))
		var at := y + 18
		for event in group.events:
			_glyph(Vector2(59, at), event.release, metal)
			_rows.draw_string(font, Vector2(74, at + 5), event.name, HORIZONTAL_ALIGNMENT_LEFT, 88, 14, Color("f5f6f8"))
			at += 25


func _glyph(at: Vector2, joint: bool, tint: Color) -> void:
	_rows.draw_set_transform(at)
	if joint:
		for dy in [-5, 2]:
			_rows.draw_rect(Rect2(-8, dy, 16, 3), tint)
		_rows.draw_line(Vector2(0, -8), Vector2(0, -5), tint, 2)
		_rows.draw_line(Vector2(0, 5), Vector2(0, 8), tint, 2)
	else:
		_rows.draw_rect(Rect2(-4, -8, 8, 4), tint)
		_rows.draw_colored_polygon(PackedVector2Array([Vector2(-3, -2), Vector2(3, -2),
			Vector2(7, 6), Vector2(-7, 6)]), tint)
	_rows.draw_set_transform(Vector2.ZERO)
