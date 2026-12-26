extends "res://tests/flightline.gd"
## Exercise the same assembly, range, pilot handovers and file boundary
## that the sandbox uses. No pose injection or independent solver clock.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const Approach = preload("res://core/flightline/approach.gd")
const Aircraft = preload("res://core/aeronautics/pilot.gd")
const CIRCUIT := {"mode": "circuit"}
const AIR := "Aircraft  /  "


func _initialize() -> void:
	var fresh := Line.new()
	check("aircraft.present", fresh.has_method("fly_aircraft") and fresh.has_method("aircraft"), true)
	if not failed:
		var args := OS.get_cmdline_user_args()
		if args.is_empty() or args.has("aircraft_controls"):
			_controls()
		if args.is_empty() or args.has("aircraft_ownership"):
			_handover()
			_berths()
			_interrupt()
		if args.is_empty() or args.has("aircraft_records"):
			_records()
			_shared_clock()
			_stop_sample()
		if args.is_empty() or args.has("aircraft_circuit"):
			_circuit()
	print("DONE ", count)
	quit(1 if failed else 0)


func _controls() -> void:
	var shop := Workshop.new()
	var line := shop.line
	check("pilot.empty", line.aircraft() == null, true)
	check("pilot.unavailable", line.fly_aircraft("engage", CIRCUIT), false)
	check("pilot.design", shop.library.example("swift"), true)
	check("pilot.rollout", shop.rollout(), true)
	check("pilot.default", line.control_owner(), "manual")
	check("pilot.old_schema", shop.snapshot().schema, Workshop.VERSION)
	var before: Dictionary = line.active().snapshot()
	check("pilot.engage", line.fly_aircraft("engage", CIRCUIT), true)
	check("pilot.passive", line.active().snapshot() == before, true)
	check("pilot.initial", line.aircraft().status, "Launch roll")
	check("pilot.label", line.current().events.back().kind, AIR + "Launch roll")
	check("pilot.owner", line.control_owner(), "aircraft")
	check("pilot.schema", line.snapshot().schema, "flightline/5")
	check("pilot.workshop", shop.snapshot().schema, "vela-workshop/5")
	check("pilot.no_step", line.advance_to(0.0), true)
	check("pilot.still", line.active().snapshot() == before, true)
	reopen(line, "pilot.ready")
	check("pilot.start", line.fly_aircraft("stage"), true)
	check("pilot.stage_releases", line.control_owner(), "manual")
	check("pilot.exhausted", line.active().state.stage, -1)
	check("pilot.confirm", line.current().events.any(func(e): return e.kind == AIR + "Released"), true)
	check("pilot.rearm", line.fly_aircraft("engage", CIRCUIT), true)
	check("pilot.observe", line.command("analysis", 1.0), true)
	check("pilot.hold", line.aircraft().active(), true)
	check("pilot.go", line.advance_to(2.003125), true)
	var s: Dictionary = line.active().state
	check("pilot.use", s.burned_kg > 0.0 and s.thrust_n > 0.0 and s.contact_count == 3, true)
	check("pilot.unobserve", line.command("analysis", 0.0), true)
	var stable: Dictionary = line.snapshot()
	var bad := {"absent": {}, "nonstring": {"mode": 1}, "unsupported": {"mode": "unknown"},
		"unknown": {"mode": "cruise", "wrong": {}}, "options": {"mode": "cruise", "options": []},
		"field": {"mode": "circuit", "options": {"auto_stage": true}},
		"speed": {"mode": "circuit", "options": {"airspeed_mps": -1.0}},
		"finite": {"mode": "approach", "options": {"heading_deg": NAN}}}
	for key in bad:
		check("pilot.deny." + key, line.fly_aircraft("engage", bad[key]), false)
		check("pilot.unchanged." + key, line.snapshot() == stable and not line.reason.is_empty(), true)
	check("pilot.unknown", line.fly_aircraft("next"), false)
	check("pilot.stage_args", line.fly_aircraft("stage", CIRCUIT), false)
	check("pilot.cancel_args", line.fly_aircraft("cancel", CIRCUIT), false)
	check("pilot.no_next", line.fly_aircraft("stage"), false)
	check("pilot.denied_stick", line.command("pitch", 2.0), false)
	check("pilot.denied_ascent", line.guide(-1.0), false)
	check("pilot.denied_target", line.steer("engage", {"mode": "target", "target_id": 41}), false)
	check("pilot.denied_queue", line.burn("arm"), false)
	check("pilot.undisturbed", line.snapshot() == stable, true)
	check("pilot.exclusive", line.current().steering_count(), 1)
	var held: Dictionary = s.controls.duplicate()
	check("pilot.cancel", line.fly_aircraft("cancel"), true)
	check("pilot.back", line.control_owner(), "manual")
	for key in ["throttle", "gear", "brake", "flap"]:
		check("pilot.retain." + key, s.controls[key], held[key])
	for key in ["pitch", "roll", "yaw", "damping"]:
		check("pilot.neutral." + key, s.controls[key], 0.0)
	check("pilot.normal", shop.snapshot().schema, Workshop.VERSION)
	reopen(line, "pilot.released")
	var manual := {"pitch": 0.27, "roll": -0.5, "yaw": 0.3, "damping": 0.82,
		"throttle": 0.75, "flap": 0.25, "brake": 0.55, "gear": 0.0}
	for key in manual:
		check("stick.engage." + key, line.fly_aircraft("engage", CIRCUIT), true)
		check("stick.apply." + key, line.command(key, manual[key]), true)
		check("stick.release." + key, line.control_owner(), "manual")
		check("stick.value." + key, line.active().state.controls[key], manual[key])
	check("stick.repeat", line.fly_aircraft("engage", CIRCUIT), true)
	check("stick.cut", line.command("cut"), true)
	check("stick.closed", line.active().state.controls.throttle, 0.0)
	check("stick.back", line.control_owner(), "manual")
	reopen(line, "stick.saved")


