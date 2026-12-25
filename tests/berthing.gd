extends SceneTree
## Controlled approach, contact, joined coast and release through real hardware.
const Pair = preload("res://core/berthing/pair.gd")
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const Wire = preload("res://core/storage/wire.gd")
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected if tolerance == 0.0 else absf(actual - expected) <= tolerance
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "BERTH." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func _initialize() -> void:
	var pair = Pair.demo()
	check("start.bound", pair != null, true)
	if pair:
		var sample: Dictionary = pair.view()
		check("start.gap", sample.gap_m, 40.0, 1e-8)
		check("start.right", sample.right_m, 1.6, 1e-8)
		check("start.up", sample.up_m, -0.8, 1e-8)
		check("start.alignment", sample.alignment_deg > 0.0, true)
		check("start.ready", sample.jet_count, 8)
		check("start.guard", sample.capture_m, 1.25 * 0.065, 1e-9)
	_manual()
	_channels()
	_timing()
	_absolute_ticks()
	_workshop()
	_live_flights()
	_phase_alignment()
	_prescribed()
	_conservation()
	_collisions()
	_orbit()
	_air_entry()
	print("DONE ", count)
	quit(1 if failed else 0)


func _flat(options := {}) -> Dictionary:
	var out := {"mu": 0.0, "gap_m": 2.0, "right_m": 0.0, "up_m": 0.0, "pitch_deg": 0.0,
		"roll_deg": 0.0, "yaw_deg": 0.0, "right_mps": 0.0, "up_mps": 0.0, "closure_mps": 0.0}
	out.merge(options, true)
	return out


func _workshop() -> void:
	var tug := Pair.Kit.blueprint(true)
	var berth := Pair.Kit.blueprint(false)
	var clean := [tug.snapshot(), berth.snapshot()]
	var report := Pair.fittings(tug.snapshot())
	check("bay.open", report.ok, true)
	check("bay.installed", report.installed_jets, 8)
	check("bay.stowed", report.jet_count, 0)
	check("bay.loaded", report.loaded_kg, 283.0)
	check("bay.ports", Pair.fittings(berth.snapshot()).ports.size(), 2)
	var p := Pair.new()
	check("bay.orbit", p.prepare(tug.snapshot(), berth.resolved(), 2, 6, {
		"altitude_m": 290000.0, "phase_rad": 1.37, "inclination_deg": 27.0, "gap_m": 12.5}), true)
	check("bay.altitude", p.target.state.altitude_m, 290000.0, 1e-8)
	check("bay.inclination", p.target.state.inclination_deg, 27.0, 1e-7)
	var v := p.view()
	check("bay.separation", v.gap_m, 12.5, 1e-8)
	check("bay.rear", v.b.side, "bottom")
	check("bay.rear_id", v.b.id, 6)
	check("bay.hardware", v.jet_count, 8)
	check("bay.cost", p.primary.state.burned_kg, 0.0)
	check("bay.plans", clean == [tug.snapshot(), berth.snapshot()], true)
	var active := Pair.capabilities(p.primary, 2)
	check("bay.surge", active.authority_n.forward, 640.0, 0.0001)
	check("bay.control", active.wheel_nm, 99.1, 0.00001)
	var before := p.snapshot()
	check("bay.occupied", p.prepare(tug.snapshot(), berth.snapshot(), 999, 2), false)
	check("bay.no_replace", p.snapshot() == before, true)
	check("bay.airframe", p.prepare({}, berth.snapshot()), false)
	check("bay.invalid_no_replace", p.snapshot() == before, true)
	check("bay.self", p.bind(p.primary, p.primary), false)
	check("bay.bad_port", p.bind(p.primary, p.target, 2, 1), false)
	check("bay.no_rebind", p.snapshot() == before, true)
	check("bay.guide", p.command("guide"), true)
	check("bay.join", p.advance_to(25.0), true)
	check("bay.reached", p.view().locked, true)
	check("bay.age", p.primary.state.elapsed_s, 25.0)
	check("bay.cannot_rewind", p.advance_to(12.0), false)


