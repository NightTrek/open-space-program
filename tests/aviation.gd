extends SceneTree

const Aircraft = preload("res://core/aviation/aircraft.gd")
const Aero = preload("res://core/aviation/aero.gd")
const Axes = preload("res://core/aviation/axes.gd")
var count := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "SIM-03." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": tolerance}))


func disk(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data, "", true, true))


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if not args.is_empty() else "aviation"
	if phase in ["aviation", "air_controls"]:
		principles()
		mechanics()
		edge_cases()
		manual()
		controls()
		clocks()
	if phase in ["aviation", "air_delivery"]:
		delivery()
	if phase in ["aviation", "air_divert"]:
		diversion()
	if phase in ["aviation", "air_recovery"]:
		power_loss()
	if phase in ["aviation", "air_anchor"]:
		anchor()
	if count == 0:
		check("unknown_phase", phase, "aviation")
	print("DONE ", count)
	quit(1 if failures else 0)


func principles() -> void:
	check("density", Aero.atmosphere(0).density, 1.225, 1e-12)
	check("vacuum", Aero.atmosphere(80000).density, 0.0)
	check("pressure", Aero.dynamic_pressure(1.2, 100), 6000.0)
	check("drag", Aero.dynamic_pressure(1.2, 100) * 2.0 * 0.5, 6000.0)
	var level := [0.0, 0.0, 0.0, 1.0]
	var q := Axes.integrate(level, [0.0, 0.0, -PI / 2], 1.0)
	var axes := Axes.basis(q)
	check("forward_x", axes[0][0], 0.0, 1e-14)
	check("forward_y", axes[0][1], -1.0, 1e-14)
	check("right_handed", Axes.dot(Axes.cross(axes[0], axes[1]), axes[2]), 1.0, 1e-14)
	check("quarter_turn", Axes.attitude(axes).heading_deg, 90.0, 1e-10)
	check("nonzero_aoa", Aero.wing(deg_to_rad(8), 0.0, 0.0).cl > 0.8, true)
	check("stall", Aero.wing(deg_to_rad(27), 0.0, 0.0).cl < Aero.wing(deg_to_rad(15), 0.0, 0.0).cl, true)
	check("flaps", Aero.wing(0, 1, 0).cl > Aero.wing(0, 0, 0).cl, true)
	check("transonic", Aero.wing(0, 0, 1).cd > Aero.wing(0, 0, 0).cd, true)
	var craft := Aircraft.new()
	check("configure", craft.configure(), true)
	var loads := Aero.loads(craft.state, [45.0, 0.0, -4.5], [0.0, 0.0, 0.0], 0.0)
	var air := [45.0, 0.0, -4.5]
	check("drag_opposes", Axes.dot(loads.force, air) < 0, true)
	check("lift_up", loads.force[2] > 0, true)
	check("lift_orthogonal", Axes.dot(loads.force, air) / Axes.norm(air), -loads.drag_n, 1e-7)
	check("no_flow", Axes.norm(Aero.loads(craft.state, [0, 0, 0], [0, 0, 0], 0).force), 0.0)
	check("symmetry", loads.moment[0], 0.0, 1e-8)
	check("yaw_symmetry", loads.moment[2], 0.0, 1e-8)


func manual() -> void:
	var craft := Aircraft.new()
	craft.configure()
	var mass: float = craft.state.mass_kg
	var initial: float = craft.state.position_m[0]
	check("parked", craft.state.surface, "deck")
	craft.advance(2.0)
	check("rest", craft.state.ground_speed_mps, 0.0, 0.01)
	craft.command("brake", 0.0)
	craft.command("throttle", 1.0)
	craft.advance(4.0)
	check("taxi", craft.state.position_m[0] > initial + 10, true)
	check("thrust", craft.state.thrust_n > 0, true)
	check("fuel", craft.state.mass_kg < mass, true)
	check("ledger", craft.state.mass_kg + craft.state.burned_kg, mass, 1e-7)
	craft.command("throttle", 0)
	craft.command("brake", 1)
	craft.advance(5.0)
	check("brake", craft.state.ground_speed_mps < 0.2, true)
	craft.command("guide")
	check("guided", craft.state.guided, true)
	craft.command("elevator", 0.1)
	check("override", craft.state.guided, false)
	check("pitch_axis", craft.state.elevator, 0.1)
	check("bad_input", craft.command("throttle", NAN), false)
	check("bad_wing", craft.configure({"wing_m2": -1}), false)
	check("atomic", craft.state.elevator, 0.1)


