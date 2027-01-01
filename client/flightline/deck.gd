extends Control
## Presentation controller for one range session. The simulation owns the
## epochs and events. Time spent drawing only affects how soon we show them.
const Caption = preload("res://client/controls/caption.gd")
const Workshop = preload("res://core/flightline/workshop.gd")
const Drive = preload("res://core/maneuvers/drive.gd")
const HomeBearing = preload("res://core/flightline/home_bearing.gd")
const UI = preload("res://client/program/palette.gd")
const Exterior = preload("res://client/sky/view.gd")
const Chart = preload("res://client/projection/chart.gd")
const Instruments = preload("res://client/flightline/instruments.gd")
const Airfield = preload("res://client/flightline/aircraft.gd")
const SteeringPage = preload("res://client/flightline/attitude.gd")
const Power = preload("res://client/flightline/power.gd")
const Transport = preload("res://client/flightline/time_strip.gd")
const Pages = preload("res://client/flightline/pages.gd")
const NavigationMap = preload("res://client/flightline/navigation_map.gd")
const Planner = preload("res://client/flightline/planner.gd")
const Report = preload("res://client/flightline/report.gd")
const Docking = preload("res://client/flightline/docking.gd")
const LoadPage = preload("res://client/flightline/loads.gd")
const Departure = preload("res://client/relaunch/departure.gd")
const Descent = preload("res://client/descent/desk.gd")
const AXES := {KEY_W: ["pitch", 1.0], KEY_S: ["pitch", -1.0], KEY_A: ["roll", -1.0],
	KEY_D: ["roll", 1.0], KEY_Q: ["yaw", -1.0], KEY_E: ["yaw", 1.0]}
const SHORTCUTS := {KEY_Z:"Full", KEY_X:"Cut", KEY_G:"Gear", KEY_B:"Brake",
	KEY_F:"Flap", KEY_P:"Chute", KEY_ENTER:"Stage"}
signal navigate(page: String)
signal message(text: String)
var survey_pilot := false
var ignition_hint := ""
var _oriel
var session: Workshop
var rate := 0.0
var sky := Exterior.new()
var chart := Chart.new()
var _gauges := Instruments.new()
var _power := Power.new()
var _transport := Transport.new()
var _report := Report.new()
var pages := Pages.new()
var _title: Label
var _clock: Label
var _phase: Label
var _goal := -1.0
var _held := {}
var _chunk := 0.125
var _last_event := -1
var _launch_help := false
var _pending_display := false
var _picture_due := 0
var _drawing := false
var _paired := false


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
	chart.system_requested.connect(_atlas)
	UI.panel(self, Rect2(14, 81, 1252, 42))
	_title = UI.text(self, Rect2(29, 86, 185, 32), "", 18)
	_phase = UI.text(self, Rect2(216, 86, 104, 32), "", 15, UI.SEA)
	_clock = UI.text(self, Rect2(322, 86, 140, 32), "", 15)
	UI.button(self, "Camera", Rect2(467, 86, 114, 32), "Chase", _camera, false, 14)
	UI.button(self, "Fit", Rect2(587, 86, 46, 32), "Fit", _frame, false, 14)
	UI.button(self, "Flights", Rect2(639, 86, 92, 32), "Flights", _open.bind("flights"), false, 14)
	$Flights.tooltip_text = "Switch flights, open docking or practice with two new vehicles."
	UI.button(self, "Measure", Rect2(737, 86, 85, 32), "Sensors", _open.bind("sensors"), false, 14)
	UI.button(self, "Map", Rect2(828, 86, 74, 32), "Map   M", _map, false, 14)
	UI.button(self, "Burns", Rect2(908, 86, 90, 32), "Burns   N", _plan, false, 14)
	UI.button(self, "Landing", Rect2(1004, 86, 108, 32), "Descent   L", _descent, false, 14)
	$Landing.tooltip_text = "Survey the ground track, inspect hull clearance and rehearse a landing."
	UI.button(self, "Workshop", Rect2(1118, 86, 136, 32), "Assembly bay", navigate.emit.bind("Workshop"), false, 14)
	_mount(_gauges, "Attitude", Rect2(14, 133, 237, 506))
	_mount(_power, "Power", Rect2(1029, 133, 237, 506))
	_mount(_transport, "Time", Rect2(14, 650, 1252, 136))
	_mount(_report, "Report", Rect2(0, 0, 1280, 800))
	_power.request.connect(command)
	_gauges.steering.connect(_steer)
	_power.guide.connect(_guide)
	_power.runway.connect(_aircraft)
	_power.departure.connect(_depart)
	_power.message.connect(_issue)
	if survey_pilot:
		_transport.offer_pilot(open_survey)
	_transport.message.connect(_issue)
	_transport.request.connect(_trim)
	_transport.set_speed.connect(set_speed)
	_transport.jump.connect(advance)
	_report.choose.connect(_choose)
	_report.analyze.connect(func(enabled): command("analysis", float(enabled)))
	_report.edit.connect(_duplicate)
	_report.retire.connect(_retire)
	_report.docking.connect(_dock)
	_report.structure.connect(func(id): pages.open(self, "LoadPaths", LoadPage).select_part(id))
	_report.visibility_changed.connect(_report_input)
	visibility_changed.connect(_visibility)


