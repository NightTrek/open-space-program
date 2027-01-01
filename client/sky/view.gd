extends Control
## A non-authoritative observer for six-axis flight. Subtract double precision
## positions first, then convert the metre-scale differences to GPU vectors.

const Craft = preload("res://core/rigid/craft.gd")
const F = preload("res://core/rigid/frame.gd")
const LaunchFrame = preload("res://client/sky/launch_frame.gd")
const World = preload("res://client/sky/world.gd")
const Actor = preload("res://client/sky/actor.gd")
const Assets = preload("res://client/studios/assets.gd")
const Resolution := preload("res://client/studios/resolution.gd")
const Effects = preload("res://client/sky/effects.gd")
const CAMERAS := ["Chase","Broadside","Pilot"]
const CLEAR := Rect2(260,40,760,535)
const PAD := Vector2(40,60)
var camera := Camera3D.new()
var visor := preload("res://client/sky/visor.gd").new()
var _frame := Basis.IDENTITY
var actors := {}
var active: Actor
var site: Node3D
var _screen := SubViewportContainer.new()
var _scene := SubViewport.new()
var _world := World.new()
var _kits := Assets.new()
var _effects := Effects.new()
var _craft: Craft
var _others := []
var _height := 0.0
var _launch := {}
var _angle := Vector2.ZERO
var _zoom := 1.0
var _drag := false
var _mode := 0
var _samples := {}
var updates := 0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size.x < 1 or size.y < 1:
		size = Vector2(1280,720)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.position = -PAD
	add_child(_screen)
	_scene.own_world_3d = true
	_scene.handle_input_locally = false
	_scene.msaa_3d = Viewport.MSAA_4X
	_screen.add_child(_scene)
	_scene.add_child(camera)
	camera.current = true
	_scene.add_child(_world)
	_world.build(camera)
	add_child(visor)
	visor.build(camera)
	site = _world.site
	resized.connect(_resize)
	get_viewport().size_changed.connect(_resize)
	visibility_changed.connect(_reveal)
	_resize()
	if _craft:
		_present(_craft, _others, true)


func _resize() -> void:
	visor.size = size
	Resolution.fit(self, size + PAD, _screen, _scene)
	_look()


func cancel_drag() -> void:
	_drag = false


func _reveal() -> void:
	cancel_drag()
	if is_visible_in_tree():
		_look()


func camera_name() -> String:
	return CAMERAS[_mode]


func cycle_camera() -> String:
	_mode = (_mode+1) % CAMERAS.size()
	frame_all()
	return camera_name()


func frame_all() -> void:
	_angle = Vector2.ZERO
	_zoom = 1.0
	_drag = false
	_look()


func project(id: int) -> Vector2:
	if not active or not active.parts.has(id):
		return Vector2.INF
	return camera.unproject_position(active.parts[id].global_position) - PAD


# Fractional ticks are visual only. Velocity and body rate predict the
# sub-tick offset without integrating, burning fuel or changing the save.
static func _position(s: Dictionary) -> Array:
	return F.add(s.position_m,s.velocity_mps,s.partial_tick / float(s.hz))


func _body(craft: Craft, origin: Array, frame: Basis) -> Actor:
	var key := craft.get_instance_id()
	var s := craft.state
	var model: Actor = actors.get(key)
	if model and not is_same(model.rows,s.parts):
		model.free()
		model = null
	if not model:
		model = Actor.new()
		model.assemble(craft,_kits,_effects)
		_scene.add_child(model)
		actors[key] = model
	var delta := F.vector(F.add(_position(s),origin,-1.0))
	var attitude := F.spin(s.attitude_q,s.angular_rps,s.partial_tick / float(s.hz))
	model.sync(s,frame,frame*delta,attitude)
	return model


func _changed(craft: Craft) -> bool:
	var key := craft.get_instance_id()
	var s := craft.state
	# Commands may change an actuator while the clock is paused. Restore
	# replaces the parts array even when the new epoch matches this one.
	var sample := [s.tick, s.partial_tick, s.controls, s.stage, s.thrust_n]
	if craft == _craft:
		# Only the observer supplies the location, rotation and wind.
		sample.append(craft.launch_epoch_s())
		sample.append(s.environment.duplicate(true))
	var changed: bool = not actors.has(key) or not is_same(actors[key].rows,s.parts) or _samples[key] != sample
	_samples[key] = sample
	return changed


## Pass the launch that owns the focused vehicle, including when a
## detached stage is selected. Legacy callers get the reference facility.
func present(craft: Craft, others: Array = [], flight = null) -> void:
	if not craft or craft.state.is_empty():
		return
	var next := LaunchFrame.read(flight)
	var changed := next != _launch
	if changed:
		_launch = next
		_height = 0.0
		if flight and _launch.bay == "vertical" and _launch.body_id:
			_height = LaunchFrame.height(flight.blueprint, _kits)
	_present(craft, others, changed)


