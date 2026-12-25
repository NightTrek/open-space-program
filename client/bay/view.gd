extends Control
## A 3D assembly surface in the existing shipyard. The host owns the
## reversible draft. A click selects a component, an arrow requests an edit.

const Dock = preload("res://client/structures/dock.gd")
const Yard = preload("res://core/yard/yard.gd")
const UI = preload("res://client/program/palette.gd")
const Layout = preload("res://client/bay/layout.gd")
const Hall = preload("res://client/bay/hall.gd")
const Stack = preload("res://client/bay/stack.gd")
const Gauges = preload("res://client/bay/gauges.gd")
const EMBED := Rect2(320, 143, 534, 531)
const WIDE := Rect2(0, 72, 1280, 728)

signal stage_selected(index: int)
signal edit_requested(action: String)
signal expanded_changed(on: bool)
signal mount_requested(operation: String, id: int, data: Dictionary)

var camera: Camera3D
var buttons := {}
var layout := {}
var selected := -1
var kind := "Payload"
var expanded := false
var focused := false
var fitting := false
var dock: Dock
var _installed := 0
var spread := false
var overlay := ""
var zoom_factor := 1.0

var _draft := {}
var _viewport: SubViewport
var _panel: SubViewportContainer
var _hall: Hall
var _stack: Stack
var _gauges: Gauges
var _rebuild := true
var _yaw := 0.264
var _pitch := 0.111
var _pan := Vector3.ZERO
var _aim := Vector3.ZERO
var _distance := 0.0
var _held := MOUSE_BUTTON_NONE
var _start := Vector2.ZERO
var _moved := false
var _hot := -1
var _hot_kit := 0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	visibility_changed.connect(_reveal)
	mouse_exited.connect(_hover.bind(-1))
	_panel = SubViewportContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_gauges = Gauges.new()
	add_child(_gauges)
	_gauges.host = self
	_add("Mass", "Mass", "Show wet and dry centres of mass on the assembled axis")
	_add("Loads", "Loads", "Estimate axial load at each upper interface on ignition")
	_add("Focus", "Focus", "Move close to the selected part")
	_add("Fit", "Fit", "Frame the complete vehicle and reset the camera")
	_add("Spread", "Separate", "Expose the engine and upper mounts")
	_add("Mounts", "Mounts", "Place mirrored, radial and independent outboard kits")
	_add("Expand", "Full bay", "Open the full hangar or return to the editor")
	_add("Insert", "+ Stage", "Insert a stage above the selected mount")
	_add("Prev", "‹", "")
	_add("Next", "›", "")
	dock = Dock.new()
	dock.name = "Fittings"
	dock.host = self
	dock.hide()
	add_child(dock)
	_reflow()
	_reveal.call_deferred()


func _add(id: String, caption: String, hint: String) -> void:
	var b := UI.button(self, id, Rect2(0, 0, 64, 34), caption, _press.bind(id),
		false, 25 if id in ["Prev", "Next"] else 15)
	b.tooltip_text = hint
	buttons[id] = b


func _reflow() -> void:
	var rect := WIDE if expanded else EMBED
	position = rect.position
	size = rect.size
	_panel.size = size
	_gauges.size = size
	if _viewport:
		_viewport.size = Vector2i(size)
	var bar := (size.x - 510.0) / 2.0
	for item in [["Mass", 12, 72], ["Loads", 91, 77], ["Focus", 175, 82],
			["Fit", 264, 63], ["Spread", 334, 99], ["Expand", size.x - 116, 104],
			["Prev", bar + 6, 42], ["Next", bar + 462, 42]]:
		var b: Button = buttons[item[0]]
		var foot: bool = item[0] in ["Prev", "Next"]
		b.position = Vector2(item[1], size.y - 53 if foot else 12)
		b.size = Vector2(item[2], 40 if foot else 35)
	buttons.Spread.visible = expanded
	buttons.Mounts.position = Vector2(440 if expanded else 334, 12)
	buttons.Mounts.size = Vector2(100 if expanded else 79, 35)
	buttons.Mounts.text = "Done" if fitting else "Mounts"
	for key in ["Mass", "Loads", "Prev", "Next", "Insert"]:
		buttons[key].visible = not fitting
	_gauges.visible = not fitting
	dock.visible = fitting
	buttons.Expand.text = "Editor" if expanded else "Full bay"
	buttons.Insert.size = Vector2(96, 36)
	z_index = 5 if expanded else 0
	_style()


