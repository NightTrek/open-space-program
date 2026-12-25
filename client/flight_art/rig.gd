extends RefCounted
## The launch vehicle reuses the bay's hardware, dimensions and per-nozzle
## layout. Only visible geometry lives here. Flight always owns the release.

const Parts = preload("res://client/bay/parts.gd")
const Assembly = preload("res://core/structures/assembly.gd")
const Hardware = preload("res://client/structures/hardware.gd")
const Split = preload("res://core/separation/split.gd")
const Release = preload("res://core/separation/release.gd")
const Bodies = preload("res://core/flight/bodies.gd")
const BELLS = preload("res://client/yard/hull.gd").BELLS
const DT := 1.0 / 120.0
const VELA := Bodies.ALL.vela

var kits := {}
var jets := []
var _shapes := {}


func clear() -> void:
	for kit in kits.values():
		kit.node.free()
	kits.clear()
	jets.clear()
	_shapes.clear()


func _line(stage: Node3D, index: int, id: int, point: Vector3, r: float, prototype: MeshInstance3D) -> void:
	var fire := MeshInstance3D.new()
	fire.name = "Jet"
	fire.mesh = prototype.mesh
	fire.material_override = prototype.material_override
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.position = point
	fire.visible = false
	stage.add_child(fire)
	jets.append({"node": fire, "stage": index, "kit": id, "radius_m": r})


func _motor(node: MeshInstance3D, index: int, spec: Dictionary, r: float, plume: MeshInstance3D) -> void:
	match BELLS[spec.engine_id]:
		1:
			_line(node, index, 0, Vector3.ZERO, r * (0.54 if spec.engine_id == "wren" else 0.719), plume)
		3:
			for i in 3:
				_line(node, index, 0, Parts.radial(TAU * i / 3 + PI) * (r * 0.525), 0.421 * r, plume)
		5:
			_line(node, index, 0, Vector3.ZERO, r * 0.269, plume)
			for i in 4:
				_line(node, index, 0, Parts.radial(TAU * i / 4 + PI / 4) * (r * 0.617), 0.318 * r, plume)


func stage(spec: Dictionary, index: int, neck: float, paint: Material, plume: MeshInstance3D) -> MeshInstance3D:
	var engine := Parts.new()
	var tank := Parts.new()
	var r := Assembly.core_radius(spec)
	var h := Assembly.engine_height(spec)
	var height := Assembly.tank_height(spec)
	engine.engine({"id": spec.engine_id, "index": index, "radius_m": r, "height_m": h})
	tank.tank({"id": spec.tank_id, "index": index, "radius_m": r, "height_m": height}, neck)
	engine._mesh.append_from(tank._mesh.commit(), 0, Transform3D(Basis.IDENTITY, Vector3.UP * h))
	var shell := engine.finish("Stage%d" % (index + 1), paint)
	_motor(shell, index, spec, r, plume)
	for p in Assembly.parts(spec):
		var key := [p.part_id, p.stand_off_m, p.mirror]
		var kit: MeshInstance3D
		if _shapes.has(key):
			kit = MeshInstance3D.new()
			kit.mesh = _shapes[key]
			kit.material_override = paint
			Hardware.place(kit, p)
		else:
			kit = Hardware.make(p, paint)
			_shapes[key] = kit.mesh
		kit.name = "Kit%d" % p.id
		shell.add_child(kit)
		kits[p.id] = {"node": kit, "part": p, "stage": index}
		if p.thrust_n == 0:
			continue
		var amount := 2 if p.part_id == "manta" else 1
		for i in amount:
			var start := Vector3((i - 0.5 * (amount - 1)) * p.radius_m * 0.807, -0.5 * p.height_m, 0)
			_line(kit, index, p.id, start, p.radius_m * (0.375 if amount == 2 else 0.744), plume)
	return shell


