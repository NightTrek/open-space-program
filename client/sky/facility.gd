extends Node3D
## Hardware local axes are +X across to the right, +Y above the contact
## plane and −Z along the commanded launch bearing. Distances are metres.
const Effects = preload("res://client/sky/effects.gd")
const Platform = preload("res://client/flight_art/platform.gd")
const Strip = preload("res://client/sky/strip.gd")
var _paint := ShaderMaterial.new()
var _weather: Texture2D
var _pad: MeshInstance3D
var _vapor: MeshInstance3D
var _runway: Strip


func build(weather: Texture2D) -> void:
	name = "LaunchSite"
	_weather = weather
	_paint.shader = Effects.PAINT


func _build_deck() -> void:
	var pier := Platform.new()
	pier.build()
	_pad = pier.finish("LaunchTower", _paint)
	add_child(_pad)
	_vapor = Effects.vapor(_weather)
	add_child(_vapor)


## Return the local waterline offset used by the existing sea platforms.
func sync(s: Dictionary, frame: Basis, height: float, clock: float, placement: Dictionary) -> float:
	visible = not placement.is_empty() and placement.offset.length() < 29800.0
	if not visible:
		return 0.0
	transform = Transform3D(frame * placement.axes, frame * placement.offset)
	var horizontal: bool = placement.bay == "horizontal"
	if horizontal and not _runway:
		_runway = Strip.new()
		_runway.name = "Strip"
		_runway.build(_paint, _weather)
		add_child(_runway)
	if not horizontal and not _pad:
		_build_deck()
	if _runway:
		_runway.visible = horizontal
	if _pad:
		_pad.visible = not horizontal
		_vapor.visible = false
	var local: Vector3 = placement.axes.transposed() * -placement.offset
	var e: Dictionary = s.environment
	if horizontal:
		_runway.sync(e.radius_m, placement.wind, clock, placement.bearing_rad)
		var shore := Vector2(maxf(0, absf(local.x) - Strip.WIDTH * 0.5),
			maxf(0, absf(local.z - Strip.CENTRE) - Strip.LENGTH * 0.5))
		return (1.0 - smoothstep(0.0, 170.0, shore.length())) * 5.2
	_pad.scale = Vector3.ONE * height
	if e.density_kg_m3 > 0.0:
		var weight: float = s.mass_kg * e.mu / (e.radius_m * e.radius_m)
		var power := smoothstep(0.0, 1.0, s.thrust_n / maxf(1.0, weight))
		power *= 1.0 - smoothstep(0.63, 2.1, local.length() / height)
		_vapor.visible = power > 0.0
		if _vapor.visible:
			_vapor.scale = _pad.scale
			_vapor.material_override.set_shader_parameter("clock_s", fmod(clock, 65536.0))
			_vapor.material_override.set_shader_parameter("power", power)
	return height * 0.185 * (1.0 - smoothstep(0.0, height * 4.0, Vector2(local.x, local.z).length()))