func _channels() -> void:
	var tug := Pair.Kit.Plan.new()
	check("feed.bus", tug.place("foothold"), true)
	check("feed.haven", tug.place("haven_125", 1, "top"), true)
	check("feed.isolate", tug.place("split_160", 1, "bottom", {"stage": 4}), true)
	check("feed.motor", tug.place("darter", 3, "bottom", {"stage": 4}), true)
	check("feed.unlit", tug.place("wren", 3, "starboard"), true)
	var p := Pair.new()
	check("feed.launch", p.prepare(tug.snapshot(), Pair.Kit.blueprint(false).snapshot(), 0, 0, _flat()), true)
	var report := Pair.capabilities(p.primary)
	check("feed.actual", report.loaded_kg, 283.0)
	check("feed.inaccessible", report.fuel_kg, 0.0)
	check("feed.notice", not report.notices.is_empty(), true)
	check("feed.only_rcs", p.primary.state.parts[3].lit and not p.primary.state.parts[4].lit, true)
	check("feed.collar", p.primary.state.parts[2].released, false)
	check("feed.command", p.command("thrust", {"forward": 1.0}), true)
	check("feed.simulate", p.advance(0.125), true)
	check("feed.no_borrowing", p.primary.state.fuel_kg, 283.0)
	check("feed.no_unpaid_impulse", p.primary.state.impulse_ns, 0.0)
	p = Pair.demo(false, _flat({"fill": 0.01 / 283.0}))
	check("drain.command", p.command("thrust", {"forward": 1.0}), true)
	check("drain.simulate", p.advance(0.5), true)
	check("drain.empty", p.primary.state.fuel_kg, 0.0)
	check("drain.burned", p.view().used_kg, 0.01, 1e-10)
	check("drain.impulse", p.primary.state.impulse_ns, 22.0, 1e-6)
	check("drain.coast", p.advance(0.25), true)
	check("drain.no_overdraft", p.primary.state.impulse_ns, 22.0, 1e-6)


func _timing() -> void:
	for hz in [60, 120, 240]:
		var tag := "sweep." + str(hz)
		var p: Pair = Pair.demo(false, _flat({"gap_m": 0.037, "closure_mps": 240.0,
			"hz": hz, "tune": {"restitution": 0.36}}))
		check(tag + ".hit", p.advance(0.125), true)
		var v := p.view()
		check(tag + ".overspeed", v.status, "Rebounded")
		check(tag + ".restitution", v.closure_mps, -86.4, 1e-6)
		var solved: float = floorf(0.125 * hz) / hz
		check(tag + ".correction", v.gap_m, 86.4 * (solved - 0.037 / 240.0), 1e-7)
		check(tag + ".fraction", p.primary.state.partial_tick, fposmod(0.125 * hz, 1.0))
		check(tag + ".continue", p.advance(0.025), true)
		check(tag + ".shared", p.view().gap_m, 86.4 * (0.15 - 0.037 / 240.0), 1e-7)
		check(tag + ".single_contact", v.events.size(), 1)
	var glancing: Pair = Pair.demo(false, _flat({"gap_m": 0.807, "closure_mps": 2.0,
		"right_m": 0.2, "right_mps": 0.8, "up_mps": -0.5}))
	var origin: Array = glancing.target.state.position_m
	var start := _budget(glancing, origin)
	check("glance.run", glancing.advance(0.45), true)
	check("glance.reaction", glancing.view().status, "Rebounded")
	_balance("glance", start, _budget(glancing, origin))


