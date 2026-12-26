extends "res://tests/drafting.gd"
## Real workshop edits across two bays, full branch previews and active launches.
const Library = preload("res://core/drafting/library.gd")
const Workshop = preload("res://core/flightline/workshop.gd")
const Craft = preload("res://core/rigid/craft.gd")
const Wire = preload("res://core/storage/wire.gd")
const Records = preload("res://tests/drafting/assembly_records.gd")


func member(p: Plan, part_id: String) -> int:
	for row in p.resolved().parts:
		if row.part_id == part_id:
			return row.id
	return 0


func has_socket(list: Array, id: int, port: String) -> bool:
	for item in list:
		if item.member == id and item.id == port:
			return true
	return false


func extraction() -> void:
	var shelf := Library.new()
	var p := shelf.bench
	var tank := p.selected
	var motor := member(p, "towline")
	check("branch.settings", p.edit(tank, {"fill":0.375, "enabled":false}), true)
	check("branch.stage", p.edit(motor, {"stage":9}), true)
	check("branch.pose", p.edit(tank, {"rotate_rad":Vector3(0.6, 0.3, -0.5)}), true)
	check("branch.design", shelf.file(), 1)
	var before := shelf.snapshot()
	var trial := shelf.assembly_preview()
	check("branch.preview", trial.id == 0 and trial.root == tank and trial.count == 2, true)
	check("branch.unchanged", before == shelf.snapshot(), true)
	var id := shelf.capture_assembly("Dawn  /  1")
	check("assemblies.capture", id, 1)
	var original := shelf.assembly(id)
	check("branch.name", original.name, "Dawn  /  1")
	check("branch.bay", original.bay, "vertical")
	check("branch.root", original.parts[0].transform, Transform3D.IDENTITY)
	check("branch.motor", original.parts[1].parent, tank)
	check("branch.mass", original.mass_kg, 1800 + 0.375 * 20000 + 1200)
	check("branch.isolated", not original.parts[0].enabled and original.parts[1].stage == 9, true)
	check("branch.default", original.mate, "top")
	check("branch.available", has_socket(original.mates, tank, "top"), true)
	check("branch.used", has_socket(original.mates, tank, "bottom"), false)
	check("branch.end", has_socket(original.ports, motor, "bottom"), true)
	check("branch.incoming", has_socket(original.ports, motor, "top"), false)
	for socket in original.ports:
		if socket.member == motor and socket.id == "bottom":
			var mount := Plan.Joints.socket("towline", "bottom")
			var frame: Transform3D = original.parts[1].transform
			check("branch.position", socket.position, frame * mount.position)
			check("branch.normal", socket.normal, frame.basis * mount.normal)
	check("branch.summary", shelf.assemblies()[0].has("parts"), false)
	check("branch.design_clean", not shelf.dirty() and shelf.files[1] == before.bench, true)
	var copy := shelf.assembly(id)
	copy.parts[1].stage = 0
	copy.mates[0].id = "elsewhere"
	shelf.assemblies()[0].ports.clear()
	shelf.snapshot().assemblies.items.clear()
	check("branch.private", shelf.assembly(id) == original, true)
	check("branch.edit", p.edit(tank, {"fill":1.0, "enabled":true}), true)
	check("branch.immutable", shelf.assembly(id) == original, true)
	check("branch.blank", shelf.blank("horizontal"), true)
	check("branch.empty", shelf.assembly_preview(), {})
	check("branch.empty_capture", shelf.capture_assembly("Empty"), 0)
	check("branch.empty_reason", shelf.reason.is_empty(), false)
	var blank := shelf.bench.snapshot()
	var work := shelf.propose_assembly(id)
	var ghost := work.preview_branch(1)
	check("branch.preview_new", ghost.placements.size(), 2)
	check("branch.count", ghost.count, 2)
	check("branch.unpublished", shelf.bench.snapshot() == blank, true)
	while work.prepare_one():
		pass
	check("branch.install", shelf.bench.apply(work), true)
	check("branch.origin", shelf.bench.selected, 1)
	check("branch.host_bay", shelf.bench.bay, "horizontal")
	check("branch.mapping", work.ids_for(), {tank:1, motor:2})
	check("branch.exact", shelf.bench.resolved().parts == ghost.placements, true)
	check("branch.reparent", shelf.bench.item(2).parent, 1)
	check("branch.health", Review.inspect(shelf.bench.resolved()).mass_kg, original.mass_kg)
	check("branch.undo", shelf.bench.undo() and shelf.bench.snapshot() == blank, true)
	check("branch.redo", shelf.bench.redo() and shelf.bench.resolved().parts == ghost.placements, true)


