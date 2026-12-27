extends "res://client/sandbox/flight_view/panel.gd"
## Standalone flight layout. Embedded desks retain their own navigation,
## geometry and input. No solver or checkpoint state belongs to this view.
const OrbitalView = preload("res://client/sandbox/orbital_view/view.gd")
var _host
var _orbit
var _back: Button
var _sky_rect: Rect2
var _tab_rect: Rect2
var _chrome: Array[Control] = []
var _compact := true
var _wide := false
var _covered := {}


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
	_sky_rect = _deck.sky.get_rect()
	_tab_rect = _host.nav.get_node("Workshop").get_rect()
	for item in deck.get_children():
		if item is Control and item.visible and item not in [_deck.sky, _deck.chart]:
			_chrome.append(item)
	_orbit = OrbitalView.new()
	_orbit.mount(deck)
	# Only the free flight deck and chart share the pilot shortcuts.
	for panel in [deck, deck.get_node("Time"), deck.get_node("Attitude"), _power, deck.chart, _orbit]:
		for button in panel.get_children():
			if button is Button:
				button.gui_input.connect(_release_pointer.bind(button))
	_back = UI.button(_host.nav, "Flight", _host.nav.get_node("Range").get_rect(),
		"Flight   F3", _toggle, true, 15)
	_back.tooltip_text = "Return to the compact instruments   F3"
	_back.hide()
	deck.visibility_changed.connect(_layout)
	deck.get_node("Report").visibility_changed.connect(_report_focus)
	_power.guide.connect(_guided)
	var message: Label = _host.nav._message
	message.visibility_changed.connect(_mirror_notice.bind(message))


# Power emits after validation of the target field. The deck connects
# first. A rejected handoff must leave every held axis intact.
func _guided(_target: float) -> void:
	if _deck.session.line.control_owner() == "ascent":
		_deck._held.clear()


func _report_focus() -> void:
	var report: Control = _deck.get_node("Report")
	if report.is_visible_in_tree():
		# A report covers the free desk. Leave the persistent Nav available
		# and keep Tab from arming an invisible control behind the sheet.
		for control in _deck.find_children("*", "Control", true, false):
			if control.is_visible_in_tree() and control.focus_mode != FOCUS_NONE and not report.is_ancestor_of(control):
				_covered[control] = control.focus_mode
				control.focus_mode = FOCUS_NONE
		report.get_node("Close").grab_focus()
	else:
		for control in _covered:
			if is_instance_valid(control):
				control.focus_mode = _covered[control]
		_covered.clear()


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
			_orbit.activate()
		else:
			_orbit.deactivate()
	var free := _free_view()
	_back.visible = free and not _compact
	_host.nav.get_node("Range").visible = not free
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
	nav._message.mouse_filter = MOUSE_FILTER_IGNORE if visible else MOUSE_FILTER_PASS
	var tab: Button = nav.get_node("Workshop")
	tab.position = Vector2(1166, 1) if visible else _tab_rect.position
	tab.size = Vector2(108, 36) if visible else _tab_rect.size


func _process(_delta: float) -> void:
	if not _deck or not _deck.is_visible_in_tree():
		return
	_layout()
	if visible and _deck.session and _deck.session.line.active():
		present(_host.nav._message)


func _controller_start(event: InputEvent, focus: Control) -> bool:
	if focus != null or not event is InputEventJoypadButton or not event.pressed:
		return false
	if event.button_index not in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		return false
	# Start on a visible, non-destructive control without firing it.
	var pause: Button = $Top/Pause if visible else _deck.get_node("Time/Speed0")
	pause.grab_focus()
	return true


func _input(event: InputEvent) -> void:
	if not _free_view():
		return
	if event is InputEventKey and event.keycode == KEY_F3 and not event.is_command_or_control_pressed() and not event.alt_pressed:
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
			and (event.ctrl_pressed or event.meta_pressed or event.alt_pressed or event.shift_pressed):
		get_viewport().set_input_as_handled()
		return
	# Modified steering presses can cancel a guided flight. Let Nav
	# keep its save shortcut, and always pass releases for held axes.
	if event is InputEventKey and event.pressed and not focus is LineEdit and _deck.AXES.has(event.keycode):
		var saving: bool = event.keycode == KEY_S and event.is_command_or_control_pressed()
		if not saving and (event.ctrl_pressed or event.meta_pressed or event.alt_pressed):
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
