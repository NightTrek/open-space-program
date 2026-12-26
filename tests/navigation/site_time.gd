extends "res://tests/projection.gd"
## Two flights occupy an identical inertial state on the same solved
## world sample. Their launch ages and local maneuver clocks differ.
const Craft = preload("res://core/rigid/craft.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const Library = preload("res://core/drafting/library.gd")
const Computer = preload("res://core/autopilot/computer.gd")
const Readings = preload("res://core/autopilot/readings.gd")
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Monitor = preload("res://core/descent/monitor.gd")
const POD := {"parts": [{"id": 1, "parent": 0, "part_id": "pod", "transform": Transform3D.IDENTITY}]}
const WORLD_S := 7850.5
const AGE_S := 24
const RATE := [-0.0004, 0.00001, 0.00002]


func _initialize() -> void:
	var ships := _flights()
	_compare(ships[0], ships[1])
	_poles()
	_departure(ships[0], ships[1])
	_forecast(ships[0])
	_legacy(ships[1])
	print("DONE ", checks)
	quit(1 if failures else 0)


func _flights(prefix := "site") -> Array[Craft]:
	var first := Craft.new()
	var next := Craft.new()
	var trial := {"density_kg_m3": 0.0, "pressure_pa": 0.0, "rotation_rps": RATE}
	var pose := {"environment": trial, "position_m": [-10000.0, R + 32000.0, 3000.0],
		"velocity_mps": [90.0, -80.0, -150.0]}
	check(prefix + ".first", first.configure(POD, pose), true)
	first.reference = Reference.new(WORLD_S - AGE_S)
	check(prefix + ".flying", first.advance_to_tick(first.state.hz * AGE_S, 0.625), true)
	pose.position_m = first.state.position_m
	pose.velocity_mps = first.state.velocity_mps
	check(prefix + ".next", next.configure(POD, pose), true)
	next.reference = Reference.new(WORLD_S)
	check(prefix + ".ready", next.advance_to_tick(0, 0.625), true)
	check(prefix + ".ages", first.state.elapsed_s - next.state.elapsed_s, AGE_S)
	check(prefix + ".same_clock", first.reference.launch_epoch_s + first.state.elapsed_s,
		next.reference.launch_epoch_s + next.state.elapsed_s)
	check(prefix + ".same_position", first.state.position_m, next.state.position_m)
	check(prefix + ".same_velocity", first.state.velocity_mps, next.state.velocity_mps)
	return [first, next]


func _compare(first: Craft, next: Craft) -> void:
	var old := first.snapshot()
	var young := next.snapshot()
	var a := Coast.new()
	var b := Coast.new()
	check("site.path_a", a.read(first.state, first.launch_epoch_s()), true)
	check("site.path_b", b.read(next.state, next.launch_epoch_s()), true)
	check("site.origin_a", first.launch_epoch_s(), WORLD_S - AGE_S)
	check("site.origin_b", next.launch_epoch_s(), WORLD_S)
	check("site.sample_a", first.solved_epoch_s(), WORLD_S)
	check("site.sample_b", next.solved_epoch_s(), WORLD_S)
	check("site.world_a", a.world_s, WORLD_S)
	check("site.world_b", b.world_s, WORLD_S)
	check("site.burn_a", a.epoch_s, AGE_S)
	check("site.burn_b", b.epoch_s, 0.0)
	check("site.same_lon", a.initial.lon_rad, b.initial.lon_rad)
	check("site.same_lat", a.initial.lat_rad, b.initial.lat_rad)
	check("site.future", a.curve(8) == b.curve(8), true)
	var solved := F.rotate(F.spin(F.IDENTITY, RATE, -WORLD_S), first.state.position_m)
	check("site.solved", a.initial.lon_rad, atan2(-solved[2], solved[1]), 1e-14)
	var here := Monitor.read(first, {}, 8)
	var there := Monitor.read(next, {}, 8)
	check("site.approach", here.status, "approach")
	check("site.here", here.track.lon_rad, a.initial.lon_rad, 1e-14)
	check("site.bearing", here.track.heading_rad, there.track.heading_rad)
	check("site.course", here.track.forward, there.track.forward)
	check("site.route", here.route == there.route, true)
	check("site.touchdown", here.contact.time_s, there.contact.time_s)
	check("site.impact", here.contact.track.lon_rad, there.contact.track.lon_rad)
	check("site.immutable", first.snapshot() == old and next.snapshot() == young, true)


func _poles() -> void:
	var pose := source(INNER, 0.0, 1000.0, {"rotation_rps": RATE})
	var turn := F.spin(F.IDENTITY, RATE, WORLD_S)
	var chart := Coast.new()
	for side in [-1.0, 1.0]:
		var tag := "north" if side < 0.0 else "south"
		pose.position_m = F.rotate(turn, [side * INNER, 0.0, 0.0])
		pose.velocity_mps = F.rotate(turn, [0.0, 0.0, 1000.0])
		check(tag + ".polar", chart.read(pose, WORLD_S), true)
		var track := Monitor.Ground.sample(pose, pose.environment, WORLD_S)
		check(tag + ".pole", chart.initial.lat_rad, -side * PI * 0.5, 1e-14)
		check(tag + ".meridian", chart.initial.lon_rad, track.lon_rad)
		# A metre from the axis, longitude is well defined. The
		# round-trip angular uncertainty scales with radius / offset.
		pose.position_m = F.rotate(turn, [side * INNER, 0.0, -1.0])
		check(tag + ".near", chart.read(pose, WORLD_S), true)
		check(tag + ".east", chart.initial.lon_rad, PI * 0.5, 32.0 * Coast.Universal.EPS * INNER)


func _departure(first: Craft, next: Craft) -> void:
	var a := Readings.sample(first, [first], {}, 120000.0, 90.0)
	var b := Readings.sample(next, [next], {}, 120000.0, 90.0)
	check("site.departure", a.track == b.track, true)
	check("site.navigation", a.track == Monitor.read(first).track, true)
	check("site.axes", a.plan.normal, b.plan.normal)
	# Geographic east is orthogonal to the live pole and local vertical.
	var pole := F.rotate(F.spin(F.IDENTITY, RATE, WORLD_S), [-1.0, 0.0, 0.0])
	var right := F.cross(pole, first.state.position_m)
	var east := F.scale(right, 1.0 / F.norm(right))
	check("site.east", offset(a.plan.forward, east), 0.0, 1e-14)
	var library := Library.new()
	check("site.hardware", library.example("dart"), true)
	var ship := Craft.new()
	check("site.prepare", ship.configure(library.bench.resolved(), {"environment": next.state.environment,
		"position_m": next.state.position_m, "velocity_mps": next.state.velocity_mps}), true)
	ship.reference = next.reference
	ship.stage()
	var guidance := Computer.new()
	check("site.authority", guidance.engage(ship, 120000.0, 90.0), true)
	if not guidance.active():
		return
	var plane := F.cross(ship.state.position_m, east)
	check("site.program", offset(guidance.state.normal, F.scale(plane, 1.0 / F.norm(plane))), 0.0, 1e-14)
	var guided := Readings.sample(ship, [ship], guidance.state, 120000.0, 30.0)
	check("site.frozen", guided.plan.heading_deg, 90.0, 1e-12)
	check("site.guided", offset(guided.plan.forward, east), 0.0, 1e-14)


func _legacy(next: Craft) -> void:
	var raw := next.snapshot()
	check("site.no_extra_keys", raw.has("launch_epoch_s") or raw.has("world_s"), false)
	var restored := Craft.new()
	check("site.no_pose", is_nan(restored.solved_epoch_s()), true)
	check("site.detached", restored.restore(raw), true)
	check("site.no_field", restored.launch_epoch_s(), 0.0)
	check("site.zero", restored.solved_epoch_s(), 0.0)
	var local := Coast.new()
	check("site.standalone", local.read(restored.state), true)
	check("site.local", local.world_s, local.epoch_s)
	check("site.plain", local.initial.lon_rad, Monitor.read(restored).track.lon_rad, 1e-14)
	restored.reference = next.reference
	check("site.rebind", Monitor.read(restored).track == Monitor.read(next).track, true)
	check("site.restore_state", restored.snapshot() == raw, true)
	check("site.bad_epoch", local.read(restored.state, INF), false)
	# A directly supplied world sample must survive an age too large
	# to recover that precise sample by subtracting and adding age.
	var long_flight := restored.state.duplicate()
	long_flight.tick = 9007199254740992
	long_flight.hz = 1
	check("site.direct", local.read_at_epoch(long_flight, WORLD_S), true)
	check("site.exact", local.world_s, WORLD_S)
	long_flight.hz = 1.0e-300
	check("site.bad_age", local.read_at_epoch(long_flight, WORLD_S), false)


func _position(label: String, sample: Dictionary) -> void:
	var fixed := F.rotate(F.spin(F.IDENTITY, RATE, -sample.epoch_s), sample.position_m)
	check(label + ".lon", sample.lon_rad, atan2(-fixed[2], fixed[1]), 1e-14)
	check(label + ".lat", sample.lat_rad, atan2(-fixed[0], sqrt(fixed[1]*fixed[1] + fixed[2]*fixed[2])), 1e-14)


func _forecast(ship: Craft) -> void:
	var flight := Forecast.new()
	var s := ship.state
	var now: float = ship.reference.launch_epoch_s + s.elapsed_s
	var burn := {"id": "test", "epoch_s": AGE_S + 1.0, "forward_mps": 0.25,
		"normal_mps": 0.0, "outward_mps": 0.1}
	check("forecast.start", flight.build(s, now, 3.0, [burn]), true)
	check("forecast.origin", flight.world_s, WORLD_S)
	check("forecast.clock", flight.elapsed_s, AGE_S)
	check("forecast.command", flight.burns[0].epoch_s, AGE_S + 1.0)
	check("forecast.legs", flight.legs.size(), 2)
	_position("forecast.before", flight.at(0.25))
	_position("forecast.burn", flight.at(1.0))
	_position("forecast.after", flight.at(2.5))
	var track := []
	for dt in [1.0, 1.5]:
		var sample := flight.at(dt)
		track.append({"primary": flight.primary, "epoch_s": AGE_S + dt,
			"position_m": sample.position_m, "velocity_mps": sample.velocity_mps})
	var firing := Forecast.Firing.new()
	check("forecast.standalone", firing.record(track, flight.primary, s.environment), true)
	check("forecast.standalone_clock", firing.world_s, AGE_S + 1.0)
	var measured := {"ok": true, "finite": true, "nodes": [burn], "firings": [track]}
	check("forecast.measured", flight.rehearse(s, now, 3.0, measured), true)
	check("forecast.segments", flight.legs.size(), 3)
	check("forecast.ignition", flight.legs[1].coast.world_s, WORLD_S + 1.0)
	check("forecast.cutoff", flight.legs[2].coast.world_s, WORLD_S + 1.5)
	check("forecast.spent", flight.legs[1].coast.epoch_s, AGE_S + 1.0)
	_position("forecast.powered", flight.at(1.25))
	_position("forecast.cooled", flight.at(1.75))
	var patch := Forecast.Patch.arc(s.position_m, s.velocity_mps, "vela", WORLD_S)
	check("forecast.absolute", patch.world_s, WORLD_S)
	check("forecast.patch", patch.epoch_s, WORLD_S)
	check("forecast.bad_ignition", firing.record(track, flight.primary, s.environment, INF), false)
	var invalid := s.duplicate()
	invalid.hz = 0
	check("forecast.bad_phase", flight.build(invalid, now, 3.0), false)
