extends SceneTree

const Pair = preload("res://core/proximity/controller.gd")
const Ship = preload("res://core/flight/vehicle.gd")
const Planner = preload("res://core/navigation/planner.gd")
const KESTREL = preload("res://tests/navigation.gd").KESTREL
const R := Ship.RADIUS
var count := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "NAV-04.orbit." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": tolerance}))


func _initialize() -> void:
	rendezvous()
	manual()
	overshoot()
	save_and_abort()
	limits()
	real_pair()
	edge_cases()
	print("DONE ", count)
	quit(1 if failures else 0)


func clone(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data, "", true, true))


func momentum(a, b) -> Array:
	var x := 0.0
	var y := 0.0
	for craft in [a, b]:
		var s: Dictionary = craft.state
		x += s.mass_kg * (s.vertical_mps * cos(s.angle_rad) - s.horizontal_mps * sin(s.angle_rad))
		y += s.mass_kg * (s.vertical_mps * sin(s.angle_rad) + s.horizontal_mps * cos(s.angle_rad))
	return [x, y]


func rendezvous() -> void:
	var a := Ship.new()
	a.configure(KESTREL)
	a.command("launch")
	var b = Pair.station()
	a.advance(500.0)
	b.advance(500.0)
	check("station.orbit", b.state.phase, "orbit")
	check("station.mass", b.state.mass_kg, 100000.0)
	var meeting := Planner.solve_rendezvous(a, b)
	check("meeting", meeting.reason, "")
	if not meeting.ok:
		return
	var plan := Planner.new()
	plan.set_plan(a, meeting.nodes)
	plan.advance(a, meeting.duration_s)
	b.advance(meeting.duration_s)
	var arrival := Planner.relative(a, b)
	check("arrival.range", arrival.distance_m, 1000.0, 0.1)
	check("arrival.speed", arrival.relative_mps, 0.0, 0.0001)
	var before := a.state.duplicate(true)
	var pair := Pair.new()
	check("guide", pair.begin(a, b), true)
	check("guide.no_warp", a.state.angle_rad, before.angle_rad)
	check("guide.gap", pair.state.axial_m, 994.0, 0.1)
	check("guide.rotating", absf(pair.state.lateral_mps) > 1.5, true)
	var events := []
	var note := func(event, at): events.append([event, at])
	pair.advance(a, b, 25.0, note)
	check("guide.finite", pair.state.range_m > 900.0 and pair.state.range_m < 1000.0, true)
	check("guide.fuel", before.fuel_kg > a.state.fuel_kg, true)
	pair.advance(a, b, 9975.0, note)
	check("guide.lock", pair.state.locked, true)
	check("guide.contact", pair.state.range_m <= 0.25, true)
	check("guide.distinct", Planner.relative(a, b).distance_m >= 6.0, true)
	check("guide.no_thrust", a.state.throttle, 0.0)
	check("guide.coasting_target", b.state.fuel_kg, 0.0)
	check("guide.com_drift", b.state.angle_rad > 2.0 * TAU, true)
	check("guide.elapsed", a.state.elapsed_s - before.elapsed_s, 10000.0, 1e-8)
	check("guide.dwell", pair.state.dwell_s, 2.0, 1e-10)
	check("guide.velocity", pair.state.relative_mps, 0.0, 1e-6)
	check("guide.dissipated", pair.state.dissipated_j > 0, true)
	check("guide.consumption", before.fuel_kg - a.state.fuel_kg, pair.state.fuel_kg, 1e-7)
	check("guide.mass_ledger", before.mass_kg - a.state.mass_kg, pair.state.fuel_kg, 1e-7)
	check("guide.events", events.size(), 2)
	if events.size() == 2:
		check("guide.soft", events[0][0], "Soft capture")
		check("guide.hard", events[1][0], "Locked")
		check("guide.event_dwell", events[1][1] - events[0][1], 2.0, 1e-8)
	var fuel: float = a.state.fuel_kg
	var gap: float = pair.state.axial_m
	pair.advance(a, b, 7200.0, note)
	check("guide.once", events.size(), 2)
	check("guide.locked_gap", pair.state.axial_m, gap, 1e-5)
	check("guide.fuel_coast", a.state.fuel_kg, fuel)
	var loaded := Pair.new()
	check("guide.saved_joint", loaded.restore(clone(pair.snapshot()), a, b), true)
	check("guide.loaded_lock", loaded.state.locked, true)
	check("release.secured", loaded.command(a, b, "cancel"), false)
	var p := momentum(a, b)
	var angle: float = a.state.angle_rad
	check("release.undock", loaded.command(a, b, "undock"), true)
	var q := momentum(a, b)
	check("release.momentum_x", q[0], p[0], 1e-5)
	check("release.momentum_y", q[1], p[1], 1e-5)
	check("release.no_warp", a.state.angle_rad, angle)
	check("release.receding", loaded.state.closing_mps < 0.0, true)
	check("release.free", loaded.command(a, b, "cancel"), true)
	check("release.inactive", loaded.active, false)
	a.advance(10.0)
	b.advance(10.0)
	check("release.drift", Planner.relative(a, b).distance_m > 7.0, true)