func _reload(shop: Workshop, name: String) -> void:
	var path := "user://aircraft-range.json"
	var snapshot := shop.snapshot()
	var old := shop.line
	check(name + ".write", Checkpoint.write(path, shop), true)
	check(name + ".load", Checkpoint.read(path, shop), true)
	check(name + ".replace", shop.line != old, true)
	check(name + ".exact", shop.snapshot() == snapshot, true)
	check(name + ".stamp", shop.line.aircraft().matches(shop.line.active()), true)


func _to(shop: Workshop, name: String, age_s: float, phase: String) -> Dictionary:
	var line := shop.line
	check(name + ".advance", line.advance_to(line.current().epoch_s + age_s), true)
	check(name + ".local", line.active().state.elapsed_s, age_s)
	check(name + ".status", line.aircraft().status, phase)
	check(name + ".owner", line.control_owner(), "manual" if phase == "Parked" else "aircraft")
	return line.aircraft().view(line.active())


func _circuit() -> void:
	var shop := Workshop.new()
	const EPOCH := 623.125
	check("sortie.epoch", shop.line.advance_to(EPOCH), true)
	check("sortie.design", shop.library.example("swift"), true)
	check("sortie.rollout", shop.rollout(), true)
	check("sortie.start", shop.line.current().epoch_s, EPOCH)
	var initial: float = shop.line.active().state.mass_kg
	check("sortie.ignite", shop.line.fly_aircraft("stage"), true)
	check("sortie.auto", shop.line.fly_aircraft("engage", CIRCUIT), true)
	var roll := _to(shop, "sortie.roll", 5.0, "Launch roll")
	check("sortie.contact", roll.contact_count, 3)
	check("sortie.thrust", shop.line.active().state.thrust_n > 0.0 and roll.burned_kg > 0.0, true)
	var climb := _to(shop, "sortie.climb", 12.0, "Climb")
	check("sortie.rising", climb.altitude_m > 12.0 and climb.climb_mps > 0.0, true)
	check("sortie.stow", climb.controls.gear, 0.0)
	check("sortie.free", climb.contact_count, 0)
	var level := _to(shop, "sortie.level", 45.0, "Cruise")
	check("sortie.altitude", level.altitude_m, 150.0, 5.0)
	check("sortie.airspeed", level.airspeed_mps, 65.0, 2.0)
	var bank := _to(shop, "sortie.turn", 60.03125, "Crosswind")
	check("sortie.bank", bank.bank_deg, 32.0, 0.5)
	check("sortie.gap", bank.cross_m > 200.0 and not bank.over, true)
	check("sortie.partial", shop.line.active().state.partial_tick, 0.75)
	check("sortie.trim", not shop.line.aircraft().snapshot().trim.is_empty(), true)
	var other := Line.new()
	check("sortie.fork", other.restore(shop.line.snapshot()), true)
	_reload(shop, "sortie.bank_file")
	_to(shop, "sortie.crab", 67.0, "Crosswind")
	var sliced := true
	for dt in [0.0009765625, 1.0078125, 0.0625, 0.5, 2.25]:
		sliced = sliced and other.advance(dt)
	check("sortie.clock", sliced and other.advance(EPOCH + 67.0 - other.clock_s), true)
	check("sortie.identical", shop.line.snapshot() == other.snapshot(), true)
	var down := _to(shop, "sortie.down", 130.0, "Downwind")
	check("sortie.track", absf(down.track_deg), 180.0, 0.5)
	var base := _to(shop, "sortie.base", 205.0, "Base")
	check("sortie.inbound", base.cross_mps < -40.0, true)
	var final := _to(shop, "sortie.final", 280.0, "Final")
	check("sortie.slope", rad_to_deg(atan2(-final.climb_mps, final.along_mps)), 3.2, 0.05)
	check("sortie.centre", final.cross_m, 0.0, 0.5)
	check("sortie.gear", final.controls.gear, 1.0)
	check("sortie.flap", final.controls.flap > 0.0, true)
	_reload(shop, "sortie.final_file")
	var flare := _to(shop, "sortie.flare", 317.0, "Flare")
	check("sortie.descent", flare.climb_mps > final.climb_mps and flare.climb_mps < 0.0, true)
	check("sortie.clear", flare.wheel_gap_m > 0.0 and flare.wheel_gap_m < 2.0, true)
	_reload(shop, "sortie.flare_file")
	var braking := _to(shop, "sortie.braking", 322.0, "Rollout")
	check("sortie.wheels", braking.contact_count, 3)
	check("sortie.idle", braking.controls.throttle, 0.0)
	check("sortie.slow", braking.controls.brake > 0.0 and braking.ground_mps < 36.0, true)
	_reload(shop, "sortie.rollout_file")
	var parked := _to(shop, "sortie.stop", 331.125, "Parked")
	var line := shop.line
	check("sortie.release", line.aircraft().active(), false)
	check("sortie.untethered", line.active().state.secured, false)
	check("sortie.support", parked.contact_count, 3)
	check("sortie.rest", parked.ground_mps, 0.0, 0.12)
	check("sortie.brake", parked.controls.brake, 1.0)
	check("sortie.impact", parked.impact_mps > 0.0 and parked.impact_mps < 2.0, true)
	check("sortie.strip", parked.over and parked.remaining_m > 1400.0, true)
	check("sortie.fuel", parked.burned_kg > 20.0 and parked.burned_kg < 30.0, true)
	check("sortie.mass", initial - parked.mass_kg, parked.burned_kg, 1e-8)
	check("sortie.tank", parked.fuel_kg + parked.burned_kg, 500.0, 1e-8)
	var phases := []
	var contacts := []
	var at := -1.0
	for event in line.current().events:
		if event.kind.begins_with(AIR):
			phases.append(event.kind.trim_prefix(AIR))
			at = event.time
		elif event.kind in ["Liftoff", "Touchdown"]:
			contacts.append(event.kind)
	check("sortie.log", phases, Aircraft.Course.ROUTE)
	check("sortie.contacts", contacts, ["Liftoff", "Touchdown"])
	check("sortie.parked", at, line.aircraft().released_s)
	check("sortie.remainder", at < parked.elapsed_s and at > braking.elapsed_s, true)
	check("sortie.time", line.clock_s, EPOCH + 331.125)
	check("sortie.back", shop.snapshot().schema, Workshop.VERSION)
	check("sortie.compact", not line.snapshot().flights[0].has("aircraft"), true)
	reopen(line, "sortie.saved")
	check("sortie.remember", line.current().events.back().time, at)
	check("sortie.entry", line.current().events.back().kind, AIR + "Parked")
	print("Swift events ", line.current().events, "  fuel used ", parked.burned_kg,
		"  impact ", parked.impact_mps, "  along ", parked.along_m, "  cross ", parked.cross_m)


