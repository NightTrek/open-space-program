extends Control
## The local chart owns the camera, clock and pin. Use its reference axes
## to project the system at the same solved instant as the active craft.
const Origins = preload("res://core/astrodynamics/origins.gd")
const System = Origins.System
const UI = preload("res://client/program/palette.gd")
const TINT := {"star": Color("ffda8d"), "vela": Color("82cbff"),
	"skein": Color("ced4e6"), "orra": Color("ffaf7c")}
var points := {}
var _chart
var _view
var _stamp := []
var _primary := ""
var _density := 0.0
var _wide := false
var _links := {}
var _titles := {}
var _sources := {}
var _ship
var _pivot := ""
var _anchor := Vector2.ZERO
var _pan := Vector2.ZERO
var _zoom := 1.0
var _axes := []
var _drag_owner: Control
var _tracks: Control


class WorldName extends Button:
	var id: String

	# The disk and name share one action, focus stop and accessible label.
	func _has_point(at: Vector2) -> bool:
		return Rect2(Vector2.ZERO, size).has_point(at) or get_parent()._disk(position + at) == id


func mount(view: Control) -> void:
	_view = view
	_chart = view._chart
	name = "Worlds"
	position = view.plot_rect.position
	size = view.plot_rect.size
	clip_contents = true
	mouse_force_pass_scroll_events = false
	gui_input.connect(_gesture.bind(self))
	hide()
	view.add_child(self)
	# Keep the ship, pin, hazards and scale above all planetary strokes.
	# This sibling uses the same plot-local pixels as the labels and hits.
	_tracks = Control.new()
	_tracks.name = "PlanetTracks"
	_tracks.position = position
	_tracks.size = size
	_tracks.clip_contents = true
	_tracks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracks.draw.connect(_draw_tracks)
	_tracks.hide()
	_chart.add_child(_tracks)
	_chart.move_child(_tracks, _chart._plot.get_index())
	tree_exiting.connect(_tracks.queue_free)
	var scale := UI.button(self, "Scale", Rect2(18, 16, 138, 36), "All worlds", _reframe, false, 15)
	_wire(scale)
	for id in ["skein", "vela", "orra"]:
		var link := WorldName.new()
		link.id = id
		link.name = id.capitalize()
		link.text = id.capitalize()
		link.size = Vector2(82, 35)
		link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		link.add_theme_font_size_override("font_size", 15)
		link.pressed.connect(_open.bind(id))
		link.hide()
		add_child(link)
		_wire(link)
		link.add_theme_color_override("font_color", TINT[id])
		link.add_theme_stylebox_override("normal", UI.box(Color("0a1926f5"), 8, Color(TINT[id], 0.53)))
		link.tooltip_text = "Pause and inspect a transfer to " + id.capitalize() + " in the orbital atlas."
		link.accessibility_description = link.tooltip_text
		_links[id] = link
	visibility_changed.connect(_visibility)
	_connect_camera.call_deferred()


func _connect_camera() -> void:
	for id in ["Fit", "Ship", "Frame"]:
		_view.get_node(id).pressed.connect(_unlock)


func _unlock() -> void:
	_pivot = ""


func _wire(button: Button) -> void:
	_view._quiet(button)
	button.mouse_force_pass_scroll_events = false
	button.gui_input.connect(_gesture.bind(button))


func obstructs(rect: Rect2) -> bool:
	if not is_visible_in_tree():
		return false
	var box := Rect2(rect.position - position, rect.size)
	if box.grow(6.0).intersects($Scale.get_rect()):
		return true
	# Captions move to avoid the action. Use only the fixed positions of
	# the disks here so the action does not jump as those captions move.
	for id in points:
		if _visible_disk(id):
			var centre: Vector2 = points[id]
			var near := centre.clamp(box.position, box.end)
			if centre.distance_to(near) <= maxf(12.0, _radius(id)) + 6.0:
				return true
	return false


