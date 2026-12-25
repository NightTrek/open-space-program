extends Control
## Ship meshes use local metres. The celestial background solves the same
## 3D camera rays against true ephemeris directions and apparent radii.

const Route = preload("res://core/routes/route.gd")
const SkyModel = preload("res://client/window/ephemeris.gd")
const Atlas = preload("res://client/window/atlas.gd")
const Carrier = preload("res://client/window/carrier.gd")
const Hardware = preload("res://client/window/hardware.gd")
const Scope = preload("res://client/window/scope.gd")
const SKY = preload("res://client/window/orbit.gdshader")
const PAINT = preload("res://client/flight_art/paint.gdshader")
const JET = preload("res://client/window/jet.gdshader")
const MODES := ["exterior", "cockpit", "survey"]
const OPENING := Rect2(140, 90, 1000, 580)
const FRAME := Vector2(1280, 800)
const FIELD := 46.0

signal camera_changed(which: String)
var mode := "exterior"
var focus := ""
var primary := "vela"
var detached := false
var powered := false
var discs := {}
var carrier_delta := Vector3.ZERO
var sun_fraction := 1.0
var carrier: Carrier
var lander: MeshInstance3D
var arch: MeshInstance3D
var camera: Camera3D
var scope: Scope
var _scene: SubViewport
var _world: Node3D
var _key: DirectionalLight3D
var _rim: DirectionalLight3D
var _plume: MeshInstance3D
var _instruments: Label3D
var _sky := ShaderMaterial.new()
var _paint := ShaderMaterial.new()
var _pending: Array
var _vantage := {}
var _destination := ""
var _fitted := false
var _dragging := false
var _yaw := 0.0
var _pitch := 0.0
var _zoom := 1.0
var _at_s := 0.0


func _ready() -> void:
	size = FRAME
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not _pending.is_empty():
		present(_pending[0], _pending[1], _pending[2])
		_pending.clear()


func _build() -> void:
	var viewport := SubViewportContainer.new()
	viewport.size = Vector2(1280, 840)
	viewport.position.y = -40
	viewport.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(viewport)
	_scene = SubViewport.new()
	_scene.size = Vector2i(viewport.size)
	_scene.own_world_3d = true
	_scene.handle_input_locally = false
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	if not ("llvmpipe" in adapter or "softpipe" in adapter or "swiftshader" in adapter):
		_scene.msaa_3d = Viewport.MSAA_2X
	viewport.add_child(_scene)
	_world = Node3D.new()
	_scene.add_child(_world)
	camera = Camera3D.new()
	camera.fov = FIELD
	camera.near = 0.04
	camera.far = 1000000.0
	_world.add_child(camera)
	camera.current = true
	_build_sky()
	_paint.shader = PAINT
	carrier = Carrier.new()
	_world.add_child(carrier)
	var hardware := Hardware.new()
	hardware.lander()
	lander = hardware.finish("SurveyLander", _paint)
	_world.add_child(lander)
	var cupola := Hardware.new()
	cupola.cabin()
	arch = cupola.finish("Cupola", _paint)
	arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(arch)
	_instruments = Label3D.new()
	_instruments.position = Vector3(0, -0.239, -0.899)
	_instruments.font_size = 27
	_instruments.outline_size = 0
	_instruments.pixel_size = 0.00055
	_instruments.modulate = Color("acffec")
	arch.add_child(_instruments)
	var jet := Hardware.new()
	jet.ring(-2.87, 0.018, 0.0, 0.421, Color.WHITE)
	_plume = jet.finish("Exhaust", ShaderMaterial.new())
	_plume.material_override.shader = JET
	_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plume.position.y = -1.92
	lander.add_child(_plume)
	scope = Scope.new()
	add_child(scope)
	scope.selected.connect(focus_body)


