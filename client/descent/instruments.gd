extends Control
## Quantities for hand flying, kept separate from planning and commands.
const UI = preload("res://client/program/palette.gd")
const EMPTY := "—"
var _values := {}


static func distance(metres: Variant) -> String:
	if metres == null or not is_finite(metres):
		return EMPTY
	if absf(metres) >= 1e6:
		return "%.2f Mm" % (metres / 1e6)
	if absf(metres) >= 10000.0:
		return "%.2f km" % (metres / 1000.0)
	if absf(metres) >= 100.0:
		return "%.1f m" % metres
	if absf(metres) < 0.1:
		# A compressed support can sit just below the reference sphere.
		# Format the sign at the displayed precision, preserving the sample.
		var mm := "%.1f" % (1000.0 * metres)
		return "0.00 m" if mm in ["-0.0", "0.0"] else mm + " mm"
	return "%.2f m" % metres


static func bearing(angle: Variant) -> String:
	if angle == null:
		return EMPTY
	return "%03d°" % posmod(roundi(rad_to_deg(angle)), 360)


static func coords(point: Dictionary) -> String:
	return "%.4f° %s   %.4f° %s" % [absf(rad_to_deg(point.lat_rad)), "S" if point.lat_rad < 0 else "N",
		absf(rad_to_deg(point.lon_rad)), "W" if point.lon_rad < 0 else "E"]


static func _speed(x: Variant) -> String:
	return "%.1f m/s" % x if x != null else EMPTY


static func _acceleration(x: Variant) -> String:
	return "%.2f m/s²" % x if x != null else EMPTY


static func _turn(angle: Variant, positive: String, negative: String) -> String:
	if angle == null:
		return EMPTY
	var value := absf(rad_to_deg(angle))
	if snappedf(value, 0.1) == 0:
		return "0.0°"
	return "%s %.1f°" % [positive if angle > 0 else negative, value]


func _value(id: String, rect: Rect2, points: int, shade := UI.TEXT, right := true) -> void:
	var label := UI.text(self, rect, "", points, shade, right)
	label.name = id
	_values[id] = label


func _row(id: String, y: float, title: String) -> void:
	UI.text(self, Rect2(16, y, 132, 24), title, 14, UI.SUB)
	_value(id, Rect2(135, y, 131, 24), 15)


func _bar(y: float) -> void:
	var line := ColorRect.new()
	line.color = UI.EDGE
	line.position = Vector2(16, y)
	line.size = Vector2(250, 1)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(line)


func _ready() -> void:
	UI.panel(self, Rect2(Vector2.ZERO, size))
	UI.text(self, Rect2(16, 11, 250, 22), "HULL CLEARANCE", 14, UI.SEA)
	_value("Height", Rect2(16, 33, 250, 45), 34, UI.TEXT, false)
	_row("Altitude", 80, "Centre altitude")
	_bar(111)
	UI.text(self, Rect2(16, 120, 122, 22), "Vertical  m/s", 14, UI.SUB)
	UI.text(self, Rect2(141, 120, 125, 22), "Horizontal  m/s", 14, UI.SUB, true)
	_value("Vertical", Rect2(16, 141, 121, 31), 22, UI.TEXT, false)
	_value("Horizontal", Rect2(138, 141, 128, 31), 22)
	_row("Heading", 180, "Ground course")
	_row("Tilt", 205, "Axis tilt")
	_row("Pitch", 230, "Level pitch")
	_row("Yaw", 255, "Level yaw")
	_bar(288)
	UI.text(self, Rect2(16, 297, 244, 22), "IDEAL BRAKING", 14, UI.SEA)
	_row("Hover", 325, "Hover throttle")
	_row("Acceleration", 350, "Thrust / mass")
	_row("Required", 375, "Required")
	_row("Stop", 400, "Arrest height")
	_row("Delay", 425, "Coast margin")
	_row("Demand", 450, "Arrest Δv")
	_row("Budget", 475, "Available Δv")
	UI.text(self, Rect2(16, 503, 252, 22), "Instant turn and thrust · fixed g", 13, UI.SUB)


func _display(id: String, text: String, caution := false) -> void:
	var label: Label = _values[id]
	label.text = text
	label.add_theme_color_override("font_color", UI.SUN if caution else UI.TEXT)


func present(m: Dictionary) -> void:
	var b: Dictionary = m.brake
	var a: Dictionary = m.aim
	var track: Dictionary = m.track
	_display("Height", distance(m.gap_m))
	_display("Altitude", distance(track.altitude_m))
	_display("Vertical", "%+.2f" % track.vertical_mps, track.vertical_mps < 0.0)
	_display("Horizontal", "%.2f" % track.horizontal_mps)
	_display("Heading", bearing(track.heading_rad))
	_display("Tilt", "%.1f°" % rad_to_deg(a.tilt_rad))
	_display("Pitch", _turn(a.pitch_rad, "W", "S"))
	_display("Yaw", _turn(a.yaw_rad, "E", "Q"))
	var hover = b.get("hover_fraction")
	var weak: bool = hover == null or hover >= 1.0
	_display("Hover", "%.2f %%" % (100.0*hover) if hover != null else EMPTY, weak)
	_display("Acceleration", _acceleration(b.get("acceleration_mps2")), weak)
	var need = b.get("required_mps2")
	_display("Required", _acceleration(need), need != null and need > b.acceleration_mps2)
	_display("Stop", distance(b.get("height_m")), b.get("net_margin_m", null) != null and b.net_margin_m < 0)
	var wait = b.get("delay_s")
	_display("Delay", "%.2f s" % wait if wait != null else EMPTY, wait == 0.0)
	_display("Demand", _speed(b.get("required_mps")))
	_display("Budget", _speed(m.drive.available_mps), b.get("reserve_mps", null) != null and b.reserve_mps < 0)
