extends "res://tests/astrodynamics/moving_transfer.gd"
## A vessel starts around a fast inclined eccentric sibling. No planetary
## catalogue or equatorial departure assumptions enter this fixture.
const Planner = preload("res://core/astrodynamics/parking_transfer.gd")
const Schedule = preload("res://core/maneuvers/schedule.gd")
const SOURCE_MU := 8e9
const SOURCE_PERI := 15000.0
const EDGE := 90000.0


func source_track() -> Search.Body:
	var v := F.scale([sin(0.47), 0.045, -cos(0.47)], sqrt(MU / PARK))
	var path := Coast.new()
	var env := {"mu": MU, "radius_m": SURFACE, "density_kg_m3": 0.0, "pressure_pa": 0.0}
	assert(path.read({"position_m": initial().position_m, "velocity_mps": v, "environment": env}))
	var near: float = SURFACE + path.peri_m
	var envelope := {"source": "host", "destination": "station", "near_m": near,
		"far_m": SURFACE + path.apo_m, "sphere_m": EDGE,
		"acceleration_mps2": MU / near ** 2, "uncertainty_m": 0.0}
	var track := Search.Body.new(envelope, func(epoch): return path.at(epoch - PERI_S),
		func(epoch, offset): return path.at((epoch - PERI_S) + offset))
	track.mu = SOURCE_MU
	track.radius_m = 7000.0
	return track


func scenario() -> Planner.Request:
	var q := Planner.Request.new()
	q.window = phase(0)
	q.window.initial = {}
	q.window.source = "station"
	q.window.others.append(source_track())
	var a := G.unit([0.3, 0.5, 0.7])
	var b := G.unit(F.cross(a, [0.83, -0.02, 0.55]))
	q.parking = {"position_m": F.scale(a, SOURCE_PERI),
		"velocity_mps": F.scale(b, sqrt(SOURCE_MU / SOURCE_PERI) * 1.003),
		"tick": 63000, "hz": 120, "elapsed_s": 525.0, "mass_kg": 4500.0}
	q.drive = {"available_mps": 11000.0, "exhaust_mps": 4600.0}
	q.iterations = 4
	q.velocity_tolerance_mps = 1e-6
	q.correction_fraction = 0.5
	return q


func orbit(p: Array, v: Array, mu: float, radius: float) -> Coast:
	var c := Coast.new()
	var env := {"mu": mu, "radius_m": radius, "density_kg_m3": 0.0, "pressure_pa": 0.0}
	assert(c.read({"environment": env, "position_m": p, "velocity_mps": v}))
	return c


