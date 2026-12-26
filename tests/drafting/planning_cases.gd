extends RefCounted
## Physical fixtures shared by the exactness tests and manual timing trials.
const Library := preload("res://core/drafting/library.gd")
const Catalog := Library.Plan.Catalog


static func example(name: String) -> Dictionary:
	var source := Library.new()
	return source.bench.resolved() if source.example(name) else {}


static func radial(pairs: int) -> Dictionary:
	# Two-part lower stages sharing the same feed region. Use the actual
	# rotated attachment math and part IDs without N individual undo frames.
	var plan := Library.Plan.new()
	plan.place("pod")
	plan.place("cask", 1)
	plan.place("towline", 2)
	if pairs > 1:
		plan.copy_branch(2, 1, "starboard", {"symmetry": "radial", "count": pairs - 1,
			"twist_rad": 0.21, "gap_m": 0.6 * pairs})
	return plan.resolved()


static func tower(count: int, release: bool) -> Dictionary:
	# Leaf-first input, parents with larger IDs and off-axis box ballast.
	# There are no round-body interactions along the ballast run.
	var parts := []
	var height := 0.0
	for i in count:
		var model := "pod" if not i else "weight"
		if release and i == 1:
			model = "split_160"
		var half := 0.5 * float(Catalog.get_part(model).size_m.y)
		var offset := Vector3(0.02 * (i % 3), -height - half, 0)
		parts.append({"id": count - i, "parent": count - i + 1 if i else 0,
			"part_id": model, "transform": Transform3D(Basis.IDENTITY, offset),
			"stage": 0, "enabled": true, "fill": 1.0})
		height += 2.0 * half
	parts.reverse()
	return {"name": "Ballast", "bay": "vertical", "parts": parts}


static func feeders(collar: String) -> Dictionary:
	# An open collar lets the upper engine draw oxidizer from the lower
	# stage. The solid has its own pool but must not isolate the tanks.
	var plan := Library.Plan.new()
	for id in ["pod", "ethanol_160", "cinderleaf_160", collar, "arch", "oxygen_160",
			"split_160", "propane_160", "highwind_160"]:
		plan.place(id, plan.selected)
	plan.edit(2, {"fill": 0.73})
	plan.edit(3, {"translate_m": Vector3(0.4, 0.1, -0.3), "rotate_rad": Vector3(0.1, -0.15, 0.03)})
	plan.edit(4, {"stage": 1})
	plan.edit(5, {"enabled": false})
	plan.edit(7, {"stage": 1})
	plan.edit(9, {"stage": 2})
	var design := plan.resolved()
	design.parts.reverse()
	return design
