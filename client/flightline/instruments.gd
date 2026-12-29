extends Control
const Readings = preload("res://core/flightline/readings.gd")
const UI = preload("res://client/program/palette.gd")
const Horizon = preload("res://client/flightline/horizon.gd")
const Titles = preload("res://client/projection/legend.gd")
signal steering
var horizon := Horizon.new()
var _values := []
var _arcs := []
var _headings := []
var _units := []
var _course: Label
var _angle: Label
var _peak: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.panel(self, Rect2(0, 0, 237, 506))
	UI.button(self, "Steering", Rect2(10, 5, 105, 27), "Attitude   T", steering.emit, false, 14)
	$Steering.tooltip_text = "Hold a heading, follow a flight or preview available steering torque."
	_course = UI.text(self, Rect2(117, 7, 105, 24), "", 14, UI.TEXT, true)
	horizon.position = Vector2(16, 29)
	horizon.size = Vector2(204, 182)
	horizon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(horizon)
	_angle = UI.text(self, Rect2(8, 208, 221, 23), "", 14, UI.SUB)
	_angle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 2:
		var y := 238 + i * 58
		var heading := UI.text(self, Rect2(15, y, 147, 20), ["Centre altitude", "Inertial speed"][i], 13, UI.SUB)
		if i == 0:
			heading.mouse_filter = Control.MOUSE_FILTER_PASS
			heading.tooltip_text = "Height of the vehicle’s centre of mass above the world’s reference sphere."
			heading.accessibility_description = heading.tooltip_text
		_values.append(UI.text(self, Rect2(14, y + 18, 182, 38), "", 26))
		_units.append(UI.text(self, Rect2(160, y + 21, 61, 31), "", 15, UI.SEA, true))
	_peak = UI.text(self, Rect2(15, 354, 207, 24), "", 14, UI.SUN)
	_peak.mouse_filter = Control.MOUSE_FILTER_PASS
	_peak.tooltip_text = "The highest speed toward the ground at any contact point,\n" \
		+ "measured along the surface normal.\nIncludes contacts before stage separation."
	_peak.accessibility_description = _peak.tooltip_text
	# Keep the stock hover timer and dismissal, with the same opaque surface
	# as the power panel. The default lets the instrument digits show through.
	var hints := Theme.new()
	var surface := UI.box(UI.PANEL, 5, UI.RIM)
	surface.set_content_margin_all(9)
	hints.set_stylebox("panel", "TooltipPanel", surface)
	hints.set_color("font_color", "TooltipLabel", UI.TEXT)
	hints.set_font_size("font_size", "TooltipLabel", 15)
	_peak.theme = hints
	_peak.child_entered_tree.connect(_peak_child)
	for i in 5:
		var field: String = ["Climb", "Dynamic q", "Apoapsis", "Periapsis", "Inclination"][i]
		_headings.append(UI.text(self, Rect2(15, 0, 82, 26), field, 14, UI.SUB))
		_arcs.append(UI.text(self, Rect2(98, 0, 124, 26), "", 15, UI.TEXT, true))
	_layout_rows(false)


func _peak_child(child: Node) -> void:
	if child is PopupPanel and child.theme_type_variation == &"TooltipPanel":
		child.visibility_changed.connect(_place_peak_help.bind(child), CONNECT_ONE_SHOT)


func _place_peak_help(tip: PopupPanel) -> void:
	if not tip.visible or not tip.is_embedded():
		return
	var at := get_global_transform_with_canvas() * Vector2(size.x + 8, _peak.position.y)
	if get_viewport().get_visible_rect().encloses(Rect2(at, tip.size)):
		tip.position = Vector2i(at)


func _layout_rows(returned: bool) -> void:
	_peak.visible = returned
	_peak.text = ""
	for i in _arcs.size():
		for label in [_headings[i], _arcs[i]]:
			label.position.y = 378 + i * 24 if returned else 359 + i * 27
			label.size.y = 24 if returned else 26


func _impact(speed: float) -> String:
	var text := "Peak impact  %.2f m/s" % speed
	var font := _peak.get_theme_font("font")
	var points := _peak.get_theme_font_size("font_size")
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > _peak.size.x:
		return "Peak impact  %s m/s" % Titles.compact(speed)
	return text


static func _distance(value: Variant) -> String:
	return UI.distance(value) if value != null else "Open"


func present(craft, returned := false) -> void:
	var state: Dictionary = craft.state
	var reading := Readings.attitude(craft)
	horizon.present(reading)
	_course.text = "HDG  %03d°" % (roundi(reading.heading_deg) % 360) if reading.heading_deg != null else "HDG   —"
	_angle.text = "Pitch %+.1f°    Bank %+.1f°" % [reading.pitch_deg, reading.bank_deg]
	var high: bool = absf(state.altitude_m) > 9999
	_values[0].text = "%.2f" % (state.altitude_m * 0.001) if high else "%.1f" % state.altitude_m
	_units[0].text = "km" if high else "m"
	_values[1].text = "%.1f" % state.speed_mps
	_units[1].text = "m/s"
	if _peak.visible != returned:
		_layout_rows(returned)
	if returned:
		_peak.text = _impact(state.impact_mps)
	_arcs[0].text = "%+.1f m/s" % state.vertical_mps
	_arcs[1].text = "%.2f kPa" % (state.dynamic_pressure_pa * 0.001)
	_arcs[2].text = _distance(state.apoapsis_m)
	_arcs[3].text = _distance(state.periapsis_m)
	_arcs[4].text = "%.2f°" % state.inclination_deg if state.inclination_deg != null else "—"
