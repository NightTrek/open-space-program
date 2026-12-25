extends SceneTree
## A detached plan must use the active craft's tick, the range epoch for
## moving bodies, and the same local burn basis as the finite controller.
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const System = preload("res://core/astrodynamics/system.gd")
const F = preload("res://core/rigid/frame.gd")
const MU := 2.4e13
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "PREDICT." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func state(r: float, speed: float) -> Dictionary:
	return {"position_m": [0.0, r, 0.0], "velocity_mps": [0.0, 0.0, -speed],
		"tick": 1500, "hz": 120, "partial_tick": 0.6, "elapsed_s": 12.505,
		"environment": System.environment("vela")}


func burns() -> void:
	var r := 1.8e6
	var a := 2.1e6
	var v := sqrt(MU / r)
	var half := PI * sqrt(a ** 3 / MU)
	var period := TAU * r / v
	var base := state(r, v)
	var plan := [{"epoch_s": 12.5 + period, "id": "node-1", "forward_mps": sqrt(MU * (2.0 / r - 1.0 / a)) - v,
		"outward_mps": 0.0, "normal_mps": 0.0}, {"epoch_s": 12.5 + period + half, "id": "node-2",
		"forward_mps": sqrt(MU / 2.4e6) - sqrt(MU * (2.0 / 2.4e6 - 1.0 / a)), "outward_mps": 0.0, "normal_mps": 0.0}]
	var before := [base.duplicate(true), plan.duplicate(true)]
	var path := Forecast.new()
	var end := period + half + 20
	check("build", path.build(base, 5012.505, end, plan), true)
	check("immutable", before == [base, plan], true)
	check("primary", path.primary, "vela")
	check("world.epoch", path.at(0.0).epoch_s, 5012.5, 1e-10)
	check("world.age", path.elapsed_s, 12.5, 1e-11)
	check("burn.count", path.burns.size(), 2)
	check("burn.total", path.total_delta_mps, 486.694016, 1e-6)
	check("burn.epoch", path.burns[0].epoch_s, 12.5 + period, 1e-9)
	check("burn.id", path.burns[1].id, "node-2")
	check("burn.axis", path.burns[0].axes.forward[2], -1.0, 1e-12)
	check("legs.count", path.legs.size(), 3)
	check("legs.end", path.end_s, end, 1e-9)
	check("legs.postburn", path.at(period + half).speed_mps, sqrt(MU / 2.4e6), 1e-8)
	check("legs.circular", path.at(end).altitude_m, 8e5, 1e-6)
	check("legs.before", path.at(-0.2), {})
	check("legs.after", path.at(end + 1.0), {})
	var paths := path.paths(50, "vela")
	check("curves.size", paths.size(), 3)
	check("curves.time", paths.back().points.back().time_s, end, 1e-9)
	check("curves.clock", paths.back().points.back().epoch_s, 5012.5 + end, 1e-9)
	var step := {"id": "node-2", "started_s": 11.0, "target_mps": [2.0, 30.0, 0.0],
		"delta_mps": [2.0, 10.0, 0.0]}
	var now: Dictionary = plan[1].duplicate()
	now.epoch_s = 11.0
	path.build(base, 5012.505, end, [now], step)
	check("remaining.vector", path.at(0.0).velocity_mps, [0.0, 20.0, -v])
	check("remaining.delta", path.total_delta_mps, 20.0)
	check("remaining.legs", path.legs.size(), 2)
	check("burn.reject", path.build(base, 0.0, 200.0, [{"epoch_s": 100.0}]), false)
	check("burn.no_stale", path.legs, [])
	check("range.reject", path.build(base, 0.0, INF), false)
	check("invalid", path.build({}, 0.0, 10.0), false)


func encounter() -> void:
	var r := 6.8e6
	var n := sqrt(MU / r) / r
	var base := state(r, -r * n)
	var path := Forecast.new()
	var t := (TAU - 1.5 - 2.0 * asin(System.sphere("skein") / (2.0 * r))) / (2.0 * n)
	check("sweep", path.build(base, 0.005, t + 2000.0), true)
	check("sweep.legs", path.legs.size(), 2)
	check("sweep.time", path.legs[0].finish_s, t, 1e-8)
	check("sweep.target", path.legs[1].primary, "skein")
	check("sweep.contact", path.events.back().kind, "CONTACT")
	check("sweep.impact", path.at(path.end_s).altitude_m, 0.0, 1e-5)
	check("sweep.stop", path.end_s < t + 2000.0, true)
	var curves := path.paths(80, "star")
	var start: Dictionary = curves[0].points.back()
	var finish: Dictionary = curves[1].points.front()
	check("sweep.common_p", F.norm(F.add(start.position_m, finish.position_m, -1.0)), 0.0, 1e-5)
	check("sweep.common_v", F.norm(F.add(start.velocity_mps, finish.velocity_mps, -1.0)), 0.0, 1e-7)
	check("sweep.local", path.at(t + 1.0).primary, "skein")
	check("sweep.frame", path.at(t + 1.0, "star").frame, "star")
	check("sweep.inspect", path.at(t + 1.0, "star").speed_mps, path.at(t + 1.0).speed_mps)
	check("sweep.bad_frame", path.at(t, "unknown"), {})


