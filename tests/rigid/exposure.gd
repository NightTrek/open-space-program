extends SceneTree
## Differential checks against the complete original per-face scan.
const Assembly := preload("res://core/rigid/assembly.gd")
const Cases := preload("res://tests/drafting/planning_cases.gd")
const Catalog := Cases.Catalog
const Trial := preload("res://tests/rigid/module_case.gd")
var failed := false
var checks := 0


func check(id: String, ok: bool) -> void:
	failed = failed or not ok
	checks += 1
	print("CASE ", JSON.stringify({"id": "EXPOSURE." + id, "ok": ok, "expected": true, "actual": ok}))


static func reference(a: Dictionary, rows: Dictionary) -> Array:
	var result := [1.0, 1.0]
	if a.d.shape not in Assembly.ROUND:
		return result
	for b in rows.values():
		if a.r.id == b.r.id or b.d.shape not in Assembly.ROUND or absf(a.b.y.dot(b.b.y)) < 0.99999:
			continue
		var delta: Vector3 = b.p - a.p
		var along: float = delta.dot(a.b.y)
		if along == 0.0 or (delta - a.b.y * along).length_squared() > 1e-8:
			continue
		var side := 0 if along > 0 else 1
		var area: float = a.d.aero.area_m2
		if area > 0.0:
			result[side] = minf(result[side], maxf(0.0, 1.0 - b.d.aero.area_m2 / area))
	return result


func compare(tag: String, design: Dictionary) -> Dictionary:
	var before := var_to_bytes(design)
	var rows := Assembly.bind(Assembly.resolve(design, Catalog), Catalog)
	var exact: bool = not rows.is_empty() and rows.size() == design.parts.size()
	for a in rows.values():
		if var_to_bytes(reference(a, rows)) != var_to_bytes([a.forward, a.reverse]):
			exact = false
			break
	check(tag + ".faces", exact)
	check(tag + ".source", before == var_to_bytes(design))
	return rows


static func member(id: int, point: Vector3, basis := Basis.IDENTITY, part := "cask") -> Dictionary:
	return {"id": id, "part_id": part, "transform": Transform3D(basis, point), "parent": 1 if id > 1 else 0}


func _aligned() -> void:
	var pair := {"parts": [member(1, Vector3.ZERO), member(2, Vector3.UP)]}
	for signum in [-1, 1]:
		for offset in [0.0, 0.0000999, 0.0001, 0.0001001]:
			var label := "offset." + str(signum) + "." + str(offset)
			pair.parts[1] = member(2, Vector3(offset, signum * 3.0, 0.0))
			var rows := compare(label, pair)
			var contact: bool = Vector3(offset, 0, 0).length_squared() <= 1e-8
			check(label + ".first", (rows[1].forward == 0.0) == (contact and signum > 0))
			check(label + ".last", (rows[1].reverse == 0.0) == (contact and signum < 0))
	for dot in [0.99998, 0.999991, -0.99998, -0.999991, -1.0]:
		var label := "direction." + str(dot)
		pair.parts[1] = member(2, Vector3(0, 50, 0), Basis(Vector3.RIGHT, acos(dot)))
		var rows := compare(label, pair)
		check(label + ".first", (rows[1].forward == 0.0) == (absf(dot) >= 0.99999))
	var shared := compare("coincident", {"parts": [member(1, Vector3.UP), member(2, Vector3.UP)]})
	check("coincident.equal", shared[1].forward == 1.0 and shared[1].reverse == 1.0)


func _directions() -> void:
	var tilts := [Basis.IDENTITY, Basis(Vector3.RIGHT, PI / 2.0), Basis(Vector3.BACK, PI / 2.0),
		Basis.from_euler(Vector3(0.21, 0.4, -0.5)), Basis.from_euler(Vector3(-2.41, 2.2, 1.63))]
	for turn in tilts.size():
		var parts := []
		var facing: Basis = tilts[turn]
		for step in 13:
			var at := facing * Vector3(step * 3.0, -step * 4.0, 7.0 - step)
			for offset in [0.0, 0.0000999, 0.0001, 0.0001001, 0.25]:
				var direction := facing * Basis(Vector3.UP, step * 0.24)
				var point := at + direction * Vector3(offset, offset * 20000.0, 0.0)
				var model := "cask" if not offset else "swift_wing" if offset > 0.1 else "drum"
				parts.append(member(parts.size() + 1, point, direction, model))
		var label := "tilted." + str(turn)
		var sequence := compare(label, {"parts": parts})
		parts.reverse()
		var reversed := compare(label + ".reverse", {"parts": parts})
		check(label + ".order", var_to_bytes(sequence) == var_to_bytes(reversed))
		check(label + ".wings", reversed[5].forward == 1.0 and reversed[5].reverse == 1.0)
	# Opposing finite coordinates may overflow when subtracted in Vector3.
	compare("extreme", {"parts": [member(1, Vector3(-3e38, 0, 0)), member(2, Vector3(3e38, 0, 0)),
		member(3, Vector3.UP)]})


func _bounds() -> void:
	var faces: Array[Dictionary] = []
	for x in [-50.0, -0.0001001, -0.0000999, 0.0, 0.0000999, 0.0001001, 50.0]:
		faces.append({"p": Vector3(x, 0, 0), "b": Basis.IDENTITY, "d": {"aero": {"area_m2": 1.0}}})
	var index := Assembly.Exposure.new(faces)
	check("index.central", index.window(3) == Vector2i(2, 5))
	check("index.edge", index.window(0) == Vector2i(0, 1))
	check("index.end", index.window(6) == Vector2i(6, 7))
	# A lone mate can use the exact test directly, even at large offsets.
	var pair := Assembly.Exposure.new(faces.slice(0, 2))
	check("index.one_mate", pair.window(0) == Vector2i(0, 2))
	for i in faces.size():
		faces[i].p = Vector3(0, i, 0)
	var stack := Assembly.Exposure.new(faces)
	check("index.constant", stack.window(3) == Vector2i(0, 7))