func _absolute_ticks() -> void:
	# Subtracting a previous age, then scaling back to ticks, can
	# round across either side of the final integer boundary.
	for interval in [[0.2, 983045], [0.028125, 983044]]:
		var tag := "clock." + str(interval[1])
		var end: float = interval[1] / 120.0
		var p := Pair.demo(false, _flat({"gap_m": 0.00025, "closure_mps": 0.07})) as Pair
		var control := Pair.new()
		check(tag + ".start", control.restore(p.snapshot()), true)
		check(tag + ".ahead", control.advance_to(end), true)
		check(tag + ".first", p.advance_to(interval[0]), true)
		check(tag + ".attached", p.view().locked, true)
		check(tag + ".finish", p.advance_to(end), true)
		check(tag + ".tick", p.primary.state.tick, control.primary.state.tick)
		check(tag + ".receiver", p.target.state.tick, control.target.state.tick)
		check(tag + ".identical", p.snapshot() == control.snapshot(), true)


func _live_flights() -> void:
	var ships: Pair = Pair.demo(false, _flat({"activate": false}))
	var a := ships.primary
	var b := ships.target
	check("live.age_a", a.advance(0.125), true)
	check("live.age_b", b.advance(0.8375), true)
	var originals := [a.snapshot(), b.snapshot()]
	var p := Pair.new()
	check("live.attach", p.bind(a, b), true)
	check("live.untouched", [a.snapshot(), b.snapshot()] == originals, true)
	check("live.unlit", p.view().jet_count, 0)
	check("live.enable", p.command("activate"), true)
	check("live.power", p.view().jet_count, 8)
	check("live.swap", p.command("ports", {"primary_port": 2, "target_port": 6}), true)
	check("live.rear", p.view().b.side, "bottom")
	check("live.restore_front", p.command("ports", {"primary_port": 2, "target_port": 2}), true)
	check("live.guide", p.command("guide"), true)
	check("live.approach", p.advance_to(0.4375), true)
	check("live.elapsed_a", a.state.elapsed_s, 0.4375)
	check("live.elapsed_b", b.state.elapsed_s, 1.15, 1e-9)
	var saved := p.snapshot()
	for args in [["turn", {}], ["thrust", {"drift": 1.0}], ["ports", {"primary_port": 3, "target_port": 2}],
		["hold", {"gap_m": NAN}], ["retreat", {"hold": 1.0}], ["guide", {"bad": 1.0}], ["release", {}]]:
		check("live.refused." + args[0], p.command(args[0], args[1]), false)
		check("live.uninterrupted." + args[0], saved == p.snapshot(), true)
	var detached := p.view()
	detached.controls.right = 0.5
	detached.events.clear()
	detached.a.position_m[0] += 12.0
	check("live.detached", saved == p.snapshot(), true)
	var metadata := p.snapshot(false)
	check("live.by_reference", not metadata.has("primary") and not metadata.has("target"), true)
	var host := Pair.new()
	check("live.missing", host.restore(metadata), false)
	check("live.mismatch", host.restore(metadata, b, a), false)
	check("live.resume", host.restore(metadata, a, b), true)
	check("live.ownership", host.primary == a and host.target == b, true)
	check("live.finish", host.advance_to(18.875), true)
	check("live.latch", host.view().locked, true)
	check("live.advanced_a", a.state.elapsed_s, 18.875)
	check("live.advanced_b", b.state.elapsed_s, 19.5875, 1e-9)
	var lock := host.snapshot(false)
	check("live.stale", host.restore(metadata, a, b), false)
	check("live.preserved", host.snapshot(false) == lock, true)
	check("live.reconnect", p.restore(lock, a, b), true)
	check("live.coast", p.advance_to(49.625), true)
	check("live.equal_age", b.state.elapsed_s, 50.3375, 1e-9)
	_reject(p)


