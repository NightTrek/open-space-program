extends "res://tests/coupled_burns.gd"
## Two simultaneous finite burns and a rotating off-axis rendezvous.
## All poses and rates come from ordinary workshop and pilot commands.


func _initialize() -> void:
	_flight()
	print("DONE ", count)
	quit(1 if failed else 0)


func _arm(line: Line, index: int, speed: float) -> void:
	var tag := "rotate.order.%d." % index
	check(tag + "select", line.select(index), true)
	check(tag + "stage", line.command("stage"), true)
	check(tag + "order", line.burn("add", _node(speed)), true)
	check(tag + "arm", line.burn("arm"), true)


func _spin(line: Line) -> void:
	var p := Pair.Kit.blueprint(false)
	check("rotate.ballast", p.place("weight", 1, "starboard", {"translate_m": Vector3(0, 0.26, 0)}), true)
	check("rotate.sensor", p.place("sonar", 5, "dorsal", {"translate_m": Vector3(0, 0.27, 0)}), true)
	var setup := {"gap_m": 14.0, "right_m": -0.8, "up_m": 0.65, "phase_rad": 0.2}
	check("rotate.formation", line.rehearse({}, p.snapshot(), 2, 2, setup), true)
	check("rotate.handback", line.berth("end"), true)
	check("rotate.receiver", line.select(3), true)
	check("rotate.roll", line.command("roll", 0.85), true)
	check("rotate.pitch", line.command("pitch", 0.38), true)
	check("rotate.yaw", line.command("yaw", -0.22), true)
	check("rotate.offset_x", line.active().state.com_m[0] > 0.05, true)
	check("rotate.offset_z", line.active().state.com_m[2] > 0.1, true)
	check("rotate.product", absf(line.active().state.inertia_kg_m2[3]) > 200.0, true)


func _start_approach(line: Line, tag: String) -> void:
	check(tag + "turn", line.advance_to(0.7), true)
	var target: Craft = line.active()
	check(tag + "rate", F.norm(target.state.angular_rps) > 0.06, true)
	check(tag + "wheels", F.norm(target.state.wheel_nms) > 60.0, true)
	var attitude: Array = target.state.attitude_q.duplicate()
	var spin: Array = target.state.angular_rps.duplicate()
	check(tag + "pair", line.pair_flights(3, 4), true)
	check(tag + "guide", line.berth("guide"), true)
	check(tag + "pose", target.state.attitude_q, attitude)
	check(tag + "spin", target.state.angular_rps, spin)
	check(tag + "joint_clock", line.advance_to(0.775125), true)
	check(tag + "separate", line.berth_ids(), [3, 4])
	for i in 2:
		var flight = line.flights[i]
		check(tag + "live." + str(i), flight.burns.active(), true)
		check(tag + "payment." + str(i), flight.bodies[0].state.burned_kg > 0.0, true)


func _flight() -> void:
	var line := Line.new()
	check("rotate.tugs", line.rehearse(_plan(true).snapshot(), _plan(false).snapshot(), 2, 2, LEVEL), true)
	check("rotate.independent", line.berth("end"), true)
	_arm(line, 0, 12.0)
	_arm(line, 1, -5.0)
	var control := Line.new()
	check("rotate.reference", control.restore(line.snapshot()), true)
	_spin(line)
	check("rotate.metering", line.advance_to(0.045625), true)
	for i in 2:
		var s: Dictionary = line.flights[i].bodies[0].state
		check("rotate.thrust." + str(i), s.thrust_n > 0.0, true)
		check("rotate.fraction." + str(i), s.partial_tick, 0.475, 1e-12)
	var twin := Line.new()
	var frozen = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(line.snapshot()))))
	check("rotate.saved_burn", twin.restore(frozen), true)
	check("rotate.identical", twin.snapshot() == line.snapshot(), true)
	_interrupt(frozen)
	_start_approach(line, "rotate.original.")
	check("rotate.partial", twin.advance_to(0.159343), true)
	_start_approach(twin, "rotate.restored.")
	check("rotate.direct", line.advance_to(10.93765), true)
	for t in [0.88612, 1.751, 2.532095, 4.25, 6.12345, 9.564, 9.5825, 10.93765]:
		check("rotate.resume." + str(t), twin.advance_to(t), true)
	check("rotate.replay", line.snapshot() == twin.snapshot(), true)
	check("rotate.control", control.advance_to(10.93765), true)
	for i in 2:
		_reconcile(line.flights[i], control.flights[i], i)
	var pair := line.berthing()
	var data := pair.view()
	check("rotate.lock", data.locked, true)
	if not data.locked:
		return
	check("rotate.touch", data.events.back().time_s < 10.0, true)
	check("rotate.docking_bill", data.used_kg, pair.primary.state.burned_kg, 1e-10)
	check("rotate.target_free", pair.target.state.burned_kg, 0.0)
	check("rotate.offset_contact", data.lateral_m > 0.001, true)
	check("rotate.rotating", F.norm(pair.target.state.angular_rps) > 0.06, true)
	_coast(line, twin)
	_separate(line)


