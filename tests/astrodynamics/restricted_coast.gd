extends SceneTree
## The no-perturber reference is the existing physical projection. A
## small local tide must survive even if it is less than an ulp of g.
const Restricted = preload("res://core/astrodynamics/restricted_coast.gd")
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
const Coast = preload("res://core/projection/coast.gd")
const F = Coast.F
const DATE := {"scale": "fixture clock", "epoch": "binary conjunction"}
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "TIDES." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func finish() -> void:
	print("DONE ", count)
	quit(1 if failed else 0)


func force() -> void:
	# Two gravity readings of 1 m/s² round to the same double. The
	# actual radial tide is 2x/D to first order, with x/D = 2^-64.
	var d := 2.0 ** 64
	var mu := d * d
	var radius := [1.0, 0.0, 0.0]
	var body := [d, 0.0, 0.0]
	var at_ship := Coast.Orbit.gravity(F.add(radius, body, -1.0), mu)
	var at_host := Coast.Orbit.gravity(F.scale(body, -1.0), mu)
	check("lost_subtraction", F.add(at_ship, at_host, -1.0), F.ZERO)
	var tide := Restricted.tide_mps2(mu, radius, body)
	check("radial", tide[0] * d, 2.0, 1e-14)
	tide = Restricted.tide_mps2(mu, [3.0, -4.0, 5.0], body)
	for k in 3:
		check("components.%d" % k, tide[k] * d, [6.0, 4.0, -5.0][k], 1e-14)
	check("close", Restricted.tide_mps2(4.0, [8.0, 0.0, 0.0], [10.0, 0.0, 0.0])[0], 0.96, 1e-15)
	check("far_side", Restricted.tide_mps2(4.0, [12.0, 0.0, 0.0], [10.0, 0.0, 0.0])[0], -1.04, 1e-15)
	check("singular", Restricted.tide_mps2(4.0, body, body), [])
	check("no_origin", Restricted.tide_mps2(4.0, body, F.ZERO), [])
	check("bad_mu", Restricted.tide_mps2(-4.0, body, F.ZERO), [])
	check("no_mass", Restricted.tide_mps2(0.0, body, body), F.ZERO)


func controls() -> void:
	var frames := Frames.vela()
	var home := frames.key("vela")
	var env := Frames.System.environment("vela")
	var r: float = env.radius_m + 150000.0
	var speed := sqrt(env.mu / r)
	for factor in [1.0, 1.15, sqrt(2.0), 1.7]:
		var tag := "control.%s" % str(factor)
		var seed := {"position_m": [0.0, r, 0.0], "velocity_mps": [0.6 * speed * factor, 0.0, -0.8 * speed * factor]}
		var state := seed.duplicate(true)
		var c := Coast.new()
		check(tag + ".read", c.read(seed.merged({"environment": env})), true)
		var times := [0.0, 0.125, 480.25, 1900.0, 9000000.125]
		var result := Restricted.compare(frames, home, [], 420.0, state, times, 0.001, 1e-6, 1e-5)
		check(tag + ".ok", result.ok, true)
		check(tag + ".input", state, seed)
		check(tag + ".readings", result.points.size(), times.size())
		check(tag + ".cost", result.evaluations, 0)
		for point in result.points:
			var native := c.at(point.time_s)
			var key := tag + "." + str(point.time_s)
			check(key + ".position", point.position_m, native.position_m)
			check(key + ".velocity", point.velocity_mps, native.velocity_mps)
			check(key + ".zero", point.separation_m == 0.0 and point.speed_difference_mps == 0.0, true)
			check(key + ".error", point.error_estimate_m == 0.0 and point.error_estimate_mps == 0.0, true)


func distant() -> void:
	var d := 2.0 ** 64
	var provider := func(_t): return {"position_m": [d, 0.0, 0.0], "velocity_mps": F.ZERO}
	var context := Frames.create("distant", 1, DATE, {"test": {"parent": "", "radius_m": 0.0, "mu": 0.0},
		"far": {"parent": "test", "radius_m": 1.0, "mu": d * d, "local": provider, "near_m": d,
			"far_m": d, "acceleration_mps2": 0.0, "uncertainty_m": 0.125}})
	var far := context.key("far")
	var state := {"position_m": [1.0, 0.0, 0.0], "velocity_mps": F.ZERO}
	var result := Restricted.compare(context, context.root(), [far], 0.0, state, [0.0, 0.5, 1.0], 1e-27, 1e-26, 1e-10)
	check("small.status", result.status, "ok")
	check("small.uncertainty", result.approaches.back().ephemeris_uncertainty_m, 0.125)
	check("small.body", result.get("perturber_keys", []), [far])
	for point in result.points:
		var t: float = point.time_s
		var tag := "small." + str(t)
		check(tag + ".rounded", point.position_m, point.two_body.position_m)
		check(tag + ".delta", d * point.delta_position_m[0], t * t, 1e-14)
		check(tag + ".speed", d * point.delta_velocity_mps[0], 2.0 * t, 1e-14)
	state.frame_key = context.root()
	var remote := Restricted.compare(context, far, [], 0.0, state, [0.0], 1e-6, 1e-6, 1e-6)
	check("small.initial", remote.points.front().position_m, state.position_m)
	check("small.initial_loss", remote.translation_error_m, 1.0)


func _initialize() -> void:
	force()
	controls()
	distant()
	finish()
