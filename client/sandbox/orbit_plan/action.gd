extends Button
## Optional handoff from the expanded coast plot to the range's existing desk.
## Chart owns the pin, the planner owns unapplied edits and the queue owns burns.
const UI = preload("res://client/program/palette.gd")
const Caption = preload("res://client/controls/caption.gd")
const Schedule = preload("res://core/maneuvers/schedule.gd")
var _view
var _deck
var _coast
var _sample: Dictionary
var _expired := false
var _mouse_pin: Dictionary
var _desk_source := []
var _reset_text := []


func mount(orbital_view: Control, deck: Control, area: Rect2) -> void:
	if _deck:
		return
	_view = orbital_view
	_deck = deck
	name = "PlanBurn"
	text = "Plan burn"
	accessibility_name = text
	position = area.position
	size = area.size
	add_theme_font_size_override("font_size", 15)
	UI.paint(self, _view.MINT, UI.DARK)
	var ring := UI.box(Color.TRANSPARENT, 8, UI.DARK)
	ring.set_border_width_all(2)
	add_theme_stylebox_override("focus", ring)
	# Keep the click bound to its original pin through the release signal.
	# A release outside also ends the gesture without emitting pressed.
	button_down.connect(func(): _mouse_pin = _deck.chart.probe)
	button_up.connect(func(): _mouse_pin = {}, CONNECT_DEFERRED)
	# Observe a new selection before the deck can advance the flight.
	process_physics_priority = deck.process_physics_priority - 1
	pressed.connect(_request)
	_view.add_child(self)
	refresh()


func _process(_delta: float) -> void:
	if _deck.pages.current and _deck.pages.current.name == "Planner":
		_remember_reset(_deck.pages.current)
	elif is_visible_in_tree():
		refresh()


func _physics_process(_delta: float) -> void:
	# The first pin may land on a moving path between idle frames.
	if _deck.chart.pinned or _coast:
		_observe(_deck.chart)


func _input(event: InputEvent) -> void:
	# A second input can open Burns or advance time before the next draw.
	if event.is_pressed() and not event.is_echo() and _deck.chart.is_visible_in_tree():
		_observe(_deck.chart)
	# A standalone host may already have consumed this edge. Otherwise a
	# focused button must get it before Deck treats Enter as Stage.
	if not has_focus() or not is_visible_in_tree() or _deck.get_node("Report").visible:
		return
	if event is InputEventKey and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed:
			return
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		get_viewport().set_input_as_handled()
	else:
		return
	if event.is_pressed() and not event.is_echo() and not disabled:
		pressed.emit()


func _observe(chart) -> void:
	# Chart carries a relative delay across a moving clock. That new
	# forecast is not a fresh choice by the pilot, even after pausing.
	if not chart.pinned:
		_expired = false
	elif _coast and _coast != chart.coast:
		_expired = true
	elif not is_same(_sample, chart.probe):
		_expired = false
	_coast = chart.coast if chart.pinned else null
	_sample = chart.probe


func _remember_reset(planner) -> void:
	# Controls.reset runs only on a new desk source. Keep its initial strings
	# even when the clock advances or Horizon edits change the live span.
	var source := [planner.ship, planner.queue]
	if _desk_source == source or planner.reading.is_empty():
		return
	_desk_source = source
	_reset_text = [String.num(planner.reading.now_s + 60.0, 12),
		String.num(planner.span_s * 0.5, 12), String.num(planner.span_s, 12)]


func _pending(planner, ship, queue, row: Dictionary) -> bool:
	if not planner:
		return false
	if planner.solution or planner.working() or planner.ui.read_edit().is_empty():
		return true
	if planner.ship != ship or planner.queue != queue:
		_remember_reset(planner)
		var fields: Dictionary = planner.ui.fields
		if [fields.Depart.text, fields.Duration.text, fields.Horizon.text] != _reset_text:
			return true
	# Opening the same untouched draft twice must not reset the editor.
	if planner.dirty:
		return planner.ship != ship or planner.queue != queue or planner.editing != row \
			or planner.reading.nodes != queue.snapshot().nodes
	return planner.has_burn_edit()


func _edit_hint(planner, line) -> String:
	if planner.ship == line.active() and planner.queue == line.burns():
		if planner.reading.nodes != planner.queue.snapshot().nodes:
			return "The burn queue changed. Open Burns (N) to review your entries."
		return "An edit is pending. Open Burns (N) to review it."
	for flight in line.flights:
		if flight.burns == planner.queue and flight.bodies[0] == planner.ship:
			return "Return to flight %02d (%s) before opening Burns (N) to review the edit." % \
				[flight.id, Caption.single_line(planner.ship.state.name)]
	return "The original flight is unavailable. Opening Burns (N) here will discard the pending edit."


func _reason() -> String:
	var chart = _deck.chart
	_observe(chart)
	if not _view.active or not is_visible_in_tree() or _deck.pages.current or _deck.get_node("Report").visible:
		return "Return to the map to plan a burn."
	if not chart.coast or not chart.pinned or not _sample or chart._drag != MOUSE_BUTTON_NONE:
		return "Pin a future point on the path or time ruler."
	if _deck.rate != 0.0 or _deck.busy():
		return "Pause the flight before planning."
	var line = _deck.session.line
	var ship = line.active()
	var queue = line.burns()
	if not ship or not queue or ship != chart._ship:
		return "Select the primary vehicle and pin its path."
	# A draft belongs to the editor. Opening it leaves the current pilot
	# and schedule alone, but opening a page releases held steering keys.
	if _deck._held:
		return "Finish the current flight command before planning."
	var delay: float = _sample.time_s
	var epoch: float = _coast.epoch_s + delay
	var state: Dictionary = ship.state
	if _expired or _coast.epoch_s != state.tick / float(state.hz) or not is_finite(delay) \
			or delay <= 0.0 or delay > chart.end_s or epoch <= state.elapsed_s:
		return "Choose a fresh pin ahead of the flight clock."
	var row := {"id":"draft", "epoch_s":epoch, "forward_mps":0.0, "outward_mps":0.0, "normal_mps":0.0}
	if not Schedule.valid(row, state.hz, true):
		return "This pin is outside the flight clock."
	var planner = _deck.get_node_or_null("Planner")
	if _pending(planner, ship, queue, row):
		return _edit_hint(planner, line)
	return ""


func refresh() -> void:
	var reason := _reason()
	disabled = not reason.is_empty()
	mouse_default_cursor_shape = CURSOR_ARROW if disabled else CURSOR_POINTING_HAND
	if not disabled:
		var epoch: float = _coast.epoch_s + _sample.time_s
		var label := String.num(epoch, 3)
		if label.to_float() == 0.0:
			label = String.num_scientific(epoch)
		reason = "Open an unsaved draft at T+%s s. No burn is added or armed." % label
	tooltip_text = reason
	accessibility_description = reason


func _request() -> void:
	# Recheck the live flight on activation, including a delayed mouse up.
	var down := _mouse_pin
	_mouse_pin = {}
	refresh()
	if disabled or (down and not is_same(down, _sample)):
		return
	var epoch: float = _coast.epoch_s + _sample.time_s
	var planner = _deck.open_planner()
	if not planner:
		return
	if planner.dirty:
		planner.ui.tab("Burn")
	else:
		planner.new_burn(epoch)
		# The desk's fixed decimal places can round a pin when Add burn
		# reads the field back. Preserve the original value on re-entry.
		if planner.ui.number("Epoch") != epoch:
			planner.ui.fields.Epoch.text = String.num_scientific(epoch)
