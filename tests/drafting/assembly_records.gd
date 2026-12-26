extends RefCounted
## Adversarial storage and transaction scenarios shared by the shelf journey.
const Library = preload("res://core/drafting/library.gd")
const Wire = preload("res://core/storage/wire.gd")


static func archive(t) -> void:
	var shelf := Library.new()
	shelf.toggle_pin("towline")
	shelf.file(true)
	var legacy := shelf.snapshot()
	t.check("archive.legacy", legacy.schema == "assembly-halls/1" and not legacy.has("assemblies"), true)
	var id := shelf.capture_assembly("~i123  Δ     第一")
	t.check("archive.same_title", shelf.capture_assembly(shelf.assembly(id).name), 2)
	t.check("archive.blank_title", shelf.capture_assembly("   "), 3)
	t.check("archive.fallback", shelf.assembly(3).name, t.Catalog.get_part("cask").name)
	t.check("archive.remove", shelf.remove_assembly(2), true)
	t.check("archive.missing", not shelf.remove_assembly(2) and shelf.assembly(2).is_empty(), true)
	var book := shelf.snapshot()
	t.check("archive.schema", book.schema, "assembly-halls/2")
	var loaded := Library.new()
	t.check("archive.legacy_json", loaded.restore(JSON.parse_string(JSON.stringify(book, "", true, true))), true)
	t.check("archive.canonical", loaded.snapshot() == book, true)
	var edited := loaded.bench.edit(loaded.bench.selected, {"fill":0.44})
	t.check("archive.changed", edited and loaded.bench.can_undo(), true)
	var current := loaded.snapshot()
	for damage in ["schema", "schema_bool", "schema_array", "schema_object", "schema_number",
			"metadata", "downgrade", "shelf", "items", "nested", "id", "large_id", "serial",
			"duplicate", "entry", "title", "mate", "socket", "catalog", "duplicate_part", "orphan", "cycle",
			"selected", "shift", "pose", "basis", "mirror", "stage", "fill", "control", "pin", "file", "bench"]:
		var corrupt := book.duplicate(true)
		var data: Dictionary = corrupt.assemblies
		var record: Dictionary = data.items.back()
		var plan: Dictionary = record.blueprint
		var child: Dictionary = plan.parts.back()
		match damage:
			"schema": corrupt.schema = "assembly-halls/unknown"
			"schema_bool": plan.schema = false
			"schema_array": plan.schema = []
			"schema_object": plan.schema = {}
			"schema_number": plan.schema = 1.0
			"metadata": corrupt.erase("assemblies")
			"downgrade": corrupt.schema = "assembly-halls/1"
			"shelf": corrupt.assemblies = null
			"items": data.items = {}
			"nested": record.assembly = id
			"id": record.id = 0
			"large_id": record.id = data.serial
			"serial": data.serial = 1.5
			"duplicate": record.id = id
			"entry": record.blueprint = "file:///missing"
			"title": plan.name = " "
			"mate": record.mate = "unknown"
			"socket": child.mate = "unknown"
			"catalog": child.part_id = "missing"
			"duplicate_part": child.id = plan.selected
			"orphan": child.parent = plan.serial
			"cycle": child.parent = child.id
			"selected": plan.selected = child.id
			"shift": plan.parts[0].pose[0] = 1.0
			"pose": child.pose[1] = INF
			"basis": child.pose[3] = 2.0
			"mirror": child.link = child.id
			"stage": child.stage = 1.1
			"fill": child.fill = NAN
			"control": child.enabled = 0
			"pin": corrupt.pins = ["unknown"]
			"file": corrupt.files[0].blueprint.serial = 0
			"bench": corrupt.bench.parts.clear()
		t.check("archive.reject_" + damage, loaded.restore(corrupt), false)
		t.check("archive.preserve_" + damage, loaded.snapshot() == current and loaded.bench.can_undo(), true)
	t.check("archive.undo", loaded.bench.undo() and loaded.snapshot() == book, true)
	var reversed := book.duplicate(true)
	reversed.assemblies.items[0].blueprint.parts.reverse()
	t.check("archive.reorder", loaded.restore(reversed) and loaded.assembly(id) == shelf.assembly(id), true)
	t.check("archive.clear", loaded.remove_assembly(1) and loaded.remove_assembly(3), true)
	t.check("archive.deleted", loaded.assemblies().is_empty() and loaded.snapshot().assemblies.serial == 4, true)
	t.check("archive.no_reuse", loaded.restore(loaded.snapshot()) and loaded.capture_assembly("New") == 4, true)
	t.check("archive.older", loaded.restore(legacy), true)
	t.check("archive.unchanged", loaded.snapshot() == legacy and loaded.assemblies().is_empty(), true)
	var end := book.duplicate(true)
	end.assemblies.serial = 9223372036854775806
	t.check("archive.last", loaded.restore(end) and loaded.capture_assembly("Last") == 9223372036854775806, true)
	var encoded = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(loaded.snapshot()))))
	t.check("archive.full", shelf.restore(encoded) and shelf.snapshot() == encoded, true)
	t.check("archive.overflow", shelf.capture_assembly("Overflow") == 0 and shelf.snapshot() == encoded, true)


