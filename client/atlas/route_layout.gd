extends Control
## Transfer time grid and a read-only receipt for a selected arc.
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Grid = preload("res://client/atlas/route_grid.gd")
signal action(id: String)
signal inputs_changed
var grid := Grid.new()
var _fields := {}


func _button(id: String, rect: Rect2, title: String, tip: String, accent := false) -> void:
	var item := UI.button(self, id, rect, title, action.emit.bind(id), accent, 15)
	item.tooltip_text = tip


func _label(key: String, rect: Rect2, value: String, px := 15, ink := UI.TEXT, right := false) -> Label:
	var item := UI.text(self, rect, value, px, ink, right)
	if key:
		item.name = key
	return item


func _input_field(id: String, text: String, x: int, tip: String) -> void:
	_label(id + "Label", Rect2(x, 76, 182, 23), text, 14, UI.SUB)
	var field := Fields.field(self, id, Rect2(x, 104, 170, 35), "seconds", "", 16)
	field.tooltip_text = tip
	field.text_changed.connect(func(_value): inputs_changed.emit())
	field.text_submitted.connect(func(_value): field.release_focus())
	_fields[id] = field


func _row(id: String, caption: String, y: int, ink := UI.TEXT) -> void:
	_label(id + "Label", Rect2(924, y, 132, 24), caption, 14, UI.SUB)
	_label(id, Rect2(1056, y, 190, 24), "—", 16, ink, true)


func _ready() -> void:
	size = Vector2(1280, 724)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var backdrop := ColorRect.new()
	backdrop.color = UI.DARK
	backdrop.size = size
	add_child(backdrop)
	UI.panel(self, Rect2(14, 8, 1252, 52))
	_button("Back", Rect2(27, 16, 107, 36), "‹  Atlas", "Leave this comparison without changing the route.")
	_label("", Rect2(156, 12, 267, 42), "Compare transfers", 22)
	_label("Route", Rect2(410, 14, 493, 38), "", 18, UI.SEA)
	_label("Profile", Rect2(901, 13, 345, 40), "", 15, UI.SUB, true)
	UI.panel(self, Rect2(14, 69, 1252, 82))
	_input_field("First", "First departure  /  s", 32, "Wait from the last solved vehicle tick before the first departure.")
	_input_field("Step", "Departure step  /  s", 226, "Seconds between columns.")
	_input_field("Duration", "First coast  /  s", 420, "Elapsed seconds from departure to sphere entry in the first row.")
	_input_field("Stride", "Coast step  /  s", 614, "Seconds between rows.")
	_button("Reset", Rect2(808, 100, 120, 39), "Suggested", "Search around the current estimated departure and time of flight.")
	_button("Search", Rect2(945, 100, 152, 39), "Search grid", "Try both directions for every departure and coast time.", true)
	_button("Zoom", Rect2(1108, 100, 138, 39), "Refine grid", "Halve the time intervals around this cell and run a new search.")
	UI.panel(self, Rect2(14, 160, 877, 475))
	_label("", Rect2(33, 166, 216, 32), "TOTAL Δv   /   m/s", 15, UI.SEA)
	_label("Counts", Rect2(253, 166, 616, 32), "", 15, UI.SUB, true)
	grid.name = "Grid"
	grid.position = Vector2(32, 207)
	grid.size = Vector2(844, 366)
	add_child(grid)
	_label("", Rect2(33, 575, 838, 23), "•  Two paths in cell      ↑  Above available Δv      —  No valid encounter in this search", 14, UI.SUB)
	_label("Legend", Rect2(33, 601, 838, 23), "Brighter cells cost less. Choose a cell to inspect the timing of both burns.", 14, UI.SUB)
	UI.panel(self, Rect2(901, 160, 365, 475))
	_label("", Rect2(924, 165, 310, 29), "SELECTED PATH", 14, UI.SEA)
	_label("Cost", Rect2(922, 191, 320, 49), "—", 30)
	_label("Balance", Rect2(924, 238, 321, 25), "", 15, UI.SUB)
	_row("Departure", "Depart after", 277)
	_row("Entry", "Reach sphere", 306)
	_row("Capture", "Capture after", 335)
	_row("InitialBurn", "Departure Δv", 378)
	_row("LastBurn", "Capture Δv", 407)
	_row("Periapsis", "Low point", 436)
	_row("Direction", "Transfer sense", 465)
	_row("Escape", "Exit sphere", 292)
	_row("Correction", "Correction Δv", 392)
	_button("Alternate", Rect2(924, 502, 321, 34), "Other path", "Inspect the other direction of travel for these times.")
	_button("Cheapest", Rect2(924, 543, 154, 34), "Lowest Δv", "Select the lowest-cost result across this grid.")
	_button("Soonest", Rect2(1087, 543, 158, 34), "First arrival", "Select the earliest completed capture across this grid.")
	_button("Preview", Rect2(924, 585, 321, 38), "Show on atlas", "Replay the estimated burns without editing the live schedule.", true)
	UI.panel(self, Rect2(14, 645, 1252, 65))
	_label("Notice", Rect2(32, 650, 1015, 27), "", 16)
	_label("", Rect2(32, 677, 1015, 26), "Impulse estimates only. Use Fly rehearsal on the atlas to test engine duration, propellant and pointing.", 14, UI.SUB)
	_label("CourseLabel", Rect2(1060, 648, 186, 21), "Correction  /  % of coast", 14, UI.SUB)
	var course := Fields.field(self, "Course", Rect2(1060, 671, 186, 32), "percent", "", 15)
	course.tooltip_text = "Place the midcourse burn between escape and destination entry. 50 is halfway."
	course.text_changed.connect(func(_value): inputs_changed.emit())
	course.text_submitted.connect(func(_value): course.release_focus())
	_fields.Course = course


