extends Control
## The expanded chart owns the camera and its gesture surfaces. Native buttons
## provide the only extra input here, so the flight host still guards staging.
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
const ORDER := ["CONTACT", "ENTRY", "EXIT", "AP", "PE"]
const INK := Color("0c1825f5")
const EDGE := 18.0
const HEIGHT := 34.0

# A host with its own selection inspector can show the pinned value there.
var show_pinned_reading := true
var reserved := Rect2()
var reading_filter: Callable
var delay_text: Callable = Titles.delay
var _chart
var _report: Control
var _surface: Control
var _drag_owner: Mark
var _ship
var _stamp := []
var _chosen := ""
var _marks := {}


class Mark extends Button:
	var point := Vector2.ZERO
	var outside := false
	var selected := false
	var _previous
	var _frame := []
	var _pointer := Vector2.ZERO
	var _rolled := false
	var _detail := ""

	func watch(chart, at: Vector2) -> void:
		end_hold()
		if name in [&"AP", &"PE"] and not chart.pinned and chart.coast and chart.coast.period_s != null:
			_previous = chart.coast
			_frame = [chart.primary_name, chart.tracking, chart.pass_index]
			_pointer = position + at

	func end_hold() -> void:
		_previous = null
		_rolled = false
		if _detail:
			_present(false)
			_detail = ""

	func _notification(what: int) -> void:
		if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			end_hold()

	func follow(chart, detail: String) -> void:
		if not _previous:
			return
		var orbit = chart.coast
		if chart.pinned or orbit.period_s == null or orbit.epoch_s < _previous.epoch_s \
				or _frame != [chart.primary_name, chart.tracking, chart.pass_index] \
				or not _previous.events.has(name) or not orbit.events.has(name):
			end_hold()
			return
		# The solve can drift slightly between ticks. Look for a wrap of
		# the first occurrence, even when displaying a later revolution.
		var elapsed: float = orbit.epoch_s - _previous.epoch_s
		var left: float = _previous.events[name].time_s
		var jump: float = elapsed + orbit.events[name].time_s - left
		if elapsed > 0 and elapsed >= left and jump > _previous.period_s / 2:
			_rolled = true
		_previous = orbit
		_detail = detail

	func moved(at: Vector2) -> void:
		_pointer = position + at
		refresh_cue()

	func refresh_cue() -> void:
		if _rolled:
			_present(_has_point(_pointer - position))

	func _present(next: bool) -> void:
		text = "" if next else name
		accessibility_description = _detail + (". Next pass. Release here to pin it." if next else ". Pin this forecast event")
		queue_redraw()

	func _draw() -> void:
		# A near-black edge keeps the white ring distinct over sky and terrain.
		if has_focus(true):
			var edge := UI.box(Color.TRANSPARENT, 12, Color("020812"))
			edge.set_border_width_all(2)
			draw_style_box(edge, Rect2(Vector2.ZERO, size).grow(5))
		if _rolled and text.is_empty():
			var font := get_theme_font("font")
			# Leave the lower right clear for the hand over the centre.
			draw_string(font, Vector2(0, 12), "Next", HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, UI.TEXT)
			draw_string(font, Vector2(0, 24), name, HORIZONTAL_ALIGNMENT_CENTER, 26, 15, Titles.COLORS[name])

	# Pick the plotted dot or its label. Coincident events always have
	# separate, non-overlapping labels and distinct keyboard targets.
	func _has_point(at: Vector2) -> bool:
		return Rect2(Vector2.ZERO, size).has_point(at) or get_parent().nearest(position + at) == self

	func style(active: bool, tint: Color) -> void:
		if visible and active == selected:
			return
		selected = active
		UI.paint(self, UI.SUN if active else INK, UI.DARK if active else tint)
		if not active:
			add_theme_stylebox_override("normal", UI.box(INK, 8, Color(tint, 0.65)))
		var ring := UI.box(Color.TRANSPARENT, 10, Color.WHITE)
		ring.set_expand_margin_all(3.0)
		ring.set_border_width_all(2)
		add_theme_stylebox_override("focus", ring)


