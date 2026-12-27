extends Control
## Requested torque and delivered command share a scale on each axis.
## Signed endpoints include fixed thrust and residual spool-down.
const UI = preload("res://client/program/palette.gd")
const F = preload("res://core/rigid/frame.gd")
const AXES := ["Pitch", "Roll", "Yaw"]
const PREFIX := ["", " k", " M", " G", " T", " P", " E", " Z", " Y", " R", " Q"]
const QUANTITIES := {"Error": "angle error", "Rate": "rate", "Slip": "slip", "Request": "torque request",
	"Command": "torque command", "Min": "minimum torque", "Max": "maximum torque"}
const INSPECT := Rect2(274, 7, 90, 32)
var _values := {}
var _reading := {}
var _details: Button
var _toggle: Label
var _scaled := {}
var _inspect: Button
var _selected := ""
var _limits: Array[Label] = []
var _summary: Array[Label] = []
var _cost := []


func _label(key: String, rect: Rect2, initial := "", points := 15, color := UI.TEXT, right := true) -> Label:
	var node := UI.text(self, rect, initial, points, color, right)
	if key:
		node.name = key
		_values[key] = node
	return node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label("Rotation", Rect2(16, 9, 90, 29), "Rotation", 17, UI.TEXT, false)
	_label("ScaleHint", Rect2(110, 9, 150, 29), "Hover for full values", 13, UI.SUB)
	_label("", Rect2(16, 40, 70, 24), "Axis", 13, UI.SUB, false)
	_label("", Rect2(89, 40, 85, 24), "Error  °", 13, UI.SUB)
	_label("", Rect2(185, 40, 83, 24), "Rate  °/s", 13, UI.SUB)
	var slip := _label("", Rect2(277, 40, 87, 24), "Slip  °/s", 13, UI.SUB)
	slip.mouse_filter = Control.MOUSE_FILTER_PASS
	slip.tooltip_text = "Desired angular velocity minus current rotation"
	for i in 3:
		var axis: String = AXES[i]
		var y := 65 + 30 * i
		_label("", Rect2(16, y, 80, 29), axis, 16, UI.TEXT, false)
		_label(axis + "Error", Rect2(83, y, 91, 29), "", 16)
		_label(axis + "Rate", Rect2(178, y, 90, 29), "", 16)
		_label(axis + "Slip", Rect2(273, y, 91, 29), "", 16, UI.SUB)
	_summary = [
		_label("", Rect2(16, 172, 348, 26), "Slip is desired rate minus actual rate.", 14, UI.SUB, false),
		_label("", Rect2(16, 260, 348, 29), "Propellant", 17, UI.TEXT, false),
		_label("", Rect2(16, 400, 348, 24), "Fuel used includes main thrust during", 14, UI.SUB, false),
		_label("", Rect2(16, 422, 348, 24), "the active steering session.", 14, UI.SUB, false)]
	_torque()
	_details = UI.button(self, "Details", Rect2(16, 490, 348, 40), "Torque & actuators", _disclose, false, 15)
	_details.toggle_mode = true
	_details.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for key in ["normal", "hover", "pressed", "hover_pressed"]:
		var fill := UI.EDGE if key in ["hover", "hover_pressed"] else UI.ROW
		var face := UI.box(fill, 5)
		face.content_margin_left = 12
		_details.add_theme_stylebox_override(key, face)
	_toggle = _label("", Rect2(282, 490, 70, 40), "", 14, UI.LIME)
	_inspect = UI.button(self, "Inspect", INSPECT, "Inspect", _toggle_reading, false, 14)
	_inspect.gui_input.connect(_browse)
	_inspect.focus_exited.connect(_dismiss)
	_disclose()


