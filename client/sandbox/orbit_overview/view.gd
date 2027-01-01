extends "res://client/sandbox/orbital_view/view.gd"
## Standalone flight map. The chart remains responsible for its reference
## frame, flight, camera, selected time and current coast solution.
const Worlds = preload("res://client/sandbox/orbit_worlds/layer.gd")
const Events = preload("res://client/sandbox/orbit_events/layer.gd")
const Plan = preload("res://client/sandbox/orbit_plan/action.gd")
const Site = preload("res://client/sandbox/orbit_overview/site.gd")
const SURFACE := Color("111d29")
const DIVIDER := Color("344554")
const BUTTON := Color("243441")
const HOVER := Color("364b5b")
var _worlds := Worlds.new()
var _world_stops := []
var _events := Events.new()
var _plan := Plan.new()
var _last_pin := ""
var _show_help := false
var _help_route := false
var _displayed_tracking := false
var _atlas_style := {}
var _positions := []
var _reason := ""
var _from_pin
var clock: Button
var _moving := false
var _paused := true
var _actions := []


func mount(deck: Control) -> void:
	if _deck:
		return
	super.mount(deck)
	_events.show_pinned_reading = false
	_events.delay_text = _delay
	_events.reading_filter = _allows_reading
	_worlds.mount(self)
	_events.mount(deck)
	_plan.mount(self, deck, Site.DOCK)
	_plan.pressed.connect(_opened)
	_plan.hide()
	_plan.add_theme_stylebox_override("disabled", UI.box(BUTTON, 7))
	_plan.add_theme_color_override("font_disabled_color", MUTED)
	_model.position.x = 174
	_model.size.x = 353
	$Frame.size.x = 148
	$Fit.position.x = 1000
	$Fit.size.x = 64
	var ship := UI.button(self, "Ship", Rect2(714, 662, 120, 38), "Find ship", _find_ship, false, 15)
	ship.tooltip_text = "Centre the map on the active vessel. Keep the current zoom and selection."
	var clear := UI.button(self, "Clear", Rect2(1118, 744, 138, 42), "Clear pin", _clear, false, 15)
	clear.tooltip_text = "Show the current flight without resetting the camera."
	var help := UI.button(self, "Help", Rect2(1194, 662, 62, 38), "Help", _instructions, false, 15)
	help.tooltip_text = "Show or hide the current map controls."
	for button in [ship, clear, help, $Frame, $Fit]:
		_quiet(button)
		button.accessibility_description = button.tooltip_text
	for hint in [$MotionHelp, $ForecastHelp]:
		hint.position.x = 584
		hint.size.x = 672
	_actions = [ship, clear, help, _plan] + _events.get_children()
	# A keyboard selection can move a control still held with the mouse.
	for command in [$Frame, $Fit, ship, clear] + _events.get_children():
		command.pressed.connect(_cancel_selection_press)
	_plan.focus_entered.connect(_hints)
	_plan.focus_exited.connect(_hints)
	visibility_changed.connect(_hints)


# Check the controls where they are. Hover must never move a button
# out from under the pointer or cover a button that still accepts input.
func _allows_reading(rect: Rect2) -> bool:
	if _worlds.is_visible_in_tree():
		var area := Rect2(_events.global_position + rect.position, rect.size).grow(6)
		for control in _worlds.get_children():
			if control is Button and control.is_visible_in_tree() and area.intersects(control.get_global_rect()):
				return false
	return Site.allows_reading(rect, _chart, _events)


func _quiet(button: Button) -> void:
	UI.paint(button, BUTTON, PAPER)
	button.add_theme_stylebox_override("hover", UI.box(HOVER, 7))
	var ring := UI.box(Color.TRANSPARENT, 7, AMBER)
	ring.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", ring)