func _handover() -> void:
	var line := Line.new()
	check("transfer.rollout", line.launch(Library.new().bench.snapshot()), true)
	check("transfer.depart", line.guide(150000.0), true)
	check("transfer.rise", line.advance(1.0), true)
	check("transfer.power", line.active().state.controls.throttle > 0.0, true)
	var launch := line.snapshot()
	check("transfer.refused", line.fly_aircraft("engage", {"mode": "bad"}), false)
	check("transfer.preserved", line.snapshot() == launch, true)
	check("transfer.from_guide", line.fly_aircraft("engage", CIRCUIT), true)
	check("transfer.stamp", line.aircraft().matches(line.active()), true)
	check("transfer.single", line.current().steering_count(), 1)
	check("transfer.ascent_off", line.computer().active(), false)
	check("transfer.neutral", line.active().state.controls.throttle, 0.0)
	check("transfer.attitude", line.steer("engage", {"mode": "hold"}), true)
	check("transfer.hold", line.control_owner(), "attitude")
	check("transfer.off", line.aircraft().active(), false)
	check("transfer.hold_only", line.current().steering_count(), 1)
	var cruise := {"mode": "cruise", "options": {"airspeed_mps": 50.0, "heading_deg": 120.0}}
	check("transfer.reclaim", line.fly_aircraft("engage", cruise), true)
	check("transfer.hold_off", line.attitude().active(), false)
	check("transfer.heading", line.aircraft().snapshot().options.heading_deg, 120.0)
	check("transfer.guide", line.guide(145000.0), true)
	check("transfer.guide_only", line.computer().active() and not line.aircraft().active(), true)
	check("transfer.cancel_other", line.fly_aircraft("cancel"), true)
	check("transfer.still_guided", line.control_owner(), "ascent")
	check("transfer.auto", line.fly_aircraft("engage", CIRCUIT), true)
	check("transfer.stage", line.fly_aircraft("stage"), true)
	check("transfer.clear", line.current().steering_count(), 0)
	check("transfer.separate", line.pieces().size(), 2)
	check("transfer.new", line.fly_aircraft("engage", CIRCUIT), true)
	check("transfer.observer", line.select(0, 1), true)
	check("transfer.detached", line.aircraft() == null and line.control_owner() == "detached", true)
	var focused := line.snapshot()
	for action in ["engage", "stage", "cancel"]:
		check("transfer.guard." + action, line.fly_aircraft(action, CIRCUIT if action == "engage" else {}), false)
	check("transfer.unchanged", line.snapshot() == focused, true)
	check("transfer.separate_stick", line.command("pitch", -0.1), true)
	check("transfer.background", line.current().aircraft.active(), true)
	check("transfer.watched", line.advance_to(1.03125), true)
	check("transfer.both", line.active().state.elapsed_s, line.pieces()[0].state.elapsed_s)
	reopen(line, "transfer.focus")
	check("transfer.primary", line.select(0), true)
	check("transfer.manual", line.command("manual"), true)
	check("transfer.released", line.control_owner(), "manual")
	reopen(line, "transfer.released")


