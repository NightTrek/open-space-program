extends Node3D
## Planet-locked near scenery in the active craft's moving tangent frame.

const F = preload("res://core/rigid/frame.gd")
const Effects = preload("res://client/sky/effects.gd")
const Platform = preload("res://client/flight_art/platform.gd")
const Strip = preload("res://client/sky/strip.gd")
const Islands = preload("res://client/sky/archipelago.gd")
const Surfaces = preload("res://client/worlds/surfaces.gd")

var site := Node3D.new()
var atmosphere := ShaderMaterial.new()
var _islands: MeshInstance3D
var _env := Environment.new()
var _paint := ShaderMaterial.new()
var _weather: Texture2D
var _pad: MeshInstance3D
var _vapor: MeshInstance3D
var _runway: Strip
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
	_paint.shader = Effects.PAINT
	site.name = "LaunchSite"
	add_child(site)


func _build_deck() -> void:
	var pier := Platform.new()
	pier.build()
	_pad = pier.finish("LaunchTower",_paint)
	site.add_child(_pad)
	_vapor = Effects.vapor(_weather)
	site.add_child(_vapor)


func sync(s: Dictionary, frame: Basis, origin: Array, height: float, epoch_s: float) -> void:
	var e: Dictionary = s.environment
	_altitude = F.norm(origin) - e.radius_m
	var spin := F.spin(F.IDENTITY,e.rotation_rps,s.elapsed_s)
	var base := F.rotate(spin,[0.0,e.radius_m,0.0])
	var shift := frame*F.vector(F.add(base,origin,-1.0))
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
	atmosphere.set_shader_parameter("clock",fmod(s.elapsed_s,65536.0))
	site.visible = home == "vela" and e.surface and shift.length() < 29800.0
	_tide = 0.0
	site.transform = Transform3D(_geographic.transposed(),shift)
	if not site.visible:
		return
	if not _islands:
		_islands = Islands.new().build(_weather)
		site.add_child(_islands)
	var horizontal: bool = s.bay == "horizontal"
	if horizontal and not _runway:
		_runway = Strip.new()
		_runway.build(_paint,_weather)
		site.add_child(_runway)
	if not horizontal and not _pad:
		_build_deck()
	if _runway:
		_runway.visible = horizontal
	if _pad:
		_pad.visible = not horizontal
		_vapor.visible = false
	var local := _geographic * -shift
	if horizontal:
		_runway.sync(e.radius_m,F.vector(e.wind_mps),s.elapsed_s)
		var shore := Vector2(maxf(0,absf(local.x)-34.0),maxf(0,absf(local.z-Strip.CENTRE)-Strip.LENGTH*0.5))
		_tide = (1.0-smoothstep(0.0,170.0,shore.length())) * 5.2
	else:
		_pad.scale = Vector3.ONE*height
		_tide = height * 0.185 * (1.0-smoothstep(0.0,height*4.0,Vector2(local.x,local.z).length()))
		var power := smoothstep(0.0,1.0,s.thrust_n/maxf(1.0,s.mass_kg*9.375))
		power *= 1.0-smoothstep(0.63,2.1,local.length()/height)
		_vapor.visible = power > 0.0
		if _vapor.visible:
			_vapor.scale = _pad.scale
			_vapor.material_override.set_shader_parameter("clock_s",fmod(s.elapsed_s,65536.0))
			_vapor.material_override.set_shader_parameter("power",power)
	_islands.position.y = -_tide
	_islands.material_override.set_shader_parameter("sun",sun)
	_islands.material_override.set_shader_parameter("radius_m",e.radius_m)


func observe(camera: Camera3D, focus_m: float) -> void:
	var at := camera.position
	var footprint := _geographic * (at - site.position)
	atmosphere.set_shader_parameter("height_m",_altitude + at.y)
	atmosphere.set_shader_parameter("tide_m",_tide)
	atmosphere.set_shader_parameter("shore",Vector2(footprint.x,footprint.z))
	_key.directional_shadow_max_distance = focus_m * 1.68 + 15.0
