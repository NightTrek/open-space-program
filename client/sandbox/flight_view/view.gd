extends "res://client/sandbox/flight_view/panel.gd"
## Standalone flight layout. Embedded desks retain their own navigation,
## geometry and input. No solver or checkpoint state belongs to this view.
signal guide_took_key(code: Key)
signal pad_confirmed(device: int)

const OrbitalView = preload("res://client/sandbox/orbit_overview/view.gd")
var _host
var _orbit
var _back: Button
var _panel_stage: Button
var _stage_plate := UI.box(UI.PANEL, 4)
var _stage_quiet: StyleBoxFlat
var _stage_hint := ""
var _stage_plain := ""
var _stage_speech := ""
var _stage_points := 0
var _sky_rect: Rect2
var _tab_rect: Rect2
var _tab_points := 0
var _tab_back: Panel
var _chrome: Array[Control] = []
var _compact := true
var _wide := false
var _covered := {}
var _return_fleet := false
var _label_filters := {}


func _ready() -> void:
	_host = get_parent()
	_host.ready.connect(_mount)


func _mount() -> void:
	if get_tree().current_scene != _host:
		process_mode = PROCESS_MODE_DISABLED
		return
	_host.child_entered_tree.connect(_watch)


func _watch(node: Node) -> void:
	if node.name == "Range":
		node.ready.connect(_bind.bind(node), CONNECT_ONE_SHOT)


func _bind(deck: Control) -> void:
	build(deck, _toggle)
	var centre := _button($Top, "Centre", Rect2(1126, 1, 73, 36), "Centre F1",
		"Pause and open Flight centre   F1", _host.nav.action.emit.bind("Centre"), CASE, 14)
	centre.accessibility_name = "Flight centre"
	_panel_stage = _power.get_node("Stage")
	_panel_stage.clip_text = true
	_stage_points = _panel_stage.get_theme_font_size("font_size")
	_panel_stage.focus_entered.connect(_stage_focus)
	_panel_stage.focus_exited.connect(_end_stage_focus)
	_sky_rect = _deck.sky.get_rect()
	_tab_rect = _host.nav.get_node("Workshop").get_rect()
	_tab_points = _host.nav.get_node("Workshop").get_theme_font_size("font_size")
	# Navigation can use transparent tabs on its full-width strip.
	# When the strip is hidden, keep Assembly readable over the sky.
	_tab_back = UI.panel(_host.nav.get_node("Workshop"), Rect2(0, 0, 72, 36), CASE)
	_tab_back.add_theme_stylebox_override("panel", UI.box(CASE, 7))
	_tab_back.show_behind_parent = true
	_tab_back.hide()
	for item in deck.get_children():
		if item is Control and item.visible and item not in [_deck.sky, _deck.chart]:
			_chrome.append(item)
	_orbit = OrbitalView.new()
	_orbit.clock = $Top/Pause
	_orbit.mount(deck)
	# Only the free flight deck and chart share the pilot shortcuts.
	for panel in [deck, deck.get_node("Time"), deck.get_node("Attitude"), _power, deck.chart, _orbit]:
		for button in panel.get_children():
			if button is Button or button is Slider:
				_commands.append(button)
			if button is Button:
				button.gui_input.connect(_release_pointer.bind(button))
	_back = UI.button(_host.nav, "Flight", _host.nav.get_node("Range").get_rect(),
		"Flight   F3", _toggle, true, 15)
	_back.tooltip_text = "Return to the compact instruments   F3"
	_back.hide()
	deck.visibility_changed.connect(_layout)
	deck.get_node("Report").visibility_changed.connect(_report_focus)
	deck.get_node("Report/Close").gui_input.connect(_report_close_input)
	_power.guide.connect(_guided)
	deck.child_entered_tree.connect(_watch_page)
	var message: Label = _host.nav._message
	message.visibility_changed.connect(_mirror_notice.bind(message))


# Pages are created on first use and reused after Back. Keep a held
# input with its original control until the corresponding release.
func _watch_page(page: Node) -> void:
	if page.name == &"LoadPaths" and not page.is_connected("confirm_held", pad_confirmed.emit):
		page.connect("confirm_held", pad_confirmed.emit)
	if page.name not in [&"Departure", &"Descent"]:
		return
	if not page.is_connected("steering_consumed", guide_took_key.emit):
		page.connect("steering_consumed", guide_took_key.emit)


