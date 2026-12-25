extends SceneTree
## Reference-time and frame-partition checks. Rendering cadence never
## defines a physical integration step, arrival or maneuver epoch.
const WindowSolver = preload("res://core/astrodynamics/window.gd")
const Forecast = WindowSolver.Forecast
const System = WindowSolver.System
const Library = preload("res://core/drafting/library.gd")
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const LAUNCH := 94321.375
const BEFORE := 21820.0
const SPAN := 2.003125
var count := 0
var failed := 0
var design := {}


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "CADENCE." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func advance(frames: int) -> Dictionary:
	var actor := Craft.new()
	var speed := sqrt(2.4e13 / 1750000.0) * 1.00013
	var tilt := 0.008
	var initial := {"position_m": [0.0, 1750000.0, 0.0],
		"velocity_mps": [-speed * sin(tilt), 0.0, -speed * cos(tilt)]}
	if not actor.configure(design, initial) or not actor.advance(BEFORE):
		return {}
	var last := 0.0
	for i in range(1, frames + 1):
		var now := SPAN * (float(i) / frames)
		if not actor.advance(now - last):
			return {}
		last = now
	return actor.state


func prediction(s: Dictionary, destination: String) -> Dictionary:
	var clock: float = LAUNCH + s.elapsed_s
	return WindowSolver.solve(s, clock, destination, 120000.0)


func compare(reference: Dictionary, offers: Dictionary, frames: int) -> void:
	var s := advance(frames)
	var tag := str(frames)
	check(tag + ".tick", s.tick, reference.tick)
	check(tag + ".phase", s.partial_tick, reference.partial_tick, 1e-9)
	check(tag + ".position", F.norm(F.add(s.position_m, reference.position_m, -1.0)), 0.0, 1e-7)
	check(tag + ".velocity", F.norm(F.add(s.velocity_mps, reference.velocity_mps, -1.0)), 0.0, 1e-9)
	for id in offers:
		var simulated := prediction(s, id)
		check(tag + "." + id + ".ok", simulated.ok, true)
		if not simulated.ok:
			continue
		var delta := 0.0
		var epoch := 0.0
		for i in simulated.nodes.size():
			var one: Dictionary = simulated.nodes[i]
			var other: Dictionary = offers[id].nodes[i]
			epoch = maxf(epoch, absf(one.epoch_s - other.epoch_s))
			for component in ["forward_mps", "outward_mps", "normal_mps"]:
				delta = maxf(delta, absf(one[component] - other[component]))
		check(tag + "." + id + ".epochs", epoch, 0.0, 1e-7)
		check(tag + "." + id + ".commands", delta, 0.0, 1e-7)


func energy(row: Dictionary, mu: float) -> float:
	return 0.5 * F.dot(row.velocity_mps, row.velocity_mps) - mu / F.norm(row.position_m)


func conservation(path: Forecast) -> void:
	var worst_energy := 0.0
	var worst_momentum := 0.0
	var worst_position := 0.0
	var worst_velocity := 0.0
	for leg in path.legs:
		var mu: float = System.BODIES[leg.primary].mu
		var initial: Dictionary = leg.coast.initial
		var h0 := F.cross(initial.position_m, initial.velocity_mps)
		var e0 := energy(initial, mu)
		for j in 35:
			var t: float = leg.duration_s * ((j + 0.5) / 35.0)
			var local := path.at(leg.start_s + t)
			var star := path.at(leg.start_s + t, "star")
			var h := F.cross(local.position_m, local.velocity_mps)
			var back := System.convert(star.position_m, star.velocity_mps, "star", leg.primary, star.epoch_s)
			worst_energy = maxf(worst_energy, absf(energy(local, mu) - e0) / (mu / F.norm(initial.position_m)))
			worst_momentum = maxf(worst_momentum, F.norm(F.add(h, h0, -1.0)) / F.norm(h0))
			worst_position = maxf(worst_position, F.norm(F.add(back.position_m, local.position_m, -1.0)))
			worst_velocity = maxf(worst_velocity, F.norm(F.add(back.velocity_mps, local.velocity_mps, -1.0)))
	check("energy", worst_energy, 0.0, 1e-10)
	check("momentum", worst_momentum, 0.0, 1e-10)
	check("roundtrip.position", worst_position, 0.0, 5e-6)
	check("roundtrip.velocity", worst_velocity, 0.0, 1e-11)


func follow(path: Forecast, proposal: Dictionary) -> void:
	# Restart in each frame, never at the singular instant of a burn.
	var final := path.at(path.end_s)
	var worst_p := 0.0
	var worst_v := 0.0
	for leg in path.legs:
		var delay: float = leg.start_s + leg.duration_s * 0.381
		var state := path.at(delay)
		state.environment = System.environment(state.primary)
		state.elapsed_s = path.elapsed_s + delay
		var rest: Array = proposal.nodes.filter(func(it): return it.epoch_s > state.elapsed_s)
		var resumed := Forecast.new()
		if not resumed.build(state, state.epoch_s, path.end_s - delay, rest):
			check("rebased", resumed.reason, "")
			return
		var point := resumed.at(resumed.end_s)
		worst_p = maxf(worst_p, F.norm(F.add(final.position_m, point.position_m, -1.0)))
		worst_v = maxf(worst_v, F.norm(F.add(final.velocity_mps, point.velocity_mps, -1.0)))
	check("restart.position", worst_p, 0.0, 0.05)
	check("restart.velocity", worst_v, 0.0, 0.0001)


func crossings(path: Forecast) -> void:
	# Restart the same stellar coast with different end times. Every
	# interval reaches the moving sphere, even when both ends are outside.
	var leg: Dictionary = path.legs[3]
	var start: float = path.world_s + leg.start_s
	var hit := Forecast.Patch.next(leg.coast, leg.primary, start, leg.duration_s + 0.0001)
	check("ingress.body", hit.get("destination"), "orra")
	var times := {}
	var difference := 0.0
	for duration in [0.01, 0.1, 1.0, 60.0, 4600.0, 86400.0, 1600000.0]:
		var encounter := Forecast.Patch.next(leg.coast, leg.primary, start, leg.duration_s + duration)
		if not encounter or not hit:
			check("ingress.detected", false, true)
			return
		times[encounter.time_s] = true
		difference = maxf(difference, F.norm(F.add(encounter.position_m, hit.position_m, -1.0)))
	check("ingress.epochs", times.size(), 1)
	check("ingress.position", difference, 0.0)


func _initialize() -> void:
	var library := Library.new()
	library.example("dart")
	design = library.bench.resolved()
	var base := advance(1)
	check("integral", base.tick, (BEFORE + 2.0) * 120)
	check("fraction", base.partial_tick, 0.375, 1e-9)
	var offers := {}
	for id in ["skein", "orra"]:
		offers[id] = prediction(base, id)
		check("planned." + id, offers[id].ok, true)
		if not offers[id].ok:
			quit(1)
			return
	for frames in [48, 100, 120, 240, 288]:
		compare(base, offers, frames)
	var path := Forecast.new()
	var duration: float = offers.orra.arrival_s - base.tick / float(base.hz) + 3600.0
	check("interval", path.build(base, LAUNCH + base.elapsed_s, duration, offers.orra.nodes), true)
	check("clock", path.world_s, LAUNCH + base.tick / float(base.hz), 1e-8)
	check("segments", path.legs.map(func(leg): return leg.primary), ["vela", "vela", "star", "star", "orra", "orra"])
	conservation(path)
	crossings(path)
	follow(path, offers.orra)
	print("DONE ", count)
	quit(1 if failed else 0)
