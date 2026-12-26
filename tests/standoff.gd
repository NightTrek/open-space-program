extends "res://tests/coupled_burns.gd"
## Transfer from one independent workshop article to the moving face of
## another. All motion and metering use the production range clock.
const Standoff = preload("res://core/berthing/standoff.gd")
const System = Line.Flight.Reference.System
const EPOCH := 143721.25
const DELAY := 17.0375
const DEPART := 60.0
const SPAN := 210.0
const GAP := 48.0


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("standoff_validation"):
		_rejections()
	else:
		_fly()
	print("DONE ", count)
	quit(1 if failed else 0)


func _fails(label: String, result: Dictionary, text: String) -> void:
	check("standoff." + label + ".refused", result.ok, false)
	check("standoff." + label + ".advice", result.reason.length() > 0 and result.reason.contains(text), true)
	check("standoff." + label + ".inert", not result.has("nodes") and not result.has("chaser_state"), true)


func _rejections() -> void:
	var demo: Pair = Pair.demo()
	var a: Craft = demo.primary
	var b: Craft = demo.target
	var before: Dictionary = demo.snapshot()
	_fails("empty", Standoff.solve(Craft.new(), b, 2, 2, DEPART, SPAN, GAP), "independent")
	_fails("absent", Standoff.solve(a, null, 2, 2, DEPART, SPAN, GAP), "independent")
	_fails("self", Standoff.solve(a, a, 2, 2, DEPART, SPAN, GAP), "independent")
	_fails("nose", Standoff.solve(a, b, 4, 2, DEPART, SPAN, GAP), "collar")
	_fails("dock", Standoff.solve(a, b, 2, 37, DEPART, SPAN, GAP), "collar")
	_fails("negative", Standoff.solve(a, b, 2, 2, DEPART, SPAN, -5.0), "distance")
	_fails("huge", Standoff.solve(a, b, 2, 2, DEPART, SPAN, INF), "distance")
	_fails("nan", Standoff.solve(a, b, 2, 2, DEPART, SPAN, NAN), "distance")
	_fails("past", Standoff.solve(a, b, 2, 2, -10.0, SPAN, GAP), "departure")
	_fails("clock", Standoff.solve(a, b, 2, 2, DEPART, INF, GAP), "finite")
	_fails("instant", Standoff.solve(a, b, 2, 2, DEPART, 0.0, GAP), "positive")
	_fails("cancel", Standoff.solve(a, b, 2, 2, DEPART, SPAN, GAP, func(): return true), "Cancelled")
	var count_down := [4]
	var cancel := func():
		count_down[0] -= 1
		return count_down[0] == 0
	_fails("midstep", Standoff.solve(a, b, 2, 6, DEPART, SPAN, GAP, cancel), "Cancelled")
	check("standoff.midstep.done", count_down[0], 0)
	var dry := Standoff.solve(b, a, 6, 2, DEPART, SPAN, GAP)
	_fails("dry", dry, "Active propulsion")
	check("standoff.dry.budget", dry.available_mps, 0.0)
	check("standoff.dry.motor", dry.thrust_n, 0.0)
	check("standoff.dry.mass", dry.usable_kg, 0.0)
	check("standoff.dry.rear", dry.primary_port, 6)
	var unavailable := Standoff.solve(a, b, 0, 0, DEPART, 5.0, 100000.0)
	_fails("short", unavailable, "Active propulsion")
	check("standoff.short.fuel", unavailable.usable_kg, 283.0)
	check("standoff.short.drive", unavailable.thrust_n, 640.0, 0.0001)
	check("standoff.short.nose", unavailable.primary_port, 2)
	check("standoff.short.face", unavailable.target_port, 2)
	check("standoff.isolated", demo.snapshot() == before, true)
	var lone := Burns.Drive.clone(a)
	lone.reference = Line.Flight.Reference.new(120.0)
	_fails("frame", Standoff.solve(lone, b, 2, 2, DEPART, SPAN, GAP), "gravitational")
	var heavy := Pair.new()
	check("standoff.heavy", heavy.prepare(_plan(true).snapshot(), Pair.Kit.blueprint(false).snapshot()), true)
	var report := Standoff.guidance(heavy.primary, 2)
	check("standoff.torque", report.peak_moment_nm > report.wheel_nm, true)
	check("standoff.notice", not report.notices.is_empty(), true)
	check("standoff.light_bus", Standoff.guidance(a, 2).notices.is_empty(), true)
	_crossing(a, b)


