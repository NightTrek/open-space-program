extends Control
## Orthographic projection and pointer gestures. Recenter before the
## float32 display conversion so zooming to a moon preserves local detail.
const System = preload("res://core/astrodynamics/system.gd")
const F = System.F
const Globes = preload("res://client/atlas/globes.gd")
const Ink = preload("res://client/atlas/ink.gd")
const DRAG_PX := 3.0
const INITIAL := Vector2(0.18, 0.47)
const BURN_DESCRIPTIONS := {
	"Proposal": "Transfer proposal shown. Schedule unchanged.",
	"Schedule": "Scheduled burns shown.",
}
var atlas
var burn_label := ""
var scale_px := 1.0
var bodies := []
var basis := Basis.IDENTITY
var x_axis := []
var y_axis := []
var depth := []
var _spin := INITIAL
var _center := F.ZERO.duplicate()
var _pole := [-1.0, 0.0, 0.0]
var _pressed := MOUSE_BUTTON_NONE
var _press_view := []
var _pressed_labels := {}
var _press_span := 0.0
var _press_coast
var _wheel_steps := 0.0
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _moved := false
var _globes := Globes.new()
var _ink := Ink.new()
var _scene := []
var _painted_scene := []
var _painted_target := ""
var _painted_labels := {}


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	_globes.size = size
	add_child(_globes)
	_ink.plot = self
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.size = size
	add_child(_ink)
	visibility_changed.connect(_release)
	mouse_exited.connect(_leave)


# The chart refills marks in place. Keep the orders, marks and screen
# positions from one draw together until the click is complete.
func _remember_labels() -> void:
	_painted_scene = _scene
	_painted_target = atlas.target_id
	_painted_labels = {
		"view": _pick_view(), "hits": _ink._hits, "peers": atlas.peers,
		"clock": atlas.clock_s, "span": atlas.span_s, "orders": atlas.reading.get("nodes", []),
		"marks": atlas.marks.duplicate(), "pixels": _ink._mark_pixels, "overview": _ink._overview,
		"cursor_s": atlas.cursor_s, "pinned": atlas.pinned,
	}


func _visible_labels() -> Dictionary:
	if _painted_labels.is_empty():
		return {}
	if _painted_labels.view == _pick_view() \
			and (atlas.running or _painted_labels.clock == atlas.clock_s):
		return _painted_labels
	# Fit may have changed the projection before the opening press.
	# Retire the hit boxes, but test burns where they were actually drawn.
	var labels := _painted_labels.duplicate()
	labels.disk_names = labels.hits
	labels.erase("hits")
	return labels


func _release() -> void:
	_pressed = MOUSE_BUTTON_NONE
	_press_view = []
	_pressed_labels = {}
	_press_span = 0.0
	_press_coast = null
	_wheel_steps = 0.0
	if not is_visible_in_tree():
		_painted_scene = []
		_painted_labels = {}


func _leave() -> void:
	if not atlas.pinned and atlas.ship and not _pressed:
		atlas.inspect(0.0, false)


func orient(view: String) -> void:
	_pole = atlas.coast.legs[0].coast.normal if view in ["Plane", "Edge"] else [-1.0, 0.0, 0.0]
	_spin = {"Plane": Vector2.ZERO, "Edge": Vector2(0, PI * 0.5), "Orbit": INITIAL}.get(view, INITIAL)
	_axes()
	refresh()


func _axes() -> void:
	var up := [0.0, 1.0, 0.0] if absf(_pole[1]) < 0.95 else [0.0, 0.0, 1.0]
	x_axis = F.cross(_pole, up)
	x_axis = F.scale(x_axis, 1.0 / F.norm(x_axis))
	y_axis = F.cross(x_axis, _pole)
	x_axis = F.rotate(F.spin(F.IDENTITY, y_axis, _spin.x), x_axis)
	y_axis = F.rotate(F.spin(F.IDENTITY, x_axis, _spin.y), y_axis)
	depth = F.cross(x_axis, y_axis)
	basis = Basis(F.vector(x_axis), F.vector(y_axis), F.vector(depth))


func _offset(p: Vector2, factor: float) -> Array:
	return F.add(F.scale(x_axis, p.x * factor), y_axis, -p.y * factor)


