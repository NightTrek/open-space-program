extends RefCounted
## This reading belongs to one open estimate. Back from a forecast restores
## the same rows, warning and disclosure without writing to the review data.
const Sheet = preload("res://client/drafting/library_menu.gd")
const UI = preload("res://client/program/palette.gd")
const Row = preload("res://client/drafting/part_row.gd")
const Sites = preload("res://client/drafting/sites.gd")
const LEFT := Sheet.LEFT
const WIDTH := Sheet.WIDTH
const ROWS := 3
const MORE_HEIGHT := 72
var _first := 0
var _expanded := false
var _warning := 0
var _focus := "Close"


func _turn(desk, offset: int) -> void:
	_first += offset
	_focus = "NextPage" if offset > 0 else "PrevPage"
	desk._refresh()


func _toggle(desk) -> void:
	_expanded = not _expanded
	_focus = "Geometry"
	desk._refresh()


func _next_warning(desk) -> void:
	_warning = (_warning + 1) % desk.record.problems.size()
	_focus = "NextWarning"
	desk._refresh()


func _open(desk, mode: String) -> void:
	_focus = mode
	desk._change(mode)


func _frame(desk, y: float, height: float) -> void:
	desk._panel.position = Vector2(Sheet.PANEL.position.x, y)
	desk._panel.size = Vector2(Sheet.PANEL.size.x, height)
	var surface := UI.box(Sheet.FRAME, 12, Color("555d64"))
	surface.shadow_color = Color("05070880")
	surface.shadow_size = 16
	surface.shadow_offset = Vector2(0, 6)
	desk._panel.add_theme_stylebox_override("panel", surface)
	desk._head.position = Vector2(LEFT, y + 10)
	desk._head.add_theme_font_size_override("font_size", 25)
	desk._head.text = "Flight estimates"
	var site: Dictionary = desk.site
	desk._subtitle.text = "%s   /   %s   ·   %s   ·   %s" % [site.label, Sites.gravity(site),
		Sites.pressure(site), Sites.density(site)] if site else "Full thrust at deck pressure   /   fixed geometry"
	desk._subtitle.position = Vector2(LEFT, y + 48)
	desk._subtitle.size.x = WIDTH - 100
	desk._subtitle.add_theme_color_override("font_color", Sheet.MUTED)
	var close: Button = desk.get_node("Close")
	close.position = Vector2(LEFT + WIDTH - 82, y + 20)
	close.size = Vector2(82, 40)
	Sheet._paint(close)
	Sheet._rule(desk, y + 89)


func _metric(desk, x: float, y: float, id: String, title: String, value: String, points: int, ink := UI.TEXT) -> String:
	desk._line(title, Rect2(x, y, 234, 23), Sheet.MUTED, false, 14)
	var amount: Label = desk._line(value, Rect2(x, y + 24, 234, 34), ink, false, points)
	amount.name = id
	amount.mouse_filter = Control.MOUSE_FILTER_PASS
	amount.accessibility_name = title + ", " + value
	return amount.accessibility_name


func _stages(desk, y: float, stages: Array) -> void:
	if stages.is_empty():
		desk._line("No stage events", Rect2(LEFT, y, WIDTH, 30), Sheet.MUTED).name = "Empty"
		return
	var columns := [["Event", "Event", 0, 85], ["Start", "Start mass", 90, 139],
		["Thrust", "Thrust", 234, 159], ["Cutoff", "First cutoff", 398, 152], ["Delta", "Deck Δv", 555, 181]]
	for i in columns.size():
		var column: Array = columns[i]
		desk._line(column[1], Rect2(LEFT + column[2], y, column[3], 26), Sheet.MUTED, i > 0, 14)
	y += 32
	for i in mini(ROWS, stages.size() - _first):
		var s: Dictionary = stages[_first + i]
		var values := [str(s.index), Row.kg(s.mass_kg), "%.1f kN" % (s.thrust_n / 1000.0),
			"%.1f s" % s.burn_s, "%.0f m/s" % s.dv_mps]
		for k in columns.size():
			var column: Array = columns[k]
			var rect := Rect2(LEFT + column[2], y + i * 36, column[3], 30)
			var value: Label = desk._line(values[k], rect, UI.TEXT, k > 0)
			value.name = column[0] + str(i)
			value.mouse_filter = Control.MOUSE_FILTER_PASS
			value.accessibility_name = "Event %d" % s.index
			if k > 0:
				value.accessibility_name += ", %s, %s" % [column[1], values[k]]
	if stages.size() <= ROWS:
		return
	y += ROWS * 36 + 4
	var prev: Button = desk._button("PrevPage", Rect2(LEFT, y, 116, 38), "‹   Previous", _turn.bind(desk, -ROWS))
	var next: Button = desk._button("NextPage", Rect2(LEFT + WIDTH - 116, y, 116, 38), "Next   ›", _turn.bind(desk, ROWS))
	prev.disabled = _first == 0
	next.disabled = _first + ROWS >= stages.size()
	Sheet._paint(prev)
	Sheet._paint(next)
	var range_text := "%d – %d   of   %d" % [_first + 1, mini(_first + ROWS, stages.size()), stages.size()]
	var page: Label = desk._line(range_text, Rect2(LEFT + 116, y, WIDTH - 232, 38), Sheet.MUTED, false, 15)
	page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _warning_row(desk, y: float, problems: Array) -> void:
	var width := WIDTH
	if problems.size() > 1:
		width -= 192
		var title := "Warning %d of %d   ›" % [_warning + 1, problems.size()]
		var next: Button = desk._button("NextWarning", Rect2(LEFT + WIDTH - 176, y + 10, 176, 40), title,
			_next_warning.bind(desk))
		Sheet._paint(next, Color.TRANSPARENT, Sheet.AMBER)
		next.accessibility_description = problems[_warning] + " Show the next warning."
		next.tooltip_text = next.accessibility_description
	var note: Label = desk._line(problems[_warning], Rect2(LEFT, y, width, 60), Sheet.AMBER, false, 15)
	note.name = "Warning"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.mouse_filter = Control.MOUSE_FILTER_PASS