func set_fitting(on: bool) -> void:
	fitting = on
	if on and not expanded:
		set_expanded(true)
	else:
		_reflow()
	if on:
		dock.sync(_draft, selected, _installed)
	else:
		preview_ghosts([])
	_look()


func preview_ghosts(parts: Array) -> void:
	if _stack:
		_stack.ghosts(parts)
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func display_height(metres: float) -> float:
	return Layout.display_height(layout, metres)


func set_expanded(on: bool) -> void:
	if on == expanded:
		return
	expanded = on
	if not on:
		fitting = false
		preview_ghosts([])
	if is_node_ready():
		_reflow()
		_reveal()
	expanded_changed.emit(on)


func _build() -> void:
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.size = Vector2i(size)
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	if not ("llvmpipe" in gpu or "softpipe" in gpu or "swiftshader" in gpu):
		_viewport.msaa_3d = Viewport.MSAA_2X
	_panel.add_child(_viewport)
	camera = Camera3D.new()
	camera.fov = 39.0
	camera.near = 0.045
	_viewport.add_child(camera)
	camera.current = true
	_hall = Hall.new()
	_viewport.add_child(_hall)
	_hall.build(camera)
	_stack = Stack.new()
	_viewport.add_child(_stack)


func _reveal() -> void:
	if not is_visible_in_tree() or layout.is_empty():
		_held = MOUSE_BUTTON_NONE
		return
	if expanded:
		move_to_front()
	if not camera:
		_build()
	if _rebuild:
		_stack.rebuild(layout)
		_rebuild = false
	_look()


func present(draft: Dictionary, index: int, separated: bool, installed := 0) -> void:
	if not Yard.valid(draft):
		return
	_installed = installed
	var stages: Array = draft.stages
	if index != selected or index < 0:
		kind = "Payload" if index < 0 else "Tank"
	elif index < stages.size() and index < _draft.get("stages", []).size():
		var prev: Dictionary = _draft.stages[index]
		if prev.engine_id != stages[index].engine_id:
			kind = "Engine"
		elif prev.tank_id != stages[index].tank_id:
			kind = "Tank"
		elif _draft.cargo_id != draft.cargo_id:
			kind = "Payload"
		elif prev.serial != stages[index].serial or (kind == "Payload" and draft == _draft):
			kind = "Tank"
	selected = index
	if stages.is_empty():
		selected = -1
		kind = "Payload"
	elif selected < 0 or selected >= stages.size():
		selected = 0
		kind = "Tank"
	if draft != _draft or separated != spread:
		_draft = draft.duplicate(true)
		spread = separated
		layout = Layout.arrange(_draft, spread)
		_hot = -1
		_hot_kit = 0
		_rebuild = true
	if is_node_ready():
		_style()
		_reveal()
		if fitting:
			dock.sync(_draft, selected, _installed)


func _style() -> void:
	for id in buttons:
		var b: Button = buttons[id]
		var active: bool = id == overlay or (id == "Focus" and focused) or (id == "Spread" and spread)
		var primary: bool = active or id == "Insert"
		UI.paint(b, UI.SEA if primary else Color("081a2ced"), UI.DARK if primary else UI.TEXT)
	buttons.Prev.tooltip_text = "Previous " + kind.to_lower()
	buttons.Next.tooltip_text = "Next " + kind.to_lower()
	buttons.Spread.text = "Join" if spread else "Separate"


func _press(id: String) -> void:
	match id:
		"Mounts":
			set_fitting(not fitting)
			return
		"Expand":
			set_expanded(not expanded)
			return
		"Fit":
			reset_camera()
			return
		"Focus":
			focused = not focused
			zoom_factor = 1.0
			_pan = Vector3.ZERO
		"Mass", "Loads":
			overlay = "" if overlay == id else id
		"Insert":
			edit_requested.emit("AddStage")
			return
		"Spread":
			edit_requested.emit(id)
			return
		"Prev", "Next":
			edit_requested.emit(id + kind)
			return
	_style()
	_look()


func reset_camera() -> void:
	_yaw = 0.264
	_pitch = 0.111
	_pan = Vector3.ZERO
	zoom_factor = 1
	focused = false
	_held = MOUSE_BUTTON_NONE
	_style()
	_look()


func active_part() -> int:
	return layout.parts.size() - 1 if kind == "Payload" else selected * 2 + int(kind == "Tank")


func project(y: float) -> Vector2:
	return camera.unproject_position(Vector3(0, y, 0))


func on_axis_visible(y: float) -> bool:
	return not camera.is_position_behind(Vector3(0, y, 0))