func _configure(sibling: bool) -> void:
	var offsets := {"Departure": 277, "Entry": 306, "Capture": 335, "InitialBurn": 378,
		"LastBurn": 407, "Periapsis": 436, "Direction": 465}
	if sibling:
		offsets = {"Departure": 268, "Escape": 293, "Entry": 318, "Capture": 343,
			"InitialBurn": 368, "Correction": 393, "LastBurn": 418, "Periapsis": 443, "Direction": 468}
	for key in ["Departure", "Escape", "Entry", "Capture", "InitialBurn", "Correction", "LastBurn", "Periapsis", "Direction"]:
		for suffix in ["", "Label"]:
			var item := get_node(key + suffix) as Label
			item.visible = key in offsets
			if item.visible:
				item.position.y = offsets[key]
	$DurationLabel.text = "After escape  /  s" if sibling else "First coast  /  s"
	$Duration.tooltip_text = "First row in seconds from escape to destination sphere entry." if sibling else \
		"Elapsed seconds from departure to sphere entry in the first row."
	$Legend.text = "The coast runs from escape to entry. The three burns are departure, correction and capture." if sibling else \
		"Brighter cells cost less. Choose a cell to inspect the timing of both burns."
	$Course.visible = sibling
	$CourseLabel.visible = sibling
	$Notice.size.x = 1015 if sibling else 1214
	grid.from_escape = sibling


func _notice(message: String, tint := UI.SUB) -> void:
	$Notice.text = message
	$Notice.tooltip_text = message
	$Notice.add_theme_color_override("font_color", tint)


func _set_values(start: Dictionary) -> void:
	for id in ["First", "Step", "Duration", "Stride"]:
		var key: String = {"First": "wait_s", "Step": "step_s", "Duration": "duration_s", "Stride": "stride_s"}[id]
		_fields[id].text = String.num(start[key], 10)


func _read_field(id: String) -> float:
	var entered: String = _fields[id].text.strip_edges()
	return entered.to_float() if entered.is_valid_float() else NAN
