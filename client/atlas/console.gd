extends Control
## Keyboard-accessible controls own their own focus and all numeric edits.
## Advisory readings always identify the selected future primary.
const Decimal = preload("res://client/controls/decimal.gd")
const Fields = preload("res://client/controls/inputs.gd")
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
const Ink = preload("res://client/atlas/ink.gd")
const TransferClock = preload("res://client/atlas/transfer_clock.gd")
const Relative = preload("res://core/astrodynamics/relative.gd")
const System = preload("res://core/astrodynamics/system.gd")
const TABS := ["Orbit", "Target", "Transfer"]
const REVIEW_KEYS := "Enter reviews the burns. Space resumes flight and clears the proposal."
const REVIEW_HELP := "Inspect the proposed burns in the burn planner before changing the schedule"
const SCHEDULE_HELP := "Back to flight (Esc), then N to review burns."
const ADVANCE_HELP := "Advance the live range clock to the pin."
const OFFER_HELP := "Advance the live fleet on its current orders. Armed burns can fire. This proposal clears."
const DELAY_HELP := "Correct Delay or choose a new pin to advance. Now clears the pin."
const WIDTH := 307.0
const SLIDER := Rect2(31, 611, 862, 29)
var atlas
var section := "Orbit"
var _picker := OptionButton.new()
var _event := OptionButton.new()
var _ruler := Control.new()
var _transfer_clock := TransferClock.new()
var _drag := false
var _labels := {}
var _previous := {}
var _buttons := {}
var _inspection: Label
var _delay_hint: Label
var _live: Label
var _elements := Control.new()
var _orbit_note: Label
var _captions: Array[Label] = []
var _values: Array[Label] = []
var _reading := {}
var _review_primary := false
var _schedule_status := ""
var _schedule_count := 0


func _button(id: String, rect: Rect2, label: String, callback: Callable, tip := "") -> Button:
	var n := UI.button(self, id, rect, label, callback, false, 14)
	n.tooltip_text = tip
	n.accessibility_description = tip
	_buttons[id] = n
	return n


## Only persistent choices use an underline. Camera presets are actions
## because a free rotation can immediately change the view.
func _selector(id: String, rect: Rect2, label: String, callback: Callable) -> void:
	var button := _button(id, rect, label, callback)
	button.toggle_mode = true
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var face := UI.box(UI.ROW if state.begins_with("hover") else Color.TRANSPARENT, 3)
		if state.ends_with("pressed"):
			face.border_width_bottom = 3
			face.border_color = UI.LIME
			face.content_margin_bottom = 0
		button.add_theme_stylebox_override(state, face)
	button.add_theme_color_override("font_pressed_color", UI.LIME)
	button.add_theme_color_override("font_hover_pressed_color", UI.LIME)


func _edit(id: String, rect: Rect2, value: String, tip: String) -> void:
	var edit := Fields.field(self, id, rect, "", value)
	edit.tooltip_text = tip
	edit.accessibility_name = tip
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.focus_entered.connect(func(): _previous[id] = edit.text)
	edit.text_submitted.connect(func(_copy): edit.release_focus())
	edit.focus_exited.connect(_commit.bind(id))
	_labels[id] = edit


