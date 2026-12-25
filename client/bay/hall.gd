extends Node3D
## A cutaway room. Hide the wall behind the camera when it crosses a
## boundary so the player can always orbit or back away from a tall stack.

const Works = preload("res://client/bay/works.gd")
const FINISH = preload("res://client/bay/finish.gdshader")
const DECK = preload("res://client/bay/deck.gdshader")

var shell := Node3D.new()
var walls: Array[Node3D]
var roof: MeshInstance3D
var deck: MeshInstance3D
var pad: MeshInstance3D
var crane: MeshInstance3D
var equipment: MeshInstance3D
var light := DirectionalLight3D.new()
var _alloy := ShaderMaterial.new()


func build(camera: Camera3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("081522")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("accae7")
	env.ambient_light_energy = 0.51
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = Color("274367")
	env.fog_density = 0.0043
	camera.environment = env
	light.light_color = Color("ffe6bb")
	light.light_energy = 0.905
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.shadow_bias = 0.038
	add_child(light)
	light.look_at(Vector3(0.584, -0.812, -0.361))
	var rim := DirectionalLight3D.new()
	rim.light_color = Color("90d5ff")
	rim.light_energy = 0.653
	add_child(rim)
	rim.look_at(Vector3(-0.49, -0.225, 0.793))
	add_child(shell)
	_alloy.shader = FINISH
	_alloy.set_shader_parameter("facility", true)
	var wall := Works.new()
	wall.wall()
	var wall_mesh := wall.finish("Bulkhead", _alloy)
	wall_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 4:
		var frame := Node3D.new()
		shell.add_child(frame)
		frame.rotation.y = i * PI / 2.0
		frame.position = frame.basis * Vector3.FORWARD * 17
		frame.add_child(wall_mesh if i == 0 else wall_mesh.duplicate())
		walls.append(frame)
		_mark(frame, "%02d" % (3 + i), Vector3(-8.504, 12.739, 0.436), 0.026, Color("6c889b"))
		_mark(frame, "VELA    /    ASSEMBLY", Vector3(0, 13.362, 0.694), 0.0095, Color("6a899a"))
		_mark(frame, ["SEA", "QUAY", "PORT", "DOCK"][i], Vector3(8.642, 12.433, 0.51),
			0.011, Color("c28455"))
	var ceiling := Works.new()
	ceiling.roof()
	roof = _piece(ceiling, "Roof", shell)
	var rails := Works.new()
	rails.crane()
	crane = _piece(rails, "Hoist", shell)
	var supply := Works.new()
	supply.equipment()
	equipment = _piece(supply, "Stores", shell)
	var stand := Works.new()
	stand.platform()
	pad = _piece(stand, "Turntable", self)
	var floor_plate := PlaneMesh.new()
	floor_plate.size = Vector2(34.15, 34.15)
	deck = MeshInstance3D.new()
	deck.mesh = floor_plate
	var paint := ShaderMaterial.new()
	paint.shader = DECK
	deck.material_override = paint
	deck.position.y = -0.902
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_child(deck)


func _piece(builder: Works, title: String, frame: Node3D) -> MeshInstance3D:
	var mesh := builder.finish(title, _alloy)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.add_child(mesh)
	return mesh


func _mark(frame: Node3D, copy: String, pos: Vector3, pixels: float, tint: Color) -> void:
	var label := Label3D.new()
	label.position = pos
	label.text = copy
	label.font_size = 82
	label.outline_size = 0
	label.modulate = tint
	label.pixel_size = pixels
	label.double_sided = false
	frame.add_child(label)


func adapt(camera: Camera3D, span_m: float, distance: float) -> void:
	var scale_up := maxf(1, span_m / 20.25)
	shell.scale = Vector3.ONE * scale_up
	shell.position.y = 0.902 * (scale_up - 1.0)
	var eye := shell.to_local(camera.position)
	for wall in walls:
		wall.visible = wall.basis.z.dot(eye - wall.position) > 2.5
	roof.visible = eye.y < 22.0
	crane.visible = eye.z > -4.69
	deck.visible = eye.y > -0.891
	pad.visible = camera.position.y >= 0.0
	equipment.visible = deck.visible
	light.directional_shadow_max_distance = distance + span_m + 12.0
	camera.far = distance + span_m + scale_up * 72
	camera.environment.fog_density = 0.0043 / scale_up
