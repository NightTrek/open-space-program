extends "res://client/atlas/pass_layout.gd"
## A relative-motion study of one snapshot. The only output to the host
## is an explicitly selected map offset. Edits withdraw the old result.
const Job = preload("res://client/atlas/pass_job.gd")
const Forecast = Job.Forecast
const LABELS := {"pass":"Near pass", "peak":"Peak", "endpoint":"Edge", "estimate":"Estimate",
	"stationary":"Level", "boundary":"Boundary", "unresolved":"Unresolved", "sample":"Sample"}
signal closed
signal pinned(time_s: float)
var selection := {}
var result := {}
var _frames: Job.Frames.Context
var _path: Forecast
var _target: Variant
var _radius_m := 0.0
var _offset := 0.0
var _jobs: Array[Job] = []
var _active: Job
var _page := 0
var _index := -1
var _start := NAN
var _finish := NAN


func _ready() -> void:
	super._ready()
	action.connect(_act)
	inputs_changed.connect(_edit)
	# Editing any one bound hands only that bound back to the operator.
	$First.text_changed.connect(func(_copy): _start = NAN)
	$Last.text_changed.connect(func(_copy): _finish = NAN)
	chart.chose.connect(_choose)


func present(frames: Job.Frames.Context, path: Forecast, target: Variant, peer_offset_s: float,
		title_text: String, kind: String) -> void:
	_frames = frames
	_path = path
	_target = target
	_radius_m = 0.0
	if target is String:
		_radius_m = frames.body(frames.key(target)).get("radius_m", 0.0)
	$Reading.size.x = 282 if _radius_m > 0 else 540
	$Altitude.visible = _radius_m > 0.0
	_offset = peer_offset_s
	$Title.text = title_text
	$Profile.text = kind + "    /    " + ("Two flights" if target is Forecast else "Body centre")
	$Seconds.text = "0.02"
	$Metres.text = "1"
	show()
	_interval(0.0, path.end_s)


func working() -> bool:
	return _active != null


func dismiss() -> void:
	_stop()
	_frames = null
	_path = null
	_target = null
	hide()


func _exit_tree() -> void:
	_stop()
	for job in _jobs:
		job.thread.wait_to_finish()
	_jobs.clear()


func _stop() -> void:
	if _active:
		_active.cancel()
		_active = null
	result = {}
	selection = {}
	_page = 0
	_index = -1
	chart.clear()
	$Altitude.tooltip_text = ""
	$Scan.text = "Run scan"
	$Count.text = "Events"
	for key in ["Time","Range","Speed","Closure"]:
		get_node(key).text = "—"
	for key in ["Reading","Detail","Origin","Coverage","Page","Altitude"]:
		get_node(key).text = ""
	for key in ["Zoom","Pin","Previous","Next","Closest","Farthest"]:
		get_node(key).disabled = true
	for i in PER_PAGE:
		get_node("Row" + str(i)).hide()


func _edit() -> void:
	_stop()
	_notice("Settings changed. Run a new scan to inspect this interval.")


func _bound(seconds: float) -> String:
	# Leave room for whole seconds on long coasts and use scientific
	# notation for offsets that would otherwise round to zero.
	var label := String.num(seconds, 7)
	if label.length() > 14 or (seconds != 0.0 and label.to_float() == 0.0):
		return String.num_scientific(seconds)
	return label


func _interval(first: float, last: float) -> void:
	_start = first
	_finish = last
	$First.text = _bound(first)
	$Last.text = _bound(last)
	# Show more digits when a zoom resolves less than one displayed unit.
	if _start != _finish and $First.text == $Last.text:
		$First.text = String.num(first, 14)
		$Last.text = String.num(last, 14)
	_scan(first, last)


func _scan(first: float, last: float) -> void:
	_stop()
	var seconds := _value("Seconds")
	var metres := _value("Metres")
	if not is_finite(first) or not is_finite(last) or last < first:
		_notice("Enter start and end times in seconds. End must be at or after start.", UI.SUN)
		return
	if not is_finite(seconds) or not is_finite(metres) or seconds <= 0.0 or metres <= 0.0:
		_notice("Supply positive, finite time and range precisions.", UI.SUN)
		return
	var settings := {"first": first, "last": last, "seconds": seconds, "metres": metres,
		"samples": ceili(chart.size.x / 3.0) + 1}
	var job := Job.new()
	if not job.start(_frames, _path, _target, _offset, settings):
		_notice("The scan could not start. Try again.", UI.SUN)
		return
	_active = job
	_jobs.append(job)
	$Scan.text = "Cancel scan"
	$Count.text = "Scanning…"
	_notice("Searching for passes and peaks. You can change the interval, cancel, or return to the atlas.")