func _foreground(at: Vector2) -> bool:
	# Plot draws the ship and the selected point above the planet disks.
	# Compare in its own units so the hit follows the scaled glyph.
	if not _chart.coast:
		return false
	var p: Vector2 = at / _view._factor + _chart.PLOT.position
	var here: Vector2 = _chart.project(_chart.coast.initial)
	var chosen: bool = _chart.pinned and not _chart.probe.is_empty()
	if _chart.PLOT.grow(-8.0).has_point(here) and p.distance_to(here) <= 13.0:
		return true
	if chosen:
		var mark: Vector2 = _chart.project(_chart.probe)
		if _chart.PLOT.grow(-6.0).has_point(mark):
			if mark.distance_to(here) < 4.0:
				return p.distance_to(here) <= 16.5
			return p.distance_to(mark) <= 10.0
	return false


func _disk(at: Vector2) -> String:
	# A large disk can extend under a different button or caption.
	if $Scale.get_rect().has_point(at) or _foreground(at):
		return ""
	for box in _titles.values():
		if box.has_point(at):
			return ""
	var best := ""
	var distance := INF
	for id in points:
		if id == _primary or not _visible_disk(id):
			continue
		var d := at.distance_to(points[id])
		if d < distance and d <= maxf(_radius(id), 12.0):
			best = id
			distance = d
	return best


func _has_point(at: Vector2) -> bool:
	# A passive world, e.g. while an offer is open, must not repin
	# the flight underneath it. Leave the rest of the plot transparent.
	if not Rect2(Vector2.ZERO, size).has_point(at):
		return false
	if $Scale.get_rect().has_point(at) or _disk(at):
		return true
	for id in _titles:
		if _titles[id].has_point(at):
			return true
	return false


func _get_tooltip(at: Vector2) -> String:
	var id := _disk(at)
	for key in _titles:
		if _titles[key].has_point(at):
			id = key
	if not _links.has(id) or id == _primary:
		return ""
	if _offer():
		return "Review the current transfer in Atlas."
	if not _direct(id):
		return "Transfer to Vela first."
	return ""


func _gesture(event: InputEvent, source: Control) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			source.release_focus()
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_drag_owner = source if event.pressed else null
		elif event.button_index not in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
			return
	elif not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		return
	var mapped: InputEventMouse = event.duplicate()
	if source != self:
		mapped.position += source.position
	_view._inspect(mapped, false)
	if _chart._drag != MOUSE_BUTTON_RIGHT:
		_drag_owner = null


func cancel_press() -> void:
	for button in get_children():
		if button.is_pressed():
			button.disabled = true
			button.disabled = false


func _end_drag() -> void:
	# A hidden right-drag owner will not receive the release.
	if _drag_owner and _chart._drag == MOUSE_BUTTON_RIGHT:
		_chart._drag = MOUSE_BUTTON_NONE
	_drag_owner = null


func _retire(link: Button) -> void:
	if _drag_owner == link:
		_end_drag()
	if link.is_pressed():
		link.disabled = true
		link.disabled = false
	link.hide()


func _visibility() -> void:
	if is_instance_valid(_tracks):
		_tracks.visible = is_visible_in_tree() and not points.is_empty()
	if not is_visible_in_tree():
		cancel_press()
		_end_drag()
		_stamp.clear()


func _frame() -> String:
	if not _view._available() or _chart.tracking or _view._deck.pages.current:
		return ""
	var line = _view._deck.session.line
	if line.active() != _chart._ship:
		return ""
	var key: Dictionary = line.primary_key()
	if Origins.frame_environment(key) != _chart._ship.state.environment:
		return ""
	return key.get("body_id", "")


func _offer() -> bool:
	var atlas = _view._deck.get_node_or_null("Atlas")
	return atlas != null and not atlas.solution.is_empty() and atlas.ship == _chart._ship \
		and atlas.primary == _primary and atlas.clock_s == _view._deck.session.line.clock_s


