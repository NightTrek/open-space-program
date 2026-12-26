extends Node3D
## Presentation only. The resolved draft remains untouched while this node
## turns the entire craft, centres the floor and separates an exploded view.

const Catalog = preload("res://core/parts/catalog.gd")
const Assets = preload("res://client/studios/assets.gd")
const GHOST = preload("res://client/structures/ghost.gdshader")

var actors := {}
var items := {}
var ghosts := []
var basis_hall := Basis.IDENTITY
var bounds := AABB()
var corners := PackedVector3Array()
var library := Assets.new()
var _preview := ShaderMaterial.new()
var _paints := {}
var _empty := true
var _spread := {}
var _assembly := AABB()
var _installed := PackedVector3Array()


func _init() -> void:
	_preview.shader = GHOST
	for mode in ["normal", "selected", "linked", "hot", "disabled"]:
		var paint := ShaderMaterial.new()
		paint.shader = Assets.FINISH
		paint.set_shader_parameter("indoor", 1.0)
		paint.set_shader_parameter("picked", {"selected": 1.0, "linked": 0.81, "hot": 0.58}.get(mode, 0.0))
		paint.set_shader_parameter("disabled", 1.0 if mode == "disabled" else 0.0)
		if mode == "linked":
			paint.set_shader_parameter("ink", Color("ffac51"))
		_paints[mode] = paint


func _include(actor: MeshInstance3D) -> void:
	var box := actor.get_aabb()
	for i in 8:
		var point := actor.transform * box.get_endpoint(i)
		bounds = AABB(point, Vector3.ZERO) if _empty else bounds.expand(point)
		corners.append(point)
		_empty = false


func _pose(item: Dictionary, gap: float) -> Transform3D:
	var transform3: Transform3D = item.transform
	if gap != 0:
		# A subtree receives every displacement of its parent as well as
		# its own offset. Resolve iteratively in any array order.
		var path := []
		var here := item
		while not _spread.has(here.id) and not here.id in path:
			path.append(here.id)
			if not items.has(here.parent):
				break
			here = items[here.parent]
		while not path.is_empty():
			var key: int = path.pop_back()
			var child: Dictionary = item if key == item.id else items[key]
			var delta: Vector3 = _spread.get(child.parent, Vector3.ZERO)
			if items.has(child.parent):
				var direction: Vector3 = child.transform.origin - items[child.parent].transform.origin
				delta += direction.normalized() * gap
			_spread[key] = delta
		transform3.origin += _spread[item.id]
	return Transform3D(basis_hall, Vector3.ZERO) * transform3


func assemble(draft: Dictionary, gap: float, isolate: int) -> void:
	basis_hall = Basis(Vector3.RIGHT, -PI * 0.5) if draft.bay == "horizontal" else Basis.IDENTITY
	items.clear()
	_spread.clear()
	for item in draft.parts:
		items[item.id] = item
	for id in actors.keys():
		if not items.has(id) or actors[id].mesh.resource_name != items[id].part_id:
			actors[id].free()
			actors.erase(id)
	_empty = true
	corners.clear()
	for item in draft.parts:
		var part := Catalog.get_part(item.part_id)
		if part.is_empty():
			continue
		if not actors.has(item.id):
			var actor := library.make(part, _paints.normal)
			actor.name = "Part%d" % item.id
			actors[item.id] = actor
			add_child(actor)
		var piece: MeshInstance3D = actors[item.id]
		piece.transform = _pose(item, gap)
		piece.visible = not isolate or isolate == item.id
		if piece.has_node("Braces"):
			piece.get_node("Braces").free()
		if part.shape == "gear" and not isolate and gap == 0.0:
			Assets.brace(piece, item, items.get(item.parent, {}))
		if piece.visible:
			_include(piece)
	_assembly = bounds
	_installed = corners.duplicate()


# Preview geometry participates in the camera fit, even in an empty studio.
# Preserve the original installed bounds so moving or clearing a ghost
# cannot leave stale extents, offsets or a buried first part.
func _floor() -> void:
	bounds = _assembly
	corners = _installed.duplicate()
	_empty = corners.is_empty()
	for ghost in ghosts:
		if ghost.mesh:
			_include(ghost)
	if _empty:
		bounds = AABB(Vector3(-2,0,-2), Vector3(4,5,4))
		for i in 8:
			corners.append(bounds.get_endpoint(i))
	var middle := bounds.get_center()
	position = -Vector3(middle.x, bounds.position.y, middle.z)
	bounds.position += position
	for i in corners.size():
		corners[i] += position


func preview(placements: Array, gap: float) -> void:
	while ghosts.size() > placements.size():
		ghosts.pop_back().free()
	# Sampled copies are parent-first. Descendants follow the same moved
	# host as their preview root. They never enter the installed pick map.
	var proposed := {}
	var moved := {}
	for i in placements.size():
		var item: Dictionary = placements[i]
		var part := Catalog.get_part(item.part_id)
		if i >= ghosts.size():
			var actor := MeshInstance3D.new()
			actor.name = "Preview%d" % i
			actor.material_override = _preview
			actor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ghosts.append(actor)
			add_child(actor)
		var node: MeshInstance3D = ghosts[i]
		node.mesh = library.mesh_for(part)
		node.transform = Transform3D(basis_hall, Vector3.ZERO) * item.transform
		if gap != 0:
			var offset: Vector3 = moved.get(item.parent, _spread.get(item.parent, Vector3.ZERO))
			if item.has("id"):
				moved[item.id] = offset
			node.position += basis_hall * offset
		if node.has_node("Braces"):
			node.get_node("Braces").free()
		if part.get("shape") == "gear" and gap == 0:
			Assets.brace(node, item, proposed.get(item.parent, items.get(item.parent, {})))
		if item.has("id"):
			proposed[item.id] = item
	_floor()


func highlight(id: int, hot: int, linked: Array) -> void:
	for key in actors:
		var which := "normal" if items[key].get("enabled", true) else "disabled"
		if key == id:
			which = "selected"
		elif key == hot:
			which = "hot"
		elif key in linked:
			which = "linked"
		var piece: MeshInstance3D = actors[key]
		piece.material_override = _paints[which]
		for child in piece.get_children():
			child.material_override = piece.material_override


func hit(camera: Camera3D, at: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(at)
	var ray := camera.project_ray_normal(at)
	var best := INF
	var answer := {}
	for id in actors:
		var actor: MeshInstance3D = actors[id]
		if not actor.visible:
			continue
		var local := actor.global_transform.affine_inverse()
		var start := local * origin
		var direction := local.basis * ray
		# Adjustable suspension braces share the gear's local frame.
		# Keep their collider on the instance, outside the asset cache.
		for index in actor.get_child_count() + 1:
			var node: MeshInstance3D = actor if index == 0 else actor.get_child(index - 1)
			if node.get_aabb().intersects_ray(start, direction) == null:
				continue
			var shape: TriangleMesh
			if index == 0:
				shape = library.collider(node.mesh)
			else:
				if not node.has_meta("triangles"):
					node.set_meta("triangles", node.mesh.generate_triangle_mesh())
				shape = node.get_meta("triangles")
			var contact := shape.intersect_ray(start, direction)
			if contact.is_empty():
				continue
			var d := start.distance_squared_to(contact.position)
			if d < best:
				best = d
				var normal: Vector3 = contact.normal
				answer = {"id": id, "point": contact.position,
					"normal": -normal if normal.dot(direction) > 0 else normal}
	return answer