func activate() -> void:
	if active:
		return
	# Atlas also belongs to the detailed desk. Preserve its original theme
	# across each trip through the full-width inspector.
	for key in ["normal", "hover", "pressed", "disabled", "focus"]:
		_atlas_style[key] = _atlas.get_theme_stylebox(key)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		_atlas_style[key] = _atlas.get_theme_color(key)
	super.activate()
	_atlas.position = Vector2(1072, 662)
	_atlas.size = Vector2(114, 38)
	_quiet(_atlas)


func deactivate() -> void:
	if not active:
		return
	for key in _atlas_style:
		if _atlas_style[key] is StyleBox:
			_atlas.add_theme_stylebox_override(key, _atlas_style[key])
		else:
			_atlas.add_theme_color_override(key, _atlas_style[key])
	_atlas_style.clear()
	super.deactivate()


func _cancel_selection_press() -> void:
	# A release over a different forecast must not commit the old click.
	if _worlds.is_inside_tree():
		_worlds.cancel_press()
	for button in _actions:
		if not button.disabled and button.is_pressed():
			button.disabled = true
			button.disabled = false


func _guard() -> void:
	# Fleet may open and close before the next process frame.
	if _report.visible or not is_visible_in_tree():
		_cancel_selection_press()
		if _help_route:
			_scale_focus(false)
			_worlds.hide()
	super._guard()


func _available() -> bool:
	return active and is_visible_in_tree() and not _report.visible and _chart.coast != null


func _find_ship() -> void:
	if not _available():
		return
	var current: Vector2 = _chart.project(_chart.coast.initial)
	var shift: Vector2 = _chart._pan + _chart.CENTRE - current
	if shift.is_finite():
		_chart._pan = shift
		_chart._render()


func _clear() -> void:
	if not _available() or not _chart.pinned:
		return
	_chart.pinned = false
	_chart._sample_cursor(Vector2.INF)
	_update()


func _instructions() -> void:
	if not _available():
		return
	_cancel_selection_press()
	_show_help = not _show_help
	_hints()
	_update()


func _inspect(event: InputEvent, ruler: bool) -> void:
	super._inspect(event, ruler)
	if not _available() or not event is InputEventMouseButton or not event.pressed:
		return
	var wheel: bool = event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
	var fit: bool = event.double_click and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	if wheel or fit:
		# A notch or double-click can retire a keyboard stop before the next
		# input. Fit can even hide the whole world layer in one step.
		var focused := get_viewport().gui_get_focus_owner()
		var restore: bool = focused and is_ancestor_of(focused) and (wheel or focused.has_focus(true))
		_update()
		if restore and not get_viewport().gui_get_focus_owner() and not _deck.pages.current and not $Ship.disabled:
			$Ship.grab_focus()


func _return_clear_focus() -> void:
	if $Clear.has_focus() and is_visible_in_tree() and not _report.visible:
		($Help if $Ship.disabled else $Ship).grab_focus()


func _hints() -> void:
	if not is_visible_in_tree():
		_show_help = false
	var explain: bool = _plan.disabled and _plan.has_focus(true)
	$Help.text = "Done" if _show_help else "Help"
	$MotionHelp.visible = (_show_help or explain) and _chart.coast != null
	$ForecastHelp.visible = $MotionHelp.visible and ($Ruler.visible or _help_route) and not explain
	var show_clear: bool = not $MotionHelp.visible and _chart.pinned and not _chart.probe.is_empty()
	if not show_clear:
		_return_clear_focus()
	$Clear.visible = show_clear
	if explain:
		$MotionHelp.size.y = 48
		$MotionHelp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		$MotionHelp.text = _plan.accessibility_description
	elif _show_help:
		$MotionHelp.autowrap_mode = TextServer.AUTOWRAP_OFF
		$MotionHelp.size.y = 24
		var pointer := PackedStringArray(["Drag to pan", "Wheel to zoom"])
		if not _chart.tracking:
			pointer.append("Right-drag to rotate")
		var keys := "Tab or D-pad moves focus     ·     Enter or A selects"
		if _help_route:
			if $Ruler.visible:
				pointer.append("Shift + wheel for forecast")
				pointer.append("Click path or drag ruler")
			$MotionHelp.text = " · ".join(pointer)
			$ForecastHelp.text = keys + "     ·     From Done, press Tab or Down for All worlds"
		else:
			if $Ruler.visible:
				pointer.append("Shift + wheel changes forecast")
			$MotionHelp.text = "     ·     ".join(pointer)
			$ForecastHelp.text = "Click path or drag ruler     ·     " + keys
	if _show_help and not explain:
		$Help.accessibility_description = $MotionHelp.text + (". " + $ForecastHelp.text if $ForecastHelp.visible else "")
	else:
		$Help.accessibility_description = $Help.tooltip_text
	queue_redraw()


