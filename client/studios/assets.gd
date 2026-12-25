extends RefCounted
## One cached vertex-painted mesh per catalog identity. The holder owns its
## caches so closing a studio or flight releases any unused GPU resources.

const Drive = preload("res://client/studios/drive.gd")
const Paired = preload("res://client/studios/paired.gd")
const Airframe = preload("res://client/studios/airframe.gd")
const Structure = preload("res://client/studios/structure.gd")
const Systems = preload("res://client/studios/systems.gd")
const FINISH = preload("res://client/studios/finish.gdshader")

var _library := {}
var _shapes := {}
var _paint := ShaderMaterial.new()


func _init() -> void:
	_paint.shader = FINISH


func mesh_for(part: Dictionary) -> ArrayMesh:
	if part.is_empty():
		return null
	var key: Array = [part.namespace, part.revision, part.id]
	if not _library.has(key):
		var builder
		match part.shape:
			"engine", "tank": builder = Paired.new() if Paired.supports(part) else Drive.new()
			"booster", "sphere", "thruster": builder = Drive.new()
			"fuselage", "wing", "control", "fin", "jet", "intake", "gear", "float", "cockpit":
				builder = Airframe.new()
			"adapter", "port", "cone", "fairing", "ring", "decoupler", "truss", "beam", "strut", "rack":
				builder = Structure.new()
			"box", "sensor", "chute", "leg", "wheel", "panel", "dish", "capsule", "cabin", "shield":
				builder = Systems.new()
			_:
				push_error("Missing visual recipe for " + part.id)
				return null
		builder.prepare(part)
		builder.build()
		_library[key] = builder.bake()
	return _library[key]


func make(part: Dictionary, material: Material = null) -> MeshInstance3D:
	var mesh := mesh_for(part)
	if not mesh:
		return null
	var actor := MeshInstance3D.new()
	actor.name = part.id
	actor.mesh = mesh
	actor.material_override = material if material else _paint
	return actor


func collider(mesh: ArrayMesh) -> TriangleMesh:
	if not _shapes.has(mesh):
		_shapes[mesh] = mesh.generate_triangle_mesh()
	return _shapes[mesh]


static func feed_mark(species: String) -> String:
	return Paired.MARKS.get(species, "")


static func nozzle_radius(part: Dictionary) -> float:
	if part.shape == "engine" and Paired.supports(part):
		return Paired.mouth(part) * part.radius_m
	var ratio: float = {"jet": 0.62, "booster": 0.71, "engine": 0.94, "thruster": 0.93}.get(part.shape, 0.0)
	return ratio * float(part.radius_m)


# The suspension includes a telescoping triangular mount. The gear's wheel
# remains exactly on the solver's contact point, while the two supports run
# to the nearest part of the parent shell. Both poses are in the craft frame.
static func brace(actor: MeshInstance3D, item: Dictionary, host: Dictionary) -> MeshInstance3D:
	if not actor or actor.has_node("Braces") or host.is_empty():
		return null
	var catalog = preload("res://core/parts/catalog.gd")
	var gear: Dictionary = catalog.get_part(item.part_id)
	var shell: Dictionary = catalog.get_part(host.part_id)
	if shell.is_empty() or gear.is_empty() or gear.shape != "gear":
		return null
	var local: Transform3D = host.transform.affine_inverse() * item.transform
	var plate: Vector3 = Vector3.BACK * gear.size_m.z * 0.5
	var at := local * plate
	var goal: Vector3
	if shell.shape in ["cockpit", "fuselage", "jet", "cabin", "tank", "capsule"]:
		var u := clampf(0.5 + at.y / shell.size_m.y, 0.08, 0.92)
		var radius := lerpf(shell.specs.get("bottom_radius_m", shell.radius_m),
			shell.specs.get("top_radius_m", shell.radius_m), u)
		var offset := Vector3(at.x, 0.0, at.z).limit_length(radius * 0.91)
		goal = offset + Vector3.UP * ((u - 0.5) * shell.size_m.y)
	else:
		var extents: Vector3 = shell.size_m * 0.46
		goal = at.clamp(-extents, extents)
	var end := local.affine_inverse() * goal
	var width: float = minf(gear.size_m.x, gear.size_m.y) * 0.25
	if plate.distance_to(end) <= width:
		return null
	var struts := preload("res://client/flight_art/geometry.gd").new()
	for side in [-1, 1]:
		var edge: Vector3 = Vector3.UP * gear.size_m.y * 0.304 * side
		var base := plate + edge
		var target := end + edge * 1.418
		struts.strut(base, target, width, Color("627688"))
		struts.strut(base.lerp(target, 0.28), base.lerp(target, 0.69), width * 1.07, Color("e1e9e9"))
		struts.strut(target, target.lerp(base, 0.219), width * 1.34, Color("e58c45"))
		struts.box(target, Vector3.ONE * width * 1.7, Color("526978"))
		struts.box(base, Vector3.ONE * width * 1.26, Color("20394b"))
	struts.strut(plate, end, width*0.57, Color("172431"))
	var link := struts.finish("Braces", actor.material_override)
	actor.add_child(link)
	return link
