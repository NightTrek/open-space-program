extends Node3D
## Horizontal fabrication shop. Both ends open over the water. As the eye
## passes behind a wall it cuts away without touching the actual draft.

const Vault = preload("res://client/studios/vault.gd")
const FINISH = preload("res://client/bay/finish.gdshader")
const APRON = preload("res://client/studios/apron.gdshader")
const COAST = preload("res://client/studios/breakwater.gdshader")

var shell := Node3D.new()
var walls: Array[Node3D]
var roof: MeshInstance3D
var deck: MeshInstance3D
var equipment: MeshInstance3D
var light := DirectionalLight3D.new()
var _alloy := ShaderMaterial.new()


func build(camera: Camera3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = COAST
	env.sky.sky_material = atmosphere
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b8d6ee")
	env.ambient_light_energy = 0.367
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color("345779")
	env.fog_density = 0.0040
	camera.environment = env
	light.light_color = Color("ffe6bc")
	light.light_energy = 0.643
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.shadow_bias = 0.04
	add_child(light)
	light.look_at(Vector3(-0.49,-0.721,0.621))
	var rim := DirectionalLight3D.new()
	rim.light_color = Color("94d9ff")
	rim.light_energy = 0.376
	add_child(rim)
	rim.look_at(Vector3(0.79,-0.29,-0.603))
	add_child(shell)
	_alloy.shader = FINISH
	_alloy.set_shader_parameter("facility", true)
	var recess := Vault.new()
	recess.side()
	var rear := Vault.new()
	rear.door()
	var long := recess.finish("SideWall", _alloy)
	var end := rear.finish("OpenShutter", _alloy)
	for i in 4:
		var frame := Node3D.new()
		shell.add_child(frame)
		frame.rotation.y = i*PI/2
		frame.position = frame.basis * Vector3.FORWARD * 20
		walls.append(frame)
		var meshed := long if i%2 else end
		if i >= 2:
			meshed = meshed.duplicate()
		meshed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame.add_child(meshed)
		if i%2 == 0:
			_label(frame,"VELA    /    FLIGHT WORKS", Vector3(0,8.589,0.458),0.0063,Color("d4e4dc"))
			for side in [-1,1]:
				_label(frame, "0%d" % (2+i), Vector3(16.13*side,3.719,0.562),0.026,Color("8da5b3"))
		else:
			for k in 7:
				_label(frame, ("E" if i == 1 else "W") + str(k+1),Vector3((k-3)*5,4.68,0.987),
					0.0063,Color("cfe6ea"))
	var cover := Vault.new()
	cover.roof()
	roof = cover.finish("Vault", _alloy)
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_child(roof)
	var kit := Vault.new()
	kit.equipment()
	equipment = kit.finish("Trailers", _alloy)
	shell.add_child(equipment)
	var plane := PlaneMesh.new()
	plane.size = Vector2(40,64)
	deck = MeshInstance3D.new()
	deck.mesh = plane
	var paint := ShaderMaterial.new()
	paint.shader = APRON
	deck.material_override = paint
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_child(deck)


func _label(frame: Node3D, copy: String, p: Vector3, pixels: float, color: Color) -> void:
	var mark := Label3D.new()
	mark.text = copy
	mark.position = p
	mark.font_size = 82
	mark.outline_size = 0
	mark.double_sided = false
	mark.modulate = color
	mark.pixel_size = pixels
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.add_child(mark)


func adapt(camera: Camera3D, span_m: float, distance: float) -> void:
	var scale_up := maxf(1, span_m / 14.5)
	shell.scale = Vector3.ONE * scale_up
	var eye := shell.to_local(camera.position)
	for wall in walls:
		wall.visible = wall.basis.z.dot(eye-wall.position) > 1.18
	roof.visible = eye.y < 8.0
	deck.visible = eye.y >= 0.0
	equipment.visible = deck.visible
	light.directional_shadow_max_distance = distance + span_m + 14.0
	camera.far = distance + span_m + scale_up * 88.0
	camera.environment.fog_density = 0.0040 / scale_up
