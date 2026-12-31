extends "res://client/load_paths/panel.gd"
## Adapter between a read-only instrument and the same commands as the
## exterior pilot. Recording is per piece and survives a change of view.
const Decimal = preload("res://client/controls/decimal.gd")
const Loads = preload("res://core/load_paths/loads.gd")
signal advance(seconds: float)
signal play_requested(enabled: bool)
var _deck
var _source_body
var _readings: Label
var _watching := false
var _step_issue: Label
var _notice_width: float


func connect_range(host: Control) -> void:
	_deck = host
	$Back.text = "‹  Flight"
	$Instructions.hide()
	UI.button(self, "Watch", Rect2(30, 656, 163, 39), "Record loads", _watch, false, 15)
	$Watch.tooltip_text = "Transient sampling follows this piece until stopped. Loading a save resets it."
	_readings = UI.text(self, Rect2(205, 656, 208, 39), "", 14, UI.SUB)
	UI.button(self, "Full", Rect2(419, 656, 99, 39), "Full", _deck.command.bind("throttle", 1.0), false, 15)
	UI.button(self, "Cut", Rect2(526, 656, 87, 39), "Cut", _deck.command.bind("cut", 0.0), false, 15)
	UI.button(self, "Stage", Rect2(621, 656, 110, 39), "Stage", _deck.command.bind("stage", 0.0), false, 15)
	$Stage.tooltip_text = "Fire the next stage on the active flight."
	UI.button(self, "Play", Rect2(777, 656, 116, 39), "Play   1×", _play, false, 15)
	UI.text(self, Rect2(913, 656, 81, 39), "Step  ·  s", 14, UI.SUB)
	var entry := Fields.field(self, "Interval", Rect2(987, 656, 111, 39), "seconds", "1")
	entry.accessibility_name = "Step in seconds"
	entry.text_submitted.connect(func(_value): entry.release_focus())
	UI.button(self, "Advance", Rect2(1106, 656, 142, 39), "Advance", _step, true, 15)
	_notice_width = _notice.size.x
	_step_issue = UI.text(self, Rect2(1028, 617, 220, 31), "Enter 0 or more seconds", 14, UI.SUN, true)
	_step_issue.hide()
	entry.text_changed.connect(_edit_step)
	visibility_changed.connect(_close)


func _close() -> void:
	if not is_visible_in_tree():
		_source_body = null


func _watch() -> void:
	Loads.watch(_source_body, not Loads.watching(_source_body))
	sync_flight()


func _play() -> void:
	play_requested.emit(_deck.rate == 0.0 and not _deck.busy())


func _invalid_step(seconds: float) -> bool:
	return not is_finite(seconds) or seconds < 0.0


func _edit_step(value: String) -> void:
	if _step_issue.visible and not _invalid_step(Decimal.read(value)):
		_step_feedback(false)


# Instrument refreshes own the general note. Keep a rejection with its field.
func _step_feedback(rejected: bool) -> void:
	_step_issue.visible = rejected
	_notice.size.x = _step_issue.position.x - _notice.position.x - 12 if rejected else _notice_width
	var detail := "Enter a finite number of seconds, 0 or more." if rejected else ""
	$Interval.tooltip_text = detail
	$Interval.accessibility_description = detail
	$Advance.accessibility_description = detail


func _step() -> void:
	var seconds := Decimal.read($Interval.text)
	var rejected := _invalid_step(seconds)
	_step_feedback(rejected)
	if rejected:
		return
	advance.emit(seconds)


func sync_flight(issue := "") -> void:
	var line = _deck.session.line
	var body = line.active()
	var changed: bool = _source_body != body
	_source_body = body
	var s: Dictionary = body.state
	var title := "%s    /    T+%.3f s" % [s.name, s.elapsed_s]
	show_sample(Loads.view(body), title, s.bay == "horizontal", 0, changed)
	if changed or _watching != Loads.watching(body):
		_watching = Loads.watching(body)
		$Watch.text = "Stop recording" if _watching else "Record loads"
		UI.paint($Watch, Color("17494b") if _watching else UI.SEA, UI.SEA if _watching else UI.DARK)
	_readings.text = "%s    /    %d%%" % [Reading.units(s.thrust_n, "N"), roundi(s.controls.throttle * 100)]
	$Play.text = "Pause" if _deck.rate > 0.0 or _deck.busy() else "Play   1×"
	if issue:
		_notice.text = issue
		_notice.add_theme_color_override("font_color", UI.SUN)


func keyboard(event: InputEventKey) -> void:
	if not event.pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		if event.keycode not in [KEY_ESCAPE, KEY_ENTER]:
			return
		focus.release_focus()
	elif event.keycode == KEY_ESCAPE:
		back.emit()
	elif event.keycode == KEY_SPACE:
		_play()
	else:
		return
	get_viewport().set_input_as_handled()
