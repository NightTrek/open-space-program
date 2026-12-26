extends "res://tests/rigid.gd"
## A flight observer must never alter vehicle records. A cut engine on a
## freely falling, nonrotating stack leaves no steady axial load.
const Loads = preload("res://core/load_paths/loads.gd")
const Library = preload("res://core/drafting/library.gd")
const Pair = preload("res://core/berthing/pair.gd")
const Burns = preload("res://core/maneuvers/queue.gd")


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("load_flight"):
		_launch()
		_surface()
		_jets()
		_split()
	else:
		_graph()
		_free_stack()
		_rotating()
		_eccentric()
		_ambiguous()
	print("DONE ", count)
	quit(1 if failed else 0)


func _balanced(label: String, data: Dictionary) -> void:
	check(label + ".loads", data.available and data.live, true)
	check(label + ".linear", data.residual_n, 0.0, 1e-7)
	check(label + ".angular", data.residual_nm, 0.0, 1e-7)
	var net := Frame.ZERO
	var spin := Frame.ZERO
	for c in data.channels.values():
		net = Frame.add(net, c.force_n)
		spin = Frame.add(spin, c.moment_nm)
	check(label + ".sources", Frame.norm(Frame.add(net, data.applied_n, -1.0)), 0.0, 1e-7)
	check(label + ".moments", Frame.norm(Frame.add(spin, data.moment_nm, -1.0)), 0.0, 1e-7)


func _graph() -> void:
	var lib := Library.new()
	var design := lib.bench.resolved()
	var before := design.duplicate(true)
	var data := Loads.design(design)
	check("path.design", data.source, "design")
	check("path.graph", data.ok and not data.available, true)
	check("path.root", data.root_id, 1)
	check("path.edges", data.joints.size(), 6)
	check("path.chain", Loads.path(data, 7), [7, 6, 5, 4, 3, 1])
	check("path.other", Loads.path(data, 2), [2, 1])
	check("path.unknown", Loads.path(data, 8007), [])
	check("path.named", data.joints.all(func(j): return j.attachment == "socket"), true)
	check("path.supports", data.joints.all(func(j): return j.parent_point_m != null), true)
	check("path.hall_null", data.joints[0].force_n, null)
	check("path.hall_trace", Loads.contribution(data, 7), [])
	check("path.mass", data.parts[0].branch_kg, data.mass_kg, 1e-9)
	check("path.input", design == before, true)
	data.parts[0].position_m[0] += 5.0
	check("path.output", design == before, true)
	data.parts[0].parent_id = 7
	check("path.loop_view", Loads.path(data, 7), [])
	var shuffled := design.duplicate(true)
	shuffled.parts.reverse()
	check("path.permuted", Loads.design(shuffled) == Loads.design(design), true)
	for key in ["empty", "duplicate", "orphan", "cycle", "root", "transform", "part", "missing"]:
		var bad := design.duplicate(true)
		match key:
			"empty": bad.parts.clear()
			"duplicate": bad.parts[4].id = 1
			"orphan": bad.parts[2].parent = 4231
			"cycle": bad.parts[2].parent = 7
			"root": bad.parts[2].parent = 0
			"transform": bad.parts[1].transform.basis = Basis.from_scale(Vector3.ONE * 2)
			"part": bad.parts[2].part_id = "nothing"
			"missing": bad.parts[0].erase("id")
		var error := Loads.design(bad)
		check("path.bad." + key, not error.ok and error.reason.length() > 0 and not error.joints, true)
	check("path.unprepared", Loads.watch(Craft.new()), false)
	check("path.no_view", Loads.view(null).ok, false)


