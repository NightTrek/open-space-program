extends Node3D
## A twin-float courier. Gear anchors, hinge angles and prop phase are snapshot-driven.

const B = preload("res://client/air_art/builder.gd")
const Cockpit = preload("res://client/air_art/cockpit.gd")
const PAINT = preload("res://client/air_art/paint.gdshader")
const ROTOR = preload("res://client/air_art/rotor.gdshader")
const SEAT := Vector3(0, 0.44, -1.23)
const DIHEDRAL := 0.0699268 # tan(4 degrees)
var shell: MeshInstance3D
var cabin := Cockpit.new()
var pod: MeshInstance3D
var elevator: MeshInstance3D
var rudder: MeshInstance3D
var gear: Array[MeshInstance3D] = []
var props: Array[MeshInstance3D] = []
var flaps: Array[MeshInstance3D] = []
var ailerons: Array[MeshInstance3D] = []
var _blur: Array[MeshInstance3D] = []
var _mat := ShaderMaterial.new()


func build() -> void:
	_mat.shader = PAINT
	var body := B.new()
	var frame := B.new()
	_fuselage(body)
	_tail(body)
	_wheel(0, -2.65)
	for side in [-1, 1]:
		_wing(frame, side)
		_float(frame, side)
		_propulsion(frame, side)
		_wheel(1.85 * side, 0.7)
	shell = body.finish("Hull", _mat)
	add_child(shell)
	add_child(frame.finish("WingAndFloats", _mat))
	var rack := B.new()
	for side in [-1, 1]:
		rack.box(Vector3(side * 0.49, -0.5, 1.42), Vector3(0.56, 0.61, 1.28), B.AMBER)
		for z in [0.98, 1.79]:
			rack.box(Vector3(side * 0.49, -0.5, z), Vector3(0.59, 0.64, 0.09), B.INK)
	pod = rack.finish("Equipment", _mat)
	add_child(pod)
	add_child(cabin)
	cabin.build(_mat)
	cabin.position = SEAT
	show_cabin(false)


func _fuselage(b: B) -> void:
	var sections := [Vector4(-3.45, 0, 0, -0.14), Vector4(-3.34, 0.36, 0.34, -0.1),
		Vector4(-3.06, 0.59, 0.46, -0.08), Vector4(-2.39, 0.8, 0.62, -0.08),
		Vector4(-2.21, 0.84, 0.68, -0.06), Vector4(-1.38, 0.91, 0.97, 0.035),
		Vector4(-0.54, 0.93, 0.97, 0.04), Vector4(0.82, 0.93, 0.93, 0.05),
		Vector4(1.56, 0.84, 0.85, 0.12), Vector4(2.24, 0.65, 0.66, 0.24),
		Vector4(3.79, 0.32, 0.31, 0.55), Vector4(4.88, 0.24, 0.22, 0.68),
		Vector4(5.36, 0.18, 0.16, 0.72), Vector4(5.5, 0, 0, 0.73)]
	b.loft(sections, [B.INK, B.AMBER, B.YELLOW, B.INK, B.YELLOW, B.YELLOW, B.CREAM,
		B.CREAM, B.YELLOW, B.YELLOW, B.AMBER, B.INK, B.STEEL], Vector3.ZERO, 32)
	# Wraparound split windscreen with metal mullions and an anti-glare brow.
	for side in [-1, 1]:
		b.patch(sections[4], sections[5], 0.04 * side, 1.37 * side, B.WINDOW, 0.019)
		b.patch(sections[5], sections[6], 0.81 * side, 1.38 * side, B.WINDOW, 0.019)
		for i in range(5, 11):
			b.patch(sections[i], sections[i+1], 1.53 * side, 1.79 * side, B.INK)
			b.patch(sections[i], sections[i+1], 1.81 * side, 1.9 * side, B.AMBER)
		for z in [-0.24, 0.22, 0.67]:
			var p := Vector3(side * 0.865, 0.36, z)
			b.box(p, Vector3(0.08, 0.43, 0.34), B.INK, Basis(Vector3.BACK, side * 0.32))
			b.box(p + Vector3(side * 0.045, 0.01, 0), Vector3(0.03, 0.35, 0.28),
				B.WINDOW, Basis(Vector3.BACK, side * 0.32))
		for z in [-1.4, -0.53, 0.92]:
			b.box(Vector3(side * 0.929, -0.04, z), Vector3(0.022, 0.5, 0.024), B.STEEL)
		b.box(Vector3(side * 0.95, -0.038, -0.76), Vector3(0.033, 0.043, 0.17), B.CREAM)
		b.strut(Vector3(side * 0.53, 0.52, -2.14), Vector3(side * 0.79, 0.52, -1.31), 0.047, B.INK)
		b.box(Vector3(side * 0.44, -0.19, -3.22), Vector3(0.23, 0.16, 0.19), B.CYAN)
	b.box(Vector3(0, 0.997, 0.15), Vector3(0.56, 0.12, 1.06), B.INK)
	for i in 6:
		b.box(Vector3(0, 1.064, -0.23 + i * 0.133), Vector3(0.44, 0.014, 0.038), B.STEEL)
	b.strut(Vector3(0, 0.97, 1.22), Vector3(0, 1.42, 1.35), 0.042, B.INK)
	b.box(Vector3(0, 1.44, 1.35), Vector3(0.084, 0.091, 0.084), B.RED)


