extends Node3D
## A triangle collider is built once per distinct rigid assembly. Picking
## uses the actual render geometry, including the gaps in the engine cluster.

const Parts = preload("res://client/bay/parts.gd")
const Hardware = preload("res://client/structures/hardware.gd")
const GHOST = preload("res://client/structures/ghost.gdshader")
const FINISH = preload("res://client/bay/finish.gdshader")

var bodies: Array[MeshInstance3D]
var shapes: Array[TriangleMesh]
var kits := {}
var _forms := {}
var _ghosts := []
var _ghost_shapes := []
var _preview := ShaderMaterial.new()
var _catalogue := {}
var _paint := ShaderMaterial.new()
var _chosen := ShaderMaterial.new()
var _hover := ShaderMaterial.new()


func _init() -> void:
	_preview.shader = GHOST
	for material in [_paint, _chosen, _hover]:
		material.shader = FINISH
	_chosen.set_shader_parameter("picked", 0.94)
	_hover.set_shader_parameter("picked", 0.59)


func _geometry(p: Dictionary, nr: float) -> Dictionary:
	var key := [p.kind, p.id, p.radius_m, nr, p.index == 0]
	if not _catalogue.has(key):
		var builder := Parts.new()
		match p.kind:
			"Engine": builder.engine(p)
			"Tank": builder.tank(p, nr)
			"Payload": builder.payload(p.id)
		var mesh := builder._mesh.commit()
		_catalogue[key] = {"mesh": mesh, "shape": mesh.generate_triangle_mesh()}
	return _catalogue[key]


func rebuild(layout: Dictionary) -> void:
	ghosts([])
	for kit in kits.values():
		kit.free()
	kits.clear()
	_forms.clear()
	for body in bodies:
		body.free()
	bodies.clear()
	shapes.clear()
	for i in layout.parts.size():
		var p: Dictionary = layout.parts[i]
		var neck: float = layout.parts[i + 1].radius_m if p.kind == "Tank" else 0
		var asset := _geometry(p, neck)
		var mesh := MeshInstance3D.new()
		mesh.name = p.kind + str(p.index)
		mesh.mesh = asset.mesh
		mesh.material_override = _paint
		mesh.position.y = p.y
		add_child(mesh)
		bodies.append(mesh)
		shapes.append(asset.shape)
		if p.kind == "Tank":
			_stencil(mesh, p)
	var prototypes := {}
	for p in layout.hardware:
		var actor := _fitting(p, _paint, prototypes)
		var id := int(p.id)
		kits[id] = actor
		if not _forms.has(actor.mesh):
			_forms[actor.mesh] = actor.mesh.generate_triangle_mesh()


func _fitting(p: Dictionary, paint: Material, prototypes: Dictionary) -> MeshInstance3D:
	var key := [p.part_id, p.stand_off_m, p.mirror]
	var actor: MeshInstance3D
	if prototypes.has(key):
		actor = MeshInstance3D.new()
		actor.mesh = prototypes[key]
		actor.material_override = paint
		Hardware.place(actor, p)
	else:
		actor = Hardware.make(p, paint)
		prototypes[key] = actor.mesh
	add_child(actor)
	return actor


func ghosts(preview: Array) -> void:
	for actor in kits.values():
		actor.show()
	var prototypes := {}
	# Position-only edits (including an entire drag) reuse their GPU meshes.
	# Keep the cache local to the current proposal, even with numeric sliders.
	while _ghosts.size() > preview.size():
		_ghosts.pop_back().free()
		_ghost_shapes.pop_back()
	for i in preview.size():
		var p: Dictionary = preview[i]
		var key := [p.part_id, p.stand_off_m, p.mirror]
		if kits.has(int(p.id)):
			kits[int(p.id)].hide()
		if i < _ghosts.size() and _ghost_shapes[i] == key:
			Hardware.place(_ghosts[i], p)
			prototypes[key] = _ghosts[i].mesh
			continue
		var actor := _fitting(p, _preview, prototypes)
		actor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i == _ghosts.size():
			_ghosts.append(actor)
			_ghost_shapes.append(key)
		else:
			_ghosts[i].free()
			_ghosts[i] = actor
			_ghost_shapes[i] = key


func _stencil(mesh: MeshInstance3D, p: Dictionary) -> void:
	for i in 2:
		var number := Label3D.new()
		number.text = "%02d" % (p.index + 1)
		number.font_size = 82
		number.pixel_size = 0.0092 * p.radius_m
		number.outline_size = 0
		number.modulate = Color("192f45")
		number.double_sided = false
		number.rotation.y = PI * i + 0.121
		number.position = number.basis * Vector3(0, p.height_m * 0.486, p.radius_m + 0.017)
		mesh.add_child(number)


func highlight(selected: int, hot: int, id := 0) -> void:
	for key in kits:
		kits[key].material_override = _chosen if key == id else _paint
	for i in bodies.size():
		bodies[i].material_override = _chosen if i == selected else (_hover if i == hot else _paint)


func _distance(actor: MeshInstance3D, collider: TriangleMesh, origin: Vector3, ray: Vector3) -> float:
	var local := actor.transform.affine_inverse()
	var start := local * origin
	var direction := local.basis * ray
	if actor.get_aabb().intersects_ray(start, direction) == null:
		return INF
	var contact := collider.intersect_ray(start, direction)
	return INF if contact.is_empty() else start.distance_squared_to(contact.position)


func hit(camera: Camera3D, point: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(point)
	var ray := camera.project_ray_normal(point)
	var best := INF
	var at := -1
	var id := 0
	for i in bodies.size():
		var d := _distance(bodies[i], shapes[i], origin, ray)
		if d < best:
			best = d
			at = i
	for key in kits:
		var actor: MeshInstance3D = kits[key]
		if not actor.visible:
			continue
		var d := _distance(actor, _forms[actor.mesh], origin, ray)
		if d < best:
			best = d
			id = key
			at = -1
	return {"piece": at, "id": id}
