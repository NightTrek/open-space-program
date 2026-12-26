extends Control
## Canvas coordinates below the sandbox's global navigation.
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Graph = preload("res://client/atlas/perturbation_graph.gd")
const Units = Graph.Units
const Settings = preload("res://client/atlas/perturbation_settings.gd")
const INPUTS := {"Start": "start_s", "Duration": "duration_s", "Forward": "forward_mps",
	"Outward": "outward_mps", "Normal": "normal_mps"}
signal action(id: String)
signal inputs_changed
var graph := Graph.new()
var settings := Settings.new()
var cursor := HSlider.new()
var focus_order := []


func _label(key: String, rect: Rect2, copy := "", px := 14, color := UI.SUB, right := false) -> Label:
	var item := UI.text(self, rect, copy, px, color, right)
	if key:
		item.name = key
	return item


func _button(id: String, rect: Rect2, title: String, tip: String, accent := false) -> Button:
	var item := UI.button(self, id, rect, title, action.emit.bind(id), accent, 15)
	item.tooltip_text = tip
	item.accessibility_name = tip if title in ["‹", "›"] else title
	item.accessibility_description = tip
	focus_order.append(item)
	return item


func _field(id: String, copy: String, x: int, width: int, tip: String) -> void:
	_label(id+"Label", Rect2(x, 75, width, 24), copy)
	var delta: bool = INPUTS[id].ends_with("_mps")
	var item := Fields.field(self, id, Rect2(x, 103, width, 36), "0" if delta else "", "", 16)
	if delta:
		tip += " Leave blank for zero."
	item.accessibility_name = copy
	item.accessibility_description = tip
	item.tooltip_text = tip
	item.text_changed.connect(func(_value): inputs_changed.emit())
	item.text_submitted.connect(func(_value): action.emit("Submit"))
	focus_order.append(item)


func _ready() -> void:
	size = Vector2(1280, 724)
	mouse_filter = MOUSE_FILTER_STOP
	var backdrop := ColorRect.new()
	backdrop.color = UI.DARK
	backdrop.size = size
	add_child(backdrop)
	UI.panel(self, Rect2(14, 8, 1252, 52))
	_button("Back", Rect2(27, 16, 105, 36), "‹  Atlas", "Leave this comparison. The flight stays unchanged.")
	_label("", Rect2(153, 12, 274, 42), "Gravity comparison", 22, UI.TEXT)
	_label("Route", Rect2(432, 13, 506, 40), "", 17, UI.SEA)
	_label("Epoch", Rect2(946, 14, 299, 38), "", 14, UI.SUB, true)
	UI.panel(self, Rect2(14, 69, 1252, 82))
	_field("Start", "Start after   /   s", 30, 147, "Seconds after the forecast epoch. A burn boundary uses the outgoing state.")
	_field("Duration", "Duration   /   s", 189, 145, "Length of the test coast in seconds.")
	_field("Forward", "Forward   /   m/s", 346, 129, "Add speed along the actual initial velocity. Enter a negative value to slow down.")
	_field("Outward", "Outward   /   m/s", 487, 129, "Change speed perpendicular to the velocity, outward in the orbital plane.")
	_field("Normal", "Normal   /   m/s", 628, 129, "Change speed along the initial orbital angular momentum.")
	_button("Bodies", Rect2(777, 93, 119, 43), "Bodies", "Review the gravity sources and their spherical surfaces.")
	_button("Accuracy", Rect2(905, 93, 105, 43), "Accuracy", "Edit sample count, local tolerances and approach timing.")
	_button("Reset", Rect2(1019, 93, 88, 43), "Reset", "Recompute from the first predicted impulse, or the start of the forecast.")
	_button("Run", Rect2(1116, 93, 132, 43), "Compare", "Run a detached comparison. No flight commands are sent.", true)
	_chart()
	_summary()
	_footer()
	settings.name = "Settings"
	settings.size = size
	add_child(settings)
	hide()


