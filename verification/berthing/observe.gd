extends SceneTree
## The Python runner supplies only commands and a disposable user directory.
const Workshop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
var workshop: Workshop
var checkpoint_path: String
var saved := {}


func _setup(tug: int, port: int) -> bool:
	workshop = Workshop.new()
	checkpoint_path = "user://berthing-%d-%d.json" % [tug, port]
	saved = {}
	var line := workshop.line
	# Both rehearsals generate the same receiver pose. Keep launch 2,
	# retire launch 4 before the clock moves, and retain two real chasers.
	for id in [1, 3]:
		var setup := {"mu": 0.0, "gap_m": 0.033 if id == tug else 100.0, "closure_mps": 0.12,
			"right_m": 0.0, "up_m": 0.0, "pitch_deg": 0.0, "yaw_deg": 0.0, "roll_deg": 0.0,
			"right_mps": 0.0, "up_mps": 0.0}
		if not line.rehearse({}, {}, 2, port, setup) or not line.berth("end"):
			return false
	return line.retire(3)


func _apply(action: String, flight: int, port: int) -> bool:
	var line := workshop.line
	match action:
		"pair": return line.pair_flights(flight, 2, 2, port)
		"contact": return line.advance(0.325)
		"release", "end": return line.berth(action)
		"manual": return line.command("manual")
		"save":
			saved = workshop.snapshot()
			return Checkpoint.write(checkpoint_path, workshop)
		"restore":
			var fresh := Workshop.new()
			if not Checkpoint.read(checkpoint_path, fresh):
				return false
			workshop = fresh
			return true
		"damaged":
			var bad := workshop.snapshot()
			bad.line.berths.append(bad.line.berths[0].duplicate(true))
			return workshop.restore(bad)
	push_error("Unknown observation command")
	return false


func _slots(records: Array) -> Array:
	var line := workshop.line
	var selection := line.selected
	var out := []
	var paired := 0
	for i in line.flights.size():
		if not line.select(i) or line.current().id != i + 1 or line.current().steering_count():
			return []
		var owner := line.control_owner()
		var ids := line.berth_ids(i + 1)
		var pair := line.berthing(i + 1)
		if not pair and not ids:
			out.append([0, 0, 0, owner])
			continue
		if not pair or ids.size() != 2 or (i + 1) not in ids or records.size() != 1:
			return []
		paired += 1
		var v := pair.view()
		var record: Dictionary = records[0]
		var session: Dictionary = record.session
		if ids != [record.primary_id, record.target_id] or pair != line.berthing(ids[0]) \
				or pair != line.berthing(ids[1]) or pair.primary != line.flights[ids[0] - 1].bodies[0] \
				or pair.target != line.flights[ids[1] - 1].bodies[0]:
			return []
		if v.a.id != session.a.fitting.id or v.b.id != session.b.fitting.id \
				or v.locked != (owner == "locked") or v.locked == session.program.joint.is_empty():
			return []
		if i + 1 == ids[0]:
			out.append([v.a.id, ids[1], v.b.id, owner])
		else:
			out.append([v.b.id, ids[0], v.a.id, owner])
	if not line.select(selection) or paired != 2 * records.size():
		return []
	return out


func _trial(commands: Array) -> Array:
	if not _setup(int(commands[0][1]), int(commands[0][2])):
		return []
	var rows := []
	for cmd in commands:
		var action: String = cmd[0]
		var flight := int(cmd[1])
		var line := workshop.line
		# Selection is an independent operation. Measure rejection from the
		# resulting focus, before asking for a release or controller handoff.
		if action in ["release", "end", "manual"] and not line.select(flight - 1):
			return []
		var before := workshop.snapshot()
		var pair := line.berthing(2)
		var accepted := _apply(action, flight, int(cmd[2]))
		var after := workshop.snapshot()
		var row := {"accepted": accepted}
		if not accepted:
			row.reason = line.reason
			row.unchanged = before == after and line == workshop.line and pair == line.berthing(2)
		if action == "restore":
			row.exact = after == saved
		row.slots = _slots(after.line.berths)
		rows.append(row)
	return rows


func _initialize() -> void:
	var trials: Array = JSON.parse_string(OS.get_cmdline_user_args()[0])
	for commands in trials:
		var rows := _trial(commands)
		if not rows:
			printerr("Could not run docking trial ", commands[0])
			quit(1)
			return
		print("OBS ", JSON.stringify(rows))
	quit(0)