func _action_focus(selected: String) -> void:
	# Keep each visible marker in the Tab cycle, including the one after
	# a paired action. The D-pad can go directly down from a chosen event.
	var stops: Array[Control] = [$Fit]
	stops.append_array(_world_stops)
	var anchor: Button
	var marks: Array[Button] = []
	for mark in _events.get_children():
		if not mark.visible:
			continue
		marks.append(mark)
		mark.focus_neighbor_top = mark.get_path_to(clock)
		mark.focus_neighbor_bottom = mark.get_path_to($Ship)
		mark.focus_neighbor_left = NodePath()
		mark.focus_neighbor_right = NodePath()
		stops.append(mark)
		if mark.name == selected:
			anchor = mark
			stops.append(_plan)
	# Left and right follow the actual screen order, even after rotation.
	marks.sort_custom(func(a, b): return a.position.x < b.position.x)
	for i in range(1, marks.size()):
		marks[i - 1].focus_neighbor_right = marks[i - 1].get_path_to(marks[i])
		marks[i].focus_neighbor_left = marks[i].get_path_to(marks[i - 1])
	if not anchor and _plan.visible:
		stops.append(_plan)
	stops.append($Ship)
	for i in range(1, stops.size()):
		var from := stops[i - 1]
		var to := stops[i]
		from.focus_next = from.get_path_to(to)
		to.focus_previous = to.get_path_to(from)
	_plan.focus_neighbor_bottom = _plan.get_path_to($Ship)
	_plan.focus_neighbor_top = NodePath()
	_plan.focus_neighbor_left = NodePath()
	if anchor:
		anchor.focus_neighbor_bottom = anchor.get_path_to(_plan)
		_plan.focus_neighbor_top = _plan.get_path_to(anchor)
		_plan.focus_neighbor_left = _plan.focus_neighbor_top


# Godot delivers raw input in reverse tree order. Listen on the incoming
# page ahead of both the plot and the GUI, only until its first draw.
class PlanEntry extends Node:
	var page: Control

	func _ready() -> void:
		page = get_parent()
		page.draw.connect(_finish, CONNECT_ONE_SHOT)
		page.visibility_changed.connect(_finish, CONNECT_ONE_SHOT)

	func _finish() -> void:
		set_process_input(false)
		queue_free()

	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
				and page.get_global_rect().has_point(event.position):
			get_viewport().set_input_as_handled()


func _opened() -> void:
	var current = _deck.pages.current
	if current and current.name == "Planner" and current.is_visible_in_tree():
		_from_pin = current
		current.add_child(PlanEntry.new())
		current.visibility_changed.connect(_forget, CONNECT_ONE_SHOT)


func _forget() -> void:
	_from_pin = null