func _reject(p: Pair) -> void:
	var source := p.snapshot()
	for field in ["schema", "pilot", "clock", "stale", "fitting", "mass", "contact", "torque", "marker", "timeline",
		"frequency", "settings", "impulse", "cost", "mode", "valve", "active", "clock_b", "geometry", "velocity",
		"tensor", "epoch", "dimension", "momentum", "rotation", "amount", "turn", "next", "missing"]:
		var bad := p.snapshot()
		var session: Dictionary = bad.program
		var j: Dictionary = session.joint
		match field:
			"schema": bad.schema = "v999"
			"pilot": bad.prescribed = true
			"clock": bad.clock_offset_s += 10.0
			"stale": bad.b.partial_tick += 0.01
			"fitting": bad.a.fitting.id = 1
			"mass": bad.primary.parts[0].fuel_kg += 1.0
			"contact": bad.target.parts[1].p_m[0] += 5.0
			"torque": session.controls.yaw = 0.1
			"marker": session.events.back().kind = "Released"
			"timeline": session.events[0].time_s += 100.0
			"frequency": bad.tune.controller_hz = 0.0
			"settings": bad.tune.restitution = 1.4
			"impulse": session.impulse_ns = NAN
			"cost": session.initial_kg = 1e6
			"mode": session.mode = "manual"
			"valve": session.demand.valves["478"] = 0.5
			"active": session.demand.turn[2] = 0.5
			"clock_b": j.target_phase += 0.1
			"geometry": j.first.r[1] += 0.01
			"velocity": j.v[0] += 0.2
			"tensor": j.mass.tensor[2] += 0.01
			"epoch": j.epoch += 2
			"dimension": j.w = [1.0, 0.0]
			"momentum": j.wheels[0] += 0.1
			"rotation": j.q[0] += 0.1
			"amount": j.lost_j += 100.0
			"turn": j.turn_tick += 100000000
			"next": session.next_tick = 0
			"missing": bad.erase("primary")
		check("reject." + field, p.restore(bad), false)
		check("reject.keep_" + field, p.snapshot() == source, true)


func _prescribed() -> void:
	var source: Pair = Pair.demo()
	var orbit := source.target.snapshot()
	var p := Pair.new()
	check("reference.prepare", p.bind(source.primary, source.target, 2, 2, {"prescribed": true}), true)
	check("reference.separate", p.target != source.target, true)
	check("reference.guide", p.command("guide"), true)
	check("reference.flight", p.advance(35.25), true)
	check("reference.joined", p.view().locked, true)
	check("reference.ledger", source.target.snapshot() == orbit, true)
	check("reference.restore", p.restore(p.snapshot()), true)
	check("reference.long", p.advance(3130.0), true)
	var natural := Craft.new()
	check("reference.source", natural.restore(orbit), true)
	check("reference.kepler", natural.advance(3165.25), true)
	check("reference.position", F.norm(F.add(natural.state.position_m, p.target.state.position_m, -1.0)), 0.0, 1e-6)
	check("reference.velocity", F.norm(F.add(natural.state.velocity_mps, p.target.state.velocity_mps, -1.0)), 0.0, 1e-9)
	var before := p.target.snapshot()
	check("reference.unlock", p.command("release"), true)
	check("reference.untouched", p.target.snapshot() == before and source.target.snapshot() == orbit, true)


func _phase_alignment() -> void:
	var p: Pair = Pair.demo(false, {"right_m": 0.0, "up_m": 0.0, "pitch_deg": 0.0, "roll_deg": 0.0,
		"yaw_deg": 0.0, "closure_mps": 0.12, "right_mps": 0.0, "up_mps": 0.0, "gap_m": 0.031})
	var hz: float = p.primary.state.hz
	check("phase.delay", p.target.advance(0.5 / hz), true)
	check("phase.link", p.bind(p.primary, p.target), true)
	var distance: float = p.view().gap_m
	check("phase.first", p.advance(0.75 / hz), true)
	check("phase.no_jump", p.view().gap_m, distance, 1e-8)
	check("phase.capture", p.advance_to(1.0), true)
	check("phase.locked", p.view().locked, true)
	var gap: float = p.view().gap_m
	check("phase.slice", p.advance(0.75 / hz), true)
	check("phase.no_shear", p.view().gap_m, gap, 1e-8)
	check("phase.stored", p.restore(p.snapshot()), true)
	check("phase.timestamp", p.target.state.elapsed_s - p.primary.state.elapsed_s, 0.5 / hz, 1e-12)
	check("phase.whole", p.advance_to(2.0), true)
	check("phase.restored_geometry", p.view().gap_m, gap, 1e-8)


