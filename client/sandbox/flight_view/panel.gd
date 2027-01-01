extends Control
## Shared readouts remain live in map view. Actions go through the existing
## flight desk, including its guide target, command checks and clock.
const UI = preload("res://client/program/palette.gd")
const Caption = preload("res://client/controls/caption.gd")
const Guidance = preload("res://client/controls/guidance.gd")
const Dial = preload("res://client/sandbox/pilot_dial/dial.gd")
const Rail = preload("res://client/sandbox/flight_view/rail.gd")
const CASE := Color("202b33f7")
const KEY := Color("35434d")
const MINT := Color("8cf1c7")
const AMBER := Color("ffca60")
const PAPER := Color("fff4d6")
const SUB := Color("bccad2")
const INK := Color("0d1c20")
const RATES := [0, 1, 5, 25]
const FULL_HELP := "Full throttle   Z"
const CUT_HELP := "Set throttle to zero   X\nLit solid motors keep burning."
var _deck
var _power
var _buttons: Array[Button] = []
var _commands: Array[Control] = []
var _shown: Dictionary[Control, bool] = {}
var _selected_ring: StyleBoxFlat
var _idle_ring: StyleBoxFlat
var _active := false
var _plane := false
var _guide_stamp := []
var _power_note := ""
var _stage_tip_stamp := []
var _pressed_stage := -1
var _notice_started := -2
var _last_view := -1


func build(deck: Control, toggle: Callable) -> void:
	_deck = deck
	_power = deck.get_node("Power")
	_layer("Top")
	_layer("Exterior")
	_clock()
	_top(toggle)
	_controls()
	for action in [$Exterior/Full, $Exterior/Cut, $Exterior/Stage, $Top/Cut]:
		action.theme = _power.theme
		action.child_entered_tree.connect(_tip_child)
	var note := _text(self, "Notice", Rect2(340, 65, 600, 36), 15, AMBER)
	note.add_theme_stylebox_override("normal", UI.box(INK))
	note.mouse_filter = MOUSE_FILTER_PASS
	note.hide()
	var watch := _text(self, "Watch", Rect2(419, 63, 442, 32), 15, MINT)
	watch.add_theme_stylebox_override("normal", UI.box(CASE))
	watch.hide()


func _layer(id: String) -> void:
	var group := Control.new()
	group.name = id
	group.mouse_filter = MOUSE_FILTER_IGNORE
	group.size = size
	add_child(group)


func _case(parent: Control, rect: Rect2, fill := CASE, line := Color("61737f")) -> void:
	var panel := UI.panel(parent, rect)
	var face := UI.box(fill, 10, line)
	face.shadow_color = Color("08131966")
	face.shadow_offset = Vector2(0, 2)
	face.shadow_size = 2
	panel.add_theme_stylebox_override("panel", face)


