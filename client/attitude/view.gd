extends Control
## An instrument below sandbox navigation. Local edits are read-only
## proposals, applied by the range only on an explicit pilot command.
signal command_requested(action: String, args: Dictionary)
signal play_requested(enabled: bool)
signal advance(seconds: float)
signal back()

const UI = preload("res://client/program/palette.gd")
const Decimal = preload("res://client/controls/decimal.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Controller = preload("res://core/attitude/controller.gd")
const Sphere = preload("res://client/attitude/sphere.gd")
const Telemetry = preload("res://client/attitude/telemetry.gd")
const MODES := {"hold": "Hold", "target": "Target", "prograde": "Prograde", "retrograde": "Retrograde",
	"radial": "Radial out", "inward": "Radial in", "normal": "Normal", "antinormal": "Anti-normal"}
const GUIDES := {
	"hold": "Hold the inertial orientation you have at engagement.",
	"target": "Point at another vessel. This does not plan an intercept.",
	"prograde": "Follow velocity relative to the current gravity centre.",
	"retrograde": "Point against velocity in the current gravity frame.",
	"radial": "Point away from the centre of the current primary.",
	"inward": "Point toward the centre of the current primary.",
	"normal": "Point along orbital angular momentum.",
	"antinormal": "Point against orbital angular momentum."}

var sphere := Sphere.new()
var telemetry := Telemetry.new()
var running := false
var reading := {}
var selected := "hold"
var target_id := 0
var _craft
var _pilot: Controller
var _peers := []
var _labels := {}
var _buttons := {}
var _picker: OptionButton
var _roll: LineEdit
var _interval: LineEdit
var _damping: LineEdit
var _locked := true
var _jets := false
var _dirty := false
var _loaded_roll := ""
var _sent := false
var _owner := ""
var _styles := {}
var _warning := ""
var _station := {}


func _label(key: String, rect: Rect2, initial := "", points := 15, color := UI.TEXT, right := false) -> Label:
	var node := UI.text(self, rect, initial, points, color, right)
	if key:
		node.name = key
		_labels[key] = node
	return node


func _button(id: String, rect: Rect2, title: String, fn: Callable, accent := false) -> Button:
	var button := UI.button(self, id, rect, title, fn, accent, 15)
	_buttons[id] = button
	return button


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.DARK)
	for y in [58, 622]:
		draw_line(Vector2(28, y), Vector2(1250, y), UI.EDGE)
	draw_line(Vector2(30, 465), Vector2(278, 465), UI.EDGE)


func _ready() -> void:
	size = Vector2(1280, 724)
	_button("Return", Rect2(26, 16, 105, 34), "‹  Flight", back.emit)
	_label("", Rect2(149, 12, 118, 40), "Attitude", 22)
	_label("Vessel", Rect2(273, 12, 318, 40), "", 17, UI.SEA)
	_label("Owner", Rect2(605, 12, 276, 40), "", 16, UI.TEXT, true)
	_label("Clock", Rect2(895, 12, 226, 40), "", 16, UI.SUB, true)
	_label("TimeMode", Rect2(1127, 12, 120, 40), "", 15, UI.SEA, true)
	_choices()
	_optics()
	telemetry.position = Vector2(886, 68)
	telemetry.size = Vector2(380, 544)
	telemetry.name = "Telemetry"
	add_child(telemetry)
	_time()
	if _craft:
		_load()
		_sync()


