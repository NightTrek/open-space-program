extends "res://tests/flightline.gd"
## Both participants are ordinary flightline launches. No fixture injects poses.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const Pair = preload("res://core/berthing/pair.gd")


func _initialize() -> void:
	_rehearsal()
	_gravity()
	_activation()
	_handover()
	_separated()
	_concurrent()
	_mission()
	print("DONE ", count)
	quit(1 if failed else 0)


func _mission() -> void:
	var w := Workshop.new()
	var line := w.line
	check("coupled.empty", line.berthing() == null, true)
	check("coupled.none", line.berth_ids(), [])
	check("coupled.rollout", w.rollout(), true)
	check("coupled.stage", line.command("stage"), true)
	check("coupled.throttle", line.command("throttle", 1.0), true)
	check("coupled.preflight", line.advance(0.375), true)
	var other := Line.new()
	check("coupled.independent", other.restore(line.snapshot()), true)
	var library := w.library.snapshot()
	check("coupled.start", line.rehearse(), true)
	check("coupled.untouched", w.library.snapshot() == library, true)
	check("coupled.ids", line.berth_ids(), [2, 3])
	check("coupled.launches", line.flights.size(), 3)
	var pair: Pair = line.berthing()
	check("coupled.real_chaser", pair.primary == line.active(), true)
	check("coupled.real_receiver", pair.target == line.companions()[2], true)
	check("coupled.chaser_epoch", line.current().epoch_s, 0.375)
	check("coupled.first_log", line.current().events.front().kind, "In formation")
	check("coupled.port", pair.view().a.id, 2)
	check("coupled.start_guided", line.berth("guide"), true)
	check("coupled.inspect_target", line.select(2), true)
	check("coupled.see_same", line.berthing() == pair, true)
	check("coupled.target_clock", line.advance_to(5.390625), true)
	check("coupled.target_physics", pair.target.state.elapsed_s, 5.015625)
	check("coupled.chaser_physics", pair.primary.state.elapsed_s, 5.015625)
	check("coupled.phase", pair.primary.state.partial_tick, 0.875)
	check("coupled.real_thrust", pair.view().used_kg > 0.0, true)
	check("coupled.observe", line.select(0), true)
	check("coupled.unrelated", line.berthing() == null, true)
	check("coupled.by_id", line.berthing(2) == pair, true)
	check("coupled.save", Checkpoint.write("user://coupled-test.json", w), true)
	var resumed := Workshop.new()
	check("coupled.load", Checkpoint.read("user://coupled-test.json", resumed), true)
	check("coupled.same", w.snapshot() == resumed.snapshot(), true)
	check("coupled.finish", line.advance_to(26.0), true)
	check("coupled.reference1", other.advance_to(5.390625), true)
	check("coupled.reference2", other.advance_to(26.0), true)
	check("coupled.no_disruption", line.current().snapshot() == other.current().snapshot(), true)
	for instant in [5.401, 6.228474, 10.7683, 18.931, 26.0]:
		check("coupled.step." + str(instant), resumed.line.advance_to(instant), true)
	check("coupled.equivalent", w.snapshot() == resumed.snapshot(), true)
	check("coupled.attached", pair.view().locked, true)
	_locked(w)
	_corruption(w)
	check("coupled.locked_save", w.restore(w.snapshot()), true)
	line = w.line
	check("coupled.retire_unrelated", line.retire(0), true)
	check("coupled.reindex", line.berth_ids(), [2, 3])
	check("coupled.still_locked", line.berthing().view().locked, true)
	check("coupled.revolve", line.advance_to(3156.25), true)
	reopen(line, "coupled.coast")
	pair = line.berthing()
	check("coupled.detach", line.berth("release"), true)
	check("coupled.spring", pair.view().closure_mps < 0.0, true)
	check("coupled.retreat", line.advance(3.0), true)
	check("coupled.clearing", pair.view().gap_m > 0.0, true)
	check("coupled.dissolve", line.berth("end"), true)
	check("coupled.independent_primary", line.berthing(2) == null, true)
	check("coupled.independent_target", line.berthing(3) == null, true)
	check("coupled.follow", line.advance(12.0), true)
	check("coupled.free_flight", pair.view().gap_m > 1.0, true)
	reopen(line, "coupled.departure")


