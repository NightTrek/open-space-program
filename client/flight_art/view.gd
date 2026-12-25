extends Control
## Ship-relative camera. No physics commands or authoritative state live here.

const Assembly = preload("res://core/structures/assembly.gd")
const Rig = preload("res://client/flight_art/rig.gd")
const Tracker = preload("res://client/flight_art/tracker.gd")
const Vehicle = preload("res://client/flight_art/vehicle.gd")
const Platform = preload("res://client/flight_art/platform.gd")
const VELA = preload("res://client/flight_art/vela.gdshader")
const PAINT = preload("res://client/flight_art/paint.gdshader")
const FIRE = preload("res://client/flight_art/fire.gdshader")
const VAPOR = preload("res://client/flight_art/vapor.gdshader")
const WAKE = preload("res://client/flight_art/wake.gdshader")
const FRAME := Vector2(1280, 800)
const CAMERA_AREA := Rect2(295, 95, 645, 560)
const DEFAULT_YAW := 12.0

signal camera_tapped(point: Vector2)

var _press_at := Vector2.ZERO
var interactive := true
var rig := Rig.new()
var tracker := Tracker.new()
var tracking := 0
var assembled := false
var _capsule: Mesh
var rocket := Node3D.new()
var stages: Array[MeshInstance3D] = []
var deck: MeshInstance3D
var chute: MeshInstance3D
var plume: MeshInstance3D
var plasma: MeshInstance3D
var camera := Camera3D.new()
var vapor := MeshInstance3D.new()
var wake := MeshInstance3D.new()
var _scene := SubViewport.new()
var _world := Node3D.new()
var _sky := ShaderMaterial.new()
var _paint := ShaderMaterial.new()
var _payload: MeshInstance3D
var _lamp := OmniLight3D.new()
var _sun := DirectionalLight3D.new()
var _state: Dictionary
var _design: Dictionary
var _starts: Array[float] = []
var _radii: Array[float] = []
var _stack_height := 0.0
var _chute_radius := 0.0
var _previous_stage := -1
var _separation_time := -1.0
var _previous_time := -1.0
var _zoom := 1.0
var _yaw := DEFAULT_YAW
var _dragging := false


func _ready() -> void:
	size = FRAME
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := ColorRect.new()
	background.name = "Vela"
	background.size = FRAME
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.material = _sky
	_sky.shader = VELA
	var noise := FastNoiseLite.new()
	noise.seed = 368
	noise.frequency = 0.014
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.54
	var weather := noise.get_seamless_image(512, 512)
	weather.generate_mipmaps()
	_sky.set_shader_parameter("weather", ImageTexture.create_from_image(weather))
	add_child(background)
	var window := SubViewportContainer.new()
	window.name = "FlightWindow"
	window.size = FRAME
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(window)
	_scene.name = "FlightScene"
	_scene.size = Vector2i(FRAME)
	_scene.own_world_3d = true
	_scene.transparent_bg = true
	_scene.handle_input_locally = false
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	if not ("llvmpipe" in gpu or "softpipe" in gpu or "swiftshader" in gpu):
		_scene.msaa_3d = Viewport.MSAA_2X
	window.add_child(_scene)
	_scene.add_child(_world)
	_world.name = "VehicleFrame"
	_world.add_child(camera)
	camera.name = "InspectionCamera"
	camera.fov = 29
	camera.near = 0.05
	camera.current = true
	_build_lights()
	_paint.shader = PAINT
	rocket.name = "Vehicle"
	_world.add_child(rocket)
	var dock = Platform.new()
	dock.build()
	deck = dock.finish("LaunchPlatform", _paint)
	_world.add_child(deck)
	var shell = Vehicle.new()
	shell.build_capsule()
	_payload = shell.finish("Capsule", _paint)
	_capsule = _payload.mesh
	rocket.add_child(_payload)
	var fabric = Vehicle.new()
	fabric.build_chute()
	chute = fabric.finish("Parachute", _paint)
	chute.visible = false
	rocket.add_child(chute)
	_build_water_effects()
	plume = _flame(false)
	plasma = _flame(true)
	_build_design()
	if not _state.is_empty():
		_update_scene()