func _free_stack() -> void:
	var c := make([part(1, "bus"), part(2, "tank", Vector3.DOWN), part(3, "fixed", 2 * Vector3.DOWN, 2)],
		{"environment": {"mu": MU}, "velocity_mps": [0.0, 0.0, -sqrt(MU / 1800000.0)]})
	c.stage()
	check("path.fire", c.command("throttle", 1.0), true)
	var before := c.snapshot()
	check("path.off", Loads.view(c).source, "off")
	check("path.observe", Loads.watch(c), true)
	check("path.watching", Loads.watching(c), true)
	check("path.waiting", Loads.view(c).source, "waiting")
	check("path.missing", Loads.view(c).joints[0].axial_n, null)
	check("path.transient", before == c.snapshot(), true)
	check("path.burn", c.advance(0.25), true)
	var report := Loads.view(c)
	check("path.source", report.source, "step")
	check("path.sampled", report.measured and report.live and report.available, true)
	check("path.thrust", report.joints[0].load_n > 0.0, true)
	check("path.axial", report.joints[0].axial_n, -9806.65 * 1000 / (1212 - 1 + 2.0 / 120), 0.001)
	check("path.shear", report.joints[0].shear_n, 0.0)
	check("path.bending", report.joints[0].bending_nm, 0.0)
	check("path.torsion", report.joints[0].torsion_nm, 0.0)
	check("path.tick", report.sample_s, 0.25, 1e-13)
	check("path.end_mass", report.mass_kg, 1211.0, 1e-10)
	check("path.mid_mass", report.sample_mass_kg, 1211.0 + 2.0 / 120.0, 1e-10)
	check("path.engine", report.channels.engine.force_n[1], 9806.65, 0.001)
	check("path.balance", report.residual_n, 0.0, 1e-10)
	var copy := c.snapshot()
	report.parts[1].position_m[1] = -70.0
	report.channels.engine.force_n[1] = 0.0
	check("path.read_only", c.snapshot() == copy, true)
	check("path.repeat", Loads.watch(c) and Loads.view(c).live, true)
	check("path.immutable", Loads.view(c).channels.engine.force_n[1], 9806.65, 0.001)
	check("boundary.observer", c.has_method("load_observation"), true)
	if c.has_method("load_observation"):
		var observation: Dictionary = c.call("load_observation")
		var pristine: Dictionary = observation.duplicate(true)
		# Clients have no live references to inertia, catalog, pose or telemetry.
		observation.rows[1].unit[0] += 1.0
		observation.rows[1].r.q[0] += 1.0
		observation.rows[1].r.p_m[0] += 1.0
		observation.rows[1].r.wheel_nms[0] += 1.0
		observation.rows[1].d.name = "renamed"
		observation.sample.before_rps[0] += 1.0
		observation.sample.after_rps[0] += 1.0
		observation.sample.trace[3].engine_n = Vector3.ZERO
		check("boundary.record", c.snapshot() == copy, true)
		check("boundary.detached", c.call("load_observation") == pristine, true)
		check("boundary.controller", Loads.view(c).channels.engine.force_n[1], 9806.65, 0.001)
		check("boundary.minimal", not observation.rows[1].r.has("stage"), true)
	var archived := Craft.new(Reference)
	check("path.archive", archived.restore(copy), true)
	check("path.archive_off", Loads.watching(archived), false)
	check("path.cut", c.command("cut"), true)
	check("path.drift", c.advance(8.0), true)
	report = Loads.view(c)
	check("path.coast", report.source, "coast")
	check("path.analytic", not report.measured and report.live and report.available, true)
	check("path.unloaded", report.joints[0].load_n, 0.0)
	check("path.coast_s", report.sample_s, 8.25)
	check("path.stop", Loads.watch(c, false), true)
	check("path.dropped", Loads.view(c).joints[0].axial_n, null)
	var dry := make([part(1, "bus"), part(2, "tank", Vector3.DOWN, 1, 0, 0.001),
		part(3, "fixed", 2 * Vector3.DOWN, 2)])
	dry.stage()
	dry.command("throttle", 1.0)
	Loads.watch(dry)
	check("path.deplete", dry.advance(1.0 / 120.0), true)
	var last := Loads.view(dry)
	check("path.substep_s", last.dt_s, 1.0 / 120.0 - 0.003, 1e-12)
	check("path.empty", last.channels.engine.force_n[1], 0.0)
	check("path.empty_mass", last.mass_kg, 1200.0)


