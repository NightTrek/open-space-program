extends Control
## Surface instruments occupy the same range page as navigation and burns.
const UI = preload("res://client/program/palette.gd")
const Inputs = preload("res://client/controls/inputs.gd")
const Instruments = preload("res://client/descent/instruments.gd")
const Survey = preload("res://client/descent/survey.gd")
signal tapped(code: String)
var chart := Survey.new()
var instruments := Instruments.new()


func _button(id: String, r: Rect2, title: String, hint := "", accent := false) -> Button:
	var button := UI.button(self, id, r, title, tapped.emit.bind(id), accent, 14)
	button.tooltip_text = hint
	return button


func _mode_button(group: ButtonGroup, id: String, r: Rect2, title: String, hint: String) -> void:
	var button := _button(id, r, title, hint)
	button.toggle_mode = true
	button.button_group = group
	button.accessibility_description = hint
	# Keep the selection inside the focus ring, even on a disabled button.
	var bar := ColorRect.new()
	bar.name = "Selection"
	bar.color = UI.SEA
	bar.position = Vector2(15, r.size.y - 5)
	bar.size = Vector2(r.size.x - 30, 2)
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(bar)


func _label(id: String, r: Rect2, points := 15, shade := UI.TEXT, right := false) -> Label:
	var label := UI.text(self, r, "", points, shade, right)
	label.name = id
	return label


func _head() -> void:
	UI.panel(self, Rect2(14, 6, 1252, 46))
	UI.text(self, Rect2(30, 11, 219, 35), "Surface guidance", 21)
	_label("Vehicle", Rect2(259, 11, 317, 35), 16, UI.SEA)
	_label("Clock", Rect2(585, 11, 212, 35))
	_label("Rate", Rect2(794, 11, 185, 35), 15, UI.SUB, true)
	_button("Burns", Rect2(994, 12, 118, 34), "Burns   N", "Inspect or edit the maneuver schedule")
	_button("Back", Rect2(1120, 12, 134, 34), "Flight   L", "Return to the outside view")


func _approach() -> void:
	instruments.name = "Instruments"
	instruments.position = Vector2(14, 62)
	instruments.size = Vector2(282, 536)
	add_child(instruments)
	UI.panel(self, Rect2(306, 62, 614, 536))
	UI.text(self, Rect2(321, 71, 214, 27), "SURFACE TRACK", 14, UI.SEA)
	_button("Track", Rect2(657, 69, 105, 30), "North up", "Toggle north up or ground course up")
	_button("Out", Rect2(768, 69, 35, 30), "−", "Zoom out")
	_button("In", Rect2(809, 69, 35, 30), "+", "Zoom in")
	_button("Fit", Rect2(850, 69, 58, 30), "Fit", "Keep marks in view")
	chart.name = "Survey"
	chart.position = Vector2(307, 106)
	chart.size = Vector2(612, 406)
	add_child(chart)
	UI.text(self, Rect2(321, 519, 65, 24), "Here", 14, UI.SUB)
	_label("Subpoint", Rect2(389, 519, 276, 24))
	_label("Event", Rect2(661, 519, 243, 24), 15, UI.SUN, true)
	_label("Crossing", Rect2(321, 543, 336, 24), 15, UI.SUN)
	_label("Predicted", Rect2(658, 543, 246, 24), 14, UI.SUB, true)
	_label("Uncertainty", Rect2(321, 569, 585, 21), 13, UI.SUB)


func _marking() -> void:
	UI.panel(self, Rect2(930, 62, 336, 245))
	UI.text(self, Rect2(946, 71, 135, 27), "LANDING SITE", 14, UI.SEA)
	_label("SiteRange", Rect2(1082, 71, 168, 27), 15, UI.TEXT, true)
	UI.text(self, Rect2(946, 103, 148, 21), "Latitude  °N", 14, UI.SUB)
	UI.text(self, Rect2(1102, 103, 148, 21), "Longitude  °E", 14, UI.SUB)
	Inputs.field(self, "Latitude", Rect2(946, 126, 148, 33), "−90 to 90")
	Inputs.field(self, "Longitude", Rect2(1102, 126, 148, 33), "East positive")
	_button("Set", Rect2(946, 166, 98, 31), "Set site", "Use the entered latitude and longitude")
	_button("Here", Rect2(1050, 166, 103, 31), "Mark here", "Place the site directly below the vehicle")
	_button("Clear", Rect2(1159, 166, 91, 31), "Clear", "Remove the site mark")
	UI.text(self, Rect2(946, 204, 148, 22), "Forward   +", 14, UI.SUB)
	UI.text(self, Rect2(1102, 204, 148, 22), "Right   +", 14, UI.SUB, true)
	_label("Along", Rect2(946, 225, 148, 28), 18)
	_label("Cross", Rect2(1102, 225, 148, 28), 18, UI.TEXT, true)
	_label("Bearing", Rect2(946, 252, 304, 23), 14, UI.SUB)
	_label("Miss", Rect2(946, 275, 304, 24), 15, UI.SUN)


