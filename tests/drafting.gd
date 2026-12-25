extends SceneTree
## Acceptance for arbitrary build graphs. Traces real attachment coordinates,
## mass, symmetry, full-branch moves and exact blueprint persistence.
const Plan = preload("res://core/drafting/plan.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Review = preload("res://core/drafting/review.gd")
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected if tolerance == 0.0 else absf(actual - expected) <= tolerance
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "WORKS." + id, "ok": ok, "actual": actual, "expected": expected,
		"tolerance": tolerance}))


func _initialize() -> void:
	var p := Plan.new()
	check("empty", p.resolved().parts.size(), 0)
	check("bad_id", p.place("invalid"), false)
	check("root", p.place("pod"), true)
	var root_id := p.selected
	check("anchor", p.item(root_id).parent, 0)
	check("tank", p.place("drum", root_id), true)
	var tank := p.selected
	check("engine", p.place("kite", tank), true)
	var engine := p.selected
	check("mass", Review.inspect(p.resolved()).mass_kg, 7200.0)
	check("tower", p.item(engine).transform.origin.y < p.item(tank).transform.origin.y, true)
	var capsule: Dictionary = Catalog.get_part("pod")
	var drum: Dictionary = Catalog.get_part("drum")
	var gap: float = p.item(root_id).transform.origin.y - p.item(tank).transform.origin.y
	check("joint", gap, (drum.length_m + capsule.length_m) * 0.5, 0.00001)
	var start := p.snapshot()
	var opt := {"symmetry": "mirror", "mate": "port"}
	var trial := p.propose("sprit", tank, "starboard", opt).preview(2)
	check("preview", trial.ok, true)
	check("ghosts", trial.placements.size(), 2)
	check("dry_run", p.snapshot() == start, true)
	check("mirror", p.place("sprit", tank, "starboard", opt), true)
	var a := p.selected
	var linked := p.linked(a)
	check("two", linked.size(), 2)
	var b: int = linked[1]
	var pa: Vector3 = p.item(a).transform.origin
	var pb: Vector3 = p.item(b).transform.origin
	check("balanced", pa.x, -pb.x, 0.00001)
	check("paired_mount", pa.y, pb.y, 0.00001)
	check("mirror_engine", p.item(b).transform.basis.y.dot(Vector3.UP), 1.0, 0.00001)
	var before := Review.inspect(p.resolved())
	check("mass_pair", before.mass_kg, 10680.0)
	check("com", before.com_m.x, 0.0, 0.00001)
	check("moment", before.torque_nm.length(), 0.0, 0.3)
	check("partial", p.edit(a, {"fill": 0.5}), true)
	check("pair_fill", p.item(b).fill, 0.5)
	check("fuel", Review.inspect(p.resolved()).mass_kg, 9180.0)
	check("unlink", p.unlink(b), true)
	check("independent", p.edit(b, {"fill": 0.0}), true)
	check("trim", p.item(a).fill, 0.5)
	check("unbalanced", absf(Review.inspect(p.resolved()).com_m.x) > 0.1, true)
	check("attached_child", p.place("weight", b, "top"), true)
	var trim := p.selected
	var distance: Vector3 = p.item(trim).transform.origin - p.item(b).transform.origin
	check("move", p.edit(b, {"translate_m": Vector3(1, 0, 2)}), true)
	check("branch", p.item(trim).transform.origin.distance_to(p.item(b).transform.origin + distance), 0.0, 0.00001)
	check("tilt", p.edit(b, {"rotate_rad": Vector3(0, 0, PI * 0.5)}), true)
	# This is the port-side mate. Its local +X points to craft -X, so a
	# positive quarter turn about its own +Z sends its nose to craft +X.
	check("child_follows", p.item(trim).transform.origin.x, p.item(b).transform.origin.x + distance.y, 0.00001)
	var edited := p.snapshot()
	check("no_cycle", p.reattach(tank, trim, "bottom"), false)
	check("intact", p.snapshot() == edited, true)
	check("remove_group", p.remove(b), true)
	check("no_trim", p.item(trim).is_empty(), true)
	check("retained", not p.item(a).is_empty(), true)
	check("undo", p.undo(), true)
	check("undo_exact", p.snapshot() == edited, true)
	check("redo", p.redo(), true)
	check("recreated", p.restore(edited), true)
	check("select", p.select(b), true)
	check("snap", p.reattach(b, tank, "dorsal"), true)
	check("branch_kept", p.item(trim).parent, b)
	check("duplicate", p.copy_branch(b, tank, "ventral"), true)
	check("fresh_ids", p.selected != b and p.linked(p.selected).size() == 1, true)
	check("branch_size", p.descendants(p.selected).size(), 2)
	check("ring", p.place("cell", tank, "starboard", {"symmetry": "radial", "count": 7}), true)
	check("ring_members", p.linked(p.selected).size(), 7)
	check("save", p.rename_design("Spar / 17"), true)
	var out := p.snapshot()
	var clone := Plan.new()
	check("raw_json", clone.restore(JSON.parse_string(JSON.stringify(out, "", true, true))), true)
	check("name", clone.title, "Spar / 17")
	check("count", clone.resolved().parts.size(), p.resolved().parts.size())
	for issue in ["duplicate", "missing", "parent", "cycle", "pose", "fill", "stage", "id", "current"]:
		var corrupt := out.duplicate(true)
		match issue:
			"duplicate": corrupt.parts[1].id = corrupt.parts[0].id
			"missing": corrupt.parts[0].part_id = "not-registered"
			"parent": corrupt.parts[1].parent = 99999
			"cycle": corrupt.parts[1].parent = corrupt.parts[2].id
			"pose": corrupt.parts[2].pose[0] = INF
			"fill": corrupt.parts[1].fill = 1.1
			"stage": corrupt.parts[2].stage = -1
			"id": corrupt.parts[0].id = "A"
			"current": corrupt.selected = -55
		check("reject." + issue, p.restore(corrupt), false)
		check("atomic." + issue, p.snapshot() == out, true)
	check("root_cut", p.remove(root_id), true)
	check("bare", p.resolved().parts.is_empty(), true)
	check("start_plane", p.new_design("horizontal", "Gull"), true)
	check("horizontal", p.bay, "horizontal")
	check("cockpit", p.place("swift_cockpit"), true)
	check("fuselage", p.place("swift_fuselage", p.selected), true)
	check("wing_pair", p.place("swift_wing", p.selected, "starboard", {"symmetry": "mirror"}), true)
	check("lift", Review.inspect(p.resolved()).wing_m2 > 0.0, true)
	check("airframe_symmetry", Review.inspect(p.resolved()).com_m.x, 0.0, 0.00001)
	print("DONE ", count)
	quit(1 if failed else 0)
