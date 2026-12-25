extends Control
## A nose-axis view while approaching, followed by an exterior joint inspection.
## The host owns the approach, contact timing and undocking impulse.
const Hardware = preload("res://client/station/hardware.gd")
const Ship = preload("res://client/station/ship.gd")
const Paint = preload("res://client/flight_art/paint.gdshader")
const Vela = preload("res://client/flight_art/vela.gdshader")
const UI = preload("res://client/program/palette.gd")
const NOSE := Vector2(619, 377)
const FRAME := Vector2(1280, 800)
const CANVAS := 2.0 * (FRAME - NOSE)
const CLEAR := Rect2(302, 90, 634, 565)
const LENS_M := 5.85
var target: Node3D
var loom: Node3D
var chaser: Ship
var peer: Ship
var camera: Camera3D
var port_center := NOSE
var port_visible := false
var optical := 1.0

var _snapshot: Array
var _paint := ShaderMaterial.new()
var _sky := ShaderMaterial.new()
var _lamps := StandardMaterial3D.new()
var _ticks: Control
var _sun: DirectionalLight3D
var _world: Node3D
var _locked := false
var _capture := false
var _missed := false
var _ring_px := 0.0
var _built := false


func _ready() -> void:
	size = FRAME
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	if not _snapshot.is_empty():
		present(_snapshot[0], _snapshot[1], _snapshot[2])
		_snapshot.clear()


func _build() -> void:
	target = Node3D.new()
	loom = Node3D.new()
	chaser = Ship.new()
	peer = Ship.new()
	camera = Camera3D.new()
	_ticks = Control.new()
	_sun = DirectionalLight3D.new()
	_world = Node3D.new()
	_built = true
	var noise := FastNoiseLite.new()
	noise.seed = 368
	noise.frequency = 0.014
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.54
	var weather := noise.get_seamless_image(512, 512)
	weather.generate_mipmaps()
	_sky.shader = Vela
	_sky.set_shader_parameter("weather", ImageTexture.create_from_image(weather))
	_sky.set_shader_parameter("view_zoom", 0.91)
	_sky.set_shader_parameter("bearing", 0.05)
	var sky := ColorRect.new()
	sky.size = FRAME * 1.36
	sky.pivot_offset = sky.size * 0.5
	sky.position = (FRAME - sky.size) * 0.5
	sky.rotation = -0.249
	sky.material = _sky
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky)
	var window := SubViewportContainer.new()
	window.size = CANVAS
	window.position = FRAME - CANVAS
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(window)
	var screen := SubViewport.new()
	screen.size = Vector2i(CANVAS)
	screen.own_world_3d = true
	screen.transparent_bg = true
	screen.msaa_3d = Viewport.MSAA_2X
	window.add_child(screen)
	screen.add_child(_world)
	_world.add_child(camera)
	camera.current = true
	_light()
	_world.add_child(target)
	_world.add_child(chaser)
	chaser.rotation.x = -PI * 0.5
	target.add_child(loom)
	target.add_child(peer)
	peer.rotation.x = PI * 0.5
	_paint.shader = Paint
	_lamps.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_build_station()
	_ticks.size = FRAME
	_ticks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticks.draw.connect(_draw_scope)
	add_child(_ticks)


func _light() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("98b3dc")
	env.ambient_light_energy = 0.51
	camera.environment = env
	_world.add_child(_sun)
	_sun.look_at(Vector3(0.65, -0.55, -0.64))
	_sun.light_energy = 0.82
	_sun.light_color = Color("ffe4bf")
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.shadow_bias = 0.11
	_sun.shadow_normal_bias = 1.2
	var bounce := DirectionalLight3D.new()
	_world.add_child(bounce)
	bounce.look_at(Vector3(-0.8, 0.43, -0.21))
	bounce.light_color = Color("7ac3ff")
	bounce.light_energy = 0.45


func _build_station() -> void:
	for id in ["collar", "lights", "spine", "truss"]:
		var mesh := Hardware.new()
		mesh.call(id)
		var node := mesh.finish(id, _lamps if id == "lights" else _paint)
		node.rotation.x = PI * 0.5
		if id == "collar" or id == "lights":
			target.add_child(node)
		else:
			loom.add_child(node)
	# Tilt the station spine in the port plane. The docking face stays normal to the axis.
	loom.rotation.z = 0.135


