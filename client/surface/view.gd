extends Control
## Body-relative render proxy. The expedition alone owns pose, time and custody.
const Expedition = preload("res://core/surface/expedition.gd")
const Ground = preload("res://client/surface/ground.gd")
const Kit = preload("res://client/surface/kit.gd")
const SKY = preload("res://client/surface/skein.gdshader")
const PAINT = preload("res://client/flight_art/paint.gdshader")
const FIRE = preload("res://client/flight_art/fire.gdshader")
const FRAME := Vector2(1280, 728)
const DEFAULT_YAW := 0.125
const DEFAULT_PITCH := 0.073
var yaw := DEFAULT_YAW
var pitch := DEFAULT_PITCH
var zoom := 1.0

var camera := Camera3D.new()
var ground := Ground.new()
var lander: MeshInstance3D
var rover: MeshInstance3D
var pilot: MeshInstance3D
var _arms := []
var _legs := []
var _wheels := []
var _outcrops := []
var _beacon: MeshInstance3D
var _base := Node3D.new()
var _relics := Node3D.new()
var _site: Dictionary
var _paint := ShaderMaterial.new()
var _sky := ShaderMaterial.new()
var _jet := MeshInstance3D.new()
var _lamp := OmniLight3D.new()


func _ready() -> void:
	position = Vector2(0, 72)
	size = FRAME
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var noise := FastNoiseLite.new()
	noise.seed = 28176
	noise.frequency = 0.018
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.57
	var tile := noise.get_seamless_image(512, 512)
	tile.generate_mipmaps()
	var field := ImageTexture.create_from_image(tile)
	_sky.shader = SKY
	_sky.set_shader_parameter("field", field)
	var stars := ColorRect.new()
	stars.size = FRAME
	stars.material = _sky
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stars)
	var container := SubViewportContainer.new()
	container.size = FRAME
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(FRAME)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	container.add_child(viewport)
	viewport.add_child(_base)
	_base.add_child(camera)
	camera.near = 0.06
	camera.far = 2100
	camera.fov = 48
	camera.current = true
	_light()
	_paint.shader = PAINT
	_base.add_child(ground)
	ground.build(field, _paint)
	_base.add_child(_relics)
	_build_craft()
	_build_pilot()
	_beacon = _assembly("beacon")
	_base.add_child(_beacon)
	for i in Expedition.Terrain.OUTCROPS.size():
		var cut: Dictionary = Expedition.Terrain.OUTCROPS[i]
		var crystal := _assembly("crystal", [i])
		_base.add_child(crystal)
		crystal.position = _surface(cut.x, cut.z)
		crystal.scale = Vector3.ONE * cut.width
		_outcrops.append(crystal)


func _light() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("98aed9")
	env.ambient_light_energy = 0.53
	camera.environment = env
	var sun := DirectionalLight3D.new()
	_base.add_child(sun)
	sun.look_at(Vector3(0.86, -0.42, -0.28))
	sun.light_energy = 1.02
	sun.light_color = Color("ffebce")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 132
	sun.directional_shadow_split_1 = 0.18
	sun.shadow_bias = 0.16
	sun.shadow_normal_bias = 1.5
	var rim := DirectionalLight3D.new()
	_base.add_child(rim)
	rim.look_at(Vector3(-0.45, -0.4, 0.62))
	rim.light_color = Color("7ebbff")
	rim.light_energy = 0.27


func _assembly(id: String, args := []) -> MeshInstance3D:
	var mesh := Kit.new()
	mesh.callv(id, args)
	return mesh.finish(id, _paint)


func _build_craft() -> void:
	lander = _assembly("lander")
	_base.add_child(lander)
	var plume := CylinderMesh.new()
	plume.top_radius = 0.43
	plume.bottom_radius = 0.13
	plume.height = 2.0
	plume.cap_bottom = false
	plume.cap_top = false
	_jet.mesh = plume
	_jet.material_override = ShaderMaterial.new()
	_jet.material_override.shader = FIRE
	_jet.material_override.set_shader_parameter("vacuum", 0.86)
	_jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lander.add_child(_jet)
	_lamp.omni_range = 5.2
	_lamp.light_color = Color("78bdff")
	_lamp.position.y = -0.25
	lander.add_child(_lamp)
	rover = _assembly("rover")
	_base.add_child(rover)
	var wheel := _assembly("wheel")
	for side in [-1, 1]:
		for i in 3:
			var rim := wheel.duplicate() as MeshInstance3D
			rim.position = Vector3(side * 0.86, 0.332, (i - 1) * 0.86)
			rover.add_child(rim)
			_wheels.append(rim)
	wheel.free()