func _budget(pair: Pair, origin: Array) -> Dictionary:
	var momentum := F.ZERO
	var angular := F.ZERO
	var energy := 0.0
	for craft in [pair.primary, pair.target]:
		var s: Dictionary = craft.state
		var h := F.apply(s.inertia_kg_m2, s.angular_rps)
		var p := F.scale(s.velocity_mps, s.mass_kg)
		momentum = F.add(momentum, p)
		angular = F.add(angular, F.cross(F.add(s.position_m, origin, -1.0), p))
		angular = F.add(angular, F.rotate(s.attitude_q, F.add(h, s.wheel_nms)))
		energy += 0.5 * (F.dot(s.velocity_mps, p) + F.dot(s.angular_rps, h))
	return {"linear": momentum, "angular": angular, "kinetic": energy}


func _balance(tag: String, a: Dictionary, b: Dictionary) -> void:
	check(tag + ".linear", F.norm(F.add(a.linear, b.linear, -1.0)), 0.0, 1e-7)
	check(tag + ".angular", F.norm(F.add(a.angular, b.angular, -1.0)), 0.0, 1e-5)


func _manual() -> void:
	var p: Pair = Pair.demo(false, _flat())
	var s := p.primary.state
	var mass: float = s.mass_kg
	var fuel: float = s.fuel_kg
	var before := p.snapshot()
	check("jet.invalid", p.command("thrust", {"right": INF}), false)
	check("jet.invalid_axis", p.command("turn", {"forward": 0.2}), false)
	check("jet.no_move", p.snapshot() == before, true)
	check("jet.gas", p.command("thrust", {"forward": 1.0}), true)
	check("jet.fire", p.advance(0.5), true)
	# Two staged 320 N Minnow nozzles, vacuum exhaust 2200 m/s, tau 21 ms.
	var expected := 640.0 * (0.5 - 0.021 * (1.0 - exp(-0.5 / 0.021)))
	check("jet.impulse", s.impulse_ns, expected, 1e-7)
	check("jet.mass", mass - s.mass_kg, expected / 2200.0, 1e-8)
	check("jet.tank", fuel - s.fuel_kg, expected / 2200.0, 1e-8)
	check("jet.delta_v", -s.velocity_mps[2], 2200.0 * log(mass / s.mass_kg), 1e-8)
	check("jet.idle_other", p.target.state.burned_kg, 0.0)
	check("jet.retard", p.command("brake"), true)
	check("jet.assist", p.advance(1.0), true)
	check("jet.slowing", p.view().closure_mps < 0.1, true)
	check("jet.override", p.command("thrust", {"up": 0.7, "right": -0.5}), true)
	check("jet.pilot", p.view().mode, "manual")
	check("jet.drift", p.advance(0.25), true)
	check("jet.up", p.view().up_mps > 0.0, true)
	check("jet.left", p.view().right_mps < 0.0, true)
	p = Pair.demo(false, _flat())
	var origin: Array = p.primary.state.position_m
	var zero := _budget(p, origin)
	check("wheel.input", p.command("turn", {"pitch": 0.5}), true)
	check("wheel.powered", p.advance(0.25), true)
	check("wheel.storage", p.primary.state.wheel_nms[0], -0.25 * 0.5 * 99.1, 1e-8)
	check("wheel.positive", p.primary.state.angular_rps[0] > 0.0, true)
	check("wheel.dry", p.view().used_kg, 0.0)
	_balance("wheel", zero, _budget(p, origin))
	p = Pair.demo(false, _flat({"fill": 0.0, "closure_mps": 0.1}))
	check("dry.no_estimate", p.view().brake_distance_m == null, true)
	check("dry.no_authority", p.view().braking_mps2, 0.0)
	check("dry.valve", p.command("thrust", {"forward": 1.0}), true)
	check("dry.advance", p.advance(0.25), true)
	check("dry.inertia", p.view().closure_mps, 0.1, 1e-9)
	check("dry.no_impulse", p.primary.state.impulse_ns, 0.0)


