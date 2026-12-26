extends SceneTree
## Use real parked hardware and the current game catalogue as a caller.
## Preview from flight data, prepare a finite ignition and replay all three
## nodes through the existing forecast and physical frame transitions.
const Planner = preload("res://core/astrodynamics/parking_transfer.gd")
const Trial = preload("res://core/astrodynamics/trial.gd")
const Library = preload("res://core/drafting/library.gd")
const System = Trial.System
const Transfer = Planner.Transfer
const F = Trial.F
const G = Trial.G
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "PARK." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func track(id: String) -> Transfer.Body:
	var b: Dictionary = System.BODIES[id]
	var r: float = b.orbit_m
	var parent: Dictionary = System.BODIES[b.parent]
	var period := TAU / System.rate(id)
	var local := func(t): return System.local(id, t)
	var split := func(t, s): return System.local(id, fmod(t, period) + fmod(s, period))
	var body := Transfer.Body.new({"source": b.parent, "destination": id, "near_m": r, "far_m": r,
		"acceleration_mps2": parent.mu / (r * r), "sphere_m": System.sphere(id),
		"uncertainty_m": 0.0}, local, split)
	body.radius_m = b.radius_m
	body.mu = b.mu
	return body


func configure(source: String, altitude: float) -> Trial.Craft:
	var model := Library.new()
	model.example("dart")
	var actor := Trial.Craft.new()
	var env := System.environment(source)
	var r: float = env.radius_m + altitude
	var state := {"position_m": [0.0, r, 0.0], "velocity_mps": [0.0, 0.0, -sqrt(env.mu / r)],
		"environment": env}
	if not actor.configure(model.bench.resolved(), state):
		return null
	actor.stage()
	return actor


func request(actor: Trial.Craft, clock: float, destination: String, altitude: float,
		fraction: float, samples: int) -> Planner.Request:
	var s := actor.state
	var source := System.primary(s.environment)
	var b: Dictionary = System.BODIES[source]
	var parent: Dictionary = System.BODIES[b.parent]
	var x: Dictionary = System.BODIES[destination]
	var w := Transfer.Request.new()
	w.frame = b.parent
	w.parent_mu = parent.mu
	w.parent_radius_m = parent.radius_m
	w.revision = "demo:parked:1"
	w.source = source
	w.target = track(destination)
	var departure := track(source)
	w.others.append(departure)
	for id in System.BODIES:
		if System.BODIES[id].parent == w.frame and id != destination and id != source:
			w.others.append(track(id))
	w.periapsis_m = x.radius_m + altitude
	w.iterations = 64
	w.tolerance_m = 0.01
	w.tolerance_s = 0.0001
	# Only this demonstration caller assumes a circular planet pair.
	# Estimate the central half-ellipse and sample a full parking lap.
	var axis: float = 0.5 * (b.orbit_m + x.orbit_m)
	var dt := PI * sqrt(axis ** 3 / parent.mu)
	var origin := System.local(source, clock)
	var target := System.local(destination, clock + dt)
	var start := atan2(-origin.position_m[2], origin.position_m[1])
	var finish := atan2(-target.position_m[2], target.position_m[1])
	var rate := System.rate(destination) - System.rate(source)
	var alignment := fposmod((PI + start - finish) * signf(rate), TAU) / absf(rate)
	var relative := absf(sqrt(parent.mu * (2.0 / b.orbit_m - 1.0 / axis)) - sqrt(parent.mu / b.orbit_m))
	var speed := sqrt(relative * relative + 2.0 * b.mu * (1.0 / F.norm(s.position_m) - 1.0 / System.sphere(source)))
	var local := Planner.Departure.arc(departure, s, F.scale(G.unit(s.velocity_mps), speed))
	var exit := local.crossing_time(System.sphere(source), true)
	for k in samples:
		w.departures_s.append(alignment - exit + s.period_s * (k / float(samples) - 0.5))
	w.durations_s.append(dt)
	var q := Planner.from_flight(w, s, clock, Trial.Drive.read(actor))
	q.iterations = 5
	q.velocity_tolerance_mps = 1e-6
	q.correction_fraction = fraction
	for id in System.BODIES:
		if System.BODIES[id].parent == source:
			q.children.append(track(id))
		if System.BODIES[id].parent == destination:
			q.arrival_children.append(track(id))
	return q


func voyage(source: String, destination: String, clock: float, start_m: float, altitude_m: float,
		fraction: float) -> void:
	var key := source + "."
	var actor := configure(source, start_m)
	check(key + "hardware", actor != null, true)
	if not actor:
		return
	var before := actor.snapshot()
	var q := request(actor, clock, destination, altitude_m, fraction, 16)
	var result := Planner.solve(q)
	check(key + "preview", result.status, Planner.Status.OK)
	if result.status != Planner.Status.OK:
		print(result.reason)
		return
	var plan := result.rehearsal(q.window.revision)
	var launch := Trial.prepare(actor, clock, plan)
	check(key + "finite_preparation", launch.ok, true)
	if not launch.ok:
		return
	check(key + "order", launch.node.epoch_s < plan.nodes[0].epoch_s, true)
	check(key + "budget", plan.required_mps < Trial.Drive.read(actor).available_mps, true)
	check(key + "fuel", plan.fuel_kg, Trial.Drive.cost(actor.state.mass_kg, plan.required_mps,
		Trial.Drive.read(actor).exhaust_mps), 1e-8)
	var solution := result.selected
	var initial: Dictionary = launch.instant
	var velocity := F.add(initial.velocity_mps, launch.vector)
	var escape := Trial.Patch.first(initial.position_m, velocity, source, clock + plan.nodes[0].epoch_s,
		solution.release.duration_s + 1.0)
	check(key + "frame", escape.destination, q.window.frame)
	check(key + "time", escape.time_s, solution.release.duration_s, 1e-5)
	check(key + "position", F.norm(F.add(escape.position_m, solution.release.state.position_m, -1.0)), 0.0, 0.001)
	check(key + "velocity", F.norm(F.add(escape.velocity_mps, solution.release.state.velocity_mps, -1.0)), 0.0, 1e-6)
	var chart := Trial.Forecast.new()
	check(key + "replay", chart.build(actor.state, clock, plan.arrival_s + 500.0, plan.nodes), true)
	check(key + "commands", chart.burns.size(), 3)
	check(key + "frames", chart.burns.map(func(item): return item.primary), [source, q.window.frame, destination])
	check(key + "transitions", chart.events.filter(func(row): return row.kind in ["ESCAPE", "ENCOUNTER"]).map(
		func(item): return item.destination), [q.window.frame, destination])
	check(key + "cost", chart.total_delta_mps, plan.required_mps, 1e-6)
	check(key + "peri", chart.legs.back().coast.peri_m, altitude_m, 0.01)
	check(key + "apo", chart.legs.back().coast.apo_m, altitude_m, 0.01)
	check(key + "unchanged", before == actor.snapshot(), true)


func _initialize() -> void:
	voyage("orra", "vela", 10782000.0, 120000.0, 150000.0, 0.5)
	voyage("vela", "orra", 525.0, 150000.0, 120000.0, 0.4)
	print("DONE ", count)
	quit(1 if failed else 0)