func _build_lights() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a9c8e7")
	env.ambient_light_energy = 0.44
	camera.environment = env
	_sun.light_color = Color("ffedcc")
	_sun.light_energy = 0.82
	_sun.rotation_degrees = Vector3(-35, 54, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_world.add_child(_sun)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color("8cceff")
	rim.light_energy = 0.54
	rim.rotation_degrees = Vector3(-21, -126, 0)
	_world.add_child(rim)
	_lamp.light_color = Color("ff822f")
	_lamp.visible = false
	rocket.add_child(_lamp)


func _build_water_effects() -> void:
	var vapor_mesh := SurfaceTool.new()
	vapor_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	random.seed = 42097
	for i in 42:
		var seed_color := Color(random.randf(), random.randf(), random.randf())
		var direction := Vector3(sin(i * 2.4), random.randf_range(0, 0.085), cos(i * 2.4))
		for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			vapor_mesh.set_uv(uv)
			vapor_mesh.set_color(seed_color)
			vapor_mesh.add_vertex(direction)
	vapor.mesh = vapor_mesh.commit()
	vapor.name = "DeckVapor"
	vapor.material_override = ShaderMaterial.new()
	vapor.material_override.shader = VAPOR
	vapor.custom_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 1.5, 2))
	var ocean := PlaneMesh.new()
	ocean.size = Vector2(7, 7)
	ocean.subdivide_depth = 48
	ocean.subdivide_width = 48
	wake.name = "Splashdown"
	wake.mesh = ocean
	wake.material_override = ShaderMaterial.new()
	wake.material_override.shader = WAKE
	for mist in [vapor, wake]:
		mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mist.material_override.set_shader_parameter("weather", _sky.get_shader_parameter("weather"))
		mist.visible = false
		_world.add_child(mist)


func _flame(shield: bool) -> MeshInstance3D:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 14:
		for i in 32:
			for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1),
					Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var u: float = (float(i) + corner.x) / 32
				var v: float = (float(row) + corner.y) / 14
				var width := 1.0 + 2.0 * sqrt(v)
				if not shield:
					width = (1 + sin(PI * v * 3) * 0.14) * (1 - 0.83 * v)
				var radial := Vector3(sin(TAU * u), 0, cos(TAU * u))
				mesh.set_normal(radial)
				mesh.set_uv(Vector2(u, v))
				mesh.add_vertex(radial * width + Vector3.UP * v * (1.0 if shield else -1.0))
	var effect := MeshInstance3D.new()
	effect.name = "EntryPlasma" if shield else "Exhaust"
	effect.mesh = mesh.commit()
	var material := ShaderMaterial.new()
	material.shader = FIRE
	material.set_shader_parameter("shield", shield)
	effect.material_override = material
	effect.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	effect.visible = false
	rocket.add_child(effect)
	return effect


func set_design(design: Dictionary) -> void:
	if _design == design:
		return
	_design = design.duplicate(true)
	if is_node_ready():
		_build_design()
		if not _state.is_empty() and _state.get("design", _design) == _design:
			_update_scene()


