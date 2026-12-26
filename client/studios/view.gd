extends Control
## A camera, visible fittings and the active draft. The editor owns every
## structural transaction. This surface returns craft-local pick results.

const Resolution := preload("res://client/studios/resolution.gd")

signal selected_part(id: int)
signal selected_mount(id: int, name: String)
signal selected_surface(id: int, local_point: Vector3, local_normal: Vector3)

const Rig = preload("res://client/studios/rig.gd")
const Hangar = preload("res://client/studios/hangar.gd")
const Tower = preload("res://client/bay/hall.gd")
const Guides = preload("res://client/studios/guides.gd")
const ABSENT := Vector2(-1e7,-1e7)

var camera: Camera3D
var rig: Rig
var selected := 0
var options := {}
var guides: Guides
var room
var _screen: SubViewportContainer
var _scene: SubViewport
var _design := {}
var _ghosts := []
var _rooms := {}
var _yaw := 0.0
var _pitch := 0.0
var _target := Vector3.ZERO
var _pan := Vector3.ZERO
var _distance := 0.0
var _factor := 1.0
var _hot := 0
var _held := MOUSE_BUTTON_NONE
var _start := Vector2.ZERO
var _moved := false
var _focus := 0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	focus_mode = Control.FOCUS_CLICK
	if size.x < 1 or size.y < 1:
		size = Vector2(610,600)
	_screen = SubViewportContainer.new()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	_scene = SubViewport.new()
	_scene.own_world_3d = true
	_scene.handle_input_locally = false
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE
	_scene.msaa_3d = Viewport.MSAA_4X
	_screen.add_child(_scene)
	camera = Camera3D.new()
	camera.fov = 37
	camera.near = 0.01
	_scene.add_child(camera)
	camera.current = true
	rig = Rig.new()
	_scene.add_child(rig)
	guides = Guides.new()
	guides.host = self
	guides.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(guides)
	resized.connect(_resize)
	get_viewport().size_changed.connect(_resize)
	visibility_changed.connect(_reveal)
	mouse_exited.connect(_exit_hover)
	_resize()
	if not _design.is_empty():
		_build(true)


func _resize() -> void:
	if not _scene or size.x < 1 or size.y < 1:
		return
	var layout_changed := guides.size != size
	Resolution.fit(self, size, _screen, _scene)
	guides.size = size
	if room and layout_changed:
		_fit()
	elif room:
		_scene.render_target_update_mode = SubViewport.UPDATE_ONCE


func _reveal() -> void:
	_held = MOUSE_BUTTON_NONE
	if is_visible_in_tree() and room:
		_look()


func _exit_hover() -> void:
	_hot = 0
	if rig:
		guides.pointer = ABSENT
		_highlight()


func present(design: Dictionary, id: int, ghosts: Array = [], flags: Dictionary = {}) -> void:
	var change: bool = design.get("bay", "vertical") != _design.get("bay", "")
	var gap: float = flags.get("exploded", 0.0)
	var refresh: bool = change or _design != design or gap != options.get("exploded", 0.0) \
		or flags.get("isolate", 0) != options.get("isolate", 0)
	var preview: bool = refresh or _ghosts != ghosts
	if not preview and id == selected and options == flags and room:
		return
	if refresh:
		_design = design.duplicate(true)
		_hot = 0
	if preview:
		_ghosts = ghosts.duplicate(true)
	selected = id
	options = flags.duplicate(true)
	if not is_node_ready():
		return
	if refresh or not room:
		_build(change)
		return
	if preview:
		rig.preview(_ghosts, gap)
		_fit()
	_highlight()
	guides.update_points()


func _build(change: bool) -> void:
	var bay: String = _design.bay
	if not _rooms.has(bay):
		var place = Hangar.new() if bay == "horizontal" else Tower.new()
		_scene.add_child(place)
		place.build(camera)
		_rooms[bay] = [place, camera.environment]
	for key in _rooms:
		_rooms[key][0].visible = bay == key
	room = _rooms[bay][0]
	camera.environment = _rooms[bay][1]
	var gap: float = options.get("exploded", 0.0)
	rig.assemble(_design, gap, int(options.get("isolate", 0)))
	rig.preview(_ghosts, gap)
	_highlight()
	if change or not rig.actors.has(_focus) and _focus != 0:
		frame_all()
	else:
		_fit()


func _highlight() -> void:
	rig.highlight(selected, _hot, options.get("linked", []))
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE
	guides.queue_redraw()


func project(id: int) -> Vector2:
	if not rig or not rig.actors.has(id):
		return ABSENT
	var piece: MeshInstance3D = rig.actors[id]
	if not piece.visible or camera.is_position_behind(piece.global_position):
		return ABSENT
	return camera.unproject_position(piece.global_position)


func project_mount(id: int, key: String) -> Vector2:
	if guides and id == selected:
		for mark in guides.mounts:
			if mark.id == key:
				return mark.pixel
	return ABSENT


func hit_test(point: Vector2) -> Dictionary:
	return rig.hit(camera, point) if rig and room else {}


func frame_all() -> void:
	var aircraft: bool = _design.get("bay") == "horizontal"
	_yaw = 2.441 if aircraft else 0.324
	_pitch = 0.311 if aircraft else 0.124
	_factor = 1.0
	_focus = 0
	_pan = Vector3.ZERO
	if room:
		_fit()