func _crossing(a: Craft, b: Craft) -> void:
	# Only the receiver enters Skein's gravity during the requested arc.
	# A Vela-centred Lambert solution would then target the wrong world.
	a.reference = Line.Flight.Reference.new(EPOCH)
	b.reference = Line.Flight.Reference.new(EPOCH)
	var point := System.convert([0.0, 0.0, System.sphere("skein") + 50.0],
		[0.0, 0.0, -500.0], "skein", "vela", EPOCH)
	var original := b.snapshot()
	original.position_m = point.position_m
	original.velocity_mps = point.velocity_mps
	check("standoff.cross.fixture", b.restore(original), true)
	var probe := Burns.Drive.clone(b)
	check("standoff.cross.forecast", probe.advance(0.6), true)
	check("standoff.cross.world", System.primary(probe.state.environment), "skein")
	_fails("cross", Standoff.solve(a, b, 2, 2, 0.1, 0.5, GAP), "gravity centres")
	check("standoff.cross.stays", b.snapshot() == original, true)


func _articles() -> Line:
	var line := Line.new()
	check("standoff.initial", line.advance_to(EPOCH), true)
	var options := LEVEL.merged({"radius_m": 1800000.0, "gap_m": 18.0, "right_m": 0.0, "up_m": 0.0})
	check("standoff.chaser", line.rehearse({}, {}, 2, 2, options), true)
	check("standoff.separate", line.berth("end"), true)
	check("standoff.leave", line.retire(1), true)
	check("standoff.wait", line.advance_to(EPOCH + DELAY), true)
	options.radius_m += 1500.0
	options.phase_rad = 0.0005 + sqrt(2.4e13 / pow(options.radius_m, 3.0)) * DELAY
	check("standoff.station", line.rehearse({}, {}, 2, 2, options), true)
	check("standoff.unbind", line.berth("end"), true)
	check("standoff.clear", line.retire(1), true)
	check("standoff.receiver", line.select(1), true)
	check("standoff.spin", line.command("pitch", 0.1), true)
	check("standoff.twist", line.advance_to(EPOCH + DELAY + 0.25), true)
	check("standoff.coast", line.command("pitch", 0.0), true)
	check("standoff.lead", line.select(0), true)
	check("standoff.light", line.burns().view(line.active()).thrust_n, 640.0, 0.0001)
	check("standoff.ids", [line.current().id, line.flights[1].id], [1, 4])
	check("standoff.none", line.berth_ids().is_empty(), true)
	return line