# Independent analytic placement in a rotating circular port frame. These
# compact cases put a specific contact or miss one or two steps ahead.
func fixture(gap: float, closing: float, y := 0.0, vy := 0.0) -> Array:
	var b = Pair.station(200000.0, 0.0)
	var a := Ship.new()
	a.configure(KESTREL)
	a.command("stage")
	var x := gap + 6.0
	var r := 1800000.0 + y
	var omega := sqrt(Ship.MU / pow(1800000.0, 3))
	var phi := atan2(x, r)
	var vt := omega * r - closing
	var vr := vy - omega * x
	a.state.angle_rad = phi
	a.state.altitude_m = sqrt(x * x + r * r) - R
	a.state.max_altitude_m = a.state.altitude_m
	a.state.horizontal_mps = vt * cos(phi) - vr * sin(phi)
	a.state.vertical_mps = vt * sin(phi) + vr * cos(phi)
	a.command("coast")
	return [a, b]


func manual() -> void:
	var bodies := fixture(1.0, 0.0)
	var a = bodies[0]
	var b = bodies[1]
	var pair := Pair.new()
	check("manual.begin", pair.begin(a, b, false), true)
	check("manual.gap", pair.state.range_m, 1.0, 1e-7)
	check("manual.in", pair.command(a, b, "in"), true)
	pair.advance(a, b, 1.0)
	check("manual.closing", pair.state.closing_mps, 0.1, 0.001)
	check("manual.braking", pair.state.stop_m, 0.05, 0.001)
	check("manual.coast", pair.command(a, b, "coast"), true)
	var fuel: float = a.state.fuel_kg
	pair.advance(a, b, 12.0)
	check("manual.lock", pair.state.locked, true)
	check("manual.no_free_burn", a.state.fuel_kg, fuel)
	check("manual.undock", pair.command(a, b, "undock"), true)
	pair.advance(a, b, 5.0)
	check("manual.no_relock", pair.state.locked, false)
	check("manual.released", pair.state.range_m > 1.0, true)
	check("manual.up", pair.command(a, b, "up"), true)
	pair.advance(a, b, 2.0)
	check("manual.y", pair.state.lateral_mps > 0.15, true)
	check("manual.brake", pair.command(a, b, "brake"), true)
	pair.advance(a, b, 10.0)
	check("manual.stopped", pair.state.relative_mps, 0.0, 0.001)


func overshoot() -> void:
	var bodies := fixture(0.6, 1.5, 0.4)
	var a = bodies[0]
	var b = bodies[1]
	var pair := Pair.new()
	pair.begin(a, b, false)
	var events := []
	pair.advance(a, b, 2.0, func(event, _at): events.append(event))
	check("miss.crossed", pair.state.axial_m < 0.0, true)
	check("miss.missed", pair.state.missed, true)
	check("miss.event", events, ["Missed"])
	check("miss.free", pair.state.locked, false)
	check("miss.recover", pair.command(a, b, "guide"), true)
	pair.advance(a, b, 400.0)
	check("miss.lock", pair.state.locked, true)
	check("miss.clear", pair.state.missed, false)
	check("miss.lateral", absf(pair.state.lateral_m) <= 0.08, true)