# The coast solver samples a passive stage less often than the powered one.
# Project the residual fraction of a sample without advancing either clock.
static func relative(s: Dictionary, f: Dictionary) -> Vector3:
	var t: float = maxf(0.0, s.fragment_epoch_s - f.release_s - f.tick * DT)
	var angle: float = f.angle_rad - s.angle_rad
	var r: float = VELA.radius_m + f.altitude_m
	var x := r * sin(angle)
	var y: float = r * cos(angle) - (VELA.radius_m + s.altitude_m)
	if f.phase not in ["landed", "crashed"]:
		var u: float = f.vertical_mps - 0.5 * t * VELA.mu / (r * r)
		x += t * (f.horizontal_mps * cos(angle) + u * sin(angle))
		y += t * (u * cos(angle) - f.horizontal_mps * sin(angle))
	return Vector3(x, y, 0)


func update(host: Control, s: Dictionary, stage_index: int, body_height: float, power: float) -> void:
	var separated := {}
	var shell := {}
	var origin := Vector3.ZERO
	for f in s.get("fragments", []):
		if f.kit_id:
			separated[int(f.kit_id)] = f
		else:
			shell[int(f.stage_index)] = f
	if not s.get("fragments", []).is_empty() and s.has("design") and s.design == host._design:
		var centre: Dictionary = Split.components(s, Release.effective(s, stage_index), [], false)[0]
		origin = host.rocket.position + host.rocket.basis * Vector3(centre.x, centre.y, 0.0)
		for index in shell:
			var f: Dictionary = shell[index]
			if f.izz_kgm2 == 0.0 or index >= stage_index:
				continue
			var actor: MeshInstance3D = host.stages[index]
			var at: Vector3 = origin + relative(s, f)
			actor.visible = f.primary == "vela" and at.length() <= host.camera.far + body_height
			if actor.visible:
				actor.rotation.z = -deg_to_rad(f.pitch_deg) - (f.angle_rad - s.angle_rad)
				actor.position = at - actor.basis * Vector3(f.centre_x_m, f.centre_y_m, 0.0)
	for id in kits:
		var kit: Dictionary = kits[id]
		var actor: MeshInstance3D = kit.node
		var p: Dictionary = kit.part
		var parent: Node3D = host.stages[kit.stage]
		if not separated.has(id):
			if actor.get_parent() != parent:
				actor.reparent(parent, false)
				Hardware.place(actor, p)
			actor.visible = true
			continue
		if actor.get_parent() != host._world:
			actor.reparent(host._world, false)
		var f: Dictionary = separated[id]
		var at: Vector3 = origin + relative(s, f) + Vector3.BACK * p.z_m
		actor.visible = f.primary == "vela" and at.length() <= host.camera.far + body_height
		if actor.visible:
			var angle: float = -deg_to_rad(f.pitch_deg) - (f.angle_rad - s.angle_rad)
			actor.transform = Transform3D(Basis(Vector3.BACK, angle) * Basis(Vector3.UP, p.angle_rad), at)
	for jet in jets:
		var fire: MeshInstance3D = jet.node
		fire.visible = stage_index == jet.stage and power > 0 and not separated.has(jet.kit)
		if fire.visible:
			var width: float = jet.radius_m * (0.94 + 0.21 * smoothstep(0, 74000, s.altitude_m))
			var length: float = jet.radius_m * (5.0 + 8.0 * power) * (1.0 + 0.045 * sin(s.elapsed_s * 36.0 + jet.kit))
			fire.scale = Vector3(width, length, width)
	host.plume.visible = false


func attach_visible(parent: Node3D, stage_index: int, s: Dictionary) -> void:
	var released := {}
	for f in s.fragments:
		if f.kit_id:
			released[int(f.kit_id)] = true
	for id in kits:
		var kit: Dictionary = kits[id]
		if kit.stage != stage_index or released.has(id):
			continue
		var node := MeshInstance3D.new()
		node.mesh = kit.node.mesh
		node.material_override = kit.node.material_override
		Hardware.place(node, kit.part)
		parent.add_child(node)