func fit(mode: String) -> void:
	_pole = [-1.0, 0.0, 0.0]
	_spin = INITIAL
	_axes()
	var body: Dictionary = System.BODIES.get(atlas.focus_id, {})
	var radius: float = body.get("radius_m", atlas.coast.legs.front().coast.radius_m)
	var extent := radius
	if mode in ["system", "moons"]:
		for b in System.BODIES.values():
			if b.parent == atlas.focus_id:
				extent = maxf(extent, b.orbit_m + b.radius_m)
	var xmin := -extent
	var xmax := extent
	var ymin := -extent
	var ymax := extent
	if mode in ["local", "transfer", "target"]:
		for path in atlas.rows:
			if mode == "local" and (path.role != "coast" or path.primary != atlas.primary):
				continue
			if mode == "transfer" and path.role != "plan":
				continue
			if mode == "target":
				if atlas.target_peer():
					if path.role != "peer" or path.index != atlas.peers.find(atlas.target_peer()):
						continue
				elif path.primary != atlas.focus_id:
					continue
			for sample in path.points:
				var p: Array = sample.position_m
				var x := F.dot(p, x_axis)
				var y := F.dot(p, y_axis)
				xmin = minf(xmin, x)
				ymin = minf(ymin, y)
				xmax = maxf(xmax, x)
				ymax = maxf(ymax, y)
	scale_px = minf((size.x - 194.0) / (xmax - xmin), (size.y - 113.0) / (ymax - ymin))
	_center = F.add(F.scale(x_axis, 0.5 * (xmax + xmin)), y_axis, 0.5 * (ymax + ymin))


func project(p: Array) -> Vector2:
	var d := F.add(p, _center, -1.0)
	return size * 0.5 + Vector2(F.dot(d, x_axis) * scale_px, -F.dot(d, y_axis) * scale_px)


func hidden(p: Array, at: Vector2) -> bool:
	for body in bodies:
		if body.radius >= 1.0 and body.inside and at.distance_squared_to(body.at) < body.radius * body.radius:
			if F.dot(p, depth) < body.z:
				return true
	return false


# The star is fixed at the inertial root. Subtract the inspected local
# position before normalization so a change of map focus cannot shift the
# apparent light. A direction at the star's centre is undefined.
func _sunlight(frame: String, epoch_s: float, p := F.ZERO) -> Dictionary:
	var light := System.state(atlas.destinations.root_id, epoch_s, frame)
	var ray := F.add(light.position_m, p, -1.0) if light else F.ZERO
	var distance := F.norm(ray)
	var radius: float = System.BODIES[atlas.destinations.root_id].radius_m
	return {"sun": F.scale(ray, 1.0 / distance) if distance else F.ZERO.duplicate(),
		"sun_distance_m": distance, "sun_radius_rad": asin(minf(1.0, radius / distance)) if distance else 0.0}


func refresh() -> void:
	if not is_visible_in_tree() or not atlas.ship or x_axis.is_empty():
		return
	# A transfer replaces the scheduled path on the plot, even if the
	# camera and epoch are unchanged. An isolated view can hide both.
	var label := ""
	if atlas.rows.any(func(path): return path.role == "plan"):
		label = "Proposal" if atlas.solution.has("nodes") else "Schedule"
	if label != burn_label:
		burn_label = label
		accessibility_description = BURN_DESCRIPTIONS.get(label, "")
	var epoch: float = atlas.coast.world_s + atlas.cursor_s
	var active: String = atlas.focus_id
	bodies.clear()
	var ship: Dictionary = atlas.prediction().at(atlas.cursor_s)
	if not ship:
		ship = atlas.coast.at(atlas.cursor_s)
	var observed := _sunlight(ship.primary, epoch, ship.position_m) if ship else _sunlight(active, epoch)
	var stamp := [_spin, _center, basis, scale_px, active, epoch, observed.sun]
	var bounds := Rect2(Vector2.ZERO, size)
	for id in System.BODIES:
		var b: Dictionary = System.BODIES[id]
		var state := System.state(id, epoch, active)
		if not state:
			continue
		var point := project(state.position_m)
		var radius: float = b.radius_m * scale_px
		var on_screen := bounds.grow(radius + 8.0).has_point(point)
		var light := _sunlight(id, epoch)
		var angular: Array = atlas.rotation_rps(id)
		var fixed := F.basis(F.spin(F.IDENTITY, angular, -epoch))
		state.merge(light)
		state.merge({"id": id, "at": point, "radius": radius, "inside": on_screen, "fixed": fixed,
			"epoch_s": epoch, "frame": active, "z": F.dot(state.position_m, depth),
			"ship_sun": observed.sun, "ship_sun_distance_m": observed.sun_distance_m,
			"ship_sun_radius_rad": observed.sun_radius_rad})
		bodies.append(state)
		if on_screen and radius >= 1.0:
			stamp.append([id, point, fixed])
	bodies.sort_custom(func(a, b): return a.z < b.z)
	if stamp != _scene:
		_scene = stamp
		_globes.project(bodies, basis, _spin, project(F.ZERO))
	_ink.queue_redraw()


