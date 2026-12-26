extends Node3D
## Four interchangeable inspection covers. All dimensions in metres.
const Shape = preload("res://client/flight_art/geometry.gd")
const FLIGHT = preload("res://client/flight_art/paint.gdshader")
const ESTIMATE = preload("res://tools/art/finish_lab/finish.gdshader")
const Meter = preload("res://tools/art/finish_lab/meter.gd")
const HEIGHT := 1.5
const COVERS := [
	{"id": "ceramic", "rgb": "eeeadd", "roughness": 0.78, "metalness": 0.0},
	{"id": "metal", "rgb": "9ba5a8", "roughness": 0.24, "metalness": 1.0},
	{"id": "paint", "rgb": "e45b2a", "roughness": 0.42, "metalness": 0.0},
	{"id": "glass", "rgb": "08263a", "roughness": 0.08, "metalness": 0.0},
]
const NEUTRALS := [0.8, 0.18, 0.04]
const MARK := Vector3(0.0, 0.008, 0.14)
var camera := Camera3D.new()
var flight := ShaderMaterial.new()
var covers: Array[MeshInstance3D] = []
var estimates: Array[ShaderMaterial] = []


func _material(roughness: float, metalness: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ESTIMATE
	mat.set_shader_parameter("roughness", roughness)
	mat.set_shader_parameter("metalness", metalness)
	return mat


func _cover(color: Color, low: bool) -> MeshInstance3D:
	var shape := Shape.new()
	var sides := 12 if low else 72
	var steps := 2 if low else 12
	# Quarter-round shoulder rolls a highlight out to the edge of the flat target.
	for j in steps:
		var a := PI * 0.5 * j / steps
		var b := PI * 0.5 * (j + 1) / steps
		shape.ring(0.13 * (sin(a) - 1), 0.27 + 0.13 * cos(a),
			0.13 * (sin(b) - 1), 0.27 + 0.13 * cos(b), color, Vector3.ZERO, sides)
	shape.ring(0, 0.27, 0, 0, color, Vector3.ZERO, sides)
	return shape.finish("Cover", flight)


func _flange(low: bool) -> MeshInstance3D:
	var g := Shape.new()
	var sides := 12 if low else 72
	g.drum(-0.25, 0.085, 0.55, Shape.DARK, Vector3.ZERO, 8)
	g.ring(-0.165, 0.55, -0.13, 0.52, Shape.STEEL, Vector3.ZERO, 8)
	g.ring(-0.13, 0.52, -0.13, 0.0, Shape.DARK, Vector3.ZERO, 8)
	g.drum(-0.13, 0.014, 0.445, Shape.GASKET, Vector3.ZERO, sides)
	g.ring(-0.115, 0.432, -0.115, 0.418, Shape.METAL, Vector3.ZERO, sides)
	# A constant registration mark lets the same pixel test run at either detail.
	g.box(MARK - Vector3.UP * 0.004, Vector3(0.26, 0.008, 0.064), Shape.WHITE)
	if not low:
		for i in 8:
			var angle := TAU * i / 8.0
			var base := Shape.radial(angle) * 0.48
			g.drum(-0.13, 0.016, 0.024, Shape.STEEL, base, 12)
			g.drum(-0.114, 0.001, 0.012, Shape.GASKET, base, 6)
			g.ring(-0.114, 0.432, -0.114, 0.418, Shape.GOLD, Vector3.ZERO, 3, angle - 0.06, 0.12)
		for sign_x in [-1, 1]:
			g.box(Vector3(sign_x * 0.16, 0.004, 0.14), Vector3(0.015, 0.008, 0.064), Shape.WHITE)
	return g.finish("Flange", _material(0.48, 0.22))


func build(light: Dictionary, angle: int, low: bool) -> void:
	flight.shader = FLIGHT
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = HEIGHT
	camera.position.z = 5.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("223340")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(light.ambient)
	env.ambient_light_energy = light.energy
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	# A polished metal cover reflects its surroundings even away from the lamps.
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(light.reflection[0])
	sky.sky_horizon_color = Color(light.reflection[1])
	sky.ground_horizon_color = sky.sky_horizon_color
	sky.ground_bottom_color = Color(light.reflection[2])
	env.sky = Sky.new()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky.sky_material = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	camera.environment = env
	add_child(camera)
	for source in light.sources:
		var lamp := DirectionalLight3D.new()
		lamp.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		lamp.basis = Basis.looking_at(-Vector3(source[0], source[1], source[2]), Vector3.UP)
		lamp.light_color = Color(source[3])
		lamp.light_energy = source[4]
		add_child(lamp)
	var flange := _flange(low)
	for i in COVERS.size():
		var face: Dictionary = COVERS[i]
		var cover := _cover(Color(face.rgb), low)
		cover.position.x = -1.94 + i * 1.14
		cover.basis = Basis(Vector3.UP, deg_to_rad(angle)) * Basis(Vector3.RIGHT, PI / 2)
		cover.add_child(flange if i == 0 else flange.duplicate())
		add_child(cover)
		covers.append(cover)
		estimates.append(_material(face.roughness, face.metalness))
	var card := Shape.new()
	for i in NEUTRALS.size():
		var v: float = NEUTRALS[i]
		card.box(_chip(i), Vector3(0.34, 0.31, 0.02), Color(v, v, v).linear_to_srgb())
	add_child(card.finish("GrayScale", _material(1.0, 0.0)))


func _chip(i: int) -> Vector3:
	return Vector3(2.26, 0.37 * (1 - i), -0.1)


func use_estimates(enabled: bool) -> void:
	for i in covers.size():
		covers[i].material_override = estimates[i] if enabled else flight


func measure(image: Image) -> Dictionary:
	var samples := {}
	var scale_px := image.get_height() / HEIGHT
	var radius := floori(0.02 * scale_px)
	var half_width := floori(0.56 * scale_px)
	for i in covers.size():
		var p := Vector2i(camera.unproject_position(covers[i].global_position))
		var mark := Vector2i(camera.unproject_position(covers[i].to_global(MARK)))
		var area := Meter.region(image, Rect2i(p.x - half_width, 0, 2 * half_width, image.get_height()))
		var face := Meter.patch(image, p, radius)
		var bar := Meter.patch(image, mark, radius)
		if not area or not face or not bar:
			return {}
		area.face_y = face.mean_y
		area.mark_y = bar.mean_y
		area.contrast = Meter.contrast(face.mean_y, bar.mean_y)
		samples[COVERS[i].id] = area
	var gray := []
	for i in NEUTRALS.size():
		var patch := Meter.patch(image, Vector2i(camera.unproject_position(_chip(i))), radius)
		if not patch:
			return {}
		gray.append(patch.mean_y)
	return {"covers": samples, "gray_y": gray}
