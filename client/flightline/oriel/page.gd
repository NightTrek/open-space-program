extends "res://client/flightline/oriel/panel.gd"
## Oriel observes, never issues commands. A mark belongs to this view of
## one live piece in its current frame, outside the workshop save.
const Caption = preload("res://client/controls/caption.gd")
const Home = preload("res://core/flightline/home_bearing.gd")
const Guidance = preload("res://client/controls/guidance.gd")
signal back
@warning_ignore("unused_signal")
signal advance(seconds: float)
@warning_ignore("unused_signal")
signal play_requested(enabled: bool)

var _deck
var _mark := {}
var reading := {}
var watching := false
var _first := true


func connect_range(host: Control) -> void:
	_deck = host
	action.connect(_act)
	visibility_changed.connect(func(): _first = true)


func discard() -> void:
	reading = {}
	_mark = {}
	watching = false


func _read(line) -> void:
	if reading and not Home.continues(line, reading):
		discard()
	reading = Home.read(line, _mark)
	if not reading.ok or not reading.target:
		watching = false


func callout(line) -> String:
	if not watching and not _mark:
		reading = {}
		return ""
	_read(line)
	if not watching:
		return ""
	var target := "Mark" if _mark else "Home"
	return "%s %s   ·   %s   ·   Track %s" % [target, direction(reading.bearing_rad),
			UI.distance(reading.distance_m), direction(reading.track_rad)]


func _message() -> String:
	if not reading.ok:
		return reading.reason
	if not reading.target:
		return reading.target_reason + " Mark the point below the vehicle to start."
	if reading.bearing_rad == null:
		if reading.distance_m == 0:
			return "Directly over the target. A bearing appears as you move away."
		return "Target opposite the vehicle. There is no unique shortest direction."
	if reading.track_rad == null:
		return "No ground track yet. The diamond points toward the target."
	if watching:
		return "Watch on. Oriel will update the flight strip as the craft moves."
	return "The diamond points to the target. The arrow shows motion over the ground."


func sync_flight(message := "") -> void:
	if not is_visible_in_tree():
		return
	var line = _deck.session.line
	_read(line)
	var title := "%s    /    %s" % [line.active().state.name, line.primary_id().capitalize()]
	display(reading, Caption.single_line(title), Guidance.read(line).label, message if message else _message(), watching)
	if _first:
		_first = false
		$Back.grab_focus()


func _act(id: String) -> void:
	if not is_visible_in_tree():
		return
	if id == "Back":
		back.emit()
		return
	var line = _deck.session.line
	if not Home.continues(line, reading):
		discard()
		sync_flight("Flight changed. Check the current point before choosing again.")
		return
	var now := Home.read(line, _mark)
	if now.epoch_s != reading.epoch_s or now.point != reading.point or now.target != reading.target:
		sync_flight("Position changed. Check the new reading before choosing again.")
		return
	match id:
		"Mark":
			if now.ok:
				_mark = now.point
		"Home":
			if now.launch:
				_mark = {}
		"Watch":
			if now.ok and now.target:
				watching = true
				back.emit()
				return
		"Stop":
			watching = false
	sync_flight()
	if id == "Home" or id == "Stop":
		$Watch.grab_focus()


func keyboard(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_TAB:
			Fields.cycle(order, get_viewport().gui_get_focus_owner(), event.shift_pressed)
		KEY_ESCAPE, KEY_I:
			if event.is_command_or_control_pressed() or event.alt_pressed:
				return
			_act("Back")
		_:
			return
	get_viewport().set_input_as_handled()