static func invalid(t) -> void:
	var shelf := Library.new()
	var id := shelf.capture_assembly("Pair")
	var p := shelf.bench
	var host := p.selected
	var start := shelf.snapshot()
	var invalid := {
		"missing": shelf.propose_assembly(0, host),
		"host": shelf.propose_assembly(id, 99999),
		"socket": shelf.propose_assembly(id, host, "disconnected"),
		"mate": shelf.propose_assembly(id, host, "bottom", {"mate":"missing"}),
		"normal": shelf.propose_assembly(id, host, "surface", {"point_m":Vector3.ZERO, "normal":Vector3.ZERO}),
		"gap": shelf.propose_assembly(id, host, "bottom", {"gap_m":NAN}),
		"count": shelf.propose_assembly(id, host, "bottom", {"symmetry":"radial", "count":0}),
		"capacity": shelf.propose_assembly(id, host, "bottom", {"symmetry":"radial", "count":1073741824})
	}
	for fault in invalid:
		var job: Library.Plan.Placement = invalid[fault]
		t.check("proposal.invalid_" + fault, not job.preview_branch(2).ok and not p.apply(job), true)
	t.check("proposal.unchanged", shelf.snapshot() == start, true)
	var work := shelf.propose_assembly(id, host, "surface", {"point_m":Vector3(0,3,1), "normal":Vector3.BACK})
	t.check("proposal.partial", work.prepare_one() and not p.apply(work), true)
	t.check("proposal.no_change", shelf.snapshot() == start, true)
	t.check("proposal.finish", work.prepare_one() and work.ready(), true)
	t.check("proposal.foreign", Library.new().bench.apply(work), false)
	t.check("proposal.changed", p.rename_design("Revised"), true)
	var revised := shelf.snapshot()
	t.check("proposal.stale", p.apply(work), false)
	t.check("proposal.stale_intact", shelf.snapshot() == revised, true)
	var fit := {"point_m":Vector3(0,3,1), "normal":Vector3.BACK, "mate":"ventral"}
	t.check("proposal.surface", shelf.attach_assembly(id, host, "surface", fit), true)
	var root := p.item(p.selected)
	var joint: Vector3 = root.transform * t.Plan.Joints.socket(root.part_id, root.mate).position
	t.check("proposal.position", joint.distance_to(p.item(host).transform * fit.point_m), 0.0, 0.00001)
	t.check("proposal.undo", p.undo() and shelf.snapshot() == revised, true)
	# Both offsets are finite float32 values; composing the child overflows.
	var far := start.duplicate(true)
	far.assemblies.items[0].blueprint.parts[1].pose[0] = Vector3(2e38, 0, 0).x
	t.check("proposal.extreme", shelf.restore(far), true)
	var huge := {"translate_m":Vector3(2e38, 0, 0)}
	var trial := shelf.propose_assembly(id, host, "bottom", huge)
	t.check("proposal.child", trial.prepare_one() and not trial.prepare_one() and not trial.reason.is_empty(), true)
	t.check("proposal.reject", shelf.bench.apply(trial), false)
	var ghost := shelf.propose_assembly(id, host, "bottom", huge).preview_branch(1)
	t.check("proposal.no_ghost", not ghost.ok and ghost.placements.is_empty(), true)
	t.check("proposal.atomic", shelf.snapshot() == far, true)


static func scale(t) -> void:
	var shelf := Library.new()
	var id := shelf.capture_assembly("Modular pair")
	shelf.blank("vertical")
	var p := shelf.bench
	p.place("pod")
	var opts := {"symmetry":"radial", "count":1000000000}
	var ring := shelf.propose_assembly(id, p.selected, "starboard", opts)
	var sampled := ring.preview_branch(3)
	t.check("scale.requested", sampled.count, 2000000000)
	t.check("scale.bounded", sampled.samples == 3 and sampled.placements.size() == 6, true)
	t.check("scale.pending", ring.prepared(), 0)
	t.check("scale.spacing", sampled.placements[4].id, 1333333334)
	t.check("scale.child", sampled.placements[5].parent, sampled.placements[4].id)
	t.check("scale.last", ring.ids_for(999999999).values().max(), 2000000001)
	t.check("scale.slice", ring.prepare_one() and ring.prepare_one() and ring.prepared() == 2, true)
	t.check("scale.cancel", p.resolved().parts.size(), 1)
	opts.count = 513
	var before := p.snapshot()
	t.check("scale.attach", shelf.attach_assembly(id, p.selected, "starboard", opts), true)
	t.check("scale.all", p.resolved().parts.size(), 1027)
	t.check("scale.linked", p.linked(p.selected).size(), 513)
	var final := p.snapshot()
	t.check("scale.undo", p.undo() and p.snapshot() == before, true)
	t.check("scale.redo", p.redo() and p.snapshot() == final, true)
	var giant := shelf.capture_assembly("All stages", 1)
	var view := shelf.assembly(giant)
	t.check("scale.complete", view.count == 1027 and view.ports.size() > 1027, true)
	t.check("scale.recall", shelf.restore(shelf.snapshot()) and shelf.assembly(giant) == view, true)


