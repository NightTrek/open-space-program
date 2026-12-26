extends SceneTree
## The workbench may skip flight-only surface data. All quantities used by
## stage and feed estimates must match the complete flight binding exactly.
const Cases := preload("res://tests/drafting/planning_cases.gd")
const Assembly := preload("res://core/rigid/assembly.gd")
const Craft := preload("res://core/rigid/craft.gd")
const Review := preload("res://core/drafting/review.gd")
const Catalog := Cases.Catalog
var checks := 0
var failed := false


func check(id: String, ok: bool) -> void:
	failed = failed or not ok
	checks += 1
	print("CASE ", JSON.stringify({"id": "PLANNING." + id, "ok": ok, "expected": true, "actual": ok}))


func _compact(design: Dictionary) -> Dictionary:
	return Assembly.for_review(Assembly.resolve(design, Catalog), Catalog)


func _profiles(tag: String, design: Dictionary) -> void:
	var before := var_to_bytes(design)
	var complete := Assembly.bind(Assembly.resolve(design, Catalog), Catalog)
	var compact := _compact(design)
	check(tag + ".ids", compact.keys() == complete.keys() and compact.size() == design.parts.size())
	var mass := Assembly.properties(complete)
	var same := true
	var geometry := true
	var shielded := false
	# String and StringName can compare equal but have distinct wire bytes.
	var keys := var_to_bytes(["r", "d", "p", "b", "unit", "contacts", "forward", "reverse",
		&"depth", &"region", &"pool"])
	for id in complete:
		var row: Dictionary = complete[id]
		geometry = geometry and not row.contacts.is_empty() and var_to_bytes(row.keys()) == keys
		shielded = shielded or row.forward < 1.0 or row.reverse < 1.0
		for field in ["contacts", "forward", "reverse"]:
			geometry = geometry and not compact.get(id, {}).has(field)
			row.erase(field)
		# Compare the catalogue object separately to avoid serializing its
		# presentation data hundreds of times on the large fixture.
		var part: Dictionary = compact.get(id, {}).duplicate()
		same = same and is_same(part.get("d"), row.d)
		part.erase("d")
		row.erase("d")
		same = same and var_to_bytes(part) == var_to_bytes(row)
	check(tag + ".fields", same)
	check(tag + ".flight_geometry", geometry)
	if tag == "spire":
		check("spire.shielded", shielded)
	var review := Review.inspect(design)
	check(tag + ".mass", review.mass_kg == mass.kg and review.dry_kg == mass.kg - mass.fuel and review.fuel_kg == mass.fuel)
	check(tag + ".inertia", var_to_bytes([review.inertia, review.com_m]) == var_to_bytes([mass.tensor, mass.at]))
	var elsewhere := Review.inspect(design, 0.0, 0.0, 0.0)
	check(tag + ".invariant_budget", var_to_bytes(elsewhere.vacuum) == var_to_bytes(review.vacuum))
	check(tag + ".vacuum", elsewhere.mass_kg == mass.kg and elsewhere.twr == null)
	check(tag + ".repeat", var_to_bytes(Review.inspect(design)) == var_to_bytes(review))
	check(tag + ".read_only", var_to_bytes(design) == before)


func _feeds(collar: String) -> void:
	var design := Cases.feeders(collar)
	_profiles(collar, design)
	var rows := _compact(design)
	var open := collar == "flume_160"
	check(collar + ".independent_solid", rows[5].region == 5 and rows[5].pool == "5/solid")
	check(collar + ".children", rows[6].region == (1 if open else 4) and rows[9].region == 7)
	var review := Review.inspect(design)
	var first: Dictionary = review.stages[0]
	check(collar + ".initial_mass", first.mass_kg == review.mass_kg)
	check(collar + ".feed", (first.thrust_n > 0) == open and first.burn_s == (43.8 if open else 0.0))
	check(collar + ".overlap", review.stages.size() == 2 and review.stages[1].detached == 6)
	var later: Dictionary = review.stages.back()
	var vacuum: Dictionary = review.vacuum.stages.back()
	var retained := 1042.0 if open else 1918.0
	check(collar + ".mass_after1", later.mass_kg == retained)
	check(collar + ".mass_after2", vacuum.mass_kg == retained)
	check(collar + ".no_flow1", later.flow_kg_s == 0.0 and later.propellants.engines.keys() == [3])
	check(collar + ".no_flow2", vacuum.usable_kg == 0.0 and vacuum.dv_mps == 0.0)
	_compare_commands(collar, design, review, [0, 1])
	if open:
		var motor: Dictionary = design.parts[6]
		var part := Catalog.get_part(motor.part_id)
		var force: Vector3 = (motor.transform.basis * part.engine.direction) * first.thrust_n
		var arm: Vector3 = motor.transform * part.engine.point_m - review.com_m
		check("off_axis.force", var_to_bytes(force) == var_to_bytes(first.force_n))
		check("off_axis.torque", arm.cross(force) == first.torque_nm and first.torque_nm.length() > 0)


