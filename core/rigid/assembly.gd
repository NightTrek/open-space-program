extends RefCounted
## Resolve construction records once. A row is JSON data. Its runtime
## companion contains only geometry and references to catalogue definitions.
const F = preload("res://core/rigid/frame.gd")
const Exposure := preload("res://core/rigid/exposure.gd")
const Layout := preload("res://core/rigid/layout.gd")
const ROUND := ["engine", "booster", "jet", "intake", "tank", "fuselage", "ring",
	"decoupler", "adapter", "truss", "cone", "fairing", "capsule", "cockpit",
	"cabin", "shield", "chute", "port", "wheel"]


static func resolve(design: Dictionary, library) -> Array:
	if not design.get("parts") is Array:
		return []
	var result := []
	for part in design.parts:
		if not part is Dictionary or not part.get("transform") is Transform3D or not part.get("part_id") is String:
			return []
		var t: Transform3D = part.transform
		if not t.is_finite() or not is_equal_approx(t.basis.determinant(), 1.0):
			return []
		if not t.basis.is_equal_approx(t.basis.orthonormalized()):
			return []
		var d: Dictionary = library.get_part(part.part_id)
		var fill = part.get("fill", 1.0)
		if d.is_empty() or not F.number(fill):
			return []
		result.append({"id": part.get("id"), "part_id": part.part_id, "parent": part.get("parent"),
			"port": part.get("port", ""), "mate": part.get("mate", ""),
			"stage": part.get("stage", 0), "enabled": part.get("enabled", true),
			"p_m": F.array(t.origin), "q": F.quaternion(t.basis.get_rotation_quaternion()),
			"fill": float(fill), "fuel_kg": d.fuel_kg * fill, "lit": false,
			"wheel_nms": F.ZERO.duplicate(), "spool": 0.0, "canopy": 0.0, "released": false})
	return result


static func _valid(r: Variant, library) -> bool:
	if not r is Dictionary or not r.get("part_id") is String:
		return false
	for field in ["id", "parent", "stage"]:
		if not F.whole(r.get(field)):
			return false
	if r.id <= 0 or r.parent < 0 or r.id == r.parent:
		return false
	if not r.get("port", "") is String or not r.get("mate", "") is String:
		return false
	for field in ["lit", "released", "enabled"]:
		if not r.get(field) is bool:
			return false
	for field in ["spool", "canopy", "fill"]:
		if not F.number(r.get(field)) or r[field] < 0 or r[field] > 1:
			return false
	if not F.valid(r.get("p_m")) or not F.valid(r.get("q"), 4):
		return false
	if absf(F.dot(r.q, r.q) + r.q[3] * r.q[3] - 1.0) > 1e-8:
		return false
	var d: Dictionary = library.get_part(r.part_id)
	if d.is_empty() or not F.number(r.get("fuel_kg")) or r.fuel_kg < 0 or r.fuel_kg > d.fuel_kg * r.fill:
		return false
	if not F.valid(r.get("wheel_nms")) or F.norm(r.wheel_nms) > d.specs.get("momentum_nms", 0.0) + 1e-10:
		return false
	if (r.lit or r.spool > 0) and (d.engine.is_empty() or not r.enabled):
		return false
	if r.canopy > 0 and d.shape != "chute":
		return false
	if r.released and not d.specs.has("release_ns"):
		return false
	return F.vector(r.p_m).is_finite()


# Geometric principal moments per kg. Rotation into craft axes includes all
# three products of inertia. Uniform tank contents share the shell envelope.
static func unit_tensor(d: Dictionary, q: Array) -> Array:
	var v: Vector3 = d.size_m
	var squares := [v.x * v.x, v.y * v.y, v.z * v.z]
	var diagonal := [(squares[1] + squares[2]) / 12.0, (squares[0] + squares[2]) / 12.0,
		(squares[0] + squares[1]) / 12.0]
	var rr: float = d.radius_m * d.radius_m
	if d.has("inertia_m2"):
		diagonal = d.inertia_m2
	elif d.shape == "sphere":
		diagonal = [0.4 * rr, 0.4 * rr, 0.4 * rr]
	elif d.shape in ROUND:
		diagonal = [(3 * rr + squares[1]) / 12.0, 0.5 * rr, (3 * rr + squares[1]) / 12.0]
	var tensor := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for k in 3:
		var axis := [0.0, 0.0, 0.0]
		axis[k] = 1.0
		axis = F.rotate(q, axis)
		for j in 3:
			tensor[j] += diagonal[k] * axis[j] * axis[j]
		tensor[3] += diagonal[k] * axis[0] * axis[1]
		tensor[4] += diagonal[k] * axis[0] * axis[2]
		tensor[5] += diagonal[k] * axis[1] * axis[2]
	return tensor


