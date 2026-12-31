extends Control
## The host owns the aircraft, the control handover and the simulation
## clock. The instrument sends explicit actions and previews drafts locally.
signal command_requested(action: String, args: Dictionary)
signal play_requested(enabled: bool)
signal advance(seconds: float)
signal back()

const UI = preload("res://client/program/palette.gd")
const Decimal = preload("res://client/controls/decimal.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Pilot = preload("res://core/aeronautics/pilot.gd")
const Director = preload("res://client/aeronautics/director.gd")
const Pattern = preload("res://client/aeronautics/pattern.gd")
const Telemetry = preload("res://client/aeronautics/telemetry.gd")
const MODES := ["circuit", "cruise", "approach"]
const FIELDS := {
	"Altitude": ["Altitude", "altitude_m", "m", "Height above the reference sphere"],
	"Airspeed": ["Cruise speed", "airspeed_mps", "m/s", "Target true airspeed in cruise"],
	"Heading": ["Cruise course", "heading_deg", "°", "Ground course clockwise from true north, used in Cruise"],
	"Bank": ["Bank", "bank_deg", "°", "Signed circuit bank. A negative angle turns left."],
	"ApproachSpeed": ["Final speed", "approach_mps", "m/s", "Target true airspeed during approach"],
	"Slope": ["Descent", "slope_deg", "°", "Downward angle of the approach from horizontal"]}
const HELP := {
	"circuit": "Take off, turn back and land on the same strip.",
	"cruise": "Follow a ground course and hold altitude.",
	"approach": "Join final when approaching the near threshold."}
var selected := "circuit"
var reading := {}
var running := false
var _director := Director.new()
var _route := Pattern.new()
var _telemetry := Telemetry.new()
var _craft
var _pilot: Pilot
var _mode := ""
var _sent := ""
var _issue := ""
var _draft := {}
var _live := {}
var _pad := {}
var _inputs := {}
var _labels := {}
var _buttons := {}
var _colors := {}
var _interval: LineEdit
var _notice := 0
var _invalid := ""


func _label(key: String, rect: Rect2, initial := "", points := 15, color := UI.TEXT, right := false) -> Label:
	var node := UI.text(self, rect, initial, points, color, right)
	if key:
		node.name = key
		_labels[key] = node
	return node


func _button(id: String, rect: Rect2, title: String, action: Callable, accent := false, points := 15) -> Button:
	var button := UI.button(self, id, rect, title, action, accent, points)
	_buttons[id] = button
	return button


func _surface(rect: Rect2, color := UI.PANEL) -> void:
	UI.panel(self, rect, color).add_theme_stylebox_override("panel", UI.box(color, 6))


func _ready() -> void:
	size = Vector2(1280, 724)
	var fill := ColorRect.new()
	fill.size = size
	fill.color = UI.DARK
	add_child(fill)
	_button("Return", Rect2(26, 16, 105, 34), "‹  Flight   R", back.emit)
	_paint("Return", false)
	_label("", Rect2(149, 12, 118, 40), "Runway", 22)
	_label("Vessel", Rect2(268, 12, 282, 40), "", 17, UI.SUB).mouse_filter = Control.MOUSE_FILTER_PASS
	_label("Owner", Rect2(556, 12, 350, 40), "", 16, UI.TEXT, true)
	_label("Clock", Rect2(910, 12, 211, 40), "", 16, UI.SUB, true)
	_label("TimeMode", Rect2(1127, 12, 120, 40), "", 15, UI.SEA, true)
	_controls()
	_display()
	_surface(Rect2(900, 68, 366, 544))
	_telemetry.position = Vector2(900, 68)
	_telemetry.size = Vector2(366, 544)
	_telemetry.name = "Telemetry"
	add_child(_telemetry)
	_time()
	if _craft:
		_load()
		_sync()


func _controls() -> void:
	_surface(Rect2(14, 68, 278, 544))
	_label("", Rect2(30, 77, 150, 29), "Flight director", 18)
	_label("Draft", Rect2(164, 78, 112, 25), "", 13, UI.SUB, true)
	for i in 3:
		var mode: String = MODES[i]
		var rect := Rect2(30 + 79 * i, 110, 72 if i < 2 else 88, 36)
		_button(mode.capitalize(), rect, mode.capitalize(), choose.bind(mode), false, 14).tooltip_text = HELP[mode]
	var row := 0
	for key in FIELDS:
		var y := 158 + row * 42
		var field: Array = FIELDS[key]
		_label("", Rect2(30, y, 108, 34), field[0], 15, UI.TEXT)
		var edit := Fields.field(self, key, Rect2(141, y, 95, 34), field[2])
		edit.tooltip_text = field[3]
		edit.accessibility_name = "%s (%s)" % [field[0], field[2]]
		edit.accessibility_description = field[3]
		edit.text_changed.connect(_edit)
		edit.text_submitted.connect(func(_value): _engage())
		_inputs[key] = edit
		_label("", Rect2(244, y, 33, 34), field[2], 14, UI.SUB)
		row += 1
	var mark := _label("Invalid", Rect2(15, 158, 14, 34), "!", 18, UI.SUN)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.hide()
	_label("Direction", Rect2(30, 410, 246, 30), "", 13, UI.SUB)
	_button("Stage", Rect2(30, 448, 246, 37), "Stage", _send.bind("stage", {}))
	_button("Engage", Rect2(30, 496, 246, 43), "Engage circuit", _engage, true)
	_button("Cancel", Rect2(30, 550, 246, 42), "Take manual control", _send.bind("cancel", {}))


func _display() -> void:
	_surface(Rect2(302, 68, 588, 544), Color("20272c"))
	_label("Nose", Rect2(318, 79, 136, 30), "", 15, UI.TEXT)
	_label("Track", Rect2(456, 79, 151, 30), "", 15, UI.SUB)
	_button("Horizon", Rect2(638, 77, 114, 33), "Horizon", _chart.bind(false))
	_button("Pattern", Rect2(760, 77, 114, 33), "Pattern", _chart.bind(true))
	_director.position = Vector2(314, 119)
	_director.name = "Director"
	add_child(_director)
	_route.position = _director.position
	_route.name = "Route"
	add_child(_route)
	_route.hide()
	for i in 4:
		var x := 318 + 140 * i
		var title: String = ["Pitch", "Slip", "From start", "Cross-track"][i]
		_label("", Rect2(x, 480, 132, 22), title, 13, UI.SUB)
		_label(["NoseUp", "Slip", "Along", "Across"][i], Rect2(x, 503, 132, 31), "", 18)
	_label("Guide", Rect2(318, 539, 556, 27), "", 15, UI.TEXT)
	_label("Legend", Rect2(318, 571, 556, 27), "", 13, UI.SUB)


func _time() -> void:
	_surface(Rect2(14, 622, 1252, 88))
	_button("Play", Rect2(28, 634, 132, 36), "Play   Space", _play)
	_interval = Fields.field(self, "Interval", Rect2(169, 634, 87, 36), "s", "10")
	_interval.tooltip_text = "Advance the shared clock by this number of seconds"
	_interval.text_submitted.connect(func(_value): _step())
	_label("", Rect2(264, 634, 17, 36), "s", 15, UI.SUB)
	_button("Advance", Rect2(282, 634, 104, 36), "Advance", _step)
	_label("Engines", Rect2(411, 634, 415, 36), "", 15, UI.TEXT)
	_label("Hardware", Rect2(824, 634, 423, 36), "", 15, UI.TEXT, true)
	_label("Hint", Rect2(28, 674, 1101, 27), "", 15, UI.TEXT)
	var action := Rect2(1134, 674, 115, 27)
	_button("NextNote", action, "", _next_note, false, 13)
	_button("Repair", action, "Edit field", _repair, false, 13).hide()


func present(craft, pilot: Pilot, playing := false, issue := "", pad := {}) -> void:
	if not craft or craft.state.is_empty():
		return
	if _craft != craft and is_node_ready():
		_telemetry.summary()
	var current := pilot.mode if pilot else ""
	var refresh: bool = _craft != craft or _pilot != pilot or (_sent == "engage" and not issue)
	refresh = refresh or (current != "" and _mode != current) or _pad != pad
	if _pad != pad:
		_pad = pad.duplicate(true)
	_craft = craft
	_pilot = pilot
	_mode = current
	running = playing
	_issue = issue
	_sent = ""
	if is_node_ready():
		if refresh:
			_load()
		_sync()


func _load() -> void:
	var run := _pilot.snapshot() if _pilot else {}
	selected = run.get("mode", "circuit")
	_live = run.options if run else Pilot.Course.settings({}, _craft.state.environment, _pad)
	for key in FIELDS:
		_inputs[key].text = str(_live[FIELDS[key][1]]).trim_suffix(".0") if _live else ""
	_notice = 0


func _number(key: String) -> Variant:
	var text: String = _inputs[key].text.strip_edges()
	if not text.is_valid_float() or not is_finite(text.to_float()):
		return null
	# Preserve the exact bearing of an untouched field, including
	# values that were rounded for display.
	var original: float = _live[FIELDS[key][1]]
	return original if text == str(original).trim_suffix(".0") else text.to_float()


func _read() -> Dictionary:
	if not _live:
		return {}
	var settings := {}
	for key in FIELDS:
		var value: Variant = _number(key)
		if value == null:
			return {}
		settings[FIELDS[key][1]] = value
	# Even the historical strip can be a deliberate target when the
	# departure pad is elsewhere. Never silently replace it on Apply.
	if _pad or _live.runway != Pilot.AirData.Runway.DEFAULT:
		settings.runway = _live.runway.duplicate(true)
	return settings if Pilot.Course.settings(settings) else {}


func _invalid_field() -> String:
	if not _live:
		return ""
	# Ask the same validator about one field at a time, in display order.
	# A malformed later value must not mask an earlier range error.
	for key in FIELDS:
		var option := {}
		option[FIELDS[key][1]] = _number(key)
		if not Pilot.Course.settings(option):
			return key
	return ""


func _correction(key: String) -> String:
	var rule := "Enter a finite angle in degrees."
	match key:
		"":
			return "Check the runway position and bearing."
		"Altitude":
			rule = "Enter a finite height in metres."
		"Airspeed", "ApproachSpeed":
			rule = "Enter finite values above 0 m/s."
		"Heading":
			if not _inputs.Heading.editable:
				rule = "Choose Cruise to edit. " + rule
		"Slope":
			rule = "Enter a finite angle above 0° and below 90°."
	return FIELDS[key][0] + "   ·   " + rule


func _repair() -> void:
	if not _invalid:
		return
	var field: LineEdit = _inputs[_invalid]
	if not field.editable:
		choose("cruise")
	field.grab_focus()
	field.select_all()


func _paint(id: String, on: bool) -> void:
	if _colors.get(id) == on:
		return
	_colors[id] = on
	var button: Button = _buttons[id]
	button.accessibility_name = button.text + (", selected" if on else "")
	for state in ["normal", "hover", "pressed"]:
		var face := UI.box({"normal":Color.TRANSPARENT, "hover":UI.ROW, "pressed":UI.DARK}[state], 2)
		if on:
			face.border_width_bottom = 2
			face.border_color = UI.PRIMARY
		button.add_theme_stylebox_override(state, face)
	for ink in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(ink, UI.LIME if on else UI.TEXT)


func _emphasize(id: String, on: bool) -> void:
	if _colors.get(id) == on:
		return
	_colors[id] = on
	UI.paint(_buttons[id], UI.PRIMARY if on else UI.EDGE, UI.DARK if on else UI.TEXT)


static func _degrees(value: Variant) -> String:
	return "%03d°" % (roundi(value) % 360) if value != null else "—"


func _sync() -> void:
	_draft = _read()
	var pilot := _pilot if _pilot else Pilot.new()
	reading = pilot.view(_craft, _draft, _pad)
	_buttons.Play.text = "Pause   Space" if running else "Play   Space"
	var stage: int = _craft.state.stage
	_buttons.Stage.disabled = not _pilot or stage < 0
	_buttons.Stage.text = "Activate stage %d" % stage if stage >= 0 else (
		"Engine staged" if reading.get("lit", false) else "No stage available")
	_buttons.Stage.tooltip_text = "Activate the next stage. This can release hardware and ends guidance."
	if not reading:
		_unavailable()
		return
	if not _telemetry.visible:
		_telemetry.show()
		_director.visible = not _route.visible
	var preview: bool = not reading.active or _mode != selected or Pilot.Course.settings(_draft) != _live or not _draft
	for mode in MODES:
		_paint(mode.capitalize(), selected == mode)
	_paint("Horizon", _director.visible)
	_paint("Pattern", _route.visible)
	# Emphasis only. Guidance and staging remain independent explicit commands.
	var winged: bool = _pilot != null and reading.wing.area_m2 > 0
	_emphasize("Stage", winged and not reading.lit and stage >= 0)
	_emphasize("Engage", winged and reading.lit)
	_labels.Draft.text = "PREVIEW" if preview else "ACTIVE"
	_labels.Draft.add_theme_color_override("font_color", UI.SUN if preview else UI.SEA)
	_labels.Vessel.text = reading.name
	_labels.Vessel.tooltip_text = reading.name
	_labels.Owner.text = (_mode.capitalize() + "    /    " if _mode else "") + reading.status if _pilot else "Detached body"
	_labels.Clock.text = "T+ %s.%02d" % [UI.clock(reading.elapsed_s), floori(100.0 * fposmod(reading.elapsed_s, 1.0))]
	_labels.TimeMode.text = "Running" if running else "Paused"
	var bearing := "Strip  " + _degrees(reading.runway_deg)
	_labels.Direction.text = bearing + "     + right   /   − left" if selected == "circuit" else (
		"True course from north" if selected == "cruise" else bearing + "     Intercept on final")
	_inputs.Heading.editable = selected == "cruise"
	_buttons.Engage.text = ("Apply " if reading.active else "Engage ") + selected
	_buttons.Engage.disabled = not _pilot
	_buttons.Cancel.disabled = not reading.active
	_snapshot(preview)
	_message(preview)


func _unavailable() -> void:
	# Do not leave a previous aircraft's approach visible after a switch.
	_director.hide()
	_route.hide()
	_telemetry.hide()
	_paint("Horizon", false)
	_paint("Pattern", false)
	_emphasize("Stage", false)
	for key in ["Nose", "Track", "NoseUp", "Slip", "Along", "Across", "Guide", "Legend",
			"Engines", "Hardware", "Clock", "Direction"]:
		_labels[key].text = ""
	_labels.Vessel.text = _craft.state.name
	_labels.Vessel.tooltip_text = _craft.state.name
	_labels.Owner.text = _pilot.status if _pilot else "Detached body"
	_labels.TimeMode.text = "Running" if running else "Paused"
	_labels.Draft.text = "NO STRIP"
	_labels.Draft.add_theme_color_override("font_color", UI.SUN)
	_buttons.Engage.text = "Runway unavailable"
	_buttons.Engage.disabled = true
	_buttons.Cancel.disabled = not _pilot or not _pilot.active()
	_buttons.NextNote.hide()
	_note("No runway position and bearing are available for this surface.", UI.SUN)


func _cue(preview: bool) -> String:
	var r := reading
	if r.status == "Parked":
		return "Runway remaining    %s      Peak impact    %.2f m/s" % [UI.distance(r.remaining_m), r.impact_mps]
	if preview:
		return HELP[selected]
	match r.status:
		"Launch roll", "Rotate":
			return "Rotate at    %.1f m/s      Strip remaining    %s" % [r.rotation_mps, UI.distance(r.remaining_m)]
		"Downwind":
			var base = r.guidance.base_gate_m
			if base != null:
				return "Distance to base    %s      Target    %.1f m/s" % [UI.distance(r.along_m - base), r.guidance.speed_mps]
		"Final", "Flare":
			var gap: float = r.wheel_gap_m if r.wheel_gap_m != null else r.clearance_m
			return "To aim    %s      Clearance    %.1f m      Target    %.1f m/s" % [
				UI.distance(r.to_aim_m), gap, r.guidance.speed_mps]
		"Rollout":
			return "Braking    /    %s remaining      Peak impact    %.2f m/s" % [UI.distance(r.remaining_m), r.impact_mps]
	return "Target    %s      %.1f m/s      Bank    %+.1f°" % [UI.distance(r.options.altitude_m), r.guidance.speed_mps,
		r.guidance.bank_deg if absf(r.guidance.bank_deg) > 0.05 else 0.0]


func _snapshot(preview: bool) -> void:
	var r := reading
	if _director.visible:
		_director.present(_craft.state, r)
	else:
		_route.present(r, selected)
	_telemetry.present(r)
	_labels.Nose.text = "Heading   " + _degrees(r.heading_deg)
	_labels.Track.text = "Course   " + _degrees(null if r.status == "Parked" else r.course_deg)
	_labels.NoseUp.text = "%+.1f°" % (r.pitch_deg if absf(r.pitch_deg) >= 0.05 else 0.0)
	_labels.Slip.text = "%+.1f°" % (r.beta_deg if absf(r.beta_deg) >= 0.05 else 0.0) if r.airspeed_mps > 0 else "—"
	_labels.Along.text = UI.distance(r.along_m)
	_labels.Across.text = "%s  %s" % [UI.distance(absf(r.cross_m)), "R" if r.cross_m > 0.0 else "L"] if absf(r.cross_m) >= 0.05 else "Centered"
	_labels.Guide.text = _cue(preview)
	_labels.Legend.text = "Dashed arcs show steady turns. The amber line marks the descent." if _route.visible else (
		"○   Ground path      ◇   Aim point      ▸   Target      ●   Slip")
	_labels.Engines.text = "Thrust   %.2f kN      Fuel   %.1f kg" % [r.thrust_n * 0.001, r.fuel_kg]
	var controls: Dictionary = r.controls
	var gear := "down" if controls.gear > 0 else "up"
	_labels.Hardware.text = "Gear   %s      Flap   %.0f%%      Brake   %.0f%%" % [gear, 100 * controls.flap, 100 * controls.brake]


func _message(preview: bool) -> void:
	# Hiding and immediately showing the button loses keyboard focus on each note.
	_buttons.NextNote.visible = _pilot != null and not _issue and not _draft.is_empty() and reading.warnings.size() > 1
	if not _pilot:
		_note("Inspecting separated hardware. Select the primary vehicle to fly.", UI.SUN)
	elif _issue:
		_note(_issue, UI.SUN)
	elif not _draft:
		var key := _invalid_field()
		_note(_correction(key), UI.SUN, key)
	elif reading.warnings:
		var total: int = reading.warnings.size()
		_notice %= total
		_note(reading.warnings[_notice], UI.SUN)
		_buttons.NextNote.text = "Next   %d/%d" % [_notice + 1, total]
	elif reading.status == "Parked":
		_note("Rollout complete. Brakes are set and manual control is available.", UI.SEA)
	elif preview:
		_note("Preview only. Engage to apply the selected path. Any new stage returns control to the pilot.")
	else:
		_note("Director active. The aircraft flies through installed hardware. Take manual control at any time.", UI.SEA)


func _note(message: String, color := UI.TEXT, key := "") -> void:
	_labels.Hint.text = message
	_labels.Hint.add_theme_color_override("font_color", color)
	_labels.Hint.tooltip_text = message
	if _invalid and key != _invalid:
		_inputs[_invalid].accessibility_description = FIELDS[_invalid][3]
		_inputs[_invalid].tooltip_text = FIELDS[_invalid][3]
	_invalid = key
	var button: Button = _buttons.Repair
	button.visible = not key.is_empty()
	_labels.Invalid.visible = button.visible
	if key:
		var field: LineEdit = _inputs[key]
		_labels.Invalid.position.y = field.position.y
		field.accessibility_description = message
		field.tooltip_text = message
		button.text = "Edit field" if field.editable else "Open Cruise"
		button.tooltip_text = ("Edit " if field.editable else "Open Cruise to edit ") + FIELDS[key][0]
		button.accessibility_name = button.text + ", " + FIELDS[key][0]
		button.accessibility_description = message


func _next_note() -> void:
	_notice += 1
	_sync()


func _chart(plan: bool) -> void:
	_director.visible = not plan
	_route.visible = plan
	_sync()


func _edit(_text := "") -> void:
	_issue = ""
	_notice = 0
	if _craft and is_node_ready():
		_sync()


func choose(mode: String) -> void:
	if mode in MODES:
		selected = mode
		_edit()


func _send(action: String, args: Dictionary) -> void:
	_sent = action
	command_requested.emit(action, args)


func _engage() -> void:
	var settings := _read()
	if not settings or not _pilot:
		_sync()
		return
	_send("engage", {"mode": selected, "options": settings})


func _play() -> void:
	play_requested.emit(not running)


func _step() -> void:
	var seconds := Decimal.read(_interval.text)
	if not is_finite(seconds) or seconds < 0.0:
		_note("Enter a nonnegative flight time in seconds.", UI.SUN)
		return
	if running:
		play_requested.emit(false)
	advance.emit(seconds)


func keyboard(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		if event.keycode == KEY_ESCAPE:
			focus.release_focus()
			get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_ESCAPE, KEY_R:
			back.emit()
		KEY_SPACE:
			_play()
		_:
			return
	get_viewport().set_input_as_handled()