# Stage 2 belongs to the lower assembly after separation. A retained
# ship must skip that command in the deck, vacuum and live sequences.
# Use the actual controller as an independent witness of ownership.
func _compare_commands(tag: String, design: Dictionary, report: Dictionary, expected: Array) -> void:
	var ship := Craft.new()
	check(tag + ".launch", ship.configure(design))
	check(tag + ".deck", report.stages.map(func(stage): return stage.index) == expected)
	check(tag + ".vacuum_commands", report.vacuum.stages.map(func(stage): return stage.index) == expected)
	check(tag + ".on_pad", ship.propellants().vacuum == report.vacuum)
	var commands := []
	var pieces := []
	var dropped := []
	for i in expected.size():
		commands.append(ship.state.stage)
		var fresh := ship.stage()
		var count := 0
		for branch in fresh:
			count += branch.state.parts.size()
		dropped.append(count)
		pieces.append_array(fresh)
	check(tag + ".live", commands == expected and ship.state.stage == -1)
	check(tag + ".drop_counts", dropped == report.stages.map(func(stage): return stage.detached))
	check(tag + ".retained", ship.state.parts.map(func(row): return row.id) == [1, 2, 3])
	var owners := pieces.filter(func(piece): return piece.state.stage == 2)
	check(tag + ".one_owner", pieces.size() == 2 and owners.size() == 1)
	if owners.size() != 1:
		return
	var lower = owners[0]
	check(tag + ".lower", lower.state.parts.map(func(row): return row.id) == [7, 8, 9])
	var checkpoint: Dictionary = ship.snapshot()
	lower.stage()
	check(tag + ".lower_command", lower.state.stage == -1 and lower.state.parts.back().lit)
	check(tag + ".unchanged", var_to_bytes(ship.snapshot()) == var_to_bytes(checkpoint))


func _release() -> void:
	var design := Cases.tower(1027, true)
	var rows := _compact(design)
	check("tower.unsorted", rows[1].depth == 1026 and rows[1].region == 1026 and rows[1027].depth == 0)
	var report := Review.inspect(design)
	check("tower.first_release", report.stages[0].mass_kg == 700.0 and report.stages[0].detached == 1026)
	check("tower.initial_mass", report.mass_kg == 700.0 + 30.0 + 1025 * 100.0)
	var spire := Cases.example("spire")
	var estimate := Review.inspect(spire)
	var craft := Craft.new()
	check("stage.start", craft.configure(spire))
	check("stage.real_mass", craft.state.mass_kg == estimate.mass_kg)
	craft.stage()
	var dropped := craft.stage()
	check("stage.real_drop", dropped.size() == 1 and dropped[0].state.parts.size() == estimate.stages[1].detached)
	check("stage.retained", craft.state.mass_kg == estimate.stages[1].mass_kg)
	# After an inner stack has detached, its former parent must only
	# remove the three remaining pieces on the later release.
	var nested := Cases.feeders("flume_160")
	nested.parts[5].stage = 3
	var report_nested := Review.inspect(nested)
	_compare_commands("nested", nested, report_nested, [0, 1, 3])
	var sequence: Array = report_nested.stages
	check("nested.order", sequence.map(func(stage): return stage.index) == [0, 1, 3])
	check("nested.removed", sequence.map(func(stage): return stage.detached) == [0, 3, 3])
	check("nested.final_mass", sequence.back().mass_kg == 1042.0)


func _stored_ring() -> void:
	var shelf := Cases.Library.new()
	var plan := shelf.bench
	var id := shelf.capture_assembly("Peel", 5)
	var rings := {"symmetry": "radial", "count": 6, "gap_m": 2.75}
	check("ring.branch", id > 0 and plan.remove(5) and shelf.attach_assembly(id, 3, "starboard", rings))
	var restored := Cases.Library.new()
	check("ring.checkpoint", restored.restore(shelf.snapshot()))
	var design := restored.bench.resolved()
	_profiles("stored", design)
	var estimate := Review.inspect(design)
	var craft := Craft.new()
	check("ring.start", craft.configure(design))
	check("ring.ignite", craft.stage().is_empty() and craft.state.mass_kg == estimate.mass_kg)
	var pieces := craft.stage()
	var kept: Dictionary = estimate.stages.back()
	check("ring.drop", pieces.size() == 6 and kept.detached == 18)
	check("ring.kept", craft.state.mass_kg == kept.mass_kg and craft.state.parts.size() == 4)
	var released := 0.0
	for piece in pieces:
		released += piece.state.mass_kg
	check("ring.mass", released + craft.state.mass_kg == estimate.mass_kg)


func _invalid() -> void:
	# The lower-level flight binding permits signed whole stages, while
	# editor Plan has its own nonnegative-stage rule. Preserve both.
	var signed_stage := Cases.tower(3, false)
	signed_stage.parts[1].stage = -1
	check("profile.signed", _compact(signed_stage)[2].r.stage == -1)
	for kind in ["cycle", "orphan", "root", "duplicate", "pose", "fill", "stage", "unknown"]:
		var d := Cases.tower(6, false)
		match kind:
			"cycle": d.parts[3].parent = 1
			"orphan": d.parts[0].parent = 7
			"root": d.parts[3].parent = 0
			"duplicate": d.parts[0].id = 4
			"pose": d.parts[1].transform.basis.x *= 2.0
			"fill": d.parts[1].fill = 1.1
			"stage": d.parts[3].stage = 0.5
			"unknown": d.parts[2].part_id = "missing"
		check("invalid." + kind, _compact(d).is_empty() and Assembly.bind(Assembly.resolve(d, Catalog), Catalog).is_empty())


func _initialize() -> void:
	check("empty", _compact({"parts": []}).is_empty())
	for sample in ["spire", "swift", "dart", "courier"]:
		_profiles(sample, Cases.example(sample))
	_profiles("array", Cases.radial(64))
	_feeds("flume_160")
	_feeds("split_160")
	_release()
	_stored_ring()
	_invalid()
	print("DONE ", checks)
	quit(1 if failed else 0)
