extends RefCounted
## An assembly is a tree of rigid connections. Every edge carries a
## resultant through its child-side face, expressed in assembly axes.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
var parts := {}
var joints := {}
var order := []
var report := {}


static func reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "parts": [], "joints": [], "available": false, "live": false}


static func from_design(design: Dictionary, library) -> Dictionary:
	var records := Craft.Assembly.resolve(design, library)
	if not records:
		return reject("Choose installed parts with finite, resolved transforms.")
	var roots := 0
	var index := {}
	for item in records:
		if not F.whole(item.id) or item.id <= 0 or not F.whole(item.parent) or item.parent < 0:
			return reject("Use stable positive part numbers and zero for the root's parent.")
		if index.has(int(item.id)):
			return reject("Duplicate part number %d." % item.id)
		index[int(item.id)] = true
		roots += int(item.parent == 0)
	for item in records:
		if item.parent and not index.has(int(item.parent)):
			return reject("Part %d has a missing parent." % item.id)
	if roots != 1:
		return reject("Inspect one connected vehicle at a time.")
	var rows := Craft.Assembly.bind(records, library)
	if not rows:
		return reject("Check the installed hardware and parent links for an invalid part or a cycle.")
	return new().build(rows, "design")


static func _socket(a: Dictionary, key: String) -> Dictionary:
	if not key:
		return {}
	var selected := {}
	for mount in a.d.get("mounts", []):
		if mount.id != key:
			continue
		if selected:
			return {}
		var normal := F.rotate(a.r.q, F.array(mount.normal))
		var length := F.norm(normal)
		if not length or not is_finite(length):
			return {}
		selected = {"point": F.add(a.r.p_m, F.rotate(a.r.q, F.array(mount.position))),
			"normal": F.scale(normal, 1.0 / length)}
	return selected


static func _joint(a: Dictionary, parent: Dictionary) -> Dictionary:
	var r: Dictionary = a.r
	var joint := {"child_id": r.id, "parent_id": r.parent, "port": r.get("port", ""), "mate": r.get("mate", ""),
		"attachment": "ambiguous", "normal": null, "point_m": null, "parent_point_m": null,
		"offset_m": null, "alignment_deg": null, "branch_kg": 0.0, "available": false, "measured": false,
		"force_n": null, "moment_nm": null, "axial_n": null, "shear_n": null, "bending_nm": null,
		"torsion_nm": null, "load_n": null, "shear_vector_n": null, "bending_vector_nm": null,
		"parent_force_n": null, "parent_moment_nm": null}
	var child := _socket(a, joint.mate)
	var support := _socket(parent, joint.port)
	if (joint.mate and not child) or (joint.port and not support):
		return joint
	if support:
		joint.parent_point_m = support.point
	if child:
		joint.attachment = "socket"
		joint.point_m = child.point
		joint.normal = child.normal
		if support:
			joint.offset_m = F.norm(F.add(child.point, support.point, -1.0))
			joint.alignment_deg = rad_to_deg(atan2(F.norm(F.cross(child.normal, support.normal)),
				-F.dot(child.normal, support.normal)))
	elif support:
		joint.attachment = "parent"
		joint.point_m = support.point
		joint.normal = F.scale(support.normal, -1.0)
	else:
		var toward := F.add(parent.r.p_m, r.p_m, -1.0)
		var distance := F.norm(toward)
		if distance > 0.0:
			joint.attachment = "inferred"
			joint.point_m = F.add(r.p_m, toward, 0.5)
			joint.normal = F.scale(toward, 1.0 / distance)
	return joint


func build(rows: Dictionary, source: String) -> Dictionary:
	var mass := Craft.Assembly.properties(rows)
	if not mass:
		return reject("The vehicle's mass and inertia do not define a rigid assembly.")
	var children := {}
	var root := 0
	for id in rows:
		children[id] = []
	for id in rows:
		var a: Dictionary = rows[id]
		var r: Dictionary = a.r
		var kg: float = a.d.dry_kg + r.fuel_kg
		parts[id] = {"id": id, "parent_id": r.parent, "part_id": r.part_id, "enabled": r.enabled,
			"name": a.d.name, "position_m": r.p_m.duplicate(), "rotation_q": r.q.duplicate(),
			"mass_kg": kg, "branch_kg": kg, "fuel_kg": r.fuel_kg, "channels": {},
			"applied_n": null, "moment_nm": null}
		if r.parent:
			children[r.parent].append(id)
			joints[id] = _joint(a, rows[r.parent])
		else:
			root = id
	# Iterative traversal keeps deep or non-monotonically numbered stacks
	# independent of call stack depth. Assembly.bind has checked the tree.
	order = [root]
	for id in order:
		order.append_array(children[id])
	order.reverse()
	for id in order:
		if id == root:
			continue
		var part: Dictionary = parts[id]
		joints[id].branch_kg = part.branch_kg
		parts[part.parent_id].branch_kg += part.branch_kg
	report = {"ok": true, "reason": "", "root_id": root, "parts": parts.values(), "joints": joints.values(),
		"source": source, "available": false, "live": false, "measured": false, "sample_s": null, "sample_tick": null,
		"dt_s": null, "mass_kg": mass.kg, "center_m": mass.center, "separation": {},
		"residual_n": null, "residual_nm": null}
	return report