func symmetry() -> void:
	var shelf := Library.new()
	var p := shelf.bench
	var tank := p.selected
	check("ring.internal", p.place("cell", tank, "starboard", {"symmetry":"mirror"}), true)
	var linked := p.linked(p.selected)
	var id := shelf.capture_assembly("Stage and cells", tank)
	var seed := shelf.assembly(id)
	check("ring.members", seed.count, 4)
	check("ring.claim", has_socket(seed.mates, tank, "starboard"), false)
	check("ring.mirror_contact", has_socket(seed.mates, tank, "port"), false)
	check("ring.free", has_socket(seed.mates, tank, "ventral"), true)
	check("ring.new", shelf.blank("vertical") and shelf.bench.place("pod"), true)
	p = shelf.bench
	var host := p.selected
	var dry := p.snapshot()
	var options := {"symmetry":"radial", "count":4, "mate":"dorsal", "gap_m":0.25,
		"translate_m":Vector3(0, -0.25, 0), "twist_rad":PI * 0.5}
	var job := shelf.propose_assembly(id, host, "starboard", options)
	options.count = 6
	var ghost := job.preview_branch(4)
	check("ring.sample", ghost.ok and ghost.samples == 4 and ghost.placements.size() == 16, true)
	check("ring.root_preview", job.preview(4).placements.size(), 4)
	check("ring.selection", p.snapshot() == dry, true)
	check("ring.detached", job.prepared(), 0)
	job.preview_branch(4).placements[2].part_id = "erased"
	while job.prepare_one():
		pass
	check("ring.ready", job.ready(), true)
	check("ring.commit", p.apply(job), true)
	var complete := p.snapshot()
	check("ring.root", p.selected, dry.serial)
	check("ring.linked", p.linked(p.selected).size(), 4)
	check("ring.installed", p.resolved().parts.slice(1) == ghost.placements, true)
	check("ring.foreign_id", job.ids_for(4), {})
	var all_ids := {}
	for i in 4:
		var ids := job.ids_for(i)
		var parent := p.item(ids[tank])
		check("ring.mate%d" % i, parent.port == "starboard" and parent.mate == "dorsal", true)
		check("ring.group%d" % i, p.linked(ids[linked[0]]), [ids[linked[0]], ids[linked[1]]])
		var relative := true
		for row in seed.parts:
			var installed := p.item(ids[row.id])
			relative = relative and installed.transform.is_equal_approx(parent.transform * row.transform)
			all_ids[ids[row.id]] = true
		check("ring.transform%d" % i, relative, true)
	check("ring.distinct", all_ids.size(), 16)
	check("ring.mass", Review.inspect(p.resolved()).mass_kg, 700.0 + 4 * seed.mass_kg)
	check("ring.undo", p.undo() and p.snapshot() == dry, true)
	check("ring.redo", p.redo() and p.snapshot() == complete, true)
	check("ring.one_group", p.edit(job.ids_for()[linked[0]], {"enabled":false}), true)
	check("ring.in_group", p.item(job.ids_for()[linked[1]]).enabled, false)
	check("ring.next_group", p.item(job.ids_for(1)[linked[1]]).enabled, true)
	check("ring.keep_shelf", shelf.assembly(id) == seed, true)
	var first: int = job.ids_for()[tank]
	var loose := shelf.capture_assembly("One of four", first)
	check("ring.single", shelf.assembly(loose).parts[0].link, 0)
	check("ring.link_source", p.linked(first).size(), 4)
	check("ring.add_again", shelf.attach_assembly(loose, host, "top"), true)
	check("ring.default", p.item(p.selected).mate, "dorsal")
	check("ring.unlink", p.linked(p.selected), [p.selected])