func _picker_mount(picker: OptionButton, id: String, rect: Rect2, changed: Callable) -> void:
	picker.name = id
	picker.position = rect.position
	picker.size = rect.size
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_size_override("font_size", 14)
	picker.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	picker.item_selected.connect(changed)
	UI.paint(picker, UI.EDGE, UI.TEXT)
	add_child(picker)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var home: String = atlas.destinations.label(atlas.destinations.home_id) + " system"
	for i in 3:
		var id: String = ["Local", "Moons", "System"][i]
		_selector(id, Rect2(228 + i * 119, 12, 113, 36), ["Local orbit", home, "All worlds"][i],
			atlas.focus.bind(id.to_lower()))
	_buttons.Moons.clip_text = true
	_buttons.Moons.tooltip_text = home
	for i in 3:
		var view: String = ["Orbit", "Plane", "Edge"][i]
		var camera := _button("View" + view, Rect2(610 + i * 74, 12, 68, 36),
			["3D", "Plane", "Edge"][i], atlas.plot.orient.bind(view))
		camera.flat = true
	_button("Fit", Rect2(833, 12, 81, 36), "Fit   F", func(): atlas.focus(atlas.frame_mode))
	_button("Gravity", Rect2(926, 12, 151, 36), "Gravity study", atlas.open_gravity,
		"Select a body to compare multiple gravity sources with a coast and the atlas. The flight stays unchanged.")
	_button("Back", Rect2(1089, 12, 177, 36), "Back to flight   Esc", atlas.back.emit)
	_picker_mount(_picker, "Destination", Rect2(942, 77, 212, 35), _target)
	_picker.tooltip_text = "Choose a moving body or another flight as the target"
	_button("Focus", Rect2(1160, 77, 90, 35), "Focus", atlas.focus.bind("target"),
		"Center the map on the selected body or companion without changing pilot authority")
	for i in TABS.size():
		_selector(TABS[i], Rect2(942 + i * 104, 124, 99, 34), TABS[i], tab.bind(TABS[i]))
	_mount_elements()
	_button("AN", Rect2(942, 426, 150, 34), "Ascending", _node.bind("ascending"))
	_button("DN", Rect2(1100, 426, 150, 34), "Descending", _node.bind("descending"))
	_button("Nearest", Rect2(942, 472, 150, 35), "Pin closest pass", _closest)
	_button("Passes", Rect2(1100, 472, 150, 35), "All passes", atlas.open_passes,
		"Plot relative distance, inspect each minimum and peak, and pin a time on the map.")
	_edit("Altitude", Rect2(942, 198, 150, 33), "120", "Desired capture altitude in kilometres")
	_edit("Earliest", Rect2(1100, 198, 150, 33), "0", "Minimum seconds before the departure window")
	_button("Find", Rect2(942, 242, 174, 34), "Find transfer window", _solve)
	_button("Compare", Rect2(1124, 242, 126, 34), "Compare", _compare,
		"Compare routes to a moon or another world orbiting the same parent.")
	add_child(_transfer_clock)
	_button("Refine", Rect2(942, 472, 150, 35), "Fly rehearsal", atlas.refine,
		"Test the burns on a copy of the ship and refine the trajectory. The live clock and fuel stay unchanged.")
	var review := _button("Review", Rect2(1100, 472, 150, 35), "Review burns", atlas.review, REVIEW_HELP)
	review.focus_entered.connect(queue_redraw)
	review.focus_exited.connect(queue_redraw)
	_picker_mount(_event, "Events", Rect2(942, 555, WIDTH, 34), _select_event)
	_event.get_popup().visibility_changed.connect(_place_event_list)
	_event.accessibility_description = "Enter opens the list. Pin an event without advancing time. Space controls the flight clock."
	for state in ["normal", "hover", "pressed", "disabled"]:
		_event.get_theme_stylebox(state).content_margin_left = 8
	_button("Plan", Rect2(942, 600, WIDTH, 41), "Plan burn   N", atlas.plan)
	UI.paint(_buttons.Plan, UI.SEA, UI.DARK)
	_ruler.name = "Ruler"
	_ruler.position = SLIDER.position
	_ruler.size = SLIDER.size
	_ruler.mouse_filter = Control.MOUSE_FILTER_STOP
	_ruler.mouse_default_cursor_shape = Control.CURSOR_HSPLIT
	_ruler.gui_input.connect(_scrub)
	add_child(_ruler)
	_inspection = UI.text(self, Rect2(31, 581, 206, 26), "", 15, UI.SEA)
	_inspection.name = "Inspection"
	_delay_hint = UI.text(self, Rect2(31, 638, 491, 20), "Inspect forecast", 13, UI.SUB)
	_live = UI.text(self, Rect2(547, 638, 346, 20), "", 13, UI.SUB)
	_live.name = "Live"
	# Reapply the row height after the 13 px font replaces the default.
	# The taller initial minimum would reach the buttons below.
	_delay_hint.size.y = 20
	_live.size.y = 20
	_edit("Time", Rect2(93, 661, 128, 35), "0", "Inspect a precise time in seconds from the last flight tick")
	_button("Now", Rect2(227, 661, 66, 35), "Now", atlas.now)
	_edit("Span", Rect2(394, 661, 128, 35), "3600", "Forecast duration in seconds")
	_button("Advance", Rect2(547, 661, 199, 35), "Advance to pin", atlas.jump, ADVANCE_HELP)
	_button("Play", Rect2(754, 661, 139, 35), "Play   Space", func(): atlas.play_requested.emit(not atlas.running))
	visibility_changed.connect(func(): _drag = false)
	tab("Orbit")