func focus_part(id: int) -> void:
	if not rig or not rig.actors.has(id):
		return
	_focus = id
	_factor = 1
	_pan = Vector3.ZERO
	_fit()


func _basis_eye() -> Basis:
	return Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -_pitch)


func _fit() -> void:
	if not room or size.x < 1 or size.y < 1:
		return
	var corners := rig.corners
	_target = rig.bounds.get_center()
	if _focus and rig.actors.has(_focus):
		var actor: MeshInstance3D = rig.actors[_focus]
		_target = actor.global_position
		var bounds := actor.get_aabb()
		corners = PackedVector3Array()
		for i in 8:
			corners.append(actor.global_transform * bounds.get_endpoint(i))
	var local := _basis_eye().transposed()
	var tangent := tan(deg_to_rad(camera.fov) * 0.5)
	var aspect := size.aspect()
	var depth := 0.0
	for corner in corners:
		var v := local * (corner - _target)
		var offset := maxf(absf(v.x) / aspect, absf(v.y))
		depth = maxf(depth, v.z + offset / (tangent*0.794))
	_distance = maxf(depth, 0.001)
	_look()


func _look() -> void:
	if not room:
		return
	var radius := _distance / _factor
	camera.basis = _basis_eye()
	camera.position = _target + _pan + camera.basis.z * radius
	camera.near = clampf(radius * 0.003, 0.0001, 0.067)
	room.adapt(camera, rig.bounds.get_longest_axis_size(), radius + _pan.length())
	guides.update_points()
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE


func orbit(dx: float, dy: float) -> void:
	_yaw = wrapf(_yaw - dx*0.008, -PI, PI)
	_pitch = wrapf(_pitch + dy*0.008, -PI, PI)
	_look()


func pan(dx: float, dy: float) -> void:
	if not room:
		return
	var metres := 2.0 * _distance / _factor * tan(deg_to_rad(camera.fov*0.5)) / size.y
	_pan += (camera.basis.y * dy - camera.basis.x * dx) * metres
	_look()


func zoom(factor: float) -> void:
	if factor > 0 and is_finite(factor * _factor) and factor * _factor > 0:
		_factor *= factor
		_look()


func axis_view(index: int, signum: int) -> void:
	var eye := rig.basis_hall[index]*signum
	_pitch = asin(clampf(eye.y, -1.0, 1.0))
	_yaw = atan2(eye.x, eye.z) if absf(eye.y) < 0.999 else 0.0
	_pan = Vector3.ZERO
	_factor = 1
	_fit()


# Keep the eye fixed while panning the view from the assembly floor.
func _turn(dx: float, dy: float) -> void:
	var before := camera.position
	_yaw -= dx*0.005
	_pitch -= dy*0.005
	_pan = before - _target - _basis_eye().z*(_distance/_factor)
	_look()


func _pick(p: Vector2) -> void:
	var axis := guides.axis_at(p)
	if not axis.is_empty():
		axis_view(axis.index, axis.signum)
		return
	var marker := guides.mount_at(p)
	if not marker.is_empty():
		selected_mount.emit(selected, marker.id)
		return
	var hit := hit_test(p)
	if hit.is_empty():
		return
	if options.get("surface", false):
		selected_surface.emit(hit.id, hit.point, hit.normal)
	else:
		selected_part.emit(hit.id)


func _hover(p: Vector2) -> void:
	guides.pointer = p
	var marker := guides.mount_at(p)
	var axis := guides.axis_at(p)
	var hit := hit_test(p) if marker.is_empty() and axis.is_empty() else {}
	var id: int = hit.get("id", 0)
	if _hot != id:
		_hot = id
		_highlight()
	guides.queue_redraw()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id or not marker.is_empty() \
		or not axis.is_empty() else Control.CURSOR_DRAG


func _gui_input(event: InputEvent) -> void:
	if not room or not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var b: MouseButton = event.button_index
		if event.pressed and b in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom(1.134 if b == MOUSE_BUTTON_WHEEL_UP else 1.0/1.134)
		elif event.pressed and b in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if b == MOUSE_BUTTON_LEFT and event.double_click:
				frame_all()
				_held = MOUSE_BUTTON_NONE
			else:
				_held = b
				_start = event.position
				_moved = false
		elif b == _held:
			_held = MOUSE_BUTTON_NONE
			if not _moved and b == MOUSE_BUTTON_LEFT:
				_pick(event.position)
		accept_event()
	elif event is InputEventMouseMotion:
		if _held == MOUSE_BUTTON_NONE:
			_hover(event.position)
			return
		if not _moved and event.position.distance_to(_start) < 3.0:
			return
		_moved = true
		if _held == MOUSE_BUTTON_LEFT:
			if event.shift_pressed:
				_turn(event.relative.x, event.relative.y)
			else:
				orbit(event.relative.x, event.relative.y)
		else:
			pan(event.relative.x, event.relative.y)
		accept_event()
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT: pan(26,0)
			KEY_RIGHT: pan(-26,0)
			KEY_UP: pan(0,26)
			KEY_DOWN: pan(0,-26)
			KEY_HOME: frame_all()
			_: return
		accept_event()
