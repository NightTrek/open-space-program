extends "res://client/atlas/perturbation_readings.gd"
## Rehearse a coast on a private forecast. This control only reports
## observations. It has no interface for submitting commands to a ship.
const Job = preload("res://client/atlas/perturbation_job.gd")
const Aiming = preload("res://client/atlas/perturbation_aim.gd")
const Comparison = Job.Comparison
const Frames = Comparison.Frames
const Forecast = Comparison.Forecast
const Destinations = Settings.Destinations
signal closed
var aiming := Aiming.new()
var _aim_basis := {}
var _proposed := {}
var _frames: Frames.Context
var _menu: Destinations
var _path: Forecast
var _primary := {}
var _target := {}
var _defaults := {}
var _precision := {}
var _extras := []
var _jobs: Array[Job] = []
var _active: Job
var _submitted := {}
var _vessel := ""


func _ready() -> void:
	super._ready()
	aiming.name = "Aiming"
	aiming.closed.connect(_close_aim)
	aiming.preview.connect(_preview)
	add_child(aiming)
	action.connect(_act)
	inputs_changed.connect(_edited)
	settings.confirmed.connect(_apply)
	settings.cancelled.connect(_close_settings)
	graph.picked.connect(_inspect)
	cursor.value_changed.connect(func(value): _inspect(int(value)))
	visibility_changed.connect(_visibility)


func present(frames: Frames.Context, path: Forecast, primary_key: Dictionary, target_key: Dictionary,
		vessel: String) -> void:
	dismiss()
	_menu = Destinations.new(frames, primary_key)
	_path = Comparison.snapshot(path, primary_key)
	_primary = primary_key.duplicate()
	_target = target_key.duplicate()
	_frames = frames
	_vessel = vessel
	_target_name = _menu.label(_menu.id(target_key))
	var problem := ""
	if not _menu.ok:
		problem = _menu.reason
	elif _target_name.is_empty():
		problem = "Choose a body in the same system edition as the flight."
	elif not _path or _path.primary != _primary.body_id:
		problem = "Choose an airborne flight with a solved forecast in the starting frame."
	for id in ["Run", "Bodies", "Accuracy", "Reset", "Aim"]:
		get_node(id).disabled = not problem.is_empty()
	for id in INPUTS:
		var field: LineEdit = get_node(id)
		field.editable = problem.is_empty()
		field.text = ""
	_forecast_reference = false
	_switch_mode("Encounter")
	show()
	$Back.grab_focus()
	if problem:
		_label_value("Route", vessel, UI.SEA)
		_label_value("Epoch", "")
		_caption("Bodies", "Bodies", "No bodies selected.")
		_empty("No comparison available", problem)
		return
	_label_value("Epoch", "Forecast epoch   " + Units.seconds(_path.world_s))
	_defaults = Comparison.defaults(_path)
	_reset()


func dismiss() -> void:
	_stop()
	aiming.dismiss()
	_aim_basis = {}
	_proposed = {}
	hide()
	settings.hide()
	graph.clear("")
	result = {}
	_menu = null
	_path = null
	_frames = null
	_defaults = {}
	_precision = {}
	_extras = []


func _visibility() -> void:
	if not is_visible_in_tree() and aiming.visible:
		aiming.dismiss()
	if not is_visible_in_tree() and _active:
		_stop()
		_empty("Comparison cancelled", "Select Compare to run again.")


func working() -> bool:
	return _active != null or aiming.working()


func _stop() -> void:
	if _active:
		_active.cancel()
		_active = null
		$Aim.disabled = false
	_submitted = {}


func _reset() -> void:
	_proposed = {}
	_precision = {}
	for key in Settings.KEYS.values():
		_precision[key] = _defaults[key]
	_extras = []
	for id in INPUTS:
		var value: float = _defaults[INPUTS[id]]
		get_node(id).text = "" if value == 0 and INPUTS[id].ends_with("_mps") else Settings.number(value)
	_compare()


func _entries() -> Dictionary:
	var entries := {}
	for id in INPUTS:
		entries[id] = get_node(id).text.strip_edges()
	return entries


func _read(id: String, text: String) -> float:
	var original: float = _proposed.get(id, _defaults[INPUTS[id]])
	# Keep the solved timestamp. Rounding down by one bit at an impulse
	# could select the incoming coast instead of the planned trajectory.
	if text.is_empty() and INPUTS[id].ends_with("_mps"):
		return 0.0
	return Settings.read_number(text, original)


func _active_id() -> String:
	var start := _read("Start", $Start.text.strip_edges())
	if not is_finite(start) or start < 0 or start > _path.end_s:
		return ""
	return _path.at(start).get("primary", "")


func _sources() -> Array:
	var id := _active_id()
	var keys := []
	var names := []
	if id:
		names.append(_menu.label(id))
		for other in _menu.ids():
			if other != id and (other == _target.body_id or other in _extras):
				keys.append(_menu.key(other))
				names.append(_menu.label(other))
		_caption("Bodies", "Bodies   %d" % names.size(), "Gravity and surfaces from " + ", ".join(names) + ".")
	else:
		_caption("Bodies", "Bodies", "Choose a starting instant within the forecast.")
	$Bodies.disabled = not id
	var label := _menu.label(id) if id else "Choose start"
	_label_value("Route", _vessel + "    /    " + label + "   →   " + _target_name, UI.SEA)
	return keys


func _edited() -> void:
	if not _defaults:
		return
	_stop()
	if aiming.visible:
		_close_aim()
	_sources()
	_empty("Compare to update the tracks", "Settings changed. The previous observations have been cleared.")