func _tail(b: B) -> void:
	b.airfoil(-3.03, 3.03, 0.8, 0.8, 3.88, 3.88, 4.91, B.YELLOW, B.INK)
	for side in [-1, 1]:
		b.box(Vector3(2.81 * side, 0.81, 4.42), Vector3(0.18, 0.169, 1.03), B.AMBER)
		b.box(Vector3(2.61 * side, 0.81, 4.43), Vector3(0.054, 0.17, 0.97), B.INK)
	var fore := [Vector2(3.05, 0.68), Vector2(4.16, 2.4), Vector2(4.39, 2.54),
		Vector2(5.03, 2.54), Vector2(5.03, 0.68)]
	b.span(-0.093, 0.093, fore, fore, [B.INK, B.AMBER, B.YELLOW, B.INK, B.YELLOW])
	for side in [-1, 1]:
		var x: float = 0.094 * side
		b.quad(Vector3(x, 1.07, 3.38), Vector3(x, 1.76, 3.83),
			Vector3(x, 2.2, 5.02), Vector3(x, 1.55, 5.02), B.INK)
		b.quad(Vector3(x, 1.78, 3.86), Vector3(x, 1.91, 3.96),
			Vector3(x, 2.32, 5.02), Vector3(x, 2.23, 5.02), B.CREAM)
		b.strut(Vector3(x * 1.12, 1.58, 4.28), Vector3(x * 1.12, 1.95, 4.63), 0.087, B.YELLOW)
		b.strut(Vector3(x * 1.12, 1.58, 4.28), Vector3(x * 1.12, 1.6, 4.66), 0.087, B.YELLOW)
	b.box(Vector3(0, 2.584, 4.73), Vector3(0.12, 0.09, 0.14), B.RED)
	var e := B.new()
	e.flap(5.98, 0.46, B.CREAM)
	elevator = e.finish("Elevator", _mat)
	elevator.position = Vector3(-2.99, 0.8, 4.916)
	add_child(elevator)
	var r := B.new()
	var rear := [Vector2(0, 0), Vector2(0, 1.57), Vector2(0.38, 1.57), Vector2(0.46, 0)]
	r.span(-0.065, 0.065, rear, rear, [B.INK, B.AMBER, B.AMBER, B.AMBER])
	rudder = r.finish("Rudder", _mat)
	rudder.position = Vector3(0, 0.92, 5.045)
	add_child(rudder)


func _wing(b: B, side: int) -> void:
	var bands := [0.0, 1.2, 2.35, 3.29, 5.96, 6.12, 6.53, 6.65, 7.56, 7.94]
	var colors := [B.CREAM, B.YELLOW, B.INK, B.YELLOW, B.INK, B.CREAM, B.INK, B.YELLOW, B.AMBER]
	for i in bands.size() - 1:
		var x0: float = bands[i]
		var x1: float = bands[i+1]
		var a := x0 if side > 0 else -x1
		var c := x1 if side > 0 else -x0
		b.airfoil(a, c, 0.65 + absf(a) * DIHEDRAL, 0.65 + absf(c) * DIHEDRAL,
			-1.42 + absf(a) * 0.061, -1.42 + absf(c) * 0.061, 0.61, colors[i], B.INK)
	for i in 2:
		var base := 1.01 if i == 0 else 4.86
		var end := 4.84 if i == 0 else 7.87
		var x := base if side > 0 else -end
		var trailing := B.new()
		trailing.flap(end - base, 0.46 if i == 0 else 0.385, B.CREAM if i == 0 else B.AMBER)
		var flap := trailing.finish(("Flap" if i == 0 else "Aileron") + str(side), _mat)
		flap.position = Vector3(x, 0.65 + absf(x) * DIHEDRAL, 0.621)
		flap.rotation.z = deg_to_rad(4.0 * side)
		add_child(flap)
		if i == 0:
			flaps.append(flap)
		else:
			ailerons.append(flap)
	b.strut(Vector3(side * 0.72, -0.55, -0.09), Vector3(side * 4.58, 0.94, -0.24), 0.104, B.INK)
	b.strut(Vector3(side * 0.72, -0.55, 0.79), Vector3(side * 4.58, 0.94, 0.32), 0.074, B.STEEL)
	b.strut(Vector3(side * 7.92, 1.2, 0), Vector3(side * 7.96, 1.51, 0.19), 0.118, B.AMBER)
	b.box(Vector3(side * 7.93, 1.22, -0.38), Vector3(0.126, 0.115, 0.28), B.RED if side < 0 else B.CYAN)
	b.box(Vector3(side * 3.63, 0.93, -1.19), Vector3(0.34, 0.16, 0.088), B.CYAN)


