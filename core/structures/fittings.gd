extends RefCounted
## Pure draft transactions. A proposal returns a detached revision. A failed
## proposal never mutates the selected serial, draft, history or link group.

const Assembly = preload("res://core/structures/assembly.gd")


static func _error(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _next(draft: Dictionary) -> int:
	var n := 0
	for stage in draft.stages:
		for p in stage.get("attachments", []):
			n = maxi(n, maxi(int(p.id), int(p.link)))
	return n + 1


static func _proposal(draft: Dictionary, index: int, id: int, affected: Array) -> Dictionary:
	# JSON decodes even integral IDs as doubles. Array membership tests use
	# typed equality, so publish integer references to the renderer.
	for i in affected.size():
		affected[i] = int(affected[i])
	var changed := draft.duplicate(true)
	changed.schema = Assembly.SCHEMA
	for i in changed.stages.size():
		changed.stages[i] = Assembly.resolve(changed.stages[i])
	return {"ok": true, "reason": "", "draft": changed, "stage": index,
		"id": id, "affected": affected}


static func mount(draft: Dictionary, index: int, spec: Dictionary) -> Dictionary:
	if index < 0 or index >= draft.stages.size():
		return _error("Choose a stage to carry the fitting.")
	for key in spec:
		if key not in Assembly.EDITABLE and key not in ["symmetry", "count"]:
			return _error("Unknown fitting property.")
	var mode: Variant = spec.get("symmetry", "single")
	if mode not in ["single", "mirror", "radial"]:
		return _error("Choose single, mirror or radial symmetry.")
	var amount: Variant = spec.get("count", 4) if mode == "radial" else (2 if mode == "mirror" else 1)
	if not Assembly.whole(amount) or amount < 1:
		return _error("A radial count is a positive whole number.")
	var start := _next(draft)
	var p := {"id": start, "part_id": spec.get("part_id"), "link": start if amount > 1 else 0,
		"mirror": false, "socket": spec.get("socket", "middle"), "angle_rad": spec.get("angle_rad", PI * 0.5),
		"stand_off_m": spec.get("stand_off_m", 0.0), "axial_offset_m": spec.get("axial_offset_m", 0.0)}
	if not Assembly.valid_part(p):
		return _error("Choose a known kit and socket with finite coordinates.")
	var stage: Dictionary = draft.stages[index].duplicate(true)
	var children: Array = stage.get("attachments", [])
	var affected := []
	for i in int(amount):
		var child := p.duplicate()
		child.id = start + i
		child.mirror = mode == "mirror" and i == 1
		if child.mirror:
			child.angle_rad = -p.angle_rad
		elif mode == "radial":
			child.angle_rad += TAU * i / amount
		children.append(child)
		affected.append(child.id)
	stage.attachments = children
	var copy := draft.duplicate(true)
	copy.stages[index] = stage
	return _proposal(copy, index, start, affected)


static func modify(draft: Dictionary, id: int, operation: String, patch := {}) -> Dictionary:
	for key in patch:
		if key not in Assembly.EDITABLE:
			return _error("Only placement, socket and part properties are editable.")
	for i in draft.stages.size():
		var children: Array = draft.stages[i].get("attachments", [])
		for p in children:
			if p.id == id:
				return _group(draft, i, p, operation, patch)
	return _error("The selected fitting is no longer installed.")


static func _group(draft: Dictionary, index: int, selected: Dictionary, operation: String,
		patch: Dictionary) -> Dictionary:
	var copy := draft.duplicate(true)
	var children: Array = copy.stages[index].attachments
	var affected := []
	var id := int(selected.id)
	var group := int(selected.link)
	if operation == "unlink":
		if group == 0:
			return _error("This fitting is already independent.")
		var rest := []
		for p in children:
			if p.id == id:
				p.link = 0
				affected.append(p.id)
			elif p.link == group:
				rest.append(p)
		if rest.size() == 1:
			rest[0].link = 0
			affected.append(rest[0].id)
	elif operation == "remove":
		for j in range(children.size() - 1, -1, -1):
			if children[j].id == id or (group and children[j].link == group):
				affected.append(children[j].id)
				children.remove_at(j)
		id = 0
	elif operation == "edit":
		var candidate := selected.duplicate()
		candidate.merge(patch, true)
		if not Assembly.valid_part(candidate):
			return _error("Choose a known kit and socket with finite coordinates.")
		var delta: float = candidate.angle_rad - selected.angle_rad
		for p in children:
			if p.id != id and (not group or p.link != group):
				continue
			var angle: float = p.angle_rad
			p.merge(patch, true)
			if p.id != id:
				p.angle_rad = angle + delta if p.mirror == selected.mirror else -candidate.angle_rad
			affected.append(p.id)
	else:
		return _error("Unknown fitting action.")
	return _proposal(copy, index, id, affected)