func reusable_booster() -> void:
	var workshop := Workshop.new()
	var shelf := workshop.library
	var p := shelf.bench
	var collar := member(p, "split_160")
	var mount: int = p.item(collar).parent
	var tank := p.selected
	check("sortie.fill", p.edit(tank, {"fill":0.625}), true)
	var id := shelf.capture_assembly("Peel stage", collar)
	var source := shelf.assembly(id)
	check("sortie.branch", source.count == 3 and source.root == collar, true)
	check("sortie.drop", p.remove(collar), true)
	check("sortie.replace", shelf.attach_assembly(id, mount), true)
	var integrated := p.snapshot()
	var actual := Review.inspect(p.resolved())
	check("sortie.schedule", actual.stages.size(), 2)
	check("sortie.usable", actual.stages[0].burn_s, 12500.0 / 150.0, 0.00001)
	check("sortie.stage_mass", actual.mass_kg, 7248.0 + source.mass_kg)
	check("sortie.file", shelf.file(), 1)
	check("sortie.rollout", workshop.rollout(), true)
	var line := workshop.line
	check("sortie.ignite", line.command("stage") and line.command("throttle", 1.0), true)
	check("sortie.fly", line.advance(2.003) and line.active().state.vertical_mps > 0.0, true)
	var flight := line.snapshot()
	check("sortie.undo", p.undo() and p.resolved().parts.size() == 4, true)
	check("sortie.detached", line.snapshot() == flight and line.blueprint() == integrated, true)
	check("sortie.redo", p.redo() and p.snapshot() == integrated, true)
	var record := workshop.snapshot()
	var twin := Workshop.new()
	check("sortie.restore", twin.restore(Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(record))))), true)
	check("sortie.exact", twin.snapshot() == record and twin.library.assembly(id) == source, true)
	check("sortie.remove", shelf.remove_assembly(id) and shelf.assembly(id).is_empty(), true)
	check("sortie.still_flying", line.snapshot() == flight and twin.library.assembly(id) == source, true)
	var wet: float = line.active().state.mass_kg
	check("sortie.release", line.command("stage") and twin.line.command("stage"), true)
	check("sortie.pieces", line.pieces().size(), 2)
	check("sortie.mass", line.mass_kg(), wet, 0.00001)
	check("sortie.separated", line.pieces()[1].state.parts.size(), 3)
	check("sortie.upper", line.active().state.mass_kg, 7248.0, 0.00001)
	check("sortie.advance", line.advance(0.5) and twin.line.advance(0.5), true)
	check("sortie.deterministic", line.snapshot() == twin.line.snapshot(), true)


func flight_response(p: Plan, roll: float) -> float:
	var craft := Craft.new()
	var pose := {"position_m":[0, 1601000.0, 0], "velocity_mps":[0, 0, -85.0]}
	if not craft.configure(p.resolved(), pose) or not craft.command("roll", roll):
		return NAN
	craft.advance(1.0 / 120.0)
	return craft.state.angular_rps[1]


func aircraft() -> void:
	var workshop := Workshop.new()
	var shelf := workshop.library
	check("plane.load", shelf.example("swift"), true)
	var p := shelf.bench
	var wing := member(p, "swift_wing")
	var spar: int = p.item(wing).parent
	var base_rate := flight_response(p, 1.0)
	check("plane.baseline", base_rate > 0.0, true)
	var id := shelf.capture_assembly("Flaperon panel", wing)
	var assembly := shelf.assembly(id)
	check("plane.leader", assembly.parts[0].link == 0 and assembly.mate == "root", true)
	check("plane.members", assembly.count, 3)
	check("plane.hinge", has_socket(assembly.ports, wing, "trailing"), false)
	check("plane.open", has_socket(assembly.ports, wing, "tip"), true)
	check("plane.remove", p.remove(wing, true), true)
	var fit := {"symmetry":"mirror", "translate_m":Vector3(0, 0.1, 0)}
	check("plane.install", shelf.attach_assembly(id, spar, "starboard", fit), true)
	var first := p.selected
	check("plane.controls", p.descendants(first).size(), 3)
	check("plane.mirrored", p.linked(first).size(), 2)
	check("plane.roll", flight_response(p, 1.0), base_rate, 0.000001)
	check("plane.reverse", flight_response(p, -1.0), -base_rate, 0.000001)
	var root := member(p, "swift_cockpit")
	check("plane.start_bank", p.edit(root, {"rotate_rad":Vector3(0, PI * 0.5, 0)}), true)
	var turn := shelf.capture_assembly("Complete airframe", root)
	var full := shelf.assembly(turn)
	check("plane.whole", full.parts.size(), p.resolved().parts.size())
	check("plane.airports", full.mate.is_empty(), true)
	check("plane.blank", shelf.blank("horizontal") and shelf.attach_assembly(turn), true)
	check("plane.restore_links", shelf.bench.linked(member(shelf.bench, "swift_wing")).size(), 2)
	check("plane.normalized", flight_response(shelf.bench, 1.0), base_rate, 0.000001)
	var record := workshop.snapshot()
	check("plane.ledger", workshop.restore(Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(record))))), true)
	check("plane.restored_roll", flight_response(workshop.library.bench, -1.0), -base_rate, 0.000001)
	check("plane.rollout", workshop.rollout(), true)
	var line := workshop.line
	check("plane.ignite", line.command("stage") and line.command("throttle", 1.0) and line.command("damping", 0.75), true)
	check("plane.accelerate", line.advance(8.0) and line.active().state.airspeed_mps > 40.0, true)
	check("plane.rotate", line.command("pitch", 0.9) and line.advance(2.0), true)
	check("plane.climb", line.active().state.vertical_mps > 0 and line.active().state.contact_count == 0, true)


