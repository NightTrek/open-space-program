extends SceneTree
## SIM-01. Integer eighths of one 120 Hz step define the control schedule.
## Each mark samples both bodies after its command, before the next advance.
const Line := preload("res://core/flightline/runway.gd")
const Library := preload("res://core/drafting/library.gd")
const Wire := preload("res://core/storage/wire.gd")
const HZ := 120
const UNITS := 8.0 * HZ
# Nonzero launch time. At each mark (epoch - launch) * HZ recovers
# the exact scheduled eighth, even with irregular display steps between.
const EPOCH := 1.0 / 256.0
const ID := 1 << 53
const DRUM := ID + 3
const KITE := ID + 4
const SPLITTER := ID + 5
const CASK := ID + 6
const TOWLINE := ID + 7
const PHYSICS := ["position_m", "attitude_q", "velocity_mps", "angular_rps",
	"mass_kg", "fuel_kg", "burned_kg", "impulse_ns"]
const MARKS := {
	"pad": 0, "ready": 3, "ignite": 3, "pending": 7, "first": 8,
	"pitch": 120 * 8, "cut": 180 * 8,
	"split": 200 * 8 + 3, "booster": 216 * 8 + 3, "save": 224 * 8 + 3,
	"stop": 232 * 8 + 3, "held": 232 * 8 + 7, "edge": 233 * 8, "late": 233 * 8 + 3,
	"upper": 260 * 8 + 3, "coast": 300 * 8 + 3,
}
var checks := 0
var failed := false


func check(id: String, ok: bool) -> void:
	checks += 1
	failed = failed or not ok
	print("CASE ", JSON.stringify({"id": "CLOCK." + id, "ok": ok, "expected": true, "actual": ok}))


# Launch ID 2 at index 0. Part IDs exceed the exact-integer range of
# plain JSON numbers. A checkpoint has to preserve the real graph keys.
func _launch(line: Line) -> bool:
	var library := Library.new()
	if not library.example("spire"):
		return false
	var plan := library.bench.snapshot()
	if not line.launch(plan) or not line.retire(0) or not line.advance(EPOCH):
		return false
	for part in plan.parts:
		part.id += ID
		if part.parent:
			part.parent += ID
	plan.serial += ID
	plan.selected += ID
	return line.launch(plan)


# Check range time exactly against each requested sum. Its offset from
# the nominal epoch is reported separately from the solver's pending time.
func _interval(line: Line, units: int) -> bool:
	var dt := units / UNITS
	var expected := line.clock_s + dt
	return line.advance(dt) and line.clock_s == expected


func _advance(line: Line, start: int, end: int, mode: String) -> bool:
	if mode == "bulk":
		return _interval(line, end - start)
	var frame := 0
	if mode == "absolute":
		# Display intervals need not land on any fraction of a tick.
		const FPS := [144.0, 59.94, 37.0, 240.0, 15.0]
		var finish := EPOCH + end / UNITS
		while line.clock_s < finish:
			var target := minf(finish, line.clock_s + 1.0 / FPS[frame % FPS.size()])
			if not line.advance_to(target) or line.clock_s != target:
				return false
			frame += 1
		return true
	# These uneven durations recover exact eighths after multiplication
	# by 120. The separate range clock still adds rounded binary64 seconds.
	const FRAMES := [1, 17, 5, 23, 2, 29, 8]
	while start < end:
		var step := mini(end - start, FRAMES[frame % FRAMES.size()])
		if not _interval(line, step):
			return false
		start += step
		frame += 1
	return true


func _control(line: Line, mark: String, late: bool) -> bool:
	match mark:
		"ignite": return line.command("stage") and line.command("throttle", 1.0)
		"pitch": return line.command("pitch", 0.125)
		"cut": return line.command("cut")
		"split": return line.command("stage") and line.command("throttle", 0.7)
		"booster": return line.select(0, 1) and line.command("throttle", 0.25)
		"stop": return late or line.command("cut")
		"late": return not late or line.command("cut")
		"upper": return line.select(0, 0) and line.command("cut")
	return true


func _sample(line: Line) -> Dictionary:
	var row := {"flight": line.current().id, "focus": line.focus, "events": line.current().events,
		"pieces": [], "tanks": {}, "stages": {}, "controls": [], "next": []}
	for piece in line.pieces().size():
		var s: Dictionary = line.pieces()[piece].state
		var physics := {}
		for field in PHYSICS:
			physics[field] = s[field]
		row.pieces.append(physics)
		row.controls.append(s.controls)
		row.next.append(s.stage)
		for p in s.parts:
			row.stages[p.id] = [piece, p.parent, p.part_id, p.stage, p.lit, p.released]
			if p.id in [DRUM, CASK]:
				row.tanks[p.id] = p.fuel_kg
	return row.duplicate(true)


