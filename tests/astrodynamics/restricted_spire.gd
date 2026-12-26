extends "res://tests/astrodynamics/restricted_coast.gd"
## Stock flight and transfer, followed by two detached comparisons.
## A separate constant-step RK4 solver integrates absolute y,z motion
## directly. It shares neither the reference conic nor the tidal routine.
const Workshop = preload("res://core/flightline/workshop.gd")
const WindowSolver = preload("res://core/astrodynamics/window.gd")
const Forecast = WindowSolver.Forecast
const HOME := Frames.System.BODIES.vela
const MOON := Frames.System.BODIES.skein
const DT := 1e-7
const TIMES := [0.0, 1000.0, 4000.0, 5000.0, 6000.0]
var _epoch: float
var _rate := sqrt(HOME.mu / MOON.orbit_m ** 3)


func _moon(t: float) -> Array:
	var angle: float = MOON.phase + _rate * (_epoch + t)
	return [MOON.orbit_m * cos(angle), -MOON.orbit_m * sin(angle)]


func _derivative(u: Array, t: float) -> Array:
	var target := _moon(t)
	var y: float = target[0] - u[0]
	var z: float = target[1] - u[1]
	var host: float = -HOME.mu / pow(u[0] * u[0] + u[1] * u[1], 1.5)
	var satellite: float = MOON.mu / pow(y * y + z * z, 1.5)
	var indirect: float = MOON.mu / MOON.orbit_m ** 3
	return [u[2], u[3], host * u[0] + satellite * y - indirect * target[0],
		host * u[1] + satellite * z - indirect * target[1]]


func _plus(u: Array, k: Array, h: float) -> Array:
	return [u[0] + h * k[0], u[1] + h * k[1], u[2] + h * k[2], u[3] + h * k[3]]


func _rk4(u: Array, t: float, h: float) -> Array:
	var a := _derivative(u, t)
	var b := _derivative(_plus(u, a, h * 0.5), t + 0.5 * h)
	var c := _derivative(_plus(u, b, h * 0.5), t + 0.5 * h)
	var d := _derivative(_plus(u, c, h), t + h)
	var value := u.duplicate()
	for i in 4:
		value[i] += h * (a[i] + 2.0 * b[i] + 2.0 * c[i] + d[i]) / 6.0
	return value


func _criterion(u: Array, t: float, surface: bool) -> float:
	var d := _moon(t)
	var y: float = u[0] - d[0]
	var z: float = u[1] - d[1]
	if surface:
		return MOON.radius_m - sqrt(y * y + z * z)
	return y * (u[2] - _rate * d[1]) + z * (u[3] + _rate * d[0])


func _direct(seed: Dictionary, surface: bool, h: float) -> Dictionary:
	var u := [seed.position_m[1], seed.position_m[2], seed.velocity_mps[1], seed.velocity_mps[2]]
	var t := 0.0
	var before := _criterion(u, t, surface)
	var witness := {}
	while t < TIMES.back():
		if t == 5000.0:
			witness = {"position_m": [0.0, u[0], u[1]], "velocity_mps": [0.0, u[2], u[3]]}
		var next := _rk4(u, t, h)
		var after := _criterion(next, t + h, surface)
		if before < 0.0 and after >= 0.0:
			var lo := 0.0
			var hi := h
			while hi - lo > 1e-10:
				var mid := 0.5 * (lo + hi)
				if _criterion(_rk4(u, t, mid), t + mid, surface) < 0.0:
					lo = mid
				else:
					hi = mid
			witness.time_s = t + hi
			witness.altitude_m = -_criterion(_rk4(u, t, hi), t + hi, true)
			return witness
		u = next
		before = after
		t += h
	return {}


