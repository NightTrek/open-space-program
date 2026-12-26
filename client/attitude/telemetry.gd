extends Control
## Requested torque and delivered command share a scale on each axis.
## Signed endpoints include fixed thrust and residual spool-down.
const UI = preload("res://client/program/palette.gd")
const F = preload("res://core/rigid/frame.gd")
const AXES := ["Pitch", "Roll", "Yaw"]
var _values := {}
var _reading := {}


func _label(key: String, rect: Rect2, initial := "", points := 15, color := UI.TEXT, right := true) -> Label:
	var node := UI.text(self, rect, initial, points, color, right)
	if key:
		node.name = key
		_values[key] = node
	return node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label("", Rect2(16, 11, 124, 25), "ROTATION", 13, UI.SEA, false)
	_label("Status", Rect2(136, 9, 228, 28), "", 15)
	_label("", Rect2(16, 46, 70, 24), "Axis", 13, UI.SUB, false)
	_label("", Rect2(89, 46, 85, 24), "Error  °", 13, UI.SUB)
	_label("", Rect2(185, 46, 83, 24), "Rate  °/s", 13, UI.SUB)
	var slip := _label("", Rect2(277, 46, 87, 24), "Slip  °/s", 13, UI.SUB)
	slip.mouse_filter = Control.MOUSE_FILTER_PASS
	slip.tooltip_text = "Desired angular velocity minus current rotation"
	_label("", Rect2(16, 183, 142, 25), "TORQUE   /   N·m", 13, UI.SEA, false)
	_label("", Rect2(170, 183, 96, 25), "Request", 13, UI.SUN)
	_label("", Rect2(270, 183, 94, 25), "Command", 13, UI.SEA)
	for i in 3:
		var axis: String = AXES[i]
		var y := 72 + 31 * i
		_label("", Rect2(16, y, 80, 29), axis, 16, UI.TEXT, false)
		_label(axis + "Error", Rect2(83, y, 91, 29), "", 16)
		_label(axis + "Rate", Rect2(178, y, 90, 29), "", 16)
		_label(axis + "Slip", Rect2(273, y, 91, 29), "", 16, UI.SUB)
		y = 211 + 61 * i
		_label("", Rect2(16, y, 80, 25), axis, 15, UI.TEXT, false)
		_label(axis + "Request", Rect2(158, y, 108, 25), "", 15, UI.SUN)
		_label(axis + "Command", Rect2(270, y, 94, 25), "", 15, UI.SEA)
		_label(axis + "Min", Rect2(16, y + 23, 73, 24), "", 13, UI.SUB, false)
		_label(axis + "Max", Rect2(292, y + 23, 72, 24), "", 13, UI.SUB)
	for i in 4:
		var y := 405 + 32 * i
		var name_text: String = ["Wheel storage", "Wheel  /  gimbal", "Lit jets  /  supply", "Fuel used"][i]
		_label("", Rect2(16, y, 138, 28), name_text, 14, UI.SUB, false)
		_label(["Storage", "Authority", "Supply", "Used"][i], Rect2(155, y, 209, 28))


static func _signed(number: float) -> String:
	var x := 0.0 if absf(number) < 0.005 else number
	if absf(x) >= 1e6:
		return "%+.2f M" % (x / 1e6)
	if absf(x) >= 1e3:
		return "%+.2f k" % (x / 1e3)
	return "%+.2f" % x


func present(r: Dictionary, used: float) -> void:
	_reading = r
	_values.Status.text = r.status
	var warning: bool = r.saturated or r.limited or r.status in ["No steering authority", "Heading unavailable"]
	_values.Status.add_theme_color_override("font_color", UI.SUN if warning else UI.TEXT)
	for i in 3:
		var axis: String = AXES[i]
		var unlocked: bool = i == 1 and not r.roll_lock
		var invalid: bool = unlocked or r.goal_q.is_empty()
		_values[axis + "Error"].text = "Free" if unlocked else ("—" if invalid else _signed(r[axis.to_lower() + "_deg"]))
		_values[axis + "Rate"].text = _signed(r.rate_dps[i])
		_values[axis + "Slip"].text = "—" if invalid else _signed(r.error_dps[i])
		_values[axis + "Request"].text = _signed(r.request_nm[i]) if r.goal_q else "—"
		_values[axis + "Command"].text = _signed(r.command_nm[i]) if r.goal_q else "—"
		_values[axis + "Min"].text = _signed(r.bias_nm[i] + r.negative_nm[i])
		_values[axis + "Max"].text = _signed(r.bias_nm[i] + r.positive_nm[i])
	_values.Storage.text = "%.1f / %.1f N·m·s" % [F.norm(r.wheel_nms), r.wheel_capacity_nms]
	_values.Storage.add_theme_color_override("font_color", UI.SUN if r.saturated else UI.TEXT)
	_values.Authority.text = "%.1f / %.1f N·m" % [r.wheel_nm, r.gimbal_nm]
	_values.Supply.text = "%d / %.3f kg" % [r.jet_count, r.jet_fuel_kg]
	_values.Used.text = "%.4f kg" % used
	_values.Used.mouse_filter = Control.MOUSE_FILTER_PASS
	_values.Used.tooltip_text = "All propellant spent during this active steering session, including main thrust"
	queue_redraw()


func _draw() -> void:
	for level in [173, 399]:
		draw_line(Vector2(16, level), Vector2(364, level), UI.EDGE)
	if not _reading:
		return
	for i in 3:
		var mid := Vector2(190, 246 + 61 * i)
		var left: float = _reading.bias_nm[i] + _reading.negative_nm[i]
		var right: float = _reading.bias_nm[i] + _reading.positive_nm[i]
		var limit := maxf(-left, right)
		var width := 99.0 / limit if limit > 0 else 0.0
		draw_line(mid - Vector2(99, 0), mid + Vector2(99, 0), UI.DARK, 8)
		draw_line(mid + Vector2(left * width, 0), mid + Vector2(right * width, 0), Color("3c566d"), 8)
		var drive: float = _reading.command_nm[i]
		draw_line(mid, mid + Vector2(clampf(drive, left, right) * width, 0), UI.SEA, 6)
		draw_line(mid - Vector2(0, 7), mid + Vector2(0, 7), UI.TEXT, 1)
		var requested: float = _reading.request_nm[i]
		if absf(requested) > 0.005:
			var marker := mid + Vector2(clampf(requested, left, right) * width, 0)
			draw_line(marker - Vector2(0, 7), marker + Vector2(0, 7), UI.SUN, 3)