func _report_input() -> void:
	# A release in the report never reaches the view that got the press.
	if _report.visible:
		sky.cancel_drag()
		chart.cancel_drag()
	sky.set_process_input(not _report.visible)
	chart.set_process_input(not _report.visible)


func _visibility() -> void:
	if not is_visible_in_tree():
		pause()
		_report.hide()
		pages.put_away()
		if _oriel:
			_oriel.discard()


func present(workshop: Workshop) -> void:
	pause()
	pages.put_away()
	if session and session != workshop:
		# The controls survive a restore. A drag belongs to the old flight.
		_power.cancel_drag()
		_transport.cancel_drag()
	session = workshop
	_report.hide()
	_last_event = -1
	refresh()


func _issue(text: String) -> void:
	_launch_help = false
	if pages.current:
		pages.current.sync_flight(text)
	_transport.note(text, UI.SUN)
	message.emit(text)


func _open(tab: String) -> void:
	pause()
	refresh()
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
	else:
		_issue(line.reason)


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


func _atlas() -> void:
	pages.open(self, "Atlas", NavigationMap)


func open_survey() -> void:
	if survey_pilot:
		_oriel = pages.open(self, "Oriel", load("res://client/flightline/oriel/page.gd"))


func _steer() -> void:
	pages.open(self, "Pointing", SteeringPage)


func _aircraft() -> void:
	pages.open(self, "Aircraft", Airfield)


func _depart() -> void:
	pages.open(self, "Departure", Departure)


func _descent() -> void:
	pages.open(self, "Descent", Descent)


func _plan() -> void:
	open_planner()


func open_planner():
	if not session.line.burns():
		_issue("Select a primary vehicle under Flights to plan its burns.")
		return null
	return pages.open(self, "Planner", Planner)


func _dock(page: String) -> void:
	if page == "end" or page == "activate":
		if not session.line.berth(page):
			_issue(session.line.reason)
			return
		if page == "end":
			refresh()
			return
		page = "resume"
	pages.open(self, "Docking", Docking).open(page)


func _guide(target_m: float) -> void:
	if session.line.guide(target_m):
		set_speed(1.0)
	else:
		_issue(session.line.reason)


func command(key: String, value: float) -> bool:
	if not session.line.command(key, value):
		_issue(session.line.reason)
		return false
	refresh()
	return true


func _trim(axis: String, value: float) -> void:
	# A deliberate slider or Centre command takes over even when it
	# requests the very same value as a key that is still down.
	if command(axis, value):
		for code in _held.keys():
			if AXES[code][0] == axis:
				_held.erase(code)


func held_axes(workshop: Workshop) -> Array:
	if session != workshop or not is_visible_in_tree() or _report.visible:
		return []
	var ship = session.line.active()
	if not ship or session.line.control_owner() not in ["manual", "detached"]:
		return []
	var keys: Array = []
	if pages.current:
		if pages.current.has_method("steering_keys"):
			keys = pages.current.steering_keys(ship)
	else:
		for code in _held:
			if _held[code] == ship:
				keys.append(code)
	var axes := []
	for code in keys:
		var axis: String = AXES[code][0]
		if axis not in axes:
			axes.append(axis)
	return axes


