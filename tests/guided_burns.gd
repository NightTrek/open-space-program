extends "res://tests/flightline.gd"
## Real range commands, physical time and save files for an orbital maneuver.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")


func _node(epoch: float, forward: float, outward := 0.0, normal := 0.0) -> Dictionary:
	return {"epoch_s": epoch, "forward_mps": forward, "outward_mps": outward, "normal_mps": normal}


func _initialize() -> void:
	var w := Workshop.new()
	check("burn.version", w.line.snapshot().schema, "flightline/2")
	check("burn.empty_program", w.line.burns() == null, true)
	_migrate()
	_handover()
	_interrupt()
	_independent()
	_exact_clock()
	_mission(w)
	print("DONE ", count)
	quit(1 if failed else 0)


func _migrate() -> void:
	var w := Workshop.new()
	check("v1.first", w.rollout(), true)
	check("v1.flying", w.line.guide(150000.0), true)
	check("v1.advance", w.line.advance(0.125), true)
	check("v1.plane", w.library.example("swift"), true)
	check("v1.second", w.rollout(), true)
	var before := w.snapshot()
	var old := w.snapshot()
	old.schema = "vela-workshop/1"
	old.line.schema = "flightline/1"
	old.line.erase("serial")
	for flight in old.line.flights:
		flight.erase("id")
		flight.erase("burns")
	old.line.flights[1].erase("pilot")
	var path := "user://legacy-engineering.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(Wire.encode(old)))
	file.close()
	var loaded := Workshop.new()
	check("v1.load", Checkpoint.read(path, loaded), true)
	check("v1.represented", loaded.snapshot() == before, true)
	check("v1.resume", loaded.line.advance(0.25), true)
	check("v1.continuous", w.line.advance(0.25), true)
	check("v1.same", loaded.snapshot() == w.snapshot(), true)
	check("v1.retire", loaded.line.retire(0), true)
	check("v1.survivor", loaded.line.current().id, 2)
	check("v1.edit_copy", loaded.edit_current(), true)
	check("v1.relaunch", loaded.rollout(), true)
	check("v1.distinct", loaded.line.current().id, 3)
	check("v1.same_blueprint", loaded.line.flights[0].blueprint == loaded.line.current().blueprint, true)
	check("v1.old", loaded.line.retire(0), true)
	check("v1.new", loaded.line.retire(0), true)
	check("v1.empty", loaded.restore(loaded.snapshot()), true)
	check("v1.again", loaded.rollout(), true)
	check("v1.no_reuse", loaded.line.current().id, 4)
	check("v1.next_clock", loaded.line.current().epoch_s, 0.375)
	var final_number := loaded.snapshot()
	final_number.line.serial = 0x7fffffffffffffff
	check("v1.last_serial", loaded.restore(final_number), true)
	check("v1.no_wrap", loaded.rollout(), false)
	check("v1.unchanged", loaded.snapshot() == final_number, true)


func _independent() -> void:
	var line := Line.new()
	var design := Library.new().bench.snapshot()
	for i in 2:
		var tag := "formation." + str(i)
		check(tag + ".launch", line.launch(design), true)
		check(tag + ".engine", line.command("stage"), true)
		check(tag + ".order", line.burn("add", _node(0.0, 0.0, 100.0 - i)), true)
		check(tag + ".arm", line.burn("arm"), true)
		check(tag + ".clock", line.advance(0.125), true)
	check("formation.active", line.flights.all(func(f): return f.burns.active()), true)
	var faulty := Line.new()
	check("formation.copy", faulty.restore(line.snapshot()), true)
	check("formation.conflict", faulty.computer().engage(faulty.active(), 150000.0), true)
	var frozen := faulty.snapshot()
	check("formation.no_contest", faulty.advance(0.1), false)
	check("formation.no_partial_jump", faulty.snapshot() == frozen, true)
	check("formation.takeover", faulty.command("manual"), true)
	check("formation.resume", faulty.advance(0.1), true)
	check("formation.stale", faulty.active().advance(0.25), true)
	frozen = faulty.snapshot()
	check("formation.no_drift", faulty.advance(0.1), false)
	check("formation.no_partial_replay", faulty.snapshot() == frozen, true)
	check("formation.rate", line.companions()[0].state.elapsed_s, 0.25)
	check("formation.offset", line.companions()[1].state.elapsed_s, 0.125)
	check("formation.different", line.companions()[0].state.burned_kg > line.companions()[1].state.burned_kg, true)
	reopen(line, "formation.dual")
	var initial := line.snapshot()
	var altered := line.snapshot()
	altered.flights[0].burns = altered.flights[1].burns
	check("formation.cross_wire", line.restore(altered), false)
	check("formation.atomic", initial == line.snapshot(), true)
	check("formation.cancel", line.burn("cancel"), true)
	check("formation.still_powered", line.flights[0].burns.active(), true)
	check("formation.stop_one", line.flights[1].burns.active(), false)
	check("formation.select", line.select(0), true)
	check("formation.retire", line.retire(1), true)
	check("formation.uninterrupted", line.burns().active(), true)
	reopen(line, "formation.survivor")