static func _profile(row: Dictionary, d: Dictionary, flight: bool) -> Dictionary:
	var b := F.basis(row.q)
	var p := F.vector(row.p_m)
	var profile := {"r": row, "d": d, "p": p, "b": b, "unit": unit_tensor(d, row.q)}
	if not flight:
		return profile
	var contacts := []
	var size: Vector3 = d.size_m
	if not d.gear.is_empty():
		contacts.append(p + b * d.gear.point_m)
	elif d.shape in ROUND:
		for side in [-1, 1]:
			var end: Vector3 = p + b.y * (0.5 * size.y * side)
			var radius: float = d.specs.get("top_radius_m" if side > 0 else "bottom_radius_m", d.radius_m)
			for ray in [b.x, -b.x, b.z, -b.z]:
				contacts.append(end + ray * radius)
	else:
		for x in [-1, 1]:
			for y in [-1, 1]:
				for z in [-1, 1]:
					contacts.append(p + b * (Vector3(x, y, z) * size * 0.5))
	# Preserve the original literal String keys in the full flight profile.
	profile["contacts"] = contacts
	profile["forward"] = 1.0
	profile["reverse"] = 1.0
	return profile


# Resolve each path just once, including leaf-first input. A complete row
# supplies its depth and the nearest upstream feed boundary to its children.
# A solid's own propellant is private, but that is not a boundary for them.
static func _connect(rows: Dictionary) -> bool:
	var path := []
	for row in rows.values():
		var at: Dictionary = row
		while not at.has("depth"):
			path.append(at)
			var parent: int = at.r.parent
			if not parent:
				break
			if path.size() >= rows.size() or not rows.has(parent):
				return false
			at = rows[parent]
		while not path.is_empty():
			var node: Dictionary = path.pop_back()
			var parent: int = node.r.parent
			var isolated: bool = node.d.specs.has("release_ns") and not node.d.specs.get("crossfeed", false)
			node.depth = rows[parent].depth + 1 if parent else 0
			node.region = node.r.id if not parent or isolated else rows[parent].region
	return true


## Flight always resolves the full contact geometry and face exposure.
static func bind(parts: Array, library) -> Dictionary:
	return _bind(parts, library, true)


## A design-time mass, feed and engine projection. These rows have no
## aerodynamic faces or ground contacts. Never pass them to a live solver.
static func for_review(parts: Array, library) -> Dictionary:
	return _bind(parts, library, false)


static func _bind(parts: Array, library, flight: bool) -> Dictionary:
	var rows := {}
	var roots := 0
	for r in parts:
		if not _valid(r, library) or rows.has(int(r.id)):
			return {}
		for key in ["id", "parent", "stage"]:
			r[key] = int(r[key])
		roots += int(r.parent == 0)
		rows[r.id] = _profile(r, library.get_part(r.part_id), flight)
	if roots != 1:
		return {}
	parts.sort_custom(func(a, b): return a.id < b.id)
	if not _connect(rows):
		return {}
	var ordered := {}
	var faces: Array[Dictionary] = []
	for row in parts:
		var a: Dictionary = rows[row.id]
		if a.d.propellant == "solid":
			a.region = row.id
		a.pool = str(a.region) + "/" + a.d.propellant
		if flight and a.d.shape in ROUND:
			faces.append(a)
		ordered[row.id] = a
	if faces.size() > 1:
		Exposure.new(faces).apply()
	return ordered


static func properties(rows: Dictionary) -> Dictionary:
	# A one-shot query already has every row. Fill the same columns directly
	# without first allocating a second set of per-part objects.
	var table := Layout.Table.new()
	for a in rows.values():
		table.add(a.r, a.d.dry_kg, a.r.p_m, a.unit)
	return table.properties()


## Index a connected assembly once per set of cuts. Retain the same
## child order as a direct scan of the current attachment records.
static func child_index(rows: Dictionary) -> Dictionary:
	var links := {}
	for a in rows.values():
		var parent: int = a.r.parent
		if not links.has(parent):
			links[parent] = []
		links[parent].append(a.r.id)
	return links


## Traverse breadth first. A previous separation can only remove a
## subtree. A projection may also have scheduled it for this stage.
static func branch(rows: Dictionary, links: Dictionary, root: int, scheduled := {}) -> Array:
	if scheduled.has(root):
		return []
	var ids := [root]
	for id in ids:
		if not links.has(id):
			continue
		for child in links[id]:
			if rows.has(child) and not scheduled.has(child):
				ids.append(child)
	return ids


## Create a reader for one budget sequence. Each cut consumes the
## descendants that still belong to this vessel. The deck and vacuum
## estimates can use the same event list. A live separation still needs
## its own impulse, so it uses branch() directly for each ordered cut.
static func projected_cuts() -> Callable:
	return _projected_cut.bind({}, {})


static func _projected_cut(rows: Dictionary, root: int, links: Dictionary, scheduled: Dictionary) -> Array:
	if links.is_empty():
		links.merge(child_index(rows))
	var ids := branch(rows, links, root, scheduled)
	for id in ids:
		scheduled[id] = true
	return ids


static func children(rows: Dictionary, root: int) -> Array:
	return branch(rows, child_index(rows), root)