func refresh() -> void:
	var frame := _frame()
	var factor: float = _chart._scale * _chart.zoom * _view._factor
	if _chart.tracking or _chart._ship != _ship or (frame and frame != _primary) \
			or (_chart.zoom == 1.0 and _chart._pan == Vector2.ZERO):
		_unlock()
	# A wheel gesture can move the entire framed body offscreen.
	# Keep the pivot until an explicit camera change so reversing the
	# wheel still works from another primary's reference frame.
	# In close orbit, Help offers the same camera button without
	# projecting planets, tracks or labels over the local forecast.
	var valid := not frame.is_empty() and is_finite(factor) and factor > 0.0
	var close: bool = valid and not _pivot and factor * System.BODIES[frame].radius_m > 108.0
	if not valid or (close and not _view._show_help):
		hide()
		points.clear()
		return
	show()
	_ship = _chart._ship
	_primary = frame
	var prior := _offer()
	var stamp := [frame, _ship, _chart.coast, _chart._pan, _chart._spin, _chart._origin, factor,
		_view._events._stamp, _view._events.reserved, _view._deck.busy(), prior,
		_chart.probe if _chart.pinned else null]
	if _stamp == stamp:
		return
	_stamp = stamp
	_density = factor
	for id in System.BODIES:
		_sources[id] = System.state(id, _chart.coast.world_s, frame)
	if _pivot:
		_follow()
	_tracks.visible = not close
	points.clear()
	if not close:
		for id in _sources:
			points[id] = (_chart.project(_sources[id]) - _chart.PLOT.position) * _view._factor
	_wide = not close and _density * System.BODIES.orra.orbit_m <= size.y * 0.5 and _resolved("orra")
	$Scale.text = "Vela system" if _wide else "All worlds"
	$Scale.tooltip_text = "Frame " + ("Vela and Skein" if _wide else "the star and planets") + " without changing the pin or the clock."
	$Scale.accessibility_description = $Scale.tooltip_text
	_labels(prior)
	_tracks.queue_redraw()
	queue_redraw()


func _follow() -> void:
	# Rotate about the framed body even when it is millions of pixels
	# from the primary. Keep intentional pan and wheel-to-cursor zoom.
	var axes := [_chart.coast, _chart._spin, _chart._origin, _chart._scale]
	if _chart.zoom == _zoom and axes != _axes:
		var at: Vector2 = _chart.project(_sources[_pivot])
		var shift: Vector2 = _anchor + (_chart._pan - _pan) - at
		if shift.is_finite() and not shift.is_zero_approx():
			_chart._pan += shift
			_chart._render()
	_axes = axes
	_anchor = _chart.project(_sources[_pivot])
	_pan = _chart._pan
	_zoom = _chart.zoom


func _reframe() -> void:
	if not is_visible_in_tree() or _frame() != _primary or _ship != _chart._ship:
		return
	_view._cancel_selection_press()
	var centre := "vela" if _wide else "star"
	var radius: float = System.BODIES.skein.orbit_m if _wide else System.BODIES.orra.orbit_m
	_chart.zoom = (size.y * 0.40) / (radius * _view._factor * _chart._scale)
	_chart._pan += _chart.CENTRE - _chart.project(_sources[centre])
	_chart._render()
	_pivot = centre if centre != _primary else ""
	if _pivot:
		_zoom = 0.0
		_follow()
	_view._update()


func _direct(id: String) -> bool:
	# Atlas can offer a parent, child or sibling transfer. A journey
	# between Skein and Orra requires a separate Vela leg.
	var parent: String = System.BODIES[_primary].parent
	return id != _primary and (id == parent or System.BODIES[id].parent in [_primary, parent])


