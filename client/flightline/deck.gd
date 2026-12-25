extends Control
## Presentation controller for one range session. The simulation owns the
## epochs and events. Time spent drawing only affects how soon we show them.
const Workshop = preload("res://core/flightline/workshop.gd")
const UI = preload("res://client/program/palette.gd")
const Exterior = preload("res://client/sky/view.gd")
const Chart = preload("res://client/projection/chart.gd")
const Instruments = preload("res://client/flightline/instruments.gd")
const Power = preload("res://client/flightline/power.gd")
const Transport = preload("res://client/flightline/time_strip.gd")
const Report = preload("res://client/flightline/report.gd")
const AXES := {KEY_W: ["pitch", 1.0], KEY_S: ["pitch", -1.0], KEY_A: ["roll", -1.0],
	KEY_D: ["roll", 1.0], KEY_Q: ["yaw", -1.0], KEY_E: ["yaw", 1.0]}
const SHORTCUTS := {KEY_Z:"Full", KEY_X:"Cut", KEY_G:"Gear", KEY_B:"Brake",
	KEY_F:"Flap", KEY_P:"Chute", KEY_ENTER:"Stage"}
signal navigate(page: String)
signal message(text: String)
var session: Workshop
var rate := 0.0
var sky := Exterior.new()
var chart := Chart.new()
var _gauges := Instruments.new()
var _power := Power.new()
var _transport := Transport.new()
var _report := Report.new()
var _title: Label
var _clock: Label
var _phase: Label
var _goal := -1.0
var _held := {}
var _chunk := 0.125
var _last_event := -1


func _mount(node: Control, id: String, rect: Rect2) -> void:
	node.name = id
	node.position = rect.position
	node.size = rect.size
	add_child(node)


func _ready() -> void:
	size = Vector2(1280, 800)
	_mount(sky, "Sky", Rect2(0, 76, 1280, 724))
	_mount(chart, "Chart", Rect2(0, 76, 1280, 724))
	chart.hide()
	UI.panel(self, Rect2(14, 81, 1252, 42))
	_title = UI.text(self, Rect2(29, 86, 224, 32), "", 18)
	_phase = UI.text(self, Rect2(266, 86, 125, 32), "", 15, UI.SEA)
	_clock = UI.text(self, Rect2(396, 86, 175, 32), "", 15)
	UI.button(self, "Camera", Rect2(569, 86, 127, 32), "Chase", _camera, false, 14)
	UI.button(self, "Fit", Rect2(702, 86, 54, 32), "Fit", _frame, false, 14)
	UI.button(self, "Flights", Rect2(763, 86, 104, 32), "Flights", _open.bind("flights"), false, 14)
	UI.button(self, "Measure", Rect2(874, 86, 117, 32), "Sensors", _open.bind("sensors"), false, 14)
	UI.button(self, "Map", Rect2(998, 86, 91, 32), "Map   M", _map, false, 14)
	UI.button(self, "Workshop", Rect2(1096, 86, 158, 32), "Assembly bay", navigate.emit.bind("Workshop"), false, 14)
	_mount(_gauges, "Attitude", Rect2(14, 133, 237, 506))
	_mount(_power, "Power", Rect2(1029, 133, 237, 506))
	_mount(_transport, "Time", Rect2(14, 650, 1252, 136))
	_mount(_report, "Report", Rect2(0, 0, 1280, 800))
	_power.request.connect(command)
	_power.guide.connect(_guide)
	_power.message.connect(_issue)
	_transport.message.connect(_issue)
	_transport.request.connect(command)
	_transport.set_speed.connect(set_speed)
	_transport.jump.connect(advance)
	_report.choose.connect(_choose)
	_report.analyze.connect(func(enabled): command("analysis", float(enabled)))
	_report.edit.connect(_duplicate)
	_report.retire.connect(_retire)
	_report.visibility_changed.connect(_report_input)
	visibility_changed.connect(_visibility)


func _report_input() -> void:
	# Both views process orbit and picking gestures before the GUI. A modal
	# must own those clicks even over the middle of the scene.
	sky.set_process_input(not _report.visible)
	chart.set_process_input(not _report.visible)


func _visibility() -> void:
	if not is_visible_in_tree():
		pause()
		_report.hide()


func present(workshop: Workshop) -> void:
	pause()
	session = workshop
	_report.hide()
	_last_event = -1
	refresh()


func _issue(text: String) -> void:
	_transport.note(text, UI.SUN)
	message.emit(text)


func _open(tab: String) -> void:
	pause()
	_report.present(session.line, tab)


func _duplicate() -> void:
	if session.edit_current():
		_report.hide()
		navigate.emit("Workshop")
	else:
		_issue(session.reason)


func _retire() -> void:
	var line := session.line
	if line.retire(line.selected):
		if not line.active():
			navigate.emit("Workshop")
		else:
			present(session)


func _choose(index: int, piece: int) -> void:
	if session.line.select(index, piece):
		present(session)
	else:
		_issue(session.line.reason)