func _rotating() -> void:
	var orbit := {"environment": {"mu": MU}, "velocity_mps": [0.0, 0.0, -sqrt(MU / 1800000.0)],
		"angular_rps": [0.0, 0.0, 3.0]}
	var c := make([part(1, "bus"), part(2, "rack", 2 * Vector3.RIGHT)], orbit)
	check("path.rotor.start", Loads.watch(c) and c.advance(4.0), true)
	var report := Loads.view(c)
	_balanced("path.rotor", report)
	check("path.rotor.coast", report.source, "coast")
	check("path.rotor.no_drive", report.applied_n, Frame.ZERO)
	check("path.rotor.tension", report.joints[0].axial_n, 100.0 * 9 * (2 - 200.0 / 1100), 1e-9)
	check("path.rotor.inferred", report.joints[0].attachment, "inferred")
	check("path.rotor.no_twist", report.joints[0].bending_nm, 0.0, 1e-12)
	var wheel := make([part(1, "bus"), part(2, "wheel", 2 * Vector3.DOWN)])
	check("path.wheel.start", Loads.watch(wheel) and wheel.command("roll", 0.5), true)
	check("path.wheel.step", wheel.advance(1.0 / 120.0), true)
	report = Loads.view(wheel)
	_balanced("path.wheel", report)
	check("path.wheel.react", report.channels.wheel.moment_nm[1], 5.0, 1e-10)
	check("path.wheel.torsion", report.joints[0].torsion_nm, -5.0 * 1000 / 1100, 1e-9)
	check("path.wheel.no_bend", report.joints[0].bending_nm, 0.0, 1e-9)
	check("path.wheel.rate", report.angular_rps2[1], wheel.state.angular_rps[1] * 120, 1e-10)
	var side := make([part(1, "bus"), part(2, "wheel", 2 * Vector3.DOWN)])
	check("path.side.start", Loads.watch(side) and side.command("pitch", 0.5), true)
	check("path.side.step", side.advance(1.0 / 120.0), true)
	report = Loads.view(side)
	var alpha := 5.0 / (1100.0 / 6.0 + 4 * 1000 * 100 / 1100.0)
	var shear := 100.0 * (2.0 - 200.0 / 1100) * alpha
	check("path.side.accel", report.angular_rps2[0], alpha, 1e-12)
	check("path.side.shear", report.joints[0].shear_n, shear, 1e-10)
	check("path.side.bend", report.joints[0].bending_nm, 5.0 - 100.0 * alpha / 6.0 - shear, 1e-10)
	check("path.side.no_twist", report.joints[0].torsion_nm, 0.0, 1e-10)
	orbit.angular_rps = [0.2, -0.5, 0.1]
	var tilt := Basis.from_euler(Vector3(0.1, 0.3, 0.7))
	var top := make([part(1, "bus"), part(2, "block", Vector3(-2, 1, 0.5), 1, 0, 1.0, tilt)], orbit)
	check("path.top.precess", Loads.watch(top) and top.advance(2.0), true)
	report = Loads.view(top)
	_balanced("path.top", report)
	check("path.top.product", absf(top.state.inertia_kg_m2[3]) > 1, true)
	check("path.top.alpha", Frame.norm(report.angular_rps2) > 0.0, true)
	var spin := Frame.apply(top.state.inertia_kg_m2, top.state.angular_rps)
	var change := Frame.apply(top.state.inertia_kg_m2, report.angular_rps2)
	var total := Frame.add(change, Frame.cross(top.state.angular_rps, spin))
	check("path.top.torque_free", Frame.norm(total), 0.0, 1e-9)


func _ambiguous() -> void:
	var raw := [part(1, "bus"), part(2, "tank"), part(3, "fixed", Vector3.DOWN, 2)]
	var c := make(raw)
	c.stage()
	check("path.coincident", Loads.watch(c) and c.command("throttle", 1.0) and c.advance(0.1), true)
	var joint: Dictionary = Loads.view(c).joints[0]
	check("path.unspecified", joint.attachment, "ambiguous")
	check("path.undirected", joint.normal == null and joint.point_m == null, true)
	check("path.unresolved", joint.axial_n == null and joint.bending_nm == null, true)
	check("path.known", joint.load_n > 0 and joint.measured, true)
	var path := Loads.contribution(Loads.view(c), 3)
	check("path.unknown_couple", path[1].moment_nm, null)
	check("path.known_pull", Frame.norm(path[1].force_n) > 0.0, true)
	var design := Library.new().bench.resolved()
	design.parts[1].mate = ""
	var anchor: Dictionary = Loads.design(design).joints[0]
	check("path.parent_face", anchor.attachment, "parent")
	check("path.parent_anchor", anchor.point_m, anchor.parent_point_m)
	design.parts[1].mate = "absent"
	check("path.unknown_socket", Loads.design(design).joints[0].attachment, "ambiguous")


