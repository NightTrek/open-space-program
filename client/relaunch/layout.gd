extends Control
## Surface-relative readings, local tangent selector and orbital request.
const UI = preload("res://client/program/palette.gd")
const Inputs = preload("res://client/controls/inputs.gd")
const Compass = preload("res://client/relaunch/compass.gd")
const Format = preload("res://client/descent/instruments.gd")
signal tapped(id: String)
var dial := Compass.new()
var _emphasis: Button
var _commands: Array[Button] = []


func _describe(button: Button, hint: String) -> void:
	if button.tooltip_text != hint:
		button.tooltip_text = hint
		button.accessibility_description = hint


func _button(id: String, rect: Rect2, title: String, hint: String) -> Button:
	var n := UI.button(self, id, rect, title, tapped.emit.bind(id), false, 14)
	_commands.append(n)
	_describe(n, hint)
	return n


func _sync_focus() -> void:
	# Disabled buttons still participate in Godot's Tab chain. Resolve this
	# after all controller overrides, leaving readable fields in that chain.
	var displaced := false
	for button in _commands:
		var mode := FOCUS_NONE if button.disabled else FOCUS_ALL
		if button.focus_mode != mode:
			if button.disabled and button.has_focus():
				displaced = true
			button.focus_mode = mode
	if displaced and is_visible_in_tree():
		var target: Button = _emphasis if _emphasis else $Back
		target.grab_focus()


func _field(id: String, rect: Rect2, hint: String, initial: String, caption: String) -> void:
	var field := Inputs.field(self, id, rect, hint, initial)
	field.accessibility_name = caption
	field.tooltip_text = caption
	field.add_theme_color_override("font_uneditable_color", UI.SUB)


func _quiet(button: Button) -> void:
	button.add_theme_stylebox_override("normal", UI.box(Color.TRANSPARENT, 4))
	button.add_theme_stylebox_override("hover", UI.box(UI.EDGE, 4))
	button.add_theme_stylebox_override("pressed", UI.box(UI.DARK, 4))
	button.add_theme_stylebox_override("disabled", UI.box(Color.TRANSPARENT, 4))


func _emphasize(button: Button) -> void:
	if button == _emphasis:
		return
	if _emphasis:
		UI.paint(_emphasis)
		if _emphasis != $Guide:
			_quiet(_emphasis)
	_emphasis = button
	if _emphasis:
		UI.paint(_emphasis, UI.PRIMARY, UI.DARK)


func _label(id: String, rect: Rect2, points := 15, shade := UI.TEXT, right := false) -> Label:
	var n := UI.text(self, rect, "", points, shade, right)
	n.name = id
	return n


func _row(id: String, left: int, y: int, width: int, caption: String, key: int) -> void:
	UI.text(self, Rect2(left, y, key, 25), caption, 14, UI.SUB)
	_label(id, Rect2(left+key, y, width-key, 25), 15, UI.TEXT, true)


func _heading() -> void:
	UI.panel(self, Rect2(14, 6, 1252, 46))
	UI.text(self, Rect2(30, 11, 222, 35), "Orbital departure", 21)
	_label("Vehicle", Rect2(259, 11, 303, 35), 16, UI.TEXT)
	_label("Clock", Rect2(572, 11, 211, 35))
	_label("Rate", Rect2(795, 11, 184, 35), 15, UI.SUB, true)
	_button("Burns", Rect2(994, 12, 118, 34), "Burns   N", "Inspect scheduled maneuvers")
	_button("Back", Rect2(1120, 12, 134, 34), "Flight   H", "Return to the outside view")


func _telemetry() -> void:
	UI.panel(self, Rect2(14, 62, 289, 536))
	UI.text(self, Rect2(30, 72, 152, 25), "ALTITUDE", 14, UI.SUB)
	_label("Phase", Rect2(169, 72, 117, 25), 14, UI.SUB, true)
	_label("Altitude", Rect2(29, 100, 258, 46), 32)
	UI.text(self, Rect2(30, 153, 126, 23), "Vertical  m/s", 14, UI.SUB)
	UI.text(self, Rect2(156, 153, 131, 23), "Horizontal  m/s", 14, UI.SUB, true)
	_label("Vertical", Rect2(30, 177, 127, 33), 22)
	_label("Horizontal", Rect2(157, 177, 130, 33), 22, UI.TEXT, true)
	UI.text(self, Rect2(30, 222, 255, 25), "MEASURED ORBIT", 14, UI.SUB)
	_row("Low", 30, 250, 257, "Periapsis", 110)
	_row("High", 30, 277, 257, "Apoapsis", 110)
	_row("Tilt", 30, 304, 257, "Inclination", 110)
	_row("Energy", 30, 331, 257, "Energy", 92)
	_row("Spin", 30, 358, 257, "Spin", 110)
	UI.text(self, Rect2(30, 397, 255, 25), "PROPULSION", 14, UI.SUB)
	_row("Thrust", 30, 425, 257, "Thrust", 110)
	_row("Budget", 30, 452, 257, "Active stage Δv", 117)
	_row("Fuel", 30, 479, 257, "On board", 110)
	_row("Spent", 30, 506, 257, "Used by flight", 110)
	UI.text(self, Rect2(30, 541, 257, 21), "Flight total includes separated stages.", 13, UI.SUB)
	UI.text(self, Rect2(30, 564, 257, 21), "Speeds above are surface-relative.", 13, UI.SUB)