func _rehearsal() -> void:
	var w := Workshop.new()
	var line := w.line
	var blank := w.snapshot()
	var limited := Pair.Kit.blueprint(true)
	var house := Pair.Kit.blueprint(false)
	check("rehearsal.cold", limited.edit(1, {"fill": 0.62}), true)
	check("rehearsal.name", limited.rename_design("Paper moth"), true)
	check("rehearsal.second_port", house.edit(2, {"enabled": false}), true)
	var tug := limited.snapshot()
	var target := house.snapshot()
	check("rehearsal.bad_plan", line.rehearse({"schema": 0}), false)
	check("rehearsal.absent", line.rehearse(tug, w.library.bench.snapshot()), false)
	check("rehearsal.disabled", line.rehearse(tug, target, 2, 2), false)
	check("rehearsal.existing", line.pair_flights(1, 2), false)
	check("rehearsal.no_target", line.berth("guide"), false)
	check("rehearsal.rates", line.rehearse(tug, target, 2, 6, {"hz": 0}), false)
	check("rehearsal.not_prescribed", line.rehearse(tug, target, 2, 6, {"prescribed": true}), false)
	check("rehearsal.finite", line.rehearse(tug, target, 2, 6, {"right_m": NAN}), false)
	check("rehearsal.no_side_effects", blank == w.snapshot(), true)
	var settings := {"altitude_m": 290000.0, "phase_rad": 1.37, "gap_m": 12.5,
		"inclination_deg": 27.0, "activate": false}
	check("rehearsal.real", line.rehearse(tug, target, 2, 6, settings), true)
	check("rehearsal.schema", w.snapshot().schema, "vela-workshop/3")
	check("rehearsal.line", line.snapshot().schema, "flightline/3")
	var pair := line.berthing()
	check("rehearsal.title", pair.view().primary_name, "Paper moth")
	check("rehearsal.gap", pair.view().gap_m, 12.5, 0.000000003)
	check("rehearsal.altitude", pair.target.state.altitude_m, 290000.0, 0.000000003)
	check("rehearsal.rear", pair.view().b.id, 6)
	check("rehearsal.fuel", pair.primary.state.parts[0].fill, 0.62)
	check("rehearsal.jets_dark", pair.view().jet_count, 0)
	check("rehearsal.activate", line.berth("activate"), true)
	check("rehearsal.jets_lit", pair.view().jet_count, 8)
	check("rehearsal.unmodified", [tug, target] == [limited.snapshot(), house.snapshot()], true)
	check("rehearsal.clone", w.edit_current(), true)
	check("rehearsal.actual_blueprint", w.library.bench.snapshot() == tug, true)
	check("rehearsal.redraft", w.library.bench.edit(1, {"fill": 0.1}), true)
	check("rehearsal.frozen", line.blueprint() == tug, true)
	check("rehearsal.repeat", line.rehearse(w.library.bench.snapshot(), target, 2, 6), true)
	check("rehearsal.new_ids", line.berth_ids(), [3, 4])
	check("rehearsal.old_ids", line.berth_ids(2), [1, 2])
	check("rehearsal.updated", line.active().state.parts[0].fill, 0.1)
	check("rehearsal.original", pair.primary.state.parts[0].fill, 0.62)
	check("rehearsal.sheet", w.restore(w.snapshot()), true)
	check("rehearsal.overflow", w.line.restore(_last_serial(w.line)), true)
	var full := w.snapshot()
	check("rehearsal.need_two", w.line.rehearse(), false)
	check("rehearsal.overflow_atomic", w.snapshot() == full, true)


func _last_serial(line: Line) -> Dictionary:
	var saved := line.snapshot()
	saved.serial = 0x7ffffffffffffffe
	return saved