func _eccentric() -> void:
	var plan := Library.new().bench
	check("path.lean", plan.edit(7, {"translate_m": Vector3(1.0, -0.3, 0.25),
		"rotate_rad": Vector3(0, 0, 0.1)}), true)
	var c := Craft.new()
	check("path.lean_build", c.configure(plan.resolved(), {"environment": VACUUM,
		"position_m": [0.0, 1800000.0, 0.0]}), true)
	c.stage()
	var tensor: Array = c.state.inertia_kg_m2.duplicate()
	check("path.lean_pitch", c.command("yaw", 0.7), true)
	check("path.lean_burn", Loads.watch(c) and c.command("throttle", 0.5) and c.advance(1.0 / 120), true)
	var data := Loads.view(c)
	_balanced("path.lean", data)
	var nozzle: Dictionary = data.parts.back()
	var joint: Dictionary = data.joints.back()
	var thrust: Dictionary = nozzle.channels.engine
	check("path.lean_gimbal", Frame.norm(thrust.moment_nm) > 10, true)
	check("path.lean_gap", joint.offset_m > 0.9, true)
	check("path.lean_sight", joint.alignment_deg, rad_to_deg(0.1), 1e-5)
	var named: Dictionary = Catalog.get_part("towline").mounts.filter(func(m): return m.id == joint.mate)[0]
	var placement := c.transform_of(7)
	check("path.lean_point", Frame.vector(joint.point_m).distance_to(placement * named.position), 0.0, 1e-6)
	check("path.lean_normal", Frame.vector(joint.normal).distance_to(placement.basis * named.normal), 0.0, 1e-6)
	var arm := Frame.add(nozzle.position_m, data.sample_center_m, -1.0)
	var expected := Frame.add(thrust.moment_nm, Frame.cross(arm, thrust.force_n))
	check("path.lean_torque", Frame.norm(Frame.add(data.moment_nm, expected, -1.0)), 0.0, 1e-9)
	var pair := Frame.add(joint.parent_force_n, joint.force_n)
	var couple := Frame.add(joint.parent_moment_nm, joint.moment_nm)
	var bridge := Frame.add(joint.point_m, joint.parent_point_m, -1.0)
	check("path.lean_equal", pair, Frame.ZERO)
	check("path.lean_opposite", Frame.norm(Frame.add(couple, Frame.cross(bridge, joint.force_n))), 0.0, 1e-8)
	# Start at rest, rotate final total angular momentum into inertial
	# coordinates and compare to the measured engine moment impulse. No
	# external aerodynamic or support torque is present in this fixture.
	for i in 6:
		tensor[i] = 0.5 * (tensor[i] + c.state.inertia_kg_m2[i])
	var h := Frame.add(Frame.apply(tensor, c.state.angular_rps), c.state.wheel_nms)
	var middle: Array = c.state.attitude_q.duplicate()
	middle[3] += 1.0
	var delta := Frame.rotate(c.state.attitude_q, h)
	var predicted := Frame.scale(Frame.rotate(Frame.unit(middle), expected), data.dt_s)
	var relative := Frame.norm(Frame.add(predicted, delta, -1.0)) / Frame.norm(delta)
	# The force trace and physical nozzle use native Vector3 precision.
	check("path.lean_momentum", relative, 0.0, 2e-6)
	_reconstruct(data)


