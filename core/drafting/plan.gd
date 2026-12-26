extends RefCounted
## Editor transaction boundary for the vertical and horizontal assembly halls.
## A pose is expressed in the craft frame. Parentage represents connections,
## never the order in which the user happened to build the parts.
const Catalog = preload("res://core/parts/catalog.gd")
const Joints = preload("res://core/drafting/joints.gd")
const Placement = preload("res://core/drafting/placement.gd")
const SCHEMA := "open-orbit/craft-1"
const BAYS := ["vertical", "horizontal"]
var bay := "vertical"
var title := "New vehicle"
var selected := 0
var reason := ""
var _items: Dictionary = {}
var _serial := 1
var _revision := 0
var _undo := []
var _redo := []


func _reject(message: String) -> bool:
	reason = message
	return false


func item(id: int) -> Dictionary:
	return _items.get(id, {}).duplicate(true)


func select(id: int) -> bool:
	if not _items.has(id):
		return _reject("Select an installed part.")
	selected = id
	reason = ""
	return true


func linked(id: int) -> Array:
	if not _items.has(id):
		return []
	var group: int = _items[id].link
	if group == 0:
		return [id]
	return _items.keys().filter(func(k): return _items[k].link == group)


func descendants(id: int) -> Array:
	if not _items.has(id):
		return []
	var children := {}
	for p in _items.values():
		if not children.has(p.parent):
			children[p.parent] = []
		children[p.parent].append(p.id)
	var result := [id]
	var cursor := 0
	while cursor < result.size():
		result.append_array(children.get(result[cursor], []))
		cursor += 1
	return result


func resolved() -> Dictionary:
	return {"name": title, "bay": bay, "parts": _items.values().duplicate(true)}


func _record() -> void:
	_revision += 1
	_undo.append(snapshot())
	_redo.clear()
	reason = ""


func new_design(studio: String, name: String) -> bool:
	if studio not in BAYS:
		return _reject("Choose a hangar or a vertical tower.")
	_record()
	bay = studio
	title = name
	_items = {}
	_serial = 1
	selected = 0
	return true


func rename_design(name: String) -> bool:
	if name == title:
		return true
	_record()
	title = name
	return true


func switch_bay() -> void:
	_record()
	bay = "horizontal" if bay == "vertical" else "vertical"


static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value == int(value)


static func _parameters(spec: Dictionary) -> bool:
	var stage = spec.get("stage", 0)
	var fuel = spec.get("fill", 1.0)
	return _integer(stage) and (fuel is float or fuel is int) and is_finite(fuel) and fuel >= 0.0 and fuel <= 1.0 \
		and spec.get("enabled", true) is bool


static func _valid_offsets(options: Dictionary) -> bool:
	for key in ["gap_m", "twist_rad"]:
		var x = options.get(key, 0.0)
		if (not x is float and not x is int) or not is_finite(x):
			return false
	for key in ["translate_m", "rotate_rad"]:
		var v = options.get(key, Vector3.ZERO)
		if not v is Vector3 or not v.is_finite():
			return false
	return true


func _placement(parent: int, options: Dictionary) -> Placement:
	var work := Placement.new(self, _revision, _serial)
	if not _parameters(options):
		work.reason = "Use a nonnegative stage number and a fill from empty to full."
	elif not _valid_offsets(options):
		work.reason = "Use finite distances and angles."
	elif not _items.is_empty() and not _items.has(parent):
		work.reason = "Choose the part to attach to."
	return work


func propose(part_id: String, parent := 0, port := "bottom", options := {}, source := 0) -> Placement:
	var work := _placement(parent, options)
	if not Catalog.all().has(part_id):
		work.reason = "Choose a catalog part."
	elif source and (not _items.has(source) or _items[source].part_id != part_id):
		work.reason = "Choose a branch to copy."
	elif work.reason.is_empty():
		var pieces := []
		if source:
			for id in descendants(source):
				pieces.append(_items[id])
		else:
			pieces.append({"id": 0, "part_id": part_id, "link": 0, "stage": int(options.get("stage", 0)),
				"fill": float(options.get("fill", 1.0)), "enabled": options.get("enabled", true)})
		work.configure(pieces, _items.get(parent, {}), port, options, _items.size())
	return work


