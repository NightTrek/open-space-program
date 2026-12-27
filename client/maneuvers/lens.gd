extends Control
## A unit sphere and orthographic camera. All planning arithmetic and
## projection onto the screen axes stays in scalar doubles.
const F = preload("res://core/rigid/frame.gd")
const Coast = preload("res://core/projection/coast.gd")
const Surfaces = preload("res://client/worlds/surfaces.gd")
const STANDARD_GLOBE = preload("res://client/worlds/globe.gdshader")
const VELA_GLOBE = preload("res://client/maneuvers/vela.gdshader")
var primary_name := "Vela"
const INITIAL := Vector2(-0.29,0.38)
const MODES := ["Orbit","Plane","Edge"]
var coast := Coast.new()
var pan := Vector2.ZERO
var angles := INITIAL
var zoom := 1.0
var center := Vector2.ZERO
var pixels_per_m := 1.0
var _axes := []
var _reference := []
var _scale := 1.0
var _mode := 0
var _sky := ShaderMaterial.new()
var _ground := ShaderMaterial.new()
var _viewport := SubViewport.new()
var _camera := Camera3D.new()


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.size = size
	_sky.shader = preload("res://client/maneuvers/space.gdshader")
	_sky.set_shader_parameter("canvas",size)
	bg.material = _sky
	add_child(bg)
	var mount := SubViewportContainer.new()
	mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mount.size = size
	add_child(mount)
	_viewport.size = Vector2i(size)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	mount.add_child(_viewport)
	_viewport.add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.current = true
	var globe := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 1.0
	shape.height = 2.0
	shape.radial_segments = 120
	shape.rings = 64
	globe.mesh = shape
	_ground.shader = STANDARD_GLOBE
	_ground.set_shader_parameter("weather", Surfaces.texture())
	globe.material_override = _ground
	_viewport.add_child(globe)
	visibility_changed.connect(_refresh)


func _refresh() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED


func camera_name() -> String:
	return MODES[_mode]


func _orient() -> void:
	var normal: Array = _reference
	var pole := [0.0,1.0,0.0] if absf(normal[1])<0.98 else [0.0,0.0,1.0]
	var right := F.cross(normal,pole)
	right = F.scale(right,1.0/F.norm(right))
	var up := F.cross(right,normal)
	right = F.rotate(F.spin(F.IDENTITY,up,angles.x),right)
	up = F.rotate(F.spin(F.IDENTITY,right,angles.y),up)
	_axes = [right,up,F.cross(right,up)]


func set_world(state: Dictionary, epoch_s: float) -> void:
	var home := Surfaces.System.primary(state.environment)
	primary_name = home.capitalize() if home else "Local"
	var selected := VELA_GLOBE if home == "vela" else STANDARD_GLOBE
	if _ground.shader != selected:
		var weather = _ground.get_shader_parameter("weather")
		_ground.shader = selected
		_ground.set_shader_parameter("weather", weather)
	if home == "vela":
		_ground.set_shader_parameter("radius_m", coast.radius_m)
		_ground.set_shader_parameter("atmosphere", coast.atmosphere)
	else:
		_ground.set_shader_parameter("world", Surfaces.terrain(home))
	_ground.set_shader_parameter("sun", Surfaces.light(home, epoch_s))


func focus(state: Dictionary, paths: Array, launch_epoch_s := 0.0) -> void:
	if not coast.read(state, launch_epoch_s):
		return
	_reference = coast.normal
	_mode = 0
	angles = INITIAL
	_orient()
	fit(paths)


func fit(paths: Array) -> void:
	pan = Vector2.ZERO
	zoom = 1.0
	var extent_x := coast.radius_m
	var extent_y := coast.radius_m
	for series: Array in paths:
		for sample in series:
			var p: Array = sample.position_m
			extent_x = maxf(extent_x,absf(F.dot(p,_axes[0])))
			extent_y = maxf(extent_y,absf(F.dot(p,_axes[1])))
	_scale = minf((size.x*0.5-116)/extent_x,(size.y*0.5-51)/extent_y)
	_paint()


func cycle(paths: Array) -> void:
	_mode = (_mode+1)%3
	angles = [INITIAL,Vector2.ZERO,Vector2(0,PI*0.5)][_mode]
	_reference = coast.normal
	_orient()
	fit(paths)


func turn(delta: Vector2) -> void:
	_mode = 0
	angles += Vector2(-delta.x,delta.y)*0.008
	_orient()
	_paint()


func slide(delta: Vector2) -> void:
	pan += delta
	_paint()


func dolly(at: Vector2, factor: float) -> void:
	var pixels := _scale*coast.radius_m*zoom*factor
	var next := pan+(at-size*0.5-pan)*(1.0-factor)
	if not next.is_finite() or pixels<=0.0 or not Vector2(pixels,size.y/pixels).is_finite():
		return
	pan = next
	zoom *= factor
	_paint()


func _paint() -> void:
	if _axes.is_empty():
		return
	center = size*0.5+pan
	pixels_per_m = _scale*zoom
	var radius := pixels_per_m*coast.radius_m
	var basis := Basis(F.vector(_axes[0]),F.vector(_axes[1]),F.vector(_axes[2]))
	_camera.size = size.y/radius
	_camera.transform = Transform3D(basis,basis*Vector3(-pan.x/radius,pan.y/radius,4.0))
	_sky.set_shader_parameter("pole",center)
	_sky.set_shader_parameter("edge_pixels",radius)
	_sky.set_shader_parameter("air_pixels",pixels_per_m*Coast.ATMOSPHERE_M if coast.atmosphere else 0.0)
	var spin := F.spin(F.IDENTITY,coast.angular,-coast.world_s)
	_ground.set_shader_parameter("to_fixed",F.basis(spin))
	_refresh()


func project_axis(p: Array) -> Vector2:
	return Vector2(F.dot(p,_axes[0]),-F.dot(p,_axes[1]))


func project(p: Array) -> Vector2:
	return center+Vector2(F.dot(p,_axes[0])*pixels_per_m,-F.dot(p,_axes[1])*pixels_per_m)


func behind(p: Array) -> bool:
	var z := F.dot(p,_axes[2])
	return z<0.0 and F.dot(p,p)-z*z<coast.radius_m*coast.radius_m