func _mount_elements() -> void:
	var details := _button("Details", Rect2(942, 501, WIDTH, 38), "", refresh)
	details.toggle_mode = true
	details.flat = true
	details.gui_input.connect(_details_pad)
	details.accessibility_description = "Enter shows or hides the readings. Space controls the flight clock."
	UI.paint(details, UI.ROW, UI.SEA)
	_elements.name = "Elements"
	_elements.position = Vector2(944, 294)
	_elements.size = Vector2(305, 147)
	_elements.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_elements)
	for i in 7:
		_captions.append(UI.text(_elements, Rect2(0, i * 21, 131, 21), "", 14, UI.SUB))
		_values.append(UI.text(_elements, Rect2(131, i * 21, 174, 21), "", 15, UI.TEXT, true))
	_orbit_note = UI.text(self, Rect2(944, 447, WIDTH - 2, 46), "", 13, UI.SUB)
	_orbit_note.name = "OrbitNote"
	_orbit_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## Leave mapped presses to the native toggle. A raw A press on this
## disclosure follows the same one-press convention as the fuel report.
func _details_pad(event: InputEvent) -> void:
	if not event is InputEventJoypadButton or event.button_index != JOY_BUTTON_A or not event.pressed:
		return
	var button: Button = _buttons.Details
	if event.is_action_pressed("ui_accept") or not button.has_focus() or not button.is_visible_in_tree() or button.disabled:
		return
	button.accept_event()
	button.set_pressed_no_signal(not button.button_pressed)
	button.pressed.emit()


func _number(id: String) -> float:
	return Decimal.read(_labels[id].text)


func revert(edit: LineEdit) -> void:
	var id := str(edit.name)
	if _previous.has(id):
		edit.text = _previous[id]


func _sync_delay() -> void:
	var field: LineEdit = _labels.Time
	if field.has_focus() or atlas.delay_error:
		return
	var text := _decimal(atlas.cursor_s)
	if field.text != text:
		field.text = text


func _commit(id: String) -> void:
	if not atlas.ship or not is_visible_in_tree():
		return
	if _previous.get(id) == _labels[id].text:
		# A rehearsal or hover can move the cursor during editing.
		# Show its current time without committing the rounded display.
		if id == "Time":
			_sync_delay()
		return
	var value := _number(id)
	if id == "Span":
		if _labels[id].text != _decimal(atlas.span_s):
			atlas.duration(value)
	elif id == "Time":
		if not is_finite(value) or value < 0:
			atlas.delay_error = "Enter a nonnegative inspection time."
		else:
			if value > atlas.span_s:
				atlas.duration(value)
			atlas.inspect(value, true)
	elif atlas.solution and id in ["Altitude", "Earliest"]:
		atlas.clear_offer()
	refresh()


func _target(index: int) -> void:
	atlas.choose_target(_picker.get_item_metadata(index))


func destinations() -> void:
	_picker.clear()
	for id in atlas.destinations.ids():
		var label: String = atlas.destinations.label(id)
		_picker.add_item("Target   /   " + label)
		_picker.set_item_tooltip(_picker.item_count - 1, "%s  [%s]" % [label, id])
		_picker.set_item_metadata(_picker.item_count - 1, id)
	for i in atlas.peers.size():
		_picker.add_item("Flight %02d   /   %s" % [atlas.flight_number(i), atlas.peers[i].state.name])
		_picker.set_item_metadata(_picker.item_count - 1, i)


# The screen edge can push a tall list back over the button. Releasing
# the opening press there can select an event without any pointer motion.
func _place_event_list() -> void:
	var menu := _event.get_popup()
	if not menu.visible or not menu.is_embedded():
		return
	var face := Rect2i(_event.get_global_rect())
	if not Rect2i(menu.position, menu.size).intersects(face):
		return
	var space := Rect2i(get_viewport_rect())
	if face.position.y - menu.size.y >= space.position.y:
		menu.position.y = face.position.y - menu.size.y
	elif face.position.x - menu.size.x >= space.position.x:
		menu.position.x = face.position.x - menu.size.x


