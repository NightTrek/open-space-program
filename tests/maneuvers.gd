extends SceneTree
## End to end through the stock flight assembly and a real guidance queue.
const Craft = preload("res://core/rigid/craft.gd")
const Burns = preload("res://core/maneuvers/queue.gd")
const F = Craft.F
const Wire = preload("res://core/storage/wire.gd")
const R := 1800000.0
const MU := 2.4e13
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected if tolerance == 0.0 else absf(actual - expected) <= tolerance
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "BURNS." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func vehicle(radius := R, phase := 0.0, flywheel := true, fuel := 1.0, lit := true) -> Craft:
	var parts := []
	for pair in [["pod", 0.0], ["carousel", -1.25], ["flask", -2.25], ["wren", -3.60]]:
		if pair[0] == "carousel" and not flywheel:
			continue
		parts.append({"id": parts.size() + 1, "parent": parts.size(), "part_id": pair[0],
			"transform": Transform3D(Basis.IDENTITY, Vector3(0, pair[1], 0)), "fill": fuel})
	var s := sqrt(MU / radius)
	var initial := {"position_m": [0.0, radius * cos(phase), -radius * sin(phase)],
		"velocity_mps": [0.0, -s * sin(phase), -s * cos(phase)],
		"attitude_q": F.spin(F.IDENTITY, [-1.0, 0.0, 0.0], PI / 2 + phase)}
	var craft := Craft.new()
	assert(craft.configure({"name": "Pearl", "parts": parts}, initial), craft.reason)
	if lit:
		craft.stage()
	return craft


func node(epoch: float, forward: float, outward := 0.0, normal := 0.0) -> Dictionary:
	return {"epoch_s": epoch, "forward_mps": forward, "outward_mps": outward, "normal_mps": normal}


func _initialize() -> void:
	schedule()
	analytical()
	controls()
	scalar()
	checkpoints()
	forecast()
	transfer()
	print("DONE ", count)
	quit(1 if failed else 0)


func schedule() -> void:
	check("schedule.last_id", Burns.Schedule.sequence("node-9223372036854775807") == Burns.Schedule.LIMIT, true)
	check("schedule.invalid_id", Burns.Schedule.sequence("node-9223372036854775808"), -1)
	check("schedule.invalid_prefix", Burns.Schedule.sequence("node-+42"), -1)
	check("schedule.invalid_signed", Burns.Schedule.sequence("node--9223372036854775809"), -1)
	var craft := vehicle()
	var q := Burns.new()
	var origin := craft.snapshot()
	check("schedule.add", q.command(craft, "add", node(82.0, 6.0)), true)
	var id: String = q.view(craft).nodes[0].id
	check("schedule.second", q.command(craft, "add", node(30.0, 11.0)), true)
	check("schedule.order", q.view(craft).nodes[1].id, id)
	var change := node(25.0, -3.0, 4.0, 5.0)
	change.id = id
	check("schedule.change", q.command(craft, "edit", change), true)
	check("schedule.sort", q.view(craft).nodes[0].id, id)
	check("schedule.undo", q.command(craft, "undo"), true)
	check("schedule.undo_order", q.view(craft).nodes[1].id, id)
	check("schedule.remove", q.command(craft, "remove", {"id": id}), true)
	var prior := q.snapshot()
	check("schedule.nan", q.command(craft, "add", node(100.0, NAN)), false)
	check("schedule.overflow", q.command(craft, "add", node(1e220, 1.0)), false)
	check("schedule.preserve", q.snapshot() == prior, true)
	var preview := q.estimate(craft, 600.0, 100)
	check("schedule.projection", preview.ok, true)
	check("schedule.radius", preview.orbit.peri_m, 200000.0, 1e-6)
	check("schedule.raise", preview.orbit.apo_m > 215000.0, true)
	check("schedule.clock", preview.nodes[0].time_s, 30.0)
	check("schedule.independent", craft.snapshot() == origin and q.snapshot() == prior, true)