# Power emits after validation of the target field. The deck connects
# first. A rejected handoff must leave every held axis intact.
func _guided(_target: float) -> void:
	var line = _deck.session.line
	if line.control_owner() == "ascent":
		for code in _deck._held:
			if _deck._held[code] == line.active():
				guide_took_key.emit(code)
		_deck._held.clear()


# The report handles raw A on press and returns focus to the deck.
# Keep that press with Close until the same device releases it.
func _report_close_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A \
			and not event.is_action_pressed("ui_accept") and not _deck.get_node("Report").visible:
		pad_confirmed.emit(event.device)


func _report_focus() -> void:
	var report: Control = _deck.get_node("Report")
	if report.is_visible_in_tree():
		_return_fleet = _compact and $Top/Fleet.has_focus(true)
		_layout()
		# A report covers the free desk. Leave the persistent Nav available
		# and keep Tab from arming an invisible control behind the sheet.
		for control in _deck.find_children("*", "Control", true, false):
			if control.is_visible_in_tree() and control.focus_mode != FOCUS_NONE and not report.is_ancestor_of(control):
				_covered[control] = control.focus_mode
				# Report restores its opener before this callback runs on
				# close. Keep it out of Tab traversal but able to take focus.
				control.focus_mode = FOCUS_CLICK if control == report._opener else FOCUS_NONE
		report.get_node("Close").grab_focus()
	else:
		for control in _covered:
			if is_instance_valid(control):
				control.focus_mode = _covered[control]
		_covered.clear()
		_layout()
		if _return_fleet and visible and _free_view():
			$Top/Fleet.grab_focus()
		_return_fleet = false


func _free_view() -> bool:
	return _deck and _deck.is_visible_in_tree() and not _deck.pages.current and not _deck.get_node("Report").visible


func _toggle() -> void:
	if _free_view():
		_compact = not _compact
		_layout()


func _layout() -> void:
	if not _deck:
		return
	var here: bool = _deck.is_visible_in_tree()
	var wide: bool = here and _compact
	# Pages remember the visible controls they replace. Keep the underlying
	# layout intact and return the navigation strip while a page owns input.
	if wide != _wide:
		_wide = wide
		for item in _chrome:
			item.visible = not wide
		var rect := Rect2(Vector2.ZERO, size) if wide else _sky_rect
		_deck.sky.position = rect.position
		_deck.sky.size = rect.size
		if wide:
			# A drag in the detailed chart cannot continue through a
			# change of scale. The old handler will miss the release.
			_orbit._cancel_drag()
			_orbit.activate()
		else:
			_orbit.deactivate()
	var free := _free_view()
	_back.visible = free and not _compact
	_host.nav.get_node("Range").visible = not free
	# Mounting Centre puts Nav last. Even when Panel hides this view,
	# cancel a held flight command before Nav handles the next shortcut.
	if free and not _compact and get_index() < _host.nav.get_index():
		_host.move_child(self, -1)
	var show_panel := free and _compact
	if show_panel == visible:
		return
	visible = show_panel
	if visible:
		_host.move_child(self, -1)
	else:
		$Notice.hide()
	var nav: Control = _host.nav
	nav.self_modulate = Color.TRANSPARENT if visible else Color.WHITE
	nav.mouse_filter = MOUSE_FILTER_IGNORE if visible else MOUSE_FILTER_STOP
	for key in ["Centre", "Save", "Restore", "Backup"]:
		nav.get_node(key).visible = not visible
	for child in nav.get_children():
		if child is Label:
			child.self_modulate = nav.self_modulate
			# Transparent labels can still own a tooltip over the altimeter.
			if visible:
				_label_filters[child] = child.mouse_filter
				child.mouse_filter = MOUSE_FILTER_IGNORE
			elif _label_filters.has(child):
				child.mouse_filter = _label_filters[child]
	if not visible:
		_label_filters.clear()
	var tab: Button = nav.get_node("Workshop")
	tab.add_theme_font_size_override("font_size", 14 if visible else _tab_points)
	tab.position = Vector2(1204, 1) if visible else _tab_rect.position
	tab.size = _tab_back.size if visible else _tab_rect.size
	_tab_back.visible = visible