func _replay(mode: String) -> Dictionary:
	var line := Line.new()
	var trace := {}
	var delayed := mode == "shift"
	var start := 0
	var drift := 0.0
	var launched := _launch(line)
	check(mode + ".launch", launched)
	if not launched:
		return {}
	for mark in MARKS:
		var end: int = MARKS[mark]
		var tag := mode + "." + str(mark)
		var ok := _advance(line, start, end, mode) and _control(line, mark, delayed)
		check(tag + ".commands", ok)
		if not ok:
			print(tag, " rejected at ", end, " eighths  ", line.reason)
			return {}
		if mode != "bulk" and mark in ["ignite", "save"]:
			var wire := JSON.stringify(Wire.encode(line.snapshot()))
			line = Line.new()
			var restored := line.restore(Wire.decode(JSON.parse_string(wire)))
			check(tag + ".wire", restored and JSON.stringify(Wire.encode(line.snapshot())) == wire)
			if not restored:
				return {}
		var split := end >= MARKS.split
		var focus := int(end >= MARKS.booster and end < MARKS.upper)
		check(tag + ".identity", line.current().id == 2 and line.current().epoch_s == EPOCH
			and line.focus == focus and line.pieces().size() == 1 + int(split)
			and line.active() == line.pieces()[focus])
		for piece in line.pieces().size():
			var s: Dictionary = line.pieces()[piece].state
			check(tag + ".clock%d" % piece, s.hz == HZ and s.tick == (end >> 3)
				and s.partial_tick == (end % 8) / 8.0 and s.elapsed_s == end / UNITS)
		drift = maxf(drift, absf(line.clock_s - (EPOCH + end / UNITS)))
		trace[mark] = _sample(line)
		# Includes part spool, actuator and contact state. The independent
		# range clock is checked on each call outside this flight record.
		trace[mark].record = JSON.stringify(Wire.encode(line.current().snapshot()))
		start = end
	print("CLOCK ", mode, " peak range clock delta (s) %.18f" % drift)
	return trace


func _compare(mode: String, reference: Dictionary, trace: Dictionary) -> void:
	for mark in MARKS:
		for field in reference[mark]:
			var ok: bool = reference[mark][field] == trace[mark][field]
			check(mode + "." + mark + "." + field, ok)
			if not ok and field != "record":
				print("CLOCK ", mode, " at ", MARKS[mark], " eighths, ", field,
					" expected ", reference[mark][field], " got ", trace[mark][field])


func _witness(t: Dictionary) -> void:
	check("ready", t.ready.next == [0] and t.ready.controls[0].throttle == 0.0
		and t.ready.pieces == t.pad.pieces and t.ready.tanks == t.pad.tanks)
	check("pending.no_step", t.pad.pieces == t.pending.pieces and t.pad.tanks == t.pending.tanks)
	check("ignition", t.ignite.next == [1] and t.ignite.controls[0].throttle == 1.0
		and t.ignite.stages[TOWLINE] == [0, CASK, "towline", 0, true, false]
		and t.first.tanks[CASK] < t.pad.tanks[CASK] and t.first.tanks[DRUM] == t.pad.tanks[DRUM])
	check("steering", t.cut.pieces[0].angular_rps != t.pitch.pieces[0].angular_rps)
	check("staging", t.cut.next == [1] and t.split.next == [-1, -1]
		and t.split.stages[KITE] == [0, DRUM, "kite", 1, true, false]
		and t.split.stages[SPLITTER] == [1, 0, "split_160", 1, false, true]
		and t.split.stages[CASK] == [1, SPLITTER, "cask", 0, false, false])
	check("events", t.coast.events.filter(func(e): return e.kind.begins_with("Stage") or e.kind == "Separated") == [
		{"body": 0, "time": MARKS.ignite / UNITS, "kind": "Stage 0"},
		{"body": 0, "time": MARKS.split / UNITS, "kind": "Stage 1"},
		{"body": 1, "time": MARKS.split / UNITS, "kind": "Separated"}])
	check("cut.no_debit", t.cut.tanks == t.split.tanks and t.split.tanks[CASK] == t.booster.tanks[CASK])
	check("split.accounting", t.split.pieces[0].burned_kg == 0.0
		and t.split.pieces[1].burned_kg == t.pad.tanks[CASK] - t.split.tanks[CASK]
		and t.split.pieces[1].impulse_ns == 0.0
		and t.split.pieces[0].impulse_ns == t.cut.pieces[0].impulse_ns)
	check("restart.both", t.save.tanks[CASK] < t.booster.tanks[CASK] and t.save.tanks[DRUM] < t.booster.tanks[DRUM])
	check("restart.stop_one", t.stop.tanks[CASK] == t.upper.tanks[CASK] and t.stop.tanks[DRUM] > t.upper.tanks[DRUM])
	check("coast.no_debit", t.upper.tanks == t.coast.tanks)


# "cut" clears throttle and spool immediately. Already solved motion and
# tank mass can only diverge when the next physics step is committed.
func _edge(t: Dictionary, late: Dictionary) -> void:
	var command := ""
	var motion := ""
	for mark in MARKS:
		if command.is_empty() and t[mark].controls != late[mark].controls:
			command = mark
		if motion.is_empty() and t[mark].pieces != late[mark].pieces:
			motion = mark
		check("shift." + mark + ".primary", t[mark].pieces[0] == late[mark].pieces[0])
	check("shift.first_input", command == "stop" and MARKS.late - MARKS.stop == 8)
	check("shift.first_physics", motion == "edge" and t.held.tanks == late.held.tanks)
	check("shift.extra_step", late.edge.tanks[CASK] < t.edge.tanks[CASK]
		and late.edge.pieces[1].burned_kg > t.edge.pieces[1].burned_kg
		and late.edge.pieces[1].impulse_ns > t.edge.pieces[1].impulse_ns
		and late.edge.pieces[1].velocity_mps != t.edge.pieces[1].velocity_mps)
	check("shift.latched", t.late.controls == late.late.controls and late.coast.tanks[CASK] == late.edge.tanks[CASK])
	print("CLOCK first different command (tick) ", MARKS.get(command, -1) / 8.0,
		" first different solved state (tick) ", MARKS.get(motion, -1) / 8.0,
		" extra debit on tank ", CASK, " (kg) ", t.edge.tanks[CASK] - late.edge.tanks[CASK])


func _initialize() -> void:
	var reference := _replay("bulk")
	if reference:
		_witness(reference)
		for mode in ["irregular", "absolute", "shift"]:
			var trace := _replay(mode)
			if trace:
				if mode == "shift":
					_edge(reference, trace)
				else:
					_compare(mode, reference, trace)
	print("DONE ", checks)
	quit(1 if failed else 0)