func _open(id: String) -> void:
	if not _links[id].is_visible_in_tree() or _frame() != _primary or _ship != _chart._ship \
			or _view._deck.busy() or _offer():
		return
	var focused: bool = _links[id].has_focus(true)
	var deck = _view._deck
	deck._atlas()
	var page = deck.pages.current
	if not page or page.name != "Atlas" or page.primary != _primary or page.ship != _ship or page.solution:
		return
	page.choose_target(id)
	page.focus("moons" if "skein" in [id, _primary] else "system")
	page.console.tab("Transfer")
	if focused:
		# Transfer has no starting focus of its own. Keep this visit
		# navigable without changing pointer entry or other Atlas pages.
		var back: Button = page.console.get_node("Back")
		back.grab_focus()
		var handle := _back_input.bind(back)
		back.gui_input.connect(handle)
		# Gravity study hides the Console within the same Atlas visit.
		page.visibility_changed.connect(func(): back.gui_input.disconnect(handle), CONNECT_ONE_SHOT)


func _back_input(event: InputEvent, back: Button) -> void:
	# Leave mapped presses to the native button. A raw A or B works
	# only here, with visible focus on this visit's return action.
	if not event is InputEventJoypadButton or not event.pressed or event.button_index not in [JOY_BUTTON_A, JOY_BUTTON_B]:
		return
	if event.is_action_pressed("ui_accept") or not back.has_focus(true) or not back.is_visible_in_tree() or back.disabled:
		return
	back.accept_event()
	back.pressed.emit()


func _overlaps(p: Vector2, radius: float) -> bool:
	# A planet can still fill the screen when its centre is off the plot.
	return p.is_finite() and p.distance_to(p.clamp(Vector2.ZERO, size)) <= radius


func _visible_disk(id: String) -> bool:
	if id == "skein" and _density * System.BODIES.skein.orbit_m < 24.0:
		return false
	return _overlaps(points[id], _radius(id))


func _resolved(id: String) -> bool:
	return _visible_disk(id) and Rect2(Vector2(8, 8), size - Vector2(16, 16)).has_point(points[id])


func _place_scale(blocked: Array[Rect2]) -> void:
	# Keep the control near its home corner, clear of the ship, pin
	# and event buttons. Its position must not depend on Plan burn,
	# which uses this rectangle to decide whether to dock.
	var scale_button: Button = $Scale
	var columns := [18.0, size.x - scale_button.size.x - 18.0]
	# A zoomed-in orbit can cross every slot on both edges. Only
	# close-up Help needs the extra columns over the map interior.
	if points.is_empty():
		# When the orbit blocks the right edge, event readings use the
		# top-left corner up to the notification strip. Keep it clear
		# even before hover so the button never jumps under the pointer.
		blocked.append(Rect2(14, 14, 318, 38).grow(6))
		var stride := scale_button.size.x + 20.0
		var offset := stride
		while columns[0] + offset < columns[1] - offset:
			columns.append(columns[0] + offset)
			columns.append(columns[1] - offset)
			offset += stride
	for x in columns:
		for y in range(16, int(size.y - scale_button.size.y), ceili(scale_button.size.y) + 12):
			var box := Rect2(Vector2(x, y), scale_button.size)
			if blocked.any(func(r): return r.intersects(box)):
				continue
			if points.is_empty() and not _view.Site.allows_reading(box, _chart, _view._events):
				continue
			if scale_button.position != box.position:
				cancel_press()
				scale_button.position = box.position
			return