func _build_sky() -> void:
	_sky.shader = SKY
	_sky.set_shader_parameter("grain", Atlas.noise())
	_sky.set_shader_parameter("scars", Atlas.impacts())
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = _sky
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("acbfda")
	env.ambient_light_energy = 0.49
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.environment = env
	_key = DirectionalLight3D.new()
	_key.light_color = Color("fff1d2")
	_key.shadow_enabled = true
	_key.directional_shadow_max_distance = 74
	_key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_world.add_child(_key)
	_rim = DirectionalLight3D.new()
	_rim.light_color = Color("85caff")
	_rim.light_energy = 0.52
	_world.add_child(_rim)


func present(ship: Dictionary, route: Route, epoch_s: float) -> void:
	if not is_node_ready():
		_pending = [ship.duplicate(true), route, epoch_s]
		return
	if ship.is_empty():
		return
	if not camera:
		_build()
	var sample := SkyModel.sample(ship, route, epoch_s)
	_at_s = epoch_s
	discs = sample.discs
	_vantage = sample.vantage
	primary = _vantage.body
	sun_fraction = sample.direct
	carrier_delta = sample.carrier_delta
	var mission: Dictionary = route.state if route else {}
	_destination = mission.get("plan", {}).get("destination", primary)
	if _destination not in SkyModel.ORDER:
		_destination = primary
	_fitted = not mission.get("lander", {}).is_empty()
	detached = _fitted and not mission.lander.attached
	powered = detached and _vantage.leg in ["descent", "ascent"]
	carrier.build(ship, _paint)
	_pose(sample.carrier_angle, mission)
	_illuminate()
	_look()


# Orient the lander along proper acceleration on powered arcs. Coasting
# attitude is illustrative because the trajectory has no attitude state.
func _pose(carrier_angle: float, mission: Dictionary) -> void:
	var tangent := SkyModel.bearing(carrier_angle + PI / 2.0)
	var up := SkyModel.bearing(carrier_angle)
	var x := Vector3.UP.rotated(tangent, 0.61)
	carrier.basis = Basis(x, tangent, x.cross(tangent))
	carrier.point_collectors(discs.star.direction)
	if detached:
		up = SkyModel.bearing(_vantage.angle_rad)
		var east := SkyModel.bearing(_vantage.angle_rad + PI / 2.0)
		if powered:
			var leg: Dictionary = mission.plan.segments.front()
			var duration: float = leg.end_s - leg.start_s
			var fraction: float = (_at_s - leg.start_s) / duration
			var r: float = _vantage.radius_m
			var ddr: float = (2 * leg.c2 + fraction * 6 * leg.c3) / (duration * duration)
			var omega: float = leg.omega0 + fraction * leg.d_omega
			var ar: float = ddr - r * omega * omega + Route.BODIES.skein.mu / (r * r)
			var ae: float = r * leg.d_omega / duration + 2.0 * _vantage.vertical_mps * omega
			var thrust := up * ar + east * ae
			if not thrust.is_zero_approx():
				up = thrust.normalized()
			_plume.scale.y = sqrt(thrust.length() / 1.5)
			_plume.material_override.set_shader_parameter("pulse", sin(_at_s * 41.0))
		lander.basis = Basis(Vector3.UP, up, Vector3.UP.cross(up))
		lander.position = Vector3.ZERO
		carrier.position = carrier_delta - tangent * 2.22
	else:
		carrier.position = tangent * (carrier.length_m - (4.39 if _fitted else 0.0)) * 0.5
		lander.basis = carrier.basis
		lander.position = carrier.position + tangent * 2.22
	_plume.visible = powered


func _illuminate() -> void:
	var geometry := PackedVector4Array()
	var lighting := PackedVector4Array()
	var shadows := PackedVector4Array()
	for id in SkyModel.ORDER:
		var b: Dictionary = discs[id]
		var n: Vector3 = b.direction
		var sun: Vector3 = b.sun
		geometry.append(Vector4(n.x, n.y, n.z, b.sine))
		lighting.append(Vector4(sun.x, sun.y, sun.z, b.range_m))
		shadows.append(b.shadow)
	_sky.set_shader_parameter("sphere", geometry)
	_sky.set_shader_parameter("sunlight", lighting)
	_sky.set_shader_parameter("occluder", shadows)
	_sky.set_shader_parameter("clock", fposmod(_at_s * 0.000011, TAU))
	_key.light_energy = 0.98 * sun_fraction
	_key.look_at(-discs.star.direction)
	_rim.look_at(Vector3(0, -0.94, 0) + discs.star.direction * 0.34)