func _conservation() -> void:
	for side in [0.0, 0.025]:
		var tag := "axial" if side == 0.0 else "offset"
		var p: Pair = Pair.demo(false, _flat({"gap_m": 0.033, "closure_mps": 0.12, "right_m": side}))
		var origin: Array = p.target.state.position_m
		var start := _budget(p, origin)
		var ma: float = p.primary.state.mass_kg
		var mb: float = p.target.state.mass_kg
		var mu := ma * mb / (ma + mb)
		var observed := []
		check(tag + ".capture", p.advance(0.325, func(kind, at): observed.append([kind, at])), true)
		var after := p.view()
		check(tag + ".joined", after.locked, true)
		check(tag + ".event", observed.size(), 1)
		check(tag + ".quiet", after.closure_mps, 0.0, 1e-9)
		check(tag + ".continuous", after.right_m, side, 1e-8)
		check(tag + ".compression", absf(after.gap_m) <= 0.12 / 120.0 + 1e-9, true)
		var joined := _budget(p, origin)
		_balance(tag + ".latch", start, joined)
		check(tag + ".heat", after.dissipated_j, start.kinetic - joined.kinetic, 1e-8)
		if side == 0.0:
			check("axial.loss", after.dissipated_j, 0.5 * mu * 0.12 * 0.12, 1e-8)
			check("axial.impulse", after.impulse_ns, mu * 0.12, 1e-8)
		else:
			check("offset.rotation", F.norm(p.primary.state.angular_rps) > 0.00001, true)
		check(tag + ".coast", p.advance(90.0), true)
		check(tag + ".geometry", p.view().right_m, side, 1e-8)
		var held := _budget(p, origin)
		_balance(tag + ".coast", joined, held)
		check(tag + ".undock", p.command("release"), true)
		var release := _budget(p, origin)
		_balance(tag + ".release", held, release)
		check(tag + ".spring", release.kinetic - held.kinetic, 8.0, 1e-7)
		check(tag + ".depart", p.view().closure_mps < 0.0, true)
		check(tag + ".no_extra", p.command("release"), false)
		check(tag + ".passive", p.view().used_kg, 0.0)


func _collisions() -> void:
	for offset in [0.0, 0.4, 1.8]:
		var tag := "fast." + str(offset)
		var p: Pair = Pair.demo(false, _flat({"gap_m": 0.807, "closure_mps": 2.0, "right_m": offset}))
		var origin: Array = p.target.state.position_m
		var start := _budget(p, origin)
		check(tag + ".run", p.advance(1.0), true)
		var after := p.view()
		check(tag + ".unlinked", after.locked, false)
		check(tag + ".outcome", after.status, "Missed" if offset > 1.25 else "Rebounded")
		var end := _budget(p, origin)
		_balance(tag + ".impact", start, end)
		check(tag + ".absorb", after.dissipated_j, start.kinetic - end.kinetic, 1e-5)
		if offset == 0.0:
			check("fast.response", after.closure_mps, -0.44, 1e-8)
			check("fast.exit", after.gap_m, 0.44 * (1.0 - 0.807 / 2.0), 1e-8)
		elif offset > 1.25:
			check("wide.no_contact", after.impulse_ns, 0.0)
			check("wide.overshoot", after.gap_m, -1.193, 1e-8)
		else:
			check("edge.spin", F.norm(p.primary.state.angular_rps) > 0.0, true)
			continue
		check(tag + ".retry", p.command("guide"), true)
		check(tag + ".again", p.advance(50.0), true)
		check(tag + ".locked", p.view().locked, true)
		check(tag + ".cost", p.view().used_kg > 0.0, true)


