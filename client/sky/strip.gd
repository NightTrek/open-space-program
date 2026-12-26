extends Node3D
## Physical dimensions follow the aircraft pilot's strip. Forward is −Z.

const G = preload("res://client/flight_art/geometry.gd")
const S = preload("res://client/sky/runway.gdshader")
const LENGTH := 2100.0
const WIDTH := 68.0
const FRONT := 76.0
const DIGITS := [63, 6, 91, 79, 102, 109, 125, 7, 127, 111]
const CENTRE := FRONT - 0.5*LENGTH
var _radar: MeshInstance3D
var _sock: MeshInstance3D
var _tarmac := ShaderMaterial.new()


func build(paint: Material, weather: Texture2D) -> void:
	var strip := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = Vector2(WIDTH,LENGTH)
	surface.subdivide_depth = 127
	strip.name = "Runway"
	strip.mesh = surface
	strip.position.z = CENTRE
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tarmac.shader = S
	_tarmac.set_shader_parameter("weather",weather)
	_tarmac.set_shader_parameter("size_m",surface.size)
	_tarmac.set_shader_parameter("centre_z",CENTRE)
	strip.material_override = _tarmac
	add_child(strip)
	var dock := G.new()
	dock.box(Vector3(0,-4,CENTRE),Vector3(WIDTH,5,LENGTH),G.DARK)
	dock.box(Vector3(0,-3,CENTRE),Vector3(WIDTH+0.38,0.42,LENGTH+0.38),G.ORANGE)
	for side in [-1,1]:
		var edge: float = WIDTH*0.5*side
		for i in 106:
			var z := FRONT - 20.0*i
			var local := Vector3(edge,0,z)
			dock.box(local+Vector3.DOWN*0.79,Vector3(0.63,1.56,19.975),G.STEEL)
			dock.box(local+Vector3.UP*0.14,Vector3(0.41,0.34,0.51),G.GASKET)
			dock.box(local+Vector3.UP*0.36,Vector3(0.42,0.18,0.48),G.LAMP)
		var end: float = CENTRE + side*LENGTH*0.5
		dock.box(Vector3(0,-0.79,end),Vector3(WIDTH,1.5,0.55),G.DARK)
		for j in 17:
			dock.box(Vector3(4*j-32,0.08,end),Vector3(0.65,0.14,0.48),G.LAMP)
		for j in 10:
			var beam := Vector3(0,-0.53,end+side*(4+j*5))
			dock.box(beam,Vector3(4.3,0.22,0.36),G.STEEL)
			dock.box(beam+Vector3.UP*0.15,Vector3(4,0.13,0.28),G.RED if j<3 else G.LAMP)
		dock.box(Vector3(0,-1.02,end+side*25),Vector3(0.36,0.84,52.0),G.DARK)
	_tower(dock,paint,Vector3(-48,0,-59))
	for j in 4:
		_hangar(dock,Vector3(58,0,-62-49*j))
	var pole := Vector3(-35,0,-24)
	dock.drum(-0.2,10.22,0.124,G.WHITE,pole,8)
	dock.drum(1.04,1.16,0.186,G.ORANGE,pole,8)
	var sock := G.new()
	for i in 6:
		sock.ring(0.63*i,0.57-i*0.059,0.63*(i+1),0.57-(i+1)*0.059,G.WHITE if i%2 else G.ORANGE,
			Vector3.ZERO,10)
	_sock = sock.finish("Wind",paint)
	_sock.position = pole+Vector3.UP*9.91
	add_child(_sock)
	var paint_deck := ShaderMaterial.new()
	paint_deck.shader = preload("res://client/sky/fittings.gdshader")
	add_child(dock.finish("Fittings",paint_deck))


