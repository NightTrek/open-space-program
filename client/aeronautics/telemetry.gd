extends Control
## Compare the present aircraft with level and descending trim estimates.
## The two limits on each bar are changes from neutral, one input at a time.
const UI = preload("res://client/program/palette.gd")
const AXES := ["Pitch", "Roll", "Yaw"]
var _labels := {}
var _reading := {}
var _summary := Control.new()
var _table := Control.new()
var _title: Label
var _toggle: Button


func _cue(key: String, rect: Rect2, title: String, points := 16, color := UI.SUB, right := false) -> void:
	var node := UI.text(_summary, rect, title, points, color, right)
	if key:
		node.name = key
		_labels[key] = node


func _cues() -> void:
	_cue("", Rect2(16, 76, 104, 32), "Engine")
	_cue("EngineState", Rect2(124, 76, 225, 32), "", 17, UI.TEXT, true)
	_cue("", Rect2(16, 139, 333, 24), "True airspeed")
	_cue("TrueSpeed", Rect2(15, 166, 334, 54), "", 34, UI.TEXT)
	_cue("NoWing", Rect2(16, 223, 333, 32), "No horizontal lifting area", 15)
	_labels.NoWing.hide()
	_cue("", Rect2(40, 269, 175, 34), "Wing support speed")
	_cue("CueSupport", Rect2(219, 269, 130, 34), "", 17, UI.TEXT, true)
	_cue("", Rect2(40, 318, 132, 36), "Rotate at", 17, UI.TEXT)
	_cue("CueRotate", Rect2(180, 318, 169, 36), "", 22, UI.LIME, true)
	_cue("", Rect2(16, 409, 165, 32), "Ground speed")
	_cue("GroundSpeed", Rect2(184, 409, 165, 32), "", 17, UI.TEXT, true)
	_cue("", Rect2(16, 469, 165, 32), "Strip remaining")
	_cue("Remaining", Rect2(184, 469, 165, 32), "", 17, UI.TEXT, true)


func _text(key: String, x: int, y: int, width: int, title: String, color := UI.TEXT,
		points := 14, align_right := false, hint := "") -> void:
	var node := UI.text(_table, Rect2(x, y, width, 23), title, points, color, align_right)
	if key:
		_labels[key] = node
		node.name = key
	if hint:
		node.mouse_filter = Control.MOUSE_FILTER_PASS
		node.tooltip_text = hint


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = UI.text(self, Rect2(16, 8, 196, 37), "", 19)
	_toggle = UI.button(self, "Details", Rect2(224, 9, 125, 35), "", _switch, false, 15)
	_toggle.toggle_mode = true
	_summary.name = "Cues"
	_table.name = "Readings"
	for group: Control in [_summary, _table]:
		group.size = size
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(group)
	_cues()
	_readouts()
	summary()


func summary() -> void:
	_toggle.set_pressed_no_signal(false)
	_switch()


func _switch() -> void:
	# Keep the same button in the focus chain. Neither view requests a flight update.
	var detail := _toggle.button_pressed
	_summary.visible = not detail
	_table.visible = detail
	_title.text = "Telemetry" if detail else "Flight cues"
	_toggle.text = "‹  Summary" if detail else "Details  ›"
	_toggle.accessibility_name = "Show flight summary" if detail else "Show detailed telemetry"
	_toggle.tooltip_text = "Show takeoff speeds and strip distance" if detail else "Show trim, control authority and aerodynamics"
	_toggle.accessibility_description = _toggle.tooltip_text
	queue_redraw()


