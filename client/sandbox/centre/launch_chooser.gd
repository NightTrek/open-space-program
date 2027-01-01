extends Control
## Mounted above navigation only while choosing a new flight. A row previews
## installed hardware. Only the distinct Roll out button requests a launch.
const UI = preload("res://client/program/palette.gd")
const Nav = preload("res://client/sandbox/navigation.gd")
const Caption = preload("res://client/controls/caption.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Studio = preload("res://client/studios/view.gd")
const Sites = preload("res://client/drafting/sites.gd")
const Choices = preload("res://client/sandbox/centre/launch_choices.gd")
const Plan = preload("res://core/drafting/plan.gd")

signal cancelled
signal rollout_requested(selection: RefCounted)

var ticket: RefCounted
var _choices: Choices
var _selected := -1
var _advisory := ""
var _pad_warning := ""
var _order: Array[Control] = []
var _rows := VBoxContainer.new()
var _preview := Studio.new()


func _label(id: String, area: Rect2, copy: String, points: int, tint := Nav.TEXT) -> Label:
	var label := UI.text(self, area, copy, points, tint)
	label.name = id
	return label


func _ready() -> void:
	size = Vector2(1280, 800)
	focus_behavior_recursive = FOCUS_BEHAVIOR_ENABLED
	mouse_filter = MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	accessibility_name = "Choose a vehicle"
	_label("Heading", Rect2(186, 119, 420, 39), "Choose a vehicle", 27)
	_label("Count", Rect2(186, 160, 424, 25), "", 15, Nav.MUTED)
	_label("World", Rect2(668, 118, 424, 30), "", 19, Nav.LIME)
	_label("Point", Rect2(668, 149, 424, 25), "", 16)
	_label("EditHint", Rect2(668, 173, 424, 24), "", 14, Nav.MUTED)
	var list := ScrollContainer.new()
	list.name = "List"
	list.position = Vector2(186, 217)
	list.size = Vector2(430, 364)
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus = true
	list.draw_focus_border = false
	list.accessibility_name = "Vehicles available for rollout"
	add_child(list)
	_rows.name = "Rows"
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	list.add_child(_rows)
	_preview.name = "Preview"
	_preview.position = Vector2(668, 217)
	_preview.size = Vector2(426, 172)
	add_child(_preview)
	_preview.mouse_filter = MOUSE_FILTER_IGNORE
	_preview.focus_mode = FOCUS_NONE
	_preview.guides.hide()
	_label("Source", Rect2(668, 400, 235, 24), "", 14, Nav.LIME)
	var parts := _label("Parts", Rect2(910, 400, 184, 24), "", 14, Nav.MUTED)
	parts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label("Design", Rect2(668, 424, 426, 32), "", 20)
	_label("Stats", Rect2(668, 459, 426, 26), "", 15)
	_label("Conditions", Rect2(668, 486, 426, 25), "", 14, Nav.MUTED)
	var status := _label("Status", Rect2(668, 517, 426, 68), "", 15, Nav.GOLD)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label("Hint", Rect2(186, 621, 581, 46), "Enter on a row previews it. Roll out starts paused and keeps your bench.", 15, Nav.MUTED)
	var cancel := UI.button(self, "Cancel", Rect2(786, 621, 126, 46), "Cancel   Esc", cancelled.emit)
	Nav.style(cancel, Nav.STEEL)
	cancel.accessibility_description = "Return to Flight centre. Escape, F1 or controller B."
	var act := UI.button(self, "Rollout", Rect2(928, 621, 166, 46), "Roll out", _request)
	Nav.style(act, Nav.PRIMARY)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("090c10cf"))
	draw_style_box(UI.box(Nav.BAR, 10, Nav.RULE), Rect2(150, 91, 980, 608))
	draw_line(Vector2(150, 600), Vector2(1130, 600), Nav.RULE)


func present(session, editing_pad := false) -> void:
	_pad_warning = "Roll out discards any unapplied launch point edits." if editing_pad else ""
	$EditHint.text = _pad_warning if editing_pad else "Change the launch point in Assembly."
	$EditHint.add_theme_color_override("font_color", Nav.GOLD if editing_pad else Nav.MUTED)
	_choices = Choices.new(session)
	var site := _choices.site
	var files: int = session.library.files.size()
	var count := "No filed designs" if files == 0 else ("%d filed design" % files + ("s" if files != 1 else ""))
	$Count.text = "%s   ·   %d examples" % [count, Choices.Library.EXAMPLES.size()]
	$Point.text = Sites.Angles.summary(site.pad)
	$Conditions.text = "Gravity %s    ·    Pressure %s" % [Sites.gravity(site), Sites.pressure(site)]
	for i in _choices.rows.size():
		_add_row(i)
	show()
	$List.scroll_vertical = 0
	_select(0)
	_order[0].grab_focus()


func dismiss() -> void:
	hide()
	ticket = null
	_choices = null
	_selected = -1
	_advisory = ""
	_order.clear()
	for item in _rows.get_children():
		_rows.remove_child(item)
		item.queue_free()