func _present(craft: Craft, others: Array, rebound: bool) -> void:
	var change := _craft != craft or rebound
	_craft = craft
	_others = others
	if not is_node_ready():
		return
	var refresh := _changed(craft)
	var used := {craft.get_instance_id():craft}
	for other in others:
		if other is Craft and not other.state.is_empty() and other.state.environment == craft.state.environment \
				and not used.has(other.get_instance_id()):
			refresh = _changed(other) or refresh
			used[other.get_instance_id()] = other
	if not refresh and not change and actors.size() == used.size():
		return
	updates += 1
	var s := craft.state
	var origin := _position(s)
	var epoch_s := World.Surfaces.at(craft)
	if _launch:
		epoch_s = _launch.epoch_s + s.tick / float(s.hz)
	var display_s: float = epoch_s + s.partial_tick / float(s.hz)
	var body := World.Surfaces.System.primary(s.environment)
	var placement := LaunchFrame.sample(s, origin, body, display_s, _launch)
	var frame := LaunchFrame.tangent(origin, placement if _launch else {})
	_frame = frame
	var new_flight := not actors.has(craft.get_instance_id())
	active = _body(craft,origin,frame)
	for other in used.values():
		if other != craft:
			_body(other,origin,frame)
	for key in actors.keys():
		if not used.has(key):
			actors[key].free()
			actors.erase(key)
			_samples.erase(key)
	if _height == 0.0 or (_launch.is_empty() and (new_flight or s.tick == 0)):
		_height = maxf(active.hull.size.y,active.hull.size.x*2.15)
	_world.sync(s, frame, origin, _height, epoch_s, placement)
	if change:
		frame_all()
	else:
		_look()


# Retain a close departing branch in the shot while its hull is still
# nearby. Fade its framing contribution with distance, never moving a body.
func _context() -> AABB:
	var box := active.bounds
	var centre := box.get_center()
	var local := active.transform.inverse()
	for body in actors.values():
		if body == active:
			continue
		var candidate: AABB = (local*body.transform) * body.bounds
		var distance := centre.distance_to(candidate.get_center())
		var span: float = active.hull.size.length() + body.hull.size.length()
		var weight := 1.0 - smoothstep(0.62,1.4,distance/span)
		if weight > 0.0:
			box = box.expand(centre.lerp(candidate.position,weight)).expand(centre.lerp(candidate.end,weight))
	return box


func _look() -> void:
	if not active or not is_visible_in_tree():
		return
	var s := _craft.state
	var radius: float = s.environment.radius_m
	var h: float = maxf(0,s.altitude_m)
	var horizontal: bool = s.bay == "horizontal"
	var box := _context()
	var target := active.transform * box.get_center()
	var dist := box.size.length()
	visor.set_active(_mode == 2)
	if _mode == 2:
		_pilot()
		visor.sync(camera,s,_frame,active.basis.y,PAD)
	else:
		var air := smoothstep(0.0,7200.0,h)
		var dip := acos(radius / (radius+h))
		var pitch := (0.16 if horizontal else 0.086) + air*0.055 + dip*0.92
		var yaw := 0.246 if horizontal else 0.27+0.65*air
		if horizontal:
			var nose := active.basis.y
			yaw += atan2(-nose.x,-nose.z)
		if _mode == 1:
			yaw += 1.33
			pitch = 0.13+dip
		pitch = clampf(pitch + _angle.y,-1.545,1.545)
		yaw += _angle.x
		camera.fov = 39
		var orient := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
		var fit := 0.0
		var focal := _scene.get_visible_rect().size.y*0.5/tan(deg_to_rad(camera.fov)*0.5)
		for i in 8:
			var delta := orient.transposed()*(active.transform * box.get_endpoint(i) - target)
			var extent := maxf(absf(delta.x)/(347.0 if horizontal else 316.0),absf(delta.y)/218.0)
			fit = maxf(fit,delta.z + focal*extent)
		dist = fit * _zoom
		var at := target + orient.z*dist
		if s.environment.surface:
			at.y = maxf(at.y,0.12-h)
		camera.transform = Transform3D(orient,at)
		if not (at-target).cross(Vector3.UP).is_zero_approx():
			camera.look_at(target,Vector3.UP)
	camera.near = maxf(0.002,minf(0.19,dist*0.0025))
	camera.far = maxf(30000.0,dist+active.bounds.size.length()*3.0)
	_world.observe(camera,dist)
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE


func _pilot() -> void:
	var pose := active.basis
	var local := active.hull.get_center()
	local.y = active.hull.end.y + 0.12
	var axis := Basis(pose.x,pose.z,-pose.y)
	var head := Basis(Vector3.UP,_angle.x)*Basis(Vector3.RIGHT,-_angle.y)
	camera.fov = clampf(71.0*_zoom,2.0,164.0)
	camera.transform = Transform3D(axis*head,active.transform*local)


# The deck's buttons share the top edge of CLEAR. Input arrives before
# the GUI updates hover, so test the press against their current bounds.
func _over_button(p: Vector2) -> bool:
	var point := get_transform() * p
	for sibling in get_parent().get_children():
		if sibling is BaseButton and sibling.visible and sibling.mouse_filter != MOUSE_FILTER_IGNORE:
			if sibling.get_rect().has_point(point):
				return true
	return false


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not active or not event is InputEventMouse:
		return
	var p: Vector2 = make_input_local(event).position
	var inside := CLEAR.has_point(p) and Rect2(Vector2.ZERO,size).has_point(p)
	if event is InputEventMouseButton:
		if not event.pressed:
			if event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
				_drag = false
			return
		if not inside or _over_button(p):
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT:
				if event.double_click:
					frame_all()
				else:
					_drag = true
			MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
				var factor := 1.145 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else 1.0/1.145
				_zoom = clampf(_zoom*factor,0.025,250.0)
				_look()
			_:
				return
	elif event is InputEventMouseMotion and _drag:
		_angle -= event.relative * 0.0065
		_angle.y = clampf(_angle.y,-PI/2,PI/2)
		_look()
	else:
		return
	get_viewport().set_input_as_handled()