func _gravity() -> void:
	var line := Line.new()
	check("frame.vela", line.rehearse(), true)
	var empty_program := line.snapshot()
	var previous := empty_program.duplicate(true)
	for body in ["a", "b"]:
		previous.berths[0].session[body].erase("launch_epoch_s")
	check("frame.older", line.restore(previous), true)
	check("frame.rebind", line.snapshot() == empty_program, true)
	var misleading := empty_program.duplicate(true)
	misleading.berths[0].session.clock_offset_s += 0.0001
	check("frame.subtick", line.restore(misleading), false)
	check("frame.elapsed", line.snapshot() == empty_program, true)
	check("frame.end", line.berth("end"), true)
	check("frame.alternate", line.rehearse({}, {}, 0, 0, {"mu": 2.8e13}), true)
	reopen(line, "frame.alternate")
	check("frame.pause", line.berth("end"), true)
	var independent := line.snapshot()
	for kind in ["omitted", "mu", "air", "inconsistent"]:
		var bad := independent.duplicate(true)
		var changed: Dictionary = bad.flights[3]
		match kind:
			"omitted": changed.erase("trial_mu")
			"mu": changed.trial_mu = "invalid"
			"air": changed.bodies[0].environment.pressure_pa = 0.0
			"inconsistent":
				changed.trial_mu = 2.7e13
				changed.bodies[0].environment.mu = 2.7e13
		var copy := Line.new()
		check("frame.bad_" + kind, copy.restore(bad), false)
		check("frame.empty_" + kind, copy.flights.is_empty(), true)
	check("frame.mismatch", line.pair_flights(1, 4), false)
	check("frame.no_takeover", line.snapshot() == independent, true)
	check("frame.reattach", line.pair_flights(3, 4), true)
	line.berthing().target.state.environment.mu *= 1.01
	var changed := line.snapshot()
	check("frame.pause_motion", line.advance(0.1), false)
	check("frame.no_partial", line.snapshot() == changed, true)
	check("frame.hand_off", line.berth("end"), true)
	check("frame.continue", line.advance(0.1), true)


func _activation() -> void:
	var line := Line.new()
	check("witness.start", line.rehearse(), true)
	for status in ["Guide", "Hold", "Brake", "Retreat", "Released", "Missed", "Rebounded"]:
		var bad := line.snapshot()
		var program: Dictionary = bad.berths[0].session.program
		program.status = status
		if status not in ["Released", "Missed", "Rebounded"]:
			program.mode = status.to_lower()
		check("witness.unsupported." + status, Line.new().restore(bad), false)
	check("witness.guide", line.berth("guide"), true)
	check("witness.real", line.restore(line.snapshot()), true)
	var changed := line.snapshot()
	changed.berths[0].session.program.mode = "manual"
	changed.berths[0].session.program.status = "Manual"
	check("witness.bypassed", line.restore(changed), false)
	check("witness.retained", line.berthing().view().mode, "guide")
	check("witness.manual", line.berth("manual"), true)
	check("witness.traced", line.restore(line.snapshot()), true)


