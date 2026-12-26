extends "res://tests/flightline.gd"
## Real primaries, records and controls. A target selection follows the
## launch through changes of focus, index, staging and file reload.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const TARGET := {"mode": "target", "target_id": 3, "jets": true, "roll_deg": 37.0}
const LATE := 10782000.0


func _initialize() -> void:
	var fresh := Line.new()
	check("steer.available", fresh.has_method("steer"), true)
	if not failed:
		if OS.get_cmdline_user_args().has("pointing_records"):
			_archive()
		elif OS.get_cmdline_user_args().has("pointing_clock"):
			_clock()
			_retire()
		else:
			_controls()
			_handover()
			_fractional_loss()
			_records()
	print("DONE ", count)
	quit(1 if failed else 0)


func _controls() -> void:
	var line := Line.new()
	check("steer.empty.owner", line.control_owner(), "none")
	check("steer.empty", line.attitude() == null and line.attitude_targets().is_empty(), true)
	check("steer.empty_request", line.steer("engage", TARGET), false)
	check("steer.launch", line.launch(Library.new().bench.snapshot()), true)
	check("steer.manual_schema", line.snapshot().schema, Line.VERSION)
	check("steer.historical", line.snapshot().flights[0].has("attitude"), false)
	reopen(line, "steer.old")
	check("steer.no_aim", line.steer("engage", {"mode": "prograde"}), false)
	check("steer.no_jet", line.steer("engage", {"mode": "hold", "jets": 1}), false)
	check("steer.bad_mode", line.steer("engage", {"mode": 1}), false)
	check("steer.throttle", line.command("throttle", 0.81), true)
	check("steer.fire", line.command("stage"), true)
	check("steer.rise", line.advance(2.375), true)
	var before: Dictionary = line.active().snapshot()
	check("steer.hold", line.steer("engage", {"mode": "hold", "roll_deg": 18}), true)
	check("steer.no_teleport", before == line.active().snapshot(), true)
	check("steer.schema", line.snapshot().schema, "flightline/4")
	check("steer.mode.owner", line.control_owner(), "attitude")
	check("steer.mode", line.attitude().mode, "hold")
	check("steer.observe", line.command("analysis", 1.0), true)
	check("steer.live", line.advance(0.135), true)
	check("steer.throttle_remains", line.active().state.controls.throttle, 0.81)
	# The single, centred gimbal cannot drive a roll. Ask it for
	# a real transverse turn before releasing that hardware.
	check("steer.roll_unavailable", line.attitude().view(line.active()).positive_nm[1], 0.0)
	check("steer.no_imaginary_roll", line.active().state.controls.roll, 0.0)
	var pitch := Line.Craft.F.spin(line.active().state.attitude_q, [1.0, 0.0, 0.0], 0.30)
	check("steer.off_axis", line.steer("engage", {"mode": "hold", "attitude_q": pitch}), true)
	check("steer.point", line.advance(0.035), true)
	check("steer.stick", absf(line.active().state.controls.pitch) > 0.0, true)
	var stamp := line.snapshot()
	for bad in ["missing", "same", "option", "malformed"]:
		var args: Dictionary = {"missing": TARGET, "same": {"mode": "target", "target_id": 1},
			"option": {"mode": "radial", "wrong": true}, "malformed": {"mode": "target", "target_id": []}}[bad]
		check("steer.reject." + bad, line.steer("engage", args), false)
		check("steer.no_effect." + bad, stamp == line.snapshot(), true)
	check("steer.invalid_input", line.command("roll", 2.0), false)
	check("steer.denied_guide", line.guide(-10.0), false)
	check("steer.empty_queue", line.burn("arm"), false)
	check("steer.uninterrupted", stamp == line.snapshot(), true)
	reopen(line, "steer.firing")
	check("steer.thrust_change", line.command("throttle", 0.51), true)
	check("steer.thrust_holds", line.attitude().active(), true)
	check("steer.stage", line.command("stage"), true)
	check("steer.pieces", line.pieces().size(), 2)
	check("steer.attached", line.attitude().active(), true)
	check("steer.no_ghost", line.pieces()[1].state.controls.pitch, 0.0)
	check("steer.authority", line.attitude().view(line.active()).authority_changed, true)
	check("steer.stage_focus", line.select(0, 1), true)
	check("steer.stage_gate", line.attitude() == null and not line.steer("engage", {"mode": "hold"}), true)
	check("steer.stage_time", line.advance_to(2.61), true)
	check("steer.both", line.pieces()[1].state.elapsed_s, line.pieces()[0].state.elapsed_s)
	reopen(line, "steer.separated")
	line.select(0)
	check("steer.cut", line.command("cut"), true)
	check("steer.coast_hold", line.attitude().active(), true)
	check("steer.manual", line.command("pitch", -0.5), true)
	check("steer.released.owner", line.control_owner(), "manual")
	check("steer.released", line.attitude().active(), false)
	check("steer.applied", line.active().state.controls.pitch, -0.5)
	check("steer.roll_clear", line.active().state.controls.roll, 0.0)
	check("steer.normal", line.steer("engage", {"mode": "radial"}), true)
	check("steer.damp", line.steer("damping", {"value": 0.45}), true)
	check("steer.passive", line.active().state.controls.damping, 0.45)
	check("steer.disengaged", line.attitude().active(), false)
	reopen(line, "steer.passive")