func replay(q: Planner.Request, result: Planner.Result) -> void:
	var route := result.selected
	var plan := result.rehearsal(q.window.revision)
	check("parking.nodes", plan.nodes.size(), 3)
	check("parking.schema", plan.nodes.all(func(n): return Schedule.valid(n, 120)), true)
	check("parking.origin", plan.origin, "station")
	check("parking.destination", plan.destination, "companion")
	check("parking.release_source", route.release.source, plan.origin)
	check("parking.release_destination", route.release.parent, "host")
	check("parking.ingress_source", route.cruise.entry.source, "host")
	check("parking.ingress_destination", route.cruise.entry.destination, "companion")
	check("parking.intervals", plan.nodes[0].epoch_s < plan.escape_s and plan.escape_s < plan.nodes[1].epoch_s
		and plan.nodes[1].epoch_s < plan.encounter_s and plan.encounter_s < plan.arrival_s, true)
	check("parking.approach", plan.arrival_s, plan.nodes[2].epoch_s)
	check("parking.free_angle", absf(plan.nodes[0].normal_mps) > 100.0 and absf(plan.nodes[0].outward_mps) > 1.0, true)
	var age: float = q.parking.tick / float(q.parking.hz)
	var start := orbit(q.parking.position_m, q.parking.velocity_mps, SOURCE_MU, 7000.0)
	var ignition := start.at(plan.nodes[0].epoch_s - age)
	var departure := G.vector(G.axes(ignition.position_m, ignition.velocity_mps), plan.nodes[0])
	var local := orbit(ignition.position_m, F.add(ignition.velocity_mps, departure), SOURCE_MU, 7000.0)
	var end := local.at(plan.escape_s - plan.nodes[0].epoch_s)
	check("parking.radius", F.norm(end.position_m), EDGE, 1e-6)
	check("parking.outward", F.dot(end.position_m, end.velocity_mps) > 0.0, true)
	var anchor: float = q.window.epoch_s + plan.escape_s - age
	var body := q.window.others[0].sample(anchor, 0.0)
	var p := F.add(body.position_m, end.position_m)
	var v := F.add(body.velocity_mps, end.velocity_mps)
	check("parking.join_p", F.norm(F.add(route.release.state.position_m, p, -1.0)), 0.0, 1e-6)
	check("parking.join_v", F.norm(F.add(route.release.state.velocity_mps, v, -1.0)), 0.0, 1e-8)
	check("parking.launch_error", route.velocity_error_mps, 0.0, q.velocity_tolerance_mps)
	check("parking.release_cost", route.boundary.release_mps, F.norm(departure), 1e-8)
	var parent := orbit(p, v, MU, SURFACE)
	var at := parent.at(plan.nodes[1].epoch_s - plan.escape_s)
	var correction := G.vector(G.axes(at.position_m, at.velocity_mps), plan.nodes[1])
	var cruise := orbit(at.position_m, F.add(at.velocity_mps, correction), MU, SURFACE)
	var now: float = q.window.epoch_s + (plan.nodes[1].epoch_s - age)
	var span: float = plan.encounter_s - plan.nodes[1].epoch_s
	var approach_result := Encounter.scan(cruise, MU, now, 0.0, span + 1.0, bounds(SPHERE), moon, moon_split)
	check("parking.found", not approach_result.event.is_empty(), true)
	if not approach_result.event:
		return
	var hit: Dictionary = approach_result.event
	check("parking.entry", hit.time_s, span, 1e-6)
	check("parking.entry_radius", F.norm(hit.position_m), SPHERE, 1e-6)
	var passage := orbit(hit.position_m, hit.velocity_mps, CHILD_MU, 50000.0)
	var low := passage.at(plan.arrival_s - plan.encounter_s)
	check("parking.request", F.norm(low.position_m), PERI, 1e-4)
	var capture := G.vector(G.axes(low.position_m, low.velocity_mps), plan.nodes[2])
	var held := orbit(low.position_m, F.add(low.velocity_mps, capture), CHILD_MU, 50000.0)
	check("parking.final_e", held.eccentricity, 0.0, 1e-8)
	check("parking.final_peri", held.peri_m, 50000.0, 1e-4)
	check("parking.final_apo", held.apo_m, 50000.0, 1e-4)
	var spent := F.norm(departure) + F.norm(correction) + F.norm(capture)
	check("parking.cost", plan.required_mps, spent, 1e-8)
	check("parking.fuel", plan.fuel_kg, q.parking.mass_kg * (1.0 - exp(-spent / q.drive.exhaust_mps)), 1e-8)
	check("parking.remaining", plan.available_mps, q.drive.available_mps)
	check("parking.finite", plan.finite, false)
	check("parking.stale_after", result.rehearsal("changed"), {})
	plan.nodes[0].epoch_s = 0.0
	check("parking.detached", result.preview.nodes[0].epoch_s, route.nodes[0].epoch_s)
	check("parking.copy", result.rehearsal(q.window.revision).nodes[0].epoch_s > age, true)


func budget(reference_result: Planner.Result) -> void:
	var q := scenario()
	var cheapest := reference_result.selected.required_mps
	q.window.objective = Search.Objective.EARLIEST_CAPTURE
	q.drive.available_mps = cheapest + 1.0
	var constrained := Planner.solve(q)
	check("parking.affordable", constrained.status, Planner.Status.OK)
	check("parking.known_route", constrained.selected.required_mps <= q.drive.available_mps, true)
	q.window.departures_s = PackedFloat64Array([reference_result.selected.release.wait_s])
	q.window.durations_s = PackedFloat64Array([reference_result.selected.boundary.duration_s])
	q.window.objective = Search.Objective.DELTA_V
	q.drive.available_mps = cheapest - 20.25
	var short := Planner.solve(q)
	check("parking.deficit", short.status, Planner.Status.INSUFFICIENT_FUEL)
	check("parking.deficit_mps", short.deficit_mps, 20.25, 1e-7)
	check("parking.inspect", short.preview.required_mps, cheapest, 1e-7)
	check("parking.no_authority", short.preview.ok, false)
	check("parking.not_ready", short.rehearsal(q.window.revision), {})
	q.drive = {}
	var unknown := Planner.solve(q)
	check("parking.unknown", unknown.status, Planner.Status.UNKNOWN_BUDGET)
	check("parking.unknown_preview", unknown.preview.required_mps, cheapest, 1e-7)
	check("parking.unknown_blocked", unknown.rehearsal(q.window.revision), {})


func companion(frame: String, name: String, p: Array, epoch: float, mu: float) -> Search.Body:
	var r := F.norm(p)
	var n := sqrt(mu / r ** 3)
	var b := F.scale(G.unit(F.cross(Search.Aim.NORTH, p)), r)
	var provider := func(t: float):
		var angle := n * (t - epoch)
		return {"position_m": F.add(F.scale(p, cos(angle)), b, sin(angle)),
			"velocity_mps": F.add(F.scale(p, -n * sin(angle)), b, n * cos(angle))}
	return Search.Body.new({"source": frame, "destination": name, "sphere_m": 800.0, "near_m": r,
		"far_m": r, "acceleration_mps2": mu / r ** 2, "uncertainty_m": 0.0}, provider)