func _torque() -> void:
	_limits.append(_label("", Rect2(16, 166, 142, 25), "TORQUE   /   N·m", 13, UI.SEA, false))
	_limits.append(_label("", Rect2(170, 166, 96, 25), "Request", 13, UI.SUN))
	_limits.append(_label("", Rect2(270, 166, 94, 25), "Command", 13, UI.SEA))
	for i in 3:
		var axis: String = AXES[i]
		var y := 192 + 54 * i
		_limits.append(_label("", Rect2(16, y, 80, 25), axis, 15, UI.TEXT, false))
		_limits.append(_label(axis + "Request", Rect2(158, y, 108, 25), "", 15, UI.SUN))
		_limits.append(_label(axis + "Command", Rect2(270, y, 94, 25), "", 15, UI.SEA))
		_limits.append(_label(axis + "Min", Rect2(16, y + 23, 73, 24), "", 13, UI.SUB, false))
		_limits.append(_label(axis + "Max", Rect2(292, y + 23, 72, 24), "", 13, UI.SUB))
	for i in 4:
		var y := 357 + 30 * i
		var name_text: String = ["Wheel storage", "Wheel  /  gimbal", "Lit jets  /  supply", "Fuel used"][i]
		var title := _label("", Rect2(16, y, 138, 28), name_text, 14, UI.SUB, false)
		var value := _label(["Storage", "Authority", "Supply", "Used"][i], Rect2(155, y, 209, 28))
		if i < 2:
			_limits.append(title)
			_limits.append(value)
		else:
			_cost.append([title, value])
	_values.Used.mouse_filter = Control.MOUSE_FILTER_PASS
	_values.Used.tooltip_text = "All propellant spent during this active steering session, including main thrust"


func _disclose() -> void:
	# Shift only labels. Focus and click targets stay put, even at a running clock.
	var expanded := _details.button_pressed
	_toggle.text = "Hide" if expanded else "Show"
	_refresh_header()
	_details.accessibility_name = _toggle.text + " torque and actuator limits"
	for item in _limits:
		item.visible = expanded
	for item in _summary:
		item.visible = not expanded
	for i in _cost.size():
		for item in _cost[i]:
			item.position.y = 417 + 30 * i if expanded else 304 + 40 * i
	queue_redraw()


func _toggle_reading() -> void:
	_selected = _scaled.keys()[0] if not _selected and _scaled else ""
	_refresh_header()


func _dismiss() -> void:
	if _selected:
		_selected = ""
		_refresh_header()


func _browse(event: InputEvent) -> void:
	if not _selected or _scaled.size() < 2 or not event is InputEventKey or not event.pressed:
		return
	var key: Key = event.get_keycode_with_modifiers()
	if key in [KEY_LEFT, KEY_RIGHT]:
		var keys := _scaled.keys()
		var offset := 1 if key == KEY_RIGHT else -1
		_selected = keys[posmod(keys.find(_selected) + offset, keys.size())]
		_inspect.accept_event()
		_refresh_header()


# Keep one Tab stop and the same cell selected while the pilot updates.
# The readout occupies only the header, leaving all pointer targets intact.
func _refresh_header() -> void:
	var available := _details.button_pressed and not _scaled.is_empty()
	if not available:
		_selected = ""
		if _inspect.has_focus():
			_details.grab_focus()
	_inspect.visible = available
	_values.Rotation.visible = not _selected
	_values.ScaleHint.visible = available and not _selected
	if not _selected:
		_inspect.text = "Inspect"
		_inspect.accessibility_name = "Inspect scaled values"
		_inspect.accessibility_description = "Press Enter for the full signed reading and unit."
		_inspect.position = INSPECT.position
		_inspect.size = INSPECT.size
	else:
		var keys := _scaled.keys()
		if _selected not in _scaled:
			_selected = keys[0]
		var cue := "Enter to close"
		var guide := "Press Enter to close."
		if keys.size() > 1:
			var index := keys.find(_selected) + 1
			cue = "←   %d / %d   →       Enter to close" % [index, keys.size()]
			guide = "Reading %d of %d. Use Left or Right to browse. " % [index, keys.size()] + guide
		var full: String = _values[_selected].tooltip_text
		_inspect.text = "%s    %s\n%s" % [_scaled[_selected], full, cue]
		_inspect.accessibility_name = "%s, %s" % [_scaled[_selected], full]
		_inspect.accessibility_description = guide
		_inspect.position = Vector2(16, 0)
		_inspect.size = Vector2(348, 40)
	queue_redraw()