func scalar() -> void:
	var craft := vehicle()
	var q := Burns.new()
	check("scalar.new", q.command(craft, "add", node(20.0, 12.5)), true)
	check("scalar.arm", q.command(craft, "arm"), true)
	check("scalar.run", q.advance(craft, 30.0), true)
	check("scalar.off", q.active(), false)
	check("scalar.target", q.view(craft).history[0].achieved_mps, 12.5, 0.001)
	check("scalar.fuel", craft.state.burned_kg > 0.0, true)


func disk(raw: Variant) -> Dictionary:
	return Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(raw))))


func checkpoints() -> void:
	var craft := vehicle()
	var q := Burns.new()
	var args := {"nodes": [node(5.0, 60.0), node(25.0, 3.0)]}
	check("disk.replace", q.command(craft, "replace", args), true)
	check("disk.arm", q.command(craft, "arm"), true)
	var events := []
	var note := func(kind, at): events.append([kind, at])
	check("disk.start", q.advance(craft, 5.51875, note), true)
	check("disk.running", q.view(craft).progress.used_kg > 0.0, true)
	check("disk.half", craft.state.partial_tick > 0.0, true)
	var before := q.snapshot()
	var result := q.estimate(craft, 0.0)
	var report := q.view(craft)
	var current: Dictionary = report.progress
	var left := F.add(current.target_mps, current.delta_mps, -1.0)
	var expected := Craft.O.elements(craft.state.position_m, F.add(craft.state.velocity_mps, left), craft.state.environment)
	check("disk.estimate_apo", result.orbit.apo_m, expected.apoapsis_m, 1e-6)
	check("disk.estimate_peri", result.orbit.peri_m, expected.periapsis_m, 1e-6)
	var remaining := Burns.G.vector(result.nodes[0].axes, result.nodes[0])
	check("disk.estimate_vector", F.norm(F.add(remaining, left, -1.0)), 0.0, 1e-9)
	check("disk.estimate_cost", result.fuel_kg, Burns.Drive.cost(craft.state.mass_kg, current.left_mps, report.exhaust_mps), 1e-9)
	check("disk.estimate_unmodified", q.snapshot() == before, true)
	var local := Burns.Estimate.predict(craft, report.nodes, 0.0, 160, null, current)
	check("disk.draft_residual", local == result, true)
	var unrelated := current.duplicate(true)
	unrelated.id = "node-999"
	var raw := Burns.Estimate.predict(craft, report.nodes, 0.0, 160, null)
	check("disk.draft_unrelated", Burns.Estimate.predict(craft, report.nodes, 0.0, 160, null, unrelated) == raw, true)
	check("disk.draft_corrupt", Burns.Estimate.predict(craft, report.nodes, 0.0, 160, null, {"id": 5}).ok, false)
	var other := vehicle()
	check("disk.craft", other.restore(disk(craft.snapshot())), true)
	var after := Burns.new()
	check("disk.restore", after.restore(disk(before), other), true)
	check("disk.same", after.snapshot() == before, true)
	check("disk.overwrite", after.command(other, "clear"), false)
	check("disk.immutable", after.snapshot() == before, true)
	var revision := before.nodes[1].duplicate() as Dictionary
	revision.normal_mps = 3.5
	check("disk.future", after.command(other, "edit", revision), true)
	check("disk.running_preserved", after.active() and after.snapshot().run == before.run, true)
	check("disk.future_fork", Burns.new().restore(disk(after.snapshot()), other), true)
	check("disk.unchange", after.command(other, "undo"), true)
	check("disk.no_refire", after.snapshot() == before, true)
	check("disk.past", after.command(other, "remove", {"id": before.nodes[0].id}), false)
	for fault in ["epoch", "units", "identity", "clock", "payment", "pointer", "basis", "anchor", "ledger"]:
		var corrupt := before.duplicate(true)
		match fault:
			"epoch": corrupt.nodes[0].epoch_s = -1.0
			"units": corrupt.nodes[0].normal_mps = NAN
			"identity": corrupt.nodes[0].id = corrupt.nodes[1].id
			"clock": corrupt.run.tick += 1
			"payment": corrupt.run.used_kg = 1e99
			"pointer": corrupt.run.next_tick = 0
			"basis": corrupt.run.goal = [1.0, 2.0]
			"anchor": corrupt.run.reference.q = {}
			"ledger": corrupt.history.append(null)
		check("disk.reject_" + fault, after.restore(corrupt, other), false)
		check("disk.preserve_" + fault, after.snapshot() == before, true)
	var emitted := []
	var observe := func(kind, at): emitted.append([kind, at])
	check("disk.finish", q.advance(craft, 30.0, note), true)
	for dt in [0.125, 0.25, 0.625, 2.75, 4.25, 13.0, 9.0]:
		check("disk.step_" + str(dt), after.advance(other, dt, observe), true)
	check("disk.complete", q.view(craft).history.size(), 2)
	check("disk.trace", events.slice(1) == emitted, true)
	check("disk.replay", after.snapshot() == q.snapshot(), true)
	check("disk.physical", other.snapshot() == craft.snapshot(), true)
	check("disk.closed", after.restore(disk(q.snapshot()), craft), true)