func zoom_at(p: Vector2, factor: float) -> void:
	var adjusted := scale_px * factor
	if adjusted <= 0.0 or not Vector2(adjusted * 2.5e10, size.x / adjusted).is_finite():
		return
	var offset := _offset(p - size * 0.5, (1.0 - 1.0 / factor) / scale_px)
	_center = F.add(_center, offset)
	scale_px = adjusted
	refresh()


func _nearest_mark(at: Vector2, forecast) -> int:
	var found: int = _ink.diamond_index(at, forecast)
	if found >= 0:
		return found
	var best := 12.0
	for i in forecast.marks.size():
		var d := _ink.mark_pixel(forecast, i).distance_to(at)
		if d < best:
			best = d
			found = i
	return found


func _nearest(at: Vector2) -> float:
	var index := _nearest_mark(at, atlas)
	if index >= 0:
		return atlas.marks[index].time_s
	var best := 12.0
	var eta := -1.0
	for path in atlas.rows:
		if path.role == "peer" or path.points.size() < 2:
			continue
		var start := project(path.points[0].position_m)
		for i in range(1, path.points.size()):
			var finish := project(path.points[i].position_m)
			var line := finish - start
			if line.length_squared() > 0.0:
				var u := clampf((at - start).dot(line) / line.length_squared(), 0.0, 1.0)
				var distance := at.distance_to(start + line * u)
				if distance < best:
					best = distance
					eta = lerpf(path.points[i - 1].time_s, path.points[i].time_s, u)
			start = finish
	return eta


# A refit can put another burn at the same pointer position. Match
# the projection, independent of preview time and redraw timing.
func _pick_view() -> Array:
	return [atlas.ship, size, atlas.focus_id, x_axis, y_axis, _center, scale_px]


# A burn's countdown changes under a stationary press. Match the
# scheduled command itself, then take the live delay from its mark.
func _same_order(key: Dictionary, mark: Dictionary, orders: Array) -> bool:
	var current: Array = atlas.reading.get("nodes", [])
	if key.burn_index >= orders.size() or mark.burn_index >= current.size():
		return false
	var then: Dictionary = orders[key.burn_index]
	var now: Dictionary = current[mark.burn_index]
	return then.epoch_s == now.epoch_s and then.get("id") == now.get("id")


func _inspect_mark(key: Dictionary, orders: Array) -> void:
	for mark: Dictionary in atlas.marks:
		if mark.kind != key.kind or mark.get("title") != key.get("title") or mark.get("destination") != key.get("destination"):
			continue
		if key.kind == "BURN" and not key.has("title"):
			if not _same_order(key, mark, orders):
				continue
		elif mark.time_s != key.time_s or mark.get("burn_index") != key.get("burn_index"):
			continue
		atlas.inspect(mark.time_s, true)
		return


func _scheduled_at(at: Vector2, forecast) -> Dictionary:
	var i := _nearest_mark(at, forecast)
	if i >= 0:
		var mark: Dictionary = forecast.marks[i]
		if mark.kind == "BURN" and not mark.has("title"):
			return mark
	return {}


# Use the same priority and radius as the preview, even if the pointer
# drifts across the edge of a diamond. Never fall through to a path or
# a world when a different order has appeared at the same position.
func _pick_order(p: Vector2, labels: Dictionary) -> bool:
	if not labels.has("marks") or (labels.orders.is_empty() and not atlas.reading.get("nodes")):
		return false
	var pressed := _scheduled_at(_start, labels)
	var live := _scheduled_at(p, atlas)
	if pressed and live and _same_order(pressed, live, labels.orders):
		atlas.inspect(live.time_s, true)
	return not pressed.is_empty() or not live.is_empty()


func _pick(p: Vector2, twice := false) -> void:
	# A Space press can pause playback between mouse down and up.
	# Keep the name the pilot pressed even as its countdown changes.
	var labels := _pressed_labels if _pressed == MOUSE_BUTTON_LEFT else _visible_labels()
	var hits: Array = labels.get("hits", [])
	var key: Variant = _ink.label_at(p, hits)
	# Small movements still count as clicks, but crossing a label edge
	# must not let another target or empty space take the release.
	if not twice and not is_same(key, _ink.label_at(_start, hits)):
		return
	# A new presentation can retire an event or reorder the same flights.
	# Find the painted craft at its current index.
	if key is Dictionary:
		# A redraw after pausing may already show the updated countdown.
		# Follow it only if the same event still owns the pointer.
		var advanced: bool = labels.clock != atlas.clock_s
		var repainted: bool = _painted_labels.get("view") == _pick_view() \
			and _painted_labels.clock == atlas.clock_s and _painted_labels.span == atlas.span_s
		if key.kind != "BURN" and (atlas.running or (advanced and repainted)):
			var painted: Variant = _ink.pick(p, false)
			if not painted is Dictionary or painted.kind != key.kind or painted.get("primary") != key.get("primary") \
					or painted.get("destination") != key.get("destination"):
				return
			key = painted
		_inspect_mark(key, labels.orders)
		return
	if key is int:
		key = atlas.peers.find(labels.peers[key])
		if key < 0 or not atlas.plots_peer(key):
			return
	if key == null:
		if not twice and _pressed == MOUSE_BUTTON_LEFT and _pick_order(p, labels):
			return
		var pin := _nearest(p)
		if pin >= 0.0 and not twice:
			atlas.inspect(pin, true)
			return
		key = _ink.disk_at(p, labels.get("disk_names", hits), labels.has("disk_names"))
	if key != null:
		atlas.choose_target(key, twice)
		if not twice:
			atlas.console.tab("Target")
	elif twice:
		atlas.focus(atlas.frame_mode)
	else:
		atlas.inspect(0.0, false)


