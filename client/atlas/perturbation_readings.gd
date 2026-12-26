extends "res://client/atlas/perturbation_layout.gd"
## Present the solver's three-dimensional observations. The plot is a
## projection and must never be used to infer contact or clearance.
const MODES := ["Encounter", "Path", "Height"]
var result := {}
var _forecast_reference := false
var _notes := []
var _note_index := 0
var _target_name := ""


func _label_value(id: String, copy: String, color := UI.SUB, hint := "") -> void:
	var item: Label = get_node(id)
	item.text = copy
	item.add_theme_color_override("font_color", color)
	item.mouse_filter = MOUSE_FILTER_PASS
	item.tooltip_text = hint if hint else copy
	item.accessibility_name = copy
	item.accessibility_description = hint


func _caption(id: String, title: String, tip: String) -> void:
	var item: Button = get_node(id)
	item.text = title
	item.accessibility_name = title
	item.accessibility_description = tip
	item.tooltip_text = tip


func _notes_from(lines: Array) -> void:
	_notes = lines
	_note_index = 0
	_move_note(0)


func _move_note(delta: int) -> void:
	if not _notes:
		_notes = ["Compare the selected bodies with primary gravity alone and the original Atlas forecast."]
	_note_index = wrapi(_note_index + delta, 0, _notes.size())
	_label_value("Notice", _notes[_note_index], UI.SUN)
	$Page.text = "%d / %d" % [_note_index + 1, _notes.size()]
	$PreviousNote.disabled = _notes.size() < 2
	$NextNote.disabled = _notes.size() < 2


func _switch_mode(mode: String) -> void:
	graph.redraw_as(mode)
	for id in MODES:
		UI.paint(get_node(id), UI.SEA if mode == id else UI.EDGE, UI.DARK if mode == id else UI.TEXT)
	if mode == "Height":
		_label_value("ChartTitle", _target_name + "   /   Altitude over time", UI.TEXT,
			"Height above the target sphere versus seconds since the chosen start.")
	else:
		_label_value("ChartTitle", _target_name + "   /   Relative tracks", UI.TEXT,
			"All tracks projected into the encounter plane. Only the numerical altitudes show true three-dimensional clearance.")


func _empty(message: String, notice: String, running := false) -> void:
	result = {}
	graph.clear(message)
	cursor.set_value_no_signal(0)
	cursor.editable = false
	for id in ["Previous", "Next", "Event", "Reference"]:
		get_node(id).disabled = true
	for id in ["Headline", "CombinedHeight", "KeplerHeight", "ForecastHeight", "CombinedSpeed",
			"KeplerSpeed", "ForecastSpeed", "Separation", "Velocity", "PositionError", "VelocityError",
			"Bracket", "Motion"]:
		_label_value(id, "—", UI.TEXT)
	for id in ["Timing", "Elapsed", "Index", "Steps"]:
		_label_value(id, "")
	_label_value("Quality", "NUMERICAL CHECK", UI.SEA)
	_label_value("Outcome", "COMPUTING" if running else "SELECTED GRAVITY", UI.SEA)
	_notes_from([notice])
	if running:
		_caption("Run", "Cancel", "Stop this comparison and discard its readings.")
	else:
		_caption("Run", "Compare", "Run a detached comparison. No flight commands are sent.")
	UI.paint($Run, UI.SUN if running else UI.SEA, UI.DARK)