func events() -> void:
	# A pin can resample and reorder the marks. Carry only a deliberate
	# choice on this forecast, never a row number or a rounded day.
	var choice: Array = _event.get_selected_metadata() if _event.selected > 0 else []
	var forecast = atlas.prediction()
	var selected := 0
	_event.clear()
	_event.add_item("Inspect event   /   %d" % atlas.marks.size())
	for mark in atlas.marks:
		var copy := Ink.event_caption(mark, forecast.burns.size())
		if mark.get("destination", ""):
			copy += "  " + mark.destination.capitalize()
		_event.add_item("%s   ·   %s" % [copy, Titles.delay(mark.time_s)])
		var key := [forecast.get_instance_id(), mark.time_s, mark.kind,
			mark.get("burn_index"), mark.get("title"), mark.get("destination")]
		var row := _event.item_count - 1
		_event.set_item_metadata(row, key)
		if key == choice:
			selected = row if selected == 0 else -1
	_event.disabled = atlas.marks.is_empty()
	_event.select(maxi(0, selected))


func _select_event(index: int) -> void:
	if index > 0 and index <= atlas.marks.size():
		atlas.inspect(atlas.marks[index - 1].time_s, true)


func _node(key: String) -> void:
	if atlas.nodes.get(key):
		atlas.inspect(atlas.nodes[key].time_s, true)


func _closest() -> void:
	if atlas.nearest:
		atlas.inspect(atlas.nearest.time_s, true)


func _compare() -> void:
	atlas.compare(_number("Altitude") * 1000.0, _number("Earliest"))


func _solve() -> void:
	atlas.find_window(_number("Altitude") * 1000.0, _number("Earliest"))