func _text(parent: Control, id: String, rect: Rect2, points: int, tint: Color,
		copy := "", align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := UI.text(parent, rect, copy, points, tint)
	label.name = id
	label.horizontal_alignment = align
	return label


func _button(parent: Control, id: String, rect: Rect2, title: String, tip: String,
		action: Callable, fill := KEY, points := 15) -> Button:
	var b := UI.button(parent, id, rect, title, _activate.bind(parent, id, action), false, points)
	var bright := fill.get_luminance() > 0.45
	UI.paint(b, fill, INK if bright else PAPER)
	b.add_theme_stylebox_override("focus", _selected_ring if bright else _idle_ring)
	b.tooltip_text = tip
	b.accessibility_description = tip
	b.gui_input.connect(_release_pointer.bind(b))
	_commands.append(b)
	return b


func _activate(group: Control, id: String, action: Callable) -> void:
	# Godot can emit pressed while releasing a hidden button's mouse grab.
	var button: Button = group.get_node(id)
	if button.is_visible_in_tree() and not button.disabled:
		action.call()


func _release_pointer(event: InputEvent, button: Button) -> void:
	# A click gives pilot shortcuts back on press. By the time the mouse
	# comes up, keyboard or controller navigation may own focus again.
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		button.release_focus()
	if button == $Exterior/Stage or button == _power.get_node("Stage"):
		var stage: int = _deck.session.line.active().state.stage
		if event.pressed:
			_pressed_stage = stage
		elif stage != _pressed_stage and not button.disabled:
			# A shortcut spent the stage under the pointer. Cancel this press only.
			button.disabled = true
			button.disabled = false


func _clock() -> void:
	# Keep keyboard focus distinct from both the selected rate and idle keys.
	_selected_ring = UI.box(Color.TRANSPARENT, 7, INK)
	_idle_ring = UI.box(Color.TRANSPARENT, 7, MINT)
	_selected_ring.set_border_width_all(2)
	_idle_ring.set_border_width_all(2)
	_case($Top, Rect2(5, -7, 228, 62))
	_text($Top, "Clock", Rect2(14, 0, 133, 23), 16, MINT, "", HORIZONTAL_ALIGNMENT_LEFT)
	_text($Top, "Rate", Rect2(150, 0, 70, 23), 14, PAPER, "", HORIZONTAL_ALIGNMENT_RIGHT)
	for i in RATES.size():
		var rate: int = RATES[i]
		var title := "%d×" % rate if rate else "Pause"
		var button := _button($Top, ["Pause", "Play", "Five", "Fast"][i],
			Rect2(10 + i * 55, 24, 51, 27), title, title + "   ·   Mission clock",
			_deck.set_speed.bind(float(rate)), KEY, 13)
		if rate == 1:
			button.tooltip_text = "Run at 1×. Esc clears button focus. Space then pauses or resumes at 1×."
			button.accessibility_description = button.tooltip_text
		button.toggle_mode = true
		var bright := UI.box(MINT, 7)
		button.add_theme_stylebox_override("pressed", bright)
		button.add_theme_stylebox_override("hover_pressed", bright)
		button.add_theme_color_override("font_pressed_color", INK)
		button.add_theme_color_override("font_hover_pressed_color", INK)
		_buttons.append(button)


func _top(toggle: Callable) -> void:
	var fleet := _button($Top, "Fleet", Rect2(240, 1, 208, 39), "",
		"Pause to select a flight, inspect parts or dock", _deck._open.bind("flights"), CASE)
	fleet.accessibility_name = "Flights"
	_text($Top, "Vehicle", Rect2(250, 0, 167, 21), 15, PAPER, "", HORIZONTAL_ALIGNMENT_LEFT)
	_text($Top, "Phase", Rect2(250, 19, 188, 20), 13, SUB, "", HORIZONTAL_ALIGNMENT_LEFT)
	_text($Top, "Open", Rect2(419, 3, 23, 31), 14, SUB, "▾")
	_case($Top, Rect2(462, -9, 356, 64))
	_case($Top, Rect2(469, 1, 342, 48), INK, Color("455463"))
	_text($Top, "Datum", Rect2(473, 0, 182, 20), 12, SUB, "CENTRE ALTITUDE")
	var height := _text($Top, "Height", Rect2(473, 15, 182, 34), 24, MINT)
	height.theme = _power.theme
	height.mouse_filter = MOUSE_FILTER_PASS
	height.child_entered_tree.connect(_tip_child)
	height.accessibility_description = "Height of the vehicle’s centre of mass above the world’s reference sphere."
	_text($Top, "Vertical", Rect2(655, 0, 150, 20), 12, SUB, "CLIMB")
	_text($Top, "Climb", Rect2(655, 15, 150, 33), 19, PAPER)
	# Reserve a separate cutoff target to the left of Map. A pointer
	# left over the camera must never change thrust when M is pressed.
	_button($Top, "Map", Rect2(885, 1, 70, 36), "Map  M", "Toggle orbital map   M", _deck._map, CASE, 14)
	_button($Top, "Camera", Rect2(960, 1, 90, 36), "", "Change camera   C", _deck._camera, CASE, 14)
	_button($Top, "Cut", Rect2(824, 1, 56, 36), "Cut  X", CUT_HELP, _power.activate.bind("Cut"), CASE, 14)
	_button($Top, "Details", Rect2(1055, 1, 66, 36), "Panel F3",
		"Detailed controls, burns, steering, saves and telemetry   F3", toggle, CASE, 14)
	var cue := _text($Top, "Propulsion", Rect2(851, 38, 309, 18), 13, PAPER)
	cue.size.y = 18


func _controls() -> void:
	var rail := Rail.new()
	rail.name = "Rail"
	$Exterior.add_child(rail)
	_button($Exterior, "Stage", Rect2(10, 692, 166, 48), "", "Activate next stage   Enter",
		_power.activate.bind("Stage"), AMBER, 18)
	_button($Exterior, "Full", Rect2(10, 747, 80, 43), "Full   Z", FULL_HELP, _power.activate.bind("Full"), CASE)
	_button($Exterior, "Cut", Rect2(96, 747, 80, 43), "Cut   X", CUT_HELP, _power.activate.bind("Cut"), CASE)
	var dial := Dial.new()
	dial.name = "Dial"
	dial.position = Vector2(520, 614)
	$Exterior.add_child(dial)
	_case($Exterior, Rect2(1038, 661, 232, 129))
	_text($Exterior, "Status", Rect2(1049, 664, 210, 26), 15, PAPER)
	_button($Exterior, "Guide", Rect2(1045, 694, 218, 42), "", "", _power.activate.bind("Guide"), MINT)
	_button($Exterior, "Departure", Rect2(1045, 743, 218, 40), "Plan departure   H",
		"Pause to choose a separate launch bearing and orbital altitude   H", _deck._depart)
	_button($Exterior, "Runway", Rect2(1045, 743, 218, 40), "Runway   R",
		"Flight pattern, cruise or approach   R", _deck._aircraft)
	_text($Exterior, "Fuel", Rect2(1048, 628, 212, 28), 14, PAPER).add_theme_stylebox_override("normal", UI.box(CASE))


# A long frame can outlast the navigation message's wall timer.
# Capture it synchronously and keep it through the next complete refresh.
func _mirror_notice(message: Label) -> void:
	if not is_visible_in_tree():
		return
	# Replacing a visible message emits no show signal. On expiry
	# take its last text only if we missed that replacement.
	if not message.visible and (not $Notice.visible or $Notice.text == message.text):
		return
	_notice_started = Engine.get_process_frames()
	$Notice.text = message.text
	$Notice.tooltip_text = message.text
	$Notice.show()


# Keep the chart's single frame switch. Its caption names the current
# view. Describe the destination and the effects of switching.
func _map_help(map: bool) -> void:
	var mode := 0
	if map:
		mode = 2 if _deck.chart.tracking else 1
	if mode == _last_view:
		return
	_last_view = mode
	var toggle: Button = $Top/Map
	toggle.text = "Flight M" if map else "Map  M"
	toggle.tooltip_text = ("Return to flight" if map else "Open orbital map") + "   M. The clock keeps its current rate."
	toggle.accessibility_description = toggle.tooltip_text
	if map:
		var frame: Button = _deck.chart.get_node("OrbitalView/Frame")
		var destination := "Inertial" if mode == 2 else "Ground track"
		frame.tooltip_text = "Switch to " + destination + "   C. Clears the pin and resets zoom."
		frame.accessibility_description = frame.tooltip_text


func _tip_child(child: Node) -> void:
	if child is PopupPanel and child.theme_type_variation == &"TooltipPanel":
		child.visibility_changed.connect(_open_tip.bind(child), CONNECT_ONE_SHOT)
		child.size_changed.connect(_place_tip.bind(child))


# Include the scroll bar and the outline of each button, even when
# the current group needs only a single row of hardware.
func _hint_gap(top: float) -> Rect2:
	var left := maxf($Exterior/Stage.get_rect().end.x, $Exterior/Rail.get_rect().end.x) + 8.0
	var right: float = $Exterior/Dial.position.x - 8.0
	return get_global_transform_with_canvas() * Rect2(left, top, right - left, 788 - top)


func _tip_top() -> float:
	var y := 64.0
	for message in [$Notice, $Watch]:
		if message.visible:
			y = maxf(y, message.get_rect().end.y + 8.0)
	return y


func _wrapped_height(probe: Label, width: float) -> float:
	probe.size = Vector2(width, 1.0)
	var count := probe.get_line_count()
	var height := float((count - 1) * probe.get_theme_constant("line_spacing"))
	if probe.has_theme_stylebox("normal"):
		height += probe.get_theme_stylebox("normal").get_minimum_size().y
	for i in count:
		height += probe.get_line_height(i)
	return height


# Keep every ID on the command and rail. Only the visible popup needs
# a summary when even the full gap cannot fit the complete group.
func _fit_stage_tip(tip: PopupPanel, label: Label) -> void:
	var button: Button = $Exterior/Stage
	var room := _hint_gap(_tip_top()).intersection(get_viewport().get_visible_rect())
	var span := room.end.floor() - room.position.ceil()
	var margins := tip.get_theme_stylebox("panel").get_minimum_size()
	var stamp := [tip.get_instance_id(), button.tooltip_text, button.disabled, span, margins,
		label.get_theme_font("font"), label.get_theme_font_size("font_size"), label.get_theme_constant("line_spacing")]
	if stamp == _stage_tip_stamp:
		return
	_stage_tip_stamp = stamp
	# The popup owns the size of its stretched Label. Measure widths
	# off the popup so intermediate layouts cannot move the warning.
	var full := button.tooltip_text
	var width := floorf(minf(256.0, span.x) - margins.x)
	var probe := Label.new()
	probe.hide()
	probe.theme = button.theme
	probe.theme_type_variation = &"TooltipLabel"
	probe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(probe)
	probe.size.x = width
	probe.text = full
	var wrap := probe.get_line_count() > full.count("\n") + 1
	if wrap:
		var wide := floorf(span.x - margins.x)
		if _wrapped_height(probe, width) + margins.y > span.y:
			if button.disabled or _wrapped_height(probe, wide) + margins.y <= span.y:
				width = wide
			else:
				full = $Exterior/Rail.stage_summary()
	probe.free()
	label.text = full
	label.custom_minimum_size.x = width if wrap else 0.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	tip.reset_size()
	# A change of width can also change the number of lines. The
	# popup now owns the correct width, so fit the wrapped height.
	if wrap and tip.size.y != ceili(label.get_minimum_size().y + margins.y):
		tip.reset_size()


func _open_tip(tip: PopupPanel) -> void:
	# Fit the gap between the command rail and dial. Keep the stock
	# popup, including its native hover delay, focus and dismissal.
	if tip.visible and tip.is_embedded() and tip.get_parent() is Button and tip.get_child_count() == 1:
		var text := tip.get_child(0) as Label
		if text and text.theme_type_variation == &"TooltipLabel":
			if tip.get_parent() == $Exterior/Stage:
				_fit_stage_tip(tip, text)
			else:
				var margins := tip.get_theme_stylebox("panel").get_minimum_size().x
				var width := floorf(minf(240.0, _hint_gap(64.0).size.x) - margins)
				if text.get_combined_minimum_size().x > width:
					text.custom_minimum_size.x = width
					text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					tip.reset_size()
	_place_tip(tip)


# Keep the whole symbol clear, including its outline and any coincident
# pin. Plot coordinates scale with the chart, then with the viewport.
func _map_obstacles(boxes: Array[Rect2]) -> void:
	var chart = _deck.chart
	if not chart.visible or not chart.coast:
		return
	var view: Control = chart.get_node("OrbitalView")
	var surface: Control = view.get_node("Plot")
	var frame: Rect2 = chart.PLOT
	var factor := surface.size.x / frame.size.x
	var canvas := surface.get_global_transform_with_canvas()
	for i in chart.traces.size():
		var at: Vector2 = chart.project(chart.traces[i].coast.initial)
		if frame.grow(-8.0).has_point(at):
			var radius := 14.0 if i == 0 else 8.0
			boxes.append(canvas * Rect2((at - frame.position) * factor, Vector2.ZERO).grow(radius * factor))
	if not chart.probe.is_empty():
		var pin: Vector2 = chart.project(chart.probe)
		if frame.grow(-6.0).has_point(pin):
			# At the edge the arrow can be clipped while the pin is
			# still visible. A coincident pin circles the ship itself.
			var ship: Vector2 = chart.project(chart.coast.initial)
			var radius := 11.0
			if pin.distance_to(ship) < 4.0:
				pin = ship
				radius = 17.0
			boxes.append(canvas * Rect2((pin - frame.position) * factor, Vector2.ZERO).grow(radius * factor))
	var events: Control = view.get_node("Events")
	for button in view.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			boxes.append(button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size).grow(4.0))
			if button.get_parent() == events:
				boxes.append(canvas * Rect2(button.point, Vector2.ZERO).grow(18.0))