func _camera() -> void:
	$Camera.text = chart.cycle_camera() if chart.visible else sky.cycle_camera()


func _frame() -> void:
	if chart.visible:
		chart.frame_all()
	else:
		sky.frame_all()


func _map() -> void:
	chart.visible = not chart.visible
	sky.visible = not chart.visible
	$Map.text = "View   M" if chart.visible else "Map   M"
	refresh()


func _guide(target_m: float) -> void:
	if session.line.guide(target_m):
		set_speed(1.0)
	else:
		_issue(session.line.reason)


func command(key: String, value: float) -> void:
	if not session.line.command(key, value):
		_issue(session.line.reason)
		return
	refresh()


func refresh() -> void:
	if not session or not session.line.active():
		return
	var line := session.line
	var craft = line.active()
	var s: Dictionary = craft.state
	_title.text = "%02d   /   %s" % [line.selected + 1, s.name]
	if line.focus:
		_title.text += " · %d" % line.focus
	_title.tooltip_text = _title.text
	_phase.text = s.phase.to_upper()
	_clock.text = "T+ " + UI.clock(s.elapsed_s)
	$Camera.text = chart.camera_name() if chart.visible else sky.camera_name()
	$Flights.text = "Flights  %d" % line.flights.size()
	if chart.visible:
		chart.present(craft, line.pieces())
	else:
		sky.present(craft, line.pieces())
	_gauges.present(craft)
	_power.present(line)
	_transport.present(craft, rate, _goal, line.clock_s)
	var log: Array = line.current().events
	if _last_event != log.size():
		_last_event = log.size()
		var latest: Dictionary = log.back()
		var source := "Stage %d" % latest.body if latest.body else "Primary"
		_transport.note("%s    /    T+ %.2f s    /    %s" % [source, latest.time, latest.kind])
		if log.size() == 1 and s.tick == 0:
			_transport.note("Choose Guide to orbit or set throttle and stage. Select 1× to start the clock." if s.bay == "vertical"
				else "Stage, apply power and select 1×. Pull up with W once the wings have lift.")


func busy() -> bool:
	return _goal >= 0.0


func set_speed(multiplier: float) -> void:
	_goal = -1.0
	rate = multiplier
	refresh()


func pause() -> void:
	_goal = -1.0
	rate = 0.0
	if _held and session and session.line.active():
		for code in _held:
			session.line.command(AXES[code][0], 0.0)
	_held.clear()


func advance(seconds: float) -> void:
	var finish := session.line.clock_s + seconds
	if not is_finite(finish) or seconds < 0:
		_issue("Enter a finite forward interval.")
		return
	rate = 0.0
	_goal = finish
	_chunk = 0.125
	refresh()


func _physics_process(delta: float) -> void:
	if not is_visible_in_tree() or not session or not session.line.active():
		return
	var line := session.line
	if busy():
		var until := Time.get_ticks_usec() + int(delta * 500000)
		while _goal > line.clock_s:
			var start := Time.get_ticks_usec()
			var step := minf(_goal - line.clock_s, _chunk)
			var before := line.clock_s
			if not line.advance(step) or before == line.clock_s:
				pause()
				_issue(line.reason if line.reason else "The selected interval is below clock precision.")
				break
			var cost := maxi(1, Time.get_ticks_usec() - start)
			# Spend about half a display tick before returning to input and
			# drawing. This adapts the batch size, never the solver's tick.
			_chunk = maxf(delta, step * clampf(delta * 500000.0 / cost, 0.25, 2.0))
			if Time.get_ticks_usec() >= until:
				break
		if _goal <= line.clock_s:
			_goal = -1.0
	elif rate > 0.0:
		if not line.advance(rate * delta):
			pause()
			_issue(line.reason)
	else:
		return
	refresh()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not session or not session.line.active() or not event is InputEventKey or event.echo:
		return
	var key: int = event.keycode
	if _report.visible:
		if key == KEY_ESCAPE and event.pressed:
			_report.hide()
			get_viewport().set_input_as_handled()
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit and not _held.has(key):
		if key in [KEY_ENTER, KEY_ESCAPE] and event.pressed:
			focus.release_focus()
			get_viewport().set_input_as_handled()
		return
	if AXES.has(key):
		if event.pressed:
			_held[key] = true
		elif _held.has(key):
			_held.erase(key)
		else:
			return
		var axis: String = AXES[key][0]
		var value := 0.0
		for code in _held:
			if AXES[code][0] == axis:
				value += AXES[code][1]
		command(axis, value)
	elif not event.pressed:
		return
	elif SHORTCUTS.has(key):
		_power.activate(SHORTCUTS[key])
	elif key == KEY_SPACE:
		set_speed(0.0 if busy() or rate > 0 else 1.0)
	elif key == KEY_C:
		_camera()
	elif key == KEY_M:
		_map()
	else:
		return
	get_viewport().set_input_as_handled()