func _scrub(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
		# The ruler does not take focus. Supersede the draft now so a later
		# click on Advance cannot commit it over the newly selected pin.
		if _drag and _labels.Time.has_focus():
			revert(_labels.Time)
			_labels.Time.release_focus()
		elif _drag and _labels.Span.has_focus():
			# Commit Span before mapping the press. An invalid edit keeps
			# the previous scale and its warning stays visible.
			_labels.Span.release_focus()
	if _drag and event is InputEventMouse:
		atlas.inspect(clampf(event.position.x / SLIDER.size.x, 0, 1) * atlas.end_s, true)


func tab(id: String) -> void:
	section = id
	for which in TABS:
		_buttons[which].set_pressed_no_signal(id == which)
	for key in ["AN", "DN", "Nearest", "Passes"]:
		_buttons[key].visible = id == "Target"
	for key in ["Find", "Compare", "Refine", "Review"]:
		_buttons[key].visible = id == "Transfer"
	for key in ["Altitude", "Earliest"]:
		_labels[key].visible = id == "Transfer"
	refresh()


func _decimal(v: float) -> String:
	return String.num(v, 4)


func focus_gravity() -> void:
	if is_visible_in_tree() and not _buttons.Gravity.disabled:
		_buttons.Gravity.grab_focus()


func _burn_actions(mode: String, busy: bool) -> void:
	var review: Button = _buttons.Review
	var plan: Button = _buttons.Plan
	plan.disabled = atlas.reading.is_empty()
	review.disabled = not atlas.solution or busy or plan.disabled
	var offer := section == "Transfer" and not review.disabled
	# Pointer previews refresh often. Rebuild the button faces only on a change of action.
	if offer != _review_primary:
		_review_primary = offer
		UI.paint(review, UI.PRIMARY if offer else UI.EDGE, UI.DARK if offer else UI.TEXT)
		UI.paint(plan, UI.EDGE if offer else UI.PRIMARY, UI.TEXT if offer else UI.DARK)

	var help := REVIEW_HELP
	if offer:
		var count: int = atlas.solution.nodes.size()
		var use := "Use both burns" if count == 2 else "Use %d burns" % count
		var target: String = atlas.destinations.label(atlas.target_id)
		review.text = "Review %d burns" % count
		help = "%s to %s in the burn planner. Only “%s” replaces the schedule." % [review.text, target, use]
		help += "\n" + REVIEW_KEYS
	else:
		review.text = "Review burns"
	review.tooltip_text = help
	review.accessibility_description = help

	var description := ""
	if plan.disabled:
		plan.text = "Select a primary flight to plan"
	elif mode == "PREVIEW":
		var action := "Single burn" if offer else "Plan burn"
		plan.text = action + " · N at preview, click for now"
		var intent := "plan a single burn" if offer else "plan"
		description = ("Press N to %s at the preview time. Leaving the path clears the preview. " % intent
			+ "Click here to plan now or click the path first to pin its time.")
	elif offer:
		var when := "at the pin" if atlas.pinned else "now"
		plan.text = "New single burn at pin   N" if atlas.pinned else "New single burn now   N"
		description = "N opens a single new burn %s. The transfer proposal stays unchanged." % when
	else:
		plan.text = "Plan burn at pin   N" if atlas.pinned else "Plan burn now   N"
	plan.tooltip_text = description if offer else ""
	plan.accessibility_description = description


func _ship_schedule_status() -> String:
	# A short forecast can omit later orders. Count the ship's full queue.
	if not atlas.reading or not atlas.reading.nodes:
		return ""
	return "Armed" if atlas.reading.armed else "Not armed"


func _refresh_schedule() -> void:
	var status := _ship_schedule_status() if section == "Transfer" and not atlas.solution else ""
	var count: int = atlas.reading.nodes.size() if status else 0
	# Keep the tab description stable while the pilot scrubs the chart.
	if status == _schedule_status and count == _schedule_count:
		return
	_schedule_status = status
	_schedule_count = count
	var help := ""
	if status:
		var unit := "burn" if count == 1 else "burns"
		help = "Ship schedule. %s. %d %s remaining. %s" % [status, count, unit, SCHEDULE_HELP]
	_buttons.Transfer.accessibility_description = help


func refresh() -> void:
	if not atlas.ship or not _buttons:
		return
	# Now and small cursor moves can skip the resample entirely.
	if _event.selected > 0 and (not atlas.pinned or atlas.cursor_s != atlas.marks[_event.selected - 1].time_s):
		_event.select(0)
	for i in _picker.item_count:
		var item = _picker.get_item_metadata(i)
		if (item is String and atlas.selects_body(item)) or (item is int and item == atlas.target_index):
			_picker.select(i)
			break
	for key in ["Local", "Moons", "System"]:
		_buttons[key].set_pressed_no_signal(atlas.frame_mode == key.to_lower())
	_refresh_orbit()
	var busy: bool = atlas.working()
	_buttons.Gravity.disabled = busy or not atlas.can_study()
	var mode := "PIN" if atlas.pinned else ("PREVIEW" if atlas.cursor_s > 0.0 else "NOW")
	_burn_actions(mode, busy)
	_buttons.Play.text = "Pause   Space" if atlas.running else "Play   Space"
	_buttons.Play.accessibility_description = "Pause the live range." if atlas.running else "Run the live range at 1×."
	_inspection.text = mode + "    " + Titles.delay(atlas.cursor_s)
	_inspection.add_theme_color_override("font_color", UI.SUN if atlas.pinned else UI.SEA)
	_buttons.Advance.disabled = not atlas.can_jump()
	# A pin can sit on a proposal, but Advance runs the live fleet.
	# The proposal can change without any change to the Delay error.
	var help := ADVANCE_HELP
	var hint := "Inspect forecast"
	var status := "Running" if atlas.running else "Paused"
	var live := "Live flight   ·   " + status
	if atlas.delay_error:
		help = DELAY_HELP
		hint = "Enter 0 or more seconds"
	elif atlas.solution:
		help = OFFER_HELP
		hint = "Live fleet   ·   Current orders apply. Armed burns can fire."
		live = status + "   ·   Advance clears the proposal."
	_live.text = live
	if _labels.Time.accessibility_description != atlas.delay_error:
		_labels.Time.accessibility_description = atlas.delay_error
		_delay_hint.add_theme_color_override("font_color", UI.RED if atlas.delay_error else UI.SUB)
	if _buttons.Advance.tooltip_text != help:
		_delay_hint.text = hint
		_buttons.Advance.tooltip_text = help
		_buttons.Advance.accessibility_description = help
	_buttons.Nearest.disabled = atlas.nearest.is_empty()
	_buttons.Passes.disabled = busy or not atlas.can_scan()
	for key in ["AN", "DN"]:
		var event: Dictionary = atlas.nodes.get("ascending" if key == "AN" else "descending", {})
		_buttons[key].disabled = not event or event.time_s > atlas.coast.legs.front().finish_s
		_buttons[key].text = key + ("  " + Titles.delay(event.time_s) if not _buttons[key].disabled else "   —")
	_buttons.Find.disabled = busy or atlas.primary == "local" or atlas.target_index >= 0
	_buttons.Compare.disabled = busy or not atlas.can_compare()
	_refresh_schedule()
	_transfer_clock.present(atlas.solution if section == "Transfer" else {})
	_buttons.Refine.disabled = not atlas.solution or atlas.solution.get("finite", false)
	var label := "Fly rehearsal"
	if atlas.solution.get("finite", false):
		label = "Rehearsed" if atlas.solution.converged else "Off target"
	_buttons.Refine.text = "Cancel trial" if busy else label
	_sync_delay()
	if not _labels.Span.has_focus():
		_labels.Span.text = _decimal(atlas.span_s)
	queue_redraw()


func _text(x: float, y: float, copy: String, px := 14, color := UI.TEXT, width := -1.0, right := false) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), copy,
		HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT, width, px, color)