func _build_design() -> void:
	tracker.clear()
	tracking = 0
	rig.clear()
	assembled = _design.get("schema") == Assembly.SCHEMA
	for body in stages:
		body.free()
	stages.clear()
	_starts.clear()
	_radii.clear()
	_previous_stage = -1
	var parts: Array = _design.get("stages", [])
	var radius := pow(float(_design.get("payload_kg", 900)) / 900, 1.0 / 3.0)
	_payload.mesh = _capsule
	if assembled:
		radius = Assembly.POD_RADIUS
		var rack := Rig.Parts.new()
		rack.payload(_design.cargo_id)
		_payload.mesh = rack._mesh.commit()
	for spec in parts:
		# A zero drag area is valid in a vacuum experiment. Display a
		# payload-width casing without changing its aerodynamic properties.
		var r := Assembly.core_radius(spec) if assembled else sqrt(float(spec.area_m2) / PI)
		_radii.append(r if r > 0 else radius)
	_radii.append(radius)
	var base := 0.0
	for i in parts.size():
		var r := _radii[i]
		if assembled:
			var kit_stage := rig.stage(parts[i], i, _radii[i + 1], _paint, plume)
			rocket.add_child(kit_stage)
			stages.append(kit_stage)
			_starts.append(base)
			base += Assembly.core_height(parts[i])
			continue
		var capacity := float(parts[i].fuel_kg) / (1000.0 * PI * r * r)
		var h := 4.35 + 1.62 * pow(capacity, 1.0 / 3.0)
		var hull = Vehicle.new()
		hull.build_stage(h, _radii[i + 1] / r, i == 0 and parts.size() > 1, i, i + 1 < parts.size())
		var item: MeshInstance3D = hull.finish("Stage%d" % (i + 1), _paint)
		item.scale = Vector3.ONE * r
		rocket.add_child(item)
		stages.append(item)
		_starts.append(base)
		base += h * r
	_starts.append(base)
	_stack_height = base + (Assembly.POD_HEIGHT if assembled else 2.455 * radius)
	_payload.scale = Vector3.ONE if assembled else Vector3.ONE * radius
	deck.scale = Vector3.ONE * _stack_height
	_chute_radius = sqrt(float(_design.get("parachute_area_m2", 400)) / PI)


func present(state: Dictionary) -> void:
	_state = state.duplicate(true)
	if is_node_ready():
		_update_scene()