# Keep the shared readouts and any active flight messages visible. Embedded
# popups use viewport units even when the desktop window is scaled.
func _place_tip(tip: PopupPanel) -> void:
	if not tip.visible or not tip.is_embedded():
		return
	var y := _tip_top()
	var canvas := get_global_transform_with_canvas()
	var screen := get_viewport().get_visible_rect()
	var source := tip.get_parent() as Control
	if source and source.get_parent() == $Exterior:
		var gap := _hint_gap(y)
		var center := canvas * source.get_rect().get_center()
		var top := mini(roundi(center.y - tip.size.y * 0.5), floori(gap.end.y) - tip.size.y)
		var candidate := Vector2i(ceili(gap.position.x), top)
		if gap.intersection(screen).encloses(Rect2(candidate, tip.size)):
			tip.position = candidate
			return
	var boxes: Array[Rect2] = []
	var focus := get_viewport().gui_get_focus_owner()
	if focus:
		boxes.append(focus.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, focus.size).grow(4.0))
	_map_obstacles(boxes)
	# Try both sides at the top. A long event can span both anchors,
	# so move down only as far as the first clear row on either side.
	var right := Vector2i(canvas * Vector2(1268, y)) - Vector2i(tip.size.x, 0)
	var left := Vector2i(canvas * Vector2(12, y))
	var best := Vector2i(0, ceili(screen.end.y))
	for corner: Vector2i in [right, left]:
		var at := corner
		while at.y < best.y and screen.encloses(Rect2(at, tip.size)):
			var top := at.y
			for box in boxes:
				if Rect2(at, tip.size).intersects(box):
					at.y = ceili(box.end.y) + 4
			if at.y == top:
				best = at
				break
	if best != tip.position and screen.encloses(Rect2(best, tip.size)):
		tip.position = best


