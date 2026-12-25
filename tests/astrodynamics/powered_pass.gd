extends SceneTree
## Analytic position and velocity records exercise the same Hermite
## segments used by a measured finite rehearsal. A plot is free to retain
## only its endpoints. Closest approach must still use all physical knots.
const Relative = preload("res://core/astrodynamics/relative.gd")
const Forecast = Relative.Forecast
const System = Forecast.System
const F = Relative.F
const R := 1.8e6
const CLOCK := 43210.125
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "POWERED." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func tick(mode: String, t: float, start: float) -> Dictionary:
	var p := [0.0, R, 1000.0 * (t - 2.0)]
	var v := [0.0, 0.0, 1000.0]
	match mode:
		"dip":
			# Radial rate is negative at both endpoints. There is a
			# minimum at t = 2 and a maximum before the cutoff.
			p[1] += -t ** 3 + 13.5 * t * t - 42.0 * t
			v[1] = -3.0 * (t - 2.0) * (t - 7.0)
		"passes":
			p[0] = (t - 1.0) * (t - 3.0) * (t - 7.0)
			p[1] += 17.0
			v[0] = 3.0 * t * t - 22.0 * t + 31.0
		"tangent":
			p[0] = (t - 2.0) ** 2
			p[1] += 17.0
			v[0] = 2.0 * (t - 2.0)
		"steady":
			p[1] += 17.0
		"moon":
			var moon := System.local("skein", CLOCK + 2.0)
			v = F.add(moon.velocity_mps, [0.0, 100.0, 0.0])
			p = F.add(moon.position_m, v, t - 2.0)
			p[0] = 900000.0
		"remote":
			p = [380000.0, 0.0, -500.0 * (t - 2.0)]
			v = [0.0, 0.0, -500.0]
		"shadow":
			var moon := System.local("skein", CLOCK + t)
			p = moon.position_m
			p[0] = 900000.0
			v = moon.velocity_mps
	return {"position_m": p, "velocity_mps": v, "epoch_s": t - start,
		"primary": "skein" if mode == "remote" else "vela"}


func measured(mode: String, knots: Array, local := false) -> Forecast:
	var trace := []
	for t in knots:
		trace.append(tick(mode, t, knots.front()))
		if local:
			trace.back().primary = "local"
	var state: Dictionary = trace.front().duplicate(true)
	state.environment = {"mu": 0.0} if local else System.environment(state.primary)
	var node := {"epoch_s": 0.0, "forward_mps": 0.0, "outward_mps": 0.0, "normal_mps": 0.0}
	var offer := {"ok": true, "finite": true, "nodes": [node], "firings": [trace]}
	var path := Forecast.new()
	if not path.rehearse(state, CLOCK + knots.front(), knots.back() - knots.front(), offer):
		check("record." + mode, path.reason, "")
	return path


func verify(id: String, path: Forecast, target: Variant, time: float, distance: float, interior := true) -> void:
	for sparse in [false, true]:
		var curves := path.paths(12, "star" if sparse and path.primary != "local" else path.primary)
		if sparse:
			for curve in curves:
				if curve.points.size() > 2:
					curve.points = [curve.points.front(), curve.points.back()]
		var seen := Relative.closest(path, target, curves)
		var key := id + (".sparse" if sparse else ".all")
		check(key + ".time", seen.get("time_s"), time, 1e-7)
		check(key + ".epoch", seen.get("epoch_s"), path.world_s + time, 1e-7)
		check(key + ".distance", seen.get("distance_m"), distance, 1e-6)
		check(key + ".interior", seen.get("interior"), interior)


func _initialize() -> void:
	var dip := measured("dip", [0.0, 8.0])
	verify("primary", dip, "vela", 2.0, R - 38.0)
	var own := measured("flight", [0.0, 3.125, 8.0])
	var crossing := measured("passes", [0.25, 0.5, 4.25, 8.0])
	verify("multiple", own, crossing, 1.0, 17.0)
	verify("tangent", own, measured("tangent", [0.0, 8.0]), 2.0, 17.0)
	verify("at_knot", own, measured("tangent", [0.0, 2.0, 8.0]), 2.0, 17.0)
	verify("stationary", own, measured("steady", [0.0, 8.0]), 0.0, 17.0, false)
	var moon := measured("moon", [0.0, 0.75, 8.0])
	verify("moon", moon, "skein", 2.0, 900000.0)
	# The active craft stays outside the moving lunar sphere. A second
	# craft inside the sphere is in a different inertial frame.
	var remote := measured("remote", [0.25, 1.5, 6.25, 8.0])
	verify("outside", moon, remote, 2.0, 520000.0)
	verify("inside", remote, moon, 1.75, 520000.0)
	verify("shadow", measured("shadow", [0.0, 1.0, 8.0]), "skein", 0.0, 900000.0, false)
	var r := R - 55.0
	var orbit := Forecast.Patch.arc([0.0, r, 0.0], [0.0, 0.0, -sqrt(2.4e13 / r)], "vela", CLOCK + 2.0)
	var start := orbit.at(-2.0)
	start.environment = System.environment("vela")
	var peer := Forecast.new()
	peer.build(start, CLOCK, 8.0)
	verify("powered_to_coast", dip, peer, 2.0, 17.0)
	verify("coast_to_powered", peer, dip, 2.0, 17.0)
	var initial := tick("flight", 0.0, 0.0)
	initial.environment = {"mu": 0.0}
	var linear := Forecast.new()
	linear.build(initial, CLOCK, 8.0)
	var local := measured("passes", [0.0, 8.0], true)
	verify("linear_to_powered", linear, local, 1.0, 17.0)
	verify("powered_to_linear", local, linear, 1.0, 17.0)
	print("DONE ", count)
	quit(1 if failed else 0)