func _update_scene() -> void:
	if tracking > 0 and tracking <= _state.get("fragments", []).size():
		if tracker.present(self, _state.fragments[tracking - 1]):
			return
	tracker.clear()
	rocket.show()
	_sky.set_shader_parameter("remote", 0)
	var phase: String = _state.get("phase", "pad")
	var altitude: float = _state.get("altitude_m", 0)
	var time: float = _state.get("elapsed_s", 0)
	var stage := clampi(int(_state.get("stage", 0)), 0, stages.size())
	var radius := _radii[stage]
	var payload_only := stage == stages.size()
	var chute_fraction: float = _state.get("chute_fraction", 0.0)
	var released := phase == "landed" or phase == "crashed"
	var canopy := _chute_radius * sqrt(maxf(0, chute_fraction)) if not released else 0.0
	var vehicle_h := _stack_height - _starts[stage]
	var frame_h := vehicle_h + 2.08 * canopy
	var pitch: float = _state.get("pitch_deg", 0)
	if canopy > 0 or (payload_only and phase in ["descent", "reentry"]):
		pitch = 0 if canopy > 0 else rad_to_deg(atan2(-_state.get("horizontal_mps", 0),
			-_state.get("vertical_mps", -1)))
	if released:
		pitch = 70 if phase == "crashed" else 4
	rocket.rotation.z = -deg_to_rad(pitch)
	# Keep both halves in frame immediately after a continuous stage event.
	# Jumps past a separation must never resurrect the booster in orbit.
	if stage != _previous_stage or time < _previous_time:
		var step := time - _previous_time
		var continuous := _previous_stage >= 0 and step >= 0 and step < 4.0
		_separation_time = time if stage == _previous_stage + 1 and continuous else -1.0
		_previous_stage = stage
	_previous_time = time
	var split_h := 0.0
	if _separation_time >= 0:
		split_h = (_starts[stage] - _starts[stage - 1]) * (1.0 - smoothstep(0, 3, time - _separation_time))
	rocket.position = -rocket.basis.y * (frame_h - split_h) * 0.5
	if released:
		rocket.position.y += vehicle_h * 0.07
	_update_staging(stage, time)
	_payload.position = Vector3.UP * (_starts.back() - _starts[stage])
	chute.visible = canopy > 0
	if chute.visible:
		chute.scale = Vector3.ONE * canopy
		chute.position.y = vehicle_h + 1.48 * canopy
	deck.visible = altitude < _stack_height * 1.65 and stage == 0 and not released
	deck.position.y = -0.5 * vehicle_h - altitude
	var power := 0.0
	if not payload_only and not released and _state.get("thrust_n", 1) > 0:
		power = _state.get("throttle", 0.0)
	vapor.visible = power > 0 and deck.visible
	if vapor.visible:
		vapor.transform = deck.transform
		vapor.material_override.set_shader_parameter("clock_s", time)
		vapor.material_override.set_shader_parameter("power", sqrt(power))
	wake.visible = released
	_paint.set_shader_parameter("splash", released)
	if wake.visible:
		wake.scale = Vector3.ONE * radius
		wake.position.y = -0.26 * vehicle_h if phase == "landed" else 0
		wake.material_override.set_shader_parameter("clock_s", time)
		_paint.set_shader_parameter("waterline", wake.position.y)
	_update_effects(altitude, radius, time, power, payload_only)
	# Keep the freshly separated hardware in shot briefly. Shift the frame
	# toward the departing centre only while its carrier is also visible.
	var focus := Vector3.ZERO
	var field := frame_h + split_h
	if assembled:
		rig.update(self, _state, stage, frame_h, power)
		var bounds := AABB(Vector3.ONE * (-0.5 * field), Vector3.ONE * field)
		for f in _state.get("fragments", []):
			var age: float = _state.fragment_epoch_s - f.release_s
			if not f.kit_id or f.primary != "vela" or age >= 2.0:
				continue
			var actor: Node3D = rig.kits[int(f.kit_id)].node
			if not actor.visible:
				continue
			var distance := actor.position.length() / frame_h
			var weight := (1.0 - smoothstep(1.0, 2.0, age)) * (1.0 - smoothstep(1.2, 2.5, distance))
			var point := actor.position * weight
			var shape: Vector3 = Vector3.ONE * rig.kits[int(f.kit_id)].part.height_m
			bounds = bounds.merge(AABB(point - shape * 0.5, shape))
		focus = bounds.get_center()
		field = bounds.get_longest_axis_size()
	_position_camera(field, altitude, time)
	camera.position += focus
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE


func _update_staging(stage: int, time: float) -> void:
	for i in stages.size():
		var item := stages[i]
		if i >= stage:
			if item.get_parent() != rocket:
				item.reparent(rocket, false)
			item.position = Vector3.UP * (_starts[i] - _starts[stage])
			item.rotation = Vector3.ZERO
			item.visible = true
		else:
			if item.get_parent() != _world:
				item.reparent(_world, false)
			var age := time - _separation_time
			item.visible = i == stage - 1 and _separation_time >= 0 and age < 4
			if item.visible:
				var h := _starts[stage] - _starts[i]
				var gap := h * 0.5 + age * (2.1 + age)
				item.rotation = rocket.rotation + Vector3(-0.15, 0.6, 0.18) * age
				item.position = rocket.position - rocket.basis.y * gap - item.basis.y.normalized() * h * 0.5


