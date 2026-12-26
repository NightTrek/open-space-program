extends Control
## Compare the present aircraft with level and descending trim estimates.
## The two limits on each bar are changes from neutral, one input at a time.
const UI = preload("res://client/program/palette.gd")
const AXES := ["Pitch", "Roll", "Yaw"]
var _labels := {}
var _reading := {}


func _text(key: String, x: int, y: int, width: int, title: String, color := UI.TEXT,
		points := 14, align_right := false, hint := "") -> void:
	var node := UI.text(self, Rect2(x, y, width, 24), title, points, color, align_right)
	if key:
		_labels[key] = node
		node.name = key
	if hint:
		node.mouse_filter = Control.MOUSE_FILTER_PASS
		node.tooltip_text = hint


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text("", 16, 11, 144, "TRIM ESTIMATE", UI.SEA, 13)
	_text("Equilibrium", 157, 11, 192, "", UI.TEXT, 14, true)
	for i in 3:
		_text("", 113 + 80 * i, 42, 76, ["Actual", "Cruise", "Approach"][i], UI.SUB, 13, true)
	for i in 3:
		var y := 69 + 27 * i
		var title: String = ["Incidence", "Elevator", "Throttle"][i]
		var hint: String = ["True angle of attack in degrees", "Signed pitch control input", "Engine demand after limiting"][i]
		_text("", 16, y, 100, title, UI.TEXT, 14, false, hint)
		for j in 3:
			_text(title + str(j), 113 + 80 * j, y, 76, "", UI.TEXT if j == 0 else UI.SUB, 14, true)
	_text("", 16, 174, 184, "CONTROL AUTHORITY", UI.SEA, 13)
	_text("", 220, 174, 129, "Δ torque   N·m", UI.SUB, 13, true, "Full negative and positive stick relative to neutral")
	for i in 3:
		var axis: String = AXES[i]
		var y := 202 + 47 * i
		_text("", 16, y, 70, axis)
		_text(axis + "Parts", 86, y, 157, "", UI.SUB, 13)
		_text(axis + "Input", 268, y, 81, "", UI.TEXT, 14, true)
		_text(axis + "Min", 16, y + 20, 66, "", UI.SUB, 12)
		_text(axis + "Max", 282, y + 20, 67, "", UI.SUB, 12, true)
	_text("", 16, 356, 204, "AERODYNAMICS", UI.SEA, 13)
	_text("Wing", 215, 356, 134, "", UI.TEXT, 14, true, "Projected wing, aileron and flap area")
	for i in 5:
		var title: String = ["Lift  /  drag", "Dynamic pressure", "Wing support speed", "Rotate at", "Fuel flow"][i]
		var hint: String = ["Wind axes at the actual angle of attack", "Local density × airspeed² / 2",
			"Optimistic estimate at peak lift. Trim may demand more speed.", "Proposed takeoff cue from installed wings",
			"Measured consumption including engine spool"][i]
		_text("", 16, 386 + i * 29, 158, title, UI.SUB, 14, false, hint)
		_text(["Forces", "Pressure", "Support", "RotateAt", "Flow"][i], 172, 386 + i * 29, 177, "", UI.TEXT, 15, true)


static func _moment(nm: float) -> String:
	if absf(nm) < 0.5:
		return "0"
	if absf(nm) >= 1e6:
		return "%+.1f M" % (nm / 1e6)
	if absf(nm) >= 1e3:
		return "%+.1f k" % (nm / 1e3)
	return "%+.0f" % nm


func _trim(where: String, trim: Dictionary, hue: Color) -> void:
	var values := ["—", "—", "—"]
	if trim:
		values = ["%+.1f°" % trim.incidence_deg, "%+.0f%%" % (100.0 * trim.pitch), "%.0f%%" % (100.0 * trim.throttle)]
	for i in 3:
		var row: String = ["Incidence", "Elevator", "Throttle"][i]
		var node: Label = _labels[row + where]
		node.text = values[i]
		node.add_theme_color_override("font_color", hue)


func present(r: Dictionary) -> void:
	_reading = r
	var cruise: bool = r.trim.get("converged", false)
	var approach: bool = r.approach_trim.get("converged", false)
	var balanced := cruise and approach
	var label: Label = _labels.Equilibrium
	label.text = "Balanced" if balanced else ("Check forces" if r.lit else "Unpowered")
	label.add_theme_color_override("font_color", UI.SEA if balanced else UI.SUN)
	_trim("0", {"incidence_deg": r.alpha_deg, "pitch": r.controls.pitch, "throttle": r.controls.throttle}, UI.TEXT)
	if r.on_ground and r.along_mps <= 0.0:
		_labels.Incidence0.text = "—"
	_trim("1", r.trim, UI.SUB if cruise else UI.SUN)
	_trim("2", r.approach_trim, UI.SUB if approach else UI.SUN)
	for i in 3:
		var axis: String = AXES[i]
		var ids: Array = r.wing.controls[axis.to_lower()]
		var surfaces := "1 surface" if ids.size() == 1 else "%d surfaces" % ids.size()
		_labels[axis + "Parts"].text = surfaces
		var stick: float = r.controls[axis.to_lower()] * 100.0
		_labels[axis + "Input"].text = "%+.0f%%" % (stick if absf(stick) >= 0.5 else 0.0)
		_labels[axis + "Input"].add_theme_color_override("font_color", UI.SUN if absf(stick) >= 100.0 else UI.TEXT)
		_labels[axis + "Min"].text = _moment(r.authority.negative_nm[i])
		_labels[axis + "Max"].text = _moment(r.authority.positive_nm[i])
	_labels.Wing.text = "%.1f m² wing" % r.wing.area_m2
	var lift: float = r.lift_n if absf(r.lift_n) >= 5.0 else 0.0
	var drag: float = r.drag_n if absf(r.drag_n) >= 5.0 else 0.0
	_labels.Forces.text = "%.2f / %.2f kN" % [lift / 1000.0, drag / 1000.0]
	_labels.Pressure.text = "%.3f kPa" % (r.dynamic_pressure_pa / 1000.0)
	_labels.Support.text = "%.1f m/s" % r.wing_speed_mps if r.wing_speed_mps > 0 else "—"
	_labels.RotateAt.text = "%.1f m/s" % r.rotation_mps if r.rotation_mps > 0 else "—"
	_labels.Flow.text = "%.3f kg/s" % r.flow_kg_s
	queue_redraw()


func _draw() -> void:
	for y in [162, 346]:
		draw_line(Vector2(16, y), Vector2(349, y), UI.EDGE)
	if not _reading:
		return
	for i in 3:
		var centre := Vector2(183, 234 + i * 47)
		var bar := Vector2(100, 0)
		draw_line(centre - bar, centre + bar, Color("375064"), 6)
		var axis: String = AXES[i]
		var value: float = _reading.controls[axis.to_lower()]
		var tip := centre + bar * value
		if value != 0.0:
			draw_line(centre, tip, UI.SEA if absf(value) < 1.0 else UI.SUN, 6)
		draw_line(centre + Vector2.UP * 6, centre + Vector2.DOWN * 6, UI.TEXT, 1)