func forecast() -> void:
	var c := vehicle()
	var neighbor := vehicle(R + 8000, 0.02)
	var q := Burns.new()
	var args := node(55.0, 7.0, 9.0, -4.0)
	check("forecast.intent", q.command(c, "add", args), true)
	var origin := [c.snapshot(), neighbor.snapshot(), q.snapshot()]
	var geometric := q.estimate(c, 140.0, 50, neighbor)
	check("forecast.closest", geometric.ok and not geometric.closest.is_empty(), true)
	check("forecast.cancel", q.preview(c, 140.0, 50, neighbor, func(): return true).ok, false)
	var predicted := q.preview(c, 140.0, 50, neighbor)
	check("forecast.ready", predicted.ok, true)
	check("forecast.no_mutation", [c.snapshot(), neighbor.snapshot(), q.snapshot()] == origin, true)
	check("forecast.samples", predicted.points.size() >= 51, true)
	check("forecast.sample_alignment", predicted.points.size(), predicted.companion.size())
	check("forecast.report", predicted.fuel_kg > 0.0, true)
	check("forecast.encounter", predicted.closest.distance_m > 0.0, true)
	check("forecast.axes", predicted.nodes[0].axes.keys(), ["forward", "outward", "normal"])
	check("forecast.arm", q.command(c, "arm"), true)
	check("forecast.fly", q.advance(c, 140.0), true)
	check("forecast.target", neighbor.advance(140.0), true)
	check("forecast.physical", predicted.points.back().position_m, c.state.position_m)
	check("forecast.velocity", predicted.points.back().velocity_mps, c.state.velocity_mps)
	check("forecast.fuel", predicted.fuel_kg, c.state.burned_kg)
	check("forecast.companion", predicted.companion.back().position_m, neighbor.state.position_m)
	check("forecast.tilt", c.state.inclination_deg > 0.03, true)
	check("forecast.energy", predicted.orbit.apo_m, c.state.apoapsis_m)