func controls() -> void:
	var craft := Aircraft.new()
	craft.configure({"equipment_kg": 0.0, "payload_kg": 240.0, "wind_mps": [-3.0, 4.0, 0.0]})
	check("wind.airspeed", craft.state.airspeed_mps, 5.0, 1e-8)
	check("wind.ground", craft.state.ground_speed_mps, 0.0)
	check("wind.mass", craft.state.mass_kg, 2620.0)
	var s := craft.state
	var flow := [40.0, 0.0, 0.0]
	var rates := [0.0, 0.0, 0.0]
	var zero := Aero.loads(s, flow, rates, 0.0)
	for id in ["aileron", "elevator", "rudder"]:
		craft.command(id, 0.8)
		var loaded := Aero.loads(s, flow, rates, 0.0)
		var axis := ["aileron", "elevator", "rudder"].find(id)
		var sign_axis := 1.0 if axis == 0 else -1.0
		check("axis." + id, sign_axis * (loaded.moment[axis] - zero.moment[axis]) > 0, true)
		craft.command(id, 0.0)
	var clean := Aero.loads(s, flow, rates, 0.0)
	var rolling := Aero.loads(s, flow, [0.2, 0.0, 0.0], 0.0)
	check("rate_damping", rolling.moment[0] < clean.moment[0], true)
	craft.configure()
	craft.command("brake", 0)
	craft.command("throttle", 1)
	craft.command("flaps", 0.55)
	craft.advance(12.5)
	craft.command("elevator", 0.5)
	craft.advance(1.5)
	craft.command("elevator", 0.10)
	craft.advance(3.0)
	check("stick.lift", craft.state.surface, "air")
	check("stick.pull", craft.state.pitch_deg > 5.0, true)
	check("stick.stall", craft.state.stall_count >= 1, true)
	check("stick.recovery", craft.state.stalled, false)
	craft.command("aileron", 0.45)
	craft.advance(0.5)
	check("stick.bank", craft.state.bank_deg > 3, true)
	craft.command("easy")
	check("easy.height", craft.command("height", 90.0), true)
	check("easy.heading", craft.command("heading", 35.0), true)
	check("easy.speed", craft.command("speed", 40.0), true)
	craft.advance(45.0)
	check("easy.altitude", craft.state.altitude_m, 90.0, 5.0)
	check("easy.course", craft.state.heading_deg, 35.0, 2.0)
	check("easy.airspeed", craft.state.airspeed_mps, 40.0, 2.0)
	check("easy.recovered", absf(craft.state.bank_deg) < 3.0, true)
	var fake := craft.snapshot()
	fake.surface = "deck"
	fake.deck_id = "shoal"
	check("restore.false_deck", craft.restore(fake), false)
	check("restore.no_unload_in_air", craft.command("deliver"), false)