func paired_feeds() -> void:
	var shelf := Library.new()
	check("paired.start", shelf.blank("vertical"), true)
	var p := shelf.bench
	for part_id in ["pod", "ethanol_160", "oxygen_160", "cinderleaf_160"]:
		check("paired.add_" + part_id, p.place(part_id, p.selected), true)
	var fuel := member(p, "ethanol_160")
	var oxygen := member(p, "oxygen_160")
	check("paired.tank", p.edit(fuel, {"fill":0.25}), true)
	check("paired.isolate", p.edit(oxygen, {"enabled":false}), true)
	var id := shelf.capture_assembly("Paired", fuel)
	check("paired.replace", p.remove(fuel) and shelf.attach_assembly(id, p.selected), true)
	var dry := Review.inspect(p.resolved())
	check("paired.closed", dry.thrust_n, 0.0)
	check("paired.retained", p.item(member(p, "ethanol_160")).fill, 0.25)
	check("paired.reopen", p.edit(member(p, "oxygen_160"), {"enabled":true}), true)
	var live := Review.inspect(p.resolved())
	check("paired.ready", live.thrust_n > 0.0 and live.mass_kg == dry.mass_kg, true)
	var craft := Craft.new()
	check("paired.vehicle", craft.configure(p.resolved()), true)
	var initial: float = craft.state.fuel_kg
	craft.stage()
	craft.command("throttle", 1.0)
	craft.advance(0.75)
	check("paired.fired", craft.state.thrust_n > 0.0 and craft.state.fuel_kg < initial, true)
	check("paired.kept", shelf.assembly(id).parts[1].enabled, false)


func all_hardware() -> void:
	var shelf := Library.new()
	var failed_ids := []
	for key in Catalog.all():
		shelf.blank("vertical")
		if not shelf.bench.place(key) or not shelf.capture_assembly(key):
			failed_ids.append(key)
	check("inventory.capture", failed_ids, [])
	var workshop := Library.new()
	check("inventory.restore", workshop.restore(shelf.snapshot()), true)
	var inventory := workshop.assemblies()
	check("inventory.quantity", inventory.size(), Catalog.all().size())
	for entry in inventory:
		workshop.blank("horizontal")
		var p := workshop.bench
		if not p.place("pod") or not workshop.attach_assembly(entry.id, p.selected):
			failed_ids.append(entry.name)
			continue
		var row := p.item(p.selected)
		if row.part_id != entry.name or not has_socket(entry.mates, entry.root, row.mate) \
				or not is_equal_approx(entry.mass_kg, Catalog.get_part(entry.name).wet_kg):
			failed_ids.append(entry.name)
	check("inventory.install", failed_ids, [])


func _initialize() -> void:
	preload("res://tests/drafting/assembly_index.gd").verify(self)
	Records.archive(self)
	Records.invalid(self)
	Records.surface(self)
	Records.surviving_group(self)
	Records.scale(self)
	extraction()
	symmetry()
	reusable_booster()
	aircraft()
	paired_feeds()
	all_hardware()
	print("DONE ", count)
	quit(1 if failed else 0)