func transfer() -> void:
	var c := vehicle()
	var neighbor := vehicle(R + 8000, 0.002)
	var q := Burns.new()
	var snapshot := [c.snapshot(), neighbor.snapshot(), q.snapshot()]
	check("link.bad_craft", q.rendezvous(c, c, 60.0, 610.0).ok, false)
	check("link.bad_time", q.rendezvous(c, neighbor, 60.0, -22.0).ok, false)
	check("link.stop", q.rendezvous(c, neighbor, 60.0, 610.0, func(): return true).ok, false)
	var link := q.rendezvous(c, neighbor, 60.0, 610.0)
	check("link.solve", link.ok, true)
	check("link.independent", [c.snapshot(), neighbor.snapshot(), q.snapshot()] == snapshot, true)
	if not link.ok:
		print(link.reason)
		return
	check("link.accept", q.command(c, "replace", {"nodes": link.nodes}), true)
	check("link.arm", q.command(c, "arm"), true)
	check("link.execute", q.advance(c, link.epoch_s + 0.5), true)
	check("link.coast", neighbor.advance(link.epoch_s + 0.5), true)
	check("link.complete", q.active(), false)
	check("link.two", q.view(c).history.size(), 2)
	check("link.mass", c.state.burned_kg, link.fuel_kg, 1e-8)
	check("link.distance", F.norm(F.add(c.state.position_m, neighbor.state.position_m, -1.0)), 0.0, 5.0)
	check("link.rate", F.norm(F.add(c.state.velocity_mps, neighbor.state.velocity_mps, -1.0)), 0.0, 0.02)


func analytical() -> void:
	var c := vehicle()
	var s := c.state
	var frame := Burns.G.axes(s.position_m, s.velocity_mps)
	check("axes.forward", frame.forward, [0.0, 0.0, -1.0])
	check("axes.outward", frame.outward, [0.0, 1.0, 0.0])
	check("axes.normal", frame.normal, [-1.0, 0.0, 0.0])
	var vector := [1.0, 2.0, 3.0]
	check("axes.invert", Burns.G.vector(frame, Burns.G.terms(frame, 0, vector)), vector)
	for fraction in [0.01, 0.12, 0.33, 0.499, 0.5, 0.501, 0.60, 0.68, 0.85, 0.99]:
		var dt: float = fraction * s.period_s
		var p := [0.0, R * cos(TAU * fraction), -R * sin(TAU * fraction)]
		var v := [0.0, -sqrt(MU / R) * sin(TAU * fraction), -sqrt(MU / R) * cos(TAU * fraction)]
		var passage := Burns.Rendezvous.Lambert.solve(s.position_m, s.velocity_mps, p, dt, MU)
		check("lambert.depart_" + str(fraction), F.norm(F.add(passage.launch, s.velocity_mps, -1.0)), 0.0, 1e-6)
		check("lambert.arrive_" + str(fraction), F.norm(F.add(passage.arrival, v, -1.0)), 0.0, 1e-6)
	var one := []
	var two := []
	for at in [0.0, 10.0]:
		one.append(Burns.G.sample(F.ZERO, F.ZERO, at, 0.0))
		two.append(Burns.G.sample([at - 3.75, 4.0, 0.0], [1.0, 0.0, 0.0], at, 0.0))
	var meet := Burns.Estimate.Encounter.closest(one, two)
	check("closest.time", meet.time_s, 3.75, 1e-10)
	check("closest.speed", meet.speed_mps, 1.0, 1e-10)
	check("closest.range", meet.distance_m, 4.0, 1e-10)
	# A curved relative track has an interior minimum between the samples.
	two.clear()
	for at in [0.0, 10.0]:
		two.append(Burns.G.sample([(at - 1.5) ** 2 + 2.0, 0.0, 0.0], [2.0 * at - 3.0, 0.0, 0.0], at, 0.0))
	meet = Burns.Estimate.Encounter.closest(one, two)
	check("closest.curve", meet.time_s, 1.5, 1e-10)
	check("closest.turn", meet.speed_mps, 0.0, 1e-10)
	check("closest.curved_range", meet.distance_m, 2.0, 1e-10)