func _build_pilot() -> void:
	pilot = _assembly("suit")
	_base.add_child(pilot)
	for arms in [false, true]:
		for side in [-1, 1]:
			var upper := _assembly("limb", [arms, false])
			var lower := _assembly("limb", [arms, true])
			upper.position = Vector3(side * 0.311, 0.51, 0) if arms else Vector3(side * 0.134, 0, 0)
			lower.position.y = -0.31 if arms else -0.385
			upper.add_child(lower)
			pilot.add_child(upper)
			if arms:
				_arms.append([upper, lower])
			else:
				_legs.append([upper, lower])


func _surface(x: float, z: float) -> Vector3:
	return Vector3(x, ground.terrain.height(x, z), z)


func _slope(x: float, z: float, angle: float) -> Basis:
	var grade := ground.terrain.gradient(x, z)
	var up := Vector3(-grade.x, 1, -grade.y).normalized()
	var east := up.cross(Kit.radial(angle)).normalized()
	return Basis(east, up, east.cross(up))


func _site_hardware(s: Dictionary) -> void:
	if not is_same(_site, s.site):
		_site = s.site
		for old in _relics.get_children():
			old.free()
		for record in _site.beacons:
			var instrument := _beacon.duplicate() as MeshInstance3D
			_relics.add_child(instrument)
			instrument.visible = true
			instrument.position = _surface(record.x, record.z)
		for record in _site.rovers:
			var car := rover.duplicate() as MeshInstance3D
			_relics.add_child(car)
			car.visible = true
			car.position = _surface(record.x, record.z)
			car.basis = _slope(record.x, record.z, record.yaw)
	_beacon.visible = not s.beacon.is_empty()
	if _beacon.visible:
		_beacon.position = _surface(s.beacon.x, s.beacon.z)
	for i in _outcrops.size():
		_outcrops[i].visible = not Expedition.Terrain.OUTCROPS[i].id in s.site.taken


func _animate(s: Dictionary) -> void:
	var seated: bool = s.phase == "rover"
	var stride := sin(s.walk_m * 4.6) * minf(1, Vector2(s.p_vx, s.p_vz).length())
	pilot.visible = s.phase in ["eva", "rover"]
	if seated:
		pilot.transform = rover.transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.94, 0.065))
	else:
		pilot.position = _surface(s.px, s.pz) + Vector3.UP * (0.83 + 0.04 * absf(stride))
		pilot.rotation.y = s.yaw
	for i in 2:
		var step := stride * (1 if i else -1)
		_legs[i][0].rotation.x = -1.42 if seated else -0.47 * step
		_legs[i][1].rotation.x = 1.29 if seated else 0.44 * maxf(0, step)
		_arms[i][0].rotation.x = -0.71 if seated else 0.32 * step
		_arms[i][1].rotation.x = -0.69 if seated else -0.35
	for wheel in _wheels:
		wheel.basis = Basis(Vector3.RIGHT, s.drive_m / 0.33) * Basis(Vector3.BACK, PI * 0.5)


func present(trip: Expedition) -> void:
	var s := trip.state
	var p := trip.position()
	ground.update_at(p)
	_site_hardware(s)
	lander.position = Vector3(s.x, s.y, s.z)
	lander.basis = _slope(s.x, s.z, 0) if not trip.flying() and s.phase != "departed" else Basis.IDENTITY
	_jet.visible = s.applied > 0
	_lamp.visible = _jet.visible
	if _jet.visible:
		_jet.scale.y = 0.5 + 2.25 * s.applied
		_jet.position.y = 0.335 - _jet.scale.y
		_jet.material_override.set_shader_parameter("heat", 0.65 + s.applied)
		_jet.material_override.set_shader_parameter("clock_s", s.elapsed_s)
		_lamp.light_energy = s.applied * 4.4
	rover.visible = s.rover_deployed
	rover.position = _surface(s.rx, s.rz)
	rover.basis = _slope(s.rx, s.rz, s.rover_yaw)
	_animate(s)
	var focus := lander.position + Vector3.UP * 2.08
	var distance := 11.80
	var tilt := pitch
	if trip.outside():
		var walking: bool = s.phase == "eva"
		focus = _surface(p.x, p.y) + Vector3.UP * (1.09 if walking else 1.17)
		distance = 6.65 if walking else 8.08
		tilt += 0.054
	var offset := Kit.radial(yaw) * cos(tilt) + Vector3.UP * sin(tilt)
	camera.position = focus + offset * distance * zoom
	camera.position.y = maxf(camera.position.y, ground.terrain.height(camera.position.x, camera.position.z) + 0.32)
	camera.look_at(focus)
	var half := tan(deg_to_rad(camera.fov) * 0.5)
	_sky.set_shader_parameter("forward", -camera.basis.z)
	_sky.set_shader_parameter("up", camera.basis.y * half)
	_sky.set_shader_parameter("right", camera.basis.x * half * FRAME.aspect())
