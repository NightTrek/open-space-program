extends Control
## Layout and editable fields. The host owns the campaign and handles actions.
const UI = preload("res://client/program/palette.gd")
const Diagram = preload("res://client/service/strip.gd")
const SOFT := Color("11293b")
const CURRENT := Color("15404e")
const ROWS := 4
const RECEIPTS := 5
const INPUTS := {"Name": "name", "Amount": "grams", "Price": "price_mcr_g", "Budget": "budget_mcr",
	"First": "first_s", "Repeat": "period_s", "Lead": "lead_s", "Window": "window_s",
	"Deadline": "deadline_s", "Report": "report_s", "Turnaround": "turnaround_s"}
const PICKERS := {"Vehicle": "tag", "Origin": "origin", "Destination": "destination", "Cargo": "cargo_id"}
var _labels := {}
var _buttons := {}
var _fields := {}
var _diagram := Diagram.new()


func _button(id: String, rect: Rect2, copy: String, callback: Callable, font := 15) -> Button:
	var n := UI.button(self, id, rect, copy, callback.bind(id), false, font)
	n.clip_text = true
	_buttons[id] = n
	return n


func _label(id: String, rect: Rect2, size_px := 15, color := UI.TEXT, right := false) -> Label:
	var n := UI.text(self, rect, "", size_px, color, right)
	n.name = id
	_labels[id] = n
	return n


func _field(id: String, rect: Rect2, tooltip: String, on_change: Callable) -> LineEdit:
	var field := LineEdit.new()
	field.name = id
	field.position = rect.position
	field.size = rect.size
	field.tooltip_text = tooltip
	field.select_all_on_focus = true
	field.add_theme_color_override("font_color", UI.TEXT)
	field.add_theme_color_override("caret_color", UI.SEA)
	field.add_theme_color_override("font_placeholder_color", UI.SUB)
	field.add_theme_font_size_override("font_size", 15)
	for skin in ["normal", "focus"]:
		var look := UI.box(UI.DARK, 7, UI.SEA if skin == "focus" else UI.EDGE)
		look.content_margin_left = 10
		look.content_margin_right = 10
		field.add_theme_stylebox_override(skin, look)
	field.text_changed.connect(on_change.bind(id))
	field.text_submitted.connect(func(_value): field.release_focus())
	_fields[id] = field
	add_child(field)
	return field


func _header(click: Callable, edit: Callable) -> void:
	UI.text(self, Rect2(21, 86, 330, 49), "Supply services", 28)
	_label("Clock", Rect2(355, 89, 231, 43), 16, UI.SUB, true)
	_field("JumpSpan", Rect2(614, 92, 116, 37), "Simulated seconds to advance", edit).text = "600"
	_button("Jump", Rect2(739, 92, 141, 37), "Advance  ·  s", click)
	_button("NextEvent", Rect2(889, 92, 155, 37), "Next event", click)
	_button("Desk", Rect2(1096, 92, 163, 37), "Program desk", click)


func _sidebar(click: Callable) -> void:
	UI.panel(self, Rect2(20, 148, 267, 629), UI.PANEL)
	_label("Lines", Rect2(35, 162, 147, 36), 19)
	_button("New", Rect2(193, 161, 79, 37), "+ New", click)
	for i in ROWS:
		var y := 213 + i * 94
		var b := _button("Line%d" % i, Rect2(34, y, 239, 87), "", click)
		b.tooltip_text = "Inspect this service and its departures"
		_label("LineName%d" % i, Rect2(46, y + 6, 215, 26), 16)
		_label("LineRoute%d" % i, Rect2(46, y + 32, 215, 22), 14, UI.SUB)
		_label("LineStatus%d" % i, Rect2(46, y + 56, 215, 24), 14, UI.SEA)
	_label("Empty", Rect2(40, 226, 225, 160), 16, UI.SUB).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button("PrevPage", Rect2(35, 595, 48, 34), "‹", click, 20)
	_label("Page", Rect2(85, 595, 138, 34), 14, UI.SUB).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("NextPage", Rect2(224, 595, 48, 34), "›", click, 20)
	for i in 3:
		var y := 647 + 38 * i
		UI.text(self, Rect2(36, y, 108, 26), ["Carrier cash", "Held for trips", "Trips paid"][i], 14, UI.SUB)
		_label(["Carrier", "Held", "Earned"][i], Rect2(142, y, 130, 26), 14, UI.SUN if i == 1 else UI.SEA, true)


