extends Control
## Compare the present pair with two isolated vehicles at the predicted cutoff.
## Every measured quantity below comes from the same selected physical sample.
const UI = preload("res://client/program/palette.gd")
const Inputs = preload("res://client/controls/inputs.gd")
const Observer = preload("res://client/berthing/observer.gd")
const Glass = preload("res://client/berthing/glass.gd")
signal tapped(code: String)
var eye := Observer.new()


func describe(button: Button, help: String) -> void:
	button.tooltip_text = help
	button.accessibility_description = help


func _button(id: String, rect: Rect2, label: String, help := "") -> Button:
	var button := UI.button(self, id, rect, label, tapped.emit.bind(id), false, 15)
	describe(button, help)
	return button


func _view_button(group: ButtonGroup, id: String, rect: Rect2, label: String, help := "") -> void:
	var button := _button(id, rect, label, help)
	button.toggle_mode = true
	button.button_group = group
	var bar := ColorRect.new()
	bar.name = "Selection"
	bar.color = UI.SEA
	bar.position = Vector2(15, rect.size.y - 5)
	bar.size = Vector2(rect.size.x - 30, 2)
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(bar)


func _label(id: String, rect: Rect2, points := 15, shade := UI.TEXT, right := false) -> Label:
	var item := UI.text(self, rect, "", points, shade, right)
	item.name = id
	return item


func _ready() -> void:
	size = Vector2(1280, 724)
	UI.panel(self, Rect2(14, 8, 1252, 46))
	_button("Back", Rect2(24, 15, 107, 32), "‹  Pairing", "Return to the collar selector")
	UI.text(self, Rect2(150, 9, 235, 44), "Approach planner", 21)
	_label("Crew", Rect2(384, 10, 527, 42), 16, UI.SEA)
	var views := ButtonGroup.new()
	_view_button(views, "Live", Rect2(945, 15, 138, 32), "Live", "Show the two live vehicles.")
	_view_button(views, "Arrival", Rect2(1092, 15, 158, 32), "Rehearsal")
	UI.panel(self, Rect2(14, 66, 756, 442), UI.PANEL)
	eye.name = "Preview"
	eye.position = Vector2(15, 67)
	eye.size = Vector2(754, 440)
	add_child(eye)
	UI.panel(self, Rect2(14, 518, 756, 80))
	var titles := ["Axial gap", "Side offset", "Closing speed", "Tilt", "Relative speed"]
	for i in titles.size():
		var x := 32 + 148 * i
		UI.text(self, Rect2(x, 525, 144, 26), titles[i], 14, UI.SUB)
		_label("Measure%d" % i, Rect2(x, 551, 142, 35), 17)
	_timing()
	_cost()
	_actions()


func _timing() -> void:
	UI.panel(self, Rect2(782, 66, 484, 167))
	UI.text(self, Rect2(800, 75, 184, 27), "APPROACH TARGET", 14, UI.SEA)
	_label("Status", Rect2(984, 75, 264, 27), 14, UI.TEXT, true)
	var fields := [
		["Delay", "Depart in · s", "60", "Seconds until the first maneuver begins"],
		["Span", "Flight time · s", "210", "Time between the two scheduled burns"],
		["Gap", "Stop short · m", "48", "Distance between the collars along the receiver's axis"]]
	for i in fields.size():
		var x := 800 + 153 * i
		var row: Array = fields[i]
		UI.text(self, Rect2(x, 107, 145, 24), row[1], 14, UI.SUB)
		var field := Inputs.field(self, row[0], Rect2(x, 135, 141, 35), "", row[2])
		field.tooltip_text = row[3]
	_label("Supply", Rect2(800, 178, 448, 43), 15)
	_label("Comparison", Rect2(800, 201, 448, 23), 14, UI.SEA).hide()


