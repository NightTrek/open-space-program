extends RefCounted
## Reusable geometry. Materials retain a separate clock and throttle per outlet.

const FIRE = preload("res://client/flight_art/fire.gdshader")
const CANOPY = preload("res://client/flight_art/vehicle.gd")
const WAKE = preload("res://client/flight_art/vapor.gdshader")
const PAINT = preload("res://client/flight_art/paint.gdshader")
var _fire := {}
var _canopy: ArrayMesh
var _cloth := ShaderMaterial.new()


func _init() -> void:
	_cloth.shader = PAINT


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