func _reconstruct(data: Dictionary) -> void:
	check("path.trace.root", Loads.contribution(data, data.root_id), [])
	check("path.trace.absent", Loads.contribution(data, -1), [])
	var sums := {}
	var weights := {}
	var vectors := ["force_n", "moment_nm", "parent_force_n", "parent_moment_nm",
		"bending_vector_nm", "shear_vector_n"]
	var signed := ["axial_n", "torsion_nm"]
	var routes := true
	for part_data in data.parts:
		var id: int = part_data.id
		var chain := Loads.path(data, id)
		var trace := Loads.contribution(data, id)
		routes = routes and trace.size() == chain.size() - 1
		for i in trace.size():
			var t: Dictionary = trace[i]
			routes = routes and t.source_id == id and t.child_id == chain[i] and t.parent_id == chain[i + 1]
			if not sums.has(t.child_id):
				sums[t.child_id] = {}
			var total: Dictionary = sums[t.child_id]
			weights[t.child_id] = weights.get(t.child_id, 0.0) + part_data.sample_kg
			for key in vectors:
				total[key] = Frame.add(total.get(key, Frame.ZERO), t[key])
			for key in signed:
				total[key] = total.get(key, 0.0) + t[key]
	check("path.trace.routes", routes, true)
	for joint in data.joints:
		var tag := "path.trace.%d." % joint.child_id
		var sum: Dictionary = sums[joint.child_id]
		for key in vectors:
			check(tag + key, Frame.norm(Frame.add(sum[key], joint[key], -1.0)), 0.0, 1e-7)
		for key in signed:
			check(tag + key, sum[key], joint[key], 1e-7)
		check(tag + "kg", weights[joint.child_id], joint.sample_branch_kg, 1e-8)


func _launch() -> void:
	var design := Library.new().bench.resolved()
	var c := Craft.new()
	var twin := Craft.new()
	check("path.launch.articles", c.configure(design) and twin.configure(design), true)
	var initial: Dictionary = Loads.design(design)
	check("path.launch.watch", Loads.watch(c), true)
	for body in [c, twin]:
		body.stage()
		body.command("throttle", 1.0)
	check("path.launch.flight", c.advance(12.5) and twin.advance(12.5), true)
	check("path.launch.identical", c.snapshot() == twin.snapshot(), true)
	check("path.launch.altitude", c.state.altitude_m > 300.0, true)
	var data := Loads.view(c)
	_balanced("path.launch", data)
	check("path.launch.hot", data.channels.engine.force_n[1] > 420000.0, true)
	check("path.launch.drag", data.channels.aero.force_n[1] < -1.0, true)
	check("path.launch.pressure", Frame.norm(data.channels.ground.force_n), 0.0)
	check("path.launch.balance", data.mass_kg + c.state.burned_kg, initial.mass_kg, 1e-7)
	check("path.launch.moved", data.center_m[1] > initial.center_m[1], true)
	check("path.launch.sample", data.sample_mass_kg > data.mass_kg, true)
	check("path.launch.cg", data.center_m, c.state.com_m)
	check("path.launch.branch", data.joints.back().branch_kg, data.parts.back().mass_kg)
	check("path.launch.compression", data.joints.back().axial_n < 0.0, true)
	# Readout frequency must not determine either the force sample or
	# the trajectory. The second stack has a separate, fractional clock.
	var split := Craft.new()
	check("path.launch.partial", split.configure(design) and Loads.watch(split), true)
	split.stage()
	split.command("throttle", 1.0)
	for step in [0.03125, 0.09375, 0.875, 3.5, 8.0]:
		split.advance(step)
	check("path.launch.partition", split.snapshot() == c.snapshot(), true)
	check("path.launch.repeated", Loads.view(split) == data, true)
	check("path.launch.pending", split.advance(0.003125), true)
	var pending := Loads.view(split)
	check("path.launch.present", pending.live and pending.sample_s < pending.elapsed_s, true)
	check("path.launch.present_values", pending.joints == data.joints, true)
	var dropped := c.stage()
	var reference := twin.stage()
	check("path.launch.decouple", dropped.size(), 1)
	check("path.launch.both_paths", Loads.watching(c) and Loads.watching(dropped[0]), true)
	var a := Loads.view(c)
	var b := Loads.view(dropped[0])
	check("path.launch.release_mass", a.mass_kg + b.mass_kg, data.mass_kg, 1e-8)
	check("path.launch.still", Loads.path(a, 7), [])
	check("path.launch.new_root", Loads.path(b, 7), [7, 6, 5])
	check("path.launch.agree", Frame.add(a.separation.impulse_ns, b.separation.impulse_ns), Frame.ZERO)
	check("path.launch.kick", Frame.norm(b.separation.impulse_ns), Catalog.get_part("split_160").specs.release_ns,
		1e-9)
	for body in [c, twin, dropped[0], reference[0]]:
		body.advance(0.5)
	check("path.launch.rest", twin.snapshot() == c.snapshot(), true)
	check("path.launch.debris", dropped[0].snapshot() == reference[0].snapshot(), true)
	var upper := Loads.view(c)
	check("path.launch.refresh", upper.sample_s, 13.0, 1e-10)
	check("path.launch.separation", upper.separation == a.separation, true)
	check("path.launch.new_engine", upper.channels.engine.force_n[1] > 0.0, true)
	var prior := c.snapshot()
	check("path.launch.restore", c.restore(prior), true)
	check("path.launch.off", Loads.watching(c), false)
	check("path.launch.private", Loads.view(c).separation, {})


