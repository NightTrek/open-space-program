extends Control
## Keyboard-accessible controls own their own focus and all numeric edits.
## Advisory readings always identify the selected future primary.
const Decimal = preload("res://client/controls/decimal.gd")
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
const Ink = preload("res://client/atlas/ink.gd")
const Relative = preload("res://core/astrodynamics/relative.gd")
const System = preload("res://core/astrodynamics/system.gd")
const TABS := ["Orbit", "Target", "Transfer"]
const WIDTH := 307.0
const SLIDER := Rect2(31, 611, 862, 29)
var atlas
var section := "Orbit"
var _picker := OptionButton.new()
var _event := OptionButton.new()
var _ruler := Control.new()
var _drag := false
var _labels := {}
var _previous := {}
var _buttons := {}


func _button(id: String, rect: Rect2, label: String, callback: Callable, tip := "") -> Button:
	var n := UI.button(self, id, rect, label, callback, false, 14)
	n.tooltip_text = tip
	_buttons[id] = n
	return n


func _edit(id: String, rect: Rect2, value: String, tip: String) -> void:
	var edit := LineEdit.new()
	edit.name = id
	edit.position = rect.position
	edit.size = rect.size
	edit.text = value
	edit.tooltip_text = tip
	edit.select_all_on_focus = true
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_stylebox_override("normal", UI.box(UI.DARK, 6, UI.EDGE))
	edit.add_theme_stylebox_override("focus", UI.box(UI.DARK, 6, UI.SEA))
	edit.add_theme_color_override("font_color", UI.TEXT)
	edit.add_theme_font_size_override("font_size", 15)
	edit.focus_entered.connect(func(): _previous[id] = edit.text)
	edit.text_submitted.connect(func(_copy): edit.release_focus())
	edit.focus_exited.connect(_commit.bind(id))
	add_child(edit)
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
		_button(id, Rect2(228 + i * 119, 12, 113, 36), ["Local orbit", home, "All worlds"][i],
			atlas.focus.bind(id.to_lower()))
	_buttons.Moons.clip_text = true
	_buttons.Moons.tooltip_text = home
	for i in 3:
		var view: String = ["Orbit", "Plane", "Edge"][i]
		_button("View" + view, Rect2(610 + i * 74, 12, 68, 36), ["3D", "Plane", "Edge"][i], atlas.plot.orient.bind(view))
	_button("Fit", Rect2(833, 12, 81, 36), "Fit   F", func(): atlas.focus(atlas.frame_mode))
	_button("Gravity", Rect2(926, 12, 151, 36), "Gravity study", atlas.open_gravity,
		"Select a body to compare multiple gravity sources with a coast and the atlas. The flight stays unchanged.")
	_button("Back", Rect2(1089, 12, 177, 36), "Back to flight   Esc", atlas.back.emit)
	_picker_mount(_picker, "Destination", Rect2(942, 77, 212, 35), _target)
	_picker.tooltip_text = "Choose a moving body or another flight as the target"
	_button("Focus", Rect2(1160, 77, 90, 35), "Focus", atlas.focus.bind("target"),
		"Center the map on the selected body or companion without changing pilot authority")
	for i in TABS.size():
		_button(TABS[i], Rect2(942 + i * 104, 124, 99, 34), TABS[i], tab.bind(TABS[i]))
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
	_button("Refine", Rect2(942, 472, 150, 35), "Fly rehearsal", atlas.refine,
		"Test the burns on a copy of the ship and refine the trajectory. The live clock and fuel stay unchanged.")
	_button("Review", Rect2(1100, 472, 150, 35), "Review burns", atlas.review,
		"Inspect the proposed burns in the burn planner before changing the schedule")
	_picker_mount(_event, "Events", Rect2(942, 555, WIDTH, 34), _select_event)
	_button("Plan", Rect2(942, 600, WIDTH, 41), "Plan burn   N", atlas.plan)
	UI.paint(_buttons.Plan, UI.SEA, UI.DARK)
	_ruler.name = "Ruler"
	_ruler.position = SLIDER.position
	_ruler.size = SLIDER.size
	_ruler.mouse_filter = Control.MOUSE_FILTER_STOP
	_ruler.mouse_default_cursor_shape = Control.CURSOR_HSPLIT
	_ruler.gui_input.connect(_scrub)
	add_child(_ruler)
	_edit("Time", Rect2(103, 653, 118, 35), "0", "Inspect a precise time in seconds from the last flight tick")
	_button("Now", Rect2(227, 653, 66, 35), "Now", atlas.inspect.bind(0.0, false))
	_edit("Span", Rect2(407, 653, 115, 35), "3600", "Forecast duration in seconds")
	_button("Advance", Rect2(547, 653, 199, 35), "Advance to pin", atlas.jump, "Advance the live range clock by the selected delay")
	_button("Play", Rect2(754, 653, 139, 35), "Play   Space", func(): atlas.play_requested.emit(not atlas.running))
	visibility_changed.connect(func(): _drag = false)
	tab("Orbit")


