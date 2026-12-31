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
var _stage_action := ""
var _takeover := ""
var next_action := ""


func _ready() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	vertical_scroll_mode = SCROLL_MODE_AUTO
	_rows.mouse_filter = MOUSE_FILTER_IGNORE
	_rows.draw.connect(_paint)
	add_child(_rows)


# Player-assigned orders can be much wider than the stock two digits.
# Prefer a second line before reducing the size of the number.
static func fit_points(face: Font, copy: String, span: float, points: int) -> int:
	while points > 1 and face.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > span:
		points -= 1
	return points


static func command(button: Button, order: int, focused: bool, detail := false) -> void:
	var face := button.get_theme_font("font")
	var span := 201.0 if detail else 158.0
	var digits := str(order) if detail else "%02d" % order
	var title := "Stage " + digits if order >= 0 else "Stages complete"
	var points := 14 if focused else 18
	var copy := title
	if focused:
		var single := title + "   ·   Enter or Space"
		if detail and fit_points(face, single, span, points) == points:
			copy = single
		else:
			copy = title + "\nEnter or Space"
	points = fit_points(face, title, span, points)
	if points < 13:
		copy = digits + "\nStage · Enter or Space" if focused else "Stage\n" + digits
		points = fit_points(face, digits, span, 13)
	# The detailed panel has less headroom than the exterior button.
	# Keep both lines inside the focus ring with the active font.
	while points > 1 and face.get_multiline_string_size(copy, HORIZONTAL_ALIGNMENT_CENTER, -1, points).y > button.size.y - 4:
		points -= 1
	button.add_theme_font_size_override("font_size", points)
	button.text = copy


func present(craft, stage: Button, locked: bool, takeover: String) -> void:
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
		command(stage, s.stage, focused)
	if changed:
		_stamp = stamp
		_groups(craft, locked)
	# A change of pilot should not reset the player’s scroll position.
	if changed or takeover != _takeover:
		_takeover = takeover
		stage.tooltip_text = _stage_action
		stage.accessibility_description = _stage_action
		if not stage.disabled:
			stage.tooltip_text += takeover
			stage.accessibility_description = stage.tooltip_text.trim_suffix(".") + ". When focused, Space also stages. Esc clears focus."


func _groups(craft, locked: bool) -> void:
	_pending = Sequence.groups(craft)
	next_action = _next_action(locked)
	_stage_action = "No more engines or separators to activate."
	visible = not _pending.is_empty()
	if _pending.is_empty():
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
	_stage_action = "Release the docking joint in Flights first." if locked else descriptions[0] + "   ·   Enter"
	tooltip_text = "\n".join(descriptions)
	accessibility_description = tooltip_text
	_rows.custom_minimum_size = Vector2(168, height)
	position = Vector2(10, BOTTOM - minf(height, LIMIT))
	size = Vector2(194, minf(height, LIMIT))
	_rows.queue_redraw()
	set_deferred("scroll_vertical", ceili(height))


# The rail lists each ignition before any releases in this stage.
func stage_summary() -> String:
	if _pending.is_empty():
		return _stage_action
	var events: Array = _pending[0].events
	var releases := 0
	for event in events:
		if event.release:
			releases += 1
	var lights := events.size() - releases
	var actions := PackedStringArray()
	if lights:
		actions.append("Light 1 motor" if lights == 1 else "Light %d motors" % lights)
	if releases:
		actions.append("Release 1 separator" if releases == 1 else "Release %d separators" % releases)
	return "Stage %02d   ·   %s   ·   Enter" % [_pending[0].stage, ", ".join(actions)] + _takeover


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


func _separate_number(group: Dictionary) -> bool:
	var face := get_theme_default_font()
	return face.get_string_size("%02d" % group.stage, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > 30.0


func _height(group: Dictionary) -> float:
	return 16.0 + group.events.size() * 25.0 + (24.0 if _separate_number(group) else 0.0)


func _paint() -> void:
	var y := _rows.size.y
	var font := get_theme_default_font()
	for i in _pending.size():
		var group: Dictionary = _pending[i]
		var h := _height(group)
		y -= h
		var metal := ACCENT if i == 0 else METAL
		_rows.draw_style_box(UI.box(GLASS, 9, metal if i == 0 else Color("52616b")), Rect2(0, y, 166, h - 5))
		var digits := "%02d" % group.stage
		var at := y + 18
		var x := 59.0
		if _separate_number(group):
			var points := fit_points(font, digits, 150, 16)
			_rows.draw_string(font, Vector2(8, y + 22), digits, HORIZONTAL_ALIGNMENT_CENTER, 150, points, metal)
			_rows.draw_line(Vector2(8, y + 29), Vector2(158, y + 29), Color("4c5b68"))
			at += 24
			x = 22
		else:
			_rows.draw_string(font, Vector2(8, y + 24), digits, HORIZONTAL_ALIGNMENT_CENTER, 30, 16, metal)
			_rows.draw_line(Vector2(42, y + 6), Vector2(42, y + h - 11), Color("4c5b68"))
		for event in group.events:
			_glyph(Vector2(x, at), event.release, metal)
			_rows.draw_string(font, Vector2(x + 15, at + 5), event.name, HORIZONTAL_ALIGNMENT_LEFT, 147 - x, 14, Color("f5f6f8"))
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