func _report(data: Dictionary, menu: Settings.Destinations) -> void:
	if not data.points:
		_empty("No trajectory to display", data.reason)
		result = data
		return
	_empty("", "")
	result = data
	var event: Dictionary = data.contact if data.contact else data.closest
	var label := menu.label(event.body_key.body_id)
	var kind := "Closest pass"
	var accent := UI.SEA
	match event.kind:
		"collision":
			kind = "Impact"
			accent = UI.RED
		"unresolved":
			kind = "Possible contact"
			accent = UI.SUN
		"endpoint": kind = "Nearest endpoint"
		"sample": kind = "Nearest sample"
	_label_value("Outcome", kind.to_upper() + "   /   " + label.to_upper(), accent)
	var time := "+" + Units.seconds(event.elapsed_s)
	var speed := Units.velocity(event.relative_speed_mps)
	if data.contact:
		_label_value("Headline", ("Contact at " if event.kind == "collision" else "Check at ") + time, UI.TEXT)
		_label_value("Timing", speed + " relative to " + label + "    ·    Coast stops here")
	else:
		_label_value("Headline", Units.length(event.altitude_m) + " altitude", UI.TEXT)
		_label_value("Timing", time + "    ·    " + speed + " relative to " + label)
	if data.contact and event.body_key != data.target_key and graph.mode == "Encounter":
		_switch_mode("Path")
	graph.show_data(result, _target_name, kind)
	_numerics(event)
	var notices := []
	if event.kind == "unresolved":
		notices.append(data.reason)
	elif event.kind == "collision" and event.bracket_s > 0.0:
		notices.append("Contact is bracketed in time. The final altitude can be slightly below the ideal surface.")
	for i in data.warnings.size():
		match data.warning_codes[i]:
			"model": continue # The permanent caption already explains the omissions.
			"gravity":
				var names := PackedStringArray()
				for key in data.omitted_keys:
					names.append(menu.label(key.body_id))
				var group := names[0] if names.size() == 1 else ", ".join(names.slice(0, -1)) + " and " + names[-1]
				notices.append("This coast excludes gravity from " + group + ".")
			_: notices.append(data.warnings[i])
	if event.kind in ["sample", "endpoint"]:
		notices.append("This nearest reading need not be a turning point. Review the chosen time interval.")
	notices.append("Times start at the chosen instant. Plotted tracks are projections. Altitude and speed use all three dimensions.")
	_notes_from(notices)
	cursor.max_value = data.points.size()-1
	cursor.editable = data.points.size() > 1
	$Reference.disabled = false
	$Event.disabled = false
	_inspect(graph.event_index)


func _numerics(event: Dictionary) -> void:
	var within: bool = result.estimated_within_tolerance
	var analytic: bool = result.perturber_keys.is_empty()
	var title := "ESTIMATE WITHIN REQUEST" if within else "ESTIMATE EXCEEDS REQUEST"
	if analytic:
		title = "PRIMARY ONLY   /   ANALYTIC"
	_label_value("Quality", title, UI.SEA if within else UI.SUN,
		"Two integration meshes estimate accumulated position and velocity error. Actual error may differ.")
	_label_value("Steps", "%d steps   ·   %d rejected   ·   %d evaluations" % [result.steps, result.rejected, result.evaluations])
	_label_value("PositionError", "—" if analytic else Units.length(result.max_estimate_m), UI.TEXT,
		"The largest local residual was " + Units.length(result.max_local_m))
	_label_value("VelocityError", "—" if analytic else Units.velocity(result.max_estimate_mps), UI.TEXT,
		"The largest local residual was " + Units.velocity(result.max_local_mps))
	_label_value("Bracket", Units.seconds(event.bracket_s) if event.bracket_s > 0 else "—", UI.TEXT,
		"Numerical time bracket for the headline event. A sample or analytic event can have no search interval.")
	_label_value("Motion", "Available" if result.bounded_motion else "Incomplete",
		UI.TEXT if result.bounded_motion else UI.SUN, "Availability of body-motion bounds for surface checks.")


func _inspect(index: int) -> void:
	if not result.get("points", []):
		return
	var last: int = result.points.size()-1
	index = clampi(index, 0, last)
	var sample: Dictionary = result.points[index]
	graph.select(index)
	cursor.set_value_no_signal(index)
	$Previous.disabled = index == 0
	$Next.disabled = index == last
	var stamp := "+" + Units.seconds(sample.elapsed_s)
	_label_value("Elapsed", stamp, UI.TEXT, "The corresponding forecast offset is " + Units.seconds(sample.time_s))
	_label_value("Index", "%d / %d" % [index+1, last+1])
	for id in ["Combined", "Kepler", "Forecast"]:
		var reading: Dictionary = sample if id == "Combined" else sample.two_body if id == "Kepler" else sample.forecast
		_label_value(id+"Height", Units.length(reading.get("altitude_m")), UI.TEXT)
		_label_value(id+"Speed", Units.velocity(reading.get("relative_speed_mps")), UI.TEXT)
	_difference(sample)


func _difference(sample: Dictionary) -> void:
	var label := "Atlas forecast" if _forecast_reference else "primary only"
	var separation = sample.get("forecast_separation_m") if _forecast_reference else sample.separation_m
	var velocity = sample.get("forecast_velocity_difference_mps") if _forecast_reference else sample.speed_difference_mps
	_caption("Reference", "Difference from " + label + "   ⇄", "Switch the reference for the two vector differences below.")
	_label_value("Separation", "Δr   " + Units.length(separation), UI.TEXT, "Spatial separation from " + label + " at this observation.")
	_label_value("Velocity", "Δv   " + Units.velocity(velocity), UI.TEXT, "Magnitude of the velocity vector difference from " + label + ".")
