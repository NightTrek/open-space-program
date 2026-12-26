extends "res://tests/encounter_flight.gd"
## Follow the ancestry of a released body across an encounter. The other
## frame's origin is independently evaluated from its analytic orbit.
const HOME := {"system_id": "vela", "version": 1, "body_id": "vela"}
const MOON := {"system_id": "vela", "version": 1, "body_id": "skein"}
const ROOT := {"system_id": "vela", "version": 1, "body_id": "star"}


func _initialize() -> void:
	var line := Line.new()
	check("frames.selected", line.has_method("primary_key"), true)
	check("frames.packet", line.has_method("navigation_frame"), true)
	if not failed:
		_start_empty(line)
		_split_flight()
		_release_after_entry()
		_detached()
	print("DONE ", count)
	quit(1 if failed else 0)


func _start_empty(line) -> void:
	check("frames.empty.key", line.primary_key(), {})
	check("frames.empty.frame", line.navigation_frame(), {})
	check("frames.epoch", line.advance_to(23567.125), true)
	check("frames.outpost", line.select_site(MOON), true)
	check("frames.vehicle", line.launch(Library.new().bench.snapshot()), true)
	check("frames.key", line.primary_key(), MOON)
	check("frames.secured", line.command("secure"), true)
	check("frames.partial", line.advance(100.003125), true)
	var before: Dictionary = line.snapshot()
	var sample: Dictionary = line.navigation_frame()
	if not sample:
		check("frames.here", false, true)
		return
	check("frames.current", sample.primary, MOON)
	check("frames.origin", sample.origin, MOON)
	check("frames.frame", sample.frame, MOON)
	check("frames.date", sample.date_origin, {"scale":"simulation","epoch":"range zero"})
	check("frames.first", sample.launch_epoch_s, 23567.125)
	check("frames.age", sample.solved_age_s, 100.0)
	check("frames.defer", sample.pending_s, 0.003125, 1e-10)
	check("frames.part", sample.piece, 0)
	check("frames.id", sample.flight_id, 1)
	check("frames.position", sample.position_m, line.active().state.position_m)
	check("frames.velocity", sample.velocity_mps, line.active().state.velocity_mps)
	sample.position_m[0] = 100.0
	sample.velocity_mps[0] = 100.0
	sample.primary.body_id = "star"
	sample.frame.body_id = "star"
	sample.date_origin.scale = "wrong"
	var key: Dictionary = line.primary_key()
	key.system_id = "changed"
	check("frames.detached", before == line.snapshot(), true)
	check("frames.stable", line.primary_key(), MOON)
	var translated: Dictionary = line.navigation_frame(HOME)
	check("frames.unchanged_date", translated.date_origin.scale, "simulation")
	check("frames.parent", translated.frame, HOME)
	check("frames.source", translated.primary, MOON)
	var ephem := System.local("skein", 23667.125)
	var s: Dictionary = line.active().state
	check("frames.translate", _delta(translated.position_m, F.add(s.position_m, ephem.position_m)), 0.0, 1e-7)
	check("frames.drift", _delta(translated.velocity_mps, F.add(s.velocity_mps, ephem.velocity_mps)), 0.0, 1e-10)
	var wrong := System.local("skein", line.clock_s)
	check("frames.not_future", _delta(ephem.position_m, wrong.position_m) > 0.5, true)
	var root: Dictionary = line.navigation_frame(ROOT)
	check("frames.root", root.frame, ROOT)
	var main := System.local("vela", 23667.125)
	check("frames.star_position", _delta(root.position_m, F.add(translated.position_m, main.position_m)), 0.0, 1e-5)
	for flag in ["version", "system_id", "body_id", "more"]:
		var other := HOME.duplicate()
		other[flag] = 2 if flag == "version" else "new"
		check("frames.wrong." + flag, line.navigation_frame(other), {})
	check("frames.no_write", line.snapshot() == before, true)


func _split_flight() -> void:
	var seed := _lunar_seed(0.1, 12000.0)
	var line = _start(seed.position_m, seed.velocity_mps, seed.epoch)
	check("frame.split.key", line.primary_key(), HOME)
	check("frame.split.ignite", line.command("stage"), true)
	check("frame.split.stage", line.command("stage"), true)
	check("frame.split.advance", line.advance(0.101), true)
	var seen := []
	for i in 2:
		var tag := "frame.split." + str(i)
		check(tag+".select", line.select(0, i), true)
		var primary := System.primary(line.active().state.environment)
		var expected := HOME if primary == "vela" else MOON
		seen.append(primary)
		check(tag+".origin", line.navigation_frame().origin, HOME)
		check(tag+".primary", line.primary_key(), expected)
		check(tag+".label", line.primary_id(), primary)
		check(tag+".sample", line.navigation_frame().piece, i)
		var original: Dictionary = line.navigation_frame(ROOT)
		reopen(line, tag+".mixed")
		check(tag+".same", line.navigation_frame(ROOT) == original, true)
	check("frame.split.independent", seen.has("vela") and seen.has("skein"), true)
	check("frame.split.cross", line.advance(0.1), true)
	for i in 2:
		line.select(0, i)
		check("frame.both."+str(i), line.primary_key(), MOON)
	reopen(line, "frame.crossed")


func _release_after_entry() -> void:
	var seed := _lunar_seed(1.0, 50000.0)
	var line = _start(seed.position_m, seed.velocity_mps, seed.epoch)
	check("frame.late.cross", line.advance(2.0), true)
	check("frame.late.entry", line.primary_key(), MOON)
	check("frame.late.ignite", line.command("stage"), true)
	check("frame.late.new", line.command("stage"), true)
	check("frame.late.child", line.select(0, 1), true)
	check("frame.late.primary", line.primary_key(), MOON)
	check("frame.late.origin", line.navigation_frame().origin, HOME)
	reopen(line, "frame.late.disk")
	check("frame.late.reload", line.primary_key(), MOON)
	var bad: Dictionary = line.snapshot()
	var earlier: Dictionary = line.navigation_frame(ROOT)
	bad.flights[0].events = bad.flights[0].events.filter(func(e): return not e.kind.begins_with("Gravity"))
	check("frame.late.incomplete", line.restore(bad), false)
	check("frame.late.protected", line.navigation_frame(ROOT) == earlier, true)


func _detached() -> void:
	var line = Line.new()
	check("frame.rehearse", line.rehearse(), true)
	if not line.active():
		return
	check("frame.form.primary", line.primary_key(), HOME)
	check("frame.form.site", line.current().origin, HOME)
	# Supplying another body's numbers must not retag this vehicle.
	var s: Dictionary = line.active().state
	var original: Dictionary = s.environment
	s.environment = System.environment("skein")
	check("frame.form.history", line.primary_key(), HOME)
	check("frame.form.invalid", line.navigation_frame(), {})
	s.environment = original
	check("frame.form.valid", line.navigation_frame().primary, HOME)
	check("frame.form.end", line.berth("end"), true)
	check("frame.form.custom", line.rehearse({}, {}, 0, 0, {"mu": 2.8e13}), true)
	check("frame.custom.empty", line.primary_key(), {})
	check("frame.custom.id", line.primary_id(), "")
	check("frame.custom.no_map", line.navigation_frame(HOME), {})
	reopen(line, "frame.custom.resume")
	check("frame.custom.after_key", line.primary_key(), {})
	check("frame.custom.after_map", line.navigation_frame(), {})
	check("frame.custom.original", line.select(0), true)
	check("frame.custom.independent", line.navigation_frame().primary, HOME)
