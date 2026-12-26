extends Control
## A paused sighting station in the current craft's body-fixed frame.
const Portrait = preload("res://client/flightline/oriel/portrait.gd")
const Dial = preload("res://client/flightline/oriel/dial.gd")
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const AMBER := Dial.AMBER
const SILVER := Color("c2d7e5")
const DASH := "—"
const ACTIONS := ["Mark", "Home", "Watch", "Stop", "Back"]
const MEASURES := {
	"Track": "Ground track", "Bearing": "True bearing", "Distance": "Surface distance",
	"Along": "Along track", "Cross": "Cross track", "Epoch": "Time",
	"TargetFix": "Target coordinates", "Position": "Vehicle coordinates",
	"Speed": "Ground speed", "Climb": "Climb", "Altitude": "Altitude",
}

signal action(id: String)
var portrait := Portrait.new()
var dial := Dial.new()
var order: Array[Control] = []


func _label(id: String, box: Rect2, copy: String, height: int, tint: Color, right := false) -> Label:
	var field := UI.text(self, box, copy, height, tint, right)
	if id:
		field.name = id
	return field


func _key(id: String, area: Rect2, title: String, help: String, accent := false) -> void:
	var button := UI.button(self, id, area, title, action.emit.bind(id), accent, 15)
	button.tooltip_text = help
	button.accessibility_description = help


func _row(y: float, title: String, id: String) -> void:
	_label("", Rect2(924, y, 142, 32), title, 15, UI.SUB)
	_label(id, Rect2(1068, y, 178, 32), "", 17, UI.TEXT, true)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_label("", Rect2(34, 13, 409, 22), "FLIGHT INSTRUMENTS    /    SURFACE", 13, UI.SEA)
	_label("", Rect2(32, 34, 412, 45), "Home bearing", 31, UI.TEXT)
	_label("Flight", Rect2(456, 15, 397, 30), "", 19, UI.TEXT)
	_label("ControlOwner", Rect2(456, 46, 397, 24), "", 15, UI.SUB)
	_label("Epoch", Rect2(868, 18, 188, 26), "", 16, UI.TEXT, true)
	_label("", Rect2(863, 46, 193, 24), "PAUSED", 13, UI.SUN, true)
	_key("Back", Rect2(1084, 22, 164, 46), "Back to flight", "Return to the paused flight. Escape.")

	portrait.name = "Portrait"
	portrait.position = Vector2(26, 89)
	portrait.size = Vector2(400, 500)
	add_child(portrait)
	_label("", Rect2(32, 592, 84, 35), "Oriel", 24, UI.TEXT)
	_label("", Rect2(118, 593, 291, 34), "Survey pilot    /    Coast Cooperative", 14, SILVER, true)

	dial.name = "Dial"
	dial.position = Vector2(436, 91)
	dial.size = Vector2(464, 464)
	add_child(dial)
	_label("", Rect2(479, 568, 185, 25), "Ground track", 15, UI.SEA)
	_label("", Rect2(729, 568, 164, 25), "True bearing", 15, AMBER)
	_label("Track", Rect2(479, 593, 183, 34), "", 22, UI.TEXT)
	_label("Bearing", Rect2(729, 593, 161, 34), "", 22, UI.TEXT)

	_label("Target", Rect2(925, 107, 320, 24), "LAUNCH POINT", 14, AMBER)
	_label("Distance", Rect2(922, 131, 322, 55), DASH, 38, UI.TEXT)
	_label("TargetFix", Rect2(925, 193, 319, 26), "", 15, UI.SUB)
	_row(241, "Along track", "Along")
	_row(277, "Cross track", "Cross")
	_label("", Rect2(925, 339, 316, 26), "VEHICLE    /    OVER GROUND", 14, UI.SEA)
	_label("Position", Rect2(924, 370, 323, 31), "", 18, UI.TEXT)
	_row(416, "Ground speed", "Speed")
	_row(451, "Climb", "Climb")
	_row(486, "Altitude", "Altitude")
	_label("Notice", Rect2(925, 542, 320, 76), "", 15, SILVER).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_label("", Rect2(32, 654, 367, 24), "Marks last for this flight view.", 15, UI.TEXT)
	_label("", Rect2(32, 679, 391, 24), "Oriel reports direction without changing control.", 13, UI.SUB)
	_key("Mark", Rect2(452, 655, 164, 48), "Mark here", "Sight the point directly below this vehicle.")
	_key("Home", Rect2(625, 655, 196, 48), "Use launch point", "Sight this flight’s actual launch coordinates.")
	_key("Stop", Rect2(879, 655, 149, 48), "Stop watch", "Stop the readout without erasing the selected point.")
	_key("Watch", Rect2(1037, 655, 211, 48), "Watch in flight", "Return paused with Oriel’s live reading on the flight deck.", true)
	for id in ACTIONS:
		order.append(get_node(id))
	Fields.focus_order(order)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("091722"))
	draw_rect(Rect2(0, 0, 1280, 86), Color("0d2032"))
	draw_rect(Rect2(0, 640, 1280, 84), Color("0d2032"))
	draw_rect(Rect2(0, 87, 427, 502), Color("050f17"))
	for y in [85, 639]:
		draw_line(Vector2(24, y), Vector2(1256, y), UI.EDGE)
	for x in [427, 902]:
		draw_line(Vector2(x, 105), Vector2(x, 613), UI.EDGE)
	for y in [229, 322, 405, 530]:
		draw_line(Vector2(925, y), Vector2(1247, y), UI.EDGE)
	draw_line(Vector2(32, 86), Vector2(144, 86), UI.SEA, 2.0)
	var arrow := PackedVector2Array([Vector2(459, 571), Vector2(467, 590),
			Vector2(459, 586), Vector2(451, 590)])
	draw_colored_polygon(arrow, UI.SEA)
	draw_polyline(PackedVector2Array([Vector2(710, 570), Vector2(717, 580), Vector2(710, 590),
			Vector2(703, 580), Vector2(710, 570)]), AMBER, 2.5, true)


