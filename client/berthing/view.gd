extends Control
## Standalone receiver-relative flight view. The host owns the physical
## pair and all time advancement, including pause and checkpoint policy.
signal command_requested(action: String, args: Dictionary)
signal play_requested(enabled: bool)
signal advance(seconds: float)
signal back()

const Decimal = preload("res://client/controls/decimal.gd")
const Observer = preload("res://client/berthing/observer.gd")
const Console = preload("res://client/berthing/console.gd")
const Picker = preload("res://client/berthing/ports.gd")
const KEYS = Console.KEYS
var eye := Observer.new()
var ui := Console.new()
var collars := Picker.new()
var pair
var reading := {}
var running := false
var warning := ""
var _held := {}


func _ready() -> void:
	size = Vector2(1280,724)
	eye.name = "Observer"
	eye.position = Vector2(14,64)
	eye.size = Vector2(890,542)
	add_child(eye)
	ui.name = "Console"
	ui.panel = self
	ui.size = size
	add_child(ui)
	collars.name = "Picker"
	collars.panel = self
	collars.size = size
	collars.hide()
	add_child(collars)
	visibility_changed.connect(_visibility)
	if reading:
		_sync()


func present(operation, playing := false, issue_text := "") -> void:
	if not operation:
		return
	var state: Dictionary = operation.view()
	if not state:
		return
	var changed: bool = operation!=pair
	pair = operation
	running = playing
	warning = issue_text
	reading = state
	if changed:
		_held.clear()
		collars.hide()
		if is_node_ready():
			ui.gain.text = "100"
			ui.interval.text = "1"
			ui.distance.text = ""
		eye.select(0)
	if reading.mode!="manual":
		_held.clear()
	if is_node_ready():
		_sync()


func _sync() -> void:
	eye.sync(pair,reading)
	ui.refresh()


func _visibility() -> void:
	if not is_visible_in_tree():
		collars.hide()
		_stop()
	elif reading:
		_sync()


func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and is_visible_in_tree():
		_stop()


func _stop() -> void:
	if _held:
		_held.clear()
		command_requested.emit("manual",{})
	if running:
		play_requested.emit(false)


func leave() -> void:
	_stop()
	back.emit()


func request(action: String, args: Dictionary = {}) -> void:
	warning = ""
	command_requested.emit(action,args)


func issue(action: String) -> void:
	var args := {}
	if action in ["hold","retreat"]:
		var entered := ui.distance.text.strip_edges()
		if entered:
			if not entered.is_valid_float() or not is_finite(entered.to_float()):
				ui.advise("Enter a finite standoff in metres, or leave it empty for automatic spacing.",ui.UI.SUN)
				return
			args.gap_m = entered.to_float()
	_held.clear()
	request(action,args)


func play() -> void:
	play_requested.emit(not running)


func step() -> void:
	var seconds := Decimal.read(ui.interval.text)
	if not is_finite(seconds) or seconds < 0.0:
		ui.advise("Enter a finite nonnegative interval in seconds.",ui.UI.SUN)
		return
	if running:
		play_requested.emit(false)
	advance.emit(seconds)


func pick_ports() -> void:
	_stop()
	collars.open()


func camera(index: int) -> void:
	eye.select(index)
	ui.refresh()


func camera_name() -> String:
	return Observer.MODES[eye.mode]


func cycle_camera() -> String:
	camera((eye.mode+1)%Observer.MODES.size())
	return camera_name()


func touch(key: Key, down: bool) -> void:
	_axis(key,down,true)


func _axis(key: Key, down: bool, pointer: bool) -> void:
	if reading.locked:
		return
	var axis: String = KEYS[key][2]
	var throttle: float = reading.controls[axis]
	if down:
		var text := ui.gain.text.strip_edges()
		if not text.is_valid_float() or not is_finite(text.to_float()) or text.to_float()<0.0 or text.to_float()>100.0:
			ui.advise("Input is a percentage of actuator authority. Enter 0 through 100.",ui.UI.SUN)
			return
		var amount: float = KEYS[key][3]*text.to_float()*0.01
		if pointer and not running:
			# A paused pointer click leaves the command set for a timed
			# step. A second click clears it. Live buttons are momentary.
			throttle = 0.0 if throttle==amount else amount
		else:
			_held[key] = amount
			throttle = _sum(axis)
	elif _held.has(key):
		_held.erase(key)
		throttle = _sum(axis)
	else:
		return
	var command := "turn" if axis in ["yaw","pitch","roll"] else "thrust"
	request(command,{axis:throttle})


func _sum(axis: String) -> float:
	var value := 0.0
	for key in _held:
		if KEYS[key][2]==axis:
			value += _held[key]
	return value


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not reading or not event is InputEventKey or event.echo:
		return
	var key: Key = event.keycode
	if not event.pressed and _held.has(key):
		_axis(key,false,false)
		get_viewport().set_input_as_handled()
		return
	if not event.pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		if key==KEY_ESCAPE:
			focus.release_focus()
			get_viewport().set_input_as_handled()
		return
	if collars.visible:
		if key==KEY_ESCAPE:
			collars.hide()
			get_viewport().set_input_as_handled()
		return
	if key in KEYS:
		_axis(key,true,false)
	elif key==KEY_ESCAPE:
		leave()
	elif key==KEY_SPACE:
		play()
	elif key==KEY_C:
		cycle_camera()
	elif key==KEY_G and not reading.locked:
		issue("guide")
	elif key==KEY_B and not reading.locked:
		issue("brake")
	elif key==KEY_H and not reading.locked:
		issue("hold")
	else:
		return
	get_viewport().set_input_as_handled()