func _add_row(index: int) -> void:
	var item := _choices.rows[index]
	var data: Dictionary = item.data
	var title := Caption.single_line(data.get("name", "Unavailable design"))
	var bay := "Aircraft" if data.get("bay") == "horizontal" else "Vertical"
	var total: int = data.get("parts", []).size()
	var count := "1 part" if total == 1 else "%d parts" % total
	var row := UI.button(_rows, item.key, Rect2(), "", _select.bind(index))
	row.custom_minimum_size.y = 68
	Nav.style(row, Nav.STEEL)
	UI.text(row, Rect2(15, 5, 192, 24), item.source, 14, Nav.MUTED).name = "Source"
	# Focus can move to another row without changing the design to fly.
	var mark := Control.new()
	mark.name = "Selected"
	mark.position = Vector2(214, 8)
	mark.size = Vector2(18, 18)
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.draw.connect(_tick.bind(mark))
	mark.hide()
	row.add_child(mark)
	UI.text(row, Rect2(241, 5, 153, 24), "%s   ·   %s" % [bay, count], 14, Nav.MUTED, true).name = "Parts"
	UI.text(row, Rect2(15, 30, 380, 30), title, 18, Nav.TEXT)
	row.accessibility_name = "%s, %s, %s bay, %s" % [item.source, title, bay, count]
	row.accessibility_description = "Select for preview."
	row.tooltip_text = row.accessibility_name
	_order.append(row)


func _tick(mark: Control) -> void:
	var points := PackedVector2Array([Vector2(2, 9), Vector2(7, 14), Vector2(16, 4)])
	mark.draw_polyline(points, Nav.LIME, 2.5, true)


func _mark(index: int, selected: bool) -> void:
	var row: Button = _order[index]
	row.get_node("Selected").visible = selected
	Nav.style(row, Color("334633") if selected else Nav.STEEL)
	row.get_node("Source").add_theme_color_override("font_color", Nav.LIME if selected else Nav.MUTED)
	row.accessibility_description = "Selected for preview." if selected else "Select for preview."


func _select(index: int) -> void:
	if _selected >= 0:
		_mark(_selected, false)
	_selected = index
	_mark(index, true)
	# Even reselecting the same row starts a fresh request.
	ticket = RefCounted.new()
	var item := _choices.rows[index]
	var plan := Plan.new()
	var valid := plan.restore(item.data)
	var ready := valid and plan.selected != 0
	_preview.visible = ready
	$Rollout.disabled = not ready
	# The selected revision determines the destination, even when keyboard
	# focus moves to a vehicle built in the other bay.
	var surface := "Launch point"
	if ready:
		surface = "Runway" if plan.bay == "horizontal" else "Launch pad"
	$World.text = Caption.single_line(_choices.site.label) + "   ·   " + surface
	var command := "Roll out to the " + surface.to_lower() if ready else "Roll out"
	$Rollout.accessibility_name = command + ". " + _order[index].accessibility_name
	# The selected row can scroll offscreen before the player confirms.
	$Source.text = item.source
	$Parts.text = _order[index].get_node("Parts").text
	$Design.text = Caption.single_line(item.data.get("name", "Unavailable design"))
	$Stats.text = ""
	if ready:
		var design := plan.resolved()
		_preview.present(design, 0)
		var stats := Sites.estimate(design, _choices.site)
		var events := "1 stage event" if stats.stages.size() == 1 else "%d stage events" % stats.stages.size()
		$Stats.text = "Thrust / weight %s    ·    %s" % [Sites.ratio(stats), events]
		_advisory = stats.problems[0] if stats.problems else ""
	else:
		_advisory = "Add hardware in Assembly or select another vehicle." if valid else plan.reason
	_status(_advisory if _advisory else "Estimate at full throttle on this surface.", not _advisory.is_empty())
	_order.resize(_choices.rows.size())
	_order.append($Cancel)
	if ready:
		_order.append($Rollout)
	Fields.focus_order(_order)


func _status(text: String, warning: bool) -> void:
	# A disabled confirmation is outside the focus cycle. Announce the
	# reason on the selected design, where the player can still reach it.
	var notice := " " + _pad_warning if _pad_warning else ""
	if _selected >= 0:
		var blocked := "Roll out unavailable. " if $Rollout.disabled else ""
		_order[_selected].accessibility_description = "Selected for preview. " + blocked + text + notice
	$Status.text = text
	$Status.add_theme_color_override("font_color", Nav.GOLD if warning else Nav.MUTED)
	$Rollout.accessibility_description = "%s. %s. %s. %s. %s" % [
		$World.text, $Point.text, $Conditions.text, $Stats.text, text + notice]


func _request() -> void:
	if visible and ticket and not $Rollout.disabled:
		rollout_requested.emit(ticket)


func resolve(session, selection: RefCounted) -> Dictionary:
	if not ticket or selection != ticket or $Rollout.disabled:
		var message := "The selection changed. Check the highlighted vehicle."
		if not _advisory.is_empty():
			message += " " + _advisory
		_status(message, true)
		return {}
	var data := _choices.resolve(session, _selected)
	if data.is_empty():
		_status(_choices.reason, true)
	return data


func reject(reason: String) -> void:
	_status(reason, true)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	# Own both edges of keyboard and controller commands ahead of the header.
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return
	var focus := get_viewport().gui_get_focus_owner()
	var key: int = event.keycode if event is InputEventKey else 0
	var pad: int = event.button_index if event is InputEventJoypadButton else -1
	if key in [KEY_ESCAPE, KEY_F1] or pad == JOY_BUTTON_B:
		cancelled.emit()
	elif key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] or pad == JOY_BUTTON_A:
		# Consume shortcuts inside the sheet without confirming a launch.
		if event is InputEventKey and (event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed):
			return
		if focus in _order and focus is Button and not focus.disabled:
			# PilotKeys tracks the release even if this action changes pages.
			if pad == JOY_BUTTON_A:
				$"../FlightView".pad_confirmed.emit(event.device)
			focus.pressed.emit()
	elif key == KEY_TAB:
		Fields.cycle(_order, focus, event.shift_pressed)
	elif key in [KEY_LEFT, KEY_UP] or pad in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP]:
		Fields.cycle(_order, focus, true)
	elif key in [KEY_RIGHT, KEY_DOWN] or pad in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN]:
		Fields.cycle(_order, focus, false)
