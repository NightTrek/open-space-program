extends "res://client/maneuvers/desk.gd"
## Adapter for the range clock. The ordinary flight displays are put away
## while the planner owns gestures and restored to the same camera on return.
var _deck
var _previous: Array[Control] = []


func connect_range(host) -> void:
	_deck = host
	command_requested.connect(_request)
	advance.connect(host.advance)
	play_requested.connect(_play)
	back.connect(_return_to_flight)


func open() -> void:
	_deck.pause()
	_previous.clear()
	for item in _deck.get_children():
		if item!=self and item is Control and item.visible:
			_previous.append(item)
			item.hide()
	show()
	var line = _deck.session.line
	var on_deck: bool = line.active().state.phase in ["pad", "runway", "secured"]
	sync_flight("On deck. Return to Flight and launch to see a free trajectory." if on_deck else "")
	# Name duplicates are common after a second rollout. Keep the stable
	# launch numbers shown by Flights when omitting the active vehicle.
	var index := 0
	for flight in line.flights:
		if flight != line.current():
			ui.peers.set_item_text(index, "%02d    /    %s" % [flight.id, flight.blueprint.name])
			index += 1


func put_away() -> void:
	hide()
	for control in _previous:
		control.show()
	_previous.clear()


func sync_flight(issue := "") -> void:
	var line = _deck.session.line
	present(line.active(),line.burns(),line.companions(),_deck.busy() or _deck.rate>0.0,issue)


func _request(action: String, args: Dictionary) -> void:
	var line = _deck.session.line
	var ok: bool = line.burn(action,args)
	sync_flight("" if ok else line.reason)


func _play(enabled: bool) -> void:
	_deck.set_speed(1.0 if enabled else 0.0)


func _return_to_flight() -> void:
	_deck.pause()
	put_away()
	_deck.refresh()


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
			_return_to_flight()
		KEY_SPACE:
			_play(not running)
		_:
			return
	get_viewport().set_input_as_handled()
