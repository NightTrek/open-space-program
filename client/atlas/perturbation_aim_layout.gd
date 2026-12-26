extends Control
## Private study over the Gravity page. All positions are below the
## global navigation, in the same canvas units as the underlying desk.
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Settings = preload("res://client/atlas/perturbation_settings.gd")
const Chart = preload("res://client/atlas/perturbation_aim_chart.gd")
const Units = Chart.Units
const AXES := ["Forward", "Outward", "Normal"]
const FIELDS := {"Low":"lower_mps", "High":"upper_mps", "Intervals":"intervals",
	"Altitude":"target_altitude_m", "Tolerance":"altitude_tolerance_m", "Resolution":"speed_tolerance_mps"}
signal action(id: String)
signal edited
var chart := Chart.new()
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


func _field(id: String, title: String, x: int, width: int, tip: String) -> void:
	_label(id + "Label", Rect2(x, 74, width, 25), title)
	var box := Fields.field(self, id, Rect2(x, 101, width, 38), "", "", 16)
	box.accessibility_name = title
	box.accessibility_description = tip
	box.tooltip_text = tip
	box.text_changed.connect(func(_copy): edited.emit())
	box.text_submitted.connect(func(_copy): action.emit("Submit"))
	focus_order.append(box)


func _ready() -> void:
	size = Vector2(1280, 724)
	mouse_filter = MOUSE_FILTER_STOP
	var backdrop := ColorRect.new()
	backdrop.color = UI.DARK
	backdrop.size = size
	add_child(backdrop)
	UI.panel(self, Rect2(14, 8, 1252, 52))
	_button("Back", Rect2(26, 16, 123, 36), "‹  Gravity", "Discard this search and return to the comparison.")
	_label("", Rect2(168, 12, 179, 42), "Aim a flyby", 22, UI.TEXT)
	_label("Route", Rect2(353, 12, 429, 42), "", 17, UI.SEA)
	_label("Interval", Rect2(788, 12, 458, 42), "", 15, UI.SUB, true)
	_controls()
	_history()
	_inspector()
	UI.panel(self, Rect2(14, 645, 1252, 65))
	_label("Notice", Rect2(31, 650, 968, 26), "", 15, UI.SUN)
	_label("", Rect2(31, 677, 968, 26), "Ideal spheres. No thrust, drag or terrain. Preview changes only this gravity comparison and leaves the flight plan intact.", 14)
	_button("Preview", Rect2(1007, 656, 241, 43), "Preview in Gravity", "Recompute the original gravity study using the proposed component.", true)
	hide()


func _controls() -> void:
	UI.panel(self, Rect2(14, 69, 1252, 113))
	_label("", Rect2(30, 74, 300, 25), "Component to replace")
	_button("Forward", Rect2(30, 101, 95, 38), "Forward", "Along the initial velocity. Negative values reduce speed.")
	_button("Outward", Rect2(131, 101, 96, 38), "Outward", "Perpendicular to the initial velocity and away from the primary.")
	_button("Normal", Rect2(233, 101, 91, 38), "Normal", "Along the orbital angular momentum.")
	_field("Low", "Low  /  m/s", 338, 99, "Lower bound of the signed replacement component.")
	_field("High", "High  /  m/s", 446, 99, "Upper bound of the signed replacement component.")
	_field("Intervals", "Intervals", 554, 90, "Number of initial subdivisions across the interval. More intervals can expose additional solutions.")
	_field("Altitude", "Altitude  /  km", 653, 133, "Desired altitude above the target sphere at the first interior minimum.")
	_field("Tolerance", "Max miss  /  m", 795, 112, "Requested altitude tolerance in metres.")
	_field("Resolution", "Stop width  /  m/s", 916, 138, "Velocity interval at which to stop refining an unresolved bracket.")
	_button("Run", Rect2(1065, 100, 183, 40), "Search", "Evaluate the interval and refine candidate passes in the background.", true)
	_label("Basis", Rect2(30, 145, 1218, 28), "", 15)


func _history() -> void:
	UI.panel(self, Rect2(14, 192, 784, 444))
	_label("ChartTitle", Rect2(30, 200, 371, 35), "", 16, UI.TEXT)
	_label("Count", Rect2(405, 200, 122, 35), "", 14, UI.SUB, true)
	_button("Previous", Rect2(539, 200, 42, 34), "‹", "Inspect the previous trial.")
	_button("Next", Rect2(588, 200, 42, 34), "›", "Inspect the next trial.")
	_button("Best", Rect2(637, 200, 144, 34), "Go to match", "Inspect the solver's selected first pass.")
	chart.name = "Chart"
	chart.position = Vector2(30, 245)
	chart.size = Vector2(752, 376)
	add_child(chart)
	focus_order.append(chart)


func _inspector() -> void:
	UI.panel(self, Rect2(808, 192, 458, 444))
	_label("Trial", Rect2(827, 202, 420, 28), "SELECT A TRIAL", 15, UI.SEA)
	_label("Reading", Rect2(826, 230, 422, 40), "—", 26, UI.TEXT)
	_label("Time", Rect2(827, 269, 420, 26), "", 15)
	for pair in [["Value", "Component", 307], ["Miss", "Signed miss", 336], ["Uncertainty", "Uncertainty", 365]]:
		_label(pair[0]+"Label", Rect2(827, pair[2], 165, 26), pair[1], 15)
		_label(pair[0], Rect2(993, pair[2], 254, 26), "—", 15, UI.TEXT, true)
	var rule := ColorRect.new()
	rule.size = Vector2(419, 1)
	rule.position = Vector2(827, 402)
	rule.color = UI.EDGE
	add_child(rule)
	_label("Outcome", Rect2(827, 412, 420, 28), "", 15, UI.SEA)
	_label("Proposal", Rect2(825, 441, 424, 40), "—", 24, UI.TEXT)
	_label("Totals", Rect2(827, 484, 420, 27), "", 15)
	_label("Effort", Rect2(827, 511, 420, 27))
	var explanation := _label("Reason", Rect2(827, 545, 420, 79), "", 15)
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	explanation.vertical_alignment = VERTICAL_ALIGNMENT_TOP


func _show(id: String, copy: String, color := UI.SUB, tip := "") -> void:
	var item: Label = get_node(id)
	item.text = copy
	item.add_theme_color_override("font_color", color)
	item.mouse_filter = MOUSE_FILTER_PASS
	item.tooltip_text = copy + "\n" + tip if tip else copy
	item.accessibility_name = copy
	item.accessibility_description = tip


func _running(active: bool) -> void:
	$Run.text = "Cancel" if active else "Search"
	$Run.tooltip_text = "Cancel this search and keep its completed trials for inspection." if active else "Search the interval for a first pass at the requested altitude."
	$Run.accessibility_name = $Run.text
	$Run.accessibility_description = $Run.tooltip_text
	UI.paint($Run, UI.SUN if active else UI.SEA, UI.DARK)
