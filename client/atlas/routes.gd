extends "res://client/atlas/route_layout.gd"
## Worker results belong to a single spacecraft snapshot. Editing the
## timing grid withdraws the selection before another job can finish.
const Job = preload("res://client/atlas/route_job.gd")
const Survey = Job.Survey
const Search = Survey.Search
signal closed
signal preview(offer: Dictionary)
var result: Search.Result
var selection: Search.Candidate
var _model: Survey
var _earliest := 0.0
var _jobs: Array[Job] = []
var _active: Job


func _ready() -> void:
	super._ready()
	action.connect(_act)
	inputs_changed.connect(_edit)
	grid.chose.connect(_choose)


func present(model: Survey, earliest_s: float, vessel: String) -> void:
	_model = model
	_earliest = earliest_s
	var q := model.request
	var title := "%s  →  %s" % [q.frame.capitalize(), q.target.bounds.destination.capitalize()]
	$Route.text = title + "    /    " + vessel
	$Profile.text = "%.2f km capture    ·    %.1f m/s available" % [
		(q.periapsis_m - q.target.radius_m) * 0.001, model.available_mps]
	show()
	_suggest()


func working() -> bool:
	return _active != null


func dismiss() -> void:
	_cancel()
	_model = null
	hide()


func _exit_tree() -> void:
	_cancel()
	for job in _jobs:
		job.thread.wait_to_finish()
	_jobs.clear()


func _cancel() -> void:
	if _active:
		_active.cancel()
		_active = null
	$Search.text = "Search grid"
	result = null
	selection = null
	grid.clear()
	for id in ["Preview", "Cheapest", "Soonest", "Alternate", "Zoom"]:
		get_node(id).disabled = true
	for id in ["Cost", "Balance", "Departure", "Entry", "Capture", "InitialBurn", "LastBurn", "Periapsis", "Direction"]:
		get_node(id).text = "—"
	$Counts.text = ""
	$Alternate.text = "Other path"


func _edit() -> void:
	_cancel()
	_notice("Grid edited. Search to compare the new timings.")


func _suggest() -> void:
	var settings := _model.suggest(_earliest, Grid.COLUMNS, Grid.ROWS)
	if not settings:
		_edit()
		_notice("Enter a nonnegative earliest departure on the atlas.", UI.SUN)
		return
	_set_values(settings)
	_search()


func _zoom() -> void:
	var dx := _read_field("Step") * 0.5
	var dy := _read_field("Stride") * 0.5
	# Preserve the atlas minimum unless the pilot explicitly entered
	# an earlier first column. Move by whole steps to retain this cell.
	var earliest := minf(_earliest, _read_field("First"))
	var leading := floorf(maxf(0.0, selection.departure_s - earliest) / dx)
	var x := minf(leading, floorf(Grid.COLUMNS * 0.5))
	var y := minf(ceilf(selection.duration_s / dy) - 1.0, floorf(Grid.ROWS * 0.5))
	_set_values({"wait_s": maxf(earliest, selection.departure_s - x * dx), "step_s": dx,
		"duration_s": selection.duration_s - y * dy, "stride_s": dy})
	_search()


func _search() -> void:
	_cancel()
	var waits := Survey.axis(_read_field("First"), _read_field("Step"), Grid.COLUMNS)
	var spans := Survey.axis(_read_field("Duration"), _read_field("Stride"), Grid.ROWS)
	if waits.is_empty() or spans.is_empty() or spans[0] <= 0.0:
		_notice("Enter a nonnegative first delay, a positive coast time and positive, distinct time steps.", UI.SUN)
		return
	var job := Job.new()
	if not job.start(_model, waits, spans):
		_notice("The search could not start. Try again.", UI.SUN)
		return
	_jobs.append(job)
	_active = job
	$Search.text = "Cancel search"
	_notice("Testing both transfer directions, moving encounters and periapsis at the destination…")


func _process(_delta: float) -> void:
	if not _jobs:
		return
	for job in _jobs.duplicate():
		if job.thread.is_alive():
			continue
		var found: Search.Result = job.thread.wait_to_finish()
		_jobs.erase(job)
		if job != _active:
			continue
		_active = null
		$Search.text = "Search grid"
		if not _model or not is_visible_in_tree() or not found:
			continue
		result = found
		grid.show_routes(result, job.waits, job.spans, _model.available_mps)
		$Counts.text = "%d viable paths   /   %d trials" % [result.candidates.size(), result.attempted]
		if not result.matches(_model.request.revision):
			_notice(result.reason + " Adjust the delays or coast times and try again.", UI.SUN)
			continue
		_choose(result.selected)


func _choose(path: Search.Candidate) -> void:
	if not path or not result or path not in result.candidates:
		return
	selection = path
	grid.select(path)
	var balance := _model.available_mps - path.required_mps
	var low := path.periapsis_m - _model.request.target.radius_m
	$Cost.text = "%.2f m/s" % path.required_mps
	$Balance.text = "%.2f m/s %s" % [absf(balance), "remaining" if balance >= 0.0 else "short"]
	$Balance.add_theme_color_override("font_color", UI.SEA if balance >= 0.0 else UI.SUN)
	$Departure.text = "%.3f s" % path.departure_s
	$Entry.text = "%.3f s" % path.encounter_s
	$Capture.text = "%.3f s" % path.capture_s
	$InitialBurn.text = "%.2f m/s" % path.departure_mps
	$LastBurn.text = "%.2f m/s" % path.capture_mps
	$Periapsis.text = "%.3f km" % (low * 0.001)
	$Direction.text = "Nearer velocity" if path.branch == Search.Branch.NEAREST else "Opposite"
	$Direction.tooltip_text = "The nearer transfer plane follows the departure velocity more closely."
	for id in ["Cheapest", "Soonest", "Zoom", "Preview"]:
		get_node(id).disabled = false
	var other := grid.alternate()
	$Alternate.disabled = not other
	$Alternate.text = "Other path   /   %.1f m/s" % other.required_mps if other else "Only one path in this cell"
	var note := "Time from the current orbit to capture includes the wait, coast and approach inside the sphere."
	if balance < 0:
		note = "This path exceeds the current stage budget. You can still inspect the estimate on the atlas."
	_notice(note, UI.SUN if balance < 0 else UI.SUB)


func _act(id: String) -> void:
	match id:
		"Back": closed.emit()
		"Search":
			if working():
				_cancel()
				_notice("Search cancelled.")
			else:
				_search()
		"Reset": _suggest()
		"Cheapest": _choose(result.selected)
		"Soonest": _choose(grid.earliest())
		"Alternate": _choose(grid.alternate())
		"Zoom": _zoom()
		"Preview":
			var offer := _model.offer(selection, _model.request.revision)
			if not offer.ok:
				_notice(offer.reason, UI.SUN)
			else:
				preview.emit(offer)


func keyboard(event: InputEventKey) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit:
		if event.keycode == KEY_ESCAPE:
			focused.release_focus()
			get_viewport().set_input_as_handled()
		return
	if event.keycode in [KEY_ESCAPE, KEY_M]:
		closed.emit()
		get_viewport().set_input_as_handled()