func _row(y: float, key: String, value: String, tint := UI.TEXT) -> void:
	_text(945, y, key, 14, UI.SUB, 151)
	_text(1074, y, value, 15, tint, 174, true)


func _note(y: float, copy: String, tint := UI.SUB, lines := 2) -> void:
	draw_multiline_string(ThemeDB.fallback_font, Vector2(944, y), copy, HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 2, 13, lines, tint)


func _angle(value: Variant) -> String:
	return "%.3f°" % value if value != null else "—"


func _distance(value: Variant) -> String:
	return Titles.map_distance(value) if value != null and is_finite(value) else "—"


func _element(i: int, title: String, value: String) -> void:
	_captions[i].text = title
	_values[i].text = value


func _refresh_orbit() -> void:
	_reading = atlas.orbit_snapshot() if section == "Orbit" and atlas.coast.legs else {}
	var details: Button = _buttons.Details
	details.visible = not _reading.is_empty()
	_elements.visible = details.visible and details.button_pressed
	details.accessibility_name = "Hide orbital elements" if details.button_pressed else "Show orbital elements"
	details.text = ("−   " if details.button_pressed else "+   ") + details.accessibility_name
	var e := _reading
	var note := "A dash marks an undefined value."
	if _elements.visible:
		note = "Angles follow the orbital pole from the epoch meridian. " + note
	elif not e or null not in [e.apo_m, e.peri_m, e.period_s, e.inclination_deg]:
		note = ""
	_orbit_note.text = note
	_orbit_note.visible = not note.is_empty()
	if not _elements.visible:
		return
	_element(0, "Eccentricity", "%.6f" % e.eccentricity if e.eccentricity != null else "—")
	_element(1, "Semimajor axis", _distance(e.axis_m))
	_element(2, "Ascending node", _angle(e.raan_deg))
	if e.peri_longitude_deg != null:
		_element(3, "Peri. longitude", _angle(e.peri_longitude_deg))
	else:
		_element(3, "Arg. of periapsis", _angle(e.argument_deg))
	if e.true_anomaly_deg != null:
		_element(4, "True anomaly", _angle(e.true_anomaly_deg))
	elif e.argument_latitude_deg != null:
		_element(4, "Arg. of latitude", _angle(e.argument_latitude_deg))
	else:
		_element(4, "True longitude", _angle(e.longitude_deg))
	_element(5, "Specific energy", "%.4f MJ/kg" % (e.energy_m2ps2 / 1e6) if e.energy_m2ps2 != null else "—")
	if e.excess_mps != null:
		_element(6, "Excess speed", "%.2f m/s" % e.excess_mps)
	else:
		_element(6, "Semilatus rectum", _distance(e.semilatus_m))
	_values[6].add_theme_color_override("font_color", UI.SUN if e.excess_mps != null else UI.TEXT)