# The detailed desk updates its caption whenever the flight changes.
# Remember the latest normal caption so leaving focus cannot undo an
# ignition or replace the exhausted-stage message.
func _stage_focus() -> void:
	if not _panel_stage.has_focus() or _panel_stage.disabled or not _panel_stage.is_visible_in_tree() \
			or not _deck.session or not _deck.session.line.active() or _deck.session.line.control_owner() == "locked":
		_end_stage_focus()
		return
	# Power can switch Stage from a quiet key to the bright runway
	# action without changing its label. Keep the edge inside the face.
	var face := _panel_stage.get_theme_stylebox("normal") as StyleBoxFlat
	if face and face.bg_color.a == 0.0:
		_stage_quiet = face
		_panel_stage.add_theme_stylebox_override("normal", _stage_plate)
		face = _stage_plate
	var ring := _selected_ring if face and face.bg_color.get_luminance() > 0.5 else _idle_ring
	if _panel_stage.get_theme_stylebox("focus") != ring:
		_panel_stage.add_theme_stylebox_override("focus", ring)
	if _panel_stage.text == _stage_hint and not _stage_hint.is_empty():
		return
	if _stage_hint.is_empty():
		_stage_speech = _panel_stage.accessibility_description
		_panel_stage.accessibility_description = _panel_stage.tooltip_text + ". Enter or Space stages. Esc clears focus."
	_stage_plain = _panel_stage.text
	Rail.command(_panel_stage, _deck.session.line.active().state.stage, true, true)
	_stage_hint = _panel_stage.text


func _end_stage_focus() -> void:
	if _stage_quiet:
		if _panel_stage.get_theme_stylebox("normal") == _stage_plate:
			_panel_stage.add_theme_stylebox_override("normal", _stage_quiet)
		_stage_quiet = null
	if _stage_hint.is_empty() and _panel_stage.text == _stage_plain:
		return
	if not _stage_hint.is_empty():
		if _panel_stage.text == _stage_hint:
			_panel_stage.text = _stage_plain
		_panel_stage.accessibility_description = _stage_speech
		_stage_hint = ""
	_stage_plain = _panel_stage.text
	var face := _panel_stage.get_theme_font("font")
	_panel_stage.add_theme_font_size_override("font_size", Rail.fit_points(face, _stage_plain, 201, _stage_points))


func _process(_delta: float) -> void:
	_shown.clear()
	if not _deck or not _deck.is_visible_in_tree():
		return
	_layout()
	if not _deck.session or not _deck.session.line.active():
		return
	if visible:
		present(_host.nav._message)
	elif _panel_stage.has_focus() or not _stage_hint.is_empty() or _panel_stage.text != _stage_plain:
		_stage_focus()
	# Remember which pilot controls were actually presented, including
	# detailed controls left visible underneath the report.
	if _free_view():
		for control in _commands:
			if control.is_visible_in_tree():
				_shown[control] = true


func _controller_start(event: InputEvent, focus: Control) -> bool:
	if focus != null or not event is InputEventJoypadButton or not event.pressed:
		return false
	if event.button_index not in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		return false
	# Start on a visible, non-destructive control without firing it.
	var pause: Button = $Top/Pause if visible else _deck.get_node("Time/Speed0")
	pause.grab_focus()
	return true


func _shortcut(event: InputEventKey) -> bool:
	return event.ctrl_pressed or event.meta_pressed or event.alt_pressed


func _modified_command(event: InputEventKey) -> bool:
	# Save belongs to Nav. Releases must reach the original steering
	# owner even when a modifier went down after a bare key.
	if not _shortcut(event) or not event.pressed:
		return false
	var code := event.keycode
	if code == KEY_S and event.is_command_or_control_pressed():
		return false
	return _deck.AXES.has(code) or _deck.SHORTCUTS.has(code) or code in [
		KEY_C, KEY_M, KEY_N, KEY_L, KEY_R, KEY_H, KEY_T, KEY_I]


