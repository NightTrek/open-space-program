extends Control
## Shipyard screen below the shared 72 px navigation bar.

signal launch_requested(design: Dictionary)
signal design_changed(design: Dictionary)

const Yard = preload("res://core/yard/yard.gd")
const Hull = preload("res://client/yard/hull.gd")
const NAVY := Color("071522")
const PANEL := Color("0d2032")
const WASH := Color("152f44")
const LINE := Color("274357")
const FAINT := Color("182e40")
const INK := Color("f6f1df")
const MUTED := Color("a6bfd0")
const MINT := Color("71eac5")
const ORANGE := Color("ffa355")
const SELECTED := Color("143f42")
const PAGE := 4

var _model := Yard.new()
var _hull := Hull.new(self)
var _stats := Yard.stats(_model.draft)
var _cards := []
var _boxes := []
var _first := 0
var _spread := false
var _name_field := LineEdit.new()


func design() -> Dictionary:
	return _model.draft.duplicate(true)


func set_design(data: Dictionary) -> void:
	if _model.load_design(data):
		_first = 0
		_refresh()


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_button("Blank", "New", Rect2(222, 90, 72, 32), "Start with an empty pod")
	_button("Preset0", "Kestrel", Rect2(26, 135, 129, 44), "Load the two-stage filter carrier")
	_button("Preset1", "Petrel", Rect2(165, 135, 129, 44), "Load the three-stage survey carrier")
	_button("PreviousPage", "‹", Rect2(210, 206, 38, 32), "Earlier stages")
	_button("NextPage", "›", Rect2(256, 206, 38, 32), "Later stages")
	_button("AddStage", "+  Add stage", Rect2(26, 544, 139, 43), "Insert above the selected stage")
	_button("RemoveStage", "Remove", Rect2(175, 544, 119, 43), "Remove the selected stage")
	_button("Earlier", "↑  Earlier", Rect2(26, 599, 129, 43), "Fire this stage earlier")
	_button("Later", "↓  Later", Rect2(165, 599, 129, 43), "Fire this stage later")
	_name_field.name = "VehicleName"
	_name_field.position = Vector2(338, 87)
	_name_field.size = Vector2(221, 44)
	_name_field.placeholder_text = "Name vehicle"
	_name_field.tooltip_text = "Rename the design"
	_name_field.add_theme_stylebox_override("normal", _style(NAVY, NAVY))
	_name_field.add_theme_color_override("font_color", INK)
	_name_field.add_theme_font_size_override("font_size", 25)
	_name_field.text_submitted.connect(func(_value: String): _name_field.release_focus())
	_name_field.focus_exited.connect(_rename)
	add_child(_name_field)
	_button("Undo", "Undo", Rect2(577, 91, 72, 38), "Undo edit  (Ctrl + Z)")
	_button("Redo", "Redo", Rect2(657, 91, 72, 38), "Redo edit  (Ctrl + Y)")
	_button("Spread", "Separate", Rect2(737, 91, 96, 38), "Toggle exploded view")
	for item in [["Engine", 140], ["Tank", 245], ["Payload", 472]]:
		var label: String = item[0]
		_button("Prev" + label, "‹", Rect2(1156, item[1] + 25, 38, 43), "Previous " + label.to_lower())
		_button("Next" + label, "›", Rect2(1202, item[1] + 25, 38, 43), "Next " + label.to_lower())
	_button("Launch", "Launch   ↗", Rect2(1002, 707, 248, 64), "Take this design to the launch deck")
	_refresh()


func _style(bg: Color, outline: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_border_width_all(1)
	style.border_color = outline
	style.set_corner_radius_all(7)
	style.content_margin_left = 8
	style.content_margin_right = 8
	return style


func _button(id: String, text: String, rect: Rect2, tip: String) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	b.position = rect.position
	b.size = rect.size
	b.tooltip_text = tip
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 23 if text in ["‹", "›"] else (21 if id == "Launch" else 16))
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", MINT)
	b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_color_override("font_disabled_color", Color("6b899e"))
	b.add_theme_stylebox_override("normal", _style(WASH, LINE))
	b.add_theme_stylebox_override("disabled", _style(PANEL, FAINT))
	b.add_theme_stylebox_override("hover", _style(LINE, MINT))
	b.add_theme_stylebox_override("pressed", _style(SELECTED, MINT))
	b.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, ORANGE))
	if id == "Launch":
		b.add_theme_stylebox_override("normal", _style(MINT, MINT))
		b.add_theme_color_override("font_color", NAVY)
		b.add_theme_color_override("font_focus_color", NAVY)
		b.add_theme_stylebox_override("hover", _style(Color("a9fada"), MINT))
		b.add_theme_color_override("font_hover_color", NAVY)
	b.pressed.connect(_press.bind(id))
	add_child(b)
	return b