func clocks() -> void:
	var common := {}
	for fps in [30, 60, 144]:
		var craft := Aircraft.new()
		craft.configure()
		craft.command("guide")
		for i in 2 * fps:
			craft.advance(1.0 / fps)
		if common.is_empty():
			common = craft.snapshot()
		check("clock.%d" % fps, craft.state.tick, 240)
		check("clock.position.%d" % fps, common.position_m == craft.state.position_m, true)
		check("clock.attitude.%d" % fps, common.attitude == craft.state.attitude, true)
		check("clock.fuel.%d" % fps, common.fuel_kg, craft.state.fuel_kg)
	var dry := Aircraft.new()
	dry.configure({"fuel_kg": 0.0007})
	var impulse_time: float = 0.0007 * 46000.0 / dry.state.available_thrust_n
	var events := []
	dry.command("throttle", 1.0)
	dry.advance(Aircraft.DT, func(name, at): events.append([name, at]))
	check("depletion.once", events.size(), 1)
	check("depletion.event", events[0][0], "Fuel exhausted")
	check("depletion.epoch", events[0][1], impulse_time, 1e-10)
	check("depletion.flow", dry.state.burned_kg, 0.0007, 1e-12)
	check("depletion.off", dry.state.thrust_n, 0.0)
	check("depletion.empty", dry.state.fuel_kg, 0.0)


func delivery() -> void:
	var craft := Aircraft.new()
	craft.configure()
	var mass: float = craft.state.mass_kg
	var cargo: float = craft.state.payload_kg
	var events := []
	var note := func(event, at): events.append([event, at])
	craft.command("guide")
	var highest := 0.0
	var bank := 0.0
	for i in 45:
		craft.advance(1.0, note)
		highest = maxf(highest, craft.state.position_m[2])
		bank = maxf(bank, absf(craft.state.bank_deg))
	check("takeoff", highest > 80.0, true)
	check("banked", bank > 10, true)
	check("retracted", craft.state.gear < 0.01, true)
	check("cross_track", craft.state.position_m[1] < -100, true)
	craft.advance(0.003, note)
	var copy := Aircraft.new()
	var saved := disk(craft.snapshot())
	check("restore", copy.restore(saved), true)
	var bad := saved.duplicate(true)
	bad.attitude = [0, 0, 0, 0]
	check("bad_quaternion", copy.restore(bad), false)
	bad = saved.duplicate(true)
	bad.fuel_kg += 0.25
	check("bad_mass", copy.restore(bad), false)
	check("reject_atomic", copy.state.tick, saved.tick)
	var later := []
	craft.advance(185.0, note)
	for i in 185:
		copy.advance(1.0, func(event, at): later.append([event, at]))
	var s := craft.state
	check("arrival", s.deck_id, "shoal")
	check("surface", s.surface, "deck")
	check("stopped", s.ground_speed_mps < 0.25, true)
	check("controlled_sink", s.touchdown_mps > 0.0 and s.touchdown_mps < 3.0, true)
	check("fuel_conservation", s.mass_kg + s.burned_kg, mass, 1e-7)
	check("autopilot_no_stall", s.stall_count, 0)
	check("same_clock", copy.state.tick, s.tick)
	check("same_fraction", copy.state.partial_tick, s.partial_tick, 1e-9)
	for i in 3:
		check("split.position.%d" % i, copy.state.position_m[i], s.position_m[i], 1e-4)
		check("split.velocity.%d" % i, copy.state.velocity_mps[i], s.velocity_mps[i], 1e-4)
	check("split.fuel", copy.state.fuel_kg, s.fuel_kg, 1e-7)
	check("split.events", events.filter(func(e): return e[1] > 45.0) == later, true)
	var names := events.map(func(e): return e[0])
	check("one_takeoff", names.count("Takeoff"), 1)
	check("arrival_event", names.has("Touchdown"), true)
	check("stop_event", names.has("Stopped"), true)
	check("deliver", craft.command("deliver"), true)
	check("aboard", s.payload_kg, 0.0)
	check("delivered", s.delivered_kg, cargo)
	check("duplicate", craft.command("deliver"), false)
	check("mass_final", s.mass_kg + s.burned_kg + s.delivered_kg, mass, 1e-7)
	check("return.command", craft.command("return"), true)
	craft.advance(210.0)
	check("return.home", craft.state.deck_id, "cairn")
	check("return.arrival", craft.state.ground_speed_mps < 0.25, true)
	check("return.travel", craft.state.heading_deg, 180.0, 1.0)
	check("return.ledger", craft.state.delivered_kg, cargo)