static func direction(rad: Variant) -> String:
	return "%03d°" % posmod(roundi(rad_to_deg(rad)), 360) if rad != null else DASH


static func position_text(point: Dictionary) -> String:
	if not point:
		return DASH
	var lat := rad_to_deg(point.lat_rad)
	var lon := rad_to_deg(point.lon_rad)
	return "%.4f° %s    %.4f° %s" % [absf(lat), "N" if lat >= 0 else "S",
		absf(lon), "E" if lon >= 0 else "W"]


static func component(value: Variant, positive: String, negative: String) -> String:
	if value == null:
		return DASH
	# Suppress the sign of a component which displays as zero to a tenth of a metre.
	if "%.1f" % absf(value) == "0.0":
		return "0.0 m"
	return UI.distance(absf(value)) + (" " + positive if value > 0 else " " + negative)


func _write(field: Label, caption: String, detail := "") -> void:
	field.text = caption
	var measure: String = MEASURES.get(String(field.name), "")
	var spoken := "unavailable" if caption == DASH else caption
	field.accessibility_name = measure + ", " + spoken if measure else caption
	field.tooltip_text = detail if detail else caption
	field.mouse_filter = MOUSE_FILTER_PASS
	field.accessibility_description = detail


func display(row: Dictionary, title: String, control: String, notice: String, watching: bool) -> void:
	_write($Flight, title)
	_write($ControlOwner, control)
	_write($Track, direction(row.track_rad), "Direction over the surface, measured clockwise from true north.")
	_write($Bearing, direction(row.bearing_rad), "Initial direction along the shortest surface arc.")
	_write($Epoch, UI.clock(row.epoch_s) if row.ok else DASH,
		"Solved range time %.6f s. Pending %.6f s." % [row.epoch_s, row.pending_s] if row.ok else "")
	_write($Target, "MARK    /    SURFACE ARC" if row.source == "mark" else "LAUNCH POINT    /    SURFACE ARC")
	_write($Distance, UI.distance(row.distance_m) if row.distance_m != null else DASH,
		"%.6f m along the reference sphere." % row.distance_m if row.distance_m != null else "")
	_write($TargetFix, position_text(row.target))
	_write($Position, position_text(row.point))
	_write($Along, component(row.along_m, "ahead", "behind"))
	_write($Cross, component(row.cross_m, "right", "left"))
	_write($Speed, "%.1f m/s" % row.speed_mps if row.ok else DASH)
	_write($Climb, "%+.1f m/s" % row.climb_mps if row.ok else DASH)
	_write($Altitude, UI.distance(row.altitude_m) if row.ok else DASH)
	_write($Notice, notice)
	$Mark.disabled = not row.ok
	$Home.disabled = not row.launch or row.source == "launch"
	$Stop.disabled = not watching
	$Watch.disabled = not row.ok or not row.target
	$Watch.text = "Return to watch" if watching else "Watch in flight"
	dial.indicate(row.bearing_rad, row.track_rad)
	portrait.sight(row.bearing_rad)
