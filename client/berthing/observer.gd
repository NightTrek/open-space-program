extends Control
## A metre-scale floating origin at the chaser's exposed face. Use the same
## assemblies and atmospheric shell as flight. Keep the physical pair
## independent of any change to the view.
const Pair = preload("res://core/berthing/pair.gd")
const F = Pair.F
const World = preload("res://client/sky/world.gd")
const Actor = preload("res://client/sky/actor.gd")
const Assets = preload("res://client/studios/assets.gd")
const Effects = preload("res://client/sky/effects.gd")
const Hatch = preload("res://client/berthing/hatch.gd")
const Glass = preload("res://client/berthing/glass.gd")
const MODES := ["Exterior","Port","Instruments","Chase"]
const ANGLE := Vector2(-0.792,0.479)
const SLOPE := 0.364
const DEPTH_RESERVE := 16.0 / 8388608.0
var camera := Camera3D.new()
var mode := 0
var state := {}
var faces := [Transform3D.IDENTITY,Transform3D.IDENTITY]
var hulls: Array[Actor] = []
var zoom := 1.0
var angle := ANGLE
var pan := Vector2.ZERO
var _screen := SubViewportContainer.new()
var _scene := SubViewport.new()
var _world := World.new()
var _glass := Glass.new()
var _kits := Assets.new()
var _effects := Effects.new()
var _lamp := OmniLight3D.new()
var _drag := MOUSE_BUTTON_NONE
var _stamp := []
var _receiver_pose := Transform3D.IDENTITY
var _receiver_face := Transform3D.IDENTITY


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	_scene.own_world_3d = true
	_scene.handle_input_locally = false
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	if not ("llvmpipe" in adapter or "softpipe" in adapter or "swiftshader" in adapter):
		_scene.msaa_3d = Viewport.MSAA_2X
	_screen.add_child(_scene)
	_scene.add_child(camera)
	camera.current = true
	_scene.add_child(_world)
	_world.build(camera)
	_scene.add_child(_lamp)
	_lamp.light_color = Color("c2dfff")
	_lamp.light_energy = 0.17
	_glass.eye = self
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glass)
	resized.connect(_resize)
	visibility_changed.connect(_reveal)
	_resize()


func _resize() -> void:
	_screen.size = size
	_scene.size = Vector2i(size)
	_glass.size = size
	_look()


func _reveal() -> void:
	_drag = MOUSE_BUTTON_NONE
	if is_visible_in_tree():
		_look()


func reset() -> void:
	zoom = 1.0
	angle = ANGLE
	pan = Vector2.ZERO
	_drag = MOUSE_BUTTON_NONE
	_look()


func select(index: int) -> void:
	mode = index
	_screen.visible = mode != 2
	reset()


func _actor(craft, index: int, frame: Basis, center: Array, origin: Array) -> void:
	var s: Dictionary = craft.state
	if hulls.size() <= index:
		hulls.append(null)
	var model := hulls[index]
	if not model or not is_same(s.parts,model.rows):
		if model:
			model.free()
		model = Actor.new()
		hulls[index] = model
		model.assemble(craft,_kits,_effects)
		_scene.add_child(model)
		for row in s.parts:
			var definition: Dictionary = Actor.Catalog.get_part(row.part_id)
			if definition.family=="Remote avionics":
				Hatch.new().underside(model.parts[row.id],definition.radius_m)
		for port in Pair.ports(craft):
			Hatch.new().build(model.parts[port.id],port.radius_m,port.side=="bottom")
	# Raw positions can have different origins while one hull crosses a sphere.
	# The solver reports both mass centres in the same inertial frame.
	var delta := F.vector(F.add(center, origin, -1.0))
	model.sync(s,frame,frame*delta,s.attitude_q)


func sync(pair, reading: Dictionary) -> void:
	state = reading
	var stamp := [pair,reading.elapsed_s,reading.a.id,reading.b.id,reading.locked,
		reading.a.position_m,reading.b.position_m,reading.a.rotation,reading.b.rotation,
		reading.thrust_n]
	if _stamp == stamp and is_same(hulls[0].rows,pair.primary.state.parts) \
			and is_same(hulls[1].rows,pair.target.state.parts):
		_glass.queue_redraw()
		return
	_stamp = stamp
	var origin: Array = reading.a.position_m
	var vertical := F.vector(F.scale(origin,1.0/F.norm(origin))).normalized()
	var frame := Basis(Quaternion(vertical,Vector3.UP))
	_actor(pair.primary, 0, frame, reading.a.center_m, origin)
	_actor(pair.target, 1, frame, reading.b.center_m, origin)
	for i in 2:
		var port: Dictionary = reading.a if i==0 else reading.b
		var point := frame*F.vector(F.add(port.position_m,origin,-1.0))
		faces[i] = Transform3D(frame*F.basis(port.rotation),point)
	_receiver_pose = hulls[1].transform
	_receiver_face = faces[1]
	_world.sync(pair.primary.state, frame, origin, hulls[0].hull.size.length(), World.Surfaces.at(pair.primary))
	# The close-approach solver can omit surface collisions in vacuum.
	# Its reference body's physical limb is still visible from orbit.
	_world.atmosphere.set_shader_parameter("has_ground",true)
	_look()


