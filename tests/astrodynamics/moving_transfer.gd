extends "res://tests/astrodynamics/moving_encounter.gd"
## Same independently solved, inclined eccentric orbit as moving_encounter.
const Search = preload("res://core/astrodynamics/moving_transfer.gd")
const G = Search.Aim.G
const CHILD_MU := 1.35e11
const SPHERE := 220000.0
const PERI := 100000.0
const PARK := 1800000.0
const SURFACE := 1600000.0


func initial() -> Dictionary:
	return {"position_m": [0.0, PARK, 0.0], "velocity_mps": [0.0, 0.0, -sqrt(MU / PARK)]}


func example() -> Search.Request:
	var q := Search.Request.new()
	q.revision = "demo:ephemeris-2:ship-9"
	q.epoch_s = PERI_S
	q.frame = "host"
	q.parent_mu = MU
	q.parent_radius_m = SURFACE
	q.initial = initial()
	q.target = Search.Body.new(bounds(SPHERE), moon, moon_split)
	q.target.mu = CHILD_MU
	q.target.radius_m = 50000.0
	q.periapsis_m = PERI
	q.departures_s = PackedFloat64Array([103.270265177374])
	q.durations_s = PackedFloat64Array([6535.45723763428])
	q.iterations = 64
	q.tolerance_m = 1e-4
	q.tolerance_s = 1e-6
	return q


func phase(k: int) -> Search.Request:
	# A deliberately rough half-ellipse estimate. All three departure
	# choices and all three flight durations are caller supplied.
	var q := example()
	var n := sqrt(MU / A ** 3)
	q.epoch_s = PERI_S + TAU * k / (32.0 * n)
	var rate := sqrt(MU / PARK ** 3)
	var dt := PI * sqrt(((PARK + A) * 0.5) ** 3 / MU)
	var p: Array = moon(q.epoch_s + dt).position_m
	var angle := atan2(-p[2], p[1]) - PI + asin(SPHERE / A)
	var delay := fposmod(angle, TAU) / (rate - n)
	var lap := TAU / rate
	q.durations_s = PackedFloat64Array([dt * 0.8, dt, dt * 1.2])
	q.departures_s = PackedFloat64Array([fposmod(delay - lap / 6.0, lap),
		delay, fposmod(delay + lap / 6.0, lap)])
	return q


func reference() -> void:
	var q := example()
	var before := q.initial.duplicate(true)
	var result: Search.Result = Search.solve(q)
	check("transfer.available", result.selected != null, true)
	check("transfer.inclined", result.status, Search.Status.OK)
	check("transfer.revision", result.matches(q.revision), true)
	check("transfer.old", result.matches("old"), false)
	check("transfer.detached", q.initial, before)
	var offer: Search.Candidate = result.selected
	if not offer:
		return
	check("transfer.snapshot", offer.revision, q.revision)
	check("transfer.frame", offer.frame, "host")
	check("transfer.body", offer.destination, "companion")
	check("transfer.low", offer.periapsis_m, PERI, 1e-4)
	check("transfer.arrival", offer.encounter_error_s, 0.0, 1e-6)
	check("transfer.aim", offer.aim_error_m, 0.0, 1e-7)
	check("transfer.point", offer.endpoint_error_m, 0.0, 1e-4)
	check("transfer.ingress", F.norm(offer.entry.position_m), SPHERE, 1e-6)
	check("transfer.iterations", offer.iterations > 1 and offer.iterations <= q.iterations, true)
	check("transfer.cost", offer.required_mps, offer.departure_mps + offer.capture_mps, 1e-9)
	check("transfer.non_planar", absf(offer.departure_delta_mps[0]) > 1.0, true)
	var v := F.add(offer.low.velocity_mps, offer.capture_delta_mps)
	check("transfer.circular", F.norm(v), sqrt(CHILD_MU / PERI), 1e-7)
	check("transfer.radial", F.dot(v, offer.low.position_m) / PERI, 0.0, 1e-9)
	# Reconstruct the join independently using energy and angular momentum.
	var h := F.norm(F.cross(offer.entry.position_m, offer.entry.velocity_mps))
	var energy := 0.5 * F.dot(offer.entry.velocity_mps, offer.entry.velocity_mps) - CHILD_MU / SPHERE
	var e := sqrt(1.0 + 2.0 * energy * h ** 2 / CHILD_MU ** 2)
	check("transfer.energy", h ** 2 / (CHILD_MU * (1.0 + e)), PERI, 1e-4)
	var path := Coast.new()
	var env := {"mu": MU, "radius_m": SURFACE, "density_kg_m3": 0.0, "pressure_pa": 0.0}
	var launch := F.add(offer.initial.velocity_mps, offer.departure_delta_mps)
	check("transfer.launch", path.read({"position_m": offer.initial.position_m,
		"velocity_mps": launch, "environment": env}), true)
	var end := path.at(offer.entry.time_s)
	var target := moon(q.epoch_s + offer.encounter_s)
	check("transfer.join_p", F.norm(F.add(F.add(end.position_m, target.position_m, -1.0),
		offer.entry.position_m, -1.0)), 0.0, 1e-6)
	check("transfer.join_v", F.norm(F.add(F.add(end.velocity_mps, target.velocity_mps, -1.0),
		offer.entry.velocity_mps, -1.0)), 0.0, 1e-8)
	q.target.split_local = Callable()
	var single := Search.solve(q)
	check("transfer.single_epoch", single.status, Search.Status.OK)
	if single.selected:
		check("transfer.single_cost", single.selected.required_mps, offer.required_mps, 1e-7)