func _chart() -> void:
	UI.panel(self, Rect2(14, 161, 852, 475))
	_label("ChartTitle", Rect2(31, 170, 288, 36), "", 16, UI.TEXT)
	_button("Aim", Rect2(325, 170, 134, 35), "Aim a flyby", "Search one velocity component for a requested first-pass altitude.")
	_button("Encounter", Rect2(467, 170, 124, 35), "Close pass", "Fit the target and all three models at the nearest measured point.")
	_button("Path", Rect2(599, 170, 119, 35), "Full path", "Fit all three paths relative to the moving target.")
	_button("Height", Rect2(726, 170, 123, 35), "Altitude", "Plot altitude above the target sphere against elapsed time.")
	graph.name = "Graph"
	graph.position = Vector2(30, 216)
	graph.size = Vector2(820, 315)
	graph.tooltip_text = "Choose a point on any track. Left and right move through the measured samples."
	focus_order.append(graph)
	add_child(graph)
	_label("CombinedKey", Rect2(35, 538, 236, 28), "●   Selected gravity", 15, UI.SEA)
	_label("KeplerKey", Rect2(281, 538, 219, 28), "◆   Primary only", 15, UI.SUN)
	_label("ForecastKey", Rect2(504, 538, 220, 28), "□   Atlas forecast", 15, Graph.BLUE)
	_label("Index", Rect2(696, 538, 148, 28), "", 14, UI.SUB, true)
	_button("Previous", Rect2(30, 580, 40, 39), "‹", "Previous observation.")
	cursor.name = "Cursor"
	cursor.position = Vector2(79, 579)
	cursor.size = Vector2(365, 41)
	cursor.step = 1.0
	cursor.accessibility_name = "Observation number"
	cursor.tooltip_text = "Step through measured observations, including events. Intervals can differ."
	focus_order.append(cursor)
	add_child(cursor)
	_button("Next", Rect2(453, 580, 40, 39), "›", "Next observation.")
	_label("Elapsed", Rect2(504, 579, 190, 41), "", 16, UI.TEXT, true)
	_button("Event", Rect2(712, 580, 137, 39), "Go to event", "Inspect the limiting contact or nearest measured approach.")


func _summary() -> void:
	UI.panel(self, Rect2(876, 161, 390, 475))
	_label("Outcome", Rect2(894, 170, 354, 28), "SELECTED GRAVITY", 15, UI.SEA)
	_label("Headline", Rect2(892, 196, 356, 40), "—", 26, UI.TEXT)
	_label("Timing", Rect2(894, 236, 354, 26))
	_label("", Rect2(894, 273, 126, 23), "At sample", 14)
	_label("AltitudeLabel", Rect2(1020, 273, 104, 23), "Altitude", 14, UI.SUB, true)
	_label("SpeedLabel", Rect2(1127, 273, 121, 23), "Rel. speed", 14, UI.SUB, true)
	var channels := [["Combined", "Selected", UI.SEA], ["Kepler", "Primary only", UI.SUN], ["Forecast", "Atlas", Graph.BLUE]]
	for i in channels.size():
		var pair: Array = channels[i]
		var y := 297+i*29
		_label(pair[0]+"Label", Rect2(894, y, 118, 27), pair[1], 15, pair[2])
		_label(pair[0]+"Height", Rect2(1006, y, 118, 27), "—", 14, UI.TEXT, true)
		_label(pair[0]+"Speed", Rect2(1128, y, 120, 27), "—", 14, UI.TEXT, true)
	_button("Reference", Rect2(894, 395, 354, 32), "Difference from primary only  ⇄", "Switch the reference for position and velocity differences.")
	_label("Separation", Rect2(894, 431, 179, 28), "—", 14, UI.TEXT)
	_label("Velocity", Rect2(1072, 431, 176, 28), "—", 14, UI.TEXT, true)
	_label("Quality", Rect2(894, 469, 354, 27), "NUMERICAL CHECK", 14, UI.SEA)
	_label("Steps", Rect2(894, 497, 354, 25))
	for row in [["PositionError", "Position estimate", 522], ["VelocityError", "Velocity estimate", 548],
			["Bracket", "Event bracket", 574], ["Motion", "Motion bounds", 600]]:
		_label("", Rect2(894, row[2], 170, 24), row[1])
		_label(row[0], Rect2(1060, row[2], 188, 24), "—", 14, UI.TEXT, true)


func _footer() -> void:
	UI.panel(self, Rect2(14, 645, 1252, 65))
	_label("Notice", Rect2(32, 650, 1043, 26), "", 15, UI.SUN)
	_label("", Rect2(32, 677, 1043, 26), "Coast only. Spherical bodies, no thrust, drag or terrain. Velocity changes affect this comparison only.", 14)
	_button("PreviousNote", Rect2(1085, 660, 40, 36), "‹", "Previous model note.")
	_label("Page", Rect2(1129, 660, 76, 36)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("NextNote", Rect2(1209, 660, 40, 36), "›", "Next model note.")