func diversion() -> void:
	var craft := Aircraft.new()
	craft.configure({"wind_mps": [-1.0, 1.5, 0.0]})
	craft.command("stall_demo")
	var events := []
	var note := func(event, _at): events.append(event)
	craft.advance(35.0, note)
	var peak := 0.0
	for i in 100:
		craft.advance(0.05, note)
		peak = maxf(peak, craft.state.alpha_deg)
	check("divert.deep_stall", peak > 20.0, true)
	craft.command("divert")
	craft.advance(230.0, note)
	check("divert.stall", events.has("Stall"), true)
	check("divert.recovery", events.has("Recovered"), true)
	check("divert.single_stall", events.count("Stall"), 1)
	check("divert.single_recovery", events.count("Recovered"), 1)
	check("divert.final", craft.state.stalled, false)
	check("divert.destination", craft.state.deck_id, "alder")
	check("divert.stopped", craft.state.ground_speed_mps < 0.25, true)


func power_loss() -> void:
	var craft := Aircraft.new()
	craft.configure()
	var cargo: float = craft.state.payload_kg
	var equipment: float = craft.state.equipment_kg
	var mass: float = craft.state.mass_kg
	craft.command("guide")
	craft.advance(45.0)
	check("loss.airborne", craft.state.surface, "air")
	var fuel: float = craft.state.fuel_kg
	craft.command("fail")
	craft.command("jettison")
	craft.advance(8.0)
	check("loss.thrust", craft.state.thrust_n, 0.0)
	check("loss.glide", craft.state.airspeed_mps > 25.0, true)
	check("loss.hardware", craft.state.lost_hardware_kg, equipment)
	craft.advance(130.0)
	check("loss.water", craft.state.surface, "water")
	check("loss.floating", craft.state.position_m[2] > 0, true)
	check("loss.no_burn", craft.state.fuel_kg, fuel)
	check("loss.recover", craft.command("recover"), true)
	check("loss.cargo", craft.state.recovered_kg, cargo)
	check("loss.ledger", craft.state.mass_kg + craft.state.burned_kg + cargo + equipment, mass, 1e-7)
	var old: Array = craft.state.position_m.duplicate()
	craft.command("restart")
	craft.command("throttle", 0.4)
	craft.advance(8.0)
	check("loss.water_travel", Axes.norm(Axes.subtract(craft.state.position_m, old)) > 8.0, true)
	check("loss.water_save", Aircraft.new().restore(disk(craft.snapshot())), true)
	craft.command("guide")
	craft.advance(35.0)
	check("loss.water_liftoff", craft.state.surface, "air")
	check("loss.water_climb", craft.state.altitude_m > 12.0, true)
	craft.advance(90.0)
	check("loss.destination", craft.state.deck_id, "shoal")
	check("loss.parked", craft.state.ground_speed_mps < 0.25, true)


