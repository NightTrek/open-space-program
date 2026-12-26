extends SceneTree
## Given analytical conic endpoints, recover the original post-burn
## velocity from an arbitrary tilted location and the sphere velocity.
const F = preload("res://core/rigid/frame.gd")
const G = preload("res://core/maneuvers/geometry.gd")
const Model = preload("res://core/astrodynamics/departure.gd")
const Transfer = Model.Transfer
const MU := 8e9
const PERI := 15000.0
const SPHERE := 90000.0
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "LEAVE." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func inverse(e: float, phase: float) -> void:
	var u := G.unit([0.3, 0.5, 0.7])
	var t := G.unit(F.cross(u, [0.83, -0.02, 0.55]))
	var l := PERI * (1.0 + e)
	var at := F.scale(F.add(F.scale(u, cos(phase)), t, sin(phase)), l / (1.0 + e * cos(phase)))
	var speed := sqrt(MU / l)
	var target := F.scale(F.add(F.scale(u, -sin(phase)), t, e + cos(phase)), speed)
	var angle := acos((l / SPHERE - 1.0) / e)
	var outgoing := F.scale(F.add(F.scale(u, -sin(angle)), t, e + cos(angle)), speed)
	var best := INF
	var answers: Array = Model.velocities(at, t, outgoing, SPHERE, MU)
	for v in answers:
		best = minf(best, F.norm(F.add(v, target, -1.0)))
	var key := str(e) + "." + str(phase)
	check(key + ".solutions", answers.size() > 0, true)
	check(key + ".velocity", best, 0.0, 1e-7)
	physical(key, e, phase, angle, at, target, outgoing)


func epoch_time(e: float, f: float) -> float:
	if e == 1.0:
		var d := tan(f * 0.5)
		return sqrt(2.0 * PERI ** 3 / MU) * (d + d ** 3 / 3.0)
	if e < 1.0:
		var a := PERI / (1.0 - e)
		var u := atan2(sqrt(1.0 - e ** 2) * sin(f), e + cos(f))
		return sqrt(a ** 3 / MU) * (u - e * sin(u))
	var a := PERI / (e - 1.0)
	var u := asinh(sqrt(e ** 2 - 1.0) * sin(f) / (1.0 + e * cos(f)))
	return sqrt(a ** 3 / MU) * (e * sinh(u) - u)


func moving_source() -> Transfer.Body:
	var r := 12e6
	var n := TAU / 30000.0
	var at := func(t: float):
		return {"position_m": [0.0, r * cos(n * t), -r * sin(n * t)],
			"velocity_mps": [0.0, -r * n * sin(n * t), -r * n * cos(n * t)]}
	var b := Transfer.Body.new({"source": "host", "destination": "launch", "near_m": r, "far_m": r,
		"acceleration_mps2": r * n * n, "uncertainty_m": 0.0, "sphere_m": SPHERE}, at)
	b.mu = MU
	b.radius_m = 7000.0
	return b


func physical(key: String, e: float, phase: float, angle: float, at: Array, target: Array,
		outgoing: Array) -> void:
	var start := {"position_m": at, "velocity_mps": F.scale(target, 0.85)}
	var planet := moving_source()
	var release := Model.fly(planet, start, target, 9876543.21, 56.125)
	check(key + ".flight", release.status, Model.Status.OK)
	if release.status != Model.Status.OK:
		return
	var dt := epoch_time(e, angle) - epoch_time(e, phase)
	check(key + ".time", release.duration_s, dt, 1e-8)
	check(key + ".cost", release.state.release_mps, F.norm(target) * 0.15, 1e-8)
	check(key + ".radius", F.norm(release.local.position_m), SPHERE, 1e-6)
	check(key + ".outward", F.dot(release.local.position_m, release.local.velocity_mps) > 0.0, true)
	check(key + ".speed", F.norm(F.add(release.local.velocity_mps, outgoing, -1.0)), 0.0, 1e-8)
	var parent := planet.sample(9876543.21 + 56.125, dt)
	var p := F.add(parent.position_m, release.local.position_m)
	check(key + ".parent_p", F.norm(F.add(p, release.state.position_m, -1.0)), 0.0, 1e-6)
	check(key + ".parent_v", F.norm(F.add(F.add(parent.velocity_mps, outgoing),
		release.state.velocity_mps, -1.0)), 0.0, 1e-8)