func _surface() -> void:
	var stand := Craft.new(Reference)
	var stack := {"parts": [part(1, "bus"), part(2, "rack", Vector3.DOWN)]}
	var environment := {"density_kg_m3": 0.0, "rotation_rps": Frame.ZERO}
	check("path.deck.prepared", stand.configure(stack, {"environment": environment}), true)
	var radius := Frame.norm(stand.state.position_m)
	check("path.deck.sample", Loads.watch(stand) and stand.advance(1.0 / 120.0), true)
	var report := Loads.view(stand)
	_balanced("path.deck", report)
	check("path.deck.reaction", report.channels.ground.force_n[1], 1100.0 * MU / radius ** 2, 0.002)
	check("path.deck.axial", report.joints[0].axial_n, -1000.0 * MU / radius ** 2, 0.002)
	check("path.deck.arm", report.parts[1].channels.ground.centroid_m[1], -1.5, 1e-6)
	check("path.deck.held", stand.command("secure") and stand.advance(86400.0), true)
	var old := Loads.view(stand)
	check("path.deck.stale", old.available and not old.live and old.secured, true)
	check("path.deck.label", old.source, "last_step")
	check("path.deck.time", old.sample_s, report.sample_s)
	check("path.deck.reset", Loads.watch(stand, false) and Loads.watch(stand), true)
	check("path.deck.unknown", Loads.view(stand).source, "secured")
	var offset := [part(1, "bus"), part(2, "rack", Vector3(1.5, -2.0, 0.0))]
	var release := {"analysis": true, "position_m": [0.0, R + 5.0, 0.0], "velocity_mps": [0.0, -12.0, 0.0]}
	var first := make(offset, release)
	var second := make(offset, release)
	Loads.watch(first)
	for c in [first, second]:
		c.command("secure_on_contact", 1.0)
		c.advance(0.5)
	var impact := Loads.view(first)
	check("path.impact.no_write", first.snapshot() == second.snapshot(), true)
	check("path.impact.measured", not impact.live and impact.measured and impact.secured, true)
	check("path.impact.bend", impact.joints[0].bending_nm > 100.0, true)
	check("path.impact.time", impact.sample_s, first.inspect(2).impact_s, 1e-12)
	var foot: Dictionary = impact.parts[1].channels.ground
	check("path.impact.impulse", Frame.norm(foot.force_n) * impact.dt_s, first.inspect(2).impact_ns, 1e-3)
	var air := make([part(1, "bus"), part(2, "panel", Vector3(2, 0, 0))], {"environment": {"mu": 0.0,
		"rotation_rps": Frame.ZERO}, "position_m": [0.0, R + 100.0, 0.0], "velocity_mps": [0.0, 80.0, 0.0]})
	var expected: float = -0.5 * Craft.O.sample(air.state).rho * 80.0 ** 2
	check("path.drag.step", Loads.watch(air) and air.advance(1.0 / 120.0), true)
	var drag := Loads.view(air)
	_balanced("path.drag", drag)
	check("path.drag.force", drag.channels.aero.force_n[1], expected, 0.002)
	check("path.drag.torque", drag.channels.aero.moment_nm[2], expected * 2 * 1000 / 1100, 0.005)