func capture_guard(result: Planner.Result) -> void:
	var q := scenario()
	q.window.departures_s = PackedFloat64Array([result.selected.release.wait_s])
	q.window.durations_s = PackedFloat64Array([result.selected.boundary.duration_s])
	q.iterations = 1
	var before := Planner.solve(q)
	check("parking.capture_ready", before.status, Planner.Status.OK)
	for i in before.candidates.size():
		var offer := before.candidates[i]
		var when := q.window.epoch_s + offer.arrival_s - 525.0
		q.arrival_children.append(companion(q.window.target.bounds.destination, "local_" + str(i),
			offer.cruise.low.position_m, when, CHILD_MU))
	var after := Planner.solve(q)
	check("parking.capture_blocked", after.status, Planner.Status.NO_TRANSFER)
	check("parking.capture_exit", after.exits > 0, true)
	check("parking.capture_reason", after.rejected.get(Planner.Departure.Status.ENCOUNTER, 0) > 0, true)
	check("parking.capture_without_offer", after.preview, {})


func snapshot(result: Planner.Result) -> void:
	var q := scenario()
	q.parking.partial_tick = 0.375
	var part: float = q.parking.partial_tick / float(q.parking.hz)
	q.parking.elapsed_s += part
	q.window.departures_s = PackedFloat64Array([result.selected.release.wait_s])
	q.window.durations_s = PackedFloat64Array([result.selected.boundary.duration_s])
	var frozen := Planner.from_flight(q.window, q.parking, PERI_S + part, q.drive)
	frozen.iterations = q.iterations
	frozen.correction_fraction = q.correction_fraction
	frozen.velocity_tolerance_mps = q.velocity_tolerance_mps
	q.drive.available_mps = 0.0
	q.window.departures_s[0] = 0.0
	q.parking.position_m[1] = 0.0
	q.window.others[0].mu = 1.0
	q.window.target.bounds.destination = "renamed"
	check("parking.frozen_clock", frozen.window.epoch_s, PERI_S)
	check("parking.frozen_source", frozen.window.others[0].mu, SOURCE_MU)
	check("parking.frozen_target", frozen.window.target.bounds.destination, "companion")
	check("parking.frozen_drive", frozen.drive.available_mps, 11000.0)
	var measured := Planner.solve(frozen)
	check("parking.frozen_solve", measured.status, Planner.Status.OK)
	check("parking.frozen_replay", measured.preview, result.preview)
	frozen.window.departures_s = PackedFloat64Array([0.0])
	check("parking.past_trigger", Planner.solve(frozen).status, Planner.Status.INVALID_REQUEST)


func failure_cases() -> void:
	var q := scenario()
	q.children.append(companion("station", "intercept", q.parking.position_m, q.window.epoch_s, SOURCE_MU))
	var blocked := Planner.solve(q)
	check("parking.no_exit", blocked.status, Planner.Status.NO_ESCAPE)
	check("parking.no_launch", blocked.launches, 0)
	check("parking.no_preview", blocked.preview, {})
	check("parking.waiting_obstruction", blocked.rejected.get(Planner.Departure.Status.ENCOUNTER), 3)
	q = scenario()
	q.window.current_revision = func(): return "stale"
	check("parking.stale", Planner.solve(q).status, Planner.Status.STALE)
	q = scenario()
	q.window.cancel = func(): return true
	check("parking.cancelled", Planner.solve(q).status, Planner.Status.CANCELLED)
	q = scenario()
	q.window.max_uncertainty_m = 0.1
	q.window.others[0].bounds.uncertainty_m = 0.2
	check("parking.uncertain", Planner.solve(q).status, Planner.Status.UNCERTAIN)
	q = scenario()
	q.window.others[0].split_local = func(_t, _offset): return {}
	check("parking.provider", Planner.solve(q).status, Planner.Status.PROVIDER_ERROR)
	q = scenario()
	q.parking.environment = {"mu": CHILD_MU, "radius_m": 50000.0}
	check("parking.frame", Planner.solve(q).status, Planner.Status.INVALID_REQUEST)
	q = scenario()
	q.window.others.clear()
	check("parking.missing", Planner.solve(q).status, Planner.Status.INVALID_REQUEST)
	q = scenario()
	q.correction_fraction = 0.0
	check("parking.timing", Planner.solve(q).status, Planner.Status.INVALID_REQUEST)
	q = scenario()
	q.drive.available_mps = -1.0
	check("parking.negative", Planner.solve(q).status, Planner.Status.INVALID_REQUEST)
	q = scenario()
	q.parking.velocity_mps = F.scale(q.parking.velocity_mps, 2.0)
	check("parking.unbound", Planner.solve(q).status, Planner.Status.INVALID_REQUEST)


