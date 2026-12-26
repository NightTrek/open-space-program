extends "res://tests/flightline.gd"
## A dry participant can remain passive while the other flies the rescue.
## Solver events belong to the hull that experienced them.
const Pair = preload("res://core/berthing/pair.gd")
const Patch = preload("res://core/astrodynamics/patch.gd")
const System = Patch.System
const F = System.F
const LEVEL := {"pitch_deg": 0.0, "yaw_deg": 0.0, "roll_deg": 0.0, "right_m": 0.0,
	"up_m": 0.0, "right_mps": 0.0, "up_mps": 0.0, "closure_mps": 0.07, "gap_m": 0.002}


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("coupled_escape"):
		_escape()
		return
	if OS.get_cmdline_user_args().has("coupled_passage"):
		_passage()
		return
	_rescue()
	_motor(false)
	_motor(true)
	_offset("half", 0.0625, 0.001)
	_offset("other", 0.02083, 0.001)
	_offset("load", 0.0625, 0.000825)
	# After two hours, converting tick 983045 to seconds and back rounds
	# below its integer boundary. Use an older receiver to exercise that.
	_offset("older", 983044.5 / 120.0, 0.001, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _empty_events(flight) -> Array:
	return flight.events.filter(func(e): return e.kind == "Fuel depleted")


func _rescue() -> void:
	var empty := Pair.Kit.blueprint(true)
	var full := Pair.Kit.blueprint(true)
	check("rescue_dry.fill", empty.edit(1, {"fill": 0.00005}), true)
	var line := Line.new()
	var setup := {"gap_m": 14.0, "right_m": -0.8, "up_m": 0.65, "phase_rad": 0.2}
	check("rescue_dry.start", line.rehearse(empty.snapshot(), full.snapshot(), 2, 2, setup), true)
	check("rescue_dry.guide", line.berth("guide"), true)
	check("rescue_dry.open", line.advance_to(0.03125), true)
	var state := line.berthing().view()
	check("rescue_dry.four_nozzles", state.valves, {"7": 1.0, "8": 1.0, "11": 1.0, "12": 1.0})
	check("rescue_dry.unspent", state.fuel_kg > 0.0, true)
	check("rescue_dry.no_early_event", _empty_events(line.flights[0]).size(), 0)
	var other := Line.new()
	check("rescue_dry.before", other.restore(line.snapshot()), true)
	check("rescue_dry.after", line.advance_to(0.0625), true)
	state = line.berthing().view()
	check("rescue_dry.empty", state.fuel_kg, 0.0)
	check("rescue_dry.limited", state.used_kg, 0.01415, 1e-12)
	check("rescue_dry.no_brakes", state.braking_mps2, 0.0)
	check("rescue_dry.no_stop", state.brake_distance_m == null, true)
	var events := _empty_events(line.flights[0])
	check("rescue_dry.warning", events.size(), 1)
	if events:
		# Integral of full command through two pairs of first-order valves.
		var t: float = events[0].time
		var darter := (2.0 * 95 / 2110) * (t - 0.018 * (1.0 - exp(-t / 0.018)))
		var minnow := (2.0 * 320 / 2200) * (t - 0.021 * (1.0 - exp(-t / 0.021)))
		check("rescue_dry.exact", darter + minnow, 0.01415, 1e-12)
		check("rescue_dry.body", events[0].body, 0)
	check("rescue_dry.passive", _empty_events(line.flights[1]).size(), 0)
	check("rescue_dry.private", state.events.size(), 1)
	reopen(line, "rescue_dry.off")
	check("rescue_dry.repeat", line.advance_to(2.0), true)
	check("rescue_dry.unbroken", other.advance_to(2.0), true)
	check("rescue_dry.partition", line.snapshot() == other.snapshot(), true)
	check("rescue_dry.no_extra", _empty_events(line.flights[0]).size(), 1)
	check("rescue_dry.end", line.berth("end"), true)
	var bodies := line.companions()
	check("rescue_dry.switch", line.pair_flights(2, 1, 2, 2, {"activate": true}), true)
	check("rescue_dry.same", line.companions() == bodies, true)
	check("rescue_dry.approach", line.berth("guide"), true)
	check("rescue_dry.recovery", line.advance_to(25.0), true)
	var pair := line.berthing()
	check("rescue_dry.lock", pair.view().locked, true)
	check("rescue_dry.propellant", pair.view().used_kg > 0.0, true)
	check("rescue_dry.custody", pair.target.state.fuel_kg, 0.0)
	check("rescue_dry.donor", pair.primary.state.fuel_kg + pair.view().used_kg, 283.0, 1e-9)
	reopen(line, "rescue_dry.final")


func _motor(close: bool) -> void:
	var tag := "rescue_motor.locked." if close else "rescue_motor.free."
	var receiver := Pair.Kit.blueprint(true)
	check(tag + "motor", receiver.place("spur", 4), true)
	check(tag + "partial", receiver.edit(receiver.selected, {"fill": 0.001}), true)
	var setup := {"gap_m": 0.002 if close else 20.0, "right_m": 0.0, "up_m": 0.0,
		"right_mps": 0.0, "up_mps": 0.0, "closure_mps": 0.07,
		"pitch_deg": 0.0, "yaw_deg": 0.0, "roll_deg": 0.0}
	var line := Line.new()
	check(tag + "start", line.rehearse({}, receiver.snapshot(), 2, 2, setup), true)
	check(tag + "separate", line.berth("end"), true)
	check(tag + "receiver", line.select(1), true)
	check(tag + "ignite", line.command("stage"), true)
	check(tag + "join", line.pair_flights(1, 2), true)
	check(tag + "coast", line.advance_to(0.5), true)
	var pair := line.berthing()
	check(tag + "contact", pair.view().locked, close)
	check(tag + "spent", pair.target.state.burned_kg, 0.036, 1e-10)
	check(tag + "independent", pair.primary.state.burned_kg, 0.0)
	check(tag + "primary", _empty_events(line.flights[0]).size(), 0)
	var events := _empty_events(line.flights[1])
	check(tag + "receiver_only", events.size(), 1)
	if events:
		var t: float = events[0].time
		var spent := (7400.0 / 2110) * (t - 0.045 * (1.0 - exp(-t / 0.045)))
		check(tag + "clock", spent, 0.036, 1e-12)
		check(tag + "body", events[0].body, 0)
		if close:
			check(tag + "locked_first", pair.view().events.back().time_s < t, true)
	reopen(line, tag + "record")


func _offset(label: String, start: float, fill: float, older := false) -> void:
	var tag := "rescue_age." + label + "."
	# One launch falls within the other's tick. The second execution
	# stops its first batch between those distinct tick boundaries.
	var p := Pair.Kit.blueprint(true)
	check(tag + "case", p.place("spur", 4), true)
	check(tag + "partial", p.edit(p.selected, {"fill": fill}), true)
	var line := Line.new()
	var receiver := 2 if older else 4
	var first := line.rehearse({}, p.snapshot(), 2, 2, {"phase_rad": 0.1}) if older else line.rehearse()
	check(tag + "first", first and line.berth("end"), true)
	check(tag + "interval", line.advance_to(start), true)
	var second := line.rehearse() if older else line.rehearse({}, p.snapshot(), 2, 2, {"phase_rad": 0.1})
	check(tag + "second", second, true)
	check(tag + "select", line.berth("end") and line.select(receiver - 1), true)
	check(tag + "ignite", line.command("stage"), true)
	check(tag + "engage", line.pair_flights(3 if older else 1, receiver), true)
	var twin := Line.new()
	check(tag + "restore", twin.restore(line.snapshot()), true)
	check(tag + "unsplit", line.advance_to(start + 0.125), true)
	check(tag + "between", twin.advance_to(start + 0.006), true)
	check(tag + "split", twin.advance_to(start + 0.125), true)
	check(tag + "same_bodies", line.berthing().snapshot() == twin.berthing().snapshot(), true)
	var left := _empty_events(line.flights[receiver - 1])
	var right := _empty_events(twin.flights[receiver - 1])
	check(tag + "count", [left.size(), right.size()], [1, 1])
	if left and right:
		check(tag + "clock", left[0].time, right[0].time)
		# The first physical step begins on the chaser's prior tick.
		var hz: int = line.berthing().primary.state.hz
		var origin: float = start if older else floor(start * hz) / hz - start
		var t: float = left[0].time - origin
		var spent := (7400.0 / 2110) * (t - 0.045 * (1.0 - exp(-t / 0.045)))
		# Subtracting two 4-digit ages carries nanogram-scale rounding.
		check(tag + "physical_time", spent, 36.0 * fill, 1e-11 if older else 1e-12)
	check(tag + "same_record", line.snapshot() == twin.snapshot(), true)


func _passage() -> void:
	_straddle(false)
	_straddle(true)
	_joint_pass()
	_close_boundary(false)
	_close_boundary(true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _distance(a: Array, b: Array) -> float:
	return F.norm(F.add(a, b, -1.0))


func _centre(line: Line, key: String) -> Array:
	var a: Dictionary = line.companions()[0].state
	var b: Dictionary = line.companions()[1].state
	return F.add(a[key], F.add(b[key], a[key], -1.0), b.mass_kg / (b.mass_kg + a.mass_kg))


func _gravity(flight) -> Array:
	return flight.events.filter(func(e): return e.kind.begins_with("Gravity   "))


# Set the common translation of a newly built orbital fixture. The two
# real hulls retain their measured offsets, rates, pose, loads and clocks.
func _seed(line: Line, pose: Dictionary, tag: String) -> void:
	var position := _centre(line, "position_m")
	var velocity := _centre(line, "velocity_mps")
	for i in 2:
		var body := line.companions()[i]
		var point := body.snapshot()
		point.coast = {}
		point.position_m = F.add(pose.position_m, F.add(point.position_m, position, -1.0))
		point.velocity_mps = F.add(pose.velocity_mps, F.add(point.velocity_mps, velocity, -1.0))
		check(tag + ".seed." + str(i), body.restore(point), true)


func _straddle(guided: bool) -> void:
	var tag := "cross.guide" if guided else "cross.manual"
	var line := Line.new()
	var start := 24005.375
	var level := LEVEL.duplicate()
	level.gap_m = 40.0
	check(tag + ".epoch", line.advance_to(start), true)
	check(tag + ".kit", line.rehearse({}, {}, 2, 2, level), true)
	check(tag + ".free", line.berth("end"), true)
	var place := System.convert([0.0, 0.0, System.sphere("skein") + 50.0],
		[0.0, 0.0, -500.0], "skein", "vela", start)
	_seed(line, place, tag)
	var control := Line.new()
	check(tag + ".independent", control.restore(line.snapshot()), true)
	check(tag + ".couple", line.pair_flights(1, 2), true)
	if guided:
		check(tag + ".guide", line.berth("guide"), true)
	var initial: Dictionary = line.snapshot()
	check(tag + ".step", line.advance_to(start + 0.1125), true)
	var pair := line.berthing()
	var labels := line.companions().map(func(c): return System.primary(c.state.environment))
	check(tag + ".frames", labels, ["vela", "skein"])
	check(tag + ".target_record", _gravity(line.flights[1]).size(), 1)
	check(tag + ".chaser_record", _gravity(line.flights[0]).size(), 0)
	var view := pair.view()
	var sample: float = start + pair.primary.state.tick / float(pair.primary.state.hz)
	var moon := System.local("skein", sample)
	var expected := F.add(moon.position_m, pair.target.state.position_m)
	check(tag + ".chaser_center", view.a.get("center_m"), pair.primary.state.position_m)
	check(tag + ".receiver_center", view.b.get("center_m"), expected)
	if view.b.has("center_m"):
		check(tag + ".arm", _distance(F.add(view.b.center_m, view.b.arm), view.b.position_m), 0.0, 1e-8)
		view.b.center_m[0] += 5000.0
		check(tag + ".isolated", pair.view().b.center_m, expected)
	check(tag + ".gap", absf(pair.view().gap_m - 40.0) < 0.05, true)
	check(tag + ".lateral", pair.view().lateral_m < 0.01, true)
	check(tag + ".authority", pair.view().mode, "guide" if guided else "manual")
	check(tag + ".clock", line.clock_s, start + 0.1125)
	check(tag + ".target_ref", pair.target.reference.launch_epoch_s, start)
	var middle := line.snapshot()
	var standalone := Pair.new()
	check(tag + ".private_copy", standalone.restore(pair.snapshot()), true)
	if standalone.primary:
		check(tag + ".private_ref", standalone.target.reference != null, true)
		check(tag + ".private_advance", standalone.advance_to(start + 0.21 - start), true)
		check(tag + ".isolation", line.snapshot() == middle, true)
	var twin := Line.new()
	check(tag + ".restore", twin.restore(middle), true)
	check(tag + ".checkpoint", twin.snapshot() == middle, true)
	check(tag + ".step2", line.advance_to(start + 0.21), true)
	check(tag + ".entered", System.primary(pair.primary.state.environment), "skein")
	check(tag + ".tracked", _gravity(line.flights[0]).size(), 1)
	check(tag + ".held", line.berth_ids(), [1, 2])
	check(tag + ".private_replay", standalone.snapshot() == pair.snapshot(), true)
	if not twin.berthing() or not line.clock_s == start + 0.21:
		return
	check(tag + ".replay", twin.advance_to(start + 0.21), true)
	check(tag + ".same", twin.snapshot() == line.snapshot(), true)
	check(tag + ".reset", twin.restore(initial), true)
	check(tag + ".whole", twin.advance_to(start + 0.21), true)
	check(tag + ".partition", twin.snapshot() == line.snapshot(), true)
	check(tag + ".reference", control.advance_to(start + 0.21), true)
	for i in 2:
		var body := line.companions()[i]
		if i == 1 or not guided:
			var twin_body := control.companions()[i]
			check(tag + ".orbit." + str(i), _distance(body.state.position_m, twin_body.state.position_m), 0.0, 1e-6)
			check(tag + ".speed." + str(i), _distance(body.state.velocity_mps, twin_body.state.velocity_mps), 0.0, 1e-8)
		else:
			check(tag + ".fuel", body.state.burned_kg > 0.0, true)
			check(tag + ".paid", body.state.burned_kg + body.state.fuel_kg, 283.0, 1e-9)
	check(tag + ".mode", pair.view().mode, "guide" if guided else "manual")
	reopen(line, tag + ".joined_again")


func _joint_pass() -> void:
	# Continue a known inclined hyperbola backwards across the moving
	# lunar sphere. A single time warp should both enter and leave it.
	var noon := 50000.0
	var lead := 20.013
	var incoming := Patch.arc([0.0, 371000.0, 0.0], [-800.0, 0.0, -1200.0], "skein", noon)
	var half := incoming.crossing_time(System.sphere("skein"), true)
	var earlier := incoming.at(-half)
	var entry := System.convert(earlier.position_m, earlier.velocity_mps, "skein", "vela", noon - half)
	var seed := Patch.arc(entry.position_m, entry.velocity_mps, "vela", noon - half).at(-lead)
	var start := noon - half - lead
	var line := Line.new()
	check("pass.epoch", line.advance_to(start), true)
	check("pass.articles", line.rehearse({}, {}, 2, 2, LEVEL), true)
	check("pass.free", line.berth("end"), true)
	_seed(line, seed, "pass")
	check("pass.approach", line.pair_flights(1, 2), true)
	check("pass.close", line.advance_to(start + 0.125), true)
	var pair := line.berthing()
	check("pass.locked", pair.view().locked, true)
	var locked := line.snapshot()
	var end := noon + half + 32.125
	var gap: float = pair.view().gap_m
	check("pass.enter", line.advance_to(noon - half + 0.02), true)
	for i in 2:
		var flight = line.flights[i]
		var events := _gravity(flight)
		check("pass.inside." + str(i), System.primary(flight.bodies[0].state.environment), "skein")
		check("pass.count." + str(i), events.size(), 1)
		if events:
			check("pass.epoch." + str(i), events[0].time, lead, 1e-7)
			check("pass.kind." + str(i), events[0].kind, "Gravity   Vela → Skein")
	if not _gravity(line.flights[0]):
		return
	check("pass.opaque", line.command("stage"), false)
	check("pass.capture", line.berth_ids(), [1, 2])
	reopen(line, "pass.entry")
	check("pass.closest", line.advance_to(noon), true)
	pair = line.berthing()
	var elapsed: float = pair.primary.state.tick / float(pair.primary.state.hz)
	var expected := incoming.at(start + elapsed - noon)
	check("pass.periapsis", _distance(_centre(line, "position_m"), expected.position_m), 0.0, 0.0001)
	check("pass.velocity", _distance(_centre(line, "velocity_mps"), expected.velocity_mps), 0.0, 2e-7)
	check("pass.contact", pair.view().gap_m, gap, 1e-8)
	check("pass.vacuum", pair.target.state.density_kg_m3, 0.0)
	var lunar := line.snapshot()
	_corrupt(lunar)
	check("pass.leave", line.advance_to(end), true)
	for i in 2:
		var flight = line.flights[i]
		var events := _gravity(flight)
		check("pass.outside." + str(i), System.primary(flight.bodies[0].state.environment), "vela")
		check("pass.twice." + str(i), events.size(), 2)
		if events.size() == 2:
			check("pass.exit." + str(i), events[1].time, lead + 2.0 * half, 1e-7)
			check("pass.reverse." + str(i), events[1].kind, "Gravity   Skein → Vela")
	var direct := Line.new()
	check("pass.resume", direct.restore(locked), true)
	check("pass.warp", direct.advance_to(end), true)
	check("pass.replay", direct.snapshot() == line.snapshot(), true)
	reopen(line, "pass.back")
	check("pass.orbit", line.restore(lunar), true)
	var p := _centre(line, "position_m")
	var v := _centre(line, "velocity_mps")
	check("pass.release", line.berth("release"), true)
	check("pass.position", _distance(_centre(line, "position_m"), p), 0.0)
	check("pass.momentum", _distance(_centre(line, "velocity_mps"), v), 0.0, 1e-10)
	check("pass.independent", line.berth("end"), true)
	check("pass.free_exit", line.advance_to(end), true)
	check("pass.own_events", _gravity(line.flights[0]).back().time != _gravity(line.flights[1]).back().time, true)
	reopen(line, "pass.independent")


func _corrupt(locked: Dictionary) -> void:
	var line := Line.new()
	check("frame.guard.create", line.rehearse(), true)
	var before := line.snapshot()
	for key in ["timestamp", "gravity", "missing", "destination", "parent", "false_exit", "expiry"]:
		var bad: Dictionary = locked.duplicate(true)
		var flight: Dictionary = bad.flights[1]
		var into: Dictionary = _gravity(flight)[0]
		match key:
			"timestamp": into.time += 0.25
			"gravity": flight.bodies[0].environment.mu *= 1.01
			"missing": flight.events.erase(into)
			"destination": into.kind = "Gravity   Vela → Orra"
			"parent": into.kind = "Gravity   Star → Skein"
			"false_exit":
				flight.events.append({"kind": "Gravity   Skein → Vela", "body": 0, "time": into.time + 0.125})
				flight.events.append({"kind": into.kind, "body": 0, "time": into.time + 0.25})
			"expiry": flight.epoch_s += 0.0005
		check("frame.guard." + key, line.restore(bad), false)
		check("frame.guard.keep." + key, line.snapshot() == before, true)


func _close_boundary(powered: bool) -> void:
	# Launch 1 is half a tick older than a whole-tick offset from
	# launch 4. The intermediate hardware is retired before contact.
	var tag := "edge.motor" if powered else "edge.capture"
	var line := Line.new()
	var initial := 10000.25
	var level := LEVEL.duplicate()
	level.gap_m = 0.00025
	check(tag + ".clock", line.advance_to(initial), true)
	check(tag + ".first", line.rehearse({}, {}, 2, 2, level), true)
	check(tag + ".retain_first", line.berth("end") and line.retire(1), true)
	check(tag + ".offset", line.advance_to(initial + 0.0625), true)
	var target := Pair.Kit.blueprint(true)
	if powered:
		check(tag + ".motor", target.place("spur", 4), true)
		check(tag + ".fuel", target.edit(target.selected, {"fill": 0.02}), true)
	check(tag + ".second", line.rehearse({}, target.snapshot(), 2, 2, level), true)
	check(tag + ".retain_second", line.berth("end") and line.retire(1), true)
	# Centre both hands on the same initial level approach while keeping
	# launch 1's actual nonzero mission age and full hardware state.
	var a := line.companions()[0]
	var previous := a.snapshot()
	previous.coast = {}
	var original := Pair.new()
	check(tag + ".hardware", original.prepare(Pair.Kit.blueprint(true).snapshot(), target.snapshot(), 2, 2, level), true)
	previous.position_m = original.primary.state.position_m
	previous.velocity_mps = original.primary.state.velocity_mps
	check(tag + ".position", a.restore(previous), true)
	var sample: float = initial + a.state.tick / float(a.state.hz)
	var radius := System.sphere("skein") + (20.0 if powered else 4.0)
	var pose := System.convert([0.0, 0.0, radius], [0.0, 0.0, -500.0], "skein", "vela", sample)
	_seed(line, pose, tag)
	if powered:
		check(tag + ".ignite", line.select(1) and line.command("stage"), true)
	check(tag + ".real", line.pair_flights(1, 4), true)
	check(tag + ".clearance", line.berthing().view().gap_m, level.gap_m, 1e-8)
	var start := line.clock_s
	var frozen := line.snapshot()
	check(tag + ".latch", line.advance_to(start + 0.006), true)
	check(tag + ".locked", line.berthing().view().locked, true)
	check(tag + ".ids", line.berth_ids(), [1, 4])
	check(tag + ".first_world", System.primary(a.state.environment), "vela" if powered else "skein")
	reopen(line, tag + ".restart")
	check(tag + ".arrival", line.advance_to(start + 0.55), true)
	var pair := line.berthing()
	check(tag + ".attached", pair.view().locked, true)
	for i in 2:
		var flight = line.flights[i]
		var log := _gravity(flight)
		check(tag + ".frame." + str(i), System.primary(flight.bodies[0].state.environment), "skein")
		check(tag + ".gravity." + str(i), log.size(), 1)
		check(tag + ".launch." + str(i), flight.bodies[0].reference.launch_epoch_s, flight.epoch_s)
	check(tag + ".local_age", pair.primary.state.elapsed_s - pair.target.state.elapsed_s, 0.0625, 1e-12)
	if powered:
		var chaser := _gravity(line.flights[0])
		var other := _gravity(line.flights[1])
		if chaser and other:
			check(tag + ".synchronized", chaser[0].time - other[0].time, 0.0625, 1e-12)
		check(tag + ".fuel_bill", pair.target.state.burned_kg, 0.72, 1e-10)
		check(tag + ".fuel_log", _empty_events(line.flights[1]).size(), 1)
	var twin := Line.new()
	check(tag + ".resume", twin.restore(frozen), true)
	check(tag + ".warp", twin.advance_to(start + 0.55), true)
	check(tag + ".partition", twin.snapshot() == line.snapshot(), true)
	reopen(line, tag + ".final")


func _escape() -> void:
	# Barker's equation gives the elapsed time to leave Vela's sphere
	# from the periapsis of a parabola. The flight starts far into the
	# range clock, so local event ages cannot substitute for epochs.
	var line := Line.new()
	var epoch := 4.5e6
	var r := 1.92e6
	var d := sqrt(System.sphere("vela") / r - 1.0)
	var t := sqrt(2.0 * pow(r, 3.0) / 2.4e13) * (d + pow(d, 3.0) / 3.0)
	check("escape.epoch", line.advance_to(epoch), true)
	check("escape.articles", line.rehearse({}, {}, 2, 2, LEVEL), true)
	check("escape.end", line.berth("end"), true)
	_seed(line, {"position_m": [0.0, r, 0.0], "velocity_mps": [0.0, 0.0, -5000.0]}, "escape")
	check("escape.approach", line.pair_flights(1, 2), true)
	check("escape.latch", line.advance_to(epoch + 0.125), true)
	check("escape.attached", line.berthing().view().locked, true)
	var held := line.snapshot()
	var finish := epoch + t + 32.111
	check("escape.coast", line.advance_to(finish), true)
	check("escape.frame", System.primary(line.active().state.environment), "star")
	var changes := _gravity(line.flights[0])
	check("escape.changes", changes.size(), 1)
	if changes:
		check("escape.entry", changes[0].time, t, 1e-6)
		check("escape.source", changes[0].kind, "Gravity   Vela → Star")
	reopen(line, "escape.arrival")
	var twin := Line.new()
	check("escape.resume", twin.restore(held), true)
	check("escape.partial", twin.advance_to(epoch + t * 0.99), true)
	check("escape.replay", twin.advance_to(finish), true)
	check("escape.exact", twin.snapshot() == line.snapshot(), true)
	check("escape.release", line.berth("release"), true)
	check("escape.independent", line.berth("end"), true)
	reopen(line, "escape.split")
	print("DONE ", count)
	quit(1 if failed else 0)