func many_turns() -> void:
	var r := 1.8e6
	var v := sqrt(MU / r)
	var lap := TAU * r / v
	var base := state(r, v)
	var path := Forecast.new()
	path.build(base, 12.505, 1000000.5 * lap)
	var paths := path.paths(24, "vela", lap * 1000000.25)
	check("long.turn", paths[0].points[0].time_s, 1000000.0 * lap, 1e-4)
	check("long.count", paths[0].points.size(), 25)
	check("long.final", paths[0].points.back().position_m[1], -r, 1e-3)
	base.phase = "secured"
	path.build(base, 12.505, 500.0)
	check("secured.end", path.end_s, 0.0)
	check("secured.position", path.at(0.0).position_m, base.position_m)
	check("secured.no_future", path.at(0.02), {})


func flyby() -> void:
	# Solve the inverse problem first. Start on an oblique lunar hyperbola
	# at periapsis, propagate back through the moving boundary, and recover
	# both primary changes from the Vela-centred state before entry.
	var peri := [0.0, 371000.0, 0.0]
	var tangent := [-800.0, 0.0, -1200.0]
	var noon := 50000.0
	var arc := Forecast.Patch.arc(peri, tangent, "skein", noon)
	var dt := arc.crossing_time(System.sphere("skein"), true)
	var earlier := arc.at(-dt)
	var later := arc.at(dt)
	var entry := System.convert(earlier.position_m, earlier.velocity_mps, "skein", "vela", noon - dt)
	var before := Forecast.Patch.arc(entry.position_m, entry.velocity_mps, "vela", noon - dt)
	var seed := before.at(-450.0)
	seed.environment = System.environment("vela")
	seed.elapsed_s = 1500.0
	var path := Forecast.new()
	check("flyby.valid", path.build(seed, noon - dt - 450.0, 950.0 + 2.0 * dt), true)
	check("flyby.frames", path.legs.map(func(l): return l.primary), ["vela", "skein", "vela"])
	if path.legs.size() != 3:
		return
	check("flyby.entry", path.legs[0].finish_s, 450.0, 1e-8)
	check("flyby.exit", path.legs[1].finish_s, 450.0 + 2.0 * dt, 1e-8)
	var low := path.at(450.0 + dt)
	check("flyby.radius", low.altitude_m, 71000.0, 1e-5)
	check("flyby.velocity", F.norm(F.add(low.velocity_mps, tangent, -1.0)), 0.0, 1e-8)
	var out := path.at(path.legs[1].finish_s, "skein")
	check("flyby.out_pos", F.norm(F.add(out.position_m, later.position_m, -1.0)), 0.0, 1e-5)
	check("flyby.out_vel", F.norm(F.add(out.velocity_mps, later.velocity_mps, -1.0)), 0.0, 1e-8)
	var halfway := path.at(440.0 + dt)
	halfway.elapsed_s = seed.elapsed_s + halfway.time_s
	halfway.environment = System.environment(halfway.primary)
	var resumed := Forecast.new()
	resumed.build(halfway, halfway.epoch_s, path.end_s - halfway.time_s)
	var combined := path.at(path.end_s)
	var split := resumed.at(resumed.end_s)
	check("flyby.split_pos", F.norm(F.add(split.position_m, combined.position_m, -1.0)), 0.0, 1e-5)
	check("flyby.split_vel", F.norm(F.add(split.velocity_mps, combined.velocity_mps, -1.0)), 0.0, 1e-8)


func sampled_thrust() -> void:
	# Constant jerk is an independent cubic solution with nonzero
	# acceleration at both measurements. Recover position and velocity.
	var p := [1.73e11, -7e8, -9300.0]
	var v := [200.0, -18000.0, -2000.0]
	var a := [-0.015, 0.02, 10.1]
	var j := [0.5, 0.7, -0.5]
	var age := 987654.5
	var ticks := []
	for t in [0.0, 0.5, 1.25, 2.0]:
		var q := F.add(F.add(F.add(p, v, t), a, t * t * 0.5), j, t * t * t / 6.0)
		var u := F.add(F.add(v, a, t), j, t * t * 0.5)
		ticks.append({"epoch_s": age + t, "position_m": q, "velocity_mps": u, "primary": "star"})
	var thrust := Forecast.Firing.new()
	check("thrust.read", thrust.record(ticks, "star", System.environment("star")), true)
	ticks.clear()
	var worst_p := 0.0
	var worst_v := 0.0
	for step in range(201):
		var t := step / 100.0
		var q := F.add(F.add(F.add(p, v, t), a, t * t * 0.5), j, t * t * t / 6.0)
		var u := F.add(F.add(v, a, t), j, t * t * 0.5)
		var row := thrust.at(t)
		worst_p = maxf(worst_p, F.norm(F.add(row.position_m, q, -1.0)))
		worst_v = maxf(worst_v, F.norm(F.add(row.velocity_mps, u, -1.0)))
	check("thrust.cubic", worst_p, 0.0, 1.2e-4)
	check("thrust.tangent", worst_v, 0.0, 1.2e-4)
	check("thrust.before", thrust.at(-0.2), {})
	check("thrust.after", thrust.at(2.1), {})
	check("thrust.partial", thrust.curve(30, 0.92).back().time_s, 0.92)
	check("thrust.end", thrust.curve(1).back().time_s, 2.0)


func _initialize() -> void:
	sampled_thrust()
	burns()
	encounter()
	many_turns()
	flyby()
	print("DONE ", count)
	quit(1 if failed else 0)