func _update_effects(altitude: float, r: float, time: float, power: float, capsule: bool) -> void:
	plume.visible = power > 0.0
	if plume.visible:
		var vacuum := smoothstep(0.0, 74000.0, altitude)
		var width := 0.63 * r * (1.0 + 0.22 * vacuum)
		var length := r * (3.0 + 6.0 * power) * (1.0 + 0.07 * sin(36.8 * time))
		plume.scale = Vector3(width, length, width)
		plume.material_override.set_shader_parameter("vacuum", vacuum)
		plume.material_override.set_shader_parameter("heat", sqrt(power))
		plume.material_override.set_shader_parameter("clock_s", time)
	var airspeed: float = _state.get("airspeed_mps", _state.get("speed_mps", 0))
	var glow := smoothstep(550, 1850, airspeed) * (1.0 - smoothstep(25000, 77000, altitude))
	plasma.visible = capsule and glow > 0 and _state.get("phase") == "reentry"
	if plasma.visible:
		plasma.scale = Vector3(1.07, 3.2 + glow * 5, 1.07) * r
		plasma.material_override.set_shader_parameter("heat", glow)
		plasma.material_override.set_shader_parameter("clock_s", time)
	_lamp.visible = plume.visible or plasma.visible
	_lamp.light_energy = 5 * (power if plume.visible else glow)
	_lamp.omni_range = r * 4
	_lamp.position.y = -r * 0.5


func _position_camera(frame_h: float, altitude: float, time: float) -> void:
	var yaw := deg_to_rad(_yaw)
	var perspective := 1.68 + 0.23 * smoothstep(0.0, _stack_height, altitude)
	if wake.visible or plasma.visible:
		perspective = 2.35
	var distance := perspective * frame_h / (2 * tan(deg_to_rad(camera.fov) * 0.5)) / _zoom
	var slope := 0.123 * (1.0 - smoothstep(0.0, 2000, altitude))
	var eye := Vector3(sin(yaw), slope, cos(yaw))
	var target := Vector3(cos(yaw), 0, -sin(yaw)) * 0.019 + Vector3.DOWN * 0.01
	camera.look_at_from_position((eye + target) * distance, target * distance, Vector3.UP)
	camera.far = distance + frame_h * 4.0
	_sun.directional_shadow_max_distance = distance + frame_h * 1.5
	_sky.set_shader_parameter("height_m", altitude)
	_sky.set_shader_parameter("clock_s", time)
	_sky.set_shader_parameter("turn", _state.get("angle_rad", 0.0))
	_sky.set_shader_parameter("bearing", deg_to_rad(_yaw - DEFAULT_YAW))
	_sky.set_shader_parameter("view_zoom", _zoom)
	_sky.set_shader_parameter("horizon_offset", -slope * 0.3)


func set_camera(yaw_deg: float, zoom: float) -> void:
	if zoom <= 0 or not is_finite(zoom) or not is_finite(yaw_deg):
		return
	_yaw = wrapf(yaw_deg + 180.0, 0.0, 360.0) - 180.0
	_zoom = zoom
	if is_node_ready() and not _state.is_empty():
		_update_scene()


func _input(event: InputEvent) -> void:
	if not interactive or not is_visible_in_tree() or not event is InputEventMouse:
		return
	var pointer := make_input_local(event) as InputEventMouse
	if pointer is InputEventMouseButton and pointer.button_index == MOUSE_BUTTON_LEFT and not pointer.pressed:
		var tapped := _dragging and _press_at.distance_to(pointer.position) <= 5.0
		_dragging = false
		if tapped:
			camera_tapped.emit(pointer.position)
	if not CAMERA_AREA.has_point(pointer.position) and not _dragging:
		return
	if pointer is InputEventMouseButton and pointer.pressed:
		match pointer.button_index:
			MOUSE_BUTTON_LEFT:
				if pointer.double_click:
					set_camera(DEFAULT_YAW, 1.0)
				else:
					_press_at = pointer.position
					_dragging = true
			MOUSE_BUTTON_WHEEL_UP:
				set_camera(_yaw, _zoom * 1.1)
			MOUSE_BUTTON_WHEEL_DOWN:
				set_camera(_yaw, _zoom / 1.1)
			_:
				return
	elif pointer is InputEventMouseMotion and _dragging:
		set_camera(_yaw - pointer.relative.x * 0.35, _zoom)
	else:
		return
	get_viewport().set_input_as_handled()