func set_camera(which: String) -> void:
	if which not in MODES:
		return
	mode = which
	_pitch = 0.0
	_yaw = 0.0
	_zoom = 1.0
	_dragging = false
	if mode == "survey" and focus.is_empty():
		focus = _destination if _destination in SkyModel.ORDER else primary
	if camera:
		_look()
	camera_changed.emit(mode)


func cycle_camera() -> String:
	set_camera(MODES[(MODES.find(mode) + 1) % MODES.size()])
	return mode


func focus_body(id: String) -> void:
	if id in SkyModel.ORDER:
		focus = id
		set_camera("survey")


func _look() -> void:
	var inspect := mode == "exterior"
	var blocked := detached and SkyModel.obstructed(carrier_delta, discs)
	carrier.visible = inspect and not blocked
	lander.visible = inspect and _fitted
	arch.visible = mode == "cockpit"
	if arch.visible:
		_instruments.text = "Radial  %+.1f m/s     Tangential  %+.1f m/s" % [
			_vantage.vertical_mps, _vantage.horizontal_mps]
	var lens := 1.0
	var distance := 0.0
	var frame: Basis
	if mode == "survey":
		var object: Dictionary = discs[focus]
		frame = Basis.looking_at(object.direction, Vector3.UP)
		lens = tan(object.half_rad) * _zoom / (0.565 * tan(deg_to_rad(FIELD * 0.5)))
	else:
		var dominant := primary
		if primary == "star":
			dominant = _destination
		var b: Dictionary = discs[dominant]
		# Tilt towards the apparent horizon when the nearby sphere overfills
		# the lens. During interplanetary cruise frame the destination marker.
		var arc: float = b.half_rad
		var towards: Vector3 = b.direction
		var tilt := (Vector3.UP * 0.84 - towards.cross(Vector3.UP) * 0.54).normalized()
		if detached and inspect:
			# Look across the descent engine axis from the cabin side.
			tilt = (Vector3.UP * 0.72 + towards.cross(Vector3.UP) * 0.69).normalized()
		var angle := maxf(arc - 0.097, 0.253 if inspect else 0.172)
		if primary == "star" and inspect:
			towards = discs.star.direction
			tilt = (towards.cross(Vector3.UP) * 0.89 + Vector3.UP * 0.43).normalized()
			angle = 0.385
		var ray := towards * cos(angle) + tilt * sin(angle)
		frame = Basis.looking_at(ray, Vector3.UP)
		if inspect:
			frame *= Basis(Vector3.BACK, -0.293)
			var extent := 6.12 if detached else maxf(17.5, carrier.length_m + (4.39 if _fitted else 0.0))
			distance = (1.71 if detached else 1.82) * extent * _zoom
		else:
			lens = _zoom
	var orbit := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	camera.basis = frame * orbit
	camera.position = camera.basis.z * distance
	_sky.set_shader_parameter("forward", -camera.basis.z)
	_sky.set_shader_parameter("lens", lens)
	_sky.set_shader_parameter("star_detail", minf(1.0, lens))
	var optical := tan(deg_to_rad(FIELD * 0.5)) * lens
	scope.present(mode, focus, _destination, _vantage, discs, sun_fraction,
		camera.basis, optical, detached, carrier_delta, blocked)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not camera:
		_dragging = false
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_dragging = false
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if not event.pressed or not OPENING.has_point(point) or scope.over_button(point):
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.double_click:
					set_camera(mode)
				else:
					_dragging = true
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				_zoom *= 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88
				_look()
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var sensitivity := 0.005 if mode == "exterior" else scope.half_tan / 420.0
		_yaw -= event.relative.x * sensitivity
		_pitch += event.relative.y * sensitivity
		_look()
		get_viewport().set_input_as_handled()
