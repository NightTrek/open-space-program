extends "res://client/maneuvers/desk.gd"
## Adapter for the range clock. The ordinary flight displays are put away
## while the planner owns gestures and restored to the same camera on return.
var _deck


func connect_range(host) -> void:
	_deck = host
	command_requested.connect(_request)
	set_process_input(false)
	ui.buttons.Apply.draw.connect(set_process_input.bind(false))


# N can reopen the same draft before the next frame. A mouse press
# belongs to Add or Update only once that button has drawn on this visit.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var apply: Button = ui.buttons.Apply
		if apply.is_visible_in_tree() and not apply.disabled and apply.get_global_rect().has_point(event.position):
			get_viewport().set_input_as_handled()


# A hidden held button can emit pressed as the GUI drops the mouse grab.
# Cancel momentary actions before this desk hides its controls.
func _visibility() -> void:
	set_process_input(is_visible_in_tree())
	if not is_visible_in_tree():
		for button in ui.buttons.values():
			if not button.toggle_mode and not button.disabled and button.is_pressed():
				button.disabled = true
				button.disabled = false
	super._visibility()


func sync_flight(issue := "") -> void:
	var line = _deck.session.line
	var actual = line.active()
	var peers_in_frame := []
	var labels := []
	for flight in line.flights:
		var candidate = flight.bodies[0]
		if candidate != actual and candidate.state.environment == actual.state.environment:
			peers_in_frame.append(candidate)
			labels.append("%02d    /    %s" % [flight.id, flight.blueprint.name])
	if not issue and actual.state.phase in ["pad", "runway", "secured"]:
		issue = "On deck. Return to Flight and launch to see a free trajectory."
	present(actual, line.burns(), peers_in_frame, _deck.busy() or _deck.rate > 0.0, issue)
	for index in labels.size():
		if ui.peers.get_item_text(index) != labels[index]:
			ui.peers.set_item_text(index, labels[index])


func _request(action: String, args: Dictionary) -> void:
	var line = _deck.session.line
	var ok: bool = line.burn(action,args)
	sync_flight("" if ok else line.reason)


func keyboard(event: InputEventKey) -> void:
	if not event.pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		if event.keycode==KEY_ESCAPE:
			focus.release_focus()
			get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_ESCAPE, KEY_N:
			back.emit()
		KEY_SPACE:
			play_requested.emit(not running)
		_:
			return
	get_viewport().set_input_as_handled()
