extends "res://tests/drafting.gd"
## Partial work, optimistic concurrency and exact integer limits for repeated
## attachments. None of the very large rings below are expanded into memory.


func _initialize() -> void:
	var p := Plan.new()
	check("pattern_root", p.place("pod"), true)
	var pod := p.selected
	check("pattern_tank", p.place("cask", pod), true)
	var host := p.selected
	check("pattern_leaf", p.place("kite", host), true)
	var initial := p.snapshot()
	var opts := {"symmetry": "radial", "count": 1000000000}
	var ring := p.propose("sprit", host, "starboard", opts)
	var sampled := ring.preview(4)
	check("full_count", sampled.count, 1000000000)
	check("bounded_sample", sampled.placements.size(), 4)
	check("exact_indices", sampled.placements[1].id - sampled.placements[0].id, 250000000)
	check("opposite_roots", (sampled.placements[2].transform.origin + sampled.placements[0].transform.origin).x, 0.0, 0.00001)
	check("slice", ring.prepare_one() and ring.prepare_one(), true)
	check("partial_size", ring.prepared(), 2)
	check("partial_apply", p.apply(ring), false)
	check("partial_unchanged", p.snapshot() == initial, true)
	for bad in [-1, 0, "4", 1.5, 2147483645, 9223372036854775807]:
		opts.count = bad
		var attempt := p.propose("sprit", host, "bottom", opts)
		check("count_" + str(bad), not attempt.reason.is_empty() and not attempt.prepare_one(), true)
	opts.count = 1100000000
	check("product_overflow", p.copy_branch(host, pod, "top", opts), false)
	opts.count = 9
	var work := p.propose("cask", pod, "starboard", opts, host)
	opts.count = 1
	while work.prepare_one():
		pass
	check("branch_total", work.prepared(), 18)
	var other := Plan.new()
	other.restore(initial)
	check("foreign_transaction", other.apply(work), false)
	check("commit_batch", p.apply(work), true)
	check("whole_batch", p.resolved().parts.size(), 21)
	check("root_group", p.linked(p.selected).size(), 9)
	var ok := true
	for id in p.linked(p.selected):
		var branch := p.descendants(id)
		ok = ok and branch.size() == 2 and p.item(branch[1]).part_id == "kite"
	check("children_remapped", ok, true)
	check("same_work_once", p.apply(work), false)
	var restored := Plan.new()
	check("coherent_after_commit", restored.restore(p.snapshot()), true)
	check("one_undo", p.undo() and p.snapshot() == initial, true)
	var conflict := p.propose("kite", host)
	check("preparation", conflict.prepare_one() and conflict.ready(), true)
	check("interleaved", p.rename_design("Helix"), true)
	check("reject_stale", p.apply(conflict), false)
	check("preserve_edit", p.title == "Helix" and p.resolved().parts.size() == 3, true)
	for key in ["gap_m", "twist_rad", "translate_m", "rotate_rad", "mate"]:
		check("invalid_" + key, p.place("sprit", host, "top", {key: NAN}), false)
	initial.serial = 9223372036854775806
	check("near_id_range", p.restore(initial), true)
	check("serial_pair", p.place("sprit", host, "starboard", {"symmetry": "mirror"}), false)
	check("near_unchanged", p.snapshot() == initial, true)
	check("serial_one", p.place("sprit", host, "starboard"), true)
	check("serial_full", p.place("sprit", host, "starboard"), false)
	check("serial_last", p.snapshot().serial, 9223372036854775807)
	print("DONE ", count)
	quit(1 if failed else 0)
