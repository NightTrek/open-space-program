extends Control
## One instrument. The view and its worker own no flight controls.
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Plot = preload("res://client/atlas/pass_plot.gd")
const PER_PAGE := 7
signal action(id: String)
signal inputs_changed
var chart := Plot.new()
var _fields := {}


func _button(id: String, rect: Rect2, copy: String, tip: String, accent := false) -> Button:
	var n := UI.button(self, id, rect, copy, action.emit.bind(id), accent, 15)
	n.tooltip_text = tip
	return n


func _label(key: String, rect: Rect2, value: String, px := 15, ink := UI.TEXT, right := false) -> Label:
	var n := UI.text(self, rect, value, px, ink, right)
	if key:
		n.name = key
	return n


func _field(id: String, text: String, x: int, tip: String) -> void:
	_label(id + "Label", Rect2(x, 71, 185, 24), text, 14, UI.SUB)
	var field := Fields.field(self, id, Rect2(x, 97, 165, 35), "", "", 15)
	field.tooltip_text = tip
	field.text_changed.connect(func(_copy): inputs_changed.emit())
	field.text_submitted.connect(func(_copy):
		field.release_focus()
		action.emit("Scan"))
	_fields[id] = field


func _metric(id: String, x: int, label: String, tint := UI.TEXT) -> void:
	_label("", Rect2(x, 538, 194, 24), label, 14, UI.SUB)
	_label(id, Rect2(x, 562, 196, 35), "—", 20, tint)


func _ready() -> void:
	size = Vector2(1280, 724)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var backdrop := ColorRect.new()
	backdrop.color = UI.DARK
	backdrop.size = size
	add_child(backdrop)
	UI.panel(self, Rect2(14, 8, 1252, 50))
	_button("Back", Rect2(26, 15, 107, 35), "‹  Atlas", "Leave this view without moving the map pin. Esc or M.")
	_label("", Rect2(153, 10, 191, 44), "Pass analysis", 22)
	_label("Title", Rect2(346, 10, 552, 44), "", 18, UI.SEA)
	_label("Profile", Rect2(899, 10, 345, 44), "", 15, UI.SUB, true)
	UI.panel(self, Rect2(14, 66, 1252, 78))
	_field("First", "Start  /  s", 32, "Seconds from the last integrated tick of the observer.")
	_field("Last", "End  /  s", 218, "End of the interval. Use the atlas span control to extend the trajectory.")
	_field("Seconds", "Time precision  /  s", 404, "Timing tolerance for resolving local maxima and minima.")
	_field("Metres", "Range precision  /  m", 590, "Distance tolerance for separating nearby passes.")
	_button("Reset", Rect2(783, 94, 139, 38), "Full range", "Scan the complete forecast with the current precision.")
	_button("Zoom", Rect2(936, 94, 141, 38), "Zoom to point", "Scan a smaller interval around the selected reading.")
	_button("Scan", Rect2(1091, 94, 154, 38), "Run scan", "Scan the shared interval or cancel the current search.", true)
	UI.panel(self, Rect2(14, 153, 841, 338))
	chart.name = "Plot"
	chart.position = Vector2(29, 169)
	chart.size = Vector2(810, 264)
	add_child(chart)
	_label("", Rect2(33, 438, 130, 23), "▼  Near pass", 14, UI.SEA)
	_label("", Rect2(164, 438, 159, 23), "▲  Peak range", 14, UI.SUN)
	_label("", Rect2(315, 438, 211, 23), "■  Burn or frame change", 14, Plot.LILAC)
	_label("", Rect2(526, 438, 144, 23), "○  Uncertain", 14, UI.SUN)
	_label("", Rect2(664, 438, 170, 23), "●  Edge or level", 14, Plot.BLUE, true)
	_label("Coverage", Rect2(33, 460, 803, 24), "", 14, UI.SUB)
	UI.panel(self, Rect2(14, 501, 841, 145))
	_label("Reading", Rect2(33, 505, 484, 30), "", 17, UI.SEA)
	var altitude := _label("Altitude", Rect2(324, 505, 252, 30), "", 16, Plot.BLUE)
	altitude.mouse_filter = Control.MOUSE_FILTER_PASS
	_label("Origin", Rect2(582, 505, 251, 30), "", 14, UI.SUB, true)
	_metric("Time", 33, "After solved tick")
	_metric("Range", 238, "Separation", UI.SEA)
	_metric("Speed", 442, "Relative speed")
	_metric("Closure", 644, "Closing rate")
	_label("Detail", Rect2(33, 602, 802, 31), "", 14, UI.SUB)
	UI.panel(self, Rect2(865, 153, 401, 493))
	_label("Count", Rect2(883, 161, 362, 30), "Events", 17)
	_label("", Rect2(889, 194, 130, 25), "Event", 14, UI.SUB)
	_label("", Rect2(1011, 194, 111, 25), "Time  /  s", 14, UI.SUB, true)
	_label("", Rect2(1127, 194, 111, 25), "Range", 14, UI.SUB, true)
	for i in PER_PAGE:
		var b := _button("Row" + str(i), Rect2(880, 223 + 43 * i, 371, 38), "", "")
		b.hide()
		UI.text(b, Rect2(10, 0, 117, 38), "", 14).name = "Kind"
		UI.text(b, Rect2(127, 0, 114, 38), "", 14, UI.TEXT, true).name = "Moment"
		UI.text(b, Rect2(244, 0, 114, 38), "", 14, UI.TEXT, true).name = "Distance"
	_button("Previous", Rect2(880, 534, 106, 35), "‹  Prev", "Previous page. Page Up.")
	_button("Next", Rect2(1145, 534, 106, 35), "Next  ›", "Next page. Page Down.")
	var page := _label("Page", Rect2(992, 534, 148, 35), "", 14)
	page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("Closest", Rect2(880, 583, 178, 45), "Nearest point", "Minimum including the interval edges.")
	_button("Farthest", Rect2(1072, 583, 179, 45), "Farthest point", "Maximum including the interval edges.")
	UI.panel(self, Rect2(14, 656, 1252, 58))
	_label("Notice", Rect2(32, 660, 996, 48), "", 15, UI.SUB)
	_button("Pin", Rect2(1045, 665, 202, 40), "Pin on atlas", "Return to this time on the map. The flight stays paused.", true)


func _notice(copy: String, tint := UI.SUB) -> void:
	$Notice.text = copy
	$Notice.add_theme_color_override("font_color", tint)


func _value(id: String) -> float:
	var text: String = _fields[id].text.strip_edges()
	return text.to_float() if text.is_valid_float() else NAN
