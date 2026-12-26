extends Control
## The same projection and units are used on the bench and in flight.
const UI := preload("res://client/program/palette.gd")
const Catalog := preload("res://core/parts/catalog.gd")
const Sheet := preload("res://client/drafting/library_menu.gd")
const ROW := 76
const SPECIES_PER_PAGE := 3
const LINE := 23
var _pages := []
var _page := -1
var _action: Button


func _label(host: Control, rect: Rect2, copy: String, points: int, color: Color, right := true) -> Label:
	var label := UI.text(host, rect, copy, points, color, right)
	label.mouse_filter = MOUSE_FILTER_PASS
	label.tooltip_text = copy
	return label


func _contents(label: Label, breakdown: Dictionary) -> Dictionary:
	var shown := {}
	var amounts := PackedStringArray()
	for species in breakdown:
		var kg: float = breakdown[species]
		if kg >= 0.005:
			shown[species] = "%.2f kg" % kg
			amounts.append("%s   %s" % [Catalog.species_name(species), shown[species]])
	if amounts:
		label.tooltip_text = "\n".join(amounts)
	return shown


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
	var y := ROW * index
	UI.panel(rows, Rect2(0, y, 484, 70), UI.PANEL)
	var title := "Stage %d" % stage.index
	if stage.current:
		title += "  ·  Now"
	_label(rows, Rect2(11, y + 5, 147, 30), title, 15, UI.TEXT, false)
	var usable := _label(rows, Rect2(154, y + 5, 96, 30), "%.2f" % stage.usable_kg, 15, UI.TEXT)
	usable.name = "Usable%d" % index
	var used := _contents(usable, stage.consumed_kg)
	var color := UI.SUN if stage.trapped_kg >= 0.005 else UI.SUB
	var trapped := _label(rows, Rect2(253, y + 5, 101, 30), "%.2f" % stage.trapped_kg, 15, color)
	trapped.name = "Trapped%d" % index
	var left := _contents(trapped, stage.residual_kg)
	_label(rows, Rect2(355, y + 5, 117, 30), "%.0f m/s" % stage.dv_mps, 16, UI.SEA).name = "Delta%d" % index
	_label(rows, Rect2(11, y + 35, 225, 27), _motors(stage.motors), 14, UI.SUB, false).name = "Motors%d" % index
	var details := "%.2f kg start    ·    %.1f s" % [stage.mass_kg, stage.burn_s]
	_label(rows, Rect2(236, y + 35, 236, 27), details, 14, UI.SUB)
	# Any number of species can share a stage. Page only the displayed
	# amounts, keeping each species' usable and trapped shares together.
	var species := used.merged(left).keys()
	for first in range(0, species.size(), SPECIES_PER_PAGE):
		var rows_on_page := []
		for id in species.slice(first, first + SPECIES_PER_PAGE):
			rows_on_page.append([Catalog.species_name(id), used.get(id, "0.00 kg"), left.get(id, "0.00 kg")])
		_pages.append({"title": title, "number": stage.index, "top": y, "rows": rows_on_page})


## The host owns the native button so its existing focus order can include
## this command. No shortcut remains active when another page covers it.
func add_details() -> Button:
	if _pages.is_empty():
		return null
	var rect := Rect2(position + Vector2(0, 364), Vector2(504, 36))
	_action = UI.button(get_parent(), "StageFuels", rect, "", _next, false, 15)
	_action.gui_input.connect(_pad_accept)
	Sheet._paint(_action, Color("314039"), Sheet.LIME)
	_caption()
	return _action


# A mapped press already belongs to the native button.
func _pad_accept(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A and event.pressed \
			and not event.is_action_pressed("ui_accept") and _action.has_focus() \
			and _action.is_visible_in_tree() and not _action.disabled:
		_action.accept_event()
		_action.pressed.emit()


func _caption() -> void:
	if _page + 1 == _pages.size():
		_action.text = "‹   Back to assumptions"
	else:
		var number: int = _pages[_page + 1].number
		var prefix := ""
		if _page >= 0:
			prefix = "More   ·   " if number == _pages[_page].number else "Next   ·   "
		_action.text = prefix + "Stage %d propellants   ›" % number
	_action.accessibility_name = _action.text
	_action.tooltip_text = "Inspect each stage or hover over its usable and trapped amounts." \
		if _page < 0 else $Assumptions.text
	if _page < 0:
		_action.accessibility_description = _action.tooltip_text


func _next() -> void:
	if not is_visible_in_tree():
		return
	if has_node("Breakdown"):
		$Breakdown.free()
	_page = -1 if _page + 1 == _pages.size() else _page + 1
	$Assumptions.visible = _page < 0
	$Residual.visible = _page < 0
	_caption()
	if _page < 0:
		return
	var page: Dictionary = _pages[_page]
	if page.top < $Stages.scroll_vertical or page.top + 70 > $Stages.scroll_vertical + $Stages.size.y:
		$Stages.scroll_vertical = page.top
	var table := Control.new()
	table.name = "Breakdown"
	table.position = Vector2(0, 270)
	table.size = Vector2(504, LINE * (SPECIES_PER_PAGE + 1))
	add_child(table)
	# Manual scrolling leaves the selected stage pinned below the list.
	var title: String = page.title
	if _pages.size() > 1:
		title += "  ·  %d of %d" % [_page + 1, _pages.size()]
	# Usable ends at x=354 like the amounts below. Reserve its measured
	# text width so long stage numbers can use the rest of the header.
	var heading := "Usable"
	var font := table.get_theme_font("font", "Label")
	var width := ceilf(font.get_string_size(heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
	UI.text(table, Rect2(0, 0, 354 - width - 2, LINE), title, 15).name = "Stage"
	UI.text(table, Rect2(354 - width, 0, width, LINE), heading, 14, UI.SUB, true).name = "Usable"
	UI.text(table, Rect2(362, 0, 142, LINE), "Trapped", 14, UI.SUB, true).name = "Trapped"
	var spoken := "Showing %s." % title
	for i in page.rows.size():
		var row: Array = page.rows[i]
		var y: int = LINE * (i + 1)
		UI.text(table, Rect2(0, y, 216, LINE), row[0], 15).name = "Species%d" % i
		UI.text(table, Rect2(218, y, 136, LINE), row[1], 15, UI.TEXT, true).name = "Usable%d" % i
		var ink := UI.SUB if row[2] == "0.00 kg" else UI.SUN
		UI.text(table, Rect2(362, y, 142, LINE), row[2], 15, ink, true).name = "Trapped%d" % i
		spoken += " %s. Usable %s. Trapped %s." % row
	_action.accessibility_description = spoken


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
	rows.custom_minimum_size = Vector2(484, ROW * budget.stages.size())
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
	note = "Trapped propellant leaves at separation or stays after the last burn."
	UI.text(self, Rect2(0, 336, 504, 25), note, 14, UI.SUB).name = "Residual"
