extends Node3D
## A triangle collider is built once per distinct rigid assembly. Picking
## uses the actual render geometry, including the gaps in the engine cluster.

const Parts = preload("res://client/bay/parts.gd")
const FINISH = preload("res://client/bay/finish.gdshader")

var bodies: Array[MeshInstance3D]
var shapes: Array[TriangleMesh]
var _catalogue := {}
var _paint := ShaderMaterial.new()
var _chosen := ShaderMaterial.new()
var _hover := ShaderMaterial.new()


func _init() -> void:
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


func highlight(selected: int, hot: int) -> void:
	for i in bodies.size():
		bodies[i].material_override = _chosen if i == selected else (_hover if i == hot else _paint)


func hit(camera: Camera3D, point: Vector2) -> int:
	var origin := camera.project_ray_origin(point)
	var ray := camera.project_ray_normal(point)
	var best := INF
	var at := -1
	for i in bodies.size():
		var body := bodies[i]
		var start := origin - body.position
		if body.get_aabb().intersects_ray(start, ray) == null:
			continue
		var contact := shapes[i].intersect_ray(start, ray)
		if contact.is_empty():
			continue
		var d := start.distance_squared_to(contact.position)
		if d < best:
			best = d
			at = i
	return at