func survey() -> void:
	var solved := 0
	var attempts := 0
	var alternatives := 0
	var valid := 0
	var residual := 0.0
	var lowest := INF
	var highest := 0.0
	var total := 0.0
	for k in 32:
		var q := phase(k)
		var paths := Search.solve(q)
		attempts += paths.attempted
		if not paths.selected:
			continue
		solved += 1
		alternatives += int(paths.candidates.size() > 1)
		valid += paths.candidates.size()
		var offer := paths.selected
		residual = maxf(residual, offer.periapsis_error_m)
		lowest = minf(lowest, offer.required_mps)
		highest = maxf(highest, offer.required_mps)
		total += offer.required_mps
		for candidate in paths.candidates:
			if candidate.required_mps < offer.required_mps or candidate.duration_s not in q.durations_s \
					or candidate.departure_s not in q.departures_s:
				alternatives -= 1
	check("transfer.survey.epochs", solved, 32)
	check("transfer.survey.attempts", attempts, 288)
	check("transfer.survey.cost_order", alternatives, 32)
	check("transfer.survey.residual", residual, 0.0, 1e-4)
	check("transfer.survey.sample", valid >= 189, true)
	print("MEASURE paths ", valid, " minimum ", lowest, " maximum ", highest, " sum ", total)
	var q := phase(0)
	var cheapest := Search.solve(q)
	check("transfer.rejected.contact", cheapest.rejected.get(Search.Rejection.CONTACT, 0) > 0, true)
	q.departures_s.reverse()
	q.durations_s.reverse()
	var reversed := Search.solve(q)
	check("transfer.order", reversed.selected.required_mps, cheapest.selected.required_mps)
	check("transfer.order_capture", reversed.selected.capture_s, cheapest.selected.capture_s)
	q.objective = Search.Objective.EARLIEST_CAPTURE
	var fastest := Search.solve(q)
	check("transfer.fast", fastest.selected.capture_s < cheapest.selected.capture_s, true)
	check("transfer.tradeoff", fastest.selected.required_mps > cheapest.selected.required_mps, true)


func polar() -> void:
	for sign_x in [-1, 1]:
		var speed := [1000.0 * sign_x, 0.0, 0.0]
		var point := Search.Aim.offset(speed, SPHERE, PERI, CHILD_MU)
		var q := example()
		q.initial = approach(PERI_S, 300.0, point, speed).initial
		q.epoch_s = PERI_S - 300.0
		q.departures_s = PackedFloat64Array([0.0])
		q.durations_s = PackedFloat64Array([300.0])
		var result := Search.solve(q)
		var name := "transfer.polar." + str(sign_x)
		check(name + ".solved", result.status, Search.Status.OK)
		if result.selected:
			check(name + ".periapsis", result.selected.periapsis_m, PERI, 1e-4)
			check(name + ".speed", F.norm(F.add(result.selected.entry.velocity_mps, speed, -1.0)), 0.0, 1e-6)


