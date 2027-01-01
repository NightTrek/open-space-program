extends Control
## The centre is a paused view of this workshop. It cannot read a checkpoint
## or issue a vehicle command. Selecting a row only changes this page.
const UI = preload("res://client/program/palette.gd")
const Nav = preload("res://client/sandbox/navigation.gd")
const Portrait = preload("res://client/flightline/oriel/portrait.gd")
const Bay = preload("res://client/sandbox/centre/bay.gd")
const Piece = preload("res://client/sandbox/centre/piece.gd")

signal return_requested
signal bay_requested(bay: String)
signal destination_requested(instrument: bool)
signal launch_requested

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
	var button := UI.button(self, key, area, title, submit)
	Nav.style(button, Nav.PRIMARY if accent else Color.TRANSPARENT)
	button.accessibility_name = title
	button.tooltip_text = hint
	button.accessibility_description = hint
	return button


func _hall(key: String, x: int, bay: String) -> void:
	var view := Bay.new()
	view.name = key
	view.position = Vector2(x, 150)
	view.size = Vector2(420, 232)
	view.pressed.connect(bay_requested.emit.bind(bay))
	add_child(view)


func _cancel_hidden_press() -> void:
	if is_visible_in_tree():
		return
	# Hiding drops the pointer grab. Cancel held presses before a release
	# can select a row or open a destination on the hidden page.
	for button: Button in [$Site, $Back, $Vertical, $Horizontal, $Resume, $Bearing] + _choices:
		if not button.disabled and button.is_pressed():
			button.disabled = true
			button.disabled = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_label("", Rect2(32, 92, 300, 44), "Flight centre", 27, Nav.TEXT)
	_label("", Rect2(384, 92, 235, 44), "Assembly bays", 23, Nav.TEXT)
	var site := _button("Site", Rect2(860, 94, 274, 40), "Launch",
		"Choose a vehicle to roll out at the current launch point.", launch_requested.emit)
	Nav.style(site, Nav.STEEL, Nav.LIME)
	_button("Back", Rect2(1154, 94, 94, 40), "Back", "Close the centre. F1 or Escape.", return_requested.emit)
	_hall("Vertical", 384, "vertical")
	_hall("Horizontal", 828, "horizontal")
	_pilot_bench()
	_fleet_area()
	_button("Resume", Rect2(1056, 667, 192, 46), "Resume flight",
		"Open this vehicle on the paused flight deck. The save file stays unchanged.", destination_requested.emit.bind(false), true)
	_label("Chosen", Rect2(384, 663, 650, 30), "", 18, Nav.TEXT)
	_label("Details", Rect2(384, 694, 650, 25), "", 15, Nav.MUTED)
	_label("", Rect2(32, 753, 600, 35), "F1   Close       Tab   Move       Enter   Select", 14, Nav.MUTED)
	_label("", Rect2(649, 753, 599, 35), "Resume keeps this session. Restore loads a saved one.", 14, Nav.MUTED, true)
	visibility_changed.connect(_cancel_hidden_press)


func _pilot_bench() -> void:
	_portrait.name = "Oriel"
	_portrait.position = Vector2(32, 150)
	_portrait.size = Vector2(300, 342)
	add_child(_portrait)
	_label("", Rect2(32, 510, 100, 38), "Oriel", 23, Nav.TEXT)
	_label("", Rect2(136, 510, 196, 38), "Survey pilot", 15, Nav.GOLD, true)
	var reading := _label("Reading", Rect2(32, 554, 300, 86), "", 16, Nav.MUTED)
	reading.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	reading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button("Bearing", Rect2(32, 667, 300, 46), "Open bearing",
		"Resume the selected vehicle at Oriel’s surface instrument.", destination_requested.emit.bind(true))


func _fleet_area() -> void:
	_label("FleetTitle", Rect2(384, 392, 205, 40), "Live fleet", 21, Nav.TEXT)
	_label("Count", Rect2(610, 392, 520, 40), "", 15, Nav.MUTED, true)
	_label("Paused", Rect2(1140, 392, 108, 40), "Paused", 15, Nav.GOLD, true)
	_empty = UI.panel(self, Rect2(384, 662, 650, 56))
	_empty.add_theme_stylebox_override("panel", UI.box(Color.TRANSPARENT))
	_empty.name = "FirstFlight"
	UI.text(_empty, Rect2(0, 0, 650, 56), "Choose Launch above or open a bay and select Roll out.", 17, Nav.TEXT)
	var fleet := ScrollContainer.new()
	fleet.name = "Fleet"
	fleet.position = Vector2(384, 438)
	fleet.size = Vector2(864, 201)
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


func _show_fleet(available: bool) -> void:
	# Show the workshop at a larger scale until a roster needs the space.
	for bay in [$Vertical, $Horizontal]:
		bay.size.y = 232 if available else 476
	for item in [$Fleet, $FleetTitle, $Count, $Paused, $Chosen, $Details]:
		item.visible = available
	_empty.visible = not available


func _draw() -> void:
	draw_rect(Rect2(0, 72, 1280, 728), Nav.BAR)
	draw_line(Vector2(358, 96), Vector2(358, 716), Nav.RULE)
	draw_line(Vector2(384, 650), Vector2(1248, 650), Nav.RULE)
	draw_line(Vector2(0, 738), Vector2(1280, 738), Nav.RULE)
