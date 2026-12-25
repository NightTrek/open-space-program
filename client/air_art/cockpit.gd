extends Node3D
## Geometry in pilot-eye coordinates. No separate physics or inputs.

const B = preload("res://client/air_art/builder.gd")
const GYRO = preload("res://client/air_art/gyro.gdshader")
var _needles: Array[MeshInstance3D] = []
var _horizon := MeshInstance3D.new()
var _yoke: MeshInstance3D
var _gear_light: MeshInstance3D


func build(mat: Material) -> void:
	var frame := B.new()
	frame.box(Vector3(0, -0.428, -0.72), Vector3(1.84, 0.51, 0.178), B.INK)
	frame.box(Vector3(0, -0.173, -0.716), Vector3(1.89, 0.036, 0.264), B.RUBBER)
	frame.box(Vector3(0, -0.181, -0.582), Vector3(1.74, 0.01, 0.016), B.AMBER)
	frame.box(Vector3(0, -0.375, -1.47), Vector3(1.1, 0.157, 0.95), B.YELLOW)
	frame.box(Vector3(0, -0.289, -1.47), Vector3(0.37, 0.028, 0.95), B.INK)
	for side in [-1, 1]:
		var bottom := Vector3(side * 0.69, -0.215, -0.97)
		var top := Vector3(side * 0.29, 0.49, -0.59)
		frame.strut(bottom, top, 0.068, B.INK)
		frame.strut(bottom + Vector3(side * 0.048, 0, 0), top + Vector3(side * 0.048, 0, 0), 0.042, B.YELLOW)
		frame.strut(Vector3(side * 0.67, -0.189, -0.88), Vector3(side * 0.68, 0.34, -0.5), 0.058, B.RUBBER)
		for j in 5:
			frame.box(Vector3(side * (0.32 + j * 0.038), -0.296, -0.606), Vector3(0.025, 0.075, 0.064), B.RUBBER)
			frame.box(Vector3(side * (0.32 + j * 0.038), -0.282, -0.554), Vector3(0.018, 0.023, 0.057),
				B.AMBER if j == 0 else B.STEEL)
		for j in 4:
			frame.box(Vector3(side * (0.1 + j * 0.049), -0.397, -0.61), Vector3(0.04, 0.024, 0.053), B.STEEL)
		frame.box(Vector3(side * 0.517, -0.225, -0.65), Vector3(0.196, 0.043, 0.186), B.INK)
		frame.box(Vector3(side * 0.517, -0.207, -0.548), Vector3(0.186, 0.017, 0.023), B.YELLOW)
	add_child(frame.finish("Windscreen", mat))
	for i in range(-2, 3):
		_instrument(i, mat)
	var yoke := B.new()
	yoke.box(Vector3.ZERO, Vector3(0.209, 0.026, 0.042), B.RUBBER)
	for side in [-1, 1]:
		yoke.box(Vector3(side * 0.101, 0.013, 0), Vector3(0.023, 0.072, 0.047), B.RUBBER)
		yoke.box(Vector3(side * 0.101, 0.053, 0), Vector3(0.019, 0.009, 0.039), B.AMBER)
	yoke.box(Vector3(0, 0, -0.018), Vector3(0.051, 0.04, 0.078), B.INK)
	yoke.box(Vector3(0, 0.003, 0.036), Vector3(0.033, 0.029, 0.011), B.YELLOW)
	_yoke = yoke.finish("Yoke", mat)
	_yoke.position = Vector3(0, -0.32, -0.446)
	add_child(_yoke)
	var indicator := B.new()
	for i in 3:
		indicator.box(Vector3(-0.233 + 0.026 * i, -0.199, -0.607), Vector3(0.018, 0.008, 0.012), B.CYAN)
	_gear_light = indicator.finish("Undercarriage", mat)
	add_child(_gear_light)


func _instrument(i: int, mat: Material) -> void:
	var center := Vector3(0.123 * i, -0.272, -0.612)
	var bezel := B.new()
	bezel.loft([Vector4(-0.024, 0, 0, 0), Vector4(-0.023, 0.056, 0.056, 0),
		Vector4(0.004, 0.056, 0.056, 0), Vector4(0.007, 0.051, 0.051, 0), Vector4(0.007, 0, 0, 0)],
		[B.INK, B.STEEL, B.METAL, B.RUBBER], center, 32)
	if i == 0:
		_horizon.name = "Horizon"
		var disk := QuadMesh.new()
		disk.size = Vector2(0.095, 0.095)
		_horizon.mesh = disk
		_horizon.material_override = ShaderMaterial.new()
		_horizon.material_override.shader = GYRO
		_horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_horizon.position = center + Vector3.BACK * 0.009
		add_child(_horizon)
		for wing in [-1, 1]:
			bezel.box(center + Vector3(wing * 0.028, 0, 0.016), Vector3(0.021, 0.005, 0.003), B.YELLOW)
		bezel.box(center + Vector3(0, 0, 0.016), Vector3(0.006, 0.006, 0.003), B.YELLOW)
	else:
		var caption := Label3D.new()
		caption.text = ["PROP", "AIR", "", "ALT", "PWR"][i+2]
		caption.font_size = 34
		caption.pixel_size = 0.00034
		caption.outline_size = 0
		caption.modulate = B.CREAM
		caption.position = center + Vector3(0, 0.019, 0.011)
		add_child(caption)
		for j in 25:
			var angle := 2.45 - j * 4.9 / 24
			var rot := Basis(Vector3.BACK, angle)
			var color := B.RED if j > 21 else B.CREAM
			bezel.box(center + rot * Vector3(0, 0.042, 0.01),
				Vector3(0.002, 0.011 if j % 3 == 0 else 0.005, 0.002), color, rot)
		var pointer := B.new()
		pointer.box(Vector3(0, 0.015, 0), Vector3(0.003, 0.053, 0.002), B.CYAN)
		pointer.box(Vector3.ZERO, Vector3(0.008, 0.008, 0.004), B.YELLOW)
		var needle := pointer.finish("Needle" + str(i), mat)
		needle.position = center + Vector3.BACK * 0.014
		add_child(needle)
		_needles.append(needle)
	add_child(bezel.finish("Gauge" + str(i), mat))


func update_instruments(s: Dictionary) -> void:
	_yoke.rotation.z = float(s.get("aileron", 0)) * -0.78
	_yoke.position.z = -0.446 + float(s.get("elevator", 0)) * 0.045
	_horizon.rotation.z = deg_to_rad(s.get("bank_deg", 0))
	_horizon.material_override.set_shader_parameter("pitch_deg", float(s.get("pitch_deg", 0)))
	_gear_light.visible = s.get("gear", 1) > 0.985
	var values := [float(s.get("rpm", 0)) / 2500, float(s.get("airspeed_mps", 0)) / 130,
		float(s.position_m[2]) / 1000, float(s.get("throttle", 0))]
	for i in 4:
		_needles[i].rotation.z = 2.45 - 4.9 * values[i]