func _fly() -> void:
	var line := _articles()
	var a: Craft = line.active()
	var b: Craft = line.flights[1].bodies[0]
	var before := line.snapshot()
	var result := Standoff.solve(a, b, 2, 2, DEPART, SPAN, GAP, func(): return false)
	check("standoff.solve", result.ok, true)
	check("standoff.untouched", line.snapshot() == before, true)
	if not result.ok:
		print(result.reason)
		return
	check("standoff.convergence", result.converged, true)
	check("standoff.commands", result.nodes.size(), 2)
	check("standoff.receipts", result.history.size(), 2)
	check("standoff.payment", result.fuel_kg > 0.0 and result.fuel_kg < result.usable_kg, true)
	check("standoff.guidance", result.guidance.notices, [])
	check("standoff.absolute", result.world_epoch_s, EPOCH + result.epoch_s)
	check("standoff.offset", result.epoch_s - result.receiver_age_s, DELAY, 1e-10)
	check("standoff.skew", absf(result.sample_skew_s), 0.5 / a.state.hz, 1e-10)
	check("standoff.first", result.nodes.front().epoch_s, DEPART)
	check("standoff.second", result.nodes.back().epoch_s, DEPART + SPAN)
	check("standoff.finite", result.cutoff_s > DEPART + SPAN, true)
	check("standoff.handed", result.epoch_s > result.cutoff_s, true)
	check("standoff.world", result.same_frame, true)
	check("standoff.install", line.burn("replace", {"nodes": result.nodes}), true)
	check("standoff.arm", line.burn("arm"), true)
	var ignition: float = result.history[0].started_s
	check("standoff.firing", line.advance_to(EPOCH + ignition + 0.1335), true)
	check("standoff.live", line.active().state.thrust_n > 0 and line.burns().active(), true)
	reopen(line, "standoff.receipt")
	a = line.active()
	b = line.flights[1].bodies[0]
	check("standoff.exit", line.advance_to(result.world_epoch_s), true)
	check("standoff.inactive", line.burns().active(), false)
	check("standoff.meter", a.state.burned_kg, result.fuel_kg)
	check("standoff.tank", a.state.fuel_kg + result.fuel_kg, 283.0, 1e-9)
	check("standoff.other_fuel", b.state.burned_kg, 0.0)
	check("standoff.replayA", a.snapshot() == result.chaser_state, true)
	check("standoff.replayB", b.snapshot() == result.receiver_state, true)
	check("standoff.replay_log", line.burns().snapshot().history == result.history, true)
	_arrival(a, b, result)
	check("standoff.handoff", line.pair_flights(1, 4, 2, 2), true)
	var view := line.berthing().view()
	check("standoff.handoff_a", view.a == result.arrival.a, true)
	check("standoff.handoff_b", view.b == result.arrival.b, true)
	check("standoff.gap", view.gap_m, GAP, 1.0)
	check("standoff.lateral", view.lateral_m, 0.0, 1.0)
	check("standoff.closing", view.closure_mps, 0.0, 0.003)
	check("standoff.guided", line.berth("guide"), true)
	check("standoff.approach", line.advance(55.0), true)
	var dock := line.berthing().view()
	check("standoff.locked", dock.locked, true)
	check("standoff.no_free_ride", dock.used_kg > 0.0, true)
	check("standoff.both", a.state.burned_kg, result.fuel_kg + dock.used_kg, 1e-10)
	reopen(line, "standoff.lock")
	check("standoff.release", line.berth("release"), true)
	check("standoff.free", line.berth("end"), true)
	check("standoff.part", line.advance(10.0), true)
	check("standoff.separate_clocks", line.active().state.elapsed_s - line.flights[1].bodies[0].state.elapsed_s,
		DELAY, 1e-10)


func _arrival(a: Craft, b: Craft, result: Dictionary) -> void:
	var nose: Dictionary = Pair.ports(a)[0]
	var dock: Dictionary = Pair.ports(b)[0]
	var arm := F.scale(dock.normal, GAP)
	var target := F.add(dock.position_m, arm)
	var tangent := F.cross(dock.angular_rps, arm)
	check("standoff.moving", F.norm(tangent) > 0.003, true)
	check("standoff.marker", result.position_m, target)
	check("standoff.spin_rate", result.velocity_mps, F.add(dock.velocity_mps, tangent))
	check("standoff.miss", result.distance_m, F.norm(F.add(target, nose.position_m, -1.0)))
	check("standoff.rate", result.speed_mps, F.norm(F.add(result.velocity_mps, nose.velocity_mps, -1.0)))
	check("standoff.offset_body", F.norm(F.add(b.state.position_m, target, -1.0)) > GAP, true)
	check("standoff.rotation", result.arrival.alignment_deg > 30, true)
	# Planning and previews must not retain an editable reference to a
	# vehicle, its powertrain or its thermal history.
	var before := a.snapshot()
	result.chaser_state.position_m[0] += 100.0
	result.chaser_state.parts.front().fill = 0.0
	check("standoff.detached", a.snapshot() == before, true)