func shifted(track: Search.Body, delta: float) -> void:
	var local := track.split_local
	track.split_local = func(epoch, t): return local.call(epoch - delta, t)


func translated_epoch(baseline: Planner.Result) -> void:
	# A different calendar origin leaves all physical trajectories fixed.
	var q := scenario()
	var offset := 2.0 ** 40
	q.window.epoch_s += offset
	shifted(q.window.others[0], offset)
	shifted(q.window.target, offset)
	var moved := Planner.solve(q)
	check("parking.calendar.status", moved.status, baseline.status)
	check("parking.calendar.blockers", moved.parent_rejected, baseline.parent_rejected)
	check("parking.calendar.cost", moved.preview.required_mps, baseline.preview.required_mps, 1e-6)
	check("parking.calendar.arrival", moved.preview.arrival_s, baseline.preview.arrival_s, 1e-6)


func transform_track(track: Search.Body, rotation: Array, length: float, time: float) -> void:
	var local := track.split_local
	track.split_local = func(epoch, dt):
		var state: Dictionary = local.call(epoch / time, dt / time)
		return {"position_m": F.scale(F.rotate(rotation, state.position_m), length),
			"velocity_mps": F.scale(F.rotate(rotation, state.velocity_mps), length / time)}
	for key in ["near_m", "far_m", "uncertainty_m", "sphere_m"]:
		track.bounds[key] *= length
	track.bounds.acceleration_mps2 *= length / time ** 2
	track.mu *= length ** 3 / time ** 2
	track.radius_m *= length


func similarity(baseline: Planner.Result) -> void:
	# The same physical construction rotated in 3D and transformed by
	# Kepler similarity. Length ×32 and time ×8 imply velocity ×4.
	var rotation := F.spin(F.IDENTITY, G.unit([0.3, -0.5, 0.7]), 1.88)
	var length := 32.0
	var time := 8.0
	var speed := length / time
	var q := scenario()
	q.window.epoch_s *= time
	q.window.parent_mu *= length ** 3 / time ** 2
	q.window.parent_radius_m *= length
	q.window.periapsis_m *= length
	q.window.tolerance_m *= length
	q.window.tolerance_s *= time
	q.window.pole = F.rotate(rotation, q.window.pole)
	q.drive.available_mps *= speed
	q.drive.exhaust_mps *= speed
	q.parking.tick *= int(time)
	q.parking.elapsed_s *= time
	q.parking.position_m = F.scale(F.rotate(rotation, q.parking.position_m), length)
	q.parking.velocity_mps = F.scale(F.rotate(rotation, q.parking.velocity_mps), speed)
	q.velocity_tolerance_mps *= speed
	for i in q.window.departures_s.size():
		q.window.departures_s[i] *= time
	for i in q.window.durations_s.size():
		q.window.durations_s[i] *= time
	transform_track(q.window.others[0], rotation, length, time)
	transform_track(q.window.target, rotation, length, time)
	var changed := Planner.solve(q)
	check("parking.similar.status", changed.status, baseline.status)
	check("parking.similar.paths", changed.candidates.size(), baseline.candidates.size())
	check("parking.similar.cost", changed.preview.required_mps / speed, baseline.preview.required_mps, 1e-6)
	check("parking.similar.mass", changed.preview.fuel_kg, baseline.preview.fuel_kg, 1e-6)
	check("parking.similar.time", changed.preview.arrival_s / time, baseline.preview.arrival_s, 1e-6)
	var impulse := F.scale(F.rotate(rotation, baseline.selected.release.impulse_mps), speed)
	check("parking.similar.angle", F.norm(F.add(changed.selected.release.impulse_mps, impulse, -1.0)), 0.0, 1e-6)


func _initialize() -> void:
	var node := [0.0, cos(0.47), -sin(0.47)]
	var northward := [sin(0.73), -sin(0.47) * cos(0.73), -cos(0.47) * cos(0.73)]
	axis = F.add(F.scale(node, cos(0.61)), northward, sin(0.61))
	across = F.add(F.scale(node, -sin(0.61)), northward, cos(0.61))
	var q := scenario()
	var original := q.parking.duplicate(true)
	var result := Planner.solve(q)
	check("parking.available", result.selected != null, true)
	check("parking.inclined", result.status, Planner.Status.OK)
	check("parking.original", q.parking, original)
	check("parking.failed_paths", result.rejected.get(Planner.Departure.Status.CONTACT, 0) > 0, true)
	if result.selected:
		replay(q, result)
		budget(result)
		capture_guard(result)
		snapshot(result)
		failure_cases()
		translated_epoch(result)
		similarity(result)
	print("DONE ", count)
	quit(1 if failed else 0)