func _request(entries: Dictionary) -> Dictionary:
	var request := _precision.duplicate()
	request.perturber_keys = _sources()
	for id in INPUTS:
		var value := _read(id, entries[id])
		if not is_finite(value):
			_empty("Check the entered values", "Enter a finite number in " + id + ".")
			get_node(id).grab_focus()
			return {}
		request[INPUTS[id]] = value
	return request


func _open_aim() -> void:
	if working() or not _defaults:
		return
	_aim_basis = _entries()
	var request := _request(_aim_basis)
	if not request:
		return
	if not _active_id():
		_empty("Check the starting instant", "Choose a start within the solved forecast.")
		$Start.grab_focus()
		return
	aiming.present(_frames, _path, _primary, _target, request, _vessel)


func _close_aim() -> void:
	aiming.dismiss()
	$Aim.grab_focus()


func _preview(id: String, value: float) -> void:
	if not aiming.visible or not is_visible_in_tree():
		return
	_close_aim()
	if _aim_basis != _entries():
		_edited()
		return
	# Keep the solved value behind the rounded component entry, just
	# as we retain an exact start when displaying an impulse time.
	_proposed[id] = value
	get_node(id).text = Settings.number(value)
	_compare()


func _compare() -> void:
	_stop()
	if not _defaults or not is_visible_in_tree():
		return
	_submitted = _entries()
	var request := _request(_submitted)
	if not request:
		return
	var job := Job.new()
	if not job.start(_frames, _path, _primary, _target, request):
		_empty("Comparison could not start", "The background worker was unavailable. Select Compare to retry.")
		return
	_jobs.append(job)
	_active = job
	$Aim.disabled = true
	_empty("Computing a detached coast…", "Select Cancel or edit a field to stop this calculation.", true)


func _process(_delta: float) -> void:
	# A fresh object identifies each request. Cancelled workers remain
	# owned until joined, even across a rapid dismiss and reopen.
	for i in range(_jobs.size()-1, -1, -1):
		var job := _jobs[i]
		if job.thread.is_alive():
			continue
		var data = job.thread.wait_to_finish()
		_jobs.remove_at(i)
		if job != _active or job.cancelled() or not is_visible_in_tree():
			continue
		_active = null
		$Aim.disabled = false
		if _submitted != _entries():
			_edited()
		elif not data is Dictionary:
			_empty("No solver output", "The worker stopped before publishing a result.")
		else:
			_report(data, _menu)


func _exit_tree() -> void:
	_stop()
	for job in _jobs:
		job.thread.wait_to_finish()
	_jobs.clear()


func _close_settings() -> void:
	settings.hide()
	get_node(settings.page).grab_focus()


func _apply(page: String, values: Dictionary) -> void:
	if page == "Bodies":
		_extras = values.extras
	else:
		_precision = values
	_close_settings()
	_compare()


func _act(id: String) -> void:
	if settings.visible or aiming.visible or not is_visible_in_tree():
		return
	match id:
		"Back": closed.emit()
		"Submit":
			if not working():
				_compare()
		"Run":
			if working():
				_stop()
				_empty("Comparison cancelled", "Select Compare to run again.")
			else:
				_compare()
		"Reset": _reset()
		"Aim": _open_aim()
		"Accuracy": settings.accuracy(_precision)
		"Bodies": settings.bodies(_menu, _active_id(), _target.body_id, _extras)
		"Encounter", "Path", "Height": _switch_mode(id)
		"Previous": _inspect(graph.current-1)
		"Next": _inspect(graph.current+1)
		"Event": _inspect(graph.event_index)
		"Reference":
			_forecast_reference = not _forecast_reference
			_inspect(graph.current)
		"PreviousNote": _move_note(-1)
		"NextNote": _move_note(1)


func _focus_step(delta: int) -> void:
	var order: Array = settings.focus_order if settings.visible else focus_order
	if aiming.visible:
		order = aiming.focus_order
	var current := order.find(get_viewport().gui_get_focus_owner())
	for i in range(1, order.size()+1):
		var item: Control = order[wrapi(current+i*delta, 0, order.size())]
		if (item is BaseButton and item.disabled) or (item is LineEdit and not item.editable):
			continue
		if item == aiming.chart and not aiming.chart.records:
			continue
		if (item == cursor and not cursor.editable) or (item == graph and not graph.plane):
			continue
		item.grab_focus()
		break


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or not is_visible_in_tree():
		return
	var owner := get_viewport().gui_get_focus_owner()
	if event.keycode in [KEY_ESCAPE, KEY_TAB] or (owner is Button and
			event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]):
		keyboard(event)


func keyboard(event: InputEventKey) -> void:
	if not is_visible_in_tree() or not event.pressed:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if event.keycode == KEY_ESCAPE:
		if aiming.visible:
			if aiming.working():
				aiming.cancel()
			else:
				_close_aim()
		elif settings.visible:
			_close_settings()
		elif focused is LineEdit and is_ancestor_of(focused):
			focused.release_focus()
		else:
			closed.emit()
	elif event.keycode == KEY_TAB:
		_focus_step(-1 if event.shift_pressed else 1)
	elif focused is Button and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		_focus_step(-1 if event.keycode in [KEY_LEFT, KEY_UP] else 1)
	elif not settings.visible and event.keycode == KEY_M and not focused is LineEdit:
		if aiming.visible:
			_close_aim()
		else:
			closed.emit()
	else:
		return
	get_viewport().set_input_as_handled()
