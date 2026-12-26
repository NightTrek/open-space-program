extends "res://tests/flightline.gd"
## Replay a powered flight across a checkpoint with the discarded stage selected.
const Shop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const SLOT := "user://resume-trace.json"
const SKEIN := {"system_id": "vela", "version": 1, "body_id": "skein"}
const UNITS := {"tick": "tick", "partial_tick": "tick", "hz": "Hz", "clock_s": "s", "epoch_s": "s",
	"position_m": "m", "velocity_mps": "m/s", "angular_rps": "rad/s", "thrust_n": "N",
	"fuel_kg": "kg", "throttle": "fraction", "part_id": "catalog ID", "frame": "frame key"}


func _initialize() -> void:
	_replay()
	print("DONE ", count)
	quit(1 if failed else 0)


func _replay() -> void:
	var shop := Shop.new()
	var line := shop.line
	# Both launches use the same part numbers, but different frames and tick origins.
	check("trace.spire", shop.library.example("spire"), true)
	check("trace.vela", shop.rollout(), true)
	check("trace.ignite", line.command("stage"), true)
	check("trace.power", line.command("throttle", 1.0), true)
	check("trace.lead", line.advance(0.0625), true)
	if failed:
		return
	var other := _vehicle(line.current(), line.active())
	check("trace.skein", shop.select_site(SKEIN), true)
	check("trace.launch", shop.rollout(), true)
	check("trace.first_stage", line.command("stage"), true)
	check("trace.full", line.command("throttle", 1.0), true)
	check("trace.climb", line.advance(2.0), true)
	check("trace.release", line.command("stage"), true)
	check("trace.split", line.pieces().size(), 2)
	if failed:
		return
	var upper := _vehicle(line.current(), line.active())
	var hz: int = line.active().state.hz
	check("trace.follow", line.select(line.selected, 1), true)
	check("trace.cut", line.command("cut"), true)
	# Let the freshly lit upper engine spool for one solved tick before the checkpoint.
	check("trace.fraction", line.advance(1.25 / hz), true)
	check("trace.pending", line.active().state.partial_tick, 0.25)
	check("trace.detached", line.control_owner(), "detached")
	var start := _sample(line)
	check("trace.vehicles", start.size(), 3)
	if failed:
		return
	check("trace.frames", [start[other].frame.body_id, start[upper].frame.body_id], ["vela", "skein"])
	check("trace.offset", [start[other].partial_tick, start[upper].partial_tick], [0.75, 0.25])
	check("trace.powered", start[upper].thrust_n > 0.0 and start[other].thrust_n > 0.0, true)
	var resumed := Shop.new()
	var pulse := Shop.new()
	check("trace.save", Checkpoint.write(SLOT, shop), true)
	check("trace.resume", Checkpoint.read(SLOT, resumed), true)
	check("trace.control_copy", Checkpoint.read(SLOT, pulse), true)
	if failed:
		return
	_compare(line, resumed.line, pulse.line, start, upper, other)


func _compare(line: Line, resumed: Line, pulse: Line, start: Dictionary, upper: String, other: String) -> void:
	var first := {}
	for step in range(7):
		if step > 0:
			# Spend only the balance of the first tick. A lost fraction now misses it.
			var dt: float = (0.75 if step == 1 else 1.0) / start[upper].hz
			var ok := true
			for run in [line, resumed, pulse]:
				if step == 2 or step == 5:
					ok = ok and _focus(run, upper if step == 2 else other)
				if run == pulse and step in [3, 4]:
					ok = ok and run.command("throttle", 0.5 if step == 3 else 1.0)
				ok = ok and run.advance(dt)
			check("trace.advance.%d" % step, ok, true)
			if failed:
				return
		var reference := _sample(line)
		check("trace.replay.%d" % step, _difference(reference, _sample(resumed)), {})
		if failed:
			return
		if first.is_empty():
			first = _difference(reference, _sample(pulse))
		if step > 0:
			var solved := true
			for key in start:
				solved = solved and reference[key].tick == start[key].tick + step
			check("trace.solved.%d" % step, solved, true)
		if step == 1:
			check("trace.balance", reference[upper].partial_tick, 0.0)
			check("trace.inactive_burn", reference[upper].fuel_kg < start[upper].fuel_kg, true)
			check("trace.vela_burn", reference[other].fuel_kg < start[other].fuel_kg, true)
		if step == 4:
			check("trace.reset_throttle", pulse.active().state.controls.throttle, 1.0)
			check("trace.pulse_fuel", pulse.active().state.fuel_kg > reference[upper].fuel_kg, true)
			# With the command restored, the upper tank still contains the unspent fuel.
			var tank := ""
			for part in line.active().state.parts:
				if part.fuel_kg > 0.0:
					tank = "part.%d.fuel_kg" % part.id
			var residual := _difference(reference, _sample(pulse))
			check("trace.tank", [residual.get("vehicle"), residual.get("tick"), residual.get("field"),
				residual.get("units")], [upper, start[upper].tick + 4, tank, "kg"])
	check("trace.final_selection", _vehicle(line.current(), line.active()), other)
	check("trace.located", first, {"vehicle": upper, "tick": start[upper].tick + 3,
		"field": "controls.throttle", "units": "fraction", "expected": 1.0, "actual": 0.5})


func _vehicle(flight: Line.Flight, body: Line.Craft) -> String:
	for part in body.state.parts:
		if part.parent == 0:
			return "flight.%d.root.%d" % [flight.id, part.id]
	return ""


func _focus(line: Line, vehicle: String) -> bool:
	for flight in line.flights:
		for body in flight.bodies:
			if _vehicle(flight, body) == vehicle:
				return line.select(line.flights.find(flight), flight.bodies.find(body))
	return false


func _sample(line: Line) -> Dictionary:
	var rows := {}
	for flight in line.flights:
		for i in flight.bodies.size():
			var body: Line.Craft = flight.bodies[i]
			var s := body.state
			var row := {"tick": s.tick, "partial_tick": s.partial_tick, "hz": s.hz,
				"clock_s": line.clock_s, "epoch_s": flight.epoch_s, "active": body == line.active(),
				"frame": flight.primary_key(i), "phase": s.phase}
			# Report a changed command before any motion or fuel change it caused.
			for key in s.controls:
				row["controls." + key] = s.controls[key]
			for part in s.parts:
				var prefix := "part.%d." % part.id
				row[prefix + "part_id"] = part.part_id
				row[prefix + "fuel_kg"] = part.fuel_kg
				row[prefix + "lit"] = part.lit
				row[prefix + "spool"] = part.spool
			for key in ["position_m", "velocity_mps", "attitude_q", "angular_rps", "thrust_n", "fuel_kg"]:
				row[key] = s[key]
			rows[_vehicle(flight, body)] = row
	return rows.duplicate(true)


func _difference(expected: Dictionary, actual: Dictionary) -> Dictionary:
	# Union both sets so missing and unexpected vehicles and parts also diverge.
	for vehicle in expected.merged(actual):
		var before: Dictionary = expected.get(vehicle, {})
		var after: Dictionary = actual.get(vehicle, {})
		for field in before.merged(after):
			if before.get(field) != after.get(field):
				var quantity: String = field.rsplit(".", true, 1)[-1]
				return {"vehicle": vehicle, "tick": before.get("tick", after.get("tick")),
					"field": field, "units": UNITS.get(quantity, "1"),
					"expected": before.get(field), "actual": after.get(field)}
	return {}