func _before_picture() -> void:
	RenderingServer.frame_post_draw.connect(_after_picture.bind(Time.get_ticks_usec()), CONNECT_ONE_SHOT)


func _after_picture(start: int) -> void:
	_drawing = false
	var now := Time.get_ticks_usec()
	# Leave the solver as much time as the last frame needed to draw.
	# Short draws on a fast renderer still allow an image every frame.
	_picture_due = now + (now - start) if busy() else 0


func refresh(backlog := false) -> void:
	_pending_display = false
	if not session or not session.line.active():
		return
	if pages.current:
		pages.current.sync_flight()
		return
	var line := session.line
	var burns = line.burns()
	$Burns.disabled = burns == null
	$Burns.tooltip_text = "Plan and rehearse a burn or transfer" if burns else "Select a primary vehicle under Flights"
	var armed: bool = burns != null and burns.active()
	$Burns.text = "Armed   N" if armed else "Burns   N"
	UI.paint($Burns, UI.SUN if armed else Color("194842"), UI.DARK if armed else UI.SEA)
	var craft = line.active()
	var s: Dictionary = craft.state
	_title.text = "%02d   /   %s" % [line.current().id, Caption.single_line(s.name)]
	if line.focus:
		_title.text += " · %d" % line.focus
	_title.tooltip_text = _title.text
	var log: Array = line.current().events
	var returned := Report.supported_return(s, log, line.focus)
	_phase.text = Report.phase(s, returned).to_upper()
	_clock.text = "T+ " + UI.clock(s.elapsed_s)
	$Camera.text = chart.camera_name() if chart.visible else sky.camera_name()
	$Flights.text = "Flights  %d" % line.flights.size()
	if _paired != (line.berthing() != null):
		_paired = not _paired
		UI.paint($Flights, Color("194842") if _paired else UI.EDGE, UI.SEA if _paired else UI.TEXT)
	if chart.visible:
		chart.present(craft, line.pieces(), HomeBearing.read(line).launch)
	elif not backlog or Time.get_ticks_usec() >= _picture_due:
		sky.present(craft, line.pieces(), line.current())
		if backlog and not _drawing and DisplayServer.get_name() != "headless":
			_drawing = true
			RenderingServer.frame_pre_draw.connect(_before_picture, CONNECT_ONE_SHOT)
	_gauges.present(craft, returned)
	_power.present(line)
	_transport.present(craft, rate, _goal, line.clock_s)
	if survey_pilot:
		var hint := _ignition_hint(line, craft)
		if _oriel or hint != ignition_hint:
			var watch: String = _oriel.callout(line) if _oriel else ""
			_transport.survey(hint if watch.is_empty() else watch)
		ignition_hint = hint
	if _last_event != log.size():
		_last_event = log.size()
		_launch_help = log.size() == 1 and s.tick == 0 and not s.partial_tick
		if not _launch_help:
			var latest: Dictionary = log.back()
			var source := "Stage %d" % latest.body if latest.body else "Primary"
			_transport.note("%s    /    T+ %.2f s    /    %s" % [source, latest.time, latest.kind])
	if _launch_help:
		# The clock can start and stop before its first tick. Once it moves,
		# leave the flight instructions in place until an event or error.
		_launch_help = s.tick == 0 and not s.partial_tick
		var waiting := _launch_help and not rate and not busy()
		if s.bay == "vertical":
			var clock := " Select 1× to start the clock." if waiting else ""
			_transport.note("Choose Guide to orbit or set throttle and stage." + clock)
		else:
			var power := "Stage, apply power and select 1×." if waiting else "Stage and apply power."
			_transport.note(power + " Pull up with W once the wings have lift.")