func _fit() -> void:
	# Solve the four edges of the off-axis perspective fit for the actual
	# corners of both vehicle bounds. A long or offset design reframes itself.
	var axis: Basis = faces[0].basis
	var away := (axis.x*cos(angle.x)+axis.y*sin(angle.x))*cos(angle.y)+axis.z*sin(angle.y)
	var orient := Basis.looking_at(-away,axis.z)
	# The top readings are taller than the help strip. Each perspective
	# half-plane therefore has its own slope. Solve for a shifted centre
	# rather than moving the vehicles after projection.
	var top := maxf(0.0, 1.0 - 2.0 * Glass.TOP_INSET / size.y)
	var bottom := maxf(0.0, 1.0 - 2.0 * Glass.BOTTOM_INSET / size.y)
	if top + bottom == 0.0:
		return
	var upper := Vector2(size.aspect() * 0.865, top) * SLOPE
	var lower := Vector2(upper.x, bottom * SLOPE)
	var left := Vector2(INF,INF)
	var right := -left
	var near_edge := -INF
	for actor in hulls:
		for i in 8:
			var p := orient.transposed()*(actor.transform*actor.bounds.get_endpoint(i))
			left = left.min(Vector2(p.x,p.y)-lower*p.z)
			right = right.max(Vector2(p.x,p.y)+upper*p.z)
			near_edge = maxf(near_edge,p.z)
	var limit := (right-left)/(lower+upper)
	# End-on, reserve enough room to represent the foreground offset in
	# float32. A receiver far behind the chaser needs no extra setback.
	var gap := maxf(state.a.radius_m, absf(near_edge) * DEPTH_RESERVE)
	var depth := maxf(maxf(limit.x,limit.y),near_edge+gap)
	var center := (left+right+(lower-upper)*depth)*0.5
	camera.basis = orient
	camera.position = orient*Vector3(center.x,center.y,depth)
	camera.fov = clampf(rad_to_deg(2.0*atan(SLOPE/zoom)),1.0,170.0)
	var response := 2.0*tan(deg_to_rad(camera.fov*0.5))*(depth-near_edge)/size.y
	camera.position += orient*Vector3(-pan.x,pan.y,0.0)*response


func _chase() -> void:
	# Ride over the chaser's shoulder. Balance the two lines of sight,
	# then choose the lens from both actual hulls including outboard parts.
	var axis: Basis = faces[0].basis
	var away := (axis.x*cos(angle.x)+axis.y*sin(angle.x))*cos(angle.y)+axis.z*sin(angle.y)
	var a := hulls[0].transform*hulls[0].bounds.get_center()
	var b := hulls[1].transform*hulls[1].bounds.get_center()
	var reach := hulls[0].bounds.size.length()*1.34
	var at := a+away*reach
	var ray := at.direction_to(a)*0.63+at.direction_to(b)*0.37
	var orient := Basis.looking_at(ray,axis.z if absf(ray.normalized().dot(axis.z))<0.999 else axis.x)
	var slope := 0.0
	for model in hulls:
		for i in 8:
			var p := orient.transposed()*(model.transform*model.bounds.get_endpoint(i)-at)
			if p.z>=0.0:
				_fit()
				return
			slope = maxf(slope,maxf(absf(p.x)/(size.aspect()*0.887),absf(p.y)/0.774)/(-p.z))
	camera.basis = orient
	camera.fov = clampf(rad_to_deg(2.0*atan(slope/zoom)),1.0,170.0)
	camera.position = at+orient*Vector3(-pan.x,pan.y,0.0)*(2.0*reach*slope/size.y)


func _optic() -> void:
	# Look exactly along +Y with +Z up. A virtual camera behind the plane
	# sees through the chaser. Range changes lens angle, never ring size.
	var axis: Basis = faces[0].basis
	var setback: float = state.a.radius_m*2.15
	camera.basis = Basis.looking_at(axis.y,axis.z)
	camera.position = -axis.y*setback
	var relative: Vector3 = camera.basis.transposed()*(faces[1].origin-camera.position)
	var margin := maxf(absf(relative.y),absf(relative.x)/size.aspect())
	var needed: float = maxf(state.b.radius_m*1.72,1.43*margin+state.b.radius_m)
	var half := atan2(needed,maxf(-relative.z,0.001)*zoom)
	camera.fov = clampf(rad_to_deg(2.0*half),1.0,170.0)


func _clearance() -> float:
	return maxf(0.001, 0.003 * state.a.radius_m)