func _orbit() -> void:
	var e := _reading
	if not e:
		return
	var label: String = e.kind + ("   ·   firing" if e.firing else "")
	_text(944, 191, "%s    /    %s" % [e.primary.capitalize(), label], 18, UI.SEA, WIDTH)
	var compact := _elements.visible
	var top := 216 if compact else 232
	var baseline := top + (22 if compact else 28)
	var points := 17 if compact else 20
	var low := UI.RED if e.peri_m != null and e.peri_m < 0.0 else UI.TEXT
	_text(944, top, "Apoapsis", 14, UI.SUB)
	_text(1100, top, "Periapsis", 14, UI.SUB)
	_text(944, baseline, _distance(e.apo_m), points, UI.TEXT, 150)
	_text(1100, baseline, _distance(e.peri_m), points, low, 150)
	_row(262 if compact else 310, "Period", Titles.delay(e.period_s).substr(1) if e.period_s != null else "—")
	_row(284 if compact else 348, "Inclination", _angle(e.inclination_deg))
	if not compact and e.excess_mps != null:
		_row(386, "Excess speed", "%.2f m/s" % e.excess_mps, UI.SUN)


func _target_view() -> void:
	var target = atlas.target()
	var title: String = atlas.target_peer().state.name if atlas.target_peer() else atlas.target_id.capitalize()
	_text(944, 191, title, 18, UI.SUN, WIDTH)
	var measurement := Relative.read(atlas.prediction(), target, atlas.cursor_s) if atlas.can_scan() else {}
	_row(222, "Center range", _distance(measurement.get("distance_m")))
	_row(247, "Relative speed", "%.2f m/s" % measurement.speed_mps if measurement else "—")
	_row(272, "Closing rate", "%+.2f m/s" % measurement.closure_mps if measurement else "—")
	_row(297, "Relative tilt", _angle(atlas.nodes.get("inclination_deg")), Ink.PEER)
	if target is String and System.BODIES.has(target):
		_row(322, "Radius", _distance(System.BODIES[target].radius_m))
		var limit := System.sphere(target)
		_row(347, "Influence radius", _distance(limit) if is_finite(limit) else "—")
	else:
		_row(322, "Frame", target.primary.capitalize())
		_row(347, "Flight time", UI.clock(atlas.target_peer().state.elapsed_s))
	var closest: Dictionary = atlas.nearest
	_row(377, "Closest on chart", _distance(closest.get("distance_m")), UI.SUN)
	_row(403, "At closest", Titles.delay(closest.time_s) if closest else "—")
	_text(944, 534, "AN and DN refer to the current coast.", 13, UI.SUB)


func _capture_error(value: Variant, speed: bool) -> String:
	if value == null or not is_finite(value):
		return "—"
	if value > 0.0 and value < 0.001:
		return "<0.001 m/s" if speed else "<1 mm"
	return "%.3f m/s" % value if speed else _distance(value)


func _transfer_view() -> void:
	_text(943, 186, "Capture altitude · km", 13, UI.SUB)
	_text(1101, 186, "Earliest delay · s", 13, UI.SUB)
	var offer: Dictionary = atlas.solution
	if not offer:
		var status := _ship_schedule_status()
		if status:
			_row(308, "Ship schedule", status, UI.SUN if atlas.reading.armed else UI.TEXT)
			_row(337, "Burns remaining", str(atlas.reading.nodes.size()))
			_note(394, SCHEDULE_HELP, UI.SUB, 1)
			return
		_note(308, "Choose a destination and find a departure window. The estimate follows the crossing of a moving gravity boundary.", UI.SUB, 4)
		_note(394, "Fly a rehearsal on a copy of the ship. Review the result before changing your plan.", UI.SUB, 4)
		return
	_row(379, "Required Δv", "%.2f m/s" % offer.required_mps, UI.RED if offer.required_mps > offer.available_mps else UI.TEXT)
	_row(403, "Available Δv", "%.2f m/s" % offer.available_mps)
	_row(427, "Propellant", "%.2f kg" % offer.fuel_kg if offer.available_mps else "—")
	_row(451, "Low point", _distance(offer.periapsis_m))
	var missed: bool = offer.finite and not offer.converged
	if atlas.working():
		_text(944, 535, "Rehearsing on a copy of the ship…", 13, UI.SUN if missed else UI.SUB, WIDTH)
		return
	var tint := UI.SUN if missed else UI.TEXT
	_row(525, "Max altitude error" if offer.finite else "Altitude error",
		_capture_error(offer.get("distance_m"), false), tint)
	_row(549, "Velocity error" if offer.finite else "Speed error",
		_capture_error(offer.get("speed_mps"), true), tint)