# Staging can light a motor without advancing the flight clock. Keep the
# event strip free for Stage and command errors while the pilot is paused.
func _ignition_hint(line, craft) -> String:
	var s: Dictionary = craft.state
	if rate or busy() or s.tick or s.partial_tick or s.phase != "pad" or s.bay != "vertical" \
			or s.secured or s.controls.throttle <= 0.0 or line.pieces().size() != 1 \
			or line.control_owner() != "manual" or _power._flight.text != "Manual":
		return ""
	# The first group may light several engines and need not be numbered 0.
	var group := -1
	for part in s.parts:
		if part.enabled and part.lit:
			if group != -1 and group != part.stage:
				return ""
			group = part.stage
	if group == -1 or Drive.read(craft).usable_kg <= 0.0:
		return ""
	return "Engine lit. Select 1× beside Pause to start the clock."


func busy() -> bool:
	return _goal >= 0.0


func set_speed(multiplier: float) -> void:
	_goal = -1.0
	rate = multiplier
	refresh()


func pause() -> void:
	_pending_display = false
	_goal = -1.0
	rate = 0.0
	_release_keys()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _held:
		# The other window can receive key-up. Keep the chosen rate
		# and any pending advance while releasing only our sticks.
		_release_keys()
		refresh()


func _release_keys() -> void:
	if _held and session and session.line.active() and session.line.control_owner() in ["manual", "detached"]:
		for code in _held:
			if _held[code] == session.line.active():
				session.line.command(AXES[code][0], 0.0)
	_held.clear()


func advance(seconds: float) -> void:
	var finish := session.line.clock_s + seconds
	if not is_finite(finish) or seconds < 0:
		_issue("Enter a finite forward interval.")
		return
	rate = 0.0
	_goal = finish
	_picture_due = 0
	_chunk = 0.125
	refresh()


func _physics_process(delta: float) -> void:
	if not is_visible_in_tree() or not session or not session.line.active():
		return
	var line := session.line
	if busy():
		# Wall time sizes intermediate batches only. Always give the range
		# an absolute epoch so every craft lands on the requested solver tick.
		var until := Time.get_ticks_usec() + int(delta * 500000)
		while _goal > line.clock_s:
			var start := Time.get_ticks_usec()
			var before := line.clock_s
			var finish := minf(_goal, before + _chunk)
			if not line.advance_to(finish) or before == line.clock_s:
				pause()
				_issue(line.reason if line.reason else "The selected interval is below clock precision.")
				break
			var cost := maxi(1, Time.get_ticks_usec() - start)
			# Spend about half a display tick before returning to input and
			# drawing. This adapts the batch size, never the solver's tick.
			_chunk = maxf(delta, (finish - before) * clampf(delta * 500000.0 / cost, 0.25, 2.0))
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
	if busy():
		# One instrument update per displayed frame, even when Godot runs
		# several physics callbacks after a slow draw. Commands and the
		# final epoch always produce a complete immediate refresh.
		_pending_display = true
	else:
		refresh()


func _process(_delta: float) -> void:
	if _pending_display and is_visible_in_tree():
		refresh(true)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not session or not session.line.active() or not event is InputEventKey or event.echo:
		return
	if pages.current:
		pages.current.keyboard(event)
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
	# Let Godot activate the keyboard-focused cockpit button. A pointer click
	# leaves hidden focus, so Enter and Space still control staging and time.
	if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and focus is BaseButton \
			and is_ancestor_of(focus) and focus.has_focus(true):
		return
	if AXES.has(key):
		var ship = session.line.active()
		if event.pressed:
			_held[key] = ship
		elif _held.get(key) == ship:
			_held.erase(key)
		else:
			return
		var axis: String = AXES[key][0]
		var value := 0.0
		for code in _held:
			if _held[code] == ship and AXES[code][0] == axis:
				value += AXES[code][1]
		if not command(axis, value):
			_held.erase(key)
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
	elif key == KEY_N:
		_plan()
	elif key == KEY_L:
		_descent()
	elif key == KEY_R:
		_aircraft()
	elif key == KEY_H:
		_depart()
	elif key == KEY_T:
		_steer()
	elif key == KEY_I and survey_pilot and not event.is_command_or_control_pressed() and not event.alt_pressed:
		open_survey()
	else:
		return
	get_viewport().set_input_as_handled()