func _handover() -> void:
	var w := Workshop.new()
	var line := w.line
	check("owner.empty", line.burn("add", _node(20.0, 0.0, 25.0)), false)
	check("owner.reason", not line.reason.is_empty(), true)
	check("owner.no_primaries", line.companions().is_empty(), true)
	check("owner.launch", w.rollout(), true)
	check("owner.guide", line.guide(150000.0), true)
	check("owner.lift", line.advance(0.5), true)
	var initial := line.snapshot()
	check("owner.no_nodes", line.burn("arm"), false)
	check("owner.no_side_effects", initial == line.snapshot(), true)
	check("owner.add", line.burn("add", _node(20.0, 0.0, 25.0)), true)
	check("owner.edit_running", line.computer().active(), true)
	var first := line.burns().snapshot()
	var modified: Dictionary = first.nodes[0].duplicate()
	modified.epoch_s = 120.0
	check("owner.edit", line.burn("edit", modified), true)
	check("owner.undo", line.burn("undo"), true)
	check("owner.revised", line.burns().snapshot().nodes == first.nodes, true)
	check("owner.pilot_power", line.active().state.throttle > 0.0, true)
	check("owner.arm", line.burn("arm"), true)
	check("owner.pilot_stop", line.computer().active(), false)
	check("owner.preburn_neutral", line.active().state.throttle, 0.0)
	check("owner.arm_exclusive", line.burns().active(), true)
	check("owner.reject_launch", line.guide(NAN), false)
	check("owner.keep_arm", line.burns().active(), true)
	check("owner.observe", line.command("analysis", 1.0), true)
	check("owner.no_takeover", line.burns().active(), true)
	reopen(line, "owner.ready")
	var ready := line.snapshot()
	for key in ["throttle", "yaw", "not-a-control"]:
		check("owner.reject_" + key, line.command(key, 2.0), false)
		check("owner.preserve_" + key, line.snapshot() == ready, true)
	check("owner.input", line.command("yaw", 0.25), true)
	check("owner.manual", line.burns().active() or line.computer().active(), false)
	check("owner.manual_value", line.active().state.controls.yaw, 0.25)
	check("owner.rearm", line.burn("arm"), true)
	check("owner.start_launch", line.guide(220000.0), true)
	check("owner.pilot_only", line.computer().active() and not line.burns().active(), true)
	check("owner.pending", line.burns().snapshot().nodes == first.nodes, true)
	check("owner.regain", line.command("manual"), true)
	check("owner.no_autopilot", line.computer().active(), false)
	check("owner.rearm_again", line.burn("arm"), true)
	check("owner.revise", line.burn("edit", modified), true)
	check("owner.edit_disarms", line.burns().active(), false)
	check("owner.armed_once_more", line.burn("arm"), true)
	check("owner.cancel", line.burn("cancel"), true)
	check("owner.still_editable", line.burns().snapshot().nodes[0].epoch_s, 120.0)
	reopen(line, "owner.manual_save")


func _interrupt() -> void:
	var w := Workshop.new()
	var line := w.line
	check("abort.launch", w.rollout(), true)
	check("abort.add", line.burn("add", _node(0.0, 0.0, 100.0)), true)
	check("abort.no_engine", line.burn("arm"), true)
	check("abort.first_tick", line.advance(0.125), true)
	check("abort.no_thrust", line.burns().status, "No usable thrust")
	check("abort.retry", line.burns().snapshot().nodes.size(), 1)
	reopen(line, "abort.starved")
	check("abort.enable", line.command("stage"), true)
	check("abort.ready", line.burn("arm"), true)
	check("abort.power", line.advance(0.3125), true)
	var paid: float = line.active().state.burned_kg
	check("abort.propellant", paid > 0.0, true)
	var live := line.snapshot()
	check("abort.protect", line.burn("clear"), false)
	check("abort.keep", line.snapshot() == live, true)
	for action in ["cancel", "throttle", "stage", "manual", "guide"]:
		var tag: String = "abort." + action
		check(tag + ".resume", line.restore(live), true)
		match action:
			"cancel": check(tag, line.burn(action), true)
			"guide": check(tag, line.guide(150000.0), true)
			_: check(tag, line.command(action, 0.25), true)
		var program := line.burns().snapshot()
		check(tag + ".off", not line.burns().active(), true)
		check(tag + ".throttle", line.active().state.throttle, 0.25 if action == "throttle" else 0.0)
		check(tag + ".logged", program.history.size(), 1)
		if program.history:
			check(tag + ".outcome", program.history[0].outcome, "Interrupted")
			check(tag + ".cost", program.history[0].used_kg, paid, 1e-8)
		check(tag + ".undo", line.burn("undo"), false)
		check(tag + ".consumed", line.burns().snapshot().nodes.is_empty(), true)
		reopen(line, tag + ".paid")