func _choices() -> void:
	_label("", Rect2(30, 77, 146, 29), "Point the nose", 17)
	_label("Draft", Rect2(169, 80, 109, 25), "", 13, UI.SUB, true)
	var i := 0
	for mode in MODES:
		var rect := Rect2(30 + (i % 2) * 128, 111 + floori(i / 2.0) * 41, 120, 38)
		var button := _button(mode.capitalize(), rect, MODES[mode], choose.bind(mode))
		button.toggle_mode = true
		button.tooltip_text = GUIDES[mode]
		button.accessibility_description = GUIDES[mode]
		i += 1
	_picker = Fields.picker(self, "Companion", Rect2(30, 284, 248, 36), [], _pick)
	for style in ["normal", "hover", "pressed", "disabled"]:
		var frame := _picker.get_theme_stylebox(style)
		frame.content_margin_left = 12.0
		frame.content_margin_right = 10.0
	_picker.tooltip_text = "Choose a target by launch number"
	_button("RollLock", Rect2(30, 334, 120, 37), "Roll locked", _toggle_roll)
	_roll = Fields.field(self, "RollOffset", Rect2(158, 334, 86, 37), "0", "0")
	_roll.tooltip_text = "Roll from the reference orientation in degrees"
	_roll.text_changed.connect(_roll_changed)
	_label("", Rect2(254, 334, 24, 37), "°", 19, UI.SUB)
	_button("Jets", Rect2(30, 380, 248, 36), "Jet steering   Off", _toggle_jets)
	_label("", Rect2(30, 420, 248, 20), "Lit jets spend fuel. Uneven thrust", 13, UI.SUB)
	_label("", Rect2(30, 440, 248, 20), "can also move the vehicle.", 13, UI.SUB)
	_label("Status", Rect2(30, 471, 248, 28)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("Engage", Rect2(30, 504, 248, 43), "Engage hold", _engage, true)
	_button("Cancel", Rect2(30, 557, 248, 38), "Take manual control", _send.bind("cancel", {}))


func _optics() -> void:
	UI.panel(self, Rect2(304, 68, 572, 544), Color("091b2b"))
	sphere.name = "Sphere"
	sphere.position = Vector2(304, 68)
	sphere.size = Vector2(572, 544)
	add_child(sphere)
	_label("", Rect2(320, 81, 102, 22), "HEADING", 12, UI.SUB)
	_label("Heading", Rect2(320, 101, 100, 34), "", 22)
	_label("", Rect2(766, 81, 94, 22), "NOSE ERROR", 12, UI.SUB, true)
	_label("Angle", Rect2(754, 101, 106, 34), "", 22, UI.SEA, true)
	_label("", Rect2(320, 525, 80, 21), "PITCH", 12, UI.SUB)
	_label("Elevation", Rect2(320, 545, 105, 30), "", 18)
	_label("", Rect2(774, 525, 86, 21), "BANK", 12, UI.SUB, true)
	_label("Bank", Rect2(754, 545, 106, 30), "", 18, UI.TEXT, true)


func _time() -> void:
	_button("Play", Rect2(28, 634, 132, 36), "Play   Space", _play)
	_interval = Fields.field(self, "Interval", Rect2(169, 634, 83, 36), "s", "1")
	_interval.tooltip_text = "Seconds of physical flight"
	_interval.text_submitted.connect(func(_value): _step())
	_label("", Rect2(259, 634, 17, 36), "s", 15, UI.SUB)
	_button("Advance", Rect2(277, 634, 104, 36), "Advance", _step)
	_label("Guide", Rect2(400, 634, 465, 36), "", 14, UI.SUB)
	var hint := _label("Hint", Rect2(28, 677, 843, 44), "", 14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hint.mouse_filter = Control.MOUSE_FILTER_PASS
	_label("", Rect2(902, 634, 105, 36), "Damping", 15, UI.SUB)
	_damping = Fields.field(self, "Damping", Rect2(1002, 634, 75, 36), "%", "100")
	_damping.text_submitted.connect(func(_value): _damp())
	_label("", Rect2(1084, 634, 22, 36), "%", 14)
	_button("Damp", Rect2(1115, 634, 134, 36), "Apply damping", _damp)
	_label("DampingInfo", Rect2(902, 674, 347, 27), "", 14, UI.SUB)


func present(craft, controller: Controller, companions: Array = [], playing := false, issue := "", station := {}) -> void:
	if not craft or craft.state.is_empty():
		return
	var owner := controller.mode if controller else ""
	var changed: bool = craft != _craft or controller != _pilot or owner != _owner
	changed = changed or (_sent and not issue)
	_sent = false
	_owner = owner
	_craft = craft
	_pilot = controller
	_peers = companions.duplicate()
	running = playing
	_warning = issue
	_station = station
	if is_node_ready():
		if changed:
			_load()
		_sync()


func _load() -> void:
	var run := _pilot.snapshot() if _pilot else {}
	_dirty = false
	selected = run.get("mode", "hold")
	target_id = run.get("target_id", 0)
	if target_id == 0 and _peers:
		target_id = _peers[0].id
	_locked = run.get("roll_lock", true)
	_jets = run.get("jets", false)
	_loaded_roll = str(run.get("roll_deg", 0.0))
	_roll.text = _loaded_roll
	var value: float = _craft.state.controls.damping
	_damping.text = str(100.0 * value) if value > 0 else "100"


func _targets():
	var options := []
	var index := -1
	for peer in _peers:
		if peer.id == target_id:
			index = options.size()
		options.append("%02d    /    %s" % [peer.id, peer.name])
	if not options:
		options.append("No other flights")
	var replace: bool = options.size() != _picker.item_count
	if not replace:
		for i in options.size():
			replace = replace or options[i] != _picker.get_item_text(i)
	if replace:
		_picker.clear()
		for label in options:
			_picker.add_item(label)
	_picker.disabled = _peers.is_empty()
	_picker.select(0 if _peers.is_empty() else index)
	if index < 0 and _peers:
		_picker.text = "Choose a flight"
	return _peers[index].craft if index >= 0 else null


func _mode(id: String, on: bool) -> void:
	var button: Button = _buttons[id]
	button.set_pressed_no_signal(on)
	if _styles.get(id) == on:
		return
	_styles[id] = on
	for key in ["normal", "hover", "pressed", "hover_pressed"]:
		var over: bool = key in ["hover", "hover_pressed"]
		var fill := UI.ROW if over else (UI.EDGE if key == "pressed" else Color.TRANSPARENT)
		if on:
			fill = UI.SELECTED.lightened(0.05) if over else UI.SELECTED
		var face := UI.box(fill, 4)
		if on:
			face.border_width_left = 4
			face.border_color = UI.LIME
		face.content_margin_left = 4
		face.content_margin_right = 4
		button.add_theme_stylebox_override(key, face)
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, UI.LIME if on else UI.TEXT)


func _authority() -> void:
	# A controller can be armed with no present torque. Keep the range's
	# permissions while placing the physical limitation beside the action.
	var unavailable: bool = reading.status in ["No steering authority", "Heading unavailable"]
	var caution: bool = unavailable or reading.saturated or reading.limited
	_labels.Status.text = reading.status
	_labels.Status.add_theme_color_override("font_color", UI.SUN if caution else UI.TEXT)
	if _styles.get("Engage") != unavailable:
		_styles.Engage = unavailable
		UI.paint(_buttons.Engage, UI.EDGE if unavailable else UI.PRIMARY, UI.TEXT if unavailable else UI.DARK)


func _paint(id: String, on: bool) -> void:
	if _styles.get(id) != on:
		UI.paint(_buttons[id], Color("1f5055") if on else UI.EDGE, UI.SEA if on else UI.TEXT)
		_styles[id] = on


func _options() -> Dictionary:
	var text := _roll.text.strip_edges()
	if _locked and (not text.is_valid_float() or not is_finite(text.to_float())):
		return {}
	var values := {"roll_deg": text.to_float() if _locked else 0.0, "roll_lock": _locked, "jets": _jets}
	if selected == "target":
		values.target_id = target_id
	return values


func _message(note: String, color := UI.TEXT) -> void:
	_labels.Hint.text = note
	_labels.Hint.tooltip_text = note
	_labels.Hint.add_theme_color_override("font_color", color)


func _sync() -> void:
	var target = _targets()
	var live := _pilot != null and _pilot.active()
	var s: Dictionary = _craft.state
	var actual := _pilot.view(_craft, target) if live else {}
	var preview := _dirty or not live
	var issue := _warning
	if not issue and _pilot and not _dirty and _pilot.status == "Released":
		issue = _pilot.reason
	if preview:
		var trial := Controller.new()
		var options := _options()
		var valid := false
		if not options:
			issue = "Enter a finite roll angle in degrees."
		elif selected == "target" and not target:
			issue = "Choose another flight to use target tracking."
		else:
			valid = trial.engage(_craft, selected, options, target)
			if not valid:
				issue = trial.reason
		reading = trial.view(_craft, target)
		if not valid:
			reading.status = "Heading unavailable"
	else:
		reading = actual
	sphere.present(s, reading)
	telemetry.present(reading, actual.get("used_kg", 0.0))
	for key in MODES:
		_mode(key.capitalize(), selected == key)
	_authority()
	_paint("RollLock", _locked)
	_paint("Jets", _jets)
	_buttons.RollLock.text = "Roll locked" if _locked else "Free roll"
	_roll.editable = _locked
	_buttons.Jets.text = "Jet steering   On" if _jets else "Jet steering   Off"
	_buttons.Engage.text = ("Apply " if live else "Engage ") + str(MODES[selected]).to_lower()
	var enabled := _pilot != null and bool(_station.get("can_steer", true))
	_buttons.Engage.disabled = not enabled
	_buttons.Cancel.disabled = not live
	_buttons.Damp.disabled = not enabled
	_buttons.Play.text = "Pause   Space" if running else "Play   Space"
	_labels.Vessel.text = s.name
	_labels.Vessel.tooltip_text = s.name
	_labels.Owner.text = "Steering    /    " + MODES[_owner] if live else ("Manual control" if _pilot else "Detached body")
	if not live and _pilot and _station:
		_labels.Owner.text = _station.label
	_labels.Owner.tooltip_text = _labels.Owner.text
	_labels.Clock.text = "T+ %s.%02d" % [UI.clock(s.elapsed_s), floori(100.0 * fposmod(s.elapsed_s, 1.0))]
	_labels.TimeMode.text = "Running" if running else "Paused"
	_labels.Draft.text = "PREVIEW" if preview else "ACTIVE"
	_labels.Draft.add_theme_color_override("font_color", UI.SUN if preview else UI.SEA)
	_labels.Heading.text = sphere.heading
	_labels.Angle.text = "%.2f°" % reading.pointing_deg if reading.goal_q else "—"
	_labels.Elevation.text = "%+.1f°" % sphere.pitch
	_labels.Bank.text = "%+.1f°" % sphere.bank if sphere.heading != "—" else "—"
	_labels.Guide.text = GUIDES[selected]
	_labels.DampingInfo.text = "Applying damping returns to manual." if live else "Current damping    /    %.1f%%" % (s.controls.damping * 100.0)
	if not _pilot:
		_message("Inspecting separated hardware. Select its primary to issue steering commands.", UI.SUN)
	elif issue:
		_message(issue, UI.SUN)
	elif _station.get("id") == "locked":
		_message("Release the joint in Flights before steering this vehicle independently.", UI.SUN)
	elif not live and _station.get("assisted", false):
		_message("Engaging a heading or applying damping replaces the current steering controller.", UI.SUN)
	elif reading.reason:
		_message(reading.reason, UI.SUN)
	elif reading.notices:
		_message("   •   ".join(reading.notices), UI.SUN)
	elif preview:
		_message("Preview only. The current controls stay in effect until you engage.")
	elif selected == "target":
		_message("Following flight %02d. Steering follows the moving sightline." % target_id, UI.SEA)
	else:
		_message("Pilot active. Slip shows desired rotation minus actual rotation.", UI.SEA)
	_buttons.Engage.accessibility_description = _labels.Status.text + ". " + _labels.Hint.text


func choose(mode: String) -> void:
	if not MODES.has(mode):
		return
	selected = mode
	_edit()


func _pick(index: int) -> void:
	if index >= 0 and index < _peers.size():
		target_id = _peers[index].id
		choose("target")


func _toggle_roll() -> void:
	_locked = not _locked
	_edit()


func _roll_changed(_value: String) -> void:
	# A queued LineEdit signal may arrive after an accepted command has
	# already synchronized this frame. Keep the actual pilot in view.
	if _dirty or _roll.text != _loaded_roll:
		_edit()


func _toggle_jets() -> void:
	_jets = not _jets
	_edit()


func _edit() -> void:
	_dirty = true
	_warning = ""
	_sync()


func _send(action: String, args: Dictionary) -> void:
	_sent = true
	command_requested.emit(action, args)


func _engage() -> void:
	var args := _options()
	if not args or reading.goal_q.is_empty():
		_sync()
		return
	args.mode = selected
	_send("engage", args)


func _damp() -> void:
	var text := _damping.text.strip_edges()
	var value := text.to_float()
	if not text.is_valid_float() or not is_finite(value) or value < 0.0 or value > 100.0:
		_message("Enter damping as a percentage of actuator input, from 0 to 100.", UI.SUN)
		return
	_send("damping", {"value": value / 100.0})


func _play() -> void:
	play_requested.emit(not running)


func _step() -> void:
	var seconds := Decimal.read(_interval.text)
	if not is_finite(seconds) or seconds < 0.0:
		_message("Enter a nonnegative flight time in seconds.", UI.SUN)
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
		KEY_ESCAPE, KEY_T:
			back.emit()
		KEY_SPACE:
			_play()
		_:
			return
	get_viewport().set_input_as_handled()