func _berths() -> void:
	var line := Line.new()
	check("link.rehearse", line.rehearse(), true)
	var pair := line.snapshot()
	check("link.refuse", line.fly_aircraft("engage", {"mode": "approach", "options": {"slope_deg": 0.0}}), false)
	check("link.unchanged", line.snapshot() == pair, true)
	check("link.transfer", line.fly_aircraft("engage", CIRCUIT), true)
	check("link.both", not line.berthing(1) and not line.berthing(2), true)
	check("link.held", line.aircraft().matches(line.active()), true)
	check("link.renegotiate", line.pair_flights(1, 2), true)
	check("link.only", not line.aircraft().active() and line.control_owner() == "berthing", true)
	check("link.guide", line.berth("guide"), true)
	check("link.dock", line.advance_to(22.0), true)
	check("link.joint", line.control_owner(), "locked")
	var lock := line.snapshot()
	check("link.protect", line.fly_aircraft("engage", CIRCUIT), false)
	check("link.protect_stage", line.fly_aircraft("stage"), false)
	check("link.still", lock == line.snapshot(), true)
	# A well-formed independent pilot cannot take a locked primary on load.
	var competing := Aircraft.new()
	check("link.candidate", competing.engage(line.active(), "circuit"), true)
	var split := lock.duplicate(true)
	split.schema = Line.AIRCRAFT
	split.flights[0].aircraft = competing.snapshot()
	split.flights[0].events.append({"kind": AIR + competing.status, "body": 0, "time": line.clock_s})
	check("link.dual", line.restore(split), false)
	check("link.intact", line.snapshot() == lock, true)
	check("link.release", line.berth("release"), true)
	check("link.end", line.berth("end"), true)
	# A pending two-vehicle approach calculation is stale even when the
	# new command has yet to move a wheel or advance the clock.
	var desk := Approach.new()
	check("link.plan", desk.attach(line, 1, 2, 0, 0), true)
	var request := desk.prepare(1.0, 50.0, 30.0)
	check("link.prepare", request.is_valid(), true)
	var before: Dictionary = line.active().snapshot()
	check("link.retake", line.fly_aircraft("engage", CIRCUIT), true)
	check("link.stationary", line.active().snapshot() == before, true)
	check("link.stale", desk.receive(request.call(func(): return true)), false)
	check("link.changed", desk.reason, Approach.STALE)
	var node := {"epoch_s": 26.0, "forward_mps": 0.6, "outward_mps": 0.0, "normal_mps": 0.0}
	check("link.edit", line.burn("add", node), true)
	check("link.retained", line.control_owner(), "aircraft")
	check("link.arm", line.burn("arm"), true)
	check("link.single", line.burns().active() and not line.aircraft().active(), true)
	var queue := line.snapshot()
	check("link.invalid", line.fly_aircraft("engage", {"mode": "bad"}), false)
	check("link.preserved", line.snapshot() == queue, true)
	check("link.reclaim", line.fly_aircraft("engage", CIRCUIT), true)
	check("link.cancelled", not line.burns().active() and line.aircraft().matches(line.active()), true)
	check("link.one", line.current().steering_count(), 1)
	reopen(line, "link.taken")