func _rose() -> void:
	UI.panel(self, Rect2(313, 62, 606, 536))
	UI.text(self, Rect2(329, 72, 175, 25), "LOCAL HORIZON", 14, UI.SUB)
	_label("Here", Rect2(510, 72, 393, 25), 14, UI.SUB, true)
	dial.name = "Compass"
	dial.position = Vector2(314, 105)
	dial.size = Vector2(604, 420)
	add_child(dial)
	_label("Ray", Rect2(329, 535, 286, 25), 15, UI.SEA)
	_label("Track", Rect2(621, 535, 282, 25), 15, UI.SUN, true)
	_label("Hint", Rect2(329, 563, 574, 22), 14, UI.SUB)


func _request() -> void:
	UI.panel(self, Rect2(929, 62, 337, 536))
	UI.text(self, Rect2(945, 72, 171, 25), "ORBIT REQUEST", 14, UI.SUB)
	_label("Sense", Rect2(1119, 72, 131, 25), 14, UI.SUB, true)
	UI.text(self, Rect2(945, 103, 148, 23), "Height  km", 14, UI.SUB)
	UI.text(self, Rect2(1102, 103, 148, 23), "Bearing  °", 14, UI.SUB)
	_field("Height", Rect2(945, 128, 148, 35), "Altitude", "150", "Orbital height in kilometres")
	_field("Bearing", Rect2(1102, 128, 148, 35), "From north", "90", "Bearing in degrees clockwise from north")
	for i in 4:
		var id: String = ["North", "East", "South", "West"][i]
		var title := "%s  %d°" % [id[0], i*90]
		var button := _button(id, Rect2(945+i*78, 171, 71, 31), title, "%s, %d degrees" % [id, i*90])
		button.accessibility_name = button.tooltip_text
		button.accessibility_description = ""
		_quiet(button)
		var marker := ColorRect.new()
		marker.name = "Selected"
		marker.position = Vector2(19, 26)
		marker.size = Vector2(33, 2)
		marker.color = UI.LIME
		marker.mouse_filter = MOUSE_FILTER_IGNORE
		marker.hide()
		button.add_child(marker)
	_button("Guide", Rect2(945, 213, 147, 38), "Guide to orbit", "Arm the selected launch guidance")
	_button("Manual", Rect2(1100, 213, 150, 38), "Manual control", "Interrupt active guidance")
	UI.text(self, Rect2(945, 267, 290, 25), "REFERENCE ORBIT", 14, UI.SUB)
	_row("Plane", 945, 296, 305, "Inclination", 144)
	_row("Circular", 945, 323, 305, "Circular speed", 144)
	_row("Period", 945, 350, 305, "Period", 144)
	_row("TargetEnergy", 945, 377, 305, "Target energy", 121)
	_row("Rotation", 945, 404, 305, "Surface assist", 144)
	_row("Ideal", 945, 431, 305, "Ideal transfer Δv", 144)
	UI.text(self, Rect2(945, 464, 305, 23), "Two impulses. No drag or steering losses.", 13, UI.SUB)
	_label("Status", Rect2(945, 511, 305, 34), 18, UI.SUN)
	_label("Cue", Rect2(945, 547, 305, 31), 14, UI.SUB)


func _controls() -> void:
	UI.panel(self, Rect2(14, 608, 1252, 104))
	_button("Play", Rect2(28, 620, 116, 35), "Play   Space", "Pause or fly at 1×. Space works outside the header and text fields.")
	_field("Interval", Rect2(152, 620, 90, 35), "Seconds", "1", "Advance interval in seconds")
	_button("Advance", Rect2(249, 620, 104, 35), "Advance s", "Advance by the indicated interval in seconds")
	_button("Next", Rect2(365, 620, 145, 35), "To insertion", "Advance to the end of the guided airless coast")
	_button("Cut", Rect2(530, 620, 88, 35), "Cut   X", "Cut throttle and end launch guidance. Lit solid motors keep burning.")
	_button("Full", Rect2(624, 620, 132, 35), "Full thrust   Z", "Set throttle to full and end launch guidance.")
	_button("Stage", Rect2(762, 620, 85, 35), "Stage", "Manually activate the next stage")
	_button("Gear", Rect2(853, 620, 135, 35), "Gear   G", "Toggle landing gear")
	_button("Anchor", Rect2(995, 620, 255, 35), "Secure craft", "Secure on the ground, or release the restraint")
	for button in [$Play, $Advance, $Next, $Cut, $Full, $Stage, $Gear, $Anchor]:
		_quiet(button)
	_label("Notice", Rect2(30, 660, 1220, 23), 14, UI.SUB)
	_label("Power", Rect2(30, 683, 550, 22), 14)
	UI.text(self, Rect2(580, 683, 670, 22), "W/S pitch    A/D roll    Q/E yaw    Space play/pause outside header and fields    Esc return", 14, UI.SUB, true)


func _ready() -> void:
	_heading()
	_telemetry()
	_rose()
	_request()
	_controls()