func _near_plane(far_m: float) -> float:
	var base := _clearance()
	# At large separations the two depth coefficients can round to the
	# same float, leaving the shadow culler with no far plane. Allow
	# sixteen float32 steps at unity when the foreground permits it.
	var target := far_m * DEPTH_RESERVE
	if target <= base:
		return base
	var view := camera.transform.affine_inverse()
	var lens := camera.get_camera_projection()
	var closest := far_m
	for i in 2:
		var actor := hulls[i]
		if not actor.visible:
			continue
		# Include the tilted collar. A hull crossing the eye can still be
		# kilometres outside the lens. Test the widest slice of the box.
		var radius: float = state.a.radius_m if i == 0 else state.b.radius_m
		var face: Transform3D = faces[i]
		var half := Vector3.ONE * radius
		var box: AABB = (view * actor.transform) * actor.bounds
		box = box.merge(AABB(view * face.origin - half, 2.0 * half))
		var back := -box.position.z
		if back < base:
			continue
		var width := back / lens.x.x
		var height := back / lens.y.y
		if box.position.x > width or box.end.x < -width or box.position.y > height or box.end.y < -height:
			continue
		closest = minf(closest, -box.end.z)
	return maxf(base, minf(target, closest * 0.5))


func _frame_range() -> float:
	# Chase and end-on Exterior views can put the chaser a few metres
	# away and the receiver tens of gigametres beyond. If the projection
	# cannot span both, bring only the distant model and its markings
	# along their sight lines, shrinking by the same factor.
	var p := camera.get_camera_projection()
	var depth := camera.basis.z.dot(camera.position - _receiver_face.origin)
	var radius: float = hulls[1].bounds.size.length() + state.b.radius_m
	if p.z.w != p.z.z and (p.w.w - p.w.z) / (p.z.w - p.z.z) > depth + radius:
		return 1.0
	var far_m := camera.near / DEPTH_RESERVE
	# Size the range along the viewing axis. Scaling by the full
	# separation can pull a distant, sideways target through the lens.
	var pilot: float = camera.basis.z.dot(camera.position) + hulls[0].bounds.size.length() + state.a.radius_m
	var span := 2.0 * maxf(pilot, depth + radius)
	if span <= far_m:
		camera.far = far_m
		return 1.0
	var scale_by := far_m / span
	if (depth - radius) * scale_by <= camera.near:
		return 1.0
	var toward := Transform3D(Basis.from_scale(Vector3.ONE * scale_by), camera.position * (1.0 - scale_by))
	hulls[1].transform = toward * _receiver_pose
	faces[1] = toward * _receiver_face
	camera.far = far_m
	return scale_by


func _look() -> void:
	if not state or not is_node_ready() or size.y<=0:
		return
	_glass.queue_redraw()
	# Fit every view from the metre-scale poses, including repeated zooms.
	hulls[1].transform = _receiver_pose
	faces[1] = _receiver_face
	if mode==2:
		return
	hulls[0].visible = mode!=1
	if mode==1:
		_optic()
	elif mode==3:
		_chase()
	else:
		_fit()
	var extent: float = state.distance_m+hulls[0].hull.size.length()+hulls[1].hull.size.length()
	var far_m := maxf(50.0, camera.position.length() + extent * 2.0)
	camera.set_perspective(camera.fov, _near_plane(far_m), far_m)
	var scale_by := _frame_range() if mode in [0, 3] else 1.0
	var port: Transform3D = faces[1]
	_lamp.position = port.origin+port.basis*Vector3(0.18,1.33,0.55)*state.b.radius_m
	_lamp.omni_range = state.b.radius_m*3.1*scale_by
	_world.observe(camera,camera.position.length()+extent*scale_by)
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE


func project(index: int, local := Vector3.ZERO) -> Vector2:
	var point: Vector3 = faces[index]*local
	# Sights are drawn on the glass. Port can project the hidden chaser's
	# axis even when the 3D near plane is beyond that face.
	if (point - camera.position).dot(-camera.basis.z) < _clearance():
		return Vector2.INF
	return camera.unproject_position(point)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.double_click and event.button_index==MOUSE_BUTTON_LEFT:
			reset()
		elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			_drag = event.button_index if event.pressed else MOUSE_BUTTON_NONE
		elif event.pressed and mode!=2 and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 1.17 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.17
			if (camera.fov>1.0 and factor>1.0) or (camera.fov<170.0 and factor<1.0):
				zoom *= factor
				_look()
		accept_event()
	elif event is InputEventMouseMotion and _drag!=MOUSE_BUTTON_NONE and mode in [0,3]:
		if _drag==MOUSE_BUTTON_LEFT:
			angle.x += event.relative.x*0.008
			angle.y = clampf(angle.y+event.relative.y*0.008,-1.565,1.565)
		else:
			pan += event.relative
		_look()
		accept_event()