func mechanics() -> void:
	var craft := Aircraft.new()
	craft.configure()
	var sample := craft.snapshot()
	sample.surface = "air"
	sample.deck_id = ""
	sample.position_m = [0.0, 0.0, 100000.0]
	sample.previous_position_m = sample.position_m.duplicate()
	sample.rates_rad_s = [0.15, 0.22, 0.33]
	check("vacuum.restore", craft.restore(sample), true)
	craft.advance(Aircraft.DT)
	var g := 2.4e13 / pow(1700000.0, 2)
	check("vacuum.acceleration", craft.state.vertical_mps, -g / 120.0, 1e-12)
	check("vacuum.position", craft.state.altitude_m, 100000.0 - 0.5 * g / 14400.0, 1e-10)
	check("vacuum.roll", craft.state.rates_rad_s[0], 0.15 + (12500.0-19200.0)*0.22*0.33/(9800*120), 1e-12)
	check("vacuum.pitch", craft.state.rates_rad_s[1], 0.22 + (19200.0-9800.0)*0.33*0.15/(12500*120), 1e-12)
	check("vacuum.yaw", craft.state.rates_rad_s[2], 0.33 + (9800.0-12500.0)*0.15*0.22/(19200*120), 1e-12)
	var q: Array = craft.state.attitude
	check("vacuum.unit", q[0]*q[0] + q[1]*q[1] + q[2]*q[2] + q[3]*q[3], 1.0, 1e-12)
	sample.velocity_mps = [1e308, 1e308, 0.0]
	check("restore.invalid_velocity", craft.restore(sample), false)
	check("restore.velocity_atomic", craft.state.tick, 1)
	craft.configure()
	sample = craft.snapshot()
	sample.surface = "water"
	sample.deck_id = ""
	var equilibrium := 1.25 - 3000.0 / (1025.0 * 7.2)
	sample.position_m = [1500.0, 0.0, equilibrium]
	sample.previous_position_m = sample.position_m.duplicate()
	check("buoyancy.restore", craft.restore(sample), true)
	craft.advance(Aircraft.DT)
	check("buoyancy.volume", craft.state.displaced_m3, 3000.0/1025.0, 1e-10)
	check("buoyancy.force", craft.state.normal_n, 3000.0*9.375, 1e-7)
	craft.advance(3.0)
	check("buoyancy.stable", craft.state.altitude_m, equilibrium, 1e-5)


func edge_cases() -> void:
	var craft := Aircraft.new()
	craft.configure()
	check("idle.unpowered_mode", craft.command("glide"), true)
	craft.advance(1.0)
	check("idle.no_departure", craft.state.thrust_n, 0.0)
	check("idle.no_consumption", craft.state.burned_kg, 0.0)
	craft.configure()
	craft.command("guide")
	craft.advance(4.0)
	craft.command("fail")
	craft.advance(4.0)
	check("idle.abort_takeoff", craft.state.ground_speed_mps < 0.2, true)
	check("idle.abort_brake", craft.state.brake, 1.0)
	check("idle.valid_save", Aircraft.new().restore(disk(craft.snapshot())), true)
	check("idle.wind_overflow", craft.command("wind_x", 1e308), false)
	check("idle.wind_atomic", craft.state.wind_mps[0], 0.0)
	check("idle.design_overflow", craft.configure({"wind_mps": [1e308, 1e308, 1e308]}), false)
	craft.configure()
	craft.advance(1.0)
	check("idle.load", craft.state.get("load_g", -1.0), 1.0, 0.02)
	check("idle.compression", craft.state.get("compression_m", 0.0) > 0.0, true)
	var clean: float = craft.state.get("stall_speed_mps", 0.0)
	craft.command("flaps", 1.0)
	craft.advance(3.0)
	check("idle.flap_speed", craft.state.get("stall_speed_mps", 0.0) < clean, true)
	check("idle.valve", craft.command("throttle", 0.5), true)
	check("idle.thrust", craft.state.thrust_n, craft.state.available_thrust_n * 0.5, 1e-8)
	check("idle.conservation", craft.state.get("mass_flow_kg_s", -1.0), craft.state.thrust_n / 46000.0, 1e-10)
	check("idle.handoff", craft.command("deliver"), true)
	var wrong := craft.snapshot()
	wrong.delivery_deck = "unknown"
	check("idle.receipt", craft.restore(wrong), false)


