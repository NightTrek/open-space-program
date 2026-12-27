extends Control
const Readings = preload("res://core/flightline/readings.gd")
const UI = preload("res://client/program/palette.gd")
const Horizon = preload("res://client/flightline/horizon.gd")
signal steering
var horizon := Horizon.new()
var _values := []
var _arcs := []
var _units := []
var _course: Label
var _angle: Label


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
	for i in 5:
		var y := 359 + i * 27
		var field: String = ["Climb", "Dynamic q", "Apoapsis", "Periapsis", "Inclination"][i]
		UI.text(self, Rect2(15, y, 82, 26), field, 14, UI.SUB)
		_arcs.append(UI.text(self, Rect2(98, y, 124, 26), "", 15, UI.TEXT, true))


static func _distance(value: Variant) -> String:
	return UI.distance(value) if value != null else "Open"


func present(craft) -> void:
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
	_arcs[0].text = "%+.1f m/s" % state.vertical_mps
	_arcs[1].text = "%.2f kPa" % (state.dynamic_pressure_pa * 0.001)
	_arcs[2].text = _distance(state.apoapsis_m)
	_arcs[3].text = _distance(state.periapsis_m)
	_arcs[4].text = "%.2f°" % state.inclination_deg if state.inclination_deg != null else "—"