# Godot copies the tooltip when it opens. Update that copy in place so
# a stationary pointer sees the current distance or control warning.
func _refresh_tip(source: Control) -> void:
	for child in source.get_children():
		if child is PopupPanel and child.visible and child.theme_type_variation == &"TooltipPanel":
			var caption := child.get_child(0) as Label if child.get_child_count() == 1 else null
			if source == $Exterior/Stage:
				_open_tip(child)
				continue
			if caption and caption.theme_type_variation == &"TooltipLabel" and caption.text != source.tooltip_text:
				# A control warning can disappear while the pointer stays put.
				# Measure the replacement just as we would on a new hover.
				if source is Button:
					caption.custom_minimum_size.x = 0.0
					caption.autowrap_mode = TextServer.AUTOWRAP_OFF
				caption.text = source.tooltip_text
				child.reset_size()
				_open_tip(child)
				continue
			_place_tip(child)


# Keep metre precision available even when the compact display changes
# scale. Both the exterior and the map show the live vehicle here.
func _height(metres: float) -> void:
	var label: Label = $Top/Height
	var distance := absf(metres)
	var exact := "%.1f m" % metres
	if exact == "-0.0 m":
		exact = "0.0 m"
	if distance >= 1.0e13:
		# Keep at least four significant digits beyond the Gm scale.
		var power := floorf(log(distance) / log(10.0))
		label.text = "%.3fe%.0f m" % [metres / pow(10.0, power), power]
	elif distance >= 1.0e9:
		label.text = "%.3f Gm" % (metres / 1.0e9)
	elif distance >= 1.0e7:
		label.text = "%.3f Mm" % (metres / 1.0e6)
	elif distance >= 10000.0:
		label.text = "%.2f km" % (metres / 1000.0)
	else:
		label.text = exact
	var name_text := "Centre altitude, " + exact
	if label.accessibility_name != name_text:
		label.accessibility_name = name_text
		label.tooltip_text = exact + "\n" + label.accessibility_description