func _measure(initial: Dictionary, surface: bool) -> void:
	var key := "spire.original" if surface else "spire.offset"
	var frames := Frames.vela()
	var home := frames.key("vela")
	var moon := frames.key("skein")
	var seed := initial.duplicate(true)
	if not surface:
		seed.velocity_mps = F.scale(seed.velocity_mps, 1.0 - 10.0 / F.norm(seed.velocity_mps))
	var before := seed.duplicate(true)
	var control := _direct(seed, surface, 0.5)
	var witness := _direct(seed, surface, 0.25)
	check(key + ".reference", witness.has_all(["time_s", "position_m", "velocity_mps"]), true)
	if not witness:
		return
	check(key + ".rk4_time", witness.time_s, control.time_s, 1e-8)
	check(key + ".rk4_x", F.norm(F.add(witness.position_m, control.position_m, -1.0)), 0.0, 1e-5)
	check(key + ".rk4_v", F.norm(F.add(witness.velocity_mps, control.velocity_mps, -1.0)), 0.0, 1e-8)
	var nominal := Forecast.Patch.arc(seed.position_m, seed.velocity_mps, "vela", _epoch).at(5000.0)
	var previous := INF
	var last_cost := 0
	for dx in [0.1, 0.001, 0.00001]:
		var tag := key + "." + str(dx)
		var worker := Thread.new()
		var job := func(): return Restricted.compare(frames, home, [moon], _epoch, seed, TIMES, dx, dx * 0.001, DT)
		check(tag + ".thread", worker.start(job), OK)
		var data: Dictionary = worker.wait_to_finish()
		check(tag + ".outcome", data.status, "collision" if surface else "ok")
		check(tag + ".samples", data.points.size(), 4 if surface else 5)
		if data.points.size() < 4:
			continue
		var point: Dictionary = data.points[3]
		var error_m := F.norm(F.add(point.position_m, witness.position_m, -1.0))
		var error_mps := F.norm(F.add(point.velocity_mps, witness.velocity_mps, -1.0))
		check(tag + ".position", error_m, 0.0, dx)
		check(tag + ".velocity", error_mps, 0.0, dx * 0.001)
		check(tag + ".converging", error_m < previous, true)
		check(tag + ".effort", data.evaluations > last_cost, true)
		check(tag + ".steps", data.max_local_m <= dx and data.max_local_mps <= dx * 0.001, true)
		check(tag + ".two_body_x", point.two_body.position_m, nominal.position_m)
		check(tag + ".two_body_v", point.two_body.velocity_mps, nominal.velocity_mps)
		check(tag + ".separation", point.separation_m, F.norm(F.add(point.position_m, nominal.position_m, -1.0)), 1e-8)
		check(tag + ".departure", point.speed_difference_mps, F.norm(F.add(point.velocity_mps, nominal.velocity_mps, -1.0)), 1e-10)
		check(tag + ".physical", point.separation_m > 10000.0 and point.speed_difference_mps > 10.0, true)
		var meet: Dictionary = data.approaches.back()
		check(tag + ".target", meet.body_key, moon)
		check(tag + ".kind", meet.kind, "collision" if surface else "minimum")
		check(tag + ".bracket", meet.bracket_s <= DT, true)
		check(tag + ".event_error", meet.error_estimate_m > 0.0 and meet.error_estimate_m <= data.max_estimate_m, true)
		check(tag + ".event_mesh", meet.mesh_difference_mps / 31.0, meet.error_estimate_mps)
		check(tag + ".time", meet.time_s, witness.time_s, DT + dx * 0.001)
		check(tag + ".altitude", meet.altitude_m, witness.altitude_m, dx)
		if surface:
			check(tag + ".stopped", data.contact.time_s, data.last_s)
			check(tag + ".before_arrival", data.last_s < TIMES.back(), true)
		else:
			check(tag + ".flyby", meet.altitude_m > 100000.0 and meet.altitude_m < 120000.0, true)
			check(tag + ".complete", data.last_s, TIMES.back())
		previous = error_m
		last_cost = data.evaluations
	check(key + ".seed", seed == before, true)


func _initialize() -> void:
	var book := Workshop.new()
	var line := book.line
	check("spire.rollout", book.rollout(), true)
	check("spire.guidance", line.guide(150000.0), true)
	check("spire.launch", line.advance_to(420.0), true)
	check("spire.orbit", line.computer().status, "Orbit established")
	var before := line.snapshot()
	var craft = line.active()
	var route := WindowSolver.solve(craft.state, line.clock_s, "skein", 120000.0)
	check("spire.route", route.ok, true)
	if route.ok:
		var path := Forecast.new()
		check("spire.departure", path.build(craft.state, line.clock_s, route.arrival_s + 2000.0, [route.nodes[0]]), true)
		var arc: Dictionary = path.legs[1]
		var pass_by: Dictionary = path.legs[2]
		check("spire.departure_frame", arc.primary, "vela")
		check("spire.patched_frame", pass_by.primary, "skein")
		check("spire.patched_low", pass_by.coast.peri_m, 120000.0, 0.05)
		check("spire.plane", arc.coast.initial.position_m[0] == 0.0 and arc.coast.initial.velocity_mps[0] == 0.0, true)
		_epoch = path.world_s + arc.start_s
		_measure(arc.coast.initial, true)
		_measure(arc.coast.initial, false)
	check("spire.read_only", before == line.snapshot(), true)
	finish()
