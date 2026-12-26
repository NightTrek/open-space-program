extends "res://client/atlas/perturbation_aim_layout.gd"
## Keep each trial's first interior minimum separate from the deepest
## approach or limiting contact that the Gravity chart highlights.
var result := {}
var axis := "Forward"
var _match := -1
var _contacts := 0
var _unresolved := 0
var _follow := true
var _target_name := ""


func _reset_readings(request := {}) -> void:
	result = {}
	_match = -1
	_contacts = 0
	_unresolved = 0
	_follow = true
	chart.clear(request)
	$Preview.disabled = true
	$Best.disabled = true
	$Previous.disabled = true
	$Next.disabled = true
	_show("ChartTitle", axis + "   /   First-pass altitude", UI.TEXT)
	_show("Count", "0 trials")
	_show("Trial", "TRIAL INSPECTOR", UI.SEA)
	_show("Reading", "—", UI.TEXT)
	_show("ValueLabel", axis)
	for id in ["Value", "Miss", "Uncertainty"]:
		_show(id, "—", UI.TEXT)
	for id in ["Totals", "Effort", "Time"]:
		_show(id, "")
	_show("Outcome", "READY TO SEARCH", UI.SEA)
	_show("Proposal", "—", UI.TEXT)
	_show("Reason", "Scan the signed interval for a first minimum above the target sphere. A contact or endpoint alone cannot establish a flyby.")
	_show("Notice", "Enter a goal in kilometres. Choose the component to replace and its signed bounds in metres per second.")


static func _count(n: int, unit: String) -> String:
	var suffix := "" if n == 1 else "es" if unit == "match" else "s"
	return "%d %s%s" % [n, unit, suffix]


func _append(trials: Array) -> void:
	if not trials:
		return
	chart.append(trials)
	for trial in trials:
		if trial.status == "contact":
			_contacts += 1
		elif trial.status == "unresolved":
			_unresolved += 1
	_show("Totals", "%s   ·   %s   ·   %d unresolved" % [
		_count(chart.records.size(), "trial"), _count(_contacts, "contact"), _unresolved])
	_inspect(chart.records.size()-1 if _follow else chart.current)


func _inspect(index: int, manual := false) -> void:
	if not chart.records:
		return
	if manual:
		_follow = false
	var count := chart.records.size()
	index = clampi(index, 0, count-1)
	chart.select(index)
	$Previous.disabled = index == 0
	$Next.disabled = index == count-1
	var trial: Dictionary = chart.records[index]
	var color := Chart.ink(trial.status)
	var title := Chart.label(trial.status)
	_show("Count", "%d / %d" % [index+1, count])
	_show("Trial", "TRIAL %d   /   %s" % [index+1, title.to_upper()], color)
	var reading := title
	var timing: String = trial.get("reason", "")
	var when = trial.get("elapsed_s")
	if trial.status == "pass":
		reading = Units.length(trial.altitude_m) + " altitude"
		timing = "First minimum at +" + Units.seconds(when) + " near " + _target_name
		if trial.get("later_contact", false):
			timing += "   ·   Later hazard"
	elif trial.status == "contact":
		reading = trial.get("body_key", {}).get("body_id", _target_name).capitalize() + " contact"
		timing = "Surface reached at +" + Units.seconds(when) if when != null else timing
	_show("Reading", reading, UI.TEXT)
	_show("Time", timing)
	_show("Value", Chart.component(trial.offset_mps) + " m/s", UI.TEXT)
	_show("Miss", Chart.signed_distance(trial.get("residual_m")), UI.TEXT, "Altitude minus the requested altitude.")
	_show("Uncertainty", Units.length(trial.get("uncertainty_m")), UI.TEXT,
		"The solver's altitude uncertainty estimate for this first pass. Unmodelled effects can be larger.")


func _publish(data: Dictionary, request: Dictionary) -> void:
	var prior_index := chart.current
	var follow := _follow
	_reset_readings(request)
	result = data
	_append(result.get("trials", []))
	_running(false)
	var forces: int = result.get("force_evaluations", 0)
	var solutions: int = result.get("solutions", []).size()
	var gaps: int = result.get("unresolved_intervals", 0)
	_show("Effort", "   ·   ".join([_count(forces, "force evaluation"), _count(solutions, "match"), _count(gaps, "gap")]), UI.SUB,
		"Gaps are sampled intervals left unresolved. Other encounters may be possible.")
	if result.ok and result.get("selected"):
		var chosen: Dictionary = result.selected
		for i in chart.records.size():
			if chart.records[i].status == "pass" and chart.records[i].offset_mps == chosen.offset_mps:
				_match = i
				break
		_show("Outcome", "PROPOSED COMPONENT", UI.SEA)
		_show("Proposal", axis + "    " + Chart.component(chosen.offset_mps) + " m/s", UI.TEXT)
		_show("Reason", "Miss magnitude plus uncertainty fits the limit. The nearest matching " + axis + " value replaces only that component.")
		_show("Notice", "The requested altitude describes the first minimum. Gravity can highlight a later, closer pass or a contact.")
		var later: Dictionary = result.comparison.get("contact", {})
		if later:
			var body: String = later.body_key.body_id.capitalize()
			var event := "contact" if later.kind == "collision" else "possible contact"
			_show("Reason", "Later %s with %s at +%s. Review the full coast before drawing conclusions." % [
				event, body, Units.seconds(later.elapsed_s)], UI.RED)
		$Best.disabled = _match < 0
		$Preview.disabled = false
		if _match >= 0:
			_inspect(_match)
	else:
		var status: String = result.get("status", "unresolved")
		var title := "SEARCH UNRESOLVED"
		match status:
			"outside_bracket": title = "NO VALID BRACKET"
			"invalid_request": title = "CHECK THE INPUTS"
			"invalid_comparison": title = "CHECK THE COAST"
			"cancelled": title = "SEARCH CANCELLED"
		_show("Outcome", title, UI.SUN)
		_show("Proposal", "No proposal", UI.TEXT)
		_show("Reason", result.get("reason", "No first minimum was resolved."))
		_show("Notice", "A sampled interval can miss narrow solutions. Try more intervals, different bounds or another component.")
	if not follow:
		_inspect(prior_index, true)
