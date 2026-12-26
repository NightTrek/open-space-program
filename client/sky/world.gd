extends Node3D
## Planet-locked near scenery in the active craft's moving tangent frame.

const F = preload("res://core/rigid/frame.gd")
const Facility = preload("res://client/sky/facility.gd")
const LaunchFrame = preload("res://client/sky/launch_frame.gd")
const Islands = preload("res://client/sky/archipelago.gd")
const Surfaces = preload("res://client/worlds/surfaces.gd")

var site := Facility.new()
var atmosphere := ShaderMaterial.new()
var _islands: MeshInstance3D
var _env := Environment.new()
var _weather: Texture2D
var _reference := Vector3.ZERO
var _key := DirectionalLight3D.new()
var _rim := DirectionalLight3D.new()
var _altitude := 0.0
var _geographic := Basis.IDENTITY
var _tide := 0.0


func build(camera: Camera3D) -> void:
	_weather = Surfaces.texture()
	atmosphere.shader = preload("res://client/sky/vela.gdshader")
	atmosphere.set_shader_parameter("weather",_weather)
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	_env.sky.sky_material = atmosphere
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.ambient_light_color = Color("a4caff")
	camera.environment = _env
	_key.light_color = Color("ffedcf")
	_key.shadow_enabled = true
	_key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key.shadow_bias = 0.038
	_key.shadow_normal_bias = 1.1
	_rim.light_color = Color("8acaff")
	add_child(_key)
	add_child(_rim)
	site.build(_weather)
	add_child(site)


func sync(s: Dictionary, frame: Basis, origin: Array, height: float, epoch_s: float, placement = null) -> void:
	var e: Dictionary = s.environment
	_altitude = F.norm(origin) - e.radius_m
	var display_s: float = epoch_s + s.partial_tick / float(s.hz)
	var spin := F.spin(F.IDENTITY,e.rotation_rps,display_s)
	var base := F.rotate(spin,[0.0,e.radius_m,0.0])
	_reference = frame*F.vector(F.add(base,origin,-1.0))
	_geographic = (frame * F.basis(spin)).transposed()
	var home := Surfaces.System.primary(e)
	var sun := frame * Surfaces.light(home, epoch_s, origin)
	atmosphere.set_shader_parameter("world", Surfaces.terrain(home))
	Surfaces.companion(atmosphere, home, frame, origin, epoch_s)
	var lit := smoothstep(-0.15,0.29,sun.y)
	var horizon := acos(clampf(e.radius_m/(_altitude + e.radius_m),0,1))
	_env.ambient_light_energy = 0.225 + 0.16*lit
	_key.basis = Basis.looking_at(-sun,Vector3.UP if absf(sun.y)<0.98 else Vector3.FORWARD)
	_key.light_energy = 0.75*smoothstep(-0.17,0.15,sun.y + sin(horizon))
	_rim.rotation_degrees = Vector3(-26,-137,0)
	_rim.light_energy = 0.195 + 0.085*lit
	atmosphere.set_shader_parameter("sun",sun)
	atmosphere.set_shader_parameter("radius_m",e.radius_m)
	atmosphere.set_shader_parameter("inertial",frame.transposed())
	atmosphere.set_shader_parameter("geographic",_geographic)
	atmosphere.set_shader_parameter("air",smoothstep(0,0.68,e.density_kg_m3))
	atmosphere.set_shader_parameter("has_ground",e.surface)
	atmosphere.set_shader_parameter("clock",fmod(display_s,65536.0))
	if placement == null:
		placement = LaunchFrame.sample(s, origin, home, display_s)
	var waterline := site.sync(s, frame, height, display_s, placement)
	_tide = waterline if home == "vela" else 0.0
	# The original coastal landmarks stay on their own meridian. A new
	# facility changes neither the geography nor the surrounding islands.
	var coast: bool = home == "vela" and e.surface and _reference.length() < 29800.0
	if _islands:
		_islands.visible = coast
	if not coast:
		return
	if not _islands:
		_islands = Islands.new().build(_weather)
		add_child(_islands)
	var fixed := _geographic.transposed()
	_islands.transform = Transform3D(fixed, _reference - fixed.y * _tide)
	_islands.material_override.set_shader_parameter("sun",sun)
	_islands.material_override.set_shader_parameter("radius_m",e.radius_m)


func observe(camera: Camera3D, focus_m: float) -> void:
	var at := camera.position
	var footprint := _geographic * (at - _reference)
	atmosphere.set_shader_parameter("height_m",_altitude + at.y)
	atmosphere.set_shader_parameter("tide_m",_tide)
	atmosphere.set_shader_parameter("shore",Vector2(footprint.x,footprint.z))
	_key.directional_shadow_max_distance = focus_m * 1.68 + 15.0