func mount(deck: Control) -> void:
	if _chart:
		return
	_chart = deck.get_node("Chart")
	_report = deck.get_node("Report")
	_surface = _chart.get_node("OrbitalView/Plot")
	name = "Events"
	position = _surface.position
	size = _surface.size
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in ORDER:
		var mark := Mark.new()
		mark.name = id
		mark.hide()
		mark.add_theme_font_size_override("font_size", 15)
		mark.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mark.mouse_force_pass_scroll_events = false
		mark.pressed.connect(_pin.bind(id))
		mark.button_up.connect(mark.end_hold)
		mark.gui_input.connect(_on_input.bind(mark))
		for change in [mark.focus_entered, mark.focus_exited, mark.mouse_entered, mark.mouse_exited]:
			change.connect(queue_redraw)
		_marks[id] = mark
		add_child(mark)
	_report.visibility_changed.connect(_visibility)
	visibility_changed.connect(_visibility)
	_surface.get_parent().add_child(self)
	_visibility()


func _exit_tree() -> void:
	if is_instance_valid(_chart) and is_instance_valid(_chart._plot):
		if _drag_owner:
			_retire(_drag_owner)
		_chart._plot.compact_events = false


func _visibility() -> void:
	var enabled := is_visible_in_tree() and not _report.visible
	_chart._plot.compact_events = enabled
	set_process(enabled)
	_stamp.clear()
	if enabled:
		_refresh()
	else:
		for mark in _marks.values():
			_retire(mark)
		queue_redraw()


func _retire(mark: Mark) -> void:
	# Hiding the button cancels its pending click. If the button started
	# a right drag it will also miss the release, so end only that drag.
	if _drag_owner == mark:
		if _chart._drag == MOUSE_BUTTON_RIGHT:
			_chart._drag = MOUSE_BUTTON_NONE
		_drag_owner = null
	mark.end_hold()
	mark.hide()


func _available() -> bool:
	return is_visible_in_tree() and not _report.visible and _chart.coast != null and _chart.end_s > 0.0


func _process(_delta: float) -> void:
	_refresh()


func event_at_pin() -> String:
	if not _available() or not _chart.pinned or _chart.probe.is_empty():
		return ""
	var t: float = _chart.probe.time_s
	if _chart.markers.has(_chosen) and _chart.markers[_chosen].time_s == t:
		return _chosen
	for id in _chart.markers:
		if _chart.markers[id].time_s == t:
			return id
	return ""


func _pin(id: String) -> void:
	if not _available() or _chart._ship != _ship or not _chart.markers.has(id):
		return
	_refresh()
	if not _marks[id].visible:
		return
	# These are the solved events for the displayed pass, including later
	# revolutions. No pixel interpolation, re-framing or change to the clock.
	_chosen = id
	_chart.probe = _chart.markers[id]
	_chart.pinned = true
	_chart._render()
	_refresh()