func _actions(desk, y: float) -> void:
	Sheet._rule(desk, y)
	var title := "Balance & geometry   " + ("▴" if _expanded else "▾")
	var more: Button = desk._button("Geometry", Rect2(LEFT, y + 14, 234, 40), title, _toggle.bind(desk))
	more.toggle_mode = true
	more.set_pressed_no_signal(_expanded)
	more.tooltip_text = "Centre of mass, thrust moment and lifting area"
	more.accessibility_description = more.tooltip_text
	Sheet._paint(more, Color("353b40"))
	for i in 3:
		var id: String = ["Feeds", "Vacuum", "Loads"][i]
		var label: String = ["Propellants", "Vacuum Δv", "Load paths"][i]
		var action: Callable = desk._take.bind("loads", 0) if id == "Loads" else _open.bind(desk, id)
		var rect := Rect2(LEFT + 268 + 160 * i, y + 14, 148, 40)
		var link: Button = desk._button(id, rect, label + "   ›", action)
		Sheet._paint(link, Color.TRANSPARENT, Sheet.LIME)
		# A single installed part is inspectable even before the first stage.
		if id == "Loads" and desk.library.bench.selected == 0:
			link.text = label
			link.disabled = true
			link.focus_mode = Control.FOCUS_NONE
			link.mouse_default_cursor_shape = Control.CURSOR_ARROW
			link.tooltip_text = "Install a part to inspect load paths."
			link.accessibility_description = link.tooltip_text
	if _expanded:
		var com: Vector3 = desk.record.com_m
		var centre := "%+.2f / %+.2f / %+.2f" % [com.x, com.y, com.z]
		# Keep complete readings on the focused disclosure even if a label is ellipsized.
		more.accessibility_description = "\n".join([
			_metric(desk, LEFT, y + 68, "Centre", "Centre of mass  ·  X / Y / Z (m)", centre, 16),
			_metric(desk, LEFT + 251, y + 68, "Moment", "Thrust moment", "%.2f N m" % desk.record.torque_nm.length(), 16),
			_metric(desk, LEFT + 502, y + 68, "Area", "Lifting area", "%.2f m²" % desk.record.wing_m2, 16)])


func populate(desk) -> void:
	var stats: Dictionary = desk.record
	var table := 36 * clampi(stats.stages.size(), 1, ROWS)
	if stats.stages:
		table += 32
	if stats.stages.size() > ROWS:
		table += 48
	var height := 190 + table + (64 if stats.problems else 0) + 52 + 74
	# Reserve space below the sheet so the disclosure never moves under the pointer.
	var top := floorf((desk.size.y - height - MORE_HEIGHT * 0.5) * 0.5)
	_frame(desk, top, height + (MORE_HEIGHT if _expanded else 0))
	_metric(desk, LEFT, top + 104, "LaunchMass", "Launch mass", "%.2f kg" % stats.mass_kg, 23, Sheet.LIME)
	_metric(desk, LEFT + 251, top + 104, "Propellant", "Propellant on board", "%.2f kg" % stats.fuel_kg, 23)
	_metric(desk, LEFT + 502, top + 104, "DryMass", "Dry mass", "%.2f kg" % stats.dry_kg, 23)
	Sheet._rule(desk, top + 176)
	_stages(desk, top + 190, stats.stages)
	var y := top + 190 + table
	if stats.problems:
		_warning_row(desk, y, stats.problems)
		y += 64
	var hint := "Ideal values stop at the first feed depletion in each event. Flight accounts for air, gravity and spool-up."
	var caveat: Label = desk._line(hint, Rect2(LEFT, y, WIDTH, 46), Sheet.MUTED, false, 14)
	caveat.name = "Caveat"
	caveat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_actions(desk, y + 52)
	var target: Button = desk.get_node(_focus)
	if target.disabled:
		target = desk.get_node("NextPage" if _focus == "PrevPage" else "PrevPage")
	desk._focus_buttons(target)