func _highlight(id: String, active: bool) -> void:
	var b := get_node(id) as Button
	b.add_theme_stylebox_override("normal", _style(SELECTED, MINT) if active else _style(WASH, LINE))
	b.add_theme_color_override("font_color", MINT if active else INK)


func _rename() -> void:
	if _model.edit("Rename", _name_field.text):
		_changed()


func _changed() -> void:
	_first = maxi(_model.selected, 0) / PAGE * PAGE
	_refresh()
	design_changed.emit(design())


func _select(index: int) -> void:
	_model.selected = index
	_first = index / PAGE * PAGE
	_refresh()


func _press(id: String) -> void:
	match id:
		"Launch":
			if not _model.draft.stages.is_empty():
				launch_requested.emit(design())
		"Spread":
			_spread = not _spread
			_refresh()
		"NextPage", "PreviousPage":
			_select(_first + (PAGE if id == "NextPage" else -PAGE))
		_:
			if id.begins_with("Stage"):
				_select(int(id.trim_prefix("Stage")))
			elif _model.edit(id):
				_changed()
			elif id in ["Preset0", "Preset1", "Blank"]:
				_first = 0
				_refresh()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in _boxes.size():
			if _boxes[i].grow(3).has_point(event.position):
				_select(i)
				accept_event()
				break


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
		_press("Redo" if event.shift_pressed or event.keycode == KEY_Y else "Undo")
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	_stats = Yard.stats(_model.draft)
	if not is_node_ready():
		return
	var stages: Array = _model.draft.stages
	_name_field.text = _model.draft.name
	for id in ["Earlier", "Later", "RemoveStage", "Undo", "Redo", "PrevTank", "NextTank", "PrevEngine", "NextEngine"]:
		get_node(id).disabled = not _model.can_edit(id)
	$PreviousPage.visible = stages.size() > PAGE
	$NextPage.visible = stages.size() > PAGE
	$PreviousPage.disabled = _first <= 0
	$NextPage.disabled = _first + PAGE >= stages.size()
	$Launch.disabled = stages.is_empty()
	_highlight("Preset0", _model.draft == Yard.preset(0))
	_highlight("Preset1", _model.draft == Yard.preset(1))
	_highlight("Spread", _spread)
	$Spread.text = "Join" if _spread else "Separate"
	var focused := get_viewport().gui_get_focus_owner()
	var focus_name := focused.name if focused in _cards else &""
	for b in _cards:
		remove_child(b)
		b.queue_free()
	_cards.clear()
	for i in range(_first, mini(_first + PAGE, stages.size())):
		var stage: Dictionary = stages[i]
		var mass := _mass(stage.dry_kg + stage.fuel_kg)
		var heading := "%02d     %s  /  %s" % [i + 1, Yard.ENGINES[stage.engine_id].name, Yard.TANKS[stage.tank_id].name]
		var detail := "          %s    ·    %.0f m/s" % [mass, _stats.stages[i].delta_v_mps]
		var b := _button("Stage%d" % i, heading + "\n" + detail, Rect2(26, 246 + 72 * (i - _first), 268, 63),
			"Select stage %d, firing %s" % [i + 1, Yard.ENGINES[stage.engine_id].name])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_highlight(b.name, _model.selected == i)
		_cards.append(b)
		if b.name == focus_name:
			b.grab_focus()
	queue_redraw()


func _mass(kg: float) -> String:
	return "%.2f t" % (kg * 0.001) if kg >= 1000 else "%.0f kg" % kg


func _text(x: float, y: float, value: String, size_px := 16, color := INK, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), value, align, width, size_px, color)


func _right(x: float, y: float, value: String, font_size := 16, color := MUTED) -> void:
	_text(x - 250, y, value, font_size, color, 250, HORIZONTAL_ALIGNMENT_RIGHT)


func _part(y: float, kind: String, item: String, detail: String, data: Dictionary) -> void:
	draw_style_box(_style(WASH, LINE), Rect2(879, y, 375, 93))
	if not data.is_empty():
		_hull.icon(kind, Vector2(917, y + 46), data)
	_text(955, y + 23, kind.to_upper(), 13, MUTED)
	_text(955, y + 49, item, 21)
	_text(955, y + 75, detail, 14, MUTED)