func _mission(w: Workshop) -> void:
	var line := w.line
	check("burn.rollout", w.rollout(), true)
	check("burn.draft", line.burn("add", _node(455.0, 30.0)), true)
	check("burn.launch", line.guide(150000.0), true)
	check("burn.launch_clock", _batches(line, 120.0), true)
	check("burn.second_clock", _batches(line, 250.0), true)
	check("burn.final_clock", _batches(line, 371.25), true)
	check("burn.accurate_clock", line.clock_s, 371.25)
	for i in line.pieces().size():
		check("burn.aligned_" + str(i), line.pieces()[i].state.elapsed_s, 371.25)
	check("burn.orbit", line.active().state.phase, "orbit")
	check("burn.spent_stage", line.pieces().size(), 2)
	check("burn.inactive", line.computer().active() or line.burns().active(), false)
	var start: Dictionary = line.active().state.duplicate(true)
	check("burn.draft_kept", line.burns().snapshot().nodes.size(), 1)
	check("burn.arm", line.burn("arm"), true)
	check("burn.follow_spent", line.select(0, 1), true)
	check("burn.detached", line.burns() == null, true)
	check("burn.no_stage_program", line.burn("cancel"), false)
	check("burn.no_stage_companion", line.companions().size(), 1)
	check("burn.detached_manual", line.command("cut"), true)
	check("burn.primary_kept", line.current().burns.active(), true)
	check("burn.reach_trigger", _batches(line, 455.0), true)
	check("burn.trigger_clock", line.clock_s, 455.0)
	check("burn.trigger_exact", line.current().bodies[0].state.elapsed_s, 455.0)
	check("burn.reach_midpoint", _batches(line, 455.515625), true)
	check("burn.spent_elapsed", line.active().state.elapsed_s, line.clock_s, 1e-8)
	check("burn.primary", line.select(0), true)
	check("burn.firing", line.burns().status, "Firing")
	check("burn.fraction", line.active().state.partial_tick, 0.875, 1e-8)
	check("burn.fuel_out", line.active().state.fuel_kg < start.fuel_kg, true)
	var mid := line.burns().view(line.active()).progress as Dictionary
	check("burn.ignition", mid.get("started_s"), 455.0)
	check("burn.progress", mid.get("spent_mps", 0.0) > 0.0, true)
	check("burn.pressure", line.active().state.throttle > 0.0, true)
	var launch := line.current()
	w.library.bench.rename_design("Second launch")
	check("burn.second_launch", w.rollout(), true)
	check("burn.second_name", line.blueprint() != launch.blueprint, true)
	check("burn.second_id", line.current().id != launch.id, true)
	check("burn.independent", line.current().burns != launch.burns, true)
	check("burn.second_ascent", line.guide(230000.0), true)
	check("burn.both", line.companions().size(), 2)
	check("burn.same_epoch", line.current().epoch_s, 455.515625, 1e-8)
	check("burn.no_draft_copy", line.burns().snapshot().nodes.is_empty(), true)
	check("burn.program_write", Checkpoint.write("user://insertion.json", w), true)
	var split := Workshop.new()
	check("burn.program_read", Checkpoint.read("user://insertion.json", split), true)
	check("burn.program_reload", split.snapshot() == w.snapshot(), true)
	_malformed(split)
	check("burn.overlap", line.advance(6.5), true)
	check("burn.short", split.line.advance(0.25), true)
	check("burn.long", _batches(split.line, 462.015625), true)
	check("burn.resumed", split.snapshot() == w.snapshot(), true)
	check("burn.both_advanced", line.active().state.elapsed_s, 6.5, 1e-8)
	check("burn.observed_ascent", line.active().state.vertical_mps > 0.0, true)
	check("burn.second_controls", line.computer().active(), true)
	check("burn.pick_old", line.select(0), true)
	var end: Dictionary = line.active().state
	var done := line.burns().snapshot()
	check("burn.no_more", line.burns().active(), false)
	check("burn.recorded", done.history.size(), 1)
	if done.history:
		var entry: Dictionary = done.history[0]
		check("burn.paid", entry.used_kg, start.mass_kg - end.mass_kg, 1e-7)
		check("burn.delivered", entry.achieved_mps, 30.0, 0.005)
		check("burn.residual", entry.left_mps, 0.0, 0.005)
		check("burn.done", entry.outcome, "Maneuver complete")
		check("burn.finish_epoch", entry.ended_s > 455.0 and entry.ended_s < end.elapsed_s, true)
		check("burn.trace", launch.events.has({"body": 0, "time": entry.ended_s,
			"kind": "Maneuver complete  /  node-1"}), true)
	check("burn.raised_apoapsis", end.apoapsis_m > start.apoapsis_m + 20000.0, true)
	check("burn.cutoff", end.throttle, 0.0)
	reopen(line, "burn.finished")