func _editor(click: Callable, edit: Callable, reverse: Callable) -> void:
	UI.panel(self, Rect2(299, 148, 527, 629), UI.PANEL)
	_label("Heading", Rect2(315, 160, 262, 35), 19)
	_label("Draft", Rect2(568, 160, 240, 35), 14, UI.SUN, true)
	var cells := [
		["Name", "Service name", "A label for the operations team"],
		["Vehicle", "Carrier", "Select an existing vehicle"],
		["Origin", "Origin", "Dispatch from this warehouse"],
		["Destination", "Customer", "This port pays for accepted freight"],
		["Cargo", "Commodity", "Select the stock to move"],
		["Amount", "Amount  ·  kg", "To the nearest gram, e.g. 120.125 kg"],
		["Price", "Price  ·  cr/kg", "Whole credits per kilogram, equivalent to milli-credits per gram"],
		["Budget", "Budget  ·  cr", "Optional buyer spending envelope for this service, including open holds"],
		["First", "First epoch  ·  s", "Absolute campaign second for the first dispatch"],
		["Repeat", "Repeat every  ·  s", "Interval between scheduled departures"],
		["Lead", "Reserve early  ·  s", "How long before departure to reserve stock"],
		["Window", "Window  ·  s", "How late the vehicle may leave under these terms"],
		["Deadline", "Due after  ·  s", "Time from scheduled departure through the final qualifying second"],
		["Report", "Report every  ·  s", "Check automatic arrivals on this interval"],
		["Turnaround", "Turnaround  ·  s", "Wait after full payment before a guided aircraft returns"],
		["Partial", "Partial loads", "Allow short loads and partial acceptance at the receiving port"],
		["Guidance", "Flight control", "An aircraft can fly both legs. You may take over at any time."],
	]
	for i in cells.size():
		var entry: Array = cells[i]
		var id: String = entry[0]
		var x := 315 + (i * 254 if i < 2 else ((i - 2) % 3) * 169)
		var y := 200 + ceili((i - 1) / 3.0) * 65
		var w := 240 if i < 2 else 155
		UI.text(self, Rect2(x, y, w, 22), entry[1], 14, UI.SUB)
		var box := Rect2(x, y + 23, w, 35)
		if INPUTS.has(id):
			_field(id, box, entry[2], edit)
		else:
			var control := _button(id, box, "", click, 14)
			control.tooltip_text = entry[2]
			if PICKERS.has(id):
				control.gui_input.connect(reverse.bind(id))
				control.tooltip_text += "\nClick for next, right-click for previous."
	_fields.Budget.placeholder_text = "No limit"
	_label("Quote", Rect2(315, 592, 496, 29), 15, UI.SEA)
	_label("Stock", Rect2(315, 621, 496, 25), 14, UI.SUB)
	_label("Notice", Rect2(315, 651, 496, 58), 14, UI.SUN).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button("Apply", Rect2(315, 719, 213, 41), "Schedule service", click)
	_button("Reset", Rect2(536, 719, 100, 41), "Reset", click)
	_button("Soon", Rect2(644, 719, 166, 41), "First in 60 s", click)


func _dispatch_card(click: Callable) -> void:
	UI.panel(self, Rect2(838, 148, 422, 629), UI.PANEL)
	_label("Trip", Rect2(854, 160, 255, 36), 19)
	_button("PrevTrip", Rect2(1157, 161, 40, 36), "‹", click, 20)
	_button("NextTrip", Rect2(1203, 161, 40, 36), "›", click, 20)
	_diagram.position = Vector2(854, 207)
	_diagram.size = Vector2(389, 48)
	_diagram.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_diagram)
	_label("LeftPort", Rect2(854, 256, 150, 25), 14, UI.SUB)
	_label("RightPort", Rect2(1093, 256, 150, 25), 14, UI.SUB, true)
	_label("VehicleName", Rect2(937, 256, 222, 25), 14, UI.SEA).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label("State", Rect2(854, 286, 389, 31), 17, UI.SEA)
	_label("Receipt", Rect2(854, 318, 389, 25), 14, UI.TEXT)
	_label("Actual", Rect2(854, 343, 389, 25), 14, UI.SUB)
	_label("Next", Rect2(854, 369, 389, 26), 14, UI.SUB)
	_button("Pause", Rect2(854, 403, 112, 37), "Pause", click, 14).tooltip_text = "Stop future reservations. Current orders continue."
	_button("Takeover", Rect2(974, 403, 138, 37), "Take over", click, 14)
	_button("Cancel", Rect2(1120, 403, 123, 37), "Cancel trip", click, 14).tooltip_text = "Release outstanding escrow. Loaded cargo stays aboard."
	_button("Retry", Rect2(854, 447, 186, 36), "Check again", click, 14)
	_button("Close", Rect2(1048, 447, 195, 36), "Stop all on line", click, 14).tooltip_text = "Disable the selected service and release its open orders."
	UI.text(self, Rect2(854, 495, 149, 36), "Service log", 18)
	_label("LogPage", Rect2(1007, 495, 135, 36), 14, UI.SUB, true)
	_button("Older", Rect2(1157, 495, 40, 36), "‹", click, 20)
	_button("Newer", Rect2(1203, 495, 40, 36), "›", click, 20)
	for i in RECEIPTS:
		var y := 542 + 42 * i
		_label("Date%d" % i, Rect2(854, y, 106, 34), 14, UI.SEA)
		_label("Log%d" % i, Rect2(963, y, 280, 34), 14)


func layout(click: Callable, edit: Callable, reverse: Callable) -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.position = Vector2(0, 72)
	bg.size = Vector2(1280, 728)
	bg.color = UI.DARK
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	_header(click, edit)
	_sidebar(click)
	_editor(click, edit, reverse)
	_dispatch_card(click)
