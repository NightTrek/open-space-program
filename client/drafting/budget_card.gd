extends Control
## The same projection and units are used on the bench and in flight.
const UI := preload("res://client/program/palette.gd")
const Catalog := preload("res://core/parts/catalog.gd")


func _label(host: Control, rect: Rect2, copy: String, points: int, color: Color, right := true) -> Label:
	var label := UI.text(host, rect, copy, points, color, right)
	label.mouse_filter = MOUSE_FILTER_PASS
	label.tooltip_text = copy
	return label


func _contents(label: Label, breakdown: Dictionary) -> void:
	var amounts := PackedStringArray()
	for species in breakdown:
		var kg: float = breakdown[species]
		if kg >= 0.005:
			amounts.append("%s   %.2f kg" % [Catalog.species_name(species), kg])
	if amounts:
		label.tooltip_text = "\n".join(amounts)


func _motors(motors: Dictionary) -> String:
	if motors.is_empty():
		return "Release only"
	var counts := {}
	for motor in motors.values():
		counts[motor] = counts.get(motor, 0) + 1
	var groups := PackedStringArray()
	for motor in counts:
		groups.append("%d × %s" % [counts[motor], motor] if counts[motor] > 1 else motor)
	return ", ".join(groups)


func _stage(rows: Control, stage: Dictionary, index: int) -> void:
	var y := 76 * index
	UI.panel(rows, Rect2(0, y, 484, 70), UI.PANEL)
	var title := "Stage %d" % stage.index
	if stage.current:
		title += "  ·  Now"
	_label(rows, Rect2(11, y + 5, 147, 30), title, 15, UI.TEXT, false)
	var usable := _label(rows, Rect2(154, y + 5, 96, 30), "%.2f" % stage.usable_kg, 15, UI.TEXT)
	_contents(usable, stage.consumed_kg)
	var color := UI.SUN if stage.trapped_kg >= 0.005 else UI.SUB
	var trapped := _label(rows, Rect2(253, y + 5, 101, 30), "%.2f" % stage.trapped_kg, 15, color)
	_contents(trapped, stage.residual_kg)
	_label(rows, Rect2(355, y + 5, 117, 30), "%.0f m/s" % stage.dv_mps, 16, UI.SEA).name = "Delta%d" % index
	_label(rows, Rect2(11, y + 35, 225, 27), _motors(stage.motors), 14, UI.SUB, false).name = "Motors%d" % index
	var details := "%.2f kg start    ·    %.1f s" % [stage.mass_kg, stage.burn_s]
	_label(rows, Rect2(236, y + 35, 236, 27), details, 14, UI.SUB)


func present(budget: Dictionary) -> void:
	size = Vector2(504, 402)
	UI.text(self, Rect2(0, 0, 256, 34), "Vacuum Δv", 20)
	UI.text(self, Rect2(256, 0, 248, 34), "%.0f m/s" % budget.dv_mps, 21, UI.SEA, true).name = "Total"
	UI.text(self, Rect2(0, 38, 84, 30), "Usable", 15, UI.SUB)
	_label(self, Rect2(84, 38, 151, 30), "%.2f kg" % budget.usable_kg, 16, UI.TEXT).name = "Usable"
	UI.text(self, Rect2(265, 38, 85, 30), "Trapped", 15, UI.SUB)
	var color := UI.SUN if budget.trapped_kg >= 0.005 else UI.TEXT
	_label(self, Rect2(350, 38, 154, 30), "%.2f kg" % budget.trapped_kg, 16, color).name = "Trapped"
	UI.text(self, Rect2(11, 76, 136, 28), "Burn order", 14, UI.SUB)
	UI.text(self, Rect2(148, 76, 102, 28), "Usable kg", 14, UI.SUB, true)
	UI.text(self, Rect2(253, 76, 101, 28), "Trapped kg", 14, UI.SUB, true)
	var simultaneous: bool = budget.stages.any(func(s): return s.motors.size() > 1)
	UI.text(self, Rect2(355, 76, 117, 28), "Net vacuum Δv" if simultaneous else "Vacuum Δv", 14, UI.SUB, true)
	var scroll := ScrollContainer.new()
	scroll.name = "Stages"
	scroll.position = Vector2(0, 107)
	scroll.size = Vector2(504, 157)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var rows := Control.new()
	rows.name = "Rows"
	rows.custom_minimum_size = Vector2(484, 76 * budget.stages.size())
	scroll.add_child(rows)
	for i in budget.stages.size():
		_stage(rows, budget.stages[i], i)
	if budget.stages.is_empty():
		UI.text(rows, Rect2(8, 24, 468, 32), "No enabled motors or releases on this vehicle.", 15, UI.SUB)
	var note := "Full throttle to depletion. Fixed attitude and neutral gimbal within each stage. Turns between stages. Excludes gravity, air and spool-up."
	if simultaneous:
		note = "All motors fire together at full power. Opposing thrust cancels. Guidance can select jets. Fixed attitude and neutral gimbal per stage. Turns between stages. No gravity, air or spool-up."
	var label := UI.text(self, Rect2(0, 270, 504, 66), note, 14, UI.SUB)
	label.name = "Assumptions"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note = "Trapped fuel and oxidizer leave with a release or remain after the last burn. Hover over usable or trapped kg for the breakdown."
	label = UI.text(self, Rect2(0, 340, 504, 56), note, 14, UI.SUB)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