# Keep the inspection time steady over a visible world name. A camera
# change or a new target can move labels before Ink draws again.
func _over_world_name(p: Vector2) -> bool:
	return is_same(_painted_scene, _scene) and _painted_target == atlas.target_id \
		and _ink._stellar_view() and _ink.pick(p, false) is String


# Opposite steps can leave the span one rounding bit away. Follow
# only forecasts rebuilt by this gesture. A separate Span edit breaks
# the chain, even when it submits the same displayed number.
func _shift_span(step: float, factor: float) -> void:
	var previous = atlas.coast
	atlas.duration(atlas.span_s * factor)
	if _pressed == MOUSE_BUTTON_LEFT and previous == _press_coast and atlas.coast != previous:
		_press_coast = atlas.coast
		_wheel_steps += step


# Only the original scheduled burn can survive that round trip. Never
# fall back to a new path, a world or an unpainted maneuver.
func _restored_burn(p: Vector2) -> void:
	if _pressed_labels.get("span") != _press_span or _pressed_labels.get("clock") != atlas.clock_s:
		return
	var hits: Array = _pressed_labels.get("hits", [])
	var key: Variant = _ink.label_at(_start, hits)
	if not is_same(key, _ink.label_at(p, hits)):
		return
	if key == null:
		_pick_order(p, _pressed_labels)
		return
	if not key is Dictionary or key.kind != "BURN" or key.has("title"):
		return
	# The last draw can still show the shorter window, with no burn
	# at all. Compare the original mark with the current forecast.
	if atlas.marks.has(key):
		_inspect_mark(key, _pressed_labels.orders)


func _gui_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not atlas.ship or not event is InputEventMouse:
		return
	var p: Vector2 = event.position
	if event is InputEventMouseMotion:
		if _pressed:
			_moved = _moved or _start.distance_to(p) > DRAG_PX
			if _moved:
				var delta := p - _last
				if _pressed == MOUSE_BUTTON_RIGHT:
					_spin += Vector2(-delta.x, delta.y) * 0.007
					_axes()
				else:
					_center = F.add(_center, _offset(delta, -1.0 / scale_px))
				refresh()
			_last = p
		elif not atlas.pinned and not _over_world_name(p):
			var eta := _nearest(p)
			atlas.inspect(maxf(0.0, eta), false)
	elif event is InputEventMouseButton:
		if event.pressed:
			# Clicking the plot commits a pending Span edit. Remember the
			# whole view the pilot saw before that edit rebuilds the chart.
			var before: float = atlas.span_s
			if event.button_index == MOUSE_BUTTON_LEFT:
				_press_view = _pick_view()
				_pressed_labels = _visible_labels()
				_press_span = before
				_press_coast = atlas.coast
				_wheel_steps = 0.0
			var focus := get_viewport().gui_get_focus_owner()
			if focus is LineEdit:
				focus.release_focus()
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					var direction := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
					var step: float = direction * (event.factor if event.factor > 0.0 else 1.0)
					var factor := pow(1.22, step)
					if event.shift_pressed:
						_shift_span(step, factor)
					else:
						zoom_at(p, factor)
				MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
					if event.double_click:
						_release()
						if before == atlas.span_s:
							_pick(p, true)
					else:
						_start = p
						_last = p
						_moved = false
						_pressed = event.button_index
		elif _pressed == event.button_index:
			# A release can arrive at another pixel without a motion event.
			# Span can also change by keyboard or Shift-wheel. Keep a
			# restored window and allow automatic updates during playback.
			if not _moved and _pressed == MOUSE_BUTTON_LEFT and _start.distance_to(p) <= DRAG_PX \
					and _press_view == _pick_view():
				if not atlas._manual_span or atlas.span_s == _press_span:
					_pick(p)
				elif _press_coast == atlas.coast and _wheel_steps == 0.0:
					_restored_burn(p)
			_release()
	accept_event()
