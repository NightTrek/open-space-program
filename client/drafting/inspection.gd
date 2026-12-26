extends TextureRect
## A turntable for the same mesh that flies. Supersample the preview and
## redraw only on interaction. There is no running simulator behind it.
const Assets := preload("res://client/studios/assets.gd")
const Resolution := preload("res://client/studios/resolution.gd")
const HERO := Vector2(0.38, -0.22)
const FIT_FOV := 24.0
var camera := Camera3D.new()
var actor: MeshInstance3D
var _scene := SubViewport.new()
var _angles := HERO
var _span: Vector3
var _target := Vector3.ZERO
var _held := MOUSE_BUTTON_NONE


func _light(direction: Vector3, color: Color, energy: float, key := false) -> void:
	var lamp := DirectionalLight3D.new()
	_scene.add_child(lamp)
	lamp.look_at(-direction)
	lamp.light_color = color
	lamp.light_energy = energy
	if key:
		lamp.shadow_enabled = true
		lamp.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		lamp.directional_shadow_max_distance = _span.length() * 5.0
		lamp.shadow_bias = 0.04


func present(p: Dictionary, assets: Assets) -> void:
	mouse_default_cursor_shape = CURSOR_DRAG
	focus_mode = FOCUS_CLICK
	expand_mode = EXPAND_IGNORE_SIZE
	texture_filter = TEXTURE_FILTER_LINEAR
	_span = p.size_m
	get_viewport().size_changed.connect(_resize)
	_resize()
	_scene.msaa_3d = Viewport.MSAA_4X
	_scene.own_world_3d = true
	_scene.handle_input_locally = false
	add_child(_scene)
	texture = _scene.get_texture()
	_scene.add_child(camera)
	camera.current = true
	camera.fov = FIT_FOV
	camera.near = _span.length() * 0.01
	camera.far = _span.length() * 6.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("101a26")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ccd6e2")
	env.ambient_light_energy = 0.38
	camera.environment = env
	_light(Vector3(-0.74, 0.84, 0.72), Color("fff3dc"), 1.14, true)
	_light(Vector3(0.9, 0.45, -0.55), Color("cbe4ff"), 1.53)
	_light(Vector3(0.45, -0.46, 1.0), Color("dfecff"), 0.42)
	var finish := ShaderMaterial.new()
	finish.shader = Assets.FINISH
	finish.set_shader_parameter("indoor", 1.0)
	actor = assets.make(p, finish)
	_scene.add_child(actor)
	_look()


func _resize() -> void:
	_scene.size = Resolution.pixels(self, size).max(Vector2i(size * 2.0))
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE


func _look() -> void:
	# Fit the cylinder's projected width, height and depth for this angle.
	var slope := absf(sin(_angles.y))
	var face := absf(cos(_angles.y))
	var height := _span.y * face + _span.x * slope
	var depth := _span.x * face + _span.y * slope
	var extent := maxf(_span.x * size.y / size.x, height)
	# Frame the near face of this envelope. Measuring from the centre
	# crops a long tank's rim when the player looks along its axis.
	var distance := 0.5 * depth + 0.54 * extent / tan(deg_to_rad(FIT_FOV * 0.5))
	camera.basis = Basis(Vector3.UP, _angles.x) * Basis(Vector3.RIGHT, -_angles.y)
	camera.position = _target + camera.basis.z * distance
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE


func frame(angles := HERO) -> void:
	_angles = angles
	camera.fov = FIT_FOV
	_target = Vector3.ZERO
	_look()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_held = event.button_index if event.pressed else MOUSE_BUTTON_NONE
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var step := pow(1.16, event.factor if event.button_index == MOUSE_BUTTON_WHEEL_UP else -event.factor)
			var tangent := tan(deg_to_rad(camera.fov * 0.5)) / step
			# Camera3D.set_fov accepts only 1 through 179 degrees.
			camera.fov = clampf(rad_to_deg(2.0 * atan(tangent)), 1.0, 179.0)
			_look()
	elif event is InputEventMouseMotion and _held != MOUSE_BUTTON_NONE:
		if _held == MOUSE_BUTTON_LEFT:
			_angles.x -= event.relative.x * 0.009
			_angles.y += event.relative.y * 0.009
		else:
			var move: Vector2 = event.relative * camera.position.distance_to(_target) * 2.0 * tan(deg_to_rad(camera.fov * 0.5)) / size.y
			_target += camera.basis.y * move.y - camera.basis.x * move.x
		_look()
	else:
		return
	accept_event()