func _readouts() -> void:
	_text("", 16, 56, 140, "TRIM ESTIMATE", UI.SEA, 13)
	_text("Equilibrium", 157, 56, 192, "", UI.TEXT, 14, true)
	for i in 3:
		_text("", 113 + 80 * i, 79, 76, ["Actual", "Cruise", "Approach"][i], UI.SUB, 13, true)
	for i in 3:
		var y := 102 + 24 * i
		var title: String = ["Incidence", "Elevator", "Throttle"][i]
		var hint: String = ["True angle of attack in degrees", "Signed pitch control input", "Engine demand after limiting"][i]
		_text("", 16, y, 95, title, UI.TEXT, 14, false, hint)
		for j in 3:
			_text(title + str(j), 113 + 80 * j, y, 76, "", UI.TEXT if j == 0 else UI.SUB, 14, true)
	_text("", 16, 184, 184, "CONTROL AUTHORITY", UI.SEA, 13)
	_text("", 220, 184, 129, "Δ torque   N·m", UI.SUB, 13, true, "Full negative and positive stick relative to neutral")
	for i in 3:
		var axis: String = AXES[i]
		var y := 208 + 46 * i
		_text("", 16, y, 70, axis)
		_text(axis + "Parts", 86, y, 157, "", UI.SUB, 13)
		_text(axis + "Input", 268, y, 81, "", UI.TEXT, 14, true)
		_text(axis + "Min", 16, y + 23, 66, "", UI.SUB, 12)
		_text(axis + "Max", 282, y + 23, 67, "", UI.SUB, 12, true)
	_text("", 16, 356, 190, "AERODYNAMICS", UI.SEA, 13)
	_text("Wing", 215, 356, 134, "", UI.TEXT, 14, true, "Projected wing, aileron and flap area")
	for i in 5:
		var title: String = ["Lift  /  drag", "Dynamic pressure", "Wing support speed", "Rotate at", "Fuel flow"][i]
		var hint: String = ["Wind axes at the actual angle of attack", "Local density × airspeed² / 2",
			"Optimistic estimate at peak lift. Trim may demand more speed.", "Proposed takeoff cue from installed wings",
			"Measured consumption including engine spool"][i]
		# Two signed readings share the short lift / drag row. Keep the same right edge.
		var split := 116 if i == 0 else 172
		_text("", 16, 386 + i * 29, split - 17, title, UI.SUB, 14, false, hint)
		_text(["Forces", "Pressure", "Support", "RotateAt", "Flow"][i], split, 386 + i * 29, 349 - split, "", UI.TEXT, 15, true)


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
	_labels.EngineState.text = "Not lit" if not r.lit else ("Starved" if r.starved else "Lit")
	_labels.EngineState.add_theme_color_override("font_color", UI.SUN if not r.lit or r.starved else UI.TEXT)
	_labels.TrueSpeed.text = "%.1f m/s" % r.airspeed_mps
	_labels.NoWing.visible = r.wing.area_m2 == 0.0 and r.wing_speed_mps == 0.0 and r.rotation_mps == 0.0
	_labels.GroundSpeed.text = "%.1f m/s" % r.ground_mps
	_labels.Remaining.text = UI.distance(r.remaining_m)
	_labels.CueSupport.text = _labels.Support.text
	_labels.CueRotate.text = _labels.RotateAt.text
	queue_redraw()


func _triangle(at: Vector2) -> void:
	draw_colored_polygon([at + Vector2(0,-6), at + Vector2(6,5), at + Vector2(-6,5)], UI.LIME)


func _speeds() -> void:
	for y in [53, 122, 383]:
		draw_line(Vector2(16,y), Vector2(349,y), UI.EDGE)
	if not _reading or _reading.rotation_mps <= 0:
		return
	var start := Vector2(22,239)
	var scale := Vector2(321,0) / maxf(_reading.airspeed_mps, _reading.rotation_mps)
	draw_line(start, Vector2(343,239), UI.RIM, 4)
	if _reading.airspeed_mps > 0:
		draw_line(start, start + scale * _reading.airspeed_mps, UI.TEXT, 4)
	for tick in [start + scale * _reading.wing_speed_mps, Vector2(22,286)]:
		draw_line(tick + Vector2.UP*7, tick + Vector2.DOWN*7, UI.SUB, 2)
	_triangle(start + scale * _reading.rotation_mps)
	_triangle(Vector2(22,336))


func _draw() -> void:
	if _summary.visible:
		_speeds()
		return
	for y in [178, 350]:
		draw_line(Vector2(16, y), Vector2(349, y), UI.EDGE)
	if not _reading:
		return
	for i in 3:
		var centre := Vector2(183, 242 + i * 46)
		var bar := Vector2(92, 0)
		draw_line(centre - bar, centre + bar, Color("375064"), 6)
		var axis: String = AXES[i]
		var value: float = _reading.controls[axis.to_lower()]
		var tip := centre + bar * value
		if value != 0.0:
			draw_line(centre, tip, UI.SEA if absf(value) < 1.0 else UI.SUN, 6)
		draw_line(centre + Vector2.UP * 6, centre + Vector2.DOWN * 6, UI.TEXT, 1)