func _handover() -> void:
	var line := Line.new()
	check("handover.prepare", line.rehearse(), true)
	check("handover.manual_mode", line.berth("manual"), true)
	check("handover.jets", line.berth("thrust", {"right": 0.3, "forward": 0.25}), true)
	check("handover.turn", line.berth("turn", {"yaw": 0.25}), true)
	check("handover.burn", line.advance(0.125), true)
	check("handover.paid", line.berthing().view().used_kg > 0.0, true)
	check("handover.brake", line.berth("brake"), true)
	check("handover.hold", line.berth("hold", {"gap_m": 44.0}), true)
	check("handover.retreat", line.berth("retreat"), true)
	check("handover.guide", line.berth("guide"), true)
	var sample := line.snapshot()
	check("handover.duplicate", line.pair_flights(2, 1), false)
	check("handover.wrong_value", line.command("pitch", NAN), false)
	check("handover.bogus", line.command("noodle", 1.0), false)
	check("handover.bad_guide", line.guide(-4.0), false)
	check("handover.absent_stage", line.command("stage"), false)
	check("handover.no_draft", line.burn("arm"), false)
	check("handover.nonsense", line.berth("end", {"unused": true}), false)
	check("handover.cold_release", line.berth("release"), false)
	check("handover.unchanged", sample == line.snapshot(), true)
	check("handover.program", line.guide(180000.0), true)
	check("handover.guide_owns", line.computer().active() and not line.berthing(), true)
	check("handover.rejoin", line.pair_flights(1, 2), true)
	check("handover.stand_down", not line.computer().active(), true)
	check("handover.draft", line.burn("add", _burn()), true)
	check("handover.no_unplanned_cut", line.berth_ids(), [1, 2])
	check("handover.arm", line.burn("arm"), true)
	check("handover.stop_for_burn", line.berthing() == null and line.burns().active(), true)
	sample = line.snapshot()
	var attempts := [[1, 1, 0, 0, {}], [1, 3, 0, 0, {}], [1, 2, 4, 2, {}], [1, 2, 2, 3, {}],
			[1, 2, 2, 2, {"prescribed": true}], [1, 2, 2, 2, {"activate": 1}], [2, 1, 2, 2, {"activate": true}]]
	for i in attempts.size():
		check("handover.refuse." + str(i), line.callv("pair_flights", attempts[i]), false)
	check("handover.keep_burn", line.snapshot() == sample, true)
	check("handover.valid", line.pair_flights(1, 2, 2, 6), true)
	check("handover.actual_port", line.berthing().view().b.id, 6)
	check("handover.change", line.berth("ports", {"primary_port": 2, "target_port": 2}), true)
	check("handover.queue_stopped", line.burns().active(), false)
	check("handover.draft_kept", line.burns().view(line.active()).nodes.size(), 1)
	check("handover.command", line.command("roll", 0.35), true)
	check("handover.manual_roll", line.active().state.controls.roll, 0.35)
	check("handover.release_both", line.berthing(2) == null, true)
	check("handover.reopen", line.pair_flights(1, 2), true)
	check("handover.select", line.select(1), true)
	check("handover.manual", line.command("manual"), true)
	check("handover.receiver", line.berthing(1) == null, true)
	check("handover.again", line.pair_flights(1, 2), true)
	check("handover.retire", line.retire(0), true)
	check("handover.survivor", line.current().id, 2)
	check("handover.independent", line.berthing() == null, true)
	reopen(line, "handover.reopened")


func _burn() -> Dictionary:
	return {"epoch_s": 200.0, "forward_mps": 20.0, "outward_mps": 0.0, "normal_mps": 0.0}


func _separated() -> void:
	var line := Line.new()
	var plan := Library.new().bench
	check("separate.fitting", plan.place("haven_125", 1, "top"), true)
	check("separate.launch", line.launch(plan.snapshot()), true)
	check("separate.ignite", line.command("stage"), true)
	check("separate.ignite_flow", line.command("throttle", 0.9), true)
	check("separate.flight", line.advance(0.25), true)
	check("separate.split", line.command("stage"), true)
	check("separate.pieces", line.pieces().size(), 2)
	check("separate.ascent", line.guide(150000.0), true)
	var other := Pair.Kit.blueprint(true)
	check("separate.launch_second", line.launch(other.snapshot()), true)
	check("separate.start_burn", line.burn("add", _burn()), true)
	check("separate.arm", line.burn("arm"), true)
	var before := line.snapshot()
	var copy := Line.new()
	check("separate.v2", copy.restore(before), true)
	check("separate.old_schema", before.schema, "flightline/2")
	check("separate.join", line.pair_flights(2, 1, 2, plan.selected, {"activate": true}), true)
	check("separate.original_order", line.berth_ids(), [2, 1])
	check("separate.focus", line.current().id, 2)
	check("separate.cut_launch", line.flights[0].pilot.active(), false)
	check("separate.cut_burn", line.burns().active(), false)
	check("separate.open_jets", line.berthing().view().jet_count, 8)
	for i in 2:
		for key in ["position_m", "velocity_mps", "attitude_q", "burned_kg", "parts"]:
			if i and key == "parts":
				continue
			var state: Dictionary = line.flights[i].bodies[0].state
			check("separate.retain.%d.%s" % [i, key], state[key] == before.flights[i].bodies[0][key], true)
	check("separate.pick", line.select(0, 1), true)
	check("separate.hidden", line.berthing() == null, true)
	check("separate.cannot_command", line.berth("guide"), false)
	check("separate.power", line.command("brake", 1.0), true)
	check("separate.other", copy.select(0, 1), true)
	check("separate.manual", copy.command("brake", 1.0), true)
	check("separate.target_epoch", line.advance_to(0.375), true)
	check("separate.control_epoch", copy.advance_to(0.375), true)
	check("separate.checked", line.active().snapshot() == copy.active().snapshot(), true)
	check("separate.earlier", line.berthing(1).target.state.elapsed_s, 0.375)
	check("separate.later", line.berthing(1).primary.state.elapsed_s, 0.125)
	check("separate.selected", line.berth_ids(1), [2, 1])
	reopen(line, "separate.frozen")
	check("separate.primary", line.select(0), true)
	check("separate.end", line.berth("end"), true)
	check("separate.stage_still", line.pieces().size(), 2)
	reopen(line, "separate.post")