func errors() -> void:
	var q := example()
	q.departures_s = PackedFloat64Array()
	check("transfer.invalid.empty", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.durations_s = PackedFloat64Array([INF])
	check("transfer.invalid.dt", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.departures_s = PackedFloat64Array([1e308])
	q.durations_s = PackedFloat64Array([1e308])
	check("transfer.invalid.overflow", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.departures_s = PackedFloat64Array([-0.01])
	check("transfer.invalid.past", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.iterations = 0
	check("transfer.invalid.budget", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.target.bounds.source = "another"
	check("transfer.invalid.parent", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.others.append(q.target)
	check("transfer.invalid.duplicate", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.pole = F.ZERO
	check("transfer.invalid.pole", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.periapsis_m = SPHERE
	check("transfer.invalid.sphere", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.periapsis_m = q.target.radius_m
	check("transfer.invalid.ground", Search.solve(q).status, Search.Status.INVALID_REQUEST)
	q = example()
	q.target.split_local = func(_epoch, _t): return {"position_m": F.ZERO}
	check("transfer.invalid.provider", Search.solve(q).status, Search.Status.PROVIDER_ERROR)
	q = example()
	q.target.bounds.far_m = NEAR + 10.0
	check("transfer.invalid.envelope", Search.solve(q).status, Search.Status.PROVIDER_ERROR)
	q = example()
	q.cancel = func(): return true
	var cancelled := Search.solve(q)
	check("transfer.cancelled", cancelled.status, Search.Status.CANCELLED)
	check("transfer.unstarted", cancelled.attempted, 0)
	q = example()
	# Change the catalogue on the second arrival. The earlier success
	# must never be published under a newer snapshot.
	var revision := [q.revision]
	var after := q.epoch_s + q.departures_s[0] + q.durations_s[0] + 1.0
	q.durations_s.append(q.durations_s[0] * 1.2)
	q.current_revision = func(): return revision[0]
	q.target.split_local = func(epoch, t):
		if epoch + t > after:
			revision[0] = "changed"
		return moon_split(epoch, t)
	var stale := Search.solve(q)
	check("transfer.stale", stale.status, Search.Status.STALE)
	check("transfer.stale_trial", stale.attempted, 1)
	check("transfer.no_leak", stale.candidates.size(), 0)
	check("transfer.no_selection", stale.selected == null, true)
	q = example()
	q.target.bounds.uncertainty_m = 0.125
	q.max_uncertainty_m = 0.1
	check("transfer.uncertain", Search.solve(q).status, Search.Status.UNCERTAIN)
	q.max_uncertainty_m = 0.14
	var admitted := Search.solve(q)
	check("transfer.nominal", admitted.status, Search.Status.OK)
	if admitted.selected:
		check("transfer.recorded", admitted.selected.uncertainty_m, 0.125 + 32.0 * Search.Aim.EPS * FAR)
	q = example()
	q.iterations = 1
	var limited := Search.solve(q)
	check("transfer.exhausted", limited.status, Search.Status.NO_SOLUTION)
	check("transfer.iteration_reason", limited.rejected.get(Search.Rejection.ITERATIONS), 1)
	q = example()
	q.parent_sphere_m = PARK + 50000.0
	var escaped := Search.solve(q)
	check("transfer.exit", escaped.status, Search.Status.NO_SOLUTION)
	check("transfer.exit_reason", escaped.rejected.get(Search.Rejection.ESCAPE), 1)
	q = example()
	q.target.mu = 1e15
	var impossible := Search.solve(q)
	check("transfer.offset_reason", impossible.rejected.get(Search.Rejection.NO_OFFSET), 1)


func orbiter(id: String, p: Array, epoch: float, sphere: float, reverse := false) -> Search.Body:
	var r := F.norm(p)
	var n := sqrt(MU / r ** 3)
	var tangent := G.unit(F.cross(Search.Aim.NORTH, p))
	var side := F.scale(tangent, -r if reverse else r)
	var at := func(t: float):
		var angle := n * (t - epoch)
		return {"position_m": F.add(F.scale(p, cos(angle)), side, sin(angle)),
			"velocity_mps": F.add(F.scale(p, -n * sin(angle)), side, n * cos(angle))}
	var envelope := {"source": "host", "destination": id, "near_m": r, "far_m": r,
		"acceleration_mps2": MU / r ** 2, "sphere_m": sphere, "uncertainty_m": 0.0}
	return Search.Body.new(envelope, at)


func interception() -> void:
	var q := example()
	var path := Search.solve(q).selected
	var delay := path.departure_s
	var launch := q.epoch_s + delay
	var dt := path.duration_s
	var motion := Coast.new()
	var env := {"mu": MU, "radius_m": SURFACE, "density_kg_m3": 0.0, "pressure_pa": 0.0}
	check("transfer.park", motion.read({"position_m": q.initial.position_m,
		"velocity_mps": q.initial.velocity_mps, "environment": env}), true)
	var earlier := motion.at(delay * 0.5)
	q.others.append(orbiter("visiting", earlier.position_m, q.epoch_s + delay * 0.5, 20000.0, true))
	var waiting := Search.solve(q)
	check("transfer.waiting", waiting.status, Search.Status.NO_SOLUTION)
	check("transfer.waiting_body", waiting.blocking_body, "visiting")
	q.others.clear()
	var velocity := F.add(path.initial.velocity_mps, path.departure_delta_mps)
	check("transfer.arc", motion.read({"position_m": path.initial.position_m,
		"velocity_mps": velocity, "environment": env}), true)
	var middle := motion.at(dt * 0.5)
	q.others.append(orbiter("intermediate", middle.position_m, launch + dt * 0.5, 18000.0))
	var blocked := Search.solve(q)
	check("transfer.blocked", blocked.status, Search.Status.NO_SOLUTION)
	check("transfer.blocked_reason", blocked.rejected.get(Search.Rejection.EARLIER_ENCOUNTER), 1)
	check("transfer.blocked_body", blocked.blocking_body, "intermediate")
	# A smooth perturbation with zero endpoint value and derivative makes
	# the very same target cross the path earlier. The bound on the second
	# derivative of 16 u²(1-u)² over [0,1] is 32.
	q.others.clear()
	var delta := F.add(middle.position_m, moon(launch + dt * 0.5).position_m, -1.0)
	q.target.bounds.far_m += F.norm(delta)
	q.target.bounds.near_m = 0.0
	q.target.bounds.acceleration_mps2 += 32.0 * F.norm(delta) / dt ** 2
	q.target.split_local = func(epoch, t):
		var u: float = clampf((epoch - launch + t) / dt, 0.0, 1.0)
		var s := moon_split(epoch, t)
		s.position_m = F.add(s.position_m, delta, 16.0 * u * u * (1.0 - u) ** 2)
		s.velocity_mps = F.add(s.velocity_mps, delta, 32.0 * u * (1.0 - u) * (1.0 - 2.0 * u) / dt)
		return s
	var wrong_pass := Search.solve(q)
	check("transfer.early", wrong_pass.status, Search.Status.NO_SOLUTION)
	check("transfer.early_reason", wrong_pass.rejected.get(Search.Rejection.EARLIER_ENCOUNTER), 1)
	check("transfer.early_body", wrong_pass.blocking_body, "companion")


func release(eccentric := false) -> void:
	# A sibling release is a real state at an outward crossing supplied
	# by the caller. The central solver owns only the two remaining burns.
	var key := "transfer.eccentric." if eccentric else "transfer.circular."
	var q := example()
	var coast := Search.solve(q).selected
	var delay := coast.departure_s
	var p: Array = coast.initial.position_m
	var velocity := F.add(coast.initial.velocity_mps, coast.departure_delta_mps)
	var direction := G.unit(velocity)
	var center := F.add(p, direction, -50000.0)
	var body := orbiter("outbound", center, q.epoch_s + delay, 50000.0)
	var stamp := q.epoch_s + delay
	if eccentric:
		# Give the source a nonzero radial speed and a tilted plane.
		var radial := G.unit(center)
		var east := G.unit(F.cross(Search.Aim.NORTH, radial))
		var normal := F.cross(radial, east)
		var direction3 := F.add(F.scale(east, cos(0.47)), normal, sin(0.47))
		var velocity3 := F.scale(F.add(direction3, radial, 0.045), sqrt(MU / F.norm(center)))
		var source := Coast.new()
		var env := {"mu": MU, "radius_m": SURFACE, "density_kg_m3": 0.0, "pressure_pa": 0.0}
		check(key + "orbit", source.read({"position_m": center, "velocity_mps": velocity3, "environment": env}), true)
		check(key + "inclined", source.inclination_deg > 20.0, true)
		check(key + "shape", source.eccentricity, 0.045, 1e-12)
		body.bounds.near_m = source.radius_m + source.peri_m
		body.bounds.far_m = source.radius_m + source.apo_m
		body.bounds.acceleration_mps2 = MU / body.bounds.near_m ** 2
		body.local = func(t): return source.at(t - stamp)
	var v: Array = body.local.call(stamp).velocity_mps
	var prepared := F.add(v, direction, 500.0)
	q.others.append(body)
	q.initial.clear()
	q.source = "outbound"
	q.release = func(_epoch, _t):
		return {"position_m": p, "velocity_mps": prepared, "release_mps": 240.0}
	if eccentric:
		var nearest := Search.solve(q)
		check(key + "reentry", nearest.rejected.get(Search.Rejection.EARLIER_ENCOUNTER), 1)
		check(key + "reentry_body", nearest.blocking_body, "outbound")
		q.branch = Search.Branch.BOTH
	var result := Search.solve(q)
	check(key + "escape", result.status, Search.Status.OK)
	if result.selected:
		var offer := result.selected
		check(key + "branches", result.attempted, 2 if eccentric else 1)
		check(key + "chosen", offer.branch, Search.Branch.OPPOSITE if eccentric else Search.Branch.NEAREST)
		check(key + "release_cost", offer.release_mps, 240.0)
		check(key + "total", offer.required_mps, 240.0 + offer.departure_mps + offer.capture_mps, 1e-10)
		check(key + "release_join", F.norm(F.add(F.add(prepared, offer.departure_delta_mps),
			velocity, -1.0)), 0.0, 1e-6)
		check(key + "release_pe", offer.periapsis_m, PERI, 1e-4)
	q.release = func(_epoch, _t):
		return {"position_m": p, "velocity_mps": F.add(v, direction, -500.0), "release_mps": 240.0}
	var inbound := Search.solve(q)
	check(key + "inward", inbound.status, Search.Status.NO_SOLUTION)
	check(key + "inward_reason", inbound.rejected.get(Search.Rejection.INVALID_RELEASE), 1)
	q.release = func(_epoch, _t): return {"position_m": p, "velocity_mps": prepared}
	check(key + "unknown_cost", Search.solve(q).status, Search.Status.PROVIDER_ERROR)


func very_late() -> void:
	# Shift the system epoch backwards by whole vessel revolutions. A
	# departure near 10^12 s now still reaches the benchmark target.
	var q := phase(0)
	var park := Coast.new()
	var state := initial()
	state.environment = {"mu": MU, "radius_m": SURFACE, "density_kg_m3": 0.0, "pressure_pa": 0.0}
	check("transfer.late.initial", park.read(state), true)
	var laps: float = floor(1e12 / park.period_s) * park.period_s
	q.epoch_s -= laps
	for i in q.departures_s.size():
		q.departures_s[i] += laps
	var result := Search.solve(q)
	check("transfer.late.status", result.status, Search.Status.OK)
	check("transfer.late.viable", result.candidates.size(), 6)
	if result.selected:
		check("transfer.late.periapsis", result.selected.periapsis_m, PERI, 1e-4)
		check("transfer.late.join", result.selected.endpoint_error_m, 0.0, 1e-4)
		check("transfer.late.dt", result.selected.entry.time_s, result.selected.duration_s, 1e-6)


func outer_tangent() -> void:
	var q := phase(11)
	var paths := Search.solve(q)
	var found := false
	for offer in paths.candidates:
		var c := Coast.new()
		var v := F.add(offer.initial.velocity_mps, offer.departure_delta_mps)
		var env := {"mu": MU, "radius_m": SURFACE, "density_kg_m3": 0.0, "pressure_pa": 0.0}
		if not c.read({"position_m": offer.initial.position_m, "velocity_mps": v, "environment": env}):
			continue
		if not c.events.has("AP") or c.events.AP.time_s >= offer.duration_s:
			continue
		found = true
		q.departures_s = PackedFloat64Array([offer.departure_s])
		q.durations_s = PackedFloat64Array([offer.duration_s])
		q.parent_sphere_m = c.apo_m + c.radius_m
		check("transfer.tangent", Search.solve(q).status, Search.Status.OK)
		q.parent_sphere_m -= 0.001
		var escaped := Search.solve(q)
		check("transfer.millimetre", escaped.rejected.get(Search.Rejection.ESCAPE), 1)
		break
	check("transfer.apoapsis", found, true)


func interruption() -> void:
	var q := example()
	var counter := [0]
	q.cancel = func(): return counter[0] >= 3
	q.target.split_local = func(epoch, t):
		counter[0] += 1
		return moon_split(epoch, t)
	var result := Search.solve(q)
	check("transfer.interrupted", result.status, Search.Status.CANCELLED)
	check("transfer.last_call", counter[0], 3)
	check("transfer.interrupted_selection", result.selected == null, true)


func _initialize() -> void:
	var node := [0.0, cos(0.47), -sin(0.47)]
	var northward := [sin(0.73), -sin(0.47) * cos(0.73), -cos(0.47) * cos(0.73)]
	axis = F.add(F.scale(node, cos(0.61)), northward, sin(0.61))
	across = F.add(F.scale(node, -sin(0.61)), northward, cos(0.61))
	reference()
	survey()
	polar()
	errors()
	interception()
	release()
	release(true)
	very_late()
	outer_tangent()
	interruption()
	print("DONE ", count)
	quit(1 if failed else 0)
