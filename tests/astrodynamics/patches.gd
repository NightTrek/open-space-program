extends SceneTree
## Analytic relative sweeps and energy identities in the physical range frame.
const System = preload("res://core/astrodynamics/system.gd")
const Patch = preload("res://core/astrodynamics/patch.gd")
const F = preload("res://core/rigid/frame.gd")
const Orbit = preload("res://core/rigid/orbit.gd")
const R := 6.8e6
const MU := 2.4e13
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "PATCH." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func difference(a: Array, b: Array) -> float:
	return F.norm(F.add(a, b, -1.0))


func frames() -> void:
	var start := System.state("vela", 0.0)
	check("meridian", start.position_m, [0.0, 2.0e10, 0.0])
	check("east", start.velocity_mps[2], -sqrt(1.6e18 / 2.0e10), 1e-10)
	check("self", System.state("skein", 36.0, "skein").position_m, F.ZERO)
	check("bad.body", System.state("missing", 0.0), {})
	check("bad.frame", System.state("vela", 0.0, "missing"), {})
	check("bad.epoch", System.state("star", INF), {})
	check("bad.primary", System.primary({"mu": 0.0}), "")
	check("bad.convert", System.convert([1, 2], F.ZERO, "vela", "orra", 1.0), {})
	var p := [-123.005, 654.0, -1845504.445]
	var v := [123.0, -540.0, -965.3]
	for id in ["vela", "skein", "orra", "star"]:
		var env := System.environment(id)
		check(id + ".environment", env == Orbit.environment(env), true)
		check(id + ".primary", System.primary(env), id)
		check(id + ".air", env.density_kg_m3 > 0, id == "vela")
		var q := System.convert(p, v, "skein", id, 23.3e6)
		var back := System.convert(q.position_m, q.velocity_mps, id, "skein", 23.3e6)
		check(id + ".position", difference(p, back.position_m), 0.0, 6e-6 if id in ["star", "orra"] else 1e-9)
		check(id + ".velocity", difference(v, back.velocity_mps), 0.0, 3e-12)
	var n := sqrt(MU / R) / R
	var t := (TAU - 1.5) / n
	var moon := System.state("skein", t, "vela")
	check("lunar.period", difference(moon.position_m, [0.0, R, 0.0]), 0.0, 1e-8)
	check("lunar.speed", difference(moon.velocity_mps, [0.0, 0.0, -n * R]), 0.0, 1e-10)
	check("lunar.sphere", System.sphere("skein"), R * pow(1.35e11 / MU, 0.4), 1e-8)


func crossing() -> void:
	# Two co-radial circles with opposite motion. At both sample endpoints
	# the craft is outside Skein's sphere, yet it crosses the whole diameter.
	var n := sqrt(MU / R) / R
	var sphere := System.sphere("skein")
	var t := (TAU - 1.5 - 2.0 * asin(sphere / (2.0 * R))) / (2.0 * n)
	var p := [0.0, R, 0.0]
	var v := [0.0, 0.0, R * n]
	var hit := Patch.first(p, v, "vela", 0.0, t * 1.5)
	check("sweep.detected", not hit.is_empty(), true)
	if not hit:
		return
	check("sweep.source", hit.source, "vela")
	check("sweep.destination", hit.destination, "skein")
	check("sweep.time", hit.time_s, t, 1e-8)
	check("sweep.epoch", hit.epoch_s, t, 1e-8)
	check("sweep.radius", F.norm(hit.position_m), sphere, 1e-5)
	var at := System.convert(hit.position_m, hit.velocity_mps, "skein", "vela", t)
	check("sweep.inertial_p", difference(at.position_m, [0.0, R * cos(n * t), R * sin(n * t)]), 0.0, 3e-5)
	check("sweep.inertial_v", difference(at.velocity_mps, [0.0, -R * n * sin(n * t), R * n * cos(n * t)]), 0.0, 3e-8)
	check("sweep.debounce", System.destination(hit.position_m, hit.velocity_mps, "skein", t), "skein")
	check("sweep.early", Patch.first(p, v, "vela", 0.0, t - 0.001), {})
	var next := Patch.after(hit, 0.003)
	check("sweep.remainder", difference(next.position_m, F.add(hit.position_m, hit.velocity_mps, 0.003)), 0.0, 1e-6)
	check("sweep.enter", System.destination(at.position_m, at.velocity_mps, "vela", t), "skein")
	check("sweep.closed", Patch.first(hit.position_m, hit.velocity_mps, "skein", t, 1.0), {})


func outbound() -> void:
	var r := 1.92e6
	var p := [0.0, r, 0.0]
	var v := [0.0, 0.0, -5000.0]
	var d := sqrt(System.sphere("vela") / r - 1.0)
	var t := sqrt(2.0 * pow(r, 3.0) / MU) * (d + pow(d, 3.0) / 3.0)
	var hit := Patch.first(p, v, "vela", 4.5e6, t + 5.0)
	check("escape.detected", not hit.is_empty(), true)
	if not hit:
		return
	check("escape.destination", hit.destination, "star")
	check("escape.barker", hit.time_s, t, 1e-7)
	check("escape.epoch", hit.epoch_s, 4.5e6 + t, 1e-7)
	check("escape.no_recross", Patch.first(hit.position_m, hit.velocity_mps, "star", hit.epoch_s, 1.0), {})
	var local := System.convert(hit.position_m, hit.velocity_mps, "star", "vela", hit.epoch_s)
	check("escape.continuity", difference(local.position_m, [0.0, r * (1.0 - d * d), -2.0 * r * d]), 0.0, 1e-5)
	check("escape.energy", 0.5 * F.dot(local.velocity_mps, local.velocity_mps) - MU / F.norm(local.position_m), 0.0, 1e-7)
	check("escape.switch", System.destination(local.position_m, local.velocity_mps, "vela", hit.epoch_s), "star")
	check("stationary", Patch.first(p, [0.0, 0.0, -sqrt(MU / r)], "vela", 40.0, 1e12), {})
	check("reject.negative", Patch.first(p, v, "vela", 0.0, -1.0), {})
	check("reject.invalid", Patch.first(p, v, "other", 0.0, 2.0), {})


func _initialize() -> void:
	frames()
	crossing()
	outbound()
	print("DONE ", count)
	quit(1 if failed else 0)