func _handover() -> void:
	var line := Line.new()
	line.launch(Library.new().bench.snapshot())
	check("turn.guide.owner", line.control_owner(), "manual")
	check("turn.guide", line.guide(150000.0), true)
	check("turn.refuse", line.steer("engage", {"mode": "wrong"}), false)
	check("turn.pilot", line.computer().active(), true)
	check("turn.hold.owner", line.control_owner(), "ascent")
	check("turn.hold", line.steer("engage", {"mode": "hold"}), true)
	check("turn.release_pilot", line.computer().active(), false)
	check("turn.ascent", line.guide(160000.0), true)
	check("turn.no_overlap", line.computer().active() and not line.attitude().active(), true)
	check("turn.rehearsal", line.rehearse(), true)
	var starting := line.snapshot()
	check("turn.bad_pair.owner", line.control_owner(), "berthing")
	check("turn.bad_pair", line.steer("engage", {"mode": "target", "target_id": 94}), false)
	check("turn.no_loss", starting == line.snapshot(), true)
	check("turn.leave_pair", line.steer("engage", TARGET), true)
	check("turn.both_free", line.berthing(2) == null and line.berthing(3) == null, true)
	check("turn.follow", line.attitude().target_id, 3)
	check("turn.pair", line.pair_flights(2, 3), true)
	check("turn.reclaimed", line.attitude().active(), false)
	check("turn.guide_in", line.berth("guide"), true)
	check("turn.arrive", line.advance_to(22.0), true)
	check("turn.lock.owner", line.control_owner(), "locked")
	check("turn.lock", line.berthing().view().locked, true)
	var lock := line.snapshot()
	check("turn.joint", line.steer("engage", TARGET), false)
	check("turn.remain_locked", lock == line.snapshot(), true)
	line.berth("release")
	line.berth("end")
	check("turn.rearm", line.steer("engage", TARGET), true)
	var node := {"epoch_s": 26.0, "forward_mps": 0.6, "outward_mps": 0.0, "normal_mps": 0.0}
	check("turn.edit", line.burn("add", node), true)
	check("turn.edit_ok", line.attitude().active(), true)
	check("turn.arm", line.burn("arm"), true)
	check("turn.burns", line.burns().active() and not line.attitude().active(), true)
	check("turn.return.owner", line.control_owner(), "burn")
	check("turn.return", line.steer("engage", TARGET), true)
	check("turn.only", line.attitude().active() and not line.burns().active(), true)
	reopen(line, "turn.handover")


func _scenario() -> Line:
	var line := Line.new()
	assert(line.advance_to(LATE))
	assert(line.rehearse())
	assert(line.berth("end"))
	assert(line.advance(0.0078125))
	assert(line.rehearse({}, {}, 0, 0, {"gap_m": 800.0}))
	assert(line.berth("end"))
	assert(line.select(0))
	assert(line.steer("engage", {"mode": "target", "target_id": 4, "jets": true}))
	assert(line.select(2))
	assert(line.steer("engage", {"mode": "target", "target_id": 2, "jets": true, "roll_deg": 19.0}))
	return line


func _records() -> void:
	var line := _scenario()
	check("orientation.frame", line.advance(0.19921875), true)
	var stored := line.snapshot()
	check("orientation.mode", stored.schema, "flightline/4")
	check("orientation.paired", stored.has("berths"), true)
	check("orientation.valves", not stored.flights[2].attitude.valves.is_empty(), true)
	reopen(line, "orientation.storage")
	for id in ["missing", "self", "age", "extra", "mode", "schema", "pilot", "alias", "stamp", "empty"]:
		var broken := stored.duplicate(true)
		var entry: Dictionary = broken.flights[2]
		match id:
			"missing": entry.attitude.target_id = 101
			"self": entry.attitude.target_id = 3
			"age": entry.attitude.next_tick = 0
			"extra": entry.attitude.wrong = true
			"mode": entry.attitude.mode = "normal"
			"schema": broken.schema = Line.COUPLED
			"pilot": entry.attitude.stamp.controls[0] += 0.15
			"alias": entry.attitude.target_id = 1
			"stamp": entry.attitude.stamp.q[3] = 77.0
			"empty": entry.attitude.clear()
		check("orientation.invalid." + id, line.restore(broken), false)
		check("orientation.unchanged." + id, line.snapshot() == stored, true)