func _timeline() -> void:
	var value: Dictionary = atlas.prediction().at(atlas.cursor_s)
	if not value:
		value = atlas.coast.at(atlas.cursor_s)
	if value:
		_text(248, 600, "%s    ·    %s" % [value.primary.capitalize(), _distance(value.altitude_m)], 15, UI.TEXT, 236)
		_text(492, 600, "%.2f m/s" % value.speed_mps, 15, UI.TEXT, 164)
	_text(653, 600, "Range    " + UI.clock(atlas.clock_s), 15, UI.SUB, 240, true)
	var a := Vector2(SLIDER.position.x, 625)
	var b := Vector2(SLIDER.end.x, 625)
	draw_line(a, b, UI.EDGE, 4.0, true)
	if atlas.end_s > 0.0:
		for i in 41:
			var p := a.lerp(b, i / 40.0)
			var n := 5 if i % 5 == 0 else 2
			draw_line(p - Vector2.DOWN * n, p + Vector2.DOWN * n, UI.SUB)
		var pin := a.lerp(b, atlas.cursor_s / atlas.end_s)
		draw_line(a, pin, UI.SEA, 2.45, true)
		for mark in atlas.marks:
			var color: Color = Titles.COLORS.get(mark.kind, Ink.PEER if mark.kind in ["AN", "DN"] else UI.SUN)
			draw_circle(a.lerp(b, mark.time_s / atlas.end_s), 4.5, color, true, -1.0, true)
		draw_circle(pin, 7.5, UI.DARK, true, -1.0, true)
		draw_circle(pin, 5, UI.SUN if atlas.pinned else UI.TEXT, true, -1.0, true)
	draw_line(Vector2(534, 641), Vector2(534, 696), UI.EDGE)
	_text(31, 683, "Delay · s", 14, UI.SUB)
	_text(324, 683, "Span · s", 14, UI.SUB)


func _draw() -> void:
	draw_style_box(UI.box(UI.PANEL, 9, UI.EDGE), Rect2(926, 62, 340, 648))
	draw_style_box(UI.box(UI.PANEL, 9, UI.EDGE), Rect2(14, 574, 900, 136))
	_text(20, 27, "Orbital atlas", 22, UI.TEXT)
	if not atlas.ship or not atlas.coast.legs:
		return
	_text(20, 49, str(atlas.ship.state.name), 14, UI.SEA, 195)
	if section == "Orbit":
		_orbit()
	elif section == "Target":
		_target_view()
	else:
		_transfer_view()
	_timeline()
	var notice := "Drag to pan. Right-drag to rotate. Wheel to zoom. Click a path to pin."
	if atlas.primary == "local":
		notice = "Local forecast only. A shared system edition is needed to compare trajectories."
	elif atlas.ship.state.phase in ["pad", "runway", "secured"]:
		notice = "On the surface. Launch to inspect a free trajectory."
	elif atlas.solution.get("finite", false) and not atlas.solution.converged:
		notice = "This trial missed the requested orbit. Review altitude and velocity errors before using the burns."
	elif _review_primary and _buttons.Review.has_focus(true):
		notice = REVIEW_KEYS
	elif atlas.solution.get("finite", false):
		notice = "The map follows the rehearsed burns. Review opens the burn planner."
	elif atlas.solution:
		notice = "The map shows an impulse estimate. Review opens the burn planner."
	elif atlas.ship.state.thrust_n > 0.0 or atlas.ship.state.density_kg_m3 > 0.0:
		notice = "Gravity only after cutoff. Drag, lift and steering can change this path."
	# Delay already has an inline prompt. Keep other forecast errors visible here.
	if atlas.delay_error and atlas.warning == atlas.delay_error:
		_note(666, DELAY_HELP, UI.SUB, 3)
	else:
		_note(666, atlas.warning if atlas.warning else notice, UI.RED if atlas.warning else UI.SUB, 3)
