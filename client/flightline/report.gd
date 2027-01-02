extends Control
const UI = preload("res://client/program/palette.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Mixtures := preload("res://client/flightline/mixtures.gd")
const Readings = preload("res://core/flightline/readings.gd")
const Controls = preload("res://client/flightline/report_controls.gd")
signal choose(index: int, piece: int)
signal analyze(enabled: bool)
signal edit
signal retire
signal structure(id: int)
signal docking(page: String)
signal confirm_held(device: int)
var _mixtures := Mixtures.new()
var _line
var _tabs := ""
var _page := 0
var _focus := 0
var _choices := []
var _rows := []
var _navigation := []
var _held := {}
var _cells := []
var _history: RichTextLabel
var _heading: Label
var _info: Label
var _label: Label
var _page_label: Label
var _confirmation := false
var _opener: Button


# An idle pad can supply contact impulses without a touchdown. Each
# detached stage shares the log but has its own contact history.
static func supported_return(body: Dictionary, events: Array, piece: int) -> bool:
	return (body.secured or body.contact_count > 0) and events.any(
		func(event): return event.body == piece and event.kind == "Touchdown")


static func phase(body: Dictionary, returned: bool) -> String:
	return "on surface" if returned and not body.secured else body.phase


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var curtain := ColorRect.new()
	curtain.color = Color("030918ac")
	curtain.size = size
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(curtain)
	UI.panel(self, Rect2(130, 116, 1020, 612), UI.PANEL)
	_heading = UI.text(self, Rect2(157, 137, 483, 40), "", 25)
	UI.button(self, "Loads", Rect2(662, 135, 161, 40), "Heat and loads", _tab.bind("sensors"), false, 15)
	UI.button(self, "Propellants", Rect2(831, 135, 155, 40), "Propellants", _tab.bind("propellants"), false, 15)
	UI.button(self, "Structure", Rect2(479, 135, 174, 40), "Load paths", _trace, false, 15)
	UI.button(self, "Rehearse", Rect2(479, 135, 174, 40), "Practice docking", _pair.bind("practice"), false, 15)
	UI.button(self, "Live", Rect2(662, 135, 141, 40), "Pair flights", _pair.bind("live"), false, 15)
	UI.button(self, "Resume", Rect2(812, 135, 181, 40), "Open docking", _pair.bind("resume"), true, 15)
	UI.button(self, "Close", Rect2(1002, 135, 120, 40), "Close   Esc", hide, false, 15)
	for i in 8:
		_rows.append(UI.button(self, "Focus%d" % i, Rect2(157, 193 + i * 49, 399, 41),
			"", _pick.bind(i), false, 15))
	UI.button(self, "PageUp", Rect2(157, 592, 92, 40), "Previous", _move.bind(-1), false, 14)
	UI.button(self, "PageDown", Rect2(464, 592, 92, 40), "Next", _move.bind(1), false, 14)
	_page_label = UI.text(self, Rect2(251, 592, 210, 40), "", 14, UI.SUB)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.panel(self, Rect2(579, 193, 543, 439), UI.DARK)
	_mixtures.name = "Mixtures"
	_mixtures.position = Vector2(598, 210)
	_mixtures.size = Vector2(504, 402)
	add_child(_mixtures)
	_label = UI.text(self, Rect2(599, 205, 506, 33), "", 18, UI.SEA)
	_history = RichTextLabel.new()
	_history.position = Vector2(599, 251)
	_history.size = Vector2(501, 361)
	_history.add_theme_font_size_override("normal_font_size", 15)
	_history.add_theme_constant_override("line_separation", 6)
	_history.selection_enabled = true
	_history.focus_mode = FOCUS_ALL
	_history.accessibility_name = "Flight events"
	_history.add_theme_stylebox_override("focus", Controls.ring())
	add_child(_history)
	for i in 10:
		var y := 250 + i * 36
		_cells.append([UI.text(self, Rect2(599, y, 246, 30), "", 15, UI.SUB),
			UI.text(self, Rect2(830, y, 272, 30), "", 16, UI.TEXT, true)])
	_info = UI.text(self, Rect2(157, 646, 445, 60), "", 14, UI.SUB)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.button(self, "End", Rect2(157, 654, 196, 44), "End approach", _pair.bind("end"), false, 15)
	UI.button(self, "Activate", Rect2(364, 654, 192, 44), "Activate jets", _pair.bind("activate"), false, 15)
	UI.button(self, "Analyze", Rect2(842, 654, 279, 44), "Record sensors", _measure, true, 16)
	UI.button(self, "Duplicate", Rect2(620, 654, 235, 44), "Copy to assembly bay", edit.emit, true, 16)
	UI.button(self, "Retire", Rect2(868, 654, 253, 44), "Retire this launch", _retire, false, 15)
	$Rehearse.tooltip_text = "Preview two new orbital flights from the sample kit or your own plans."
	$Live.tooltip_text = "Choose two existing launches at their actual positions."
	$End.tooltip_text = "Hand both vehicles back to independent flight. Both stay on the range."
	$Activate.tooltip_text = "Open the chaser's enabled attitude jets for manual docking."
	_navigation = [$Loads, $Propellants, $Structure, $Close, $PageUp, $PageDown] + _rows
	for button in _navigation:
		Controls.quiet(button, button in _rows)
		Controls.navigation(button)
	for button in [$Rehearse, $Live]:
		Controls.quiet(button)
	_mixtures.view_changed.connect(_routes)
	Input.joy_connection_changed.connect(_pad_connection)
	visibility_changed.connect(_on_visibility)
	hide()


func _on_visibility() -> void:
	set_process_input(is_visible_in_tree())
	if is_visible_in_tree():
		return
	_held.clear()
	if is_instance_valid(_opener) and _opener.is_visible_in_tree() and not _opener.disabled:
		_opener.grab_focus()
	_opener = null


func _pad_connection(device: int, connected: bool) -> void:
	if not connected:
		_held.erase(device)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_held.clear()


func _input(event: InputEvent) -> void:
	# Save and other header clicks can move focus outside this modal.
	# Re-enter on the next navigation event, leaving shortcuts, activation
	# and the report's own native focus traversal to their normal owners.
	if not is_visible_in_tree():
		return
	var owner := get_viewport().gui_get_focus_owner()
	# The raw A fallback acts on press. Moving to another row or action
	# while holding A should not turn a repeat into a new selection.
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		if not event.pressed:
			_held.erase(event.device)
		elif _held.has(event.device):
			get_viewport().set_input_as_handled()
			return
		elif owner in _navigation and owner.is_visible_in_tree() and not owner.disabled \
				and not event.is_action_pressed("ui_accept"):
			_held[event.device] = true
			# Restore or Escape can return to flight before this pad releases A.
			confirm_held.emit(event.device)
	if owner and is_ancestor_of(owner):
		return
	if event.is_action_pressed("ui_focus_prev", true, true) or event.is_action_pressed("ui_left") \
			or event.is_action_pressed("ui_up"):
		$Close.grab_focus()
	elif event.is_action_pressed("ui_focus_next", true, true) or event.is_action_pressed("ui_right") \
			or event.is_action_pressed("ui_down"):
		_focus_tab()
	else:
		return
	get_viewport().set_input_as_handled()


func _focus_tab() -> void:
	if _tabs == "flights":
		var slot := _focus - _page
		_rows[slot if slot >= 0 and slot < _rows.size() else 0].grab_focus()
	else:
		($Propellants if _tabs == "propellants" else $Loads).grab_focus()


func _routes() -> void:
	if not is_visible_in_tree():
		return
	var header := [$Loads, $Propellants, $Structure, $Rehearse, $Live, $Resume]
	var items := header + _rows
	items.append_array([$PageUp, $PageDown, _history])
	for id in ["Vacuum", "Stores", "StageFuels"]:
		var action := _mixtures.get_node_or_null(id)
		if action:
			items.append(action)
	items.append_array([$Analyze, $End, $Activate, $Duplicate, $Retire, $Close])
	var stops := items.filter(func(node): return node.is_visible_in_tree() and not (
		node is BaseButton and node.disabled))
	for i in stops.size():
		var item: Control = stops[i]
		item.focus_previous = item.get_path_to(stops[i-1])
		item.focus_next = item.get_path_to(stops[(i+1) % stops.size()])
		# The stage card already has explicit directions across the two columns.
		if item.get_parent() != _mixtures:
			item.focus_neighbor_left = item.focus_previous
			item.focus_neighbor_top = item.focus_previous
			item.focus_neighbor_right = item.focus_next
			item.focus_neighbor_bottom = item.focus_next
	if _tabs in ["sensors", "propellants"]:
		# Left and Right wrap within the visible instrument header. Close
		# stays last in the full Tab and vertical order above.
		header.append($Close)
		header = header.filter(func(button): return button in stops)
		header.sort_custom(func(a, b): return a.position.x < b.position.x)
		for i in header.size():
			var button: Button = header[i]
			button.focus_neighbor_left = button.get_path_to(header[i-1])
			button.focus_neighbor_right = button.get_path_to(header[(i+1) % header.size()])


func _tab(id: String) -> void:
	present(_line, id)


func present(line, tab: String) -> void:
	if not visible:
		_opener = get_parent().get_node_or_null("Flights" if tab == "flights" else "Measure") as Button
	_line = line
	_tabs = tab
	_confirmation = false
	_focus = 0
	_choices.clear()
	var s: Dictionary = line.active().state
	if tab == "flights":
		for f in line.flights.size():
			var flight = line.flights[f]
			for i in flight.bodies.size():
				var body: Dictionary = flight.bodies[i].state
				if f == line.selected and i == line.focus:
					_focus = _choices.size()
				var part := "Primary" if i == 0 else "Stage %d" % i
				var pair = line.berthing(flight.id) if i == 0 else null
				if pair:
					part = "Chaser" if flight.bodies[0] == pair.primary else "Receiver"
				var status := phase(body, not body.secured and supported_return(body, flight.events, i))
				# Keep the vehicle identity and phase ahead of a long design name.
				_choices.append({"label": "%02d  ·  %s  /  %s    •    %s" % [flight.id, part, status, body.name],
					"flight": f, "body": i})
	elif tab == "propellants":
		_choices = _mixtures.choices(line.active())
	else:
		for part in s.parts:
			var title: String = Catalog.get_part(part.part_id).name
			_choices.append({"label": "#%d    %s" % [part.id, title]})
	_page = floori(_focus / float(_rows.size())) * _rows.size()
	refresh()
	if not visible:
		show()
		_routes()
	_focus_tab()


func _pick(slot: int) -> void:
	if _tabs == "flights":
		var selected: Dictionary = _choices[_page + slot]
		hide()
		choose.emit(selected.flight, selected.body)
	else:
		_focus = _page + slot
		refresh()


func _move(signum: int) -> void:
	_page += signum * _rows.size()
	refresh()
	_rows[0].grab_focus()


func _pair(page: String) -> void:
	hide()
	docking.emit(page)


func _trace() -> void:
	var part: int = _line.active().state.parts[_focus].id
	hide()
	structure.emit(part)


func _measure() -> void:
	analyze.emit(not _line.active().state.analysis.enabled)
	refresh()


func _retire() -> void:
	if _confirmation:
		hide()
		retire.emit()
	else:
		_confirmation = true
		$End.hide()
		$Activate.hide()
		_info.show()
		$Retire.text = "Confirm retirement"
		UI.paint($Retire, UI.RED, UI.DARK)
		_info.text = "This removes the launch and all its stages from the range. Named designs remain in the library."
		_routes()


func refresh() -> void:
	var history := _tabs == "flights"
	var session = _line.berthing() if history else null
	var current: Dictionary = session.view() if session else {}
	$Rehearse.visible = history
	$Live.visible = history
	$Resume.visible = session != null
	$End.visible = session != null and not current.locked
	$Activate.visible = $End.visible and current.jet_count == 0
	_info.visible = not $End.visible
	$Structure.visible = _tabs == "sensors"
	_heading.size.x = 310 if history or $Structure.visible else 483
	_heading.text = "Flight history" if history else "Hardware instruments"
	var feeds := _tabs == "propellants"
	$Loads.visible = not history
	$Propellants.visible = not history
	Controls.select($Loads, not feeds and not history)
	Controls.select($Propellants, feeds)
	_mixtures.visible = feeds
	_label.visible = not feeds
	_history.visible = history
	$Analyze.visible = not history and not feeds
	$Duplicate.visible = history
	$Retire.visible = history
	$Retire.disabled = history and session != null and current.locked
	$Retire.text = "Release before retirement" if $Retire.disabled else "Retire this launch"
	UI.paint($Retire)
	_confirmation = false
	for i in _rows.size():
		var button: Button = _rows[i]
		var n := i + _page
		button.visible = n < _choices.size()
		if button.visible:
			button.text = _choices[n].label
			button.tooltip_text = button.text
			button.accessibility_name = button.text
			Controls.select(button, _focus == n, true)
	for pair in _cells:
		for label in pair:
			label.visible = not history and not feeds
	_page_label.visible = _choices.size() > _rows.size()
	$PageUp.visible = _page_label.visible
	$PageDown.visible = _page_label.visible
	$PageUp.disabled = _page == 0
	$PageDown.disabled = _page + _rows.size() >= _choices.size()
	_page_label.text = "%d – %d   /   %d" % [_page + 1, mini(_page + _rows.size(), _choices.size()),_choices.size()]
	_info.size.x = 958 if feeds else 445
	if history:
		_log()
	elif feeds:
		_mixtures.present(_choices[_focus].id)
		_info.text = "Select a motor to inspect connected tanks. The total includes isolated tanks and sealed packs."
	else:
		_sensors()
	_routes()


func _log() -> void:
	var flight = _line.current()
	var events := PackedStringArray()
	for i in range(flight.events.size() - 1, -1, -1):
		var event: Dictionary = flight.events[i]
		var who: String = "Primary" if event.body == 0 else "Stage %d" % event.body
		events.append("T+ %.3f s     /     %s      %s" % [event.time, who, event.kind])
	_label.text = "%s     /     Launch %d" % [flight.blueprint.name, flight.id]
	_history.text = "\n".join(events)
	_info.text = "Select a vehicle to follow it. Every stage shares the test range clock. The latest events appear first."
	if _line.berthing():
		_info.text = "Docking joint locked. Open docking to release the two vehicles before flying them independently."


func _sensors() -> void:
	var craft = _line.active()
	var info := Readings.inspect(craft, _focus)
	var t: Dictionary = info.measurements
	_label.text = _choices[_focus].label
	$Analyze.text = "Stop recording" if craft.state.analysis.enabled else "Record thermal and load data"
	_info.text = "The sensors record temperature, joint loads and impacts from the time they are switched on."
	var measurements := [["Propellant", "%.2f kg" % info.fuel_kg], ["Engine spool", "%.1f %%" % (info.spool * 100)],
		["Temperature", "temperature_k", "K"], ["Maximum temperature", "peak_temperature_k", "K"],
		["Heat flux", "heat_flux_w_m2", "W/m²"], ["Load", "load_n", "N"],
		["Maximum load", "peak_load_n", "N"], ["Peak stress", "peak_stress_pa", "Pa"],
		["Bending moment", "bending_nm", "N·m"], ["Impact impulse", "impact_ns", "N·s"]]
	for i in measurements.size():
		var metric: Array = measurements[i]
		_cells[i][0].text = metric[0]
		var copy: String = metric[1]
		if metric.size() > 2:
			copy = "%.2f %s" % [t[metric[1]],metric[2]] if t.has(metric[1]) else "—"
		_cells[i][1].text = copy