func controls() -> void:
	var c := vehicle()
	var q := Burns.new()
	var initial := q.view(c)
	check("budget.thrust", initial.thrust_n, 39000.0)
	check("budget.stock", initial.usable_kg, 1800.0)
	check("budget.ideal", initial.available_mps, 3650.0 * log(c.state.mass_kg / (c.state.mass_kg - 1800.0)), 1e-10)
	check("budget.torque", initial.wheel_nm, 84.6)
	var manual := vehicle(R, 0.0, false)
	check("budget.no_wheels", q.view(manual).wheel_nm, 0.0)
	var dry := vehicle(R, 0.0, true, 0.0)
	check("budget.empty", q.view(dry).available_mps, 0.0)
	var cold := vehicle(R, 0.0, true, 1.0, false)
	check("budget.isolated", q.view(cold).usable_kg, 0.0)
	check("draft.zero_arm", q.command(c, "arm"), false)
	check("draft.invalid_clock", q.command(c, "add", node(-4.0, 50.0)), false)
	check("draft.first", q.command(c, "add", node(500.0, 30.0)), true)
	check("draft.lock", q.command(c, "arm"), true)
	check("draft.long_coast", q.advance(c, 445.25), true)
	check("draft.unspent", c.state.burned_kg, 0.0)
	var packet := q.snapshot()
	check("draft.fork", Burns.new().restore(disk(packet), c), true)
	check("draft.craft_stamp", Burns.new().restore(disk(packet), manual), false)
	check("draft.revise", q.command(c, "edit", {"id": packet.nodes[0].id, "epoch_s": 450.0,
		"forward_mps": 240.0, "outward_mps": 0.0, "normal_mps": 0.0}), true)
	check("draft.disarmed", q.active(), false)
	check("draft.rollback", q.command(c, "undo"), true)
	check("draft.epoch", q.view(c).nodes[0].epoch_s, 500.0)
	check("draft.clear", q.command(c, "clear"), true)
	check("draft.restore", q.command(c, "undo"), true)
	check("draft.corrupt", q.command(c, "replace", {"nodes": [node(600.0, 4.0), {"epoch_s": 800.0}]}), false)
	check("draft.preserve", q.view(c).nodes, packet.nodes)
	check("draft.negative_step", q.advance(c, -1.0), false)
	check("takeover.arm", q.command(c, "arm"), true)
	check("takeover.start", q.advance(c, 55.225), true)
	var spent: float = c.state.burned_kg
	check("takeover.paid", spent > 0.0, true)
	check("takeover.interrupt", q.command(c, "cancel"), true)
	check("takeover.neutral", c.state.thrust_n, 0.0)
	check("takeover.past", q.view(c).history[0].outcome, "Interrupted")
	check("takeover.permanent", q.command(c, "undo"), false)
	check("takeover.coast", q.advance(c, 1.5), true)
	check("takeover.no_reset", c.state.burned_kg, spent)
	check("takeover.read", Burns.new().restore(disk(q.snapshot()), c), true)
	var limited := Burns.new()
	check("dry.intent", limited.command(dry, "add", node(0.0, 12.0)), true)
	check("dry.arm", limited.command(dry, "arm"), true)
	check("dry.attempt", limited.advance(dry, 2.0), true)
	check("dry.feedback", limited.status, "No usable thrust")
	check("dry.uncharged", dry.state.burned_kg, 0.0)
	check("dry.keep_draft", limited.view(dry).nodes.size(), 1)
	var powered := Burns.new()
	check("no_wheels.intent", powered.command(manual, "add", node(30.0, 6.0, 3.0, 1.0)), true)
	check("no_wheels.arm", powered.command(manual, "arm"), true)
	check("no_wheels.run", powered.advance(manual, 55.0), true)
	check("no_wheels.complete", powered.status, "Maneuver complete")
	var result: Dictionary = powered.view(manual).history.front()
	check("no_wheels.vector", result.left_mps, 0.0, 0.0001)
	check("no_wheels.turn_cost", result.spent_mps > result.goal_mps, true)
	check("no_wheels.measured", result.used_kg, manual.state.burned_kg, 1e-9)
	check("no_wheels.braking", F.norm(manual.state.angular_rps) < 0.0005, true)
