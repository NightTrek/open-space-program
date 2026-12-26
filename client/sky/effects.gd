extends RefCounted
## Reusable geometry. Materials retain a separate clock and throttle per outlet.

const FIRE = preload("res://client/flight_art/fire.gdshader")
const CANOPY = preload("res://client/flight_art/vehicle.gd")
const WAKE = preload("res://client/flight_art/vapor.gdshader")
const PAINT = preload("res://client/flight_art/paint.gdshader")
const LIGHT := {
	"hydrogen_oxygen": Color("75befd", 0.42),
	"methane_oxygen": Color("6b86ff", 0.63),
	"hydrolox": Color("75befd", 0.42),
	"methalox": Color("6b86ff", 0.63),
	"kerolox": Color("ff9845", 0.88),
	"ethanol_nitrous": Color("c29dff", 0.52),
	"ethanol_oxygen": Color("879fff", 0.51),
	"propane_oxygen": Color("9998ff", 0.68),
	"solid": Color("ffba66", 0.98),
	"mono": Color("c2d5ea", 0.21),
}
var _gas := BoxMesh.new()
var _fire := {}
var _canopy: ArrayMesh
var _cloth := ShaderMaterial.new()


func _init() -> void:
	_cloth.shader = PAINT
	# All chemical rockets share one volume. The shader expands its
	# sides to 2.81 exit radii at zero pressure and shifts it aft.
	_gas.size = Vector3(2, 1, 2)
	_gas.custom_aabb = AABB(Vector3(-2.81, -1, -2.81), Vector3(5.62, 1, 5.62))


func parachute() -> MeshInstance3D:
	if not _canopy:
		var shell := CANOPY.new()
		shell.build_chute()
		var original := shell.finish("Canopy",_cloth)
		_canopy = original.mesh
		return original
	var next := MeshInstance3D.new()
	next.name = "Canopy"
	next.material_override = _cloth
	next.mesh = _canopy
	return next


# Unit-radius cone of nozzle gas (down) or bow shock (up).
func _profile(shield: bool) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 64 if shield else 28
	for row in 14:
		for i in sides:
			for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE,
					Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				var u: float = (float(i) + corner.x) / sides
				var v: float = (float(row) + corner.y) / 14.0
				var width := (1.0 + sin(PI * v * 3.0) * 0.14) * (1.0 - 0.83 * v)
				if shield:
					width = (1.0-exp(-v*5.7))*1.12 + 0.54*sqrt(v)
				var radial := Vector3(sin(TAU * u),0,cos(TAU * u))
				mesh.set_normal((radial - Vector3.UP*exp(-v*6.1)*3.0).normalized() if shield else radial)
				mesh.set_uv(Vector2(u,v))
				mesh.add_vertex(radial * width + Vector3.UP * v * (1.0 if shield else -1.0))
	return mesh.commit()


func exhaust(propellant: String) -> MeshInstance3D:
	if not LIGHT.has(propellant):
		return flame()
	var outlet := MeshInstance3D.new()
	outlet.name = "Jet"
	outlet.mesh = _gas
	outlet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://client/sky/exhaust.gdshader")
	material.set_shader_parameter("fuel_tint", LIGHT[propellant])
	outlet.material_override = material
	outlet.visible = false
	return outlet


func flame(shield := false) -> MeshInstance3D:
	if not _fire.has(shield):
		_fire[shield] = _profile(shield)
	var outlet := MeshInstance3D.new()
	outlet.name = "BowShock" if shield else "Jet"
	outlet.mesh = _fire[shield]
	outlet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var soot := ShaderMaterial.new()
	soot.shader = preload("res://client/sky/entry.gdshader") if shield else FIRE
	outlet.material_override = soot
	outlet.visible = false
	return outlet


static func vapor(weather: Texture2D) -> MeshInstance3D:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	random.seed = 42097
	for i in 48:
		var tone := Color(random.randf(),random.randf(),random.randf())
		var direction := Vector3(sin(i * 2.4),random.randf_range(0,0.085),cos(i * 2.4))
		for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			mesh.set_uv(uv)
			mesh.set_color(tone)
			mesh.add_vertex(direction)
	var cloud := MeshInstance3D.new()
	cloud.name = "DeckVapor"
	cloud.mesh = mesh.commit()
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.material_override = ShaderMaterial.new()
	cloud.material_override.shader = WAKE
	cloud.material_override.set_shader_parameter("weather",weather)
	cloud.custom_aabb = AABB(Vector3(-1,-0.5,-1),Vector3(2,1.5,2))
	cloud.visible = false
	return cloud