func save_and_abort() -> void:
	var bodies := fixture(0.28, 0.1)
	var a = bodies[0]
	var b = bodies[1]
	var pair := Pair.new()
	pair.begin(a, b, false)
	pair.advance(a, b, 1.001)
	check("save.soft", pair.state.dwell_ticks > 0 and not pair.state.locked, true)
	var c := Ship.new()
	var d := Ship.new()
	check("save.chaser", c.restore(clone(a.state)), true)
	check("save.target", d.restore(clone(b.state)), true)
	var saved := clone(pair.snapshot())
	var loaded := Pair.new()
	check("save.resume", loaded.restore(saved, c, d), true)
	check("save.dwell", loaded.state.dwell_ticks, pair.state.dwell_ticks)
	check("save.roundtrip", clone(loaded.snapshot()) == saved, true)
	var current := loaded.snapshot()
	var corrupted := saved.duplicate(true)
	corrupted.schema = 5
	check("save.reject", loaded.restore(corrupted, c, d), false)
	check("save.atomic", loaded.snapshot() == current, true)
	var other = Pair.station(200000.0, PI)
	check("save.wrong_target", loaded.restore(saved, c, other), false)
	pair.advance(a, b, 2.0)
	check("save.normal", pair.state.locked, true)
	for i in 200:
		loaded.advance(c, d, 0.01)
	check("save.resumed_lock", loaded.state.locked, true)
	check("save.position", c.state.angle_rad, a.state.angle_rad, 1e-8)
	check("save.clock", c.state.tick, a.state.tick)
	check("save.fraction", c.state.partial_tick, a.state.partial_tick, 1e-8)
	var alternate := fixture(0.28, 0.1)
	var freed := Pair.new()
	freed.begin(alternate[0], alternate[1], false)
	freed.advance(alternate[0], alternate[1], 1.5)
	check("abort.release", freed.command(alternate[0], alternate[1], "abort"), true)
	freed.advance(alternate[0], alternate[1], 5.0)
	check("abort.free", freed.state.dwell_ticks, 0)
	check("abort.receding", freed.state.closing_mps < 0.0, true)
	check("abort.cancel", freed.command(alternate[0], alternate[1], "cancel"), true)
	check("abort.cutoff", alternate[0].state.throttle, 0.0)


func limits() -> void:
	var bodies := fixture(0.2, 0.1)
	var a = bodies[0]
	var b = bodies[1]
	var pair := Pair.new()
	check("limits.self", pair.begin(a, a), false)
	check("limits.malformed", pair.begin(a, b, false, {"speed_mps": NAN}), false)
	check("limits.port", pair.begin(a, b, false, {"speed_mps": 0.05}), true)
	pair.advance(a, b, 0.01)
	check("limits.speed", pair.state.contact_reason, "speed")
	check("limits.no_latch", pair.state.dwell_ticks, 0)
	check("limits.cancel", pair.command(a, b, "cancel"), true)
	a.command("stage")
	check("limits.unpowered", pair.begin(a, b, false), true)
	pair.command(a, b, "out")
	pair.advance(a, b, 1.0)
	check("limits.fuel", a.state.fuel_kg, 0.0)
	check("limits.no_motor", pair.state.rcs_mps2, 0.0)
	check("limits.no_impulse", pair.state.axial_mps < 0.0, true)


func real_pair() -> void:
	var a := Ship.new()
	var b := Ship.new()
	for craft in [a, b]:
		craft.configure(KESTREL)
		craft.command("target", 200000.0 if craft == a else 150000.0)
		craft.command("launch")
		craft.advance(500.0)
	var meeting := Planner.solve_rendezvous(a, b)
	check("fleet.meeting", meeting.reason, "")
	if not meeting.ok:
		return
	var plan := Planner.new()
	plan.set_plan(a, meeting.nodes)
	plan.advance(a, meeting.duration_s)
	b.advance(meeting.duration_s)
	var fuel: float = b.state.fuel_kg
	var pair := Pair.new()
	pair.begin(a, b)
	check("fleet.aft", pair.state.side, -1.0)
	pair.advance(a, b, 25.123)
	var aa := Ship.new()
	var bb := Ship.new()
	aa.restore(clone(a.state))
	bb.restore(clone(b.state))
	var restored := Pair.new()
	check("fleet.resume", restored.restore(clone(pair.snapshot()), aa, bb), true)
	var events := []
	pair.advance(a, b, 600.0, func(event, at): events.append([event, at]))
	var split := []
	var note := func(event, at): split.append([event, at])
	for i in 600:
		restored.advance(aa, bb, 1.0, note)
	check("fleet.lock", pair.state.locked and restored.state.locked, true)
	check("fleet.events", events == split, true)
	check("fleet.duplicate", split.size(), 2)
	check("fleet.receiver", b.state.fuel_kg, fuel)
	check("fleet.same_height", aa.state.altitude_m, a.state.altitude_m, 1e-4)
	check("fleet.same_path", aa.state.angle_rad, a.state.angle_rad, 1e-8)
	check("fleet.same_fuel", aa.state.fuel_kg, a.state.fuel_kg, 1e-7)
	check("fleet.same_gap", restored.state.axial_m, pair.state.axial_m, 1e-5)
	check("fleet.same_speed", restored.state.relative_mps, 0.0, 1e-6)