func _process(_delta: float) -> void:
	for job in _jobs.duplicate():
		if job.thread.is_alive():
			continue
		var report: Dictionary = job.thread.wait_to_finish()
		_jobs.erase(job)
		if job != _active or not is_visible_in_tree():
			continue
		_active = null
		$Scan.text = "Run scan"
		$Count.text = "Events"
		if not report.get("ok", false):
			_notice(report.get("reason", "No reading was available."), UI.SUN)
			continue
		result = report
		chart.present(report)
		$Closest.disabled = false
		$Farthest.disabled = false
		var hits := 0
		for row in report.events:
			hits += int(row.verified_pass)
		$Count.text = "%d events    /    %d near %s" % [report.events.size(), hits, "pass" if hits == 1 else "passes"]
		var coverage := "Shared interval" if report.clipped else "Interval"
		$Coverage.text = "%s   %s – %s s     ·     Uncertainty   %s     ·     Unresolved   %d" % [
			coverage, Plot.number(report.first_s), Plot.number(report.last_s),
			Plot.length_text(report.uncertainty_m), report.unresolved.size()]
		_choose(report.closest)


func _kind(row: Dictionary) -> String:
	if row.tag == "boundary" and row.boundaries:
		var b: Dictionary = row.boundaries.front()
		return "New frame" if b.kind == "transition" else b.kind.capitalize()
	return LABELS.get(row.tag, "Reading")


func _tint(row: Dictionary) -> Color:
	match row.tag:
		"pass", "stationary":
			return UI.SEA
		"peak", "estimate", "unresolved":
			return UI.SUN
		"boundary":
			return Plot.LILAC
		_:
			return Plot.BLUE


func _detail(row: Dictionary) -> String:
	if row.distance_m <= row.uncertainty_m and row.uncertainty_m > 0.0:
		return "Centres coincide within the estimated numerical uncertainty of %s." % Plot.length_text(row.uncertainty_m)
	var changes := PackedStringArray()
	for mark in row.boundaries:
		var action: String = mark.kind
		if mark.kind == "transition":
			action = "%s → %s" % [mark.from_key.body_id.capitalize(), mark.to_key.body_id.capitalize()]
		changes.append(mark.owner.capitalize() + "  " + action)
	if changes:
		return "     ·     ".join(changes)
	match row.tag:
		"pass":
			return "Local minimum inside the forecast. A later control input can change this pass."
		"peak":
			return "Local maximum inside the forecast."
		"stationary":
			return "Constant separation through +%s s. There is no single nearest time." % String.num(row.until_s, 7)
		"unresolved":
			return "Unresolved through +%s s. The remaining range span is up to %s." % [String.num(row.until_s, 7), Plot.length_text(result.resolution_m)]
		"estimate":
			return "Estimated range. This sample does not establish a local minimum or maximum."
		"endpoint":
			return "Edge of the shared interval. Motion outside this interval may bring the target closer."
		_:
			return "Sample of the predicted trajectory. Positive closing rate means the distance is decreasing."


func _show_page() -> void:
	var total: int = result.events.size()
	var pages := ceili(float(total) / PER_PAGE)
	$Previous.disabled = _page == 0
	$Next.disabled = _page + 1 >= pages
	$Page.text = "%d  /  %d" % [_page + 1, pages]
	for i in PER_PAGE:
		var index := _page * PER_PAGE + i
		var b: Button = get_node("Row" + str(i))
		b.visible = index < total
		if not b.visible:
			continue
		var row: Dictionary = result.events[index]
		var at: bool = row.time_s == selection.time_s
		b.get_node("Kind").text = _kind(row)
		b.get_node("Kind").add_theme_color_override("font_color", _tint(row))
		b.get_node("Moment").text = Plot.number(row.time_s)
		b.get_node("Distance").text = Plot.separation(row)
		b.tooltip_text = _describe(row)
		UI.paint(b, Color("1b4949") if at else UI.PANEL)
		if at:
			b.add_theme_stylebox_override("normal", UI.box(Color("1b4949"), 7, UI.SEA))


