extends RefCounted
## Pending Stage commands on the selected sandbox body, in firing order.
const Catalog := preload("res://core/parts/catalog.gd")


static func _add(pending: Dictionary, part: Dictionary, label: String, release: bool) -> void:
	if not pending.has(part.stage):
		pending[part.stage] = []
	pending[part.stage].append({"id": part.id, "name": label, "release": release})


static func groups(craft) -> Array:
	if not craft or craft.state.is_empty() or craft.state.stage < 0:
		return []
	var children := {}
	for part in craft.state.parts:
		if not children.has(part.parent):
			children[part.parent] = []
		children[part.parent].append(part)

	# Carry the first pending ancestor cut down every path, even through
	# disabled hardware. Ignitions on the cut itself still take effect.
	var models := Catalog.all()
	var pending := {}
	var depths := {}
	var stack := [{"id": 0, "cut": -1, "depth": 0}]
	while not stack.is_empty():
		var parent: Dictionary = stack.pop_back()
		for part in children[parent.id]:
			var cut: int = parent.cut
			if part.enabled and (cut < 0 or part.stage <= cut):
				var model: Dictionary = models[part.part_id]
				if not part.lit and not model.engine.is_empty():
					_add(pending, part, model.name, false)
				if part.parent != 0 and not part.released and model.specs.has("release_ns"):
					_add(pending, part, model.name, true)
					depths[part.id] = parent.depth
					cut = part.stage
			if children.has(part.id):
				stack.append({"id": part.id, "cut": cut, "depth": parent.depth + 1})

	# Craft.stage lights the motors before cutting joints, deepest first.
	var earlier := func(a, b):
		if a.release != b.release:
			return not a.release
		if a.release and depths[a.id] != depths[b.id]:
			return depths[a.id] > depths[b.id]
		return a.id < b.id
	var stages := pending.keys()
	stages.sort()
	var result := []
	for stage in stages:
		var events: Array = pending[stage]
		events.sort_custom(earlier)
		result.append({"stage": stage, "events": events})
	return result