func present(telemetry: Dictionary, vessel: Dictionary, destination: Dictionary) -> void:
	if not is_inside_tree():
		_snapshot = [telemetry.duplicate(true), vessel.duplicate(true), destination.duplicate(true)]
		return
	if not _built:
		_build()
	var z := float(telemetry.get("axial_m", telemetry.get("range_m", 0)))
	var y := float(telemetry.get("lateral_m", 0))
	var pitch := deg_to_rad(float(telemetry.get("axis_error_deg", 0))) * float(telemetry.get("side", 1.0))
	_locked = telemetry.get("locked", false)
	_capture = telemetry.get("mode") == "capture" or (telemetry.get("dwell_ticks", 0) > 0 and not _locked)
	_missed = telemetry.get("missed", false) or z < 0
	var design: Dictionary = destination.get("design", {})
	if design.has("station_id"):
		loom.visible = design.station_id == "loom"
	else:
		loom.visible = design.get("stages", []).is_empty()
	peer.visible = not loom.visible
	if peer.visible:
		peer.build(destination, _paint, true)
	target.position = Vector3(0, -y, -z)
	chaser.visible = _locked
	if _locked:
		chaser.build(vessel, _paint, false)
		_joint()
	else:
		_approach(z, pitch)
	_lamps.albedo_color = UI.RED if _missed else UI.SEA if _locked or _capture else Color("83ddff")
	_sky.set_shader_parameter("height_m", destination.get("altitude_m", 200000.0))
	_sky.set_shader_parameter("turn", wrapf(float(destination.get("angle_rad", 0.75)), -PI, PI))
	_sky.set_shader_parameter("clock_s", vessel.get("elapsed_s", 0.0))
	_sky.set_shader_parameter("horizon_offset", -0.01 if _locked else 0.063 + 0.18 * sin(pitch))
	var behind := camera.is_position_behind(target.position)
	port_center = camera.unproject_position(target.position) + FRAME - CANVAS if not behind else NOSE + Vector2.DOWN * 800
	port_visible = not behind and CLEAR.has_point(port_center)
	_ticks.queue_redraw()


func _approach(z: float, pitch: float) -> void:
	# Positive radial displacement is above the port. The pilot sees it below
	# boresight. Optical framing changes field of view, never the gap or drift.
	var d := maxf(LENS_M + z, 0.01)
	var scale := 102.0 if loom.visible else 24.0
	optical = minf(0.488 / tan(deg_to_rad(0.5)), sqrt(1.0 + pow(d / scale, 1.84)))
	camera.position = Vector3.BACK * LENS_M
	camera.rotation = Vector3(pitch, 0, 0)
	camera.fov = rad_to_deg(2.0 * atan(0.488 / optical))
	camera.near = maxf(0.03, d * 0.02)
	camera.far = maxf(170.0, d * 1.2 + 125.0)
	_sun.shadow_enabled = d < 145.0
	_sun.directional_shadow_max_distance = minf(d + 42.0, 164.0)
	_ring_px = 0.5 * CANVAS.y * 1.58 * optical / (d * 0.488)


func _joint() -> void:
	# The capsule adapter closes the final joint stroke after the controller locks.
	chaser.position = target.position
	var length := chaser.length_m
	var other := 17.0 if loom.visible else peer.length_m
	var focus := target.position + Vector3.BACK * ((length - other) * 0.32)
	var span := maxf(6.7, (length + other) * 0.78)
	camera.fov = 39
	camera.near = 0.065
	camera.far = maxf(200, 8.0 * span)
	camera.position = focus + Vector3(-1.25, 0.57, 0.73).normalized() * (span / tan(deg_to_rad(19.5)))
	camera.look_at(focus)
	optical = 1.0
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 4.0 * span


func _draw_scope() -> void:
	var font := ThemeDB.fallback_font
	var badge := Rect2(NOSE.x - 106, 102, 212, 30)
	_ticks.draw_style_box(UI.box(Color("081927d6"), 5, UI.EDGE), badge)
	var mode := "AXIAL   /   %.1f×" % optical
	if _locked:
		mode = "EXTERIOR   /   LINKED"
	elif _capture:
		mode = "SOFT CAPTURE"
	elif _missed:
		mode = "PAST PORT FACE"
	var tint := UI.RED if _missed else UI.SEA if _locked or _capture else UI.TEXT
	_ticks.draw_string(font, badge.position + Vector2(0, 20), mode, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 14, tint)
	if _locked:
		return
	for i in 4:
		var axis := Vector2.from_angle(PI / 2 * i)
		_line(NOSE + axis * 7, NOSE + axis * 24, UI.SEA)
		_line(NOSE + axis * 30, NOSE + axis * 36, UI.TEXT)
	if port_visible:
		var radius := clampf(_ring_px + 8, 30.0, 220.0)
		for i in 4:
			var a := PI * 0.25 + PI * 0.5 * i
			var start := a - 0.15
			var end := a + 0.15
			_ticks.draw_arc(port_center, radius, start, end, 14, UI.DARK, 4.0, true)
			_ticks.draw_arc(port_center, radius, start, end, 14, UI.SUN, 2.0, true)
		_ticks.draw_circle(port_center, 5, UI.DARK)
		_ticks.draw_circle(port_center, 3, UI.SUN)
	else:
		var sign_y := signf(port_center.y - NOSE.y)
		var edge := Vector2(NOSE.x, 632.0 if sign_y > 0.0 else 158.0)
		_line(edge, edge + Vector2(-14, -sign_y * 13.0), UI.SUN)
		_line(edge, edge + Vector2(14, -sign_y * 13.0), UI.SUN)


func _line(a: Vector2, b: Vector2, tint: Color) -> void:
	_ticks.draw_line(a, b, Color("031322cc"), 4.0, true)
	_ticks.draw_line(a, b, tint, 1.8, true)