func _inspector() -> void:
	var d: Dictionary = _model.draft
	if _model.selected >= 0:
		var stage: Dictionary = d.stages[_model.selected]
		var row: Dictionary = _stats.stages[_model.selected]
		_text(879, 115, "Stage %02d" % (_model.selected + 1), 25)
		_right(1250, 113, _mass(stage.dry_kg) + " dry", 18, MINT)
		_part(140, "Engine", Yard.ENGINES[stage.engine_id].name,
			"%.0f kN    ·    %d m/s" % [stage.thrust_n * 0.001, stage.exhaust_mps], stage)
		_part(245, "Tank", Yard.TANKS[stage.tank_id].name,
			_mass(stage.fuel_kg) + " fuel    ·    %d m²" % stage.area_m2, stage)
		_text(882, 369, "Burn time", 14, MUTED)
		_text(882, 399, "%.1f s" % row.burn_s, 20)
		_text(1006, 369, "Ideal Δv", 14, MUTED)
		_text(1006, 399, "%.0f m/s" % row.delta_v_mps, 20)
		_text(1150, 369, "Deck TWR", 14, MUTED)
		_text(1150, 399, "%.2f" % row.twr, 20)
	else:
		_text(879, 115, "Bare pod", 25)
		_part(140, "Engine", "Unfitted", "Add a stage first", {})
		_part(245, "Tank", "Unfitted", "Add a stage first", {})
	draw_line(Vector2(879, 423), Vector2(1253, 423), LINE)
	_text(879, 454, "Payload", 22)
	_right(1250, 452, _mass(d.payload_kg), 18, MINT)
	_part(472, "Payload", Yard.CARGO[d.cargo_id].name,
		"700 kg pod + %d kg" % Yard.CARGO[d.cargo_id].kg, d)
	if d.stages.is_empty():
		_text(879, 604, "No propulsion", 19, ORANGE)
		_text(879, 630, "Add a stage to enable ignition.", 16, MUTED)
	elif _stats.twr <= 1.0:
		_text(879, 604, "Insufficient lift-off thrust", 19, ORANGE)
		_text(879, 630, "Try a stronger engine or a lighter load.", 16, MUTED)
	else:
		_text(879, 604, "Positive lift-off margin", 19, MINT)
		_text(879, 630, "Surface gravity on Vela is 9.375 m/s².", 16, MUTED)


func _drawing_board() -> void:
	for x in range(333, 852, 32):
		draw_line(Vector2(x, 147), Vector2(x, 632), FAINT)
	for y in range(153, 632, 32):
		draw_line(Vector2(320, y), Vector2(853, y), FAINT)
	draw_dashed_line(Vector2(586, 144), Vector2(586, 637), LINE, 1, 6)
	for i in 37:
		var y := 153 + i * 13
		var length := 12 if i % 4 == 0 else 5
		draw_line(Vector2(336, y), Vector2(336 + length, y), LINE, 1.5)
	var stages: Array = _model.draft.stages
	_boxes = _hull.draw_vehicle(stages, _model.selected, _spread, Vector2(586, 389), 462.0)
	for i in _boxes.size():
		var rect: Rect2 = _boxes[i]
		var active := i == _model.selected
		if rect.size.y < 42 and not active:
			continue
		var col := ORANGE if active else MUTED
		var mid := rect.get_center().y
		var x := rect.end.x + 13.0
		if i == 0:
			x += 26.0 * rect.size.x / Hull.WIDTHS[stages[i].tank_id]
		if active:
			var top := rect.position.y + 3
			var bottom := rect.end.y - 5
			draw_polyline(PackedVector2Array([Vector2(x - 7, top), Vector2(x, top),
				Vector2(x, bottom), Vector2(x - 7, bottom)]), ORANGE, 2)
		draw_line(Vector2(x + 6, mid), Vector2(722, mid), col)
		draw_circle(Vector2(722, mid), 3.0, col)
		_text(735, mid + 6, "Stage %02d" % (i + 1), 17, col)
	var hint := "Add a stage to the pod" if stages.is_empty() else "Select a stage on the vehicle to edit it"
	_text(321, 655, hint, 15, MUTED, 532, HORIZONTAL_ALIGNMENT_CENTER)


func _draw() -> void:
	draw_rect(Rect2(0, 72, 1280, 728), NAVY)
	draw_rect(Rect2(0, 72, 320, 602), PANEL)
	draw_rect(Rect2(854, 72, 426, 602), PANEL)
	_text(26, 113, "Blueprints", 22)
	draw_line(Vector2(26, 197), Vector2(294, 197), LINE)
	_text(26, 228, "FIRING ORDER", 15, MUTED)
	if _model.draft.stages.is_empty():
		_text(26, 284, "No stages fitted", 20)
		_text(26, 314, "Add a booster to begin.", 16, MUTED)
	_drawing_board()
	_inspector()
	draw_line(Vector2(0, 674), Vector2(1280, 674), LINE, 1.5)
	var metrics := [
		["Launch mass", _mass(_stats.wet_kg)],
		["Propellant", _mass(_stats.fuel_kg)],
		["Ideal Δv", "%.0f m/s" % _stats.delta_v_mps],
		["Lift-off TWR", "%.2f" % _stats.twr],
	]
	for i in metrics.size():
		var x := 34 + i * 238
		_text(x, 722, metrics[i][0], 17, MUTED)
		_text(x, 762, metrics[i][1], 29, ORANGE if i == 3 and _stats.twr <= 1 else INK)
		if i < 3:
			draw_line(Vector2(x + 205, 710), Vector2(x + 205, 766), LINE)