func _on_input(event: InputEvent, mark: Mark) -> void:
	# The compact flight host consumes A and B before GUI dispatch. A chart
	# mounted on its own has no gamepad binding for ui_accept.
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		mark.moved(event.position)
	if event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B]:
		mark.accept_event()
		if event.pressed:
			if event.button_index == JOY_BUTTON_A:
				mark.pressed.emit()
			else:
				mark.release_focus()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		mark.release_focus()
		if event.pressed:
			mark.watch(_chart, event.position)
		else:
			mark.end_hold()
	elif event is InputEventMouseButton or (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		# Preserve wheel zoom and right-drag rotation over the label.
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			mark.release_focus()
			_drag_owner = mark if event.pressed else null
		var local: InputEventMouse = event.duplicate()
		local.position += mark.position
		_surface.gui_input.emit(local)
		if _chart._drag != MOUSE_BUTTON_RIGHT:
			_drag_owner = null


func nearest(at: Vector2) -> Mark:
	var best: Mark
	var radius := 11.0
	for mark in _marks.values():
		if mark.visible and not mark.outside:
			var d := at.distance_to(mark.point)
			if d < radius:
				radius = d
				best = mark
	return best


func _project(sample: Dictionary) -> Vector2:
	return (_chart.project(sample) - _chart.PLOT.position) * (size.x / _chart.PLOT.size.x)


func _refresh() -> void:
	var pin := event_at_pin()
	# A shorter window can retain all its events. A rotated track can even
	# refit at the same horizon when contact limits a request for more time.
	var stamp := [_chart._ship, _chart.coast, _chart.markers, _chart.end_s, _chart.pass_index,
		_chart._origin, _chart._scale, _chart.zoom, _chart._pan, _chart._spin, _chart.tracking, pin]
	if stamp == _stamp:
		return
	_stamp = stamp
	var changed: bool = _ship != _chart._ship
	_ship = _chart._ship
	var bounds := Rect2(Vector2.ZERO, size).grow(-6.0)
	var blocked: Array[Rect2] = [Rect2(0, size.y - 50, 295, 50)]
	for id in ORDER:
		var mark: Mark = _marks[id]
		if not _available() or not _chart.markers.has(id):
			_retire(mark)
			continue
		var event: Dictionary = _chart.markers[id]
		var point := _project(event)
		mark.outside = not bounds.has_point(point)
		# Keep the hazards visible at the edge even when panned away.
		if mark.outside and id not in ["ENTRY", "CONTACT"]:
			_retire(mark)
			continue
		if changed:
			_retire(mark)
		mark.point = point.clamp(bounds.position, bounds.end)
		blocked.append(Rect2(mark.point, Vector2.ZERO).grow(EDGE))
		var title: String = Titles.NAMES[id]
		var delay: String = delay_text.call(event.time_s)
		var detail := delay + " from now. Centre altitude " + Titles.map_distance(event.altitude_m)
		mark.follow(_chart, detail)
		mark.text = id if id in ["AP", "PE"] else title + "   " + delay
		mark.accessibility_name = title
		mark.accessibility_description = detail + (". Pinned" if pin == id else ". Pin this forecast event")
		if mark.outside:
			mark.accessibility_description += ". Outside view"
		mark.style(pin == id, Titles.COLORS[id])
		mark.show()
	if _available():
		blocked.append(Rect2(_project(_chart.coast.initial), Vector2.ZERO).grow(26))
		for id in ORDER:
			var mark: Mark = _marks[id]
			if not mark.visible:
				continue
			var width := mark.get_theme_font("font").get_string_size(mark.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			mark.size = Vector2(maxf(48.0, ceilf(width) + 22), HEIGHT)
			mark.position = _place(mark, blocked)
			mark.refresh_cue()
			blocked.append(mark.get_rect().grow(7))
	queue_redraw()


func _place(mark: Mark, blocked: Array[Rect2]) -> Vector2:
	# Prefer a short leader perpendicular to the visible path. With a crowd
	# try all four sides before falling back to a free row.
	var p := mark.point
	var pad := 32 if p.distance_to(_project(_chart.coast.initial)) < 50 else 20
	var dx := (mark.size.x / 2 + pad) * (-1 if p.x < size.x / 2 else 1)
	var dy := (mark.size.y / 2 + pad) * (-1 if p.y < size.y / 2 else 1)
	var x := Vector2(dx, 0)
	var y := Vector2(0, dy)
	var path: Dictionary = _chart.traces[0]
	var i: int = path.points.bsearch_custom(_chart.markers[mark.name], func(a, b): return a.time_s < b.time_s)
	var delta := Vector2.ZERO
	if path.screen.size() >= 2:
		i = clampi(i, 1, path.screen.size() - 1)
		delta = path.screen[i] - path.screen[i - 1]
	var horizontal := absf(delta.x) > absf(delta.y)
	var offsets := [y, -y, x, -x] if horizontal else [x, -x, y, -y]
	for offset in offsets:
		var corner := (p + Vector2(offset) - mark.size / 2).round()
		var rect := Rect2(corner.clamp(Vector2.ONE * 10, size - mark.size - Vector2.ONE * 10), mark.size)
		if not blocked.any(func(box): return rect.intersects(box)):
			return rect.position
	var rows := [p.y]
	for box in blocked:
		rows.append(box.position.y - mark.size.y / 2)
		rows.append(box.end.y + mark.size.y / 2)
	var best := Vector2.ZERO
	var score := INF
	for column in [p.x + dx, p.x, p.x - dx]:
		for row in rows:
			var corner := (Vector2(column, row) - mark.size / 2).round()
			var top := corner.clamp(Vector2.ONE * 10, size - mark.size - Vector2.ONE * 10)
			var rect := Rect2(top, mark.size)
			var distance := p.distance_squared_to(rect.get_center())
			if distance < score and not blocked.any(func(box): return rect.intersects(box)):
				best = top
				score = distance
	return best


func _reading_rect(width: float) -> Rect2:
	# The reading is normally in the lower right. Keep it clear of the
	# ship and all selectable markers as the plot pans underneath it.
	var boxes := [Rect2(_project(_chart.coast.initial), Vector2.ZERO).grow(28)]
	if reserved.has_area():
		boxes.append(reserved.grow(6))
	for mark in _marks.values():
		if mark.visible:
			boxes.append(mark.get_rect().grow(6))
			boxes.append(Rect2(mark.point, Vector2.ZERO).grow(18))
	# Long delays and Gm values can outgrow the upper-left gap.
	# Try the right edge first, then work down the other side.
	for side in 2:
		var x := size.x - width - 14 if side == 0 else 14.0
		for step in range(0, int(size.y) - 62, 48):
			var y := int(size.y) - 52 - step if side == 0 else 14 + step
			var box := Rect2(x, y, width, 38)
			if not boxes.any(func(r): return box.intersects(r)) \
					and (not reading_filter.is_valid() or reading_filter.call(box)):
				return box
	return Rect2()


func _draw() -> void:
	if not _available():
		return
	var focus := ""
	var hover := ""
	var ship := _project(_chart.coast.initial)
	for id in ORDER:
		var mark: Mark = _marks[id]
		if not mark.visible or not _chart.markers.has(id):
			continue
		if mark.has_focus():
			focus = id
		if mark.is_hovered():
			hover = id
		var tint: Color = Titles.COLORS[id]
		var r := mark.get_rect()
		var end := mark.point.clamp(r.position, r.end)
		var near := mark.point.distance_to(ship) < 25
		var start := ship + ship.direction_to(end) * 23 if near else mark.point
		draw_line(start, end, UI.DARK, 3.5, true)
		draw_line(start, end, tint, 1.5, true)
		if mark.outside:
			var tip := _project(_chart.markers[id])
			var side := start.direction_to(tip)
			var wing := side.orthogonal() * 6
			draw_colored_polygon(PackedVector2Array([start + side * 5, start - side * 5 + wing, start - side * 5 - wing]), tint)
		elif not near:
			draw_circle(mark.point, 6, UI.DARK)
			draw_circle(mark.point, 4, tint)
	var selected := event_at_pin()
	var key := focus if focus else (hover if hover else selected)
	if not show_pinned_reading and key == selected:
		return
	if key and _marks[key].visible and _chart.markers.has(key):
		var row: Dictionary = _chart.markers[key]
		var reading: String = Titles.NAMES[key] + "    " + delay_text.call(row.time_s) + "    ·    " + Titles.map_distance(row.altitude_m)
		if key == selected:
			reading += "    ·    Pinned"
		var font := ThemeDB.fallback_font
		var width := ceilf(font.get_string_size(reading, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) + 32
		var panel := _reading_rect(width)
		if not panel.has_area():
			return
		draw_style_box(UI.box(INK, 8, UI.EDGE), panel)
		draw_string(font, panel.position + Vector2(16, 25), reading, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.TEXT)
