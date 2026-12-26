extends Node3D
## A visual companion to one solver body. Mesh origins are fixed in the
## design frame; their common parent follows the instantaneous mass centre.

const Craft = preload("res://core/rigid/craft.gd")
const F = preload("res://core/rigid/frame.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Actuators = preload("res://core/rigid/actuators.gd")
const Assembly = preload("res://core/rigid/assembly.gd")
const Orbit = preload("res://core/rigid/orbit.gd")
const Assets = preload("res://client/studios/assets.gd")
const Effects = preload("res://client/sky/effects.gd")

var rows: Array
var parts := {}
var jets := {}
var chutes := {}
var heating: MeshInstance3D
var hull := AABB()
var bounds := AABB()
var _bound := {}
var _gears := []


func assemble(craft: Craft, kits: Assets, effects: Effects) -> void:
	rows = craft.state.parts
	_bound = Assembly.bind(rows,Catalog)
	var fittings := {}
	for row in rows:
		var pose := craft.transform_of(row.id)
		var d: Dictionary = _bound[row.id].d
		var shell := kits.make(d)
		add_child(shell)
		shell.transform = pose
		var box := pose * shell.get_aabb()
		hull = hull.merge(box) if parts else box
		parts[row.id] = shell
		fittings[row.id] = {"part_id":row.part_id,"transform":pose}
		if not d.gear.is_empty():
			_gears.append(row)
		if not d.engine.is_empty():
			var effect := effects.exhaust(d.propellant)
			jets[row.id] = effect
			add_child(effect)
		if d.shape == "chute":
			var canopy := effects.parachute()
			canopy.visible = false
			chutes[row.id] = canopy
			add_child(canopy)
	for gear in _gears:
		Assets.brace(parts[gear.id],fittings[gear.id],fittings.get(gear.parent,{}))
	heating = effects.flame(true)
	add_child(heating)


func sync(s: Dictionary, frame: Basis, relative: Vector3, attitude: Array) -> void:
	var pose := frame * F.basis(attitude)
	var centre := F.vector(s.com_m)
	transform = Transform3D(pose,relative - pose * centre)
	bounds = hull
	for gear in _gears:
		parts[gear.id].visible = s.controls.gear != 0.0
	var angles := Actuators.angles_rad(_bound,s.controls,s.angular_rps)
	for id in angles:
		_steer(_bound[id],angles[id])
	var air := Orbit.sample(s)
	if chutes:
		var spin := F.rotate(F.conjugate(s.attitude_q),s.environment.rotation_rps)
		var omega := F.vector(F.add(s.angular_rps,spin,-1.0))
		for id in chutes:
			_open(_bound[id],air.flow + omega.cross(_bound[id].p - centre))
	for outlet in jets.values():
		outlet.visible = false
	var active := Actuators.outlets(_bound,s,air,Catalog)
	for id in active:
		_ignite(_bound[id],active[id].direction,active[id].power,air,s.elapsed_s)
	_heat(air,s.elapsed_s)


func _steer(a: Dictionary, tilt: float) -> void:
	var d: Dictionary = a.d.surfaces[0]
	var axis: Vector3 = d.chord.cross(d.normal)
	var hinge: Vector3 = d.chord * (0.5 * a.d.size_m.y) if a.d.shape == "control" else Vector3.ZERO
	var turn := Basis(axis.normalized(),tilt)
	parts[a.r.id].transform = Transform3D(a.b * turn,a.p + a.b * (hinge - turn * hinge))


func _open(a: Dictionary, flow: Vector3) -> void:
	var model: MeshInstance3D = chutes[a.r.id]
	model.visible = a.r.canopy > 0.0
	if not model.visible:
		return
	var radius: float = sqrt(a.d.specs.area_m2 / PI) * a.r.canopy
	var downwind: Vector3 = -flow.normalized() if not flow.is_zero_approx() else basis.transposed().y
	var origin: Vector3 = a.p + downwind * (radius * 1.48 + 0.45 * a.d.length_m)
	model.transform = Transform3D(Basis(Quaternion(Vector3.UP,downwind)).scaled(Vector3.ONE*radius),origin)
	bounds = bounds.merge(model.transform * model.get_aabb())


func _ignite(a: Dictionary, direction: Vector3, power: float, air: Dictionary, clock: float) -> void:
	var jet: MeshInstance3D = jets[a.r.id]
	var base: Vector3 = a.p - a.b.y * (0.5 * a.d.length_m)
	var expansion := 1.0 - smoothstep(0.0,0.6,air.rho)
	var turbo: bool = a.d.shape == "jet"
	var width := Assets.nozzle_radius(a.d) * (0.86 + expansion * 0.19)
	var length := width * (5.0 if turbo else 8.7 + expansion * 3.1) * sqrt(power)
	jet.transform = Transform3D(Basis(Quaternion(Vector3.UP,direction)) * Basis.from_scale(
		Vector3(width,length,width)),base)
	jet.material_override.set_shader_parameter("vacuum",0.83 if turbo else expansion)
	jet.material_override.set_shader_parameter("heat",sqrt(power)*(0.68 if turbo else 1.0))
	jet.material_override.set_shader_parameter("clock_s",fmod(clock,TAU*5))
	jet.visible = true


func _heat(air: Dictionary, clock: float) -> void:
	# Presentation-only intensity; no temperature or damage is inferred.
	var flux := sqrt(air.rho) * pow(air.speed*0.001,3.0)
	var power := smoothstep(0.38,1.59,flux)
	heating.visible = power > 0.0
	if not heating.visible:
		return
	var aft: Vector3 = -air.flow.normalized()
	var axis := Basis(Quaternion(Vector3.UP,aft))
	var box := Transform3D(axis.transposed(),Vector3.ZERO) * hull
	var width := 0.53 * maxf(box.size.x,box.size.z)
	var origin := hull.get_center() - aft * (0.52 * box.size.y)
	var length := box.size.y + width*3.1
	heating.transform = Transform3D(axis * Basis.from_scale(Vector3(width,length,width)),origin)
	heating.material_override.set_shader_parameter("heat",power)
	heating.material_override.set_shader_parameter("clock_s",fmod(clock,TAU*5))
