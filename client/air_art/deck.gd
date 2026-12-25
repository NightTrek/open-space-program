extends Node3D
## Deck top is exactly the simulation contact rectangle. All markings share one surface.

const B = preload("res://client/air_art/builder.gd")
const TARMAC = preload("res://client/air_art/tarmac.gdshader")
const PAINT = preload("res://client/air_art/paint.gdshader")
var _extent: Vector2
var _sock: MeshInstance3D
var _radar: MeshInstance3D


func over(point: Vector3) -> bool:
	var local := to_local(point)
	return absf(local.x) <= _extent.x and absf(local.z) <= _extent.y


func build(layout: Dictionary, weather: Texture2D) -> void:
	var size_m := Vector2(layout.width_m, layout.length_m)
	_extent = size_m * 0.5
	var strip := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = size_m
	strip.mesh = surface
	strip.name = "LandingStrip"
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = TARMAC
	mat.set_shader_parameter("weather", weather)
	mat.set_shader_parameter("size_m", size_m)
	var heading := roundi(float(layout.heading_deg) * 0.1)
	mat.set_shader_parameter("heading", posmod(heading-1, 36)+1)
	mat.set_shader_parameter("reverse_heading", posmod(heading+17, 36)+1)
	strip.material_override = mat
	add_child(strip)
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	var body := B.new()
	var x := _extent.x
	var z := _extent.y
	body.box(Vector3(0, -1.7, 0), Vector3(x * 2, 3.3, z * 2), B.INK)
	body.box(Vector3(0, -0.94, 0), Vector3(x * 2 + 0.2, 0.28, z * 2 + 0.2), B.AMBER)
	for side in [-1, 1]:
		var edge: float = x * side
		body.box(Vector3(edge * 0.74, -6.8, 0), Vector3(12, 7.3, z * 2 - minf(12, z)), B.STEEL)
		body.box(Vector3(edge * 0.74, -7.64, 0), Vector3(12.1, 1.7, z * 2 - minf(11.6, z)), B.AMBER)
		body.box(Vector3(edge, -0.35, 0), Vector3(1.35, 0.55, z * 2), B.STEEL)
		for j in 35:
			var at := z * (j / 17.0 - 1.0)
			var pos := Vector3(edge, 0, at)
			body.box(pos + Vector3.UP * 0.135, Vector3(0.35, 0.38, 0.48), B.INK)
			body.box(pos + Vector3.UP * 0.36, Vector3(0.34, 0.16, 0.43), B.CYAN)
			body.box(pos + Vector3.DOWN * 1.89, Vector3(1.44, 2.52, 0.81), B.DARK)
		for j in 23:
			var x_pos := x * (j / 11.0 - 1.0)
			body.box(Vector3(x_pos, 0.045, z * side), Vector3(0.5, 0.13, 0.38), B.CYAN)
		for j in 11:
			var pos := Vector3(0, -0.55, side * (z + 4 + j * 5))
			body.box(pos, Vector3(4.3, 0.22, 0.33), B.STEEL)
			body.box(pos + Vector3.UP * 0.18, Vector3(3.9, 0.19, 0.23), B.RED if j < 3 else B.CYAN)
		body.box(Vector3(0, -1.04, side * (z + 27)), Vector3(0.33, 1.03, 56.0), B.INK)
		var yard := Vector3(edge + 6.7 * side, -1, z * -0.5 * side)
		body.box(yard, Vector3(13.45, 3.6, 42), B.DARK)
		for j in 8:
			var pos := yard + Vector3(0, 3.1, -17.5 + j * 5.0)
			body.box(pos, Vector3(9, 4.52, 4.81), [B.AMBER, B.TRIM, B.STEEL][j % 3])
			for k in [-1, 1]:
				body.box(pos + Vector3(0, 0, k * 2.1), Vector3(9.13, 4.72, 0.17), B.INK)
	_tower(body, paint, Vector3(-x - 10.1, 0, z * 0.32))
	var pole := Vector3(-x - 0.3, 0, z * 0.71)
	body.drum(-0.2, 10.22, 0.114, B.CREAM, pole, 8)
	body.drum(1.04, 1.16, 0.181, B.AMBER, pole, 8)
	var sock := B.new()
	for i in 6:
		sock.ring(0.6*i, 0.54-i*0.058, 0.6*(i+1), 0.54-(i+1)*0.058, B.CREAM if i % 2 else B.AMBER,
			Vector3.ZERO, 10)
	_sock = sock.finish("Wind", paint)
	_sock.position = pole + Vector3.UP * 9.91
	add_child(_sock)
	add_child(body.finish("Pontoon", paint))


func _tower(b: B, paint: Material, base: Vector3) -> void:
	b.box(base + Vector3.DOWN * 3.1, Vector3(21, 8.0, 28.0), B.INK)
	b.box(base + Vector3.DOWN * 2.2, Vector3(21.3, 1.2, 28.3), B.YELLOW)
	for q in [-1, 1]:
		b.box(base + Vector3(q * 3.5, 9.5, 0), Vector3(2.4, 18, 8), B.CREAM)
		b.strut(base + Vector3(-3.5, 1.0, 4*q), base + Vector3(3.5, 18.0, 4*q), 1.26, B.AMBER)
		b.strut(base + Vector3(3.5, 1.0, 4*q), base + Vector3(-3.5, 18.0, 4*q), 1.26, B.AMBER)
	b.box(base + Vector3.UP * 8.6, Vector3(10, 1.3, 10), B.INK)
	b.drum(16, 2.1, 7.9, B.STEEL, base, 12)
	b.ring(18, 6.32, 22, 7.4, B.WINDOW, base, 12)
	b.drum(22, 0.94, 7.88, B.INK, base, 12)
	b.drum(22.94, 0.4, 7.99, B.YELLOW, base, 12)
	b.drum(23.34, 1, 6.42, B.CREAM, base, 12)
	for i in 12:
		var r := B.radial(i * TAU / 12)
		b.strut(base + r * 6.32 + Vector3.UP * 18, base + r * 7.4 + Vector3.UP * 22, 0.35, B.INK)
	for i in 7:
		b.drum(24.34 + 1.4 * i, 1.4, 0.26, B.AMBER if i % 2 else B.CREAM,
			base + Vector3.RIGHT * 4.9, 8)
	b.drum(34.15, 0.48, 0.34, B.RED, base + Vector3.RIGHT * 4.9, 8)
	b.drum(24, 4.94, 0.54, B.INK, base, 8)
	var radar := B.new()
	radar.box(Vector3.ZERO, Vector3(7.5, 1.4, 0.69), B.CREAM)
	radar.box(Vector3(0, -0.68, 0), Vector3(7.6, 0.23, 0.8), B.AMBER)
	_radar = radar.finish("Radar", paint)
	_radar.position = base + Vector3.UP * 29
	add_child(_radar)


func update_wind(wind: Vector3, time: float) -> void:
	_radar.rotation.y = time * 0.6
	var horizontal := Vector2(wind.x, wind.z)
	var heading := atan2(horizontal.x, horizontal.y) - rotation.y
	var tilt := PI - atan2(horizontal.length(), 1.62)
	_sock.basis = Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, tilt)