# Long lever arms can push the signed endpoints into GN·m. Keep the
# same two decimals at each scale and expose the reading in base units.
func _signed(axis: String, field: String, number: float, unit: String, fallback := "") -> void:
	var key := axis + field
	var label: Label = _values[key]
	var full := ""
	if fallback:
		label.text = fallback
	else:
		var x := 0.0 if absf(number) < 0.005 else number
		var scale := 1.0
		var i := 0
		while absf(x) >= 1000.0 * scale and i + 1 < PREFIX.size():
			scale *= 1000.0
			i += 1
		label.text = "%+.2f%s" % [x / scale, PREFIX[i]]
		if i:
			_scaled[key] = axis + " " + QUANTITIES[field]
			full = "%+.2f %s" % [x, unit]
	if label.tooltip_text != full:
		label.tooltip_text = full
		label.accessibility_description = full
		label.mouse_filter = Control.MOUSE_FILTER_PASS if full else Control.MOUSE_FILTER_IGNORE


func present(r: Dictionary, used: float) -> void:
	_reading = r
	_scaled.clear()
	var missing := "—" if r.goal_q.is_empty() else ""
	for i in 3:
		var axis: String = AXES[i]
		var unlocked: bool = i == 1 and not r.roll_lock
		_signed(axis, "Error", r[axis.to_lower() + "_deg"], "°", "Free" if unlocked else missing)
		_signed(axis, "Rate", r.rate_dps[i], "°/s")
		_signed(axis, "Slip", r.error_dps[i], "°/s", "—" if unlocked else missing)
		_signed(axis, "Request", r.request_nm[i], "N·m", missing)
		_signed(axis, "Command", r.command_nm[i], "N·m", missing)
		_signed(axis, "Min", r.bias_nm[i] + r.negative_nm[i], "N·m")
		_signed(axis, "Max", r.bias_nm[i] + r.positive_nm[i], "N·m")
	_refresh_header()
	_values.Storage.text = "%.1f / %.1f N·m·s" % [F.norm(r.wheel_nms), r.wheel_capacity_nms]
	_values.Storage.add_theme_color_override("font_color", UI.SUN if r.saturated else UI.TEXT)
	_values.Authority.text = "%.1f / %.1f N·m" % [r.wheel_nm, r.gimbal_nm]
	_values.Supply.text = "%d / %.3f kg" % [r.jet_count, r.jet_fuel_kg]
	_values.Used.text = "%.4f kg" % used
	queue_redraw()


func _draw() -> void:
	draw_line(Vector2(16, 160), Vector2(364, 160), UI.EDGE)
	if not _details.button_pressed or not _reading:
		return
	if _selected:
		# Give the aligned edge a gutter without moving the label or its hover target.
		var cell: Label = _values[_selected]
		var edge := SIDE_LEFT if cell.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT else SIDE_RIGHT
		draw_rect(cell.get_rect().grow_side(edge, 3.0), UI.FOCUS, false, 1.0)
	draw_line(Vector2(16, 352), Vector2(364, 352), UI.EDGE)
	for i in 3:
		var mid := Vector2(190, 227 + 54 * i)
		var left: float = _reading.bias_nm[i] + _reading.negative_nm[i]
		var right: float = _reading.bias_nm[i] + _reading.positive_nm[i]
		var limit := maxf(-left, right)
		var width := 99.0 / limit if limit > 0 else 0.0
		draw_line(mid - Vector2(99, 0), mid + Vector2(99, 0), UI.ROW, 8)
		draw_line(mid + Vector2(left * width, 0), mid + Vector2(right * width, 0), Color("3c566d"), 8)
		var drive: float = _reading.command_nm[i]
		draw_line(mid, mid + Vector2(clampf(drive, left, right) * width, 0), UI.SEA, 6)
		draw_line(mid - Vector2(0, 7), mid + Vector2(0, 7), UI.TEXT, 1)
		var requested: float = _reading.request_nm[i]
		if absf(requested) > 0.005:
			var marker := mid + Vector2(clampf(requested, left, right) * width, 0)
			draw_line(marker - Vector2(0, 7), marker + Vector2(0, 7), UI.SUN, 3)