func _number(id: String) -> float:
	return Decimal.read(_labels[id].text)


func revert(edit: LineEdit) -> void:
	var id := str(edit.name)
	if _previous.has(id):
		edit.text = _previous[id]


func _commit(id: String) -> void:
	if not atlas.ship or not is_visible_in_tree() or _previous.get(id) == _labels[id].text:
		return
	var value := _number(id)
	if id == "Span":
		if _labels[id].text != _decimal(atlas.span_s):
			atlas.duration(value)
	elif id == "Time":
		if not is_finite(value) or value < 0:
			atlas.warning = "Enter a nonnegative inspection time."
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


func events() -> void:
	_event.clear()
	_event.add_item("Inspect event   /   %d" % atlas.marks.size())
	for mark in atlas.marks:
		var copy: String = mark.get("title", Ink.CAPTIONS.get(mark.kind, mark.kind))
		if mark.get("destination", ""):
			copy += "  " + mark.destination.capitalize()
		_event.add_item("%s   ·   %s" % [copy, Titles.delay(mark.time_s)])
	_event.disabled = atlas.marks.is_empty()
	_event.select(0)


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
	if _drag and event is InputEventMouse:
		atlas.inspect(clampf(event.position.x / SLIDER.size.x, 0, 1) * atlas.end_s, true)


func tab(id: String) -> void:
	section = id
	for which in TABS:
		UI.paint(_buttons[which], Color("1c494a") if id == which else Color("172e41"), UI.SEA if id == which else UI.SUB)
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


func refresh() -> void:
	if not atlas.ship or not _buttons:
		return
	for i in _picker.item_count:
		var item = _picker.get_item_metadata(i)
		if (item is String and atlas.selects_body(item)) or (item is int and item == atlas.target_index):
			_picker.select(i)
			break
	for key in ["Local", "Moons", "System"]:
		var active: bool = atlas.frame_mode == key.to_lower()
		UI.paint(_buttons[key], Color("1b4949") if active else UI.EDGE, UI.SEA if active else UI.TEXT)
	var busy: bool = atlas.working()
	_buttons.Gravity.disabled = busy or not atlas.can_study()
	_buttons.Plan.disabled = atlas.reading.is_empty()
	_buttons.Plan.text = ("Plan burn at pin   N" if atlas.cursor_s > 0 else "Plan burn now   N") if atlas.reading else "Select a primary flight to plan"
	_buttons.Play.text = "Pause   Space" if atlas.running else "Play   Space"
	_buttons.Advance.disabled = not atlas.pinned or atlas.delay_s() <= 0.0
	_buttons.Nearest.disabled = atlas.nearest.is_empty()
	_buttons.Passes.disabled = busy or not atlas.can_scan()
	for key in ["AN", "DN"]:
		var event: Dictionary = atlas.nodes.get("ascending" if key == "AN" else "descending", {})
		_buttons[key].disabled = not event or event.time_s > atlas.coast.legs.front().finish_s
		_buttons[key].text = key + ("  " + Titles.delay(event.time_s) if not _buttons[key].disabled else "   —")
	_buttons.Find.disabled = busy or atlas.primary == "local" or atlas.target_index >= 0
	_buttons.Compare.disabled = busy or not atlas.can_compare()
	_buttons.Refine.disabled = not atlas.solution or atlas.solution.get("finite", false)
	var label := "Fly rehearsal"
	if atlas.solution.get("finite", false):
		label = "Rehearsed" if atlas.solution.converged else "Off target"
	_buttons.Refine.text = "Cancel trial" if busy else label
	_buttons.Review.disabled = not atlas.solution or busy or atlas.reading.is_empty()
	if not _labels.Time.has_focus():
		_labels.Time.text = _decimal(atlas.cursor_s)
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
	return Titles.distance(value) if value != null else "—"


