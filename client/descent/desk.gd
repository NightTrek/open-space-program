extends "res://client/descent/presentation.gd"
## Range adapter. Copying, comparing and panning never send flight commands.
## Loading a proposal and arming it are separate, explicit pilot actions.
const Decimal = preload("res://client/controls/decimal.gd")
const Monitor = preload("res://core/descent/monitor.gd")
const Review = preload("res://client/descent/review.gd")
const Worker = preload("res://client/descent/worker.gd")
signal back
signal advance(seconds: float)
signal play_requested(enabled: bool)
signal steering_consumed(code: Key)
var _deck
var _owner
var _primary := ""
var _target := {}
var _held := {}
var _showing_cancel := false
var _worker: Worker
var _review: Review
var _trials := 0


func connect_range(host) -> void:
	_deck = host
	tapped.connect(_action)
	chart.targeted.connect(_mark)
	visibility_changed.connect(_visibility)
	$Delay.text_changed.connect(_new_delay)
	set_process(false)


func working() -> bool:
	return _worker != null


func _drop() -> void:
	if _worker:
		_worker.cancel()
	_review = null
	proposal = {}
	accepted = false


func _new_delay(_text: String) -> void:
	if proposal and not accepted:
		_drop()
		sync_flight()


func _visibility() -> void:
	if not is_visible_in_tree():
		_release_sticks()
		if working():
			_worker.cancel()


func _exit_tree() -> void:
	if _worker:
		_worker.cancel()
		_worker.thread.wait_to_finish()
		_worker = null


func _process(_delta: float) -> void:
	if not _worker:
		return
	if _worker.thread.is_alive():
		var progress := _worker.progress()
		if progress and progress.trials != _trials:
			_trials = progress.trials
			$Report.text = "Physical approaches   %d" % _trials
			$Footprint.text = "Best miss   " + Instruments.distance(progress.distance_m)
		return
	var result: Dictionary = _worker.thread.wait_to_finish()
	var stopped := _worker.cancelled()
	_worker = null
	set_process(false)
	if stopped or not is_visible_in_tree():
		_review = null
		if is_visible_in_tree():
			sync_flight("Rehearsal cancelled.")
		return
	if _owner != _deck.session.line.active() or not _review or not _review.current(_owner, {}):
		_drop()
		sync_flight("Flight changed. Rehearse again from the current state.")
	elif result.ok:
		proposal = result
		sync_flight()
	else:
		_review = null
		sync_flight(result.reason)


func _mode(selected: bool) -> void:
	if aiming != selected:
		_drop()
		aiming = selected
		sync_flight()


func _degrees(angle: float) -> String:
	var value := "%.7f" % rad_to_deg(angle)
	return "0.0000000" if value == "-0.0000000" else value


func _mark(place: Dictionary) -> void:
	var note := ""
	if aiming and place != _target:
		if accepted:
			note = "The mark changed. Scheduled burns keep their original commands."
		_drop()
	_target = place
	$Latitude.text = _degrees(place.lat_rad) if place else ""
	$Longitude.text = _degrees(place.lon_rad) if place else ""
	sync_flight(note)


func _choose() -> void:
	var north: String = $Latitude.text
	var east: String = $Longitude.text
	if not north.is_valid_float() or not east.is_valid_float():
		sync_flight("Enter numeric latitude and longitude in degrees.")
		return
	# Compare the submitted strings with the mark's own display. Editing
	# and restoring a field must keep the same full-precision coordinate.
	var keep_lat := not _target.is_empty() and north == _degrees(_target.lat_rad)
	var keep_lon := not _target.is_empty() and east == _degrees(_target.lon_rad)
	if keep_lat and keep_lon:
		sync_flight()
		return
	var latitude: float = _target.lat_rad if keep_lat else deg_to_rad(north.to_float())
	var longitude: float = _target.lon_rad if keep_lon else deg_to_rad(east.to_float())
	var site := Monitor.Ground.site(latitude, longitude)
	if not site:
		sync_flight("Check latitude (−90° to 90°) and longitude.")
		return
	if keep_lon:
		# Ground.site wraps longitude, which can round an already wrapped angle.
		site.lon_rad = longitude
	_mark(site)


func sync_flight(message := "") -> void:
	issue = message
	var line = _deck.session.line
	var ship = line.active()
	if not ship:
		return
	var queue: Dictionary = line.burns().view(ship) if line.burns() else {}
	var primary := Monitor.System.primary(ship.state.environment)
	if _owner != ship or primary != _primary:
		_drop()
		_owner = ship
		aiming = false
		_primary = primary
		_target = {}
		$Latitude.clear()
		$Longitude.clear()
		chart.automatic = true
	elif _review and not _review.current(ship, queue):
		if not accepted:
			issue = "Flight changed. Rehearse again from the current state."
		elif queue.get("nodes", []):
			issue = "The schedule or flight changed. Check the draft before arming."
		_drop()
	reading = Monitor.read(ship, _target, 128)
	if not reading.ok:
		$Notice.text = reading.reason
		return
	var armed: bool = queue.get("armed", false)
	if armed != _showing_cancel and $Arm.is_pressed():
		# A press on Cancel must never arm a draft after manual takeover.
		# Retire that press before present() enables the new action.
		$Arm.disabled = true
	_showing_cancel = armed
	var auto: bool = line.computer() != null and line.computer().active()
	present(ship, queue, _deck.rate, _deck.busy(), working(), auto)