func _concurrent() -> void:
	var line := Line.new()
	var delta := 0.5 / 120.0
	check("tandem.first", line.rehearse(), true)
	check("tandem.leave", line.berth("end"), true)
	check("tandem.interval", line.advance(delta), true)
	check("tandem.second", line.rehearse(), true)
	check("tandem.stop", line.berth("end"), true)
	check("tandem.second_lead", line.pair_flights(3, 2), true)
	check("tandem.guide", line.berth("guide"), true)
	check("tandem.first_lead", line.pair_flights(1, 4), true)
	check("tandem.wait", line.berth("hold"), true)
	check("tandem.duplicate", line.pair_flights(1, 2), false)
	check("tandem.advance", line.advance_to(delta * 2.0), true)
	check("tandem.aligned_early", line.berthing(3).view().gap_m, 40.0, 0.01)
	check("tandem.aligned_late", line.berthing(1).view().gap_m, 40.0, 0.01)
	check("tandem.again", line.advance_to(delta * 2.0), true)
	check("tandem.forward", line.advance_to(0.768134), true)
	check("tandem.first_id", line.berth_ids(4), [1, 4])
	check("tandem.second_id", line.berth_ids(2), [3, 2])
	reopen(line, "tandem.same")
	var quick := Line.new()
	check("tandem.control", quick.restore(line.snapshot()), true)
	check("tandem.neutral", line.command("manual"), true)
	check("tandem.retire", line.retire(0), true)
	check("tandem.unpaired", line.retire(2), true)
	check("tandem.by_position", line.select(0), true)
	check("tandem.new_indices", line.berth_ids(), [3, 2])
	for t in [1.47671, 2.6651]:
		check("tandem.advance." + str(t), line.advance_to(t), true)
	check("tandem.reference", quick.advance_to(2.6651), true)
	check("tandem.stable", line.berthing().snapshot() == quick.berthing(3).snapshot(), true)
	check("tandem.lock", line.advance_to(17.5), true)
	check("tandem.latched", line.berthing().view().locked, true)
	check("tandem.launch_delta", line.berthing().target.state.elapsed_s - line.berthing().primary.state.elapsed_s,
		delta, 1.0e-12)
	var first_time: float = line.flights[1].events.back().time
	var second_time: float = line.flights[0].events.back().time
	check("tandem.event_delta", second_time - first_time, delta, 1.0e-12)
	check("tandem.event_at_contact", first_time < 17.0, true)
	reopen(line, "tandem.latched")
	check("tandem.release", line.berth("release"), true)
	check("tandem.return", line.berth("end"), true)
	reopen(line, "tandem.returned")


