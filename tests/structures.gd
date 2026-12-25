extends SceneTree
## Attachment graph, conservation, inertia, reversible edits and real flight.

const Assembly = preload("res://core/structures/assembly.gd")
const Yard = preload("res://core/yard/yard.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Mechanics = preload("res://core/structures/mechanics.gd")
var checks := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	if not ok:
		failures += 1
	print("CASE ", JSON.stringify({"id": "STRUCT." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": 0.0}))


func near(id: String, actual: float, expected: float, eps := 0.0000001) -> void:
	var ok := absf(actual - expected) <= eps
	checks += 1
	if not ok:
		failures += 1
	print("CASE ", JSON.stringify({"id": "STRUCT." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": eps}))


func mirrored() -> void:
	var m := Yard.new()
	var old := m.draft.duplicate(true)
	var spec := {"part_id": "sprit", "socket": "lower", "angle_rad": PI * 0.5,
		"symmetry": "mirror", "stand_off_m": 0.1}
	var preview := m.preview_mount(spec)
	check("mirror.preview", preview.ok, true)
	check("mirror.draft", m.draft, old)
	check("mirror.no_history", m.can_edit("Undo"), false)
	check("mirror.create", m.mount(spec), true)
	check("mirror.preview_matches", preview.draft, m.draft)
	check("mirror.valid", Yard.valid(m.draft), true)
	check("mirror.schema", m.draft.schema, "yard/2")
	var stage: Dictionary = m.draft.stages[0]
	var parts := Assembly.parts(stage)
	check("mirror.quantity", parts.size(), 2)
	check("mirror.group", parts[0].link == parts[1].link and parts[0].link > 0, true)
	check("mirror.ids", parts[0].id != parts[1].id, true)
	check("mirror.handed", parts[0].mirror != parts[1].mirror, true)
	near("mirror.axis", parts[0].x_m + parts[1].x_m, 0)
	near("mirror.depth", parts[0].z_m - parts[1].z_m, 0)
	var unit: Dictionary = Assembly.PARTS.sprit
	near("mirror.mass", stage.dry_kg, 3000 + 2 * unit.dry_kg)
	near("mirror.fuel", stage.fuel_kg, 20000 + 2 * unit.fuel_kg)
	near("mirror.wet", stage.wet_kg, stage.dry_kg + stage.fuel_kg)
	near("mirror.area", stage.area_m2, 8 + 2 * unit.area_m2)
	near("mirror.thrust", stage.thrust_n, 480000 + 2 * unit.thrust_n)
	near("mirror.flow", stage.thrust_n / stage.exhaust_mps, 150.0 + 2.0 * unit.thrust_n / unit.exhaust_mps)
	var report := Assembly.review(m.draft)
	near("mirror.centre_x", report.wet.x_m, 0.0)
	near("mirror.centre_z", report.wet.z_m, 0.0)
	near("mirror.torque", report.stages[0].torque_nm, 0.0, 0.000001)
	near("mirror.dry", report.dry.kg, Yard.stats(m.draft).dry_kg)
	near("mirror.loaded", report.wet.kg, Yard.stats(m.draft).wet_kg)
	near("mirror.remaining", report.stages[1].wet.kg, Yard.stats(m.draft).stages[1].ignition_kg)
	check("mirror.undo", m.edit("Undo"), true)
	check("mirror.lossless", m.draft, old)
	check("mirror.redo", m.edit("Redo"), true)
	check("mirror.selection", m.selected_mount, parts[0].id)
	check("mirror.relocate", m.alter_mount(parts[0].id, {"angle_rad": 0.9, "axial_offset_m": 0.5}), true)
	var moved := Assembly.parts(m.draft.stages[0])
	near("mirror.reflection", moved[1].x_m, -moved[0].x_m)
	near("mirror.slide", moved[1].y_m, parts[1].y_m + 0.5)
	check("mirror.exclusive", m.unlink_mount(moved[1].id), true)
	check("mirror.single", m.alter_mount(moved[1].id, {"part_id": "bottle"}), true)
	var free := Assembly.parts(m.draft.stages[0])
	check("mirror.individual", [free[0].part_id, free[1].part_id], ["sprit", "bottle"])
	check("mirror.no_link", [free[0].link, free[1].link], [0, 0])
	check("mirror.offset", Assembly.review(m.draft).stages[0].torque_nm > 0.0, true)
	check("mirror.remove", m.remove_mount(free[0].id), true)
	check("mirror.remaining_kit", m.draft.stages[0].attachments[0].id, free[1].id)


func radial() -> void:
	var m := Yard.new()
	var spec := {"part_id": "cell", "symmetry": "radial", "count": 5, "angle_rad": 0.43}
	check("ring.create", m.mount(spec), true)
	var group := Assembly.parts(m.draft.stages[0])
	check("ring.members", group.size(), 5)
	var d := TAU / 5.0
	for i in 5:
		near("ring.angle_" + str(i), angle_difference(group[i].angle_rad, group[(i + 1) % 5].angle_rad), d)
	check("ring.link", m.alter_mount(group[2].id, {"part_id": "radio", "socket": "upper"}), true)
	for i in 5:
		var p: Dictionary = m.draft.stages[0].attachments[i]
		check("ring.fitting_" + str(i), [p.part_id, p.socket], ["radio", "upper"])
	check("ring.stage_swap", m.edit("NextTank"), true)
	check("ring.resolved", Yard.valid(m.draft), true)
	check("ring.inherited_mass", m.draft.stages[0].dry_kg, 3900 + 5 * Assembly.PARTS.radio.dry_kg)
	check("ring.shift", m.edit("Later"), true)
	check("ring.owner", Assembly.parts(m.draft.stages[1])[0].serial, 1)
	check("ring.remove", m.remove_mount(group[4].id), true)
	check("ring.all_gone", Assembly.parts(m.draft.stages[1]).size(), 0)
	check("ring.undo", m.edit("Undo"), true)
	check("ring.restored", Assembly.parts(m.draft.stages[1]).size(), 5)
	check("ring.add", m.edit("AddStage"), true)
	check("ring.add_valid", Yard.valid(m.draft), true)
	check("ring.drop", m.edit("RemoveStage"), true)
	check("ring.drop_valid", Yard.valid(m.draft), true)
	m.load_design(Yard.default_design())
	spec.count = 37
	check("ring.extended", m.mount(spec), true)
	check("ring.no_truncation", m.draft.stages[0].attachments.size(), 37)
	check("ring.overlap", not Assembly.review(m.draft).warnings.is_empty(), true)


func reference() -> void:
	# YARD-03 reference. The base belongs to a 1,000 kg bus, not a preset vessel.
	var pod := Mechanics.item(1.0, 0.1, 0.1, 1000, 0, 0)
	var thruster := Mechanics.item(0.0, 0.1, 0.1, 0, 0, 22000)
	var rack := Mechanics.item(0.0, 0.1, 0.1, 100, 0, 0)
	rack.id = 1
	rack.x_m = 2.0
	rack.core_radius_m = 0.1
	rack.stand_off_m = 1.8
	var partner := rack.duplicate()
	partner.id = 2
	partner.x_m = -2.0
	var layer := {"serial": 1, "origin_m": 0.0, "core": [thruster], "radial": [rack, partner]}
	var both := Mechanics.review([layer], pod)
	near("reference.balanced", both.wet.x_m, 0)
	near("reference.neutral", both.stages[0].torque_nm, 0)
	layer.radial.pop_back()
	var one := Mechanics.review([layer], pod)
	near("reference.centre", one.wet.x_m, 2.0 / 11)
	near("reference.torque", one.stages[0].torque_nm, 4000)
	near("reference.sign", one.stages[0].torque_z_nm, -4000)
	near("reference.product_xy", one.wet.ixy_kgm2, 2000.0 / 11)
	near("reference.hinge", one.stages[0].mounts[0].force_n, 2000)
	near("reference.carried", one.stages[0].interface_n, 20000)


func cut_off() -> void:
	var m := Yard.new()
	m.mount({"part_id": "sprit", "socket": "lower", "symmetry": "mirror"})
	m.selected = 1
	m.mount({"part_id": "bottle", "socket": "upper", "angle_rad": PI / 4.0})
	var stats := Yard.stats(m.draft)
	var overview := Assembly.review(m.draft)
	var t: Dictionary = overview.stages[0]
	check("cut_off.present", t.has("burnout"), true)
	if t.has("burnout"):
		near("cut_off.mass", t.burnout.kg, stats.stages[0].burnout_kg)
		near("cut_off.release", t.burnout.kg - t.retained_kg, m.draft.stages[0].dry_kg)
		near("cut_off.upper", t.retained_kg, stats.stages[1].ignition_kg)
		near("cut_off.torque", t.cut_off.torque_z_nm, -t.force_n * t.burnout.x_m)
		check("cut_off.larger_lever", t.cut_off.torque_nm > t.torque_nm, true)
		near("cut_off.manifold", t.cut_off.mounts[0].force_n,
			240 * t.force_n / t.burnout.kg - 46000)
		near("cut_off.conservation", t.cut_off.interface_n + 2.0 * t.cut_off.mounts[0].force_n,
			480000.0 - 3000.0 * t.force_n / t.burnout.kg)
		check("cut_off.upper_cross", overview.stages[1].wet.ixz_kgm2 < 0, true)


func mechanics() -> void:
	var m := Yard.new()
	var base := Assembly.review(m.draft)
	var side := 2.0 - Assembly.core_radius(m.draft.stages[0]) - float(Assembly.PARTS.weight.radius_m)
	m.mount({"part_id": "weight", "stand_off_m": side, "angle_rad": PI / 2, "symmetry": "mirror"})
	var pair := Assembly.review(m.draft)
	var r: float = Assembly.PARTS.weight.radius_m
	near("load.tensor_y", pair.wet.iyy_kgm2 - base.wet.iyy_kgm2, 200.0 * (4 + r * r * 0.5))
	near("load.tensor_xz", pair.wet.ixz_kgm2, 0.0)
	near("load.balance", pair.wet.x_m, 0)
	var id: int = m.draft.stages[0].attachments[1].id
	m.unlink_mount(id)
	m.remove_mount(id)
	var off := Assembly.review(m.draft)
	near("load.shift", off.wet.x_m, 200.0 / 30500.0)
	near("load.torque", off.stages[0].torque_z_nm, -480000.0 * 200.0 / 30500.0)
	near("load.torque_axis", off.stages[0].torque_x_nm, 0.0)
	near("load.dry_shift", off.dry.x_m, 200.0 / 4800.0)


func protection() -> void:
	var m := Yard.new()
	m.mount({"part_id": "manta", "symmetry": "mirror", "angle_rad": PI / 2})
	var saved := m.draft.duplicate(true)
	var roundtrip: Dictionary = JSON.parse_string(JSON.stringify(saved, "", true, true))
	check("save.load", Yard.valid(roundtrip) and Yard.new().load_design(roundtrip), true)
	for i in 4:
		roundtrip = JSON.parse_string(JSON.stringify(roundtrip, "", true, true))
		check("save.again_" + str(i), Yard.valid(roundtrip), true)
	var mounts := Assembly.parts(roundtrip.stages[0])
	check("save.integer_lookup", mounts[0].id is int and mounts[0].serial is int and mounts[0].link is int, true)
	var restored := Yard.new()
	restored.load_design(roundtrip)
	var adjustment := restored.preview_alter(mounts[1].id, {"angle_rad": -PI / 3.0})
	check("save.edit_reloaded_pair", mounts[0].id in adjustment.affected and mounts[1].id in adjustment.affected, true)
	check("save.reloaded_stage", Yard.valid(adjustment.draft), true)
	var altered := saved.duplicate(true)
	altered.stages[0].attachments[1].angle_rad = 0.42
	check("save.mirror_direction", Yard.valid(altered), false)
	for name in ["dry_kg", "fuel_kg", "area_m2", "wet_kg", "exhaust_mps", "thrust_n"]:
		var bad := saved.duplicate(true)
		bad.stages[0][name] += 1.0
		check("save.forged_" + name, Yard.valid(bad), false)
	var patches := [{"id": saved.stages[0].attachments[1].id}, {"link": -1}, {"mirror": "true"},
		{"socket": "missing"}, {"part_id": "missing"}, {"angle_rad": NAN}, {"stand_off_m": INF},
		{"axial_offset_m": "12"}, {"id": 0}, {"thrust_n": 9000000}]
	for i in patches.size():
		var corrupt := saved.duplicate(true)
		corrupt.stages[0].attachments[0].merge(patches[i], true)
		check("save.invalid_" + str(i), Yard.valid(corrupt), false)
	var bypass := Yard.default_design()
	bypass.stages[0].attachments = saved.stages[0].attachments
	check("save.legacy_injection", Yard.valid(bypass), false)
	check("save.unknown", m.mount({"part_id": "missing"}), false)
	check("save.count", m.mount({"part_id": "cell", "symmetry": "radial", "count": 2.4}), false)
	check("save.no_edit", m.alter_mount(1, {"id": 99}), false)
	check("save.atomic", m.draft, saved)


func flight() -> void:
	var m := Yard.new()
	m.mount({"part_id": "sprit", "socket": "lower", "symmetry": "mirror", "angle_rad": PI / 2})
	var fleet := Fleet.new()
	check("flight.configure", fleet.add(m.draft), true)
	fleet.draft = m.draft.duplicate(true)
	var stats := Yard.stats(m.draft)
	var ignition: Dictionary = fleet.active().state
	near("flight.wet", ignition.mass_kg, stats.wet_kg)
	near("flight.fuel", ignition.fuel_kg, stats.fuel_kg)
	var backup := Fleet.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(fleet.snapshot(), "", true, true))
	check("flight.restore", backup.restore(data), true)
	check("flight.start", fleet.command("launch"), true)
	fleet.advance(1.0)
	var state: Dictionary = fleet.active().state
	var active: Dictionary = m.draft.stages[0]
	near("flight.consumed", state.burned_kg, active.thrust_n / active.exhaust_mps, 0.0001)
	fleet.advance(499.0)
	state = fleet.active().state
	check("flight.orbit", state.phase, "orbit")
	check("flight.separation", state.stage, 1)
	near("flight.dropped", state.dropped_kg, active.dry_kg, 0.00001)
	near("flight.accounting", state.mass_kg + state.burned_kg + state.dropped_kg, stats.wet_kg, 0.00001)


func _initialize() -> void:
	mirrored()
	radial()
	reference()
	mechanics()
	cut_off()
	protection()
	flight()
	print("DONE ", checks)
	quit(1 if failures else 0)
