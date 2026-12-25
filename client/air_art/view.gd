extends Control
## Read-only SIM-01 presentation. Flight input belongs to the surrounding cockpit.

const Aircraft = preload("res://client/air_art/aircraft.gd")
const Coast = preload("res://client/air_art/coast.gd")
const Deck = preload("res://client/air_art/deck.gd")
const WEATHER = preload("res://client/air_art/weather.gdshader")
const SEA = preload("res://client/air_art/ocean.gdshader")
const CAMERAS := ["chase", "cockpit", "external"]
const OPENING := Rect2(302, 90, 634, 565)
const VIEW := Vector2(1322, 846)
const SUN := Vector3(-0.74, 0.54, -0.4)

var mode := "chase"
var camera := Camera3D.new()
var plane := Aircraft.new()
var decks := Node3D.new()
var islands := Node3D.new()
var water := ShaderMaterial.new()
var _scene := SubViewport.new()
var _world := Node3D.new()
var _ocean := MeshInstance3D.new()
var _sky := ShaderMaterial.new()
var _weather: Texture2D
var _layouts: Array = []
var _pending := {}
var _dragging := false
var _zoom := 1.0
var _yaw := 0.0
var _pitch := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1280, 800)
	clip_contents = true
	var window := SubViewportContainer.new()
	window.name = "Skyway"
	window.position = Vector2(-42, -46)
	window.size = VIEW
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(window)
	_scene.size = Vector2i(VIEW)
	_scene.own_world_3d = true
	_scene.handle_input_locally = false
	# Compatibility GL can report OTHER for software devices.
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	var software := RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU
	if not software and not ("llvmpipe" in adapter or "softpipe" in adapter or "swiftshader" in adapter):
		_scene.msaa_3d = Viewport.MSAA_2X
	window.add_child(_scene)
	_scene.add_child(_world)
	_world.add_child(camera)
	camera.current = true
	camera.far = 24500
	var source := FastNoiseLite.new()
	source.seed = 45911
	source.frequency = 0.011
	source.fractal_octaves = 6
	source.fractal_gain = 0.56
	var image := source.get_seamless_image(512, 512)
	image.generate_mipmaps()
	_weather = ImageTexture.create_from_image(image)
	_environment()
	_world.add_child(plane)
	plane.name = "Petrel"
	plane.build()
	_world.add_child(decks)
	if not _pending.is_empty():
		present(_pending)
		_pending = {}
	else:
		_look()


func _environment() -> void:
	_sky.shader = WEATHER
	_sky.set_shader_parameter("weather", _weather)
	_sky.set_shader_parameter("sun", SUN.normalized())
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = _sky
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c2d8e9")
	env.ambient_light_energy = 0.51
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.environment = env
	var key := DirectionalLight3D.new()
	key.light_color = Color("fff0d4")
	key.light_energy = 0.84
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 88
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.shadow_bias = 0.055
	key.shadow_normal_bias = 1.15
	_world.add_child(key)
	key.look_at(-SUN)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("bcdbff")
	fill.light_energy = 0.31
	fill.rotation_degrees = Vector3(-18, 70, 0)
	_world.add_child(fill)
	var sea := PlaneMesh.new()
	sea.size = Vector2(50000, 50000)
	sea.subdivide_depth = 20
	sea.subdivide_width = 20
	_ocean.mesh = sea
	water.shader = SEA
	water.set_shader_parameter("weather", _weather)
	water.set_shader_parameter("sun", SUN.normalized())
	_ocean.material_override = water
	_ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(_ocean)
	_world.add_child(islands)
	Coast.build(islands, _weather, SUN.normalized())


static func vector(a: Array) -> Vector3:
	return Vector3(-a[1], a[2], -a[0])


func present(state: Dictionary) -> void:
	if not is_node_ready():
		_pending = state.duplicate(true)
		return
	if state.is_empty():
		return
	var q: Array = state.attitude
	plane.position = vector(state.position_m)
	plane.quaternion = Quaternion(-q[1], q[2], -q[0], q[3]).normalized()
	plane.pose(state)
	var layouts: Array = state.get("decks", [])
	if layouts != _layouts:
		for deck in decks.get_children():
			deck.free()
		_layouts = layouts.duplicate(true)
		for layout in layouts:
			var deck := Deck.new()
			decks.add_child(deck)
			deck.position = vector(layout.center_m)
			deck.rotation.y = -deg_to_rad(layout.heading_deg)
			deck.build(layout, _weather)
	var time := float(state.get("elapsed_s", 0))
	var wind := vector(state.get("wind_mps", [0, 0, 0]))
	for deck in decks.get_children():
		deck.update_wind(wind, time)
	_sky.set_shader_parameter("drift", Vector2(wind.x + 3.0, wind.z - 1.0) * time)
	_ocean.position = Vector3(plane.position.x, 0, plane.position.z)
	water.set_shader_parameter("clock", time)
	water.set_shader_parameter("craft", plane.position)
	water.set_shader_parameter("stern", Vector2(plane.basis.z.x, plane.basis.z.z))
	var wet: bool = state.get("surface", "") == "water"
	water.set_shader_parameter("wake_speed", float(state.get("ground_speed_mps", 0)) if wet else 0.0)
	_look()


func set_camera(which: String) -> void:
	if which in CAMERAS:
		mode = which
		_dragging = false
		_yaw = 0
		_pitch = 0
		_zoom = 1.0
		if is_node_ready():
			_look()


func cycle_camera() -> String:
	set_camera(CAMERAS[(CAMERAS.find(mode) + 1) % CAMERAS.size()])
	return mode


func _look() -> void:
	plane.show_cabin(mode == "cockpit")
	if mode == "cockpit":
		camera.near = 0.06
		camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(73) * 0.5) * _zoom))
		camera.position = plane.transform * Aircraft.SEAT
		camera.basis = plane.basis * Basis.from_euler(Vector3(_pitch - 0.055, _yaw, 0))
		return
	camera.near = 0.16
	camera.fov = 49
	var external := mode == "external"
	var aft := plane.basis.z
	var yaw := atan2(aft.x, aft.z) + _yaw + (-2.23 if external else 0.226)
	var pitch := _pitch + (0.117 if external else 0.171)
	var distance := _zoom * (22.8 if external else 26.1)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var pos := plane.position + offset * distance
	# Keep the viewer above the water and runway even during a low pass.
	var floor_y := 0.38
	for deck in decks.get_children():
		if deck.over(pos):
			floor_y = maxf(floor_y, deck.position.y + 0.38)
	pos.y = maxf(floor_y, pos.y)
	var focus := plane.position + Vector3.UP * (0.59 if external else 1.11)
	# Construct the basis directly so an overhead view has a defined heading.
	var elevation := atan2(pos.y - focus.y, distance * cos(pitch))
	camera.position = pos
	camera.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -elevation)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		_dragging = false
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_dragging = false
		var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if not event.pressed or not OPENING.has_point(local):
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.double_click:
					set_camera(mode)
				else:
					_dragging = true
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var factor := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88
				_zoom *= factor
				_look()
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		_yaw -= event.relative.x * 0.006
		_pitch += event.relative.y * 0.005
		_look()
		get_viewport().set_input_as_handled()