func _locked(w: Workshop) -> void:
	var line := w.line
	check("joint.focus_receiver", line.select(2), true)
	check("joint.readings", line.command("analysis", 1.0), true)
	check("joint.writing_allowed", line.burn("add", _burn()), true)
	var held := w.snapshot()
	check("joint.no_independent_manual", line.command("manual"), false)
	check("joint.no_pilot", line.guide(110000.0), false)
	check("joint.no_arming", line.burn("arm"), false)
	check("joint.no_abandon", line.berth("end"), false)
	check("joint.no_thrust", line.berth("thrust", {"right": 1.0}), false)
	check("joint.no_stage", line.command("stage"), false)
	check("joint.no_retire_lead", line.retire(1), false)
	check("joint.no_retire_receiver", line.retire(2), false)
	check("joint.unchanged", w.snapshot() == held, true)
	check("joint.restore_selection", line.select(0), true)


func _corruption(w: Workshop) -> void:
	var pristine := w.snapshot()
	var original := w.line.berthing(2)
	var lead: Dictionary = pristine.line.flights[1]
	var proof: Dictionary = pristine.line.berths[0].session
	check("restore.no_duplicate", not proof.has("primary") and not proof.has("target"), true)
	check("restore.single_lock", lead.events.filter(func(e): return e.kind.ends_with("Locked")).size(), 1)
	var rogue := Line.new()
	check("restore.shadow", rogue.restore(pristine.line), true)
	check("restore.bad_controller", rogue.flights[1].pilot.engage(rogue.flights[1].bodies[0], 150000.0), true)
	var frozen := rogue.snapshot()
	check("restore.conflict", rogue.advance(0.125), false)
	check("restore.no_motion", frozen == rogue.snapshot(), true)
	var alterations := ["drop", "empty", "disable", "older", "repeat", "self", "missing", "fractional", "foreign",
		"malformed", "bad_log", "no_trace", "from_debris", "changed_contact", "lost_begin", "altered_origin",
		"role", "no_log", "duplicate_release", "joint", "position", "port", "primary", "extra", "reference",
		"actuator", "competition", "offset", "activity", "wheel", "momentum", "wrong_root"]
	for key in alterations:
		var bad := pristine.duplicate(true)
		var slot: Dictionary = bad.line.berths[0]
		var record: Dictionary = slot.session
		var a: Dictionary = bad.line.flights[1]
		var b: Dictionary = bad.line.flights[2]
		match key:
			"drop": bad.line.erase("berths")
			"empty": bad.line.berths.clear()
			"disable": bad.line.berths = null
			"older":
				bad.line.erase("berths")
				bad.line.schema = "flightline/2"
				bad.schema = "vela-workshop/2"
			"repeat": bad.line.berths.append(slot.duplicate(true))
			"self": slot.primary_id = slot.target_id
			"missing": slot.primary_id = bad.line.serial + 1
			"fractional": slot.primary_id = 2.5
			"foreign": slot.target_id = 1
			"malformed": slot.target_id = []
			"bad_log": b.events.pop_back()
			"no_trace": a.events.resize(1)
			"from_debris": a.events[1].body = 1
			"changed_contact": b.events.back().time += 0.0001
			"lost_begin": b.events.remove_at(1)
			"altered_origin": a.events[0].kind = "On pad"
			"role": a.events[1].kind = "Berth  /  3 → 2  /  Begin"
			"no_log": record.program.events.clear()
			"duplicate_release": a.events.back().kind = "Berth  /  2 → 3  /  Released"
			"joint": record.program.joint.first.kg += 1.0
			"position": record.b.position_m[1] += 1.0
			"port": record.a.fitting.id = 1
			"primary": record.primary = a.bodies[0].duplicate(true)
			"extra": slot["ghost"] = 1
			"reference": record.prescribed = true
			"actuator": record.program.controls.pitch = 1.0
			"competition": a.pilot = frozen.flights[1].pilot
			"offset": record.clock_offset_s += 0.0001
			"activity": record.program.mode = "manual"
			"wheel": record.program.joint.wheels[1] += 1.0
			"momentum": record.program.joint.v[2] += 2.0
			"wrong_root": bad.schema = "vela-workshop/1"
		check("restore.invalid." + key, w.restore(bad), false)
		check("restore.identity." + key, w.line.berthing(2) == original, true)
		check("restore.atomic." + key, w.snapshot() == pristine, true)