func _orbit() -> void:
	var e: Dictionary = atlas.orbit_snapshot()
	if not e:
		return
	var label: String = e.kind + ("   ·   firing" if e.firing else "")
	_text(944, 191, "%s    /    %s" % [e.primary.capitalize(), label], 18, UI.SEA, WIDTH)
	_row(222, "Apoapsis", _distance(e.apo_m))
	_row(247, "Periapsis", _distance(e.peri_m), UI.RED if e.peri_m != null and e.peri_m < 0.0 else UI.TEXT)
	_row(272, "Period", Titles.delay(e.period_s).substr(1) if e.period_s != null else "—")
	_row(297, "Inclination", _angle(e.inclination_deg))
	_row(322, "Eccentricity", "%.6f" % e.eccentricity if e.eccentricity != null else "—")
	_row(347, "Semimajor axis", _distance(e.axis_m))
	_row(372, "Ascending node", _angle(e.raan_deg))
	if e.peri_longitude_deg != null:
		_row(397, "Peri. longitude", _angle(e.peri_longitude_deg))
	else:
		_row(397, "Arg. of periapsis", _angle(e.argument_deg))
	if e.true_anomaly_deg != null:
		_row(422, "True anomaly", _angle(e.true_anomaly_deg))
	elif e.argument_latitude_deg != null:
		_row(422, "Arg. of latitude", _angle(e.argument_latitude_deg))
	else:
		_row(422, "True longitude", _angle(e.longitude_deg))
	_row(447, "Specific energy", "%.4f MJ/kg" % (e.energy_m2ps2 / 1e6) if e.energy_m2ps2 != null else "—")
	if e.excess_mps != null:
		_row(472, "Excess speed", "%.2f m/s" % e.excess_mps, UI.SUN)
	else:
		_row(472, "Semilatus rectum", _distance(e.semilatus_m))
	_note(504, "Angles follow the orbital pole from the epoch meridian. A dash marks an undefined value.")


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


func _transfer_view() -> void:
	_text(943, 186, "Capture altitude · km", 13, UI.SUB)
	_text(1101, 186, "Earliest delay · s", 13, UI.SUB)
	var offer: Dictionary = atlas.solution
	if not offer:
		_note(308, "Choose a destination and find a departure window. The estimate follows the crossing of a moving gravity boundary.", UI.SUB, 4)
		_note(394, "Fly a rehearsal on a copy of the ship. Review the result before changing your plan.", UI.SUB, 4)
		return
	_text(944, 304, ("Engine rehearsal" if offer.finite else "Impulse estimate") + "   /   " + offer.destination.capitalize(), 16, UI.SUN, WIDTH)
	if offer.nodes.size() > 2:
		_row(323, "Depart   T+", "%.2f s" % offer.nodes.front().epoch_s)
		_row(341, "Correct   T+", "%.2f s" % offer.nodes[1].epoch_s)
	else:
		_row(331, "Depart   T+", "%.2f s" % offer.nodes.front().epoch_s)
	_row(359, "Capture   T+", "%.2f s" % offer.nodes.back().epoch_s)
	_row(379, "Required Δv", "%.2f m/s" % offer.required_mps, UI.RED if offer.required_mps > offer.available_mps else UI.TEXT)
	_row(403, "Available Δv", "%.2f m/s" % offer.available_mps)
	_row(427, "Propellant", "%.2f kg" % offer.fuel_kg if offer.available_mps else "—")
	_row(451, "Low point", _distance(offer.periapsis_m))
	var status := "Position error   " + _distance(offer.distance_m) + "   ·   %.3f m/s" % offer.speed_mps
	if atlas.working():
		status = "Rehearsing on a copy of the ship…"
	_text(944, 535, status, 13, UI.SUN if offer.finite and not offer.converged else UI.SUB, WIDTH)


func _timeline() -> void:
	var value: Dictionary = atlas.prediction().at(atlas.cursor_s)
	if not value:
		value = atlas.coast.at(atlas.cursor_s)
	var label := "PIN" if atlas.pinned else ("PREVIEW" if atlas.cursor_s > 0.0 else "NOW")
	_text(31, 600, label + "    " + Titles.delay(atlas.cursor_s), 15, UI.SUN if atlas.pinned else UI.SEA, 206)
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
	_text(31, 675, "Delay · s", 14, UI.SUB)
	_text(324, 675, "Span · s", 14, UI.SUB)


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
		notice = "This trial missed the requested orbit. Review altitude and speed errors before using the burns."
	elif atlas.solution.get("finite", false):
		notice = "The map follows the rehearsed burns. Review opens the burn planner."
	elif atlas.solution:
		notice = "The map shows an impulse estimate. Review opens the burn planner."
	elif atlas.ship.state.thrust_n > 0.0 or atlas.ship.state.density_kg_m3 > 0.0:
		notice = "Gravity only after cutoff. Drag, lift and steering can change this path."
	_note(666, atlas.warning if atlas.warning else notice, UI.RED if atlas.warning else UI.SUB, 3)
