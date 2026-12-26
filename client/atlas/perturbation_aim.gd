extends "res://client/atlas/perturbation_aim_readings.gd"
## Search a single velocity component without changing even the
## underlying gravity comparison until the pilot requests a preview.
const Job = preload("res://client/atlas/perturbation_aim_job.gd")
const Frames = Job.Frames
const Forecast = Job.Forecast
const SUGGESTED := {"Low": -14.0, "High": 0.0, "Intervals": 2, "Altitude": 120.0,
	"Tolerance": 0.1, "Resolution": 1e-6}
signal closed
signal preview(axis_id: String, value: float)
var _frames: Frames.Context
var _path: Forecast
var _primary := {}
var _target := {}
var _study := {}
var _request := {}
var _submitted := {}
var _active: Job
var _jobs: Array[Job] = []


func _ready() -> void:
	super._ready()
	action.connect(_act)
	edited.connect(_edited)
	chart.picked.connect(_inspect.bind(true))
	visibility_changed.connect(_visibility)
	set_process(false)


func present(frames: Frames.Context, frozen: Forecast, primary: Dictionary, target: Dictionary,
		settings: Dictionary, vessel: String) -> void:
	dismiss()
	_frames = frames
	_path = frozen
	_primary = primary.duplicate()
	_target = target.duplicate()
	_study = settings.duplicate(true)
	var menu := Settings.Destinations.new(frames, primary)
	_target_name = menu.label(target.body_id)
	var active := menu.label(frozen.at(settings.start_s).get("primary", ""))
	var sources := [active]
	for key in _study.perturber_keys:
		sources.append(menu.label(key.body_id))
	_show("Route", vessel + "    /    " + active + "   →   " + _target_name, UI.SEA,
		"Gravity and surfaces from " + ", ".join(sources) + ".")
	_show("Interval", "Start +" + Units.seconds(_study.start_s) + "   ·   Coast " + Units.seconds(_study.duration_s))
	for id in FIELDS:
		get_node(id).text = str(SUGGESTED[id]) if id == "Intervals" else Settings.number(SUGGESTED[id])
	_choose("Forward")
	show()
	$Altitude.grab_focus()


func dismiss() -> void:
	_stop()
	hide()
	result = {}
	chart.clear()
	_frames = null
	_path = null
	_primary = {}
	_target = {}
	_study = {}
	_request = {}
	_submitted = {}


func _visibility() -> void:
	if not is_visible_in_tree() and working():
		_edited()


func _choose(id: String) -> void:
	axis = id
	var held := []
	for component in AXES:
		UI.paint(get_node(component), UI.SEA if axis == component else UI.EDGE, UI.DARK if axis == component else UI.TEXT)
		if component != axis:
			held.append(component + " at " + Chart.component(_study[component.to_lower()+"_mps"]) + " m/s")
	var value := Chart.component(_study[axis.to_lower()+"_mps"])
	_show("Basis", "Replace %s (currently %s m/s). Hold %s. Seek the first interior minimum." % [
		axis, value, " and ".join(held)])
	_edited()


func _edited() -> void:
	_stop()
	_submitted = {}
	_request = {}
	_reset_readings()


func _entries() -> Dictionary:
	var entries := {"axis": axis}
	for id in FIELDS:
		entries[id] = get_node(id).text.strip_edges()
	return entries


func _read() -> Dictionary:
	var request := {"axis": axis.to_lower()}
	for id in FIELDS:
		var text: String = _submitted[id]
		var value
		if id == "Intervals":
			value = Settings.Decimal.nonnegative_integer(text)
		else:
			value = Settings.read_number(text, SUGGESTED[id])
		if id == "Altitude":
			value *= 1000.0
		if not is_finite(value) or (id == "Intervals" and value <= 0):
			var issue: String = "Use a positive whole number of intervals." if id == "Intervals" else "Enter a finite number in " + get_node(id+"Label").text + "."
			_show("Outcome", "CHECK THE INPUTS", UI.SUN)
			_show("Reason", issue)
			get_node(id).grab_focus()
			return {}
		request[FIELDS[id]] = value
	return request


func working() -> bool:
	return _active != null


func _search() -> void:
	_edited()
	_submitted = _entries()
	_request = _read()
	if not _request:
		return
	var job := Job.new()
	if not job.start(_frames, _path, _primary, _target, _study, _request):
		_show("Outcome", "SEARCH UNAVAILABLE", UI.SUN)
		_show("Reason", "The background worker was unavailable. Select Search to try again.")
		return
	_jobs.append(job)
	_active = job
	chart.clear(_request)
	_running(true)
	_show("Outcome", "SEARCH IN PROGRESS", UI.SEA)
	_show("Reason", "Inspect a trial as the scan proceeds. Cancel keeps completed trials for inspection.")
	_show("Notice", "A contact ends its trial. Endpoint readings alone cannot establish a first pass.")
	set_process(true)


func _stop() -> void:
	if _active:
		_active.cancel()
		_active = null
		_running(false)


func cancel() -> void:
	if not _active:
		return
	var job := _active
	_stop()
	_append(job.drain())
	result = {"ok": false, "status": "cancelled", "cancelled": true, "trials": chart.records}
	_show("Outcome", "SEARCH CANCELLED", UI.SUN)
	_show("Reason", "Only completed trials remain. No proposal was generated.")
	_show("Notice", "Select Search to run a fresh scan. The original comparison remains unchanged.")


func _process(_delta: float) -> void:
	if _active:
		if _submitted != _entries():
			_edited()
		else:
			_append(_active.drain())
	for i in range(_jobs.size()-1, -1, -1):
		var job := _jobs[i]
		if job.thread.is_alive():
			continue
		var data = job.thread.wait_to_finish()
		_jobs.remove_at(i)
		if job != _active:
			continue
		_active = null
		if job.cancelled() or not is_visible_in_tree():
			continue
		if data is Dictionary:
			_publish(data, _request)
		else:
			_running(false)
			_show("Outcome", "SEARCH INTERRUPTED", UI.SUN)
			_show("Reason", "The worker stopped before publishing a result.")
	if not _jobs:
		set_process(false)


func _exit_tree() -> void:
	_stop()
	for job in _jobs:
		job.thread.wait_to_finish()
	_jobs.clear()


func _act(id: String) -> void:
	if not is_visible_in_tree():
		return
	match id:
		"Back": closed.emit()
		"Forward", "Outward", "Normal":
			if id != axis:
				_choose(id)
		"Run":
			if working():
				cancel()
			else:
				_search()
		"Submit":
			if not working():
				_search()
		"Previous": _inspect(chart.current-1, true)
		"Next": _inspect(chart.current+1, true)
		"Best": _inspect(_match, true)
		"Preview":
			if _submitted != _entries():
				_edited()
			elif result.get("ok", false) and result.get("selected"):
				preview.emit(axis, result.selected.offset_mps)
