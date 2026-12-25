extends SceneTree

const Approach = preload("res://core/approach.gd")
const HZ := 120
var failures := 0
var count := 0


func _initialize() -> void:
	braking()
	lateral_flight()
	retreat()
	kilometre()
	boundaries()
	fixed_step()
	print("DONE ", count)
	quit(1 if failures else 0)


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "NAV-04.motion." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": tolerance}))


func fixture() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://fixtures/approach.json"))


func advance(state: Dictionary, ticks: int, controls: Dictionary) -> Dictionary:
	for i in ticks:
		state = Approach.step(state, controls)
	return state


func braking() -> void:
	# A 2 m/s tug under constant 0.1 m/s² braking stops after 20 s.
	var start := fixture()
	start.extra = {"tags": ["unmodified"]}
	var original := start.duplicate(true)
	var controls := {"axial_mps2": -0.1}
	var half := advance(start, 10 * HZ, controls)
	var stopped := advance(half, 10 * HZ, controls)
	check("half_range", half.range_m, 985.0, 1e-9)
	check("half_speed", half.closing_mps, 1.0, 1e-11)
	check("stop_distance", start.range_m - stopped.range_m, 20.0, 1e-9)
	check("stop_speed", stopped.closing_mps, 0.0, 1e-11)
	check("tick", stopped.tick, 2400)
	check("extensions", stopped.extra, start.extra)
	stopped.extra.tags[0] = "changed"
	stopped.lateral_m[0] = 9.0
	stopped.lateral_mps[0] = 7.0
	check("unchanged", start, original)
	check("coast", Approach.step(start, {}).range_m, 1000.0 - 2.0 / HZ, 1e-12)


func lateral_flight() -> void:
	var start := fixture()
	# Position (3, 0, 4), velocity (0.25, 0, -0.5). Range rate is -0.25.
	start.range_m = 5.0
	start.lateral_m = [3.0, 0.0]
	start.lateral_mps = [0.25, 0.0]
	start.closing_mps = 0.25
	var coast := advance(start, 2 * HZ, {})
	check("axial_reconstruction", coast.axial_m, 3.0, 1e-12)
	check("axial_velocity", coast.axial_mps, -0.5, 1e-12)
	check("euclidean_range", coast.range_m, sqrt(21.25), 1e-12)
	check("radial_closure", coast.closing_mps, 0.625 / sqrt(21.25), 1e-12)

	var thrust := {"axial_mps2": 1.0, "lateral_mps2": [0.3, -0.4]}
	var burn := advance(start, 2 * HZ, thrust)
	check("axial_limit", burn.axial_m, 2.8, 1e-12)
	check("right_limit", burn.lateral_m[0], 3.7, 1e-12)
	check("up_limit", burn.lateral_m[1], -0.2, 1e-12)
	check("right_speed", burn.lateral_mps[0], 0.45, 1e-12)
	check("up_speed", burn.lateral_mps[1], -0.2, 1e-12)
	check("attitude", burn.axis_error_deg, 0.0)
	check("invalid_input", Approach.step(start, {"axial_mps2": NAN, "lateral_mps2": [INF, -INF]}),
		Approach.step(start, {}))


func retreat() -> void:
	# 0.01 m from the plane at 0.1 m/s. Miss by 0.1 m laterally.
	var start := fixture()
	start.range_m = sqrt(0.0101)
	start.lateral_m = [0.1, 0.0]
	start.closing_mps = 0.001 / start.range_m
	var before := advance(start, 11, {})
	check("before_miss", before.missed, false)
	var passed := Approach.step(before, {})
	check("miss_at_plane", passed.missed, true)
	check("crossing_tick", passed.tick, 12)
	var behind := advance(passed, HZ, {})
	check("signed_distance", behind.axial_m, -0.1, 1e-12)
	check("velocity_not_reflected", behind.axial_mps, -0.1, 1e-12)
	check("receding", behind.closing_mps < 0, true)
	var recovery := {"axial_mps2": -0.1}
	var back := advance(behind, 3 * HZ, recovery)
	check("retreat_range", back.axial_m, 0.05, 1e-12)
	check("inhibit_recapture", back.missed, true)
	var clear := advance(back, HZ, recovery)
	check("clear_range", clear.axial_m, 0.3, 1e-12)
	check("retry", clear.missed, false)
	check("retry_tick", clear.tick, 612)