func _propulsion(b: B, side: int) -> void:
	var center := Vector3(side * 2.8, 0.84, 0)
	b.loft([Vector4(-2.39, 0, 0, 0), Vector4(-2.33, 0.32, 0.32, 0), Vector4(-2.21, 0.45, 0.45, 0),
		Vector4(-2.08, 0.49, 0.49, 0), Vector4(-1.45, 0.5, 0.49, 0), Vector4(-1.37, 0.5, 0.49, 0),
		Vector4(-0.49, 0.48, 0.48, 0), Vector4(0.59, 0.32, 0.32, 0), Vector4(0.9, 0, 0, 0)],
		[B.INK, B.INK, B.AMBER, B.YELLOW, B.INK, B.YELLOW, B.CREAM, B.INK], center)
	for j in 4:
		b.box(center + Vector3(side * 0.49, 0, -1.85 + j * 0.118), Vector3(0.04, 0.244, 0.061), B.INK)
	b.loft([Vector4(-1.44, 0, 0, 0), Vector4(-1.34, 0.15, 0.15, 0),
		Vector4(-0.65, 0.155, 0.155, -0.05), Vector4(-0.64, 0, 0, -0.05)],
		[B.GASKET, B.STEEL, B.RUBBER], center + Vector3(0, -0.5, 0), 16)
	var hub := B.new()
	hub.loft([Vector4(-0.39, 0, 0, 0), Vector4(-0.31, 0.12, 0.12, 0), Vector4(-0.11, 0.19, 0.19, 0),
		Vector4(0.09, 0.2, 0.2, 0), Vector4(0.1, 0, 0, 0)], [B.CREAM, B.AMBER, B.INK, B.INK])
	var location := center + Vector3(0, 0, -2.5)
	var spinner := hub.finish("Spinner" + str(side), _mat)
	spinner.position = location
	add_child(spinner)
	var blades := B.new()
	for i in 4:
		var frame := Basis(Vector3.BACK, i * PI * 0.5)
		var chord := frame * Basis(Vector3.UP, side * 0.27)
		blades.box(frame * Vector3(0, 0.61, 0), Vector3(0.151, 1.05, 0.053), B.RUBBER, chord)
		blades.box(frame * Vector3(0, 1.18, 0), Vector3(0.139, 0.102, 0.05), B.CREAM, chord)
		blades.box(frame * Vector3(0, 1.27, 0), Vector3(0.113, 0.082, 0.048), B.AMBER, chord)
	var blade := blades.finish("Propeller" + str(side), _mat)
	blade.position = location
	add_child(blade)
	props.append(blade)
	var disc := MeshInstance3D.new()
	var disc_mesh := QuadMesh.new()
	disc_mesh.size = Vector2(2.62, 2.62)
	disc.mesh = disc_mesh
	disc.position = location
	disc.name = "Exposure" + str(side)
	disc.material_override = ShaderMaterial.new()
	disc.material_override.shader = ROTOR
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	_blur.append(disc)