func _interrupt() -> void:
	# Hand over during real propellant flow. The maneuver queue owns
	# the delivered impulse even though another pilot now has the stick.
	var line := Line.new()
	var level := {"pitch_deg": 0.0, "yaw_deg": 0.0, "roll_deg": 0.0,
		"right_mps": 0.0, "up_mps": 0.0, "closure_mps": 0.0}
	var node := {"epoch_s": 0.0, "forward_mps": 5.0, "outward_mps": 0.0, "normal_mps": 0.0}
	check("interrupt.pair", line.rehearse({}, {}, 0, 0, level), true)
	check("interrupt.leave", line.berth("end"), true)
	check("interrupt.add", line.burn("add", node), true)
	check("interrupt.arm", line.burn("arm"), true)
	check("interrupt.pulse", line.advance_to(0.5), true)
	var spent: float = line.active().state.burned_kg
	check("interrupt.propellant", spent > 0.0, true)
	check("interrupt.take", line.fly_aircraft("engage", CIRCUIT), true)
	check("interrupt.complete", line.burns().status, "Interrupted")
	check("interrupt.held", line.aircraft().matches(line.active()), true)
	var history: Array = line.burns().snapshot().history
	check("interrupt.receipt", history.size(), 1)
	if history:
		check("interrupt.mass", history[0].used_kg, spent, 1e-10)
		check("interrupt.stop", history[0].ended_s, 0.5)
		check("interrupt.delivered", history[0].achieved_mps > 0.0, true)
	check("interrupt.spent", line.active().state.burned_kg, spent)
	reopen(line, "interrupt.transfer")