func part_point(index: int, piece: String) -> Vector2:
	var i: int = layout.parts.size() - 1 if piece == "Payload" else index * 2 + int(piece == "Tank")
	var p: Dictionary = layout.parts[i]
	return get_global_transform_with_canvas() * project(p.y + p.height_m * 0.55)


func _look() -> void:
	if not camera or layout.is_empty():
		return
	var p: Dictionary = layout.parts[active_part()]
	var extent := maxf(maxf(layout.span_m, 5.29), 2.38 * layout.girth_m)
	var height: float = layout.low_m + layout.span_m * 0.486
	if focused:
		extent = maxf(p.height_m, 2.72 * p.radius_m)
		height = p.y + p.height_m * 0.5
	var lens := tan(deg_to_rad(camera.fov * 0.5))
	_distance = extent * (0.785 if focused else (0.66 if expanded else 0.691)) * zoom_factor / lens
	_aim = Vector3.UP * height + _pan
	if focused and fitting and _installed > 0 and _stack.kits.has(_installed):
		for kit in layout.hardware:
			if kit.id == _installed:
				_aim = _stack.kits[_installed].position + _pan
				_distance = maxf(kit.height_m, 2.72 * kit.radius_m) * 0.78 * zoom_factor / lens
				break
	camera.basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -_pitch)
	camera.position = _aim + camera.basis.z * _distance
	_hall.adapt(camera, layout.span_m, _distance)
	_stack.highlight(active_part(), _hot, _installed)
	var socket: float = layout.mounts[selected].y if selected >= 0 else 0.0
	var y := project(socket).y if on_axis_visible(socket) else size.y - 94.0
	buttons.Insert.position = Vector2(16, clampf(y - 18, 68, size.y - 112))
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_gauges.queue_redraw()
	if fitting:
		dock.queue_redraw()


func _hover(index: int, id := 0) -> void:
	if (_hot == index and _hot_kit == id) or not _stack:
		return
	_hot = index
	_hot_kit = id
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if index >= 0 or id else Control.CURSOR_DRAG
	_stack.highlight(active_part(), _hot, id if id else _installed)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _select_piece(index: int) -> void:
	if index < 0:
		return
	var p: Dictionary = layout.parts[index]
	if p.index >= 0:
		stage_selected.emit(p.index)
	kind = p.kind
	_style()
	_look()


func _gui_input(event: InputEvent) -> void:
	if not camera or not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var b: MouseButton = event.button_index
		if fitting and b == MOUSE_BUTTON_LEFT and event.pressed and dock.begin(event.position):
			_held = MOUSE_BUTTON_NONE
			accept_event()
			return
		if fitting and not event.pressed and b == MOUSE_BUTTON_LEFT:
			dock.dragging = false
		if event.pressed and b in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_factor *= 0.87 if b == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.87
			_look()
		elif event.pressed and b in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if b == MOUSE_BUTTON_LEFT and event.double_click:
				reset_camera()
			else:
				_held = b
				_start = event.position
				_moved = false
		elif b == _held:
			if not _moved and b == MOUSE_BUTTON_LEFT:
				var label := -1 if fitting else _gauges.tag_at(event.position)
				var hit := _stack.hit(camera, event.position)
				if label >= 0:
					_select_piece(label)
				elif hit.id:
					if not fitting:
						set_fitting(true)
					mount_requested.emit("pick", hit.id, {})
				else:
					_select_piece(hit.piece)
			_held = MOUSE_BUTTON_NONE
		accept_event()
	elif event is InputEventMouseMotion:
		if fitting and dock.dragging:
			dock.move(event.position, 2.0 * _distance * tan(deg_to_rad(camera.fov / 2)) / size.y)
			accept_event()
			return
		if _held == MOUSE_BUTTON_NONE:
			var label := -1 if fitting else _gauges.tag_at(event.position)
			if label >= 0:
				_hover(label)
			else:
				var hit := _stack.hit(camera, event.position)
				_hover(hit.piece, hit.id)
			return
		if not _moved and _start.distance_to(event.position) < 3.0:
			return
		_moved = true
		if _held == MOUSE_BUTTON_LEFT:
			_yaw -= event.relative.x * 0.009
			_pitch += event.relative.y * 0.009
		else:
			var metres := 2.0 * _distance * tan(deg_to_rad(camera.fov / 2)) / size.y
			_pan += (camera.basis.y * event.relative.y - camera.basis.x * event.relative.x) * metres
		_look()
		accept_event()