func _jets() -> void:
	var lib := Library.new()
	var c := Craft.new()
	check("path.jet.build", lib.example("swift") and c.configure(lib.bench.resolved()), true)
	Loads.watch(c)
	c.stage()
	check("path.jet.spool", c.command("throttle", 1.0) and c.advance(0.75), true)
	var data := Loads.view(c)
	_balanced("path.jet", data)
	check("path.jet.thrust", data.channels.jet.force_n[1] > 0.0, true)
	check("path.jet.wheels", Frame.norm(data.channels.ground.force_n) > 0, true)
	check("path.jet.air", Frame.norm(data.channels.aero.force_n) > 0, true)
	var pair: Pair = Pair.demo()
	check("path.rcs.watch", Loads.watch(pair.primary), true)
	check("path.rcs.request", pair.command("thrust", {"right": 1.0, "forward": 0.5}), true)
	check("path.rcs.tick", pair.advance(0.25), true)
	var jets := Loads.view(pair.primary)
	_balanced("path.rcs", jets)
	check("path.rcs.x", jets.channels.rcs.force_n[0] > 0.0, true)
	check("path.rcs.y", jets.channels.rcs.force_n[1] > 0.0, true)
	check("path.rcs.clear", jets.channels.engine.force_n, Frame.ZERO)
	var tug: Craft = Pair.demo(false, {"pitch_deg": 0.0, "yaw_deg": 0.0, "roll_deg": 0.0}).primary
	var queue := Burns.new()
	var node := {"epoch_s": 0.0, "forward_mps": 5.0, "outward_mps": 0.0, "normal_mps": 0.0}
	check("path.burn.enable", Loads.watch(tug) and queue.command(tug, "add", node), true)
	check("path.burn.control", queue.command(tug, "arm") and queue.advance(tug, 0.1), true)
	check("path.burn.pulse", tug.state.burned_kg > 0.0, true)
	check("path.burn.pointing", queue.status, "Turning")
	check("path.burn.paused_valves", Loads.view(tug).channels.rcs.force_n, Frame.ZERO)
	check("path.burn.resume", queue.advance(tug, 0.9), true)
	var bank := Loads.view(tug)
	check("path.burn.rcs", bank.live and bank.channels.rcs.force_n[1] > 0.0, true)


func _split() -> void:
	var c := make([part(1, "bus"), part(2, "rack", Vector3(-2, 0, 0)),
		part(3, "split", Vector3(1.5, -2, 0.25), 2), part(4, "block", Vector3(1, -3, 0.5), 3)],
		{"angular_rps": [0.2, 0.4, -0.25]})
	check("path.cutaway.step", Loads.watch(c) and c.advance(0.753125), true)
	var before := c.state.duplicate(true)
	var kick := [-11.0, 12.0, 17.0]
	var other: Craft = c.detach([3, 4], kick)
	var net := Frame.ZERO
	var spin := Frame.ZERO
	for body in [c, other]:
		var tag := "path.cutaway." + ("left." if body == c else "right.")
		var reading := Loads.view(body)
		var split: Dictionary = reading.separation
		check(tag + "no_fake_force", not reading.available and reading.joints[0].axial_n == null, true)
		check(tag + "instant", split.sample_s, before.elapsed_s)
		check(tag + "pose", split.pose_s, 0.75)
		check(tag + "impulse", split.impulse_ns, Frame.scale(kick, -1.0 if body == c else 1.0))
		check(tag + "bending", split.joints[0].bending_nms > 0.0, true)
		check(tag + "linear", split.residual_ns, 0.0, 1e-10)
		check(tag + "torque", split.residual_nms, 0.0, 1e-10)
		var arm := Frame.add(split.center_m, before.com_m, -1.0)
		var speed := Frame.add(body.state.velocity_mps, before.velocity_mps, -1.0)
		var expected := Frame.add(Frame.cross(before.angular_rps, arm), split.delta_mps)
		check(tag + "dv", Frame.norm(Frame.add(speed, Frame.rotate(before.attitude_q, expected), -1.0)), 0.0, 1e-10)
		var turn := Frame.add(body.state.angular_rps, before.angular_rps, -1.0)
		check(tag + "spin", Frame.norm(Frame.add(turn, split.delta_rps, -1.0)), 0.0, 1e-10)
		net = Frame.add(net, split.impulse_ns)
		spin = Frame.add(spin, Frame.add(split.angular_impulse_nms, Frame.cross(arm, split.impulse_ns)))
	check("path.cutaway.pair", net, Frame.ZERO)
	check("path.cutaway.pair_spin", Frame.norm(spin), 0.0, 1e-10)