func _command(id: String, value := 0.0) -> void:
	var line = _deck.session.line
	if not line.command(id, value):
		sync_flight(line.reason)
		return
	_drop()
	sync_flight()


func _simulate() -> void:
	if working():
		_worker.cancel()
		sync_flight("Cancelling rehearsal…")
		return
	if aiming and not _target:
		sync_flight("Mark a landing site first.")
		return
	if not $Delay.text.is_valid_float() and not reading.contact:
		sync_flight("Enter an orbital release delay in seconds.")
		return
	_drop()
	_review = Review.new()
	_review.capture(_owner)
	_worker = Worker.new()
	_trials = 0
	var error := _worker.start(_owner, 0.0 if reading.contact else $Delay.text.to_float(), _target if aiming else {})
	if error:
		_worker = null
		_review = null
	else:
		set_process(true)
	sync_flight(error)


func _install() -> void:
	var line = _deck.session.line
	if not proposal or line.active() != _owner or not _review or not _review.current(_owner, {}):
		_drop()
		sync_flight("Rehearse from the current flight before replacing burns.")
		return
	if not line.burn("replace", {"nodes": proposal.nodes}):
		sync_flight(line.reason)
		return
	_review.accept(line.burns().view(_owner).nodes)
	accepted = true
	sync_flight("Draft loaded. Review it in Burns or arm to fly.")


func _arm() -> void:
	var line = _deck.session.line
	var action := "cancel" if line.burns().active() else "arm"
	if not line.burn(action):
		sync_flight(line.reason)
		return
	if action == "arm":
		# The burn now owns the stamped controls. An earlier key-up
		# or leaving Descent must not issue a new manual command.
		var consumed := steering_keys(line.active())
		_held.clear()
		for code in consumed:
			steering_consumed.emit(code)
	if action == "cancel" or not accepted:
		_drop()
	sync_flight()


func _anchor() -> void:
	var s: Dictionary = _owner.state
	if s.secured:
		_command("release")
	elif reading.status == "grounded":
		_command("secure")
	else:
		_command("secure_on_contact", 0.0 if s.secure_on_contact else 1.0)


func _action(code: String) -> void:
	match code:
		"Back": back.emit()
		"Burns": _deck.open_planner()
		"Fit": chart.fit()
		"Track":
			chart.turn()
			sync_flight()
		"In": chart.zoom(0.5)
		"Out": chart.zoom(2.0)
		"Set": _choose()
		"Clear": _mark({})
		"Here": _mark(Monitor.Ground.site(reading.track.lat_rad, reading.track.lon_rad))
		"Free": _mode(false)
		"Aim": _mode(true)
		"Simulate": _simulate()
		"Use": _install()
		"Arm": _arm()
		"Next": advance.emit(next_s - _owner.state.elapsed_s)
		"Touch": advance.emit(proposal.arrival_s - _owner.state.elapsed_s)
		"Play": play_requested.emit(not _deck.busy() and _deck.rate == 0.0)
		"Advance":
			var seconds := Decimal.read($Interval.text)
			if is_finite(seconds) and seconds >= 0.0:
				advance.emit(seconds)
			else:
				sync_flight("Enter 0 or more seconds.")
		"Apply":
			if not $Throttle.text.is_valid_float():
				sync_flight("Enter a throttle percentage.")
			else:
				_command("throttle", $Throttle.text.to_float()/100.0)
		"Full":
			$Throttle.text = "100"
			_command("throttle", 1.0)
		"Cut":
			$Throttle.text = "0"
			_command("cut")
		"Manual": _command("manual")
		"Gear": _command("gear", 0.0 if _owner.state.controls.gear > 0 else 1.0)
		"Anchor": _anchor()
		"Stage": _command("stage")


func _release_sticks() -> void:
	if _held and _deck.session.line.active() == _owner:
		for key in _held:
			_deck.session.line.command(_deck.AXES[key][0], 0.0)
	_held.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _held:
		_release_sticks()


func steering_keys(ship) -> Array:
	return _held.keys() if is_visible_in_tree() and ship == _owner else []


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
			KEY_ESCAPE, KEY_L: _action("Back")
			KEY_N:
				if not $Burns.disabled:
					_action("Burns")
			KEY_SPACE: _action("Play")
			KEY_Z: _action("Full")
			KEY_X: _action("Cut")
			KEY_G: _action("Gear")
			_: return
	get_viewport().set_input_as_handled()