## The shelf supplies a previously validated, detached, parent-first tree.
func _reuse(parts: Array, parent: int, port: String, options: Dictionary, mates: Array) -> Placement:
	var work := _placement(parent, options)
	if parts.is_empty():
		work.reason = "Choose a saved assembly."
	elif parent and not _items.has(parent):
		work.reason = "Choose the part to attach to."
	elif work.reason.is_empty():
		work.configure(parts, _items.get(parent, {}), port, options, _items.size(), mates)
	return work


func apply(work: Placement) -> bool:
	if not work.reason.is_empty():
		return _reject(work.reason)
	if not work.belongs_to(self, _revision):
		return _reject("The design changed. Preview the attachment again.")
	var nodes := work.take(self, _revision)
	if nodes.is_empty():
		return _reject("The placement is incomplete.")
	_record()
	selected = _serial
	for node in nodes:
		_items[node.id] = node
		_serial += 1
	return true


func _complete(work: Placement) -> bool:
	while work.prepare_one():
		pass
	return apply(work)


func place(part_id: String, parent := 0, port := "bottom", options := {}) -> bool:
	return _complete(propose(part_id, parent, port, options))


func _unlink(id: int) -> void:
	var group := linked(id)
	_items[id].link = 0
	group.erase(id)
	if group.size() == 1:
		_items[group[0]].link = 0


func unlink(id: int) -> bool:
	if not _items.has(id) or _items[id].link == 0:
		return _reject("Select a linked part.")
	_record()
	_unlink(id)
	return true


func _shift(id: int, pose: Transform3D, changes: Dictionary) -> bool:
	var transform: Transform3D = pose * _items[id].transform.inverse()
	for child in descendants(id):
		var new_pose: Transform3D = transform * _items[child].transform
		if not new_pose.is_finite():
			return false
		new_pose.basis = new_pose.basis.orthonormalized()
		changes[child] = new_pose
	return true


func edit(id: int, options: Dictionary) -> bool:
	if not _items.has(id) or not _parameters(options):
		return _reject("Check the part, stage and tank fill.")
	var translate = options.get("translate_m", Vector3.ZERO)
	var twist = options.get("rotate_rad", Vector3.ZERO)
	if not translate is Vector3 or not twist is Vector3 or not translate.is_finite() or not twist.is_finite():
		return _reject("Use finite offsets in metres and rotations in radians.")
	var moves := {}
	var group := linked(id)
	if not translate.is_zero_approx() or not twist.is_zero_approx():
		for k in group:
			var current: Transform3D = _items[k].transform
			var target := current * Transform3D(Basis.from_euler(twist), translate)
			if not _shift(k, target, moves):
				return _reject("The move cannot be represented.")
	_record()
	for k in moves:
		_items[k].transform = moves[k]
	for k in group:
		for key in ["stage", "fill", "enabled"]:
			if options.has(key):
				_items[k][key] = options[key]
	selected = id
	return true


func remove(id: int, entire_group := false) -> bool:
	if not _items.has(id):
		return _reject("Select an installed part.")
	var leaders := linked(id) if entire_group else [id]
	_record()
	selected = _items[id].parent
	for k in leaders:
		_unlink(k)
		for child in descendants(k):
			_items.erase(child)
	return true


func reattach(id: int, parent: int, port: String, options := {}) -> bool:
	if not _items.has(id) or parent in descendants(id):
		return _reject("Choose a point outside the moving branch.")
	var result := propose(_items[id].part_id, parent, port, options).preview(1)
	if not result.ok:
		return _reject(result.reason)
	var root: Dictionary = result.placements[0]
	var moves := {}
	if not _shift(id, root.transform, moves):
		return _reject("The move cannot be represented.")
	_record()
	_unlink(id)
	for k in moves:
		_items[k].transform = moves[k]
	for key in ["parent", "port", "mate"]:
		_items[id][key] = root[key]
	selected = id
	return true