func _batches(line: Line, goal: float) -> bool:
	var spans := [0.1438679121, 0.000372456, 0.3771102, 1.7024711600137, 0.3333333333, 5.8782147]
	var i := 0
	while line.clock_s < goal:
		var next := minf(goal, line.clock_s + spans[i % spans.size()])
		if not line.advance_to(next) or line.clock_s != next:
			return false
		i += 1
	return true


func _exact_clock() -> void:
	var short := Line.new()
	var design := Library.new().bench.snapshot()
	check("clock.launch", short.launch(design), true)
	check("clock.staging", short.command("stage"), true)
	check("clock.burn", short.burn("add", _node(0.0, 0.0, 100.0)), true)
	check("clock.arm", short.burn("arm"), true)
	var single := Line.new()
	check("clock.copy", single.restore(short.snapshot()), true)
	check("clock.batched", _batches(short, 3.125), true)
	check("clock.single", single.advance(3.125), true)
	check("clock.exact", short.snapshot() == single.snapshot(), true)
	check("clock.rewind", short.advance_to(2.0), false)
	check("clock.nan", short.advance_to(NAN), false)
	check("clock.unrepresentable", short.advance_to(1e300), false)
	check("clock.mismatch", short.active().finish_interval(3.25), false)
	check("clock.negative", short.active().finish_interval(-1.0), false)
	check("clock.fraction", short.advance_to(3.133), true)
	check("clock.fraction_raw", short.active().state.partial_tick, 3.133 * 120.0 - 375.0)
	check("clock.zero", short.advance_to(3.133), true)
	reopen(short, "clock.reopen")


func _malformed(w: Workshop) -> void:
	var original := w.snapshot()
	var pilot := Line.Flight.Computer.new()
	check("reject.launch_control", pilot.engage(w.line.companions()[0], 190000.0), true)
	for key in ["schema", "pilot", "serial", "order", "zero_id", "fractional_id", "counter",
		"missing", "empty", "wrong_type", "simultaneous", "bad_node", "stale", "scheduled",
		"fraction", "control", "drop_trace", "change_time", "wrong_body", "extra_trace", "missing_arm",
		"bad_advisory", "downgrade", "stripped", "early_advisory", "late_arm"]:
		var bad := w.snapshot()
		var first: Dictionary = bad.line.flights[0]
		match key:
			"schema": bad.schema = "vela-workshop/1"
			"pilot": first.erase("pilot")
			"serial": bad.line.serial = 1
			"order": bad.line.flights[1].id = first.id
			"zero_id": first.id = 0
			"fractional_id": first.id = 1.5
			"counter": bad.line.serial = INF
			"missing": first.erase("burns")
			"empty": first.burns = {}
			"wrong_type": first.burns = []
			"simultaneous": first.pilot = pilot.snapshot()
			"bad_node": first.burns.nodes[0].forward_mps = NAN
			"stale": first.burns.run.tick -= 1
			"scheduled": first.burns.run.next_tick += 120
			"fraction": first.burns.run.stamp.partial_tick = 0.0
			"control": first.burns.run.stamp.controls.throttle = 0.0
			"drop_trace": first.events.pop_back()
			"change_time": first.events.back().time -= 0.25
			"wrong_body": first.events.back().body = 1
			"extra_trace": first.events.append(first.events.back().duplicate())
			"missing_arm": first.events = first.events.filter(func(e): return e.kind != "Maneuvers armed")
			"bad_advisory":
				first.events.append({"body": 0, "time": 455.0, "kind": "No usable thrust  /  node-999"})
			"early_advisory":
				first.events.insert(1, {"body": 0, "time": 0.0, "kind": "No usable thrust  /  node-1"})
			"late_arm":
				first.events = first.events.filter(func(e): return e.kind != "Maneuvers armed")
				first.events.append({"body": 0, "time": first.events.back().time, "kind": "Maneuvers armed"})
			"downgrade", "stripped":
				bad.schema = "vela-workshop/1"
				bad.line.schema = "flightline/1"
				bad.line.erase("serial")
				if key == "stripped":
					for flight in bad.line.flights:
						flight.erase("id")
						flight.erase("burns")
		check("reject." + key, w.restore(bad), false)
		check("reject." + key + ".retained", original == w.snapshot(), true)