func _records() -> void:
	var shop := Workshop.new()
	var line := shop.line
	check("record.design", shop.library.example("swift"), true)
	check("record.launch", shop.rollout(), true)
	check("record.light", line.command("stage"), true)
	check("record.delay", line.advance_to(0.203125), true)
	var site := {"up": [0.0, 1.0, 0.0], "forward": [0.0, 0.0, -1.0]}
	var request := {"mode": "circuit", "options": {"runway": site}}
	check("record.arm", line.fly_aircraft("engage", request), true)
	site.forward[2] = 0.5
	check("record.own_settings", line.aircraft().snapshot().options.runway.forward[2], -1.0)
	check("record.advance", line.advance_to(12.03125), true)
	check("record.climb", line.aircraft().status, "Climb")
	var stored := line.snapshot()
	var slice: Dictionary = line.aircraft().snapshot()
	slice.stamp.hardware.clear()
	slice.options.runway.forward.clear()
	check("record.isolated", line.snapshot() == stored, true)
	reopen(line, "record.wire")
	var hold := Line.Flight.Attitude.new()
	check("record.alternate", hold.engage(line.active(), "hold"), true)
	for id in ["schema", "null", "empty", "stripped", "downgrade", "stale", "hardware", "phase",
			"timing", "engine", "controls", "angle", "path", "absent", "history", "start", "tag", "dual"]:
		var broken := stored.duplicate(true)
		var entry: Dictionary = broken.flights[0]
		match id:
			"schema": broken.schema = Line.VERSION
			"null": entry.aircraft = null
			"empty": entry.aircraft.clear()
			"stripped": entry.erase("aircraft")
			"downgrade":
				entry.erase("aircraft")
				broken.schema = Line.VERSION
			"stale": entry.aircraft.stamp.phase = 0.0
			"hardware": entry.aircraft.stamp.hardware.pop_back()
			"phase": entry.aircraft.phase = "Cruise"
			"timing": entry.aircraft.next_tick += 1
			"engine": entry.aircraft.stamp.stage += 1
			"controls": entry.aircraft.stamp.controls.throttle += 0.01
			"angle": entry.aircraft.trim.alpha = NAN
			"path": entry.aircraft.options.runway.up[0] = 1.0
			"absent": entry.events.pop_back()
			"history": entry.events.back().kind = AIR + "Parked"
			"start": entry.events[2].time += 0.01
			"tag": entry.events[2].kind = AIR + "Unknown"
			"dual":
				entry.attitude = hold.snapshot()
				entry.events.append({"kind": Line.Flight.AIM + "Hold", "body": 0, "time": line.clock_s})
		check("record.reject." + id, line.restore(broken), false)
		check("record.atomic." + id, line.snapshot() == stored, true)
	var full := shop.snapshot()
	var mismatch := full.duplicate(true)
	mismatch.schema = Workshop.VERSION
	check("record.outer", shop.restore(mismatch), false)
	check("record.kept", shop.snapshot() == full, true)
	check("record.cancel", line.fly_aircraft("cancel"), true)
	var normal := line.snapshot()
	var stale := normal.duplicate(true)
	stale.schema = Line.AIRCRAFT
	check("record.redundant", line.restore(stale), false)
	var lost := normal.duplicate(true)
	lost.flights[0].events.pop_back()
	check("record.no_release", line.restore(lost), false)
	check("record.still", line.snapshot() == normal, true)