func _orbit() -> void:
	var p: Pair = Pair.demo()
	check("demo.guide", p.command("guide"), true)
	check("demo.partial", p.advance(3.015625), true)
	var restored := Pair.new()
	var disk: Variant = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(p.snapshot()))))
	check("demo.read", restored.restore(disk), true)
	check("demo.lossless", restored.snapshot() == p.snapshot(), true)
	var consumed := 0.0
	for dt in [0.0003, 0.0117171, 0.0433615, 0.02562369, 0.30128, 0.849999, 0.000000001, 3.54, 4.9956, 1.623]:
		check("demo.step." + str(dt), restored.advance(dt), true)
		consumed += dt
	check("demo.last", restored.advance(12.0 - consumed), true)
	check("demo.jump", p.advance(12.0), true)
	check("demo.exact", restored.snapshot() == p.snapshot(), true)
	var v := p.view()
	check("demo.locked", v.locked, true)
	check("demo.lateral", v.lateral_m, 0.0, 0.0001)
	check("demo.angle", v.alignment_deg, 0.0, 0.001)
	check("demo.paid", v.used_kg > 0.0 and v.used_kg < 4.0, true)
	check("demo.budget", 283.0 - v.fuel_kg, v.used_kg, 1e-8)
	check("demo.elapsed", v.elapsed_s, 15.015625)
	check("demo.rebind", restored.restore(p.snapshot()), true)
	check("demo.coast", p.advance(3130.0), true)
	check("demo.follow", restored.advance(624.125), true)
	check("demo.split_coast", restored.advance(2505.875), true)
	check("demo.same_orbit", p.snapshot() == restored.snapshot(), true)
	check("demo.geometry", p.view().gap_m, v.gap_m, 1e-8)
	check("demo.keep_mass", p.view().fuel_kg, v.fuel_kg)
	check("demo.joint_read", restored.restore(p.snapshot()), true)
	check("demo.release", restored.command("release"), true)
	check("demo.fly_away", restored.advance(10.0), true)
	check("demo.gap", restored.view().gap_m > 1.8, true)


func _air_entry() -> void:
	var setup := _flat({"altitude_m": Craft.O.Flight.ATMOSPHERE_M + 50.0, "mu": Craft.O.Flight.MU,
		"gap_m": 0.033, "closure_mps": 0.12})
	var p: Pair = Pair.demo(false, setup)
	for body in [p.primary, p.target]:
		var seed: Dictionary = body.snapshot()
		seed.velocity_mps[1] = -80.0
		check("air.seed." + seed.name, body.restore(seed), true)
	check("air.vacuum", p.advance(0.5), true)
	check("air.connected", p.view().locked, true)
	var gap: float = p.view().gap_m
	var value: float = p.view().fuel_kg
	check("air.empty", p.primary.state.pressure_pa, 0.0)
	var q := Pair.new()
	check("air.copy", q.restore(p.snapshot()), true)
	check("air.dive", p.advance(3.0), true)
	check("air.gas", p.primary.state.pressure_pa > 0.0 and p.target.state.pressure_pa > 0.0, true)
	check("air.load", p.primary.state.dynamic_pressure_pa > 0.0, true)
	check("air.hold", p.view().locked, true)
	check("air.gap", p.view().gap_m, gap, 1e-8)
	check("air.propellant", p.view().fuel_kg, value)
	check("air.split", q.advance(1.375), true)
	check("air.read", q.restore(q.snapshot()), true)
	check("air.continue", q.advance(1.625), true)
	check("air.identical", p.snapshot() == q.snapshot(), true)