func copy_branch(id: int, parent: int, port: String, options := {}) -> bool:
	if not _items.has(id):
		return _reject("Choose a branch first.")
	return _complete(propose(_items[id].part_id, parent, port, options, id))


func snapshot() -> Dictionary:
	return _snapshot_of(title, bay, selected, _serial, _items.values())


static func _snapshot_of(name: String, studio: String, leader: int, serial: int, members: Array) -> Dictionary:
	var parts := []
	for original in members:
		var entry: Dictionary = original.duplicate(true)
		entry.pose = Joints.pack(original.transform)
		entry.erase("transform")
		parts.append(entry)
	return {"schema": SCHEMA, "name": name, "bay": studio, "selected": leader, "serial": serial, "parts": parts}


static func _valid_links(records: Dictionary) -> bool:
	var groups := {}
	var roots := 0
	var complete := {}
	for entry in records.values():
		if entry.parent == 0:
			roots += 1
			if entry.link or entry.port != "" or entry.mate != "":
				return false
		else:
			if not records.has(entry.parent):
				return false
			if entry.port != "surface" and Joints.socket(records[entry.parent].part_id, entry.port).is_empty():
				return false
			if Joints.socket(entry.part_id, entry.mate).is_empty():
				return false
		if entry.link:
			if not groups.has(entry.link):
				groups[entry.link] = []
			groups[entry.link].append(entry)
		var walk: int = entry.id
		var seen := {}
		while walk != 0 and not complete.has(walk):
			if seen.has(walk) or not records.has(walk):
				return false
			seen[walk] = true
			walk = records[walk].parent
		complete.merge(seen)
	for group in groups.values():
		if group.size() < 2:
			return false
		for member in group:
			if member.parent != group[0].parent or member.part_id != group[0].part_id:
				return false
	return roots == (0 if records.is_empty() else 1)


func _decode(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("schema") is String or raw.schema != SCHEMA \
			or not raw.get("name") is String:
		return false
	if raw.get("bay") not in BAYS or not raw.get("parts") is Array:
		return false
	if not _integer(raw.get("selected")) or not _integer(raw.get("serial")) or raw.serial == 0:
		return false
	var seen := {}
	for row in raw.parts:
		if not row is Dictionary or not row.has_all(["id", "part_id", "parent", "link", "port", "mate", "stage", "fill", "enabled", "pose"]):
			return false
		if not row.part_id is String or not Catalog.all().has(row.part_id):
			return false
		if not _integer(row.id) or row.id == 0 or row.id >= raw.serial or seen.has(int(row.id)):
			return false
		if not _integer(row.parent) or not _integer(row.link) or row.link >= raw.serial:
			return false
		if not row.port is String or not row.mate is String or not _parameters(row):
			return false
		var pose = Joints.unpack(row.pose)
		if pose == null:
			return false
		var key := int(row.id)
		seen[key] = {"id": key, "part_id": row.part_id, "parent": int(row.parent),
			"transform": pose, "stage": int(row.stage), "fill": float(row.fill),
			"enabled": row.enabled, "port": row.port, "mate": row.mate, "link": int(row.link)}
	if not _valid_links(seen) or (not seen.has(int(raw.selected)) and (not seen.is_empty() or raw.selected != 0)):
		return false
	_revision += 1
	_items = seen
	title = raw.name
	bay = raw.bay
	selected = int(raw.selected)
	_serial = int(raw.serial)
	reason = ""
	return true


func restore(raw: Variant) -> bool:
	if not _decode(raw):
		return _reject("Blueprint is damaged or references unavailable hardware.")
	_undo.clear()
	_redo.clear()
	return true


func replace(raw: Dictionary) -> bool:
	var current := snapshot()
	if not _decode(raw):
		return _reject("Unable to load this blueprint.")
	_undo.append(current)
	_redo.clear()
	return true


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> bool:
	if not can_undo():
		return false
	_redo.append(snapshot())
	return _decode(_undo.pop_back())


func redo() -> bool:
	if not can_redo():
		return false
	_undo.append(snapshot())
	return _decode(_redo.pop_back())
