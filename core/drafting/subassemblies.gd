extends RefCounted
## A shelf owns closed copies of trees, never live references to a bench,
## another shelf entry or a flight. Only detached projections leave it.
const Plan = preload("res://core/drafting/plan.gd")
const Joints = Plan.Joints
const Catalog = Plan.Catalog
var _entries := {}
var _serial := 1
var reason := ""


## Keep local member IDs stable. Cutting the root edge also releases its
## old link to sibling copies outside the tree. Other groups stay intact.
static func _extract(key: int, bench: Plan, root: int, title: String) -> Dictionary:
	var ids := bench.descendants(root)
	if ids.is_empty():
		return {}
	var origin := bench.item(root)
	var anchor: Transform3D = origin.transform
	var inverse := anchor.basis.transposed()
	var serial := 1
	var parts := []
	if not title.strip_edges():
		title = Catalog.get_part(origin.part_id).name
	for id in ids:
		var row := bench.item(id)
		var pose: Transform3D = row.transform
		if id == root:
			pose = Transform3D.IDENTITY
			row.parent = 0
			row.port = ""
			row.mate = ""
			row.link = 0
		elif anchor != Transform3D.IDENTITY:
			pose.origin = inverse * (pose.origin - anchor.origin)
			pose.basis = (inverse * pose.basis).orthonormalized()
		if not Joints.rigid(pose):
			return {}
		row.transform = pose
		row.stage = int(row.stage)
		row.fill = float(row.fill)
		parts.append(row)
		serial = maxi(serial, maxi(row.id, row.link) + 1)
	return _freeze(key, title, bench.bay, serial, parts, origin.mate)


## Store references to the catalogue's immutable mounts. Expanded socket
## coordinates are only needed while a player inspects the shelf.
static func _sockets(parts: Array) -> Array:
	var used := {}
	var members := {}
	for row in parts:
		used[row.id] = {}
		members[row.id] = row
		if row.parent:
			used[row.id][row.mate] = true
			used[row.parent][row.port] = true
			# Symmetry retains the named seed socket on each copy. A
			# turned mate can also occupy a different physical socket.
			var host: Dictionary = members[row.parent]
			var pose: Transform3D = host.transform
			var socket := Joints.socket(row.part_id, row.mate)
			var offset: Vector3 = row.transform.origin - pose.origin + row.transform.basis * socket.position
			var contact := pose.basis.transposed() * offset
			for mount in Catalog.get_part(host.part_id).mounts:
				if contact.is_equal_approx(mount.position):
					used[row.parent][mount.id] = true
	var result := []
	for row in parts:
		var exposed := []
		for mount in Catalog.get_part(row.part_id).mounts:
			if not used[row.id].has(mount.id):
				exposed.append(mount)
		result.append(exposed)
	return result


static func _freeze(id: int, title: String, bay: String, serial: int, parts: Array, mate: String) -> Dictionary:
	var mass := 0.0
	for row in parts:
		var part := Catalog.get_part(row.part_id)
		mass += part.dry_kg + row.fill * part.fuel_kg
		row.make_read_only()
	parts.make_read_only()
	var summary := {"id":id, "name":title, "bay":bay, "count":parts.size(), "root":parts[0].id,
		"part_id":parts[0].part_id, "mass_kg":mass, "mate":mate}
	return {"serial":serial, "summary":summary, "parts":parts, "sockets":_sockets(parts)}


## Plan validates the graph, poses, controls and catalogue. A shelf adds
## a designated root at the origin and a disconnected incoming socket.
static func _entry(id: int, raw: Dictionary) -> Dictionary:
	if not raw.get("mate") is String or not raw.get("blueprint") is Dictionary:
		return {}
	var source: Dictionary = raw.blueprint
	var branch := Plan.new()
	if source.size() != 6 or not branch.restore(source) or not branch.title.strip_edges() or not branch.selected:
		return {}
	var root := branch.item(branch.selected)
	if root.parent or root.transform != Transform3D.IDENTITY:
		return {}
	if raw.mate and Joints.socket(root.part_id, raw.mate).is_empty():
		return {}
	for row in source.parts:
		if row.size() != 10:
			return {}
	# Plan snapshots can be in arbitrary order. A proposal always remaps
	# the leader first and derives all child IDs from this same traversal.
	var parts := []
	for key in branch.descendants(branch.selected):
		parts.append(branch.item(key))
	return _freeze(id, branch.title, branch.bay, int(source.serial), parts, raw.mate)


static func _detail(entry: Dictionary, geometry := true) -> Dictionary:
	if entry.is_empty():
		return {}
	var result: Dictionary = entry.summary.duplicate()
	var ports := []
	for i in entry.parts.size():
		var row: Dictionary = entry.parts[i]
		for mount in entry.sockets[i]:
			var socket: Dictionary = mount.duplicate()
			socket.member = row.id
			socket.part_id = row.part_id
			socket.position = row.transform * mount.position
			socket.normal = row.transform.basis * mount.normal
			ports.append(socket)
		if i == 0:
			result.mates = ports.duplicate(true)
	result.ports = ports
	if geometry:
		result.parts = entry.parts.duplicate(true)
	return result


static func preview(bench: Plan, root: int) -> Dictionary:
	return _detail(_extract(0, bench, root, ""))


func capture(bench: Plan, root: int, title: String) -> int:
	if _serial == Plan.Placement.LAST_ID:
		reason = "The next assembly ID cannot be represented."
		return 0
	var entry := _extract(_serial, bench, root, title)
	if entry.is_empty():
		reason = "Select a branch to save." if not bench.item(root) else "The branch cannot be represented in its local frame."
		return 0
	_entries[_serial] = entry
	_serial += 1
	reason = ""
	return _serial - 1


func summaries(include_ports := true) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in _entries:
		var entry: Dictionary = _entries[id]
		result.append(_detail(entry, false) if include_ports else entry.summary.duplicate(true))
	return result


func detail(id: int) -> Dictionary:
	return _detail(_entries.get(id, {}))


func remove(id: int) -> bool:
	return _entries.erase(id)


func propose(bench: Plan, id: int, parent: int, port: String, options: Dictionary) -> Plan.Placement:
	if not _entries.has(id):
		return bench._reuse([], parent, port, options, [])
	var entry: Dictionary = _entries[id]
	var fit := options.duplicate()
	if fit.get("mate", "") == "":
		fit.mate = entry.summary.mate
	return bench._reuse(entry.parts, parent, port, fit, entry.sockets[0])


func used() -> bool:
	return _serial > 1


func snapshot() -> Dictionary:
	var records := []
	for id in _entries:
		var entry: Dictionary = _entries[id]
		var meta: Dictionary = entry.summary
		var plan := Plan._snapshot_of(meta.name, meta.bay, meta.root, entry.serial, entry.parts)
		records.append({"id":id, "mate":meta.mate, "blueprint":plan})
	return {"serial":_serial, "items":records}


func restore(raw: Variant) -> bool:
	if not raw is Dictionary or raw.size() != 2 or not raw.get("items") is Array \
			or not Plan._integer(raw.get("serial")) or raw.serial <= 1:
		return false
	var candidates := {}
	for row in raw.items:
		if not row is Dictionary or row.size() != 3 or not Plan._integer(row.get("id")) \
				or row.id == 0 or row.id >= raw.serial or candidates.has(int(row.id)):
			return false
		var loaded := _entry(int(row.id), row)
		if loaded.is_empty():
			return false
		candidates[int(row.id)] = loaded
	_entries = candidates
	_serial = int(raw.serial)
	reason = ""
	return true