func _shared_clock() -> void:
	var shop := Workshop.new()
	var line := shop.line
	check("traffic.start", line.advance_to(10782000.0), true)
	check("traffic.first", shop.rollout(), true)
	check("traffic.offset", line.advance(0.003125), true)
	check("traffic.swift", shop.library.example("swift"), true)
	check("traffic.second", shop.rollout(), true)
	check("traffic.jet", line.fly_aircraft("stage"), true)
	check("traffic.auto", line.fly_aircraft("engage", CIRCUIT), true)
	check("traffic.pair", line.rehearse(), true)
	check("traffic.select", line.select(0), true)
	check("traffic.track", line.steer("engage", {"mode": "target", "target_id": 2}), true)
	check("traffic.all", line.advance(0.265625), true)
	check("traffic.outer", shop.snapshot().schema, Workshop.AIRCRAFT)
	check("traffic.inner", line.snapshot().schema, Line.AIRCRAFT)
	var downgraded := line.snapshot()
	downgraded.schema = Line.STEERING
	check("traffic.downgrade", line.restore(downgraded), false)
	check("traffic.links", line.berth_ids(3), [3, 4])
	check("traffic.still", line.control_owner(), "attitude")
	check("traffic.other", line.flights[1].aircraft.matches(line.flights[1].bodies[0]), true)
	reopen(line, "traffic.mixed")
	check("traffic.resume", line.advance_to(line.clock_s + 0.03125), true)
	check("traffic.switch", line.select(1), true)
	check("traffic.current", line.control_owner(), "aircraft")
	var old := line.snapshot()
	# Direct updates bypass the range. Preflight every owner before
	# advancing the first launch, even if a later one is stale.
	check("traffic.divert", line.active().command("pitch", 0.2), true)
	var changed := line.snapshot()
	check("traffic.stale", line.advance_to(line.clock_s + 0.5), false)
	check("traffic.frozen", line.snapshot() == changed, true)
	check("traffic.manual", line.command("manual"), true)
	check("traffic.ordinary", shop.snapshot().schema, Workshop.STEERING)
	check("traffic.continue", line.advance(0.125), true)
	reopen(line, "traffic.pointing")
	check("traffic.before", line.restore(old), true)
	check("traffic.overlap", line.computer().engage(line.active(), 150000.0), true)
	var dual := line.snapshot()
	check("traffic.two", line.advance(0.25), false)
	check("traffic.unmoved", line.snapshot() == dual, true)
	check("traffic.recover", line.command("manual"), true)
	check("traffic.single", line.current().steering_count(), 0)
	check("traffic.return", line.select(0), true)
	check("traffic.deselect", line.steer("cancel"), true)
	check("traffic.link_only", shop.snapshot().schema, Workshop.COUPLED)
	reopen(line, "traffic.historical")


func _stop_sample() -> void:
	var shop := Workshop.new()
	var line := shop.line
	check("hold.design", shop.library.example("swift"), true)
	check("hold.rollout", shop.rollout(), true)
	check("hold.fraction", line.advance_to(0.003125), true)
	check("hold.approach", line.fly_aircraft("engage", {"mode": "approach"}), true)
	check("hold.roll", line.aircraft().status, "Rollout")
	reopen(line, "hold.active")
	check("hold.skip", line.advance_to(0.25), true)
	check("hold.stopped", line.aircraft().status, "Parked")
	check("hold.release", line.aircraft().released_s, 0.0)
	check("hold.log", line.current().events.back().kind, AIR + "Parked")
	check("hold.sample", line.current().events.back().time, 0.0)
	check("hold.elapsed", line.active().state.elapsed_s, 0.25)
	check("hold.idle", line.active().state.stage, 0)
	reopen(line, "hold.after")