func _labels(prior: bool) -> void:
	_titles.clear()
	var room := Rect2(Vector2.ZERO, size).grow(-10.0)
	var blocked: Array[Rect2] = [Rect2(0, size.y - 54, 300, 54), Rect2(332, 0, 616, 90)]
	for mark in _view._events.get_children():
		if mark.visible:
			blocked.append(mark.get_rect().grow(8.0))
			blocked.append(Rect2(mark.point, Vector2.ZERO).grow(18.0))
	blocked.append(Rect2(_view._events._project(_chart.coast.initial), Vector2.ZERO).grow(28.0))
	if _chart.pinned and not _chart.probe.is_empty():
		blocked.append(Rect2(_view._events._project(_chart.probe), Vector2.ZERO).grow(21.0))
	_place_scale(blocked)
	blocked.append($Scale.get_rect().grow(6.0))
	if _view._events.reserved.has_area():
		blocked.append(_view._events.reserved.grow(8.0))
	for id in points:
		if _visible_disk(id):
			blocked.append(Rect2(points[id], Vector2.ZERO).grow(_radius(id) + 5.0))
	for id in ["orra", "vela", "skein", "star"]:
		var link: Button = _links.get(id)
		var interactive: bool = link and _direct(id) and not prior and not _view._deck.busy()
		if points.has(id) and _resolved(id):
			var extent := link.size if interactive else Vector2(70, 26)
			var box := _place(points[id], extent, _radius(id) + 14.0, room, blocked)
			if box.has_area():
				_titles[id] = box
				blocked.append(box.grow(7.0))
		if link:
			if interactive and _titles.has(id):
				link.position = _titles[id].position
				link.show()
			else:
				_retire(link)


func _place(p: Vector2, extent: Vector2, pad: float, room: Rect2, blocked: Array[Rect2]) -> Rect2:
	for extra in [0.0, 22.0, 52.0, 88.0]:
		for dir in [Vector2(1,-1), Vector2(-1,-1), Vector2(1,1), Vector2(-1,1),
				Vector2.UP, Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT]:
			var pos: Vector2 = p + dir.normalized() * (pad + extra) + (dir - Vector2.ONE) * extent * 0.5
			var box := Rect2(pos.round(), extent)
			if room.encloses(box) and not blocked.any(func(r): return r.intersects(box)):
				return box
	return Rect2()


func _radius(id: String) -> float:
	return maxf(4.5, System.BODIES[id].radius_m * _density)


func _track(id: String) -> void:
	var world: Dictionary = System.BODIES[id]
	var r: float = world.orbit_m * _density
	if r < 20.0 or r > 3600.0:
		return
	var origin: Vector2 = points[world.parent]
	var x := Vector2(_chart._x[1], -_chart._y[1]) * r
	var y := Vector2(_chart._x[2], -_chart._y[2]) * r
	var path := PackedVector2Array()
	var samples := clampi(ceili(PI * sqrt(r * 2.0)), 80, 360)
	for i in samples + 1:
		var phase := TAU * i / samples
		path.append(origin + x * cos(phase) + y * sin(phase))
	_tracks.draw_polyline(path, Color(TINT[id], 0.48), 1.45, true)


func _draw_tracks() -> void:
	if not points:
		return
	for id in ["vela", "orra", "skein"]:
		_track(id)
	for id in points:
		if id == _primary or not _visible_disk(id):
			continue
		var p: Vector2 = points[id]
		var r := _radius(id)
		var color: Color = TINT[id]
		_tracks.draw_circle(p, r + 6.0, Color(color, 0.12), true, -1, true)
		_tracks.draw_circle(p, r + 2.0, Color(color, 0.29), true, -1, true)
		_tracks.draw_circle(p, r, color, true, -1, true)
		_tracks.draw_circle(p - Vector2.ONE * r * 0.23, r * 0.43, Color.WHITE.lightened(0.12), true, -1, true)
	for id in _titles:
		var p: Vector2 = points[id]
		var box: Rect2 = _titles[id]
		var end := p.clamp(box.position, box.end)
		var ink: Color = TINT[id]
		var start := p + p.direction_to(end) * _radius(id)
		_tracks.draw_line(start, end, Color(ink, 0.72), 1.2, true)


func _draw() -> void:
	for id in _titles:
		if not _links.has(id) or not _links[id].visible:
			var box: Rect2 = _titles[id]
			draw_string(ThemeDB.fallback_font, box.position + Vector2(0, 18), id.capitalize(),
				HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 15, TINT[id])
