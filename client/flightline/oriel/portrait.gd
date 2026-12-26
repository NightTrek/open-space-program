extends Control
## A self-contained studio. The only input is a true bearing in radians.
## The carriage rides above the bezel and can turn without rerendering
## the static casting, objective or its high-resolution shadow.
const Model = preload("res://client/flightline/oriel/model.gd")
const Optics = preload("res://client/flightline/oriel/optics.gd")
const Resolution = preload("res://client/studios/resolution.gd")
const FINISH = preload("res://client/flightline/oriel/portrait_finish.gdshader")
const INDEX = preload("res://client/flightline/oriel/portrait_index.gdshader")
const CAMERA_DISTANCE := 1090.0
var scene: SubViewport
var indicator: MeshInstance3D
var housing: MeshInstance3D
var updates := 0
var _pointer: SubViewport
var _bearing: Variant = null


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	accessibility_name = "Oriel, survey pilot"
	scene = _layer(false)
	_pointer = _layer(true)
	_assemble()
	resized.connect(_resize)
	get_viewport().size_changed.connect(_resize)
	visibility_changed.connect(_resize)
	_resize()


func _layer(transparent: bool) -> SubViewport:
	var screen := SubViewportContainer.new()
	screen.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(screen)
	var layer := SubViewport.new()
	layer.own_world_3d = true
	layer.handle_input_locally = false
	layer.gui_disable_input = true
	layer.msaa_3d = Viewport.MSAA_4X
	layer.transparent_bg = transparent
	screen.add_child(layer)
	var camera := Camera3D.new()
	layer.add_child(camera)
	camera.current = true
	if not transparent:
		_studio(camera)
	return layer


func _assemble() -> void:
	var material := ShaderMaterial.new()
	material.shader = FINISH
	var robot := Model.new()
	robot.assemble()
	housing = robot.build("Oriel", material)
	scene.add_child(housing)
	var dial := Optics.new()
	dial.pointer()
	var axle := Node3D.new()
	axle.transform = Model.HEAD.translated_local(Optics.AXLE)
	_pointer.add_child(axle)
	var inlay := ShaderMaterial.new()
	inlay.shader = INDEX
	indicator = dial.build("Sight", inlay)
	axle.add_child(indicator)
	var bench := Optics.new()
	bench.stud(Vector3(0, 0, -580), Vector3(2200, 1800, 10), Color.BLACK, Optics.BENCH)
	bench.stud(Vector3(0, -6, 0), Vector3(2200, 12, 1200), Color.BLACK, Optics.BENCH)
	var wall := bench.build("Bench", material)
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(wall)


func _studio(camera: Camera3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("061221")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b0cfe4")
	env.ambient_light_energy = 0.22
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.environment = env
	var main := _light(camera, Vector3(-0.68, 0.86, 0.57), Color("fff0da"), 0.55)
	main.shadow_enabled = true
	main.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	main.directional_shadow_max_distance = 1450
	main.shadow_bias = 0.025
	_light(camera, Vector3(0.67, 0.45, -0.75), Color("b7e5ff"), 0.55)
	_light(camera, Vector3(0.65,-0.19,0.64), Color("d3e2ef"), 0.20)


func _light(camera: Camera3D, source: Vector3, tint: Color, strength: float) -> DirectionalLight3D:
	var lamp := DirectionalLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = strength
	lamp.basis = Basis.looking_at(-source, Vector3.UP)
	camera.add_child(lamp)
	return lamp


func _resize() -> void:
	if not indicator:
		return
	if not is_visible_in_tree() or size.x < 1 or size.y < 1:
		scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_pointer.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var target := Vector3(7, 201, 0)
	var eye := target + Vector3(0.49, 0.21, 1.0).normalized() * CAMERA_DISTANCE
	# Frame at least 390 × 480 mm of the optical bench through both lenses.
	var height := maxf(480.0, 390.0 * size.y / size.x)
	var fov := rad_to_deg(2 * atan(0.5 * height / CAMERA_DISTANCE))
	for viewport: SubViewport in [scene, _pointer]:
		Resolution.fit(self, size, viewport.get_parent(), viewport)
		var camera := viewport.get_camera_3d()
		camera.look_at_from_position(eye, target, Vector3.UP)
		camera.set_perspective(fov, 380.0, 2400.0)
	scene.render_target_update_mode = SubViewport.UPDATE_ONCE
	_aim()


## Bearing increases clockwise from north. A missing reading retracts
## the carriage, leaving the permanent zero mark visible.
func sight(bearing_rad: Variant) -> void:
	var angle: Variant = null
	if (bearing_rad is float or bearing_rad is int) and is_finite(bearing_rad):
		angle = fposmod(bearing_rad, TAU)
	if _bearing != angle:
		_bearing = angle
		_aim()


func _aim() -> void:
	if not indicator or not is_visible_in_tree() or size.x < 1 or size.y < 1:
		return
	indicator.visible = _bearing != null
	_pointer.get_parent().visible = indicator.visible
	if indicator.visible:
		indicator.basis = Basis(Vector3.BACK, -float(_bearing))
		var degrees := fposmod(snappedf(rad_to_deg(_bearing), 0.1), 360.0)
		accessibility_description = "True bearing %.1f degrees" % degrees
		_pointer.render_target_update_mode = SubViewport.UPDATE_ONCE
	else:
		indicator.basis = Basis.IDENTITY
		accessibility_description = "Bearing unavailable"
		_pointer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	updates += 1
