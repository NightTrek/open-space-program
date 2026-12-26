extends Control
## The centre is a paused view of this workshop. It cannot read a checkpoint
## or issue a vehicle command. Selecting a row only changes this page.
const UI = preload("res://client/program/palette.gd")
const Portrait = preload("res://client/flightline/oriel/portrait.gd")
const Bay = preload("res://client/sandbox/centre/bay.gd")
const Piece = preload("res://client/sandbox/centre/piece.gd")

signal return_requested
signal bay_requested(bay: String)
signal destination_requested(instrument: bool)

var _portrait := Portrait.new()
var _empty: Panel
var _rows: VBoxContainer
var _choices: Array[Control] = []


func _label(key: String, area: Rect2, copy: String, points: int, tint: Color, right := false) -> Label:
	var text := UI.text(self, area, copy, points, tint, right)
	if not key.is_empty():
		text.name = key
	return text


func _button(key: String, area: Rect2, title: String, hint: String, submit: Callable, accent := false) -> Button:
	var button := UI.button(self, key, area, title, submit, accent)
	button.accessibility_name = title
	button.tooltip_text = hint
	button.accessibility_description = hint
	return button


func _hall(key: String, x: int, bay: String) -> void:
	var view := Bay.new()
	view.name = key
	view.position = Vector2(x, 145)
	view.size = Vector2(394, 220)
	view.pressed.connect(bay_requested.emit.bind(bay))
	add_child(view)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_label("", Rect2(31, 94, 366, 53), "Flight centre", 34, UI.TEXT)
	_label("", Rect2(440, 95, 240, 40), "Assembly bays", 24, UI.TEXT)
	_label("Site", Rect2(676, 99, 393, 36), "", 15, UI.SUB, true)
	_button("Back", Rect2(1096, 94, 152, 40), "Back", "Close the centre. F1 or Escape.", return_requested.emit)
	_hall("Vertical", 440, "vertical")
	_hall("Horizontal", 854, "horizontal")
	_pilot_bench()
	_fleet_area()
	_button("Resume", Rect2(1002, 664, 246, 52), "Resume flight",
		"Open this vehicle on the paused flight deck. The save file stays unchanged.", destination_requested.emit.bind(false), true)
	_label("Chosen", Rect2(441, 663, 537, 30), "", 18, UI.TEXT)
	_label("Details", Rect2(441, 694, 541, 25), "", 15, UI.SUB)
	_label("", Rect2(32, 753, 620, 35), "F1   Close       Tab   Move       Enter   Select", 14, UI.SUB)
	_label("", Rect2(649, 753, 599, 35), "Resume keeps this session. Restore loads a saved one.", 14, UI.SUB, true)


func _pilot_bench() -> void:
	_portrait.name = "Oriel"
	_portrait.position = Vector2(27, 149)
	_portrait.size = Vector2(364, 389)
	add_child(_portrait)
	_label("", Rect2(33, 542, 111, 38), "Oriel", 25, UI.TEXT)
	_label("", Rect2(148, 549, 234, 28), "COAST    /    SURVEY PILOT", 13, UI.SEA, true)
	var reading := _label("Reading", Rect2(34, 583, 347, 65), "", 16, UI.TEXT)
	reading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bearing := _button("Bearing", Rect2(34, 664, 347, 52), "Open bearing",
		"Resume the selected vehicle at Oriel’s surface instrument.", destination_requested.emit.bind(true))
	UI.paint(bearing, Color("184441"), UI.SEA)


func _fleet_area() -> void:
	_label("", Rect2(440, 385, 205, 40), "Live fleet", 24, UI.TEXT)
	_label("Count", Rect2(654, 388, 453, 37), "", 15, UI.SUB, true)
	_label("", Rect2(1127, 388, 119, 37), "PAUSED", 14, UI.SUN, true)
	_empty = UI.panel(self, Rect2(440, 437, 808, 201), UI.PANEL)
	_empty.name = "FirstFlight"
	UI.text(_empty, Rect2(165, 37, 607, 39), "Ready for a first launch", 23, UI.TEXT)
	UI.text(_empty, Rect2(166, 87, 614, 27), "Choose a bay and select Roll out to take a vehicle outside.", 16, UI.TEXT)
	UI.text(_empty, Rect2(166, 121, 605, 27), "Each flight and its released stages will appear here.", 15, UI.SUB)
	_empty.draw.connect(_orbit)
	var fleet := ScrollContainer.new()
	fleet.name = "Fleet"
	fleet.position = Vector2(438, 434)
	fleet.size = Vector2(812, 207)
	fleet.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fleet.follow_focus = true
	fleet.accessibility_name = "Live vehicles"
	fleet.draw_focus_border = false
	add_child(fleet)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	fleet.add_child(_rows)


func _orbit() -> void:
	var pivot := Vector2(85, 100)
	_empty.draw_circle(pivot, 32, Color("166263"), true, -1.0, true)
	_empty.draw_circle(pivot + Vector2(5, 6), 28, Color("0d3544"), true, -1.0, true)
	_empty.draw_set_transform(pivot, -0.75)
	var path := PackedVector2Array()
	for i in 81:
		var a := -1.05 + i * 5.57 / 80.0
		path.append(Vector2(62.0 * cos(a), 19.0 * sin(a)))
	_empty.draw_polyline(path, UI.SEA, 1.75, true)
	_empty.draw_circle(path[6], 5.0, UI.SUN, true, -1.0, true)
	_empty.draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	draw_rect(Rect2(0, 72, 1280, 728), UI.DARK)
	draw_rect(Rect2(0, 72, 412, 666), Color("091b2a"))
	draw_line(Vector2(412, 94), Vector2(412, 717), UI.EDGE)
	draw_line(Vector2(440, 650), Vector2(1248, 650), UI.EDGE)
	draw_line(Vector2(0, 738), Vector2(1280, 738), UI.EDGE)
	draw_line(Vector2(34, 738), Vector2(146, 738), UI.SEA, 2.0)