func anchor() -> void:
	var model := Aircraft.new()
	model.configure({"wind_mps": [-2.0, 5.0, 0.0]})
	check("anchor.new", model.command("secure"), true)
	if not model.state.get("secured", false):
		return
	var initial := model.snapshot()
	model.advance(0.003)
	var days := 500 * 86400
	model.advance(days)
	check("anchor.clock", model.state.tick, days * 120)
	check("anchor.partial", model.state.partial_tick, 0.36, 1e-10)
	check("anchor.no_drift", model.state.position_m == initial.position_m, true)
	check("anchor.no_turn", model.state.attitude == initial.attitude, true)
	check("anchor.no_burn", model.state.fuel_kg, initial.fuel_kg)
	check("anchor.wind", model.state.airspeed_mps, sqrt(29.0), 1e-10)
	check("anchor.save", model.restore(disk(model.snapshot())), true)
	check("anchor.saved_on", model.state.secured, true)
	var fake := model.snapshot()
	fake.velocity_mps[1] = 0.01
	check("anchor.corrupt_velocity", model.restore(fake), false)
	fake = model.snapshot()
	fake.position_m[2] += 1000.0
	check("anchor.corrupt_pose", model.restore(fake), false)
	check("anchor.release", model.command("release"), true)
	check("anchor.released", model.state.secured, false)
	model.advance(1.0)
	check("anchor.unrestrained", model.state.position_m != initial.position_m, true)
	var drift := model.snapshot()
	check("anchor.manual", model.command("secure"), true)
	for i in 3:
		check("anchor.impulse.%d" % i, model.state.anchor_impulse_ns[i], -drift.mass_kg * drift.velocity_mps[i], 1e-10)
		check("anchor.turn.%d" % i, model.state.anchor_angular_impulse_nms[i],
			-drift.design.inertia_kgm2[i] * drift.rates_rad_s[i], 1e-10)
	check("anchor.same_location", model.state.position_m == drift.position_m, true)
	check("anchor.guide", model.command("guide"), true)
	check("anchor.departure", model.state.secured, false)
	model.advance(25.0)
	check("anchor.flies_after_skip", model.state.surface, "air")
	var flight := model.snapshot()
	check("anchor.no_air_capture", model.command("secure"), false)
	check("anchor.atomic_reject", model.state == flight, true)
	fake = flight.duplicate(true)
	fake.secured = true
	check("anchor.invalid_air", model.restore(fake), false)
	for key in ["secured", "auto_secure", "anchor_impulse_ns", "anchor_angular_impulse_nms"]:
		flight.erase(key)
	check("anchor.legacy", model.restore(disk(flight)), true)
	check("anchor.legacy_default", model.state.auto_secure or model.state.secured, false)
	check("anchor.opt_in", model.command("auto_secure", 1.0), true)
	var events := []
	var note := func(event, at): events.append([event, at])
	model.advance(180.0, note)
	check("anchor.guided", model.state.secured, true)
	check("anchor.deck", model.state.deck_id, "shoal")
	check("anchor.one", events.filter(func(e): return e[0] == "Secured").size(), 1)
	check("anchor.before_end", events[-1][1] < model.state.elapsed_s, true)
	check("anchor.cargo", model.command("deliver"), true)
	check("anchor.cargo_held", model.state.secured, true)
	check("anchor.persist_assist", model.restore(disk(model.snapshot())) and model.state.auto_secure, true)
	if model.state.secured:
		model.advance(days)
		check("anchor.remains", model.state.deck_id, "shoal")
	model.command("return")
	check("anchor.return", model.state.secured, false)
	model.advance(45.0)
	model.command("fail")
	model.advance(100.0)
	check("anchor.water", model.state.surface, "water")
	check("anchor.cargo_gone", model.state.payload_kg, 0.0)
	check("anchor.rescue", model.command("secure"), true)
	check("anchor.mooring_save", model.restore(disk(model.snapshot())), true)
	var water := model.snapshot()
	if model.state.secured:
		model.advance(days)
		check("anchor.no_sea_drift", model.state.position_m == water.position_m, true)
	model.command("restart")
	model.command("throttle", 0.5)
	check("anchor.taxi", model.state.secured, false)
	model.advance(4.0)
	check("anchor.taxi_motion", model.state.ground_speed_mps > 1, true)
	model.configure()
	model.command("auto_secure", 1.0)
	model.command("guide")
	model.advance(45.0)
	model.command("fail")
	model.advance(53.0)
	model.command("recover")
	model.advance(360.0)
	check("anchor.water_auto", model.state.secured, true)
	check("anchor.water_auto_mass", model.state.recovered_kg, 500.0)