func _tower(dock: G, paint: Material, p: Vector3) -> void:
	dock.box(p+Vector3.DOWN*3.1,Vector3(29,7,30),G.DARK)
	dock.box(p+Vector3.DOWN*2.2,Vector3(29.3,1.2,30.3),G.GOLD)
	for q in [-1,1]:
		dock.box(p+Vector3(q*3.5,9.5,0),Vector3(2.4,18,8),G.WHITE)
		dock.strut(p+Vector3(-3.5,1.0,4*q),p+Vector3(3.5,18.0,4*q),1.26,G.ORANGE)
		dock.strut(p+Vector3(3.5,1.0,4*q),p+Vector3(-3.5,18.0,4*q),1.26,G.ORANGE)
	dock.box(p+Vector3.UP*8.6,Vector3(10,1.3,10),G.GASKET)
	dock.drum(16,2.1,7.9,G.STEEL,p,12)
	dock.ring(18,6.32,22,7.4,G.GLASS,p,12)
	dock.drum(22,0.94,7.88,G.GASKET,p,12)
	dock.drum(22.94,0.4,7.99,G.GOLD,p,12)
	dock.drum(23.34,1,6.42,G.WHITE,p,12)
	for i in 12:
		var r := G.radial(i*TAU/12)
		dock.strut(p+r*6.32+Vector3.UP*18,p+r*7.4+Vector3.UP*22,0.35,G.GASKET)
	for i in 7:
		dock.drum(24.34+1.4*i,1.4,0.26,G.ORANGE if i%2 else G.WHITE,p+Vector3.RIGHT*4.9,8)
	dock.drum(34.15,0.48,0.34,G.RED,p+Vector3.RIGHT*4.9,8)
	dock.drum(24,4.94,0.54,G.GASKET,p,8)
	var radar := G.new()
	radar.box(Vector3.ZERO,Vector3(7.5,1.4,0.69),G.WHITE)
	radar.box(Vector3(0,-0.68,0),Vector3(7.6,0.23,0.8),G.ORANGE)
	_radar = radar.finish("Radar",paint)
	_radar.position = p+Vector3.UP*29
	add_child(_radar)


func _hangar(dock: G, p: Vector3) -> void:
	dock.box(p+Vector3.DOWN*3.1,Vector3(48,6.1,48),G.DARK)
	dock.box(p+Vector3.UP*5.9,Vector3(31,12,42),G.STEEL)
	dock.box(p+Vector3.UP*12.01,Vector3(32,0.35,43),G.WHITE)
	for side in [-1,1]:
		dock.box(p+Vector3(side*15.51,5,0),Vector3(0.46,10,34),G.GASKET)
		dock.box(p+Vector3(side*15.82,10.1,0),Vector3(0.34,0.8,41.7),G.ORANGE)
		for j in 11:
			dock.box(p+Vector3(15.89*side,11.3,-18+3.6*j),Vector3(0.28,0.84,2.84),G.GLASS)
		for k in 6:
			dock.box(p+Vector3(-15+5*k,5.9,side*21),Vector3(0.56,12,0.65),G.WHITE)


## A true bearing rounded to the nearest ten degrees. North is 36.
static func numbers(angle_rad: float) -> Vector2i:
	var tenth := roundi(fposmod(rad_to_deg(angle_rad), 360.0) / 10.0)
	return Vector2i((tenth + 35) % 36 + 1, (tenth + 17) % 36 + 1)


func sync(radius: float, wind: Vector3, clock: float, angle_rad := PI / 2.0) -> void:
	var labels := numbers(angle_rad)
	_tarmac.set_shader_parameter("digits", Vector4i(DIGITS[labels.x / 10], DIGITS[labels.x % 10],
		DIGITS[labels.y / 10], DIGITS[labels.y % 10]))
	_tarmac.set_shader_parameter("radius_m",radius)
	$Fittings.material_override.set_shader_parameter("radius_m",radius)
	# Keep the mast fittings on the same curved plane as their supports.
	_radar.position.y = 29.0 - Vector2(_radar.position.x, _radar.position.z).length_squared() / (2.0 * radius)
	_sock.position.y = 9.91 - Vector2(_sock.position.x, _sock.position.z).length_squared() / (2.0 * radius)
	_radar.rotation.y = fmod(clock*0.66,TAU)
	var heading := atan2(wind.x,wind.z)
	var lean := PI - atan2(Vector2(wind.x,wind.z).length(),1.62)
	_sock.basis = Basis(Vector3.UP,heading)*Basis(Vector3.RIGHT,lean)