func _reconcile(flight, reference, i: int) -> void:
	var tag := "rotate.free.%d." % i
	var s: Dictionary = flight.bodies[0].state
	var queue: Dictionary = flight.burns.snapshot()
	check(tag + "isolated", flight.snapshot() == reference.snapshot(), true)
	check(tag + "cut", queue.status, "Maneuver complete")
	check(tag + "one_node", queue.history.size(), 1)
	if queue.history:
		var receipt: Dictionary = queue.history[0]
		var speed := 12.0 if i == 0 else 5.0
		check(tag + "speed", receipt.achieved_mps, speed, 0.00005)
		check(tag + "direction", signf(receipt.delta_mps[2]), -1.0 if i == 0 else 1.0)
		check(tag + "used", receipt.used_kg, s.burned_kg, 1e-9)
		var exhaust := 3650.0 if i == 0 else 2200.0
		check(tag + "fuel", s.burned_kg, s.mass_kg * (exp(speed / exhaust) - 1.0), 0.0001)
	check(tag + "reserved", s.parts[0].fuel_kg, 283.0 if i == 0 else 283.0 - s.burned_kg, 1e-9)


func _interrupt(raw: Dictionary) -> void:
	var rescue := Line.new()
	check("rescue.open", rescue.restore(raw), true)
	var initial := [rescue.companions()[0].state.duplicate(true), rescue.companions()[1].state.duplicate(true)]
	check("rescue.redirect", rescue.pair_flights(2, 1), true)
	check("rescue.order", rescue.berth_ids(), [2, 1])
	for i in 2:
		var tag := "rescue.%d." % i
		var f = rescue.flights[i]
		var before: Dictionary = initial[i]
		var now: Dictionary = f.bodies[0].state
		for key in ["position_m", "velocity_mps", "angular_rps", "attitude_q", "mass_kg", "burned_kg", "wheel_nms"]:
			check(tag + key, now[key], before[key])
		check(tag + "handoff", f.burns.active(), false)
		check(tag + "cut", now.thrust_n, 0.0)
		var log: Array = f.burns.snapshot().history
		check(tag + "paid", log.size(), 1)
		if log:
			check(tag + "interrupted", log[0].outcome, "Interrupted")
			check(tag + "expense", log[0].used_kg, before.burned_kg, 1e-10)
	check("rescue.new_meter", rescue.berthing().view().used_kg, 0.0)
	check("rescue.guide", rescue.berth("guide"), true)
	reopen(rescue, "rescue.checkpoint")
	check("rescue.fly", rescue.advance_to(23.0), true)
	var pair := rescue.berthing()
	check("rescue.recovered", pair.view().locked, true)
	check("rescue.target_uncharged", pair.target.state.burned_kg, raw.flights[0].bodies[0].burned_kg)
	check("rescue.no_double_charge", pair.primary.state.burned_kg,
		pair.view().used_kg + raw.flights[1].bodies[0].burned_kg, 1e-10)
	reopen(rescue, "rescue.recovered_log")


# Two-body invariants about their moving mass centre. The reduced mass
# avoids subtracting two large orbital momenta to recover a tiny spin.
func _measure(pair: Pair) -> Dictionary:
	var x := pair.primary.state
	var y := pair.target.state
	var reduced: float = x.mass_kg * y.mass_kg / (x.mass_kg + y.mass_kg)
	var dr := F.add(x.position_m, y.position_m, -1.0)
	var dv := F.add(x.velocity_mps, y.velocity_mps, -1.0)
	var h := F.scale(F.cross(dr, dv), reduced)
	var p := F.add(F.scale(x.velocity_mps, x.mass_kg), y.velocity_mps, y.mass_kg)
	var k := 0.5 * reduced * F.dot(dv, dv)
	for s in [x, y]:
		var spin := F.apply(s.inertia_kg_m2, s.angular_rps)
		h = F.add(h, F.rotate(s.attitude_q, F.add(spin, s.wheel_nms)))
		k += 0.5 * F.dot(spin, s.angular_rps)
	var local := F.rotate(F.conjugate(x.attitude_q), dr)
	var orientation := Pair.Ports.compose(F.conjugate(x.attitude_q), y.attitude_q)
	return {"p": p, "h": h, "k": k, "local": local, "orientation": orientation}