func _float(b: B, side: int) -> void:
	var center := Vector3(side * 1.5, -0.92, 0)
	b.loft([Vector4(-3.48, 0, 0, 0.33), Vector4(-3.09, 0.23, 0.2, 0.19),
		Vector4(-2.67, 0.35, 0.31, 0.055), Vector4(-2.2, 0.4, 0.33, 0),
		Vector4(0.52, 0.4, 0.33, 0), Vector4(0.56, 0.38, 0.28, 0.04),
		Vector4(2.2, 0.36, 0.33, 0), Vector4(2.95, 0.25, 0.25, 0.03),
		Vector4(3.21, 0.16, 0.18, 0.07), Vector4(3.24, 0, 0, 0.07)],
		[B.AMBER, B.INK, B.YELLOW, B.CREAM, B.INK, B.CREAM, B.YELLOW, B.INK, B.STEEL], center, 16)
	b.box(center + Vector3(0, 0.284, 0), Vector3(0.47, 0.111, 4.65), B.INK)
	b.box(center + Vector3(side * 0.366, 0.02, -0.16), Vector3(0.09, 0.105, 4.72), B.AMBER)
	for z in [-1.47, 1.32]:
		b.strut(Vector3(side * 0.62, 0.04, z), center + Vector3(0, 0.3, z), 0.132, B.INK)
		b.strut(Vector3(side * 0.45, -0.4, z + 0.44), center + Vector3(0, 0.3, z), 0.095, B.STEEL)
		b.box(center + Vector3(0, 0.35, z), Vector3(0.35, 0.142, 0.28), B.YELLOW)
	b.box(center + Vector3(0, -0.09, 3.32), Vector3(0.05, 0.4, 0.24), B.INK)


func _wheel(x: float, z: float) -> void:
	var w := B.new()
	var r := 0.244 if x == 0 else 0.312
	# Local origin is the tire's lowest contact point at full deployment.
	for band in [Vector3(-0.135, 0.03, r * 0.79), Vector3(-0.106, 0.212, r), Vector3(0.106, 0.03, r * 0.79),
			Vector3(-0.146, 0.292, r * 0.55), Vector3(-0.159, 0.318, r * 0.31)]:
		var color := B.RUBBER if band.z > r * 0.6 else (B.METAL if band.z > r * 0.35 else B.INK)
		w.drum(band.x, band.y, band.z, color, Vector3(-r, 0, 0), 20)
	var wheel := w.finish("Wheel" + str(gear.size()), _mat)
	wheel.rotation.z = -PI * 0.5
	wheel.position = Vector3(x, -1.9, z)
	var leg := B.new()
	leg.box(Vector3(-0.62, 0, 0), Vector3(0.61, 0.102, 0.102), B.STEEL)
	leg.box(Vector3(-1.025, 0, 0), Vector3(0.58, 0.16, 0.16), B.INK)
	leg.box(Vector3(-0.86, 0, 0), Vector3(0.1, 0.179, 0.179), B.AMBER)
	leg.strut(Vector3(-0.46, 0, 0), Vector3(-1.2, -signf(x) * 0.36, 0.39), 0.067, B.METAL)
	wheel.add_child(leg.finish("Strut", _mat))
	add_child(wheel)
	gear.append(wheel)


func show_cabin(pilot: bool) -> void:
	cabin.visible = pilot
	shell.visible = not pilot


func pose(state: Dictionary) -> void:
	var deployment := float(state.get("gear", 1))
	var compression := float(state.get("compression_m", 0))
	var contact_height := 0.0
	for layout in state.get("decks", []):
		if layout.id == state.get("deck_id", ""):
			contact_height = layout.center_m[2]
			break
	for wheel in gear:
		wheel.position.y = -0.45 - 1.45 * deployment
		var travel := 0.0
		if compression > 0 and basis.y.y > 0 and state.get("surface", "") == "deck":
			var depth := contact_height - (transform * wheel.position).y
			travel = clampf(depth / basis.y.y, 0.0, compression)
			wheel.position.y += travel
		wheel.visible = deployment > 0.015
		wheel.get_child(0).scale.x = maxf(0.01, deployment - travel / 1.45)
	var rudder_input := float(state.get("rudder", 0))
	gear[0].rotation.y = -0.42 * rudder_input / (1.0 + pow(state.get("ground_speed_mps", 0) / 12.0, 2))
	rudder.rotation.y = rudder_input * 0.41
	elevator.rotation.x = float(state.get("elevator", 0)) * -0.37
	pod.visible = state.get("equipment_kg", 0) > 0
	var rpm := absf(float(state.get("rpm", 0)))
	for i in 2:
		var side := -1 if i == 0 else 1
		var angle := side * float(state.get("prop_angle_rad", 0))
		props[i].rotation.z = angle
		props[i].visible = rpm < 540.0
		_blur[i].visible = rpm > 200.0
		_blur[i].material_override.set_shader_parameter("phase", angle)
		_blur[i].material_override.set_shader_parameter("blur", smoothstep(200.0, 540.0, rpm))
		flaps[i].rotation.x = float(state.get("flaps", 0)) * 0.64
		ailerons[i].rotation.x = float(state.get("aileron", 0)) * side * -0.36
	cabin.update_instruments(state)