func _cancel_command_press(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	var restore := event.keycode == KEY_O and event.is_command_or_control_pressed()
	if not restore and (_compact or _shortcut(event) or event.keycode not in [
		KEY_F1, KEY_F3, KEY_H, KEY_N, KEY_L, KEY_R, KEY_T, KEY_I]):
		return
	# Hiding a panel can emit pressed. Restore can also replace a flight
	# under the pointer in either layout. A toggle reports its selected
	# state even while a new press is down.
	for button in _commands:
		if button is Button and not button.disabled and button.is_visible_in_tree() \
				and (restore if button.toggle_mode else button.is_pressed()):
			button.disabled = true
			button.disabled = false


func _input(event: InputEvent) -> void:
	# A shortcut can open a desk or switch to the map between a pointer
	# press and release, before another process frame. Retire the old
	# controls before Godot routes this event to the focused button.
	var free := _free_view()
	if _compact and visible != free:
		_layout()
	if free and visible and $Exterior.visible == _deck.chart.visible:
		present(_host.nav._message)
	# In one input batch the ruler can become Stage, or Stage can turn
	# into Play. Suppress only a new press at a changed pilot control.
	# Keep releases, drags and shared controls such as Pause live.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for control in _commands:
			var shown := free and control.is_visible_in_tree()
			if shown != _shown.has(control) and control.get_global_rect().has_point(event.position):
				get_viewport().set_input_as_handled()
				return
	if not free:
		return
	if event is InputEventKey:
		_cancel_command_press(event)
	if event is InputEventKey and event.keycode == KEY_F3 and not _shortcut(event):
		if event.pressed and not event.echo:
			_toggle()
		get_viewport().set_input_as_handled()
		return
	# The shared deck processes Enter and Space before the normal GUI pass.
	# An explicit keyboard selection takes priority in either layout.
	var focus := get_viewport().gui_get_focus_owner()
	# A modified key belongs to a shortcut, never a bare pilot command.
	# Keep editing, saved-flight shortcuts and steering releases intact.
	if event is InputEventKey and not focus is LineEdit and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z, KEY_X] \
			and (_shortcut(event) or event.shift_pressed):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and not focus is LineEdit and _modified_command(event):
		get_viewport().set_input_as_handled()
		return
	if _controller_start(event, focus):
		get_viewport().set_input_as_handled()
		return
	var cancel: bool = (event is InputEventKey and event.keycode == KEY_ESCAPE) or (
		event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B)
	# Finishing a throttle or trim adjustment cannot also fire a stage.
	# Space still operates the clock, as advertised on the trim strip.
	var finish: bool = (event is InputEventKey and event.keycode in [KEY_ENTER, KEY_KP_ENTER]) or (
		event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A)
	var slider: bool = focus is Slider and _deck.is_ancestor_of(focus)
	if (cancel and focus is Button) or (slider and (finish or cancel)):
		if event.is_pressed() and not event.is_echo():
			focus.release_focus()
		get_viewport().set_input_as_handled()
		return
	var accept: bool = finish or (event is InputEventKey and event.keycode == KEY_SPACE)
	if accept and focus is Button and (is_ancestor_of(focus) or _deck.is_ancestor_of(focus)):
		get_viewport().set_input_as_handled()
		if event.is_pressed() and not event.is_echo() and not focus.disabled:
			if event is InputEventJoypadButton:
				if not focus.is_visible_in_tree():
					return
				# The action can move focus or open a page before A comes up.
				pad_confirmed.emit(event.device)
			focus.pressed.emit()
		return
	if not visible:
		return
	# Exterior starts camera gestures before GUI dispatch. Protect floating
	# instruments without swallowing drag releases from the open sky.
	if event is InputEventMouseButton and event.pressed and not _deck.chart.visible:
		var at: Vector2 = make_input_local(event).position
		if Rect2(462, 40, 356, 16).has_point(at) or ($Notice.visible and $Notice.get_rect().has_point(at)) \
				or ($Watch.visible and $Watch.get_rect().has_point(at)):
			get_viewport().set_input_as_handled()
		return
	# Nav owns activation of its own buttons. The other shortcuts must
	# agree with the selected body's actual ability to stage or steer.
	if not event is InputEventKey or (accept and focus is Button):
		return
	var line = _deck.session.line
	if event.keycode in [KEY_ENTER, KEY_X, KEY_Z] and (line.control_owner() == "locked" \
			or (event.keycode == KEY_ENTER and line.active().state.stage < 0)):
		get_viewport().set_input_as_handled()
