extends "res://client/relaunch/presentation.gd"
## Arming, starting time and taking manual control are separate actions.
## Only the shared range can dispatch a command to the selected vehicle.
const Decimal = preload("res://client/controls/decimal.gd")
const Guidance = preload("res://client/controls/guidance.gd")
signal back
signal advance(seconds: float)
signal play_requested(enabled: bool)
signal steering_consumed(code: Key)
var _deck
var _owner
var _controller
var _primary := ""
var _preset := NAN
var _preset_text := ""
var _held := {}
var _guided_keys := {}


func connect_range(host) -> void:
	_deck = host
	tapped.connect(_action)
	dial.selected.connect(_select)
	visibility_changed.connect(_visibility)
	for field in [$Height, $Bearing]:
		field.text_changed.connect(_edit)
		field.text_submitted.connect(func(_value): field.release_focus())


func _edit(_value: String) -> void:
	sync_flight()


func _select(angle: float) -> void:
	if not $Bearing.editable:
		return
	$Bearing.text = String.num(angle, 3)
	sync_flight()


func _visibility() -> void:
	if not is_visible_in_tree():
		_release()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_guided_keys.clear()
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release()


func _release() -> void:
	_guided_keys.clear()
	if _held and _deck.session.line.active() == _owner:
		for key in _held:
			_deck.session.line.command(_deck.AXES[key][0], 0.0)
	_held.clear()


func _altitude() -> float:
	return $Height.text.to_float()*1000.0 if $Height.text.is_valid_float() else NAN


## An untouched readout may have fewer decimals than the stored heading.
func _bearing() -> float:
	if _preset_text != "" and $Bearing.text == _preset_text:
		return _preset
	return $Bearing.text.to_float() if $Bearing.text.is_valid_float() else NAN


func sync_flight(issue := "") -> void:
	var line = _deck.session.line
	var ship = line.active()
	if not ship:
		return
	var pilot = line.computer()
	var program: Dictionary = pilot.state if pilot else {}
	var primary := Launch.System.primary(ship.state.environment)
	var pad: Dictionary = line.current().local_pad(ship)
	var replaced: bool = _owner != ship or primary != _primary
	if replaced or pilot != _controller:
		_guided_keys.clear()
	if replaced:
		_owner = ship
		_primary = primary
		$Height.text = "120" if Launch.Airless.accepts(ship.state) else "150"
		_preset = Launch.Course.default_heading_deg(ship, pad)
		_preset_text = String.num(_preset, 10).trim_suffix(".0")
		$Bearing.text = _preset_text
	reading = Launch.sample(ship, line.pieces(), program, _altitude(), _bearing(), pad)
	if not reading:
		$Notice.text = "The selected flight has no local frame."
		return
	# Flight.guide replaces the computer. The pilot may have changed
	# while this page was hidden, even if the craft stayed selected.
	if (replaced or pilot != _controller) and program and reading.plan:
		$Height.text = String.num(program.target_m/1000.0, 6)
		$Bearing.text = String.num(reading.plan.heading_deg, 3)
	_controller = pilot
	present(ship, pilot, line.burns(), _deck.rate, _deck.busy(), issue, Guidance.read(line))


func _guide() -> void:
	var line = _deck.session.line
	if not is_finite(_altitude()) or _altitude() <= 0.0:
		sync_flight("Enter a positive orbital altitude in kilometres.")
	elif not is_finite(_bearing()):
		sync_flight("Enter a finite compass bearing in degrees.")
	elif not line.guide(_altitude(), _bearing()):
		sync_flight(line.reason)
	else:
		# A repeat from the previous hold can arrive before the real key-up.
		var consumed := steering_keys(line.active())
		_held.clear()
		_guided_keys.clear()
		for code in consumed:
			_guided_keys[code] = false
			steering_consumed.emit(code)
		_controller = line.computer()
		sync_flight()


func _command(id: String, value := 0.0) -> void:
	var line = _deck.session.line
	if not line.command(id, value):
		sync_flight(line.reason)
		return
	if _deck.busy():
		_deck.pause()
	sync_flight()


func _action(id: String) -> void:
	match id:
		"Back": back.emit()
		"Burns": _deck.open_planner()
		"North": _select(0.0)
		"East": _select(90.0)
		"South": _select(180.0)
		"West": _select(270.0)
		"Guide": _guide()
		"Manual": _command("manual")
		"Full": _command("throttle", 1.0)
		"Cut": _command("cut")
		"Stage": _command("stage")
		"Gear": _command("gear", 0.0 if _owner.state.controls.gear > 0 else 1.0)
		"Anchor": _command("release" if _owner.state.secured else "secure")
		"Play": play_requested.emit(not _deck.busy() and _deck.rate == 0.0)
		"Advance":
			var seconds := Decimal.read($Interval.text)
			if is_finite(seconds) and seconds >= 0.0:
				advance.emit(seconds)
			else:
				sync_flight("Enter 0 or more seconds.")
		"Next":
			var program: Dictionary = _deck.session.line.computer().state
			if program.get("phase") == "transfer":
				advance.emit(program.next_tick/float(program.hz)-_owner.state.elapsed_s)


func steering_keys(ship) -> Array:
	return _held.keys() if is_visible_in_tree() and ship == _owner else []


# X11 can label a new press as echo before Godot dispatches the queued
# release. Only recover a key Guide took, in that release's input batch.
func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not _guided_keys.has(event.keycode):
		return
	var code: Key = event.keycode
	if not _guided_keys[code]:
		if not event.pressed:
			_guided_keys[code] = true
			_end_release.call_deferred(code)
		return
	_guided_keys.erase(code)
	if not event.pressed or not event.echo or event.get_modifiers_mask() or Input.is_key_pressed(code):
		return
	var line = _deck.session.line
	if line.active() == _owner and line.computer() == _controller and line.control_owner() == "ascent":
		keyboard(event)


func _end_release(code: Key) -> void:
	if _guided_keys.get(code, false):
		_guided_keys.erase(code)


func keyboard(event: InputEventKey) -> void:
	var key := event.keycode
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit and not _held.has(key):
		if event.pressed and key in [KEY_ENTER, KEY_ESCAPE]:
			focus.release_focus()
			get_viewport().set_input_as_handled()
		return
	if _deck.AXES.has(key):
		if event.pressed:
			_held[key] = true
		elif _held.has(key):
			_held.erase(key)
		else:
			return
		var axis: String = _deck.AXES[key][0]
		var value := 0.0
		for code in _held:
			if _deck.AXES[code][0] == axis:
				value += _deck.AXES[code][1]
		_command(axis, value)
	elif not event.pressed:
		return
	else:
		match key:
			KEY_H, KEY_ESCAPE: _action("Back")
			KEY_N:
				if not $Burns.disabled:
					_action("Burns")
			KEY_SPACE: _action("Play")
			KEY_X: _action("Cut")
			KEY_Z: _action("Full")
			KEY_G: _action("Gear")
			_: return
	get_viewport().set_input_as_handled()
