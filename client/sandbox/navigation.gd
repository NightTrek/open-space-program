extends Control
## Global tools live above the editor and flight desk. Both share one clock.
const UI = preload("res://client/program/palette.gd")
signal action(id: String)
const BAR := Color("091829")
const SELECTED := Color("153b41")
var _clock: Label
var _hint: Label
var _message: Label
var _active := ""
var _bay := ""
var _focus: Label
var _last_second := -1
var _last_count := -1
var _expires := 0


func _ready() -> void:
	size = Vector2(1280, 72)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# The orbital mark opens the paused menu from any sandbox page.
	var centre := UI.button(self, "Centre", Rect2(7, 7, 172, 58), "", action.emit.bind("Centre"))
	centre.accessibility_name = "Flight centre"
	centre.tooltip_text = "Flight centre   F1   /   Choose a bay or resume a vehicle"
	centre.accessibility_description = centre.tooltip_text
	centre.add_theme_stylebox_override("normal", UI.box(Color.TRANSPARENT))
	centre.add_theme_stylebox_override("hover", UI.box(Color("1d586659")))
	centre.add_theme_stylebox_override("pressed", UI.box(Color("21605d80")))
	UI.text(centre, Rect2(56, 0, 115, 24), "OPEN ORBIT", 13, UI.SEA)
	UI.text(centre, Rect2(56, 22, 115, 28), "Flight centre", 16)
	_button("Workshop", 196, 114, "Assembly", "Return to the active design")
	_button("Range", 316, 110, "Flight range", "Resume the focused flight. Use Flights to change vehicles.")
	_button("New", 451, 115, "New rocket", "Start a blank design in this bay and keep the current design in the library")
	_button("Rotate", 573, 116, "Rotate copy", "Edit a copy of this design in the other orientation")
	_button("Save", 931, 95, "Save", "Save both bays and all flights. The last valid save becomes the backup.")
	_button("Restore", 1033, 106, "Restore", "Restore the last saved workshop and pause all flights")
	_button("Backup", 1146, 110, "Load backup", "Restore the previous valid save. The current file stays on disk.")
	UI.paint($Save, UI.SEA, UI.DARK)
	_focus = UI.text(self, Rect2(453, 15, 235, 42), "", 15, UI.SUB)
	_focus.hide()
	_clock = UI.text(self, Rect2(705, 30, 210, 28), "", 17, UI.TEXT)
	_hint = UI.text(self, Rect2(705, 12, 210, 20), "", 12, UI.SEA)
	_message = UI.text(self, Rect2(699, 3, 222, 66), "", 14, UI.SUN)
	for label in [_clock, _hint, _message]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.max_lines_visible = 3
	_message.mouse_filter = Control.MOUSE_FILTER_PASS
	_message.hide()


func _button(id: String, x: int, width: int, title: String, tip: String) -> void:
	var button := UI.button(self, id, Rect2(x, 15, width, 42), title, action.emit.bind(id), false, 15)
	button.tooltip_text = tip
	UI.paint(button, Color("182e43"))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BAR)
	draw_line(Vector2(0, 71), Vector2(1280, 71), UI.EDGE)
	for x in [183, 438]:
		draw_line(Vector2(x, 19), Vector2(x, 53), UI.EDGE)
	# Tilted orbital track around a lit limb.
	var center := Vector2(37, 35)
	draw_circle(center, 15.0, Color("267674"), true, -1.0, true)
	draw_circle(center + Vector2(3.5, 2.5), 12.5, Color("0d2f42"), true, -1.0, true)
	draw_set_transform(center, -0.55)
	var points := PackedVector2Array()
	for i in 57:
		var t := -0.89 + 4.93 * i / 56.0
		points.append(Vector2(23.0 * cos(t), 8.5 * sin(t)))
	draw_polyline(points, UI.SEA, 1.7, true)
	draw_circle(Vector2(19, -5), 3.2, UI.SUN, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	if _active:
		var at: Control = get_node(_active)
		draw_line(Vector2(at.position.x + 7, 70), Vector2(at.position.x + at.size.x - 7, 70), UI.SEA, 3.0)


func present(page: String, bay: String, line) -> void:
	if _active != page:
		_active = page
		for button in [$Workshop, $Range]:
			var selected: bool = button.name == page
			UI.paint(button, SELECTED if selected else BAR, UI.SEA if selected else UI.SUB)
		$New.visible = page == "Workshop"
		$Rotate.visible = page == "Workshop"
		_focus.visible = page == "Range"
		queue_redraw()
	if bay != _bay:
		_bay = bay
		$New.text = "New rocket" if bay == "vertical" else "New plane"
	if _focus.visible and line.current():
		var part: String = "Primary" if line.focus == 0 else "Stage %d" % line.focus
		var world: String = line.primary_id().capitalize()
		var label := "Flight %02d   /   %s" % [line.current().id, part]
		_focus.text = label + "   ·   " + world if world else label
		_focus.tooltip_text = _focus.text
	if _last_count != line.flights.size():
		_last_count = line.flights.size()
		_hint.text = "RANGE   /   %d %s" % [_last_count, "FLIGHT" if _last_count == 1 else "FLIGHTS"]
	if _last_second != floori(line.clock_s):
		_last_second = floori(line.clock_s)
		_clock.text = UI.clock(line.clock_s)


func notify(text: String) -> void:
	_message.text = text
	_message.tooltip_text = text
	_message.show()
	_clock.hide()
	_hint.hide()
	_expires = Time.get_ticks_msec() + 4200


func _process(_delta: float) -> void:
	if _message.visible and Time.get_ticks_msec() >= _expires:
		_message.hide()
		_clock.show()
		_hint.show()


# This strip is last in scene order so save is handled before S can
# deflect the elevator or cancel a guided launch.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_F1 and not event.is_command_or_control_pressed() and not event.alt_pressed:
		if event.pressed and not event.echo:
			action.emit("Centre")
		get_viewport().set_input_as_handled()
		return
	# Deck processes staging and time control before the regular GUI pass.
	# Activate a focused navigation button here so one key cannot do both.
	var focus := get_viewport().gui_get_focus_owner()
	if focus is Button and focus.get_parent() == self and not focus.disabled:
		if event.is_action("ui_accept") or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A):
			if event.is_pressed() and not event.is_echo():
				focus.pressed.emit()
			get_viewport().set_input_as_handled()
			return
	if not event is InputEventKey or not event.pressed or event.echo or not event.is_command_or_control_pressed():
		return
	match event.keycode:
		KEY_S: action.emit("Save")
		KEY_O: action.emit("Backup" if event.shift_pressed else "Restore")
		KEY_N:
			if _active != "Workshop":
				return
			action.emit("New")
		_: return
	get_viewport().set_input_as_handled()