func _coast(line: Line, twin: Line) -> void:
	var pair := line.berthing()
	var initial := _measure(pair)
	var angular: Array = pair.primary.state.angular_rps.duplicate()
	var fuel: float = pair.primary.state.fuel_kg
	check("spin.follow_receiver", line.select(3), true)
	check("spin.follow_free", twin.select(0), true)
	check("spin.direct", line.advance_to(113.109375), true)
	for t in [12.037, 26.0, 37.33, 54.123975, 110.0, 113.109375]:
		check("spin.step." + str(t), twin.advance_to(t), true)
		if t == 37.33:
			reopen(twin, "spin.disk")
	check("spin.watch", twin.select(3), true)
	check("spin.partition", line.snapshot() == twin.snapshot(), true)
	var after := _measure(pair)
	check("spin.inertia", F.norm(F.add(angular, pair.primary.state.angular_rps, -1.0)) > 0.001, true)
	check("spin.orientation", F.norm(F.add(initial.orientation, after.orientation, -1.0)), 0.0, 1e-10)
	check("spin.rigid", F.norm(F.add(initial.local, after.local, -1.0)), 0.0, 1e-8)
	check("spin.angular", F.norm(F.add(initial.h, after.h, -1.0)), 0.0, 1e-6)
	check("spin.energy", after.k, initial.k, 0.00001)
	check("spin.budget", pair.primary.state.fuel_kg, fuel)
	check("spin.lateral", absf(pair.view().right_mps) + absf(pair.view().up_mps), 0.0, 1e-8)
	reopen(line, "spin.before_release")


func _separate(line: Line) -> void:
	var pair := line.berthing()
	var prior := _measure(pair)
	var v := pair.view()
	var face := F.scale(F.add(v.a.position_m, v.b.position_m), 0.5)
	var bodies := [pair.primary, pair.target]
	var saved := [pair.primary.state.duplicate(true), pair.target.state.duplicate(true)]
	check("spring.release", line.berth("release"), true)
	var after := _measure(pair)
	check("spring.momentum", F.norm(F.add(after.p, prior.p, -1.0)), 0.0, 1e-8)
	check("spring.angular", F.norm(F.add(after.h, prior.h, -1.0)), 0.0, 1e-7)
	check("spring.energy", after.k - prior.k, 8.0, 1e-7)
	check("spring.departure", pair.view().closure_mps < 0.0, true)
	for i in 2:
		var tag := "spring.%d." % i
		var s: Dictionary = bodies[i].state
		var old: Dictionary = saved[i]
		for key in ["attitude_q", "position_m", "wheel_nms", "mass_kg", "fuel_kg", "elapsed_s"]:
			check(tag + key, s[key], old[key])
		check(tag + "parts", s.parts == old.parts, true)
		var push := F.scale(v.b.normal, pair.view().impulse_ns * (-1.0 if i else 1.0))
		var dv := F.add(s.velocity_mps, old.velocity_mps, -1.0)
		check(tag + "translation", F.norm(F.add(F.scale(dv, s.mass_kg), push, -1.0)), 0.0, 1e-8)
		var dw := F.add(s.angular_rps, old.angular_rps, -1.0)
		var change := F.rotate(s.attitude_q, F.apply(s.inertia_kg_m2, dw))
		var torque := F.cross(F.add(face, s.position_m, -1.0), push)
		check(tag + "angular_impulse", F.norm(F.add(change, torque, -1.0)), 0.0, 1e-7)
		check(tag + "off_centre", F.norm(dw) > 0.0, true)
	check("spring.handback", line.berth("end"), true)
	var coasting := [Burns.Drive.clone(pair.primary), Burns.Drive.clone(pair.target)]
	reopen(line, "spring.coasting")
	check("spring.time", line.advance_to(121.24), true)
	for i in 2:
		var single: Craft = coasting[i]
		check("spring.body.%d.time" % i, single.advance(121.24 - single.state.elapsed_s), true)
		check("spring.body.%d.phase" % i, single.finish_interval(121.24), true)
		check("spring.body.%d.independent" % i, single.snapshot() == line.companions()[i + 2].snapshot(), true)
	check("spring.rejoin", line.pair_flights(3, 4), true)
	check("spring.clear", line.berthing().view().gap_m > 1.0, true)
	check("spring.guide", line.berth("guide"), true)
	check("spring.recover", line.advance_to(144.0), true)
	check("spring.recapture", line.berthing().view().locked, true)
	reopen(line, "spring.final")
