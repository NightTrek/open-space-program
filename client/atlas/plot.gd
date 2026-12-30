extends Control
## Orthographic projection and pointer gestures. Recenter before the
## float32 display conversion so zooming to a moon preserves local detail.
const System = preload("res://core/astrodynamics/system.gd")
const F = System.F
const Globes = preload("res://client/atlas/globes.gd")
const Ink = preload("res://client/atlas/ink.gd")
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
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _moved := false
var _globes := Globes.new()
var _ink := Ink.new()
var _scene := []
var _painted_scene := []
var _painted_target := ""


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	_globes.size = size
	add_child(_globes)
	_ink.plot = self
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.size = size
	_ink.draw.connect(_remember_labels)
	add_child(_ink)
	visibility_changed.connect(_release)
	mouse_exited.connect(_leave)


func _remember_labels() -> void:
	_painted_scene = _scene
	_painted_target = atlas.target_id


func _release() -> void:
	_pressed = MOUSE_BUTTON_NONE
	if not is_visible_in_tree():
		_painted_scene = []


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


func _nearest(at: Vector2) -> float:
	var visible_time: float = _ink.diamond_time(at)
	if visible_time >= 0.0:
		return visible_time
	var best := 12.0
	var eta := -1.0
	for mark in atlas.marks:
		var d := project(mark.position_m).distance_to(at)
		if d < best:
			best = d
			eta = mark.time_s
	if eta >= 0.0:
		return eta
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


func _pick(p: Vector2, twice := false) -> void:
	var key: Variant = _ink.pick(p, false)
	if key is Dictionary:
		atlas.inspect(key.time_s, true)
		return
	if key == null:
		var pin := _nearest(p)
		if pin >= 0.0 and not twice:
			atlas.inspect(pin, true)
			return
		key = _ink.pick(p)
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


func _gui_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not atlas.ship or not event is InputEventMouse:
		return
	var p: Vector2 = event.position
	if event is InputEventMouseMotion:
		if _pressed:
			_moved = _moved or _start.distance_to(p) > 3.0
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
			var focus := get_viewport().gui_get_focus_owner()
			if focus is LineEdit:
				focus.release_focus()
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					var direction := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
					var factor := pow(1.22, direction * (event.factor if event.factor > 0.0 else 1.0))
					if event.shift_pressed:
						atlas.duration(atlas.span_s * factor)
					else:
						zoom_at(p, factor)
				MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
					if event.double_click:
						_release()
						_pick(p, true)
					else:
						_start = p
						_last = p
						_moved = false
						_pressed = event.button_index
		elif _pressed == event.button_index:
			if not _moved and _pressed == MOUSE_BUTTON_LEFT:
				_pick(p)
			_release()
	accept_event()