func edge_cases() -> void:
	var bodies := fixture(0.2, 0.1)
	var a = bodies[0]
	var b = bodies[1]
	var pair := Pair.new()
	pair.begin(a, b, false, {"dwell_s": 0.0})
	pair.advance(a, b, Ship.DT)
	check("instant.lock", pair.state.locked, true)
	check("instant.damped", pair.state.relative_mps, 0.0, 1e-7)
	check("instant.energy", pair.state.dissipated_j > 0, true)
	check("instant.restore", Pair.new().restore(clone(pair.snapshot()), a, b), true)
	var broken := clone(pair.snapshot())
	broken.run.locked_z = 100.0
	check("instant.bad_gap", Pair.new().restore(broken, a, b), false)
	broken = clone(pair.snapshot())
	broken.run.fuel_kg = 20000.0
	check("instant.bad_ledger", Pair.new().restore(broken, a, b), false)
	broken = clone(pair.snapshot())
	broken.run.range_m = 100.0
	check("instant.injected_telemetry", Pair.new().restore(broken, a, b), false)
	var fixed_gap: float = pair.state.axial_m
	pair.advance(a, b, 315360000.0)
	check("long.locked_gap", pair.state.axial_m, fixed_gap, 1e-7)
	check("long.restore", Pair.new().restore(clone(pair.snapshot()), a, b), true)
	check("long.tick", a.state.tick, 37843200001)
	check("long.station_tick", b.state.tick, 37843200001)

	bodies = fixture(0.2, 0.05)
	a = bodies[0]
	b = bodies[1]
	pair = Pair.new()
	pair.begin(a, b, false)
	pair.command(a, b, "axis", 3.1)
	pair.advance(a, b, Ship.DT)
	check("port.misaligned", pair.state.contact_reason, "axis")
	pair.command(a, b, "axis", 0.0)
	pair.command(a, b, "rate", 1.01)
	pair.advance(a, b, Ship.DT)
	check("port.spinning", pair.state.contact_reason, "rate")
	pair.command(a, b, "rate", 0.0)
	pair.advance(a, b, 2.0)
	check("abort.last_tick", pair.state.dwell_ticks, 239)
	check("abort.command", pair.command(a, b, "abort"), true)
	pair.advance(a, b, Ship.DT)
	check("abort.no_lock", pair.state.locked, false)
	check("abort.inhibit", pair.state.inhibited, true)

	bodies = fixture(0.2, 0.0)
	a = bodies[0]
	b = bodies[1]
	pair = Pair.new()
	pair.begin(a, b, false, {"clearance": false})
	pair.advance(a, b, Ship.DT)
	check("port.clearance", pair.state.contact_reason, "clearance")
	pair.command(a, b, "cancel")
	bodies = fixture(100.0, 0.0)
	a = bodies[0]
	b = bodies[1]
	a.state.burned_kg += a.state.stage_fuel_kg - 0.001
	a.state.mass_kg -= a.state.stage_fuel_kg - 0.001
	a.state.stage_fuel_kg = 0.001
	a.state.fuel_kg = 0.001
	pair.begin(a, b, false)
	pair.command(a, b, "rcs", 1.0, 1.0)
	var events := []
	pair.advance(a, b, 5.0, func(event, _at): events.append(event))
	check("empty.events", events, ["Propellant exhausted"])
	check("empty.fuel", pair.state.fuel_kg, 0.001, 1e-12)
	check("empty.chaser", a.state.fuel_kg, 0.0, 1e-12)
	check("empty.thrust", a.state.thrust_n, 0.0)
	check("empty.restore", Ship.new().restore(clone(a.state)), true)

	var staggered := fixture(10.0, 0.1)
	a = staggered[0]
	b = staggered[1]
	a.state.partial_tick = 0.9
	b.state.partial_tick = 0.2
	pair = Pair.new()
	pair.begin(a, b, false)
	pair.advance(a, b, 0.002)
	check("staggered.chaser_tick", a.state.tick, 1)
	check("staggered.target_tick", b.state.tick, 0)
	check("staggered.chaser_credit", a.state.partial_tick, 0.14, 1e-12)
	check("staggered.target_credit", b.state.partial_tick, 0.44, 1e-12)
	pair.advance(a, b, 0.008)
	check("staggered.chaser_total", a.state.tick + a.state.partial_tick, 2.1, 1e-12)
	check("staggered.target_total", b.state.tick + b.state.partial_tick, 1.4, 1e-12)
	check("staggered.restore", Pair.new().restore(clone(pair.snapshot()), a, b), true)

	# Begin an abort just before the capture zone with too little distance
	# to stop outside it. Crossing while braking must never re-arm the latch.
	var short_stop := fixture(0.35, 0.2)
	a = short_stop[0]
	b = short_stop[1]
	pair = Pair.new()
	pair.begin(a, b, false)
	pair.command(a, b, "abort")
	pair.advance(a, b, 5.0)
	check("abort.through_envelope", pair.state.locked, false)
	check("abort.continues", pair.state.mode, "abort")
	check("abort.positive_drift", pair.state.axial_mps > 0.0, true)