func _height(row: Dictionary) -> String:
	var depth: float = row.distance_m - _radius_m
	if absf(depth) <= row.uncertainty_m and row.uncertainty_m > 0:
		return "≈ 0 m"
	var magnitude := Plot.separation({"distance_m": absf(depth), "uncertainty_m": 0.0}, true)
	return ("−" if depth < 0 else "") + magnitude


func _describe(row: Dictionary) -> String:
	return "%s   +%s s   /   %s m\n%s" % [_kind(row), String.num(row.time_s, 10),
		String.num(row.distance_m, 10), _detail(row)]


func _choose(row: Dictionary) -> void:
	if not result or row.is_empty():
		return
	selection = row
	chart.select(row)
	_index = result.events.bsearch_custom(row, func(a, b): return a.time_s < b.time_s)
	_page = floori(float(mini(_index, result.events.size() - 1)) / PER_PAGE)
	_show_page()
	var frames: String = row.source_key.body_id.capitalize() + " frame"
	if row.source_key != row.target_key:
		frames = row.source_key.body_id.capitalize() + "  →  " + row.target_key.body_id.capitalize()
	$Reading.text = _kind(row) + "     /     " + frames
	$Reading.add_theme_color_override("font_color", _tint(row))
	$Origin.text = "Solved at T+" + String.num(result.origin_s, 5) + " s"
	$Time.text = "+" + String.num(row.time_s, 5) + " s"
	$Range.text = Plot.separation(row, true)
	if _radius_m > 0.0:
		# Report the signed offset from the requested body's datum, even
		# on a leg whose gravity model is centred on a different body.
		$Altitude.text = "Altitude   " + _height(row)
		$Altitude.tooltip_text = "%s m above the reference radius of %s m. Terrain is excluded." % [
			String.num(row.distance_m - _radius_m, 10), String.num(_radius_m, 6)]
	$Speed.text = Plot.number(row.speed_mps) + " m/s"
	$Closure.text = Plot.number(row.closure_mps) + " m/s"
	$Detail.text = _detail(row)
	$Pin.disabled = false
	$Pin.tooltip_text = _describe(row) + "\nPin on the atlas without advancing the simulation."
	$Zoom.disabled = result.first_s == result.last_s
	if result.unresolved:
		_notice("Some intervals are unresolved. Inspect those rows before relying on the closest reading.", UI.SUN)
	elif result.clipped:
		_notice("The scan uses only the part of this interval covered by both forecasts.", UI.SUN)
	else:
		_notice("Click a point or use ← and → to inspect events. Pinning a reading leaves the clock and flight plan unchanged.")


func _step(direction: int) -> void:
	if not result:
		return
	var current := _index
	if direction > 0 and (_index >= result.events.size() or selection.time_s != result.events[_index].time_s):
		current -= 1
	_choose(result.events[clampi(current + direction, 0, result.events.size() - 1)])


func _act(id: String) -> void:
	match id:
		"Back":
			closed.emit()
		"Reset":
			_interval(0.0, _path.end_s)
		"Scan":
			if working():
				_stop()
				_notice("Scan cancelled. Change the interval or run it again.")
			else:
				var first := _start if is_finite(_start) else _value("First")
				var last := _finish if is_finite(_finish) else _value("Last")
				_scan(first, last)
		"Zoom":
			var radius: float = (result.last_s - result.first_s) * 0.125
			_interval(maxf(result.first_s, selection.time_s - radius), minf(result.last_s, selection.time_s + radius))
		"Closest":
			_choose(result.closest)
		"Farthest":
			_choose(result.farthest)
		"Pin":
			if selection:
				pinned.emit(selection.time_s)
		"Previous", "Next":
			var p := _page + (1 if id == "Next" else -1)
			if result and p >= 0 and p * PER_PAGE < result.events.size():
				_choose(result.events[p * PER_PAGE])
		_:
			if id.begins_with("Row") and result:
				_choose(result.events[_page * PER_PAGE + id.trim_prefix("Row").to_int()])


func keyboard(event: InputEventKey) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit:
		if event.keycode == KEY_ESCAPE:
			focused.release_focus()
			get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_ESCAPE, KEY_M:
			closed.emit()
		KEY_LEFT, KEY_UP:
			_step(-1)
		KEY_RIGHT, KEY_DOWN:
			_step(1)
		KEY_PAGEUP:
			_act("Previous")
		KEY_PAGEDOWN:
			_act("Next")
		_:
			return
	get_viewport().set_input_as_handled()