func present(message: Label) -> void:
	var line = _deck.session.line
	var craft = line.active()
	var s: Dictionary = craft.state
	var map: bool = _deck.chart.visible
	var station := Guidance.read(line)
	var locked: bool = station.id == "locked"
	$Exterior.visible = not map
	$Top/Camera.visible = not map
	$Top/Cut.visible = map
	$Top/Cut.disabled = locked
	_map_help(map)
	$Top/Camera.text = _deck.sky.camera_name() + " C"
	$Top/Clock.text = "T+ " + UI.clock(s.elapsed_s)
	$Top/Rate.text = "Advance" if _deck.busy() else ("%d×" % _deck.rate if _deck.rate else "Paused")
	for i in RATES.size():
		var button := _buttons[i]
		var selected: bool = not _deck.busy() and _deck.rate == RATES[i]
		button.set_pressed_no_signal(selected)
		var ring := _selected_ring if selected else _idle_ring
		if button.get_theme_stylebox("focus") != ring:
			button.add_theme_stylebox_override("focus", ring)
	var vehicle := "%02d   %s" % [line.current().id, Caption.single_line(s.name)]
	$Top/Vehicle.text = vehicle
	var body := "Stage %d" % line.focus if line.focus else String(line.primary_id()).capitalize()
	var pilot: String = _power._flight.text
	var owner: String = station.label if pilot == "Manual" else pilot
	$Top/Phase.text = owner if map else s.phase.capitalize() + "   ·   " + body
	$Top/Phase.tooltip_text = $Top/Phase.text
	$Top/Fleet.accessibility_name = "Flights, %s, %s, %s" % [vehicle, body, pilot]
	$Top/Fleet.tooltip_text = vehicle + "   ·   " + body + "   ·   " + pilot + "\nPause to select a flight, inspect parts or dock."
	_height(s.altitude_m)
	$Top/Climb.text = "%+.1f m/s" % s.vertical_mps
	if message.visible:
		if not $Notice.visible or $Notice.text != message.text:
			_mirror_notice(message)
	elif Engine.get_process_frames() > _notice_started + 1:
		$Notice.hide()
	$Watch.visible = _deck._oriel != null and _deck._oriel.watching
	if $Watch.visible:
		$Watch.text = _deck.get_node("Time/Hint").text
		$Watch.position.y = 106 if $Notice.visible else 63
	if $Top/Height.get_child_count() > 0:
		_refresh_tip($Top/Height)
	$Exterior/Rail.present(craft, $Exterior/Stage, locked, _power.takeover)
	if _power_note != _power.power_note:
		_power_note = _power.power_note
		_power_help($Exterior/Full, FULL_HELP)
		_power_help($Exterior/Cut, CUT_HELP)
		_power_help($Top/Cut, CUT_HELP)
	for action in [$Exterior/Full, $Exterior/Cut, $Exterior/Stage, $Top/Cut]:
		if action.get_child_count() > 0 and action.is_visible_in_tree():
			_refresh_tip(action)
	$Top/Propulsion.visible = map
	if map:
		# The map keeps the flight keys live. Use the same next group
		# as the stowed rail and leave the trajectory clear.
		var cue: Label = $Top/Propulsion
		var copy := "Throttle %d%%   ·   %s" % [
			roundi(s.controls.throttle * 100.0), $Exterior/Rail.next_action]
		if copy != cue.text:
			var face := cue.get_theme_font("font")
			var wide := face.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > 309.0
			cue.position.x = 825 if wide else 851
			cue.size.x = 449 if wide else 309
			cue.text = copy
			cue.accessibility_name = copy
		return
	$Exterior/Dial.present(craft)
	$Exterior/Full.disabled = locked
	$Exterior/Cut.disabled = locked
	_guide_button(station, s.bay == "horizontal")
	var caption := pilot
	var speech := ""
	if not _deck.ignition_hint.is_empty():
		caption = "Manual · Lit → 1× by Pause"
		speech = "Manual. " + _deck.ignition_hint
	elif station.id == "manual" and s.phase == "pad" and s.bay == "vertical" and s.fuel_kg > 0.0 \
			and not s.secured and not _deck.rate and not _deck.busy() \
			and not s.parts.any(func(p): return p.lit) and $Exterior/Rail.ignition_first():
		if get_viewport().gui_get_focus_owner() is Button:
			caption = "Esc   ·   Flight keys"
		elif s.controls.throttle == 0.0:
			caption = "Manual    Z  →  Enter  →  1×"
		elif s.controls.throttle == 1.0:
			caption = "Manual    Enter  →  1×"
	$Exterior/Status.text = caption
	$Exterior/Status.accessibility_name = speech
	$Exterior/Status.tooltip_text = speech if not speech.is_empty() else pilot
	$Exterior/Fuel.text = "%.1f kg propellant" % s.fuel_kg
	$Exterior/Departure.visible = s.bay == "vertical"
	$Exterior/Runway.visible = not $Exterior/Departure.visible