func _input(event: InputEvent) -> void:
	# C and the next Tab or click can arrive before the next frame.
	# Retire the old camera's controls before GUI focus or hit testing.
	if _available() and _displayed_tracking != _chart.tracking:
		_update()
	# Reframing can move a held label away from the pointer. Let the
	# existing chart handle the input after retiring the old press.
	if event.is_pressed() and not event.is_echo() and _available():
		if event is InputEventKey and event.keycode == KEY_C:
			# A second key can reach FlightView before C is released.
			# C clears the pin in either direction. Keep Enter and Space
			# on the map before the next input can reach Stage or Play.
			_return_clear_focus()
			if not _chart.tracking:
				_return_world_focus()
			_cancel_selection_press()
		elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_cancel_selection_press()
	# Only a draft opened by this action has a gamepad return route
	# here. The ordinary planner, text fields and popups keep their input.
	if active and _from_pin and _from_pin == _deck.pages.current and _from_pin.is_visible_in_tree() \
			and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B and event.pressed:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or (focus is OptionButton and focus.get_popup().visible) or get_viewport().gui_is_dragging():
			return
		get_viewport().set_input_as_handled()
		_from_pin.back.emit()
		if is_visible_in_tree():
			_update()
			if _plan.visible:
				_plan.grab_focus()
			else:
				$Ship.grab_focus()
		return
	super._input(event)


func _selection(event: String) -> void:
	var pinned: bool = _chart.coast != null and _chart.pinned and not _chart.probe.is_empty()
	# The drag belongs to the map until release. Leave the selected
	# time in the inspector without flashing a disabled action in the dock.
	pinned = pinned and _chart._drag == MOUSE_BUTTON_NONE
	if not pinned and _plan.has_focus():
		$Ship.grab_focus()
	_plan.visible = pinned
	_plan.refresh()
	_reason = _plan.tooltip_text
	_action_focus(event if pinned else "")
	_events.reserved = Rect2()
	if not pinned:
		_events.queue_redraw()
		return
	var title: String = Titles.NAMES[event].to_lower() if event else "point"
	_plan.accessibility_name = "Plan burn at pinned " + title
	_plan.text = "Plan burn"
	if _plan.disabled:
		_plan.text = "Plan unavailable"
		if _deck.rate != 0.0 or _deck.busy():
			_plan.text = "Pause to plan"
		elif _plan._expired or _chart.probe.time_s <= 0.0:
			_plan.text = "Pin again"
	var ring := UI.box(Color.TRANSPARENT, 8, AMBER if _plan.disabled else UI.DARK)
	ring.set_border_width_all(2)
	_plan.add_theme_stylebox_override("focus", ring)
	var rect := Site.locate(_chart, _events, event) if not _plan.disabled else Site.DOCK
	if rect != Site.DOCK and _worlds.obstructs(rect):
		rect = Site.DOCK
	if rect == Site.DOCK and not _plan.disabled and event in ["AP", "PE"]:
		_plan.text += " · " + event
	_plan.position = rect.position
	_plan.size = rect.size
	if plot_rect.encloses(rect):
		_events.reserved = Rect2(rect.position - _events.position, rect.size)
	_events.queue_redraw()


func _scale_focus(via_help: bool) -> bool:
	if _help_route == via_help:
		return false
	_help_route = via_help
	# Only the close-up shortcut belongs between Done and Open atlas.
	# The atlas button is shared with the detailed flight desk.
	var scale_button: Button = $Worlds/Scale
	$Help.focus_next = $Help.get_path_to(scale_button) if via_help else NodePath()
	$Help.focus_neighbor_bottom = $Help.focus_next
	scale_button.focus_previous = scale_button.get_path_to($Help) if via_help else NodePath()
	scale_button.focus_neighbor_top = scale_button.focus_previous
	scale_button.focus_next = scale_button.get_path_to(_atlas) if via_help else NodePath()
	scale_button.focus_neighbor_bottom = scale_button.focus_next
	_atlas.focus_previous = _atlas.get_path_to(scale_button) if via_help else NodePath()
	_atlas.focus_neighbor_top = _atlas.focus_previous
	return true


func _return_world_focus() -> void:
	# Keep a visible keyboard selection so Enter cannot fall through to Stage.
	if _worlds.is_visible_in_tree():
		var focused := get_viewport().gui_get_focus_owner()
		if focused and focused.has_focus(true) and _worlds.is_ancestor_of(focused):
			($Help if _show_help else $Ship).grab_focus()