func kilometre() -> void:
	# Two branches from the same coast. Late braking passes the target,
	# reverses through the plane, stops 20 m clear, then approaches again.
	var coast := advance(fixture(), 58789, {})
	var brake := {"axial_mps2": -0.1}
	var close := {"axial_mps2": 0.1}
	var first := advance(coast, 19 * HZ, brake)
	check("kilometre.range", first.range_m, 7.0 / 30.0, 1e-8)
	check("kilometre.closure", first.closing_mps, 0.1, 1e-11)
	check("kilometre.clear", first.missed, false)

	var late := advance(coast, 1210, {})
	check("kilometre.last_safe", late.missed, false)
	var miss := Approach.step(late, {})
	check("kilometre.miss", miss.missed, true)
	check("kilometre.tick", miss.tick, 60000)
	var turn := advance(miss, 20 * HZ, brake)
	check("kilometre.behind", turn.axial_m, -20.0, 1e-8)
	var restored: Dictionary = JSON.parse_string(JSON.stringify(turn, "", true, true))
	var retreating := advance(restored, 20 * HZ, brake)
	var holding := advance(retreating, 20 * HZ, close)
	check("kilometre.hold", holding.axial_m, 20.0, 1e-8)
	check("kilometre.hold_speed", holding.closing_mps, 0.0, 1e-11)
	var inward := advance(holding, 14 * HZ, close)
	var aligned := advance(inward, 14 * HZ, brake)
	var retry := advance(aligned, 216, close)
	check("kilometre.retry_range", retry.range_m, 0.238, 1e-8)
	check("kilometre.retry_closure", retry.closing_mps, 0.18, 1e-11)
	check("kilometre.retry_clear", retry.missed, false)


func boundaries() -> void:
	var state := fixture()
	state.range_m = 0.0
	state.closing_mps = 0.0
	var center := Approach.step(state, {})
	check("degenerate_center", is_finite(center.closing_mps) and center.missed, true)
	state.range_m = 0.2
	state.lateral_m = [0.2, 0.0]
	var edge := Approach.step(state, {})
	check("degenerate_plane", is_finite(edge.axial_mps) and edge.missed, true)
	# Both endpoints are positive. Constant braking still crosses the plane mid-tick.
	state = fixture()
	state.range_m = 0.0000005
	state.closing_mps = 0.05 / HZ
	var swept := Approach.step(state, {"axial_mps2": -0.1})
	check("swept_plane", swept.axial_m > 0 and swept.missed, true)
	for lock in [false, true]:
		state = fixture()
		state.locked = lock
		state.dwell_ticks = 240 if lock else 239
		var expected := state.duplicate(true)
		expected.tick = 1
		check("joint_owns_motion.%s" % lock, Approach.step(state, {"axial_mps2": 0.1}), expected)


func fixed_step() -> void:
	# Compare the 120 Hz result with an independent 60 Hz trajectory and
	# with the same commands batched for different render rates.
	var reference := fixture()
	var x := 1000.0
	var v := 2.0
	for i in 600:
		var a := -0.1 if i < 300 else 0.05
		x -= v / 60.0 + a / (2.0 * 60.0 * 60.0)
		v += a / 60.0
		reference = advance(reference, 2, {"axial_mps2": a})
	check("reference_60hz.range", reference.range_m, x, 1e-9)
	check("reference_60hz.closure", reference.closing_mps, v, 1e-11)
	for fps in [30, 60, 144]:
		var state := fixture()
		for frame in range(1, fps * 10 + 1):
			var due := floori(float(frame * HZ) / fps)
			for _tick in range(floori(float((frame - 1) * HZ) / fps), due):
				var a := -0.1 if state.tick < 600 else 0.05
				state = Approach.step(state, {"axial_mps2": a})
		check("render_%d" % fps, state, reference)