func _module() -> void:
	var trial := Trial.new()
	var split := {}
	trial.sampled.connect(func(label, data):
		if label in ["split", "reopen"]:
			split[label] = var_to_bytes(data))
	check("module.flight", trial.run(8, 0.21))
	check("module.geometry", trial.installed == 18 and trial.detached == 17)
	check("module.propellant", trial.consumed > 0.0)
	check("module.clock", trial.elapsed == 3.75 / 120.0 + 0.5 / 120.0)
	check("module.replay", split.has("split") and split.split == split.get("reopen"))


func _six(nested: bool) -> void:
	var tag := "nested." if nested else "simultaneous."
	var workshop := Trial.Workshop.new()
	var library := workshop.library
	var lower := library.capture_assembly("Launcher", 6)
	library.blank("vertical")
	library.bench.place("split_160", 0, "bottom", {"stage": 1})
	if nested:
		library.bench.place("split_160", 1, "bottom", {"stage": 1})
	check(tag + "lower", library.attach_assembly(lower, library.bench.selected, "bottom", {"mate": "top"}))
	var saved := library.capture_assembly("Flight module", 1)
	library.blank("vertical")
	library.bench.place("pod")
	check(tag + "attach", library.attach_assembly(saved, 1, "starboard",
		{"symmetry": "radial", "count": 6, "gap_m": 5.0, "mate": "port"}))
	var report := Trial.Review.inspect(library.bench.resolved())
	var mass := 700.0 + 6 * (23060.0 if nested else 23030.0)
	check(tag + "initial", report.mass_kg == mass and report.stages[0].mass_kg == mass and report.engines == 6)
	check(tag + "union", report.stages[1].detached == (24 if nested else 18) and report.stages[1].mass_kg == 700.0)
	# No finite burn here. Check the original wet mass and the individual
	# collar impulses' piece ordering independently of the planning union.
	var line := workshop.line
	check(tag + "launch", workshop.rollout() and line.mass_kg() == mass)
	var live: Dictionary = line.active().propellants()
	check(tag + "vacuum_union", live.vacuum == report.vacuum and live.vacuum.stages.size() == 2)
	check(tag + "repeat", line.active().propellants().vacuum == report.vacuum)
	check(tag + "separate", line.command("stage") and line.command("stage"))
	var roots := [1, 3, 7, 11, 15, 19, 23, 2, 6, 10, 14, 18, 22] if nested else [1, 2, 5, 8, 11, 14, 17]
	check(tag + "order", line.pieces().map(func(p): return p.state.parts[0].id) == roots)
	var weights := [700.0]
	for i in 6:
		weights.append(23030.0)
	if nested:
		for i in 6:
			weights.append(30.0)
	check(tag + "masses", line.pieces().map(func(p): return p.state.mass_kg) == weights and line.mass_kg() == mass)
	# As in the original workshop, first restore puts the bench part
	# keys in schema order. Compare actual file bytes across this step.
	var snap := workshop.snapshot()
	var encoded := JSON.stringify(Trial.Wire.encode(snap))
	var bodies := var_to_bytes(line.pieces().map(func(p): return p.state))
	check(tag + "resume", workshop.restore(snap) and encoded == JSON.stringify(Trial.Wire.encode(workshop.snapshot())))
	check(tag + "bodies", bodies == var_to_bytes(workshop.line.pieces().map(func(p): return p.state)))
	var again := workshop.snapshot()
	check(tag + "second", workshop.restore(again) and var_to_bytes(again) == var_to_bytes(workshop.snapshot()))


func _branches() -> void:
	var rows := {}
	for entry in [[3, 1], [4, 2], [1, 0], [5, 3], [2, 1]]:
		rows[entry[0]] = {"r": {"id": entry[0], "parent": entry[1]}}
	check("children.order", Assembly.children(rows, 1) == [1, 3, 2, 5, 4])
	var links := Assembly.child_index(rows)
	check("children.overlap", Assembly.branch(rows, links, 1, {3: true, 5: true}) == [1, 2, 4])
	# A budget consumes multiple callbacks during one ordered schedule.
	# Each member belongs to the first cut that reaches it. No selections
	# survive into the next projection of the same or another craft.
	var collect := Assembly.projected_cuts()
	check("projection.factory", collect.is_valid())
	check("projection.inner", collect.call(rows, 3) == [3, 5])
	check("projection.outer", collect.call(rows, 1) == [1, 2, 4])
	check("projection.already_counted", collect.call(rows, 2) == [])
	var again := Assembly.projected_cuts()
	check("projection.separate", again.call(rows, 1) == [1, 3, 2, 5, 4])
	check("projection.inner_duplicate", again.call(rows, 3) == [])
	rows.erase(4)
	rows.erase(2)
	check("children.stale", Assembly.branch(rows, links, 1) == [1, 3, 5])


func _initialize() -> void:
	_bounds()
	_module()
	_six(false)
	_six(true)
	_branches()
	for sample in ["spire", "swift", "courier", "dart"]:
		compare(sample, Cases.example(sample))
	_aligned()
	_directions()
	print("DONE ", checks)
	quit(1 if failed else 0)