func _rehearsal() -> void:
	UI.panel(self, Rect2(930, 317, 336, 281))
	var modes := ButtonGroup.new()
	_mode_button(modes, "Free", Rect2(946, 323, 90, 29), "Free site",
		"Rehearse a radial descent. Use the mark for comparison only.")
	_mode_button(modes, "Aim", Rect2(1042, 323, 106, 29), "Aim at site",
		"Adjust the release burn toward the mark. Keep the release time fixed.")
	_label("Status", Rect2(1152, 325, 98, 26), 14, UI.SUB, true)
	UI.text(self, Rect2(946, 357, 97, 33), "Drop in  s", 14, UI.SUB)
	Inputs.field(self, "Delay", Rect2(1039, 357, 77, 33), "Delay", "30")
	_button("Simulate", Rect2(1123, 357, 127, 33), "Rehearse", "", true)
	_label("Report", Rect2(946, 399, 304, 25), 15)
	_label("Measure", Rect2(946, 424, 304, 25), 14, UI.SUB)
	_label("Footprint", Rect2(946, 449, 304, 25), 14, Survey.TRIAL)
	_label("Analysis", Rect2(946, 474, 304, 25), 14, Survey.TRIAL)
	_button("Use", Rect2(946, 506, 142, 34), "Use burns", "Replace the draft without arming. Undo in Burns.")
	_button("Arm", Rect2(1096, 506, 154, 34), "Arm", "Arm or cancel the live schedule")
	_button("Next", Rect2(946, 548, 142, 34), "To next burn", "Advance to the next scheduled ignition")
	_button("Touch", Rect2(1096, 548, 154, 34), "To contact", "Advance to the rehearsed physical contact time")


func _power() -> void:
	UI.panel(self, Rect2(14, 608, 1252, 104))
	_button("Play", Rect2(28, 620, 116, 35), "Play   Space", "Play at 1× or pause", true)
	Inputs.field(self, "Interval", Rect2(152, 620, 85, 35), "Seconds", "1")
	_button("Advance", Rect2(243, 620, 104, 35), "Advance s", "Advance the range by this many seconds")
	UI.text(self, Rect2(369, 620, 90, 35), "Throttle %", 14, UI.SUB)
	Inputs.field(self, "Throttle", Rect2(458, 620, 75, 35), "0–100", "0")
	_button("Apply", Rect2(539, 620, 74, 35), "Apply", "Set throttle and take manual control")
	_button("Cut", Rect2(619, 620, 77, 35), "Cut   X", "Cut controllable propulsion and take manual control")
	_button("Stage", Rect2(714, 620, 81, 35), "Stage", "Activate the next stage and take manual control")
	_button("Gear", Rect2(801, 620, 106, 35), "Gear   G", "Toggle landing gear and take manual control")
	_button("Anchor", Rect2(913, 620, 177, 35), "Secure on contact",
		"Toggle ground restraint after engine cutoff. Set this before arming.")
	_button("Manual", Rect2(1096, 620, 155, 35), "Manual control", "Interrupt flight guidance")
	_label("Notice", Rect2(30, 660, 1220, 23), 14, UI.SUB)
	_label("Power", Rect2(30, 683, 550, 22), 14)
	UI.text(self, Rect2(580, 683, 670, 22), "W / S pitch    A / D roll    Q / E yaw    Z full thrust    G gear    Esc return", 14, UI.SUB, true)


func _ready() -> void:
	_head()
	_approach()
	_marking()
	_rehearsal()
	_power()