func _world_controls() -> bool:
	# At system scale the altitude markers can be closer to the primary
	# than the ship glyph is wide. Keep the time, ruler and hazard markers.
	if _chart.coast and not _chart.tracking:
		var density: float = _chart._scale * _chart.zoom * _factor
		for id in ["AP", "PE"]:
			var mark: Button = _events.get_node(id)
			if mark.visible and _chart.markers.has(id):
				var radius: float = _chart.coast.radius_m + _chart.markers[id].altitude_m
				if radius * density <= 28.0:
					_events._retire(mark)
	if _chart.tracking:
		_return_world_focus()
	# A pan can hide the selected destination, even after mouse-up.
	# Keep Enter and Space on the map only if this refresh lost the ring.
	var focused := get_viewport().gui_get_focus_owner()
	var selected := focused is Worlds.WorldName and focused.has_focus(true) and focused in _world_stops
	_worlds.refresh()
	var controls := []
	var showing := _worlds.is_visible_in_tree()
	if selected and showing and not focused.visible and not $Ship.disabled and not get_viewport().gui_get_focus_owner():
		$Ship.grab_focus()
	var changed := _scale_focus(showing and _worlds.points.is_empty())
	if showing and not _help_route:
		for button in _worlds.get_children():
			if button is Button and button.visible and not button.disabled:
				controls.append(button)
	if controls == _world_stops:
		return changed
	_world_stops = controls
	return true


func _update() -> void:
	_displayed_tracking = _chart.tracking
	var stamp := _stamp
	super._update()
	# Panning and rotating may move a marker without changing the forecast.
	_events._refresh()
	var worlds_changed := _world_controls()
	var event := _events.event_at_pin()
	var moving: bool = _chart._drag != MOUSE_BUTTON_NONE
	var paused: bool = _deck.rate == 0.0 and not _deck.busy()
	if not worlds_changed and is_same(stamp, _stamp) and is_same(_positions, _events._stamp) and _last_pin == event \
			and _reason == _plan.tooltip_text and _moving == moving and _paused == paused:
		return
	_moving = moving
	_paused = paused
	_positions = _events._stamp
	_last_pin = event
	$Ship.disabled = _chart.coast == null
	_selection(event)
	_hints()


func _delay(seconds: float) -> String:
	# At launch a single pixel on the ruler may be a future solver tick
	# while the ordinary one-decimal caption still reads zero.
	return "<0.1 s" if seconds > 0.0 and seconds < 0.1 else Titles.delay(seconds)


func _draw() -> void:
	draw_rect(Rect2(0, 650, size.x, size.y - 650), SURFACE)
	draw_line(Vector2(0, 650), Vector2(size.x, 650), DIVIDER)
	if not _chart.coast:
		return
	_text(24, 677, _chart.primary_name, 20, PAPER, 143)
	_text(25, 697, _chart._ship.state.phase.to_upper(), 12, MINT, 143)
	var now: bool = _chart.probe.is_empty()
	var sample: Dictionary = _chart.coast.initial if now else _chart.probe
	var label := "NOW" if now else ("PINNED" if _chart.pinned else "PREVIEW")
	if not _last_pin.is_empty():
		label = Titles.NAMES[_last_pin].to_upper() + "   ·   PINNED"
	var tint := AMBER if _chart.pinned else MINT
	if $Ruler.visible:
		_ruler(sample.time_s, tint)
	_value(24, label, _delay(sample.time_s), 201, tint)
	_value(236, "CENTRE ALTITUDE", Titles.map_distance(sample.altitude_m), 156)
	_value(402, "INERTIAL SPEED", "%.1f m/s" % sample.speed_mps, 166)
	var location := Titles.coordinate(sample.lat_rad, "NS") + "   " + Titles.coordinate(sample.lon_rad, "EW")
	if $MotionHelp.visible:
		return
	_value(584, "GROUND POSITION", location, 242)
	if $Ruler.visible:
		_value(844, "FORECAST", _delay(_chart.end_s), 169)
		if not _chart.pinned:
			_text(1030, 773, "Select a point on the path", 15, MUTED, 226)