func failures() -> void:
	var planet := moving_source()
	var circle := sqrt(MU / PERI)
	var start := {"position_m": [0.0, PERI, 0.0], "velocity_mps": [0.0, 0.0, -circle]}
	var parked := Model.fly(planet, start, start.velocity_mps, 0.0, 0.0)
	check("parked", parked.status, Model.Status.NO_EXIT)
	check("empty", parked.state, {})
	var touch := sqrt(2.0 * MU * SPHERE / (PERI * (PERI + SPHERE)))
	var skim := Model.fly(planet, start, [0.0, 0.0, -touch], 0.0, 0.0)
	check("tangent", skim.status, Model.Status.NO_EXIT)
	var crash := Model.fly(planet, start, [0.0, -2.0 * circle, 0.0], 0.0, 0.0)
	check("surface", crash.status, Model.Status.CONTACT)
	var velocity := [0.0, 2.0 * circle, 0.0]
	var radial := Model.fly(planet, start, velocity, 0.0, 0.0)
	check("radial", radial.status, Model.Status.OK)
	check("radial.speed", F.norm(radial.local.velocity_mps),
		sqrt(F.dot(velocity, velocity) - 2.0 * MU * (1.0 / PERI - 1.0 / SPHERE)), 1e-8)
	var guesses := Model.velocities(start.position_m, start.velocity_mps, radial.local.velocity_mps, SPHERE, MU)
	check("radial.inverse", F.norm(F.add(guesses[0], velocity, -1.0)), 0.0, 1e-8)
	check("degenerate", Model.velocities(start.position_m, start.velocity_mps, F.ZERO, SPHERE, MU), [])
	var path := Model.arc(planet, start, velocity)
	var crossing := radial.duration_s * 0.5
	var distance := F.norm(path.at(crossing).position_m)
	var n := sqrt(MU / distance ** 3)
	var local := func(t: float):
		var angle := (t - crossing) * n
		return {"position_m": [0.0, distance * cos(angle), -distance * sin(angle)],
			"velocity_mps": [0.0, -n * distance * sin(angle), -n * distance * cos(angle)]}
	var child := Transfer.Body.new({"source": "launch", "destination": "obstacle", "near_m": distance,
		"far_m": distance, "acceleration_mps2": MU / distance ** 2,
		"uncertainty_m": 0.0, "sphere_m": 500.0}, local)
	var blocked := Model.fly(planet, start, velocity, 0.0, 0.0, [child])
	check("blocked", blocked.status, Model.Status.ENCOUNTER)
	check("obstacle", blocked.blocking_body, "obstacle")
	check("blocked.parent", blocked.state, {})
	var invalid := moving_source()
	invalid.local = func(_t): return {}
	var missing := Model.fly(invalid, start, velocity, 0.0, 0.0)
	check("provider", missing.status, Model.Status.PROVIDER_ERROR)
	var anonymous := moving_source()
	anonymous.bounds.source = ""
	check("frame", Model.fly(anonymous, start, velocity, 0.0, 0.0).status, Model.Status.INVALID)
	var along := G.unit(start.position_m)
	for speed in [0.1, 100.0, 1000.0]:
		var options := Model.velocities(start.position_m, start.velocity_mps,
			F.scale(along, speed), SPHERE, MU)
		var residual := 0.0
		for option in options:
			var energy := 0.5 * F.dot(option, option) - MU / PERI
			residual = maxf(residual, absf(energy - (0.5 * speed * speed - MU / SPHERE)))
		var key := "radial." + str(speed)
		check(key + ".branches", options.size(), 3 if speed == 100.0 else 1)
		check(key + ".energy", residual, 0.0, 1e-8)


func _initialize() -> void:
	check("available", Model != null, true)
	for e in [0.73, 0.99, 1.0, 1.3, 4.0]:
		for phase in [-0.61, 0.0, 0.66]:
			inverse(e, phase)
	failures()
	print("DONE ", count)
	quit(1 if failed else 0)