func _cost() -> void:
	UI.panel(self, Rect2(782, 243, 484, 182))
	UI.text(self, Rect2(800, 251, 235, 27), "TWO FINITE BURNS", 14, UI.SEA)
	_label("Outcome", Rect2(983, 251, 265, 27), 14, UI.TEXT, true)
	var cols := ["Start T+ · s", "Δv · m/s", "Burn · s", "Fuel · kg"]
	for i in cols.size():
		var x := 797 + 111 * i
		UI.text(self, Rect2(x, 284, 104, 22), cols[i], 14, UI.SUB, true)
		for j in 2:
			_label("Row%d%d" % [j, i], Rect2(x, 310 + j * 35, 104, 31), 16, UI.TEXT, true)
	_label("HandoffTime", Rect2(800, 387, 448, 27), 15, UI.SUB)
	UI.panel(self, Rect2(782, 436, 484, 162))
	UI.text(self, Rect2(800, 445, 230, 27), "PREDICTED HANDOFF", 14, UI.SEA)
	_label("Passes", Rect2(1022, 445, 225, 27), 14, UI.SUB, true)
	for i in 3:
		UI.text(self, Rect2(800, 480 + 35 * i, 202, 30),
			["Position error", "Velocity error", "Transfer propellant"][i], 15, UI.SUB)
		_label("Error%d" % i, Rect2(1002, 480 + 35 * i, 241, 30), 17, UI.TEXT, true)


func _actions() -> void:
	UI.panel(self, Rect2(14, 609, 1252, 102))
	_label("Notice", Rect2(32, 616, 1216, 32), 15, UI.SEA)
	_button("Solve", Rect2(30, 657, 224, 40), "Rehearse")
	_button("Use", Rect2(266, 657, 230, 40), "Load both burns")
	_button("Arm", Rect2(508, 657, 140, 40), "Arm", "Hand the chaser to its burn controller")
	_button("Fly", Rect2(660, 657, 283, 40), "Advance to handoff")
	_button("Handoff", Rect2(955, 657, 292, 40), "Take control of both", "End both pilots, cut controllable thrust and enter docking")


func emphasize(id: String, bright: bool) -> void:
	UI.paint(get_node(id), UI.SEA if bright else UI.EDGE, UI.DARK if bright else UI.TEXT)


func _show_view(button: Button, selected: bool) -> void:
	button.set_pressed_no_signal(selected)
	button.get_node("Selection").visible = selected
	button.accessibility_name = button.text + (", selected" if selected else "")
	UI.paint(button, Color("194842") if selected else UI.EDGE, UI.SEA if selected else UI.TEXT)


func sample(pair, prediction: bool) -> void:
	var view: Dictionary = pair.view()
	eye.sync(pair, view)
	$Status.text = "%s    T+%.2f s" % ["Rehearsal" if prediction else "Live", view.elapsed_s]
	$Measure0.text = Glass.length_text(view.gap_m)
	$Measure1.text = Glass.length_text(view.lateral_m)
	$Measure2.text = "%+.4f m/s" % view.closure_mps
	$Measure3.text = "%.2f°" % view.alignment_deg
	$Measure4.text = "%.4f m/s" % view.speed_mps
	_show_view($Live, not prediction)
	_show_view($Arrival, prediction)


func costs(shot: Dictionary, spent_kg: float, live: bool) -> void:
	$Outcome.text = ""
	$HandoffTime.text = "Start times use the chaser’s launch clock."
	$Passes.text = ""
	for j in 2:
		var row := ["—", "—", "—", "—"]
		if shot:
			var burn: Dictionary = shot.history[j]
			row = ["%.2f" % burn.started_s, "%.3f" % burn.achieved_mps,
				"%.3f" % (burn.ended_s - burn.started_s), "%.3f" % burn.used_kg]
		for i in 4:
			var field: Label = get_node("Row%d%d" % [j, i])
			field.text = row[i]
			field.tooltip_text = field.text
	if shot:
		$HandoffTime.text = "Handoff  T+%.3f s    ·    Target  T+%.3f s" % [shot.epoch_s, shot.receiver_age_s]
		$Outcome.text = "Converged" if shot.converged else "Closest trial"
		$Passes.text = "%d trials" % shot.trials if shot.trials != 1 else "1 trial"
	$Error0.text = Glass.length_text(shot.distance_m) if shot else "—"
	$Error1.text = "%.5f m/s" % shot.speed_mps if shot else "—"
	$Error2.tooltip_text = "Transfer cost estimated on the chaser"
	$Error2.text = "%.3f kg" % shot.fuel_kg if shot else "—"
	if live and shot:
		$Error2.tooltip_text = "Used so far / predicted total"
		$Error2.text = "%.3f / %.3f kg" % [spent_kg, shot.fuel_kg]


func advise(message: String, warning := false) -> void:
	$Notice.text = message
	$Notice.tooltip_text = message
	$Notice.add_theme_color_override("font_color", UI.SUN if warning else UI.SEA)