func _power_help(button: Button, action: String) -> void:
	button.tooltip_text = action + _power_note
	button.accessibility_description = button.tooltip_text


func _guide_button(station: Dictionary, plane: bool) -> void:
	var original: Button = _power.get_node("Guide")
	var guide: Button = $Exterior/Guide
	var target: String = _power.get_node("Target").text
	var stamp := [plane, station.assisted, original.disabled, original.text, original.tooltip_text, target]
	if stamp == _guide_stamp:
		return
	_guide_stamp = stamp
	if _active != station.assisted or _plane != plane:
		_active = station.assisted
		_plane = plane
		# Put Runway first visually for an aircraft. Taking manual
		# control still takes precedence whenever a pilot is active.
		var runway: Button = $Exterior/Runway
		var airfield := _plane and not _active
		var fill := AMBER if _active else MINT
		UI.paint(guide, KEY if airfield else fill, PAPER if airfield else INK)
		guide.add_theme_stylebox_override("focus", _idle_ring if airfield else _selected_ring)
		UI.paint(runway, MINT if airfield else KEY, INK if airfield else PAPER)
		runway.add_theme_stylebox_override("focus", _selected_ring if airfield else _idle_ring)
	guide.disabled = original.disabled
	guide.text = original.text
	guide.tooltip_text = original.tooltip_text
	# The immediate command uses Panel's altitude. Departure has a
	# separate draft for its bearing and height, even for the same craft.
	if not _active and not original.disabled:
		var title := "Guide to orbit   1×"
		if target.is_valid_float() and is_finite(target.to_float() * 1000.0) and target.to_float() > 0.0:
			var intent := "Guide to %s km   1×" % target
			var font := guide.get_theme_font("font")
			var points := guide.get_theme_font_size("font_size")
			if font.get_string_size(intent, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x <= guide.size.x - 20.0:
				title = intent
			guide.tooltip_text = "Guide to orbit at %s km and start at 1×. Set the target in Panel   F3." % target
		else:
			title = "Check target in F3"
			guide.tooltip_text = "Enter a positive target altitude in Panel   F3."
		guide.text = title
	guide.accessibility_description = guide.tooltip_text