func _clock() -> void:
	var line := _scenario()
	var other := Line.new()
	check("schedule.copy", other.restore(line.snapshot()), true)
	var start := line.clock_s
	check("schedule.once", line.advance_to(start + 3.40625), true)
	for i in 109:
		check("schedule.phase%d" % i, other.advance_to(start + (i + 1) * 0.03125), true)
		if i in [3, 54, 100]:
			reopen(other, "schedule.archive%d" % i)
	check("schedule.exact", line.snapshot() == other.snapshot(), true)
	for i in line.flights.size():
		var f = line.flights[i]
		var compare = other.flights[i]
		check("schedule.clock%d" % i, f.bodies[0].state.elapsed_s, line.clock_s - f.epoch_s)
		check("schedule.body%d" % i, f.bodies[0].snapshot() == compare.bodies[0].snapshot(), true)
		check("schedule.pilot%d" % i, f.attitude.snapshot() == compare.attitude.snapshot(), true)
		if f.id in [1,3]:
			check("schedule.still%d" % i, f.attitude.active(), true)
			check("schedule.fuel%d" % i, f.bodies[0].state.burned_kg > 0.0, true)
	var rel := _scenario()
	check("schedule.by_duration", rel.advance(3.40625), true)
	check("schedule.elapsed", rel.snapshot() == line.snapshot(), true)


func _retire() -> void:
	var line := _scenario()
	var target_id: int = line.attitude().target_id
	check("watch.chosen", target_id, 2)
	check("watch.targets", line.attitude_targets().map(func(t): return t.id), [1, 2, 4])
	check("watch.remove", line.retire(0), true)
	check("watch.current", line.current().id, 3)
	check("watch.stable", line.attitude().target_id, target_id)
	check("watch.follows", line.advance(0.25), true)
	check("watch.drop", line.retire(0), true)
	check("watch.removes", line.attitude().active(), false)
	check("watch.neutral", line.active().state.controls.roll, 0.0)
	check("watch.proceed", line.advance(1.0), true)
	check("watch.reuse", line.launch(Library.new().bench.snapshot()), true)
	check("watch.next_id", line.current().id, 5)
	reopen(line, "watch.after")

func _archive() -> void:
	var workshop := Workshop.new()
	var path := "user://attitude-test.json"
	check("aim.first", workshop.rollout(), true)
	check("aim.arm", workshop.line.steer("engage", {"mode": "hold", "roll_deg": 12.0}), true)
	check("aim.step", workshop.line.advance(0.134), true)
	var snapshot := workshop.snapshot()
	check("aim.schema", snapshot.schema, "vela-workshop/4")
	check("aim.authority", snapshot.line.schema, "flightline/4")
	check("aim.clean", not snapshot.line.has("berths"), true)
	var restored := Workshop.new()
	check("aim.write", Checkpoint.write(path, workshop), true)
	check("aim.resume", Checkpoint.read(path, restored), true)
	check("aim.equal", restored.snapshot() == snapshot, true)
	if failed:
		return
	var missing := snapshot.duplicate(true)
	missing.line.flights[0].erase("attitude")
	check("aim.stripped", restored.restore(missing), false)
	check("aim.stale_owner", restored.snapshot() == snapshot, true)
	var before := restored.line.current()
	var pair := _scenario()
	workshop.line = pair
	check("aim.attach", pair.rehearse(), true)
	check("aim.owned", pair.berth_ids(), [5, 6])
	check("aim.drive", pair.berth("guide"), true)
	check("aim.common", pair.advance(0.576), true)
	check("aim.record_both", Checkpoint.write(path, workshop), true)
	check("aim.restore_both", Checkpoint.read(path, restored), true)
	check("aim.replaced", restored.line.current() != before, true)
	check("aim.same", restored.snapshot() == workshop.snapshot(), true)
	var contested := restored.snapshot()
	contested.line.flights[4].attitude = contested.line.flights[2].attitude.duplicate(true)
	check("aim.dual", restored.restore(contested), false)
	check("aim.still_running", restored.line.berth_ids(), [5, 6])
	check("aim.pair_restart", restored.line.advance(1.0), true)
	check("aim.pair_baseline", pair.advance(1.0), true)
	check("aim.pair_equal", restored.snapshot() == workshop.snapshot(), true)
	check("aim.older", Checkpoint.read(path + ".bak", restored), true)
	check("aim.earlier", restored.snapshot() == snapshot, true)
	check("aim.stop", restored.line.steer("cancel"), true)
	check("aim.no_owner", restored.snapshot().schema, Workshop.VERSION)
	check("aim.plain", workshop.restore(restored.snapshot()), true)


func _fractional_loss() -> void:
	var line := Line.new()
	assert(line.rehearse())
	assert(line.berth("end"))
	assert(line.advance(0.003125))
	assert(line.steer("engage", {"mode": "target", "target_id": 2}))
	var launch: Line.Flight = line.flights[0]
	var request: Dictionary = launch.events.back()
	# Exercise the flight in isolation with an unavailable sensor at its
	# very first sample. The turn was requested partway through tick zero.
	check("loss.follow", launch.attitude.target_id, 2)
	check("loss.drive", launch.advance(0.125), true)
	check("loss.released", launch.attitude.active(), false)
	check("loss.report", launch.events.back().kind, Line.Flight.AIM + "Released")
	check("loss.epoch", launch.attitude.released_s, request.time)
	check("loss.continue", launch.bodies[0].state.elapsed_s, 0.128125)