## A surface normal is a direction. Equivalent components at a different
## scale must never produce a degenerate frame that cannot be reloaded.
static func surface(t) -> void:
	var direction := Vector3(3.0, -2.0, 1.0)
	var unit := direction.normalized()
	var where := Vector3(0.625, 0.15, -0.5)
	var scales := {"large":1e36, "small":1e-27, "unit":1.0}
	for key in scales:
		var lib := Library.new()
		var id := lib.capture_assembly("Port pair")
		var fit := {"point_m":where, "normal":direction * scales[key], "mate":"port", "symmetry":"mirror"}
		var work := lib.propose_assembly(id, 1, "surface", fit)
		var ghost := work.preview_branch(2)
		t.check("surface.preview_" + key, ghost.ok and ghost.placements.size() == 4, true)
		if not ghost.ok:
			continue
		var alignment := true
		for i in 2:
			var root: Dictionary = ghost.placements[i * 2]
			var mate := Library.Plan.Joints.socket(root.part_id, root.mate)
			var turn := Basis(Vector3.UP, i * PI)
			alignment = alignment and is_equal_approx(root.transform.basis.determinant(), 1.0) \
				and (root.transform * mate.position).distance_to(turn * where) < 0.00001 \
				and (root.transform.basis * mate.normal).dot(turn * unit) < -0.99999
		t.check("surface.alignment_" + key, alignment, true)
		while work.prepare_one():
			pass
		t.check("surface.apply_" + key, lib.bench.apply(work), true)
		var restored := Library.new()
		var stored := lib.snapshot()
		t.check("surface.restore_" + key, restored.restore(stored) and restored.snapshot() == stored, true)


## Removing the first installed item can leave a valid link token whose
## numeric value is no longer an installed ID. Copies must rekey the group.
static func surviving_group(t) -> void:
	var shelf := Library.new()
	var p := shelf.bench
	var tank := p.selected
	t.check("survivor.radial", p.place("cell", tank, "starboard", {"symmetry":"radial", "count":4}), true)
	var seed := p.selected
	var remaining := p.linked(seed).slice(1)
	t.check("survivor.remove_seed", p.remove(seed), true)
	t.check("survivor.connected", p.linked(remaining[0]) == remaining, true)
	var id := shelf.capture_assembly("Survivors", tank)
	var saved := shelf.snapshot()
	t.check("survivor.restore", shelf.restore(saved), true)
	t.check("survivor.clear", shelf.blank("vertical") and shelf.bench.place("pod"), true)
	p = shelf.bench
	var job := shelf.propose_assembly(id, 1, "starboard", {"symmetry":"mirror", "mate":"port"})
	while job.prepare_one():
		pass
	t.check("survivor.install", p.apply(job), true)
	var groups := []
	for i in 2:
		var ids := job.ids_for(i)
		var group := remaining.map(func(local): return ids[local])
		groups.append(group)
		t.check("survivor.rekey%d" % i, p.linked(group[0]) == group and p.item(group[1]).link == group[0], true)
	var checkpoint := shelf.snapshot()
	var bad := checkpoint.duplicate(true)
	var rows: Array = bad.assemblies.items[0].blueprint.parts
	rows.back().parent = rows[1].id
	t.check("survivor.split_parent", shelf.restore(bad), false)
	t.check("survivor.atomic", shelf.snapshot() == checkpoint and shelf.assembly_index()[0].id == id, true)
	t.check("survivor.open", p.unlink(groups[0][0]) and p.edit(groups[0][1], {"enabled":false}), true)
	t.check("survivor.independent", p.item(groups[0][0]).enabled and not p.item(groups[0][2]).enabled
		and p.item(groups[1][2]).enabled, true)
	t.check("survivor.erase_linked", p.remove(groups[0][2], true), true)
	t.check("survivor.retained", p.item(groups[0][1]).is_empty() and not p.item(groups[0][0]).is_empty()
		and p.linked(groups[1][0]) == groups[1], true)
	t.check("survivor.undo", p.undo() and p.undo() and p.undo() and shelf.snapshot() == checkpoint, true)
