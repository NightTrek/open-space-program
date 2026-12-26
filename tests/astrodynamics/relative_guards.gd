extends "res://tests/astrodynamics/relative_frames.gd"
## Invalid and interrupted searches expose no stale ranges. An influence
## sphere is unnecessary for observing a bounded moving origin.


func guards() -> void:
	var frames := Frames.create("relative", 12, DATE, definition())
	var other := Frames.create("relative", 13, DATE, definition())
	var map := Motion.new(frames, PERI_S)
	var stale := Motion.new(other, PERI_S)
	var future := Motion.new(frames, PERI_S + 1.0)
	var host := map.body(frames.root())
	var child := map.body(frames.key("companion"))
	var fixed := func(_epoch, _t): return {"position_m": F.ZERO, "velocity_mps": F.ZERO}
	check("relative.bad_key", map.body(other.root()) == null, true)
	check("relative.no_key", map.body(frames.body(frames.root())) == null, true)
	check("relative.date_mismatch", map.read(host, future.body(frames.root()), 0.0), {})
	check("relative.edition_mismatch", map.read(host, stale.body(other.root()), 0.0), {})
	check("relative.null", map.read(null, child, 0.0), {})
	check("relative.nonfinite", map.read(host, child, INF), {})
	check("relative.bad_source", map.vessel(other.root(), 0.0, 1.0, fixed, 0.0) == null, true)
	check("relative.bad_domain", map.vessel(frames.root(), 2.0, 1.0, fixed, 0.0) == null, true)
	check("relative.bad_acceleration", map.vessel(frames.root(), 0.0, 1.0, fixed, -1.0) == null, true)
	check("relative.bad_uncertainty", map.vessel(frames.root(), 0.0, 1.0, fixed, 0.0, NAN) == null, true)
	check("relative.bad_callback", map.vessel(frames.root(), 0.0, 1.0, moon, 0.0) == null, true)
	var vessel := map.vessel(frames.root(), 2.0, 3.0, fixed, 0.0, 0.25)
	check("relative.uncertainty", map.read(vessel, child, 2.0).uncertainty_m >= 0.25, true)
	var instant := map.extrema(vessel, child, 1.0, 2.0, STEP_S, STEP_M)
	check("relative.single", instant.closest.time_s, 2.0)
	check("relative.single_interior", instant.closest.interior, false)
	check("relative.single_events", instant.extrema, [])
	var errors := [map.extrema(vessel, child, 0.0, 1.0, STEP_S, STEP_M),
		map.extrema(vessel, host, 3.0, 2.0, STEP_S, STEP_M), map.extrema(host, child, 0.0, INF, STEP_S, STEP_M),
		map.extrema(host, child, 0.0, 2.0, 0.0, STEP_M), map.extrema(host, child, 0.0, 2.0, STEP_S, NAN),
		map.extrema(host, stale.body(other.root()), 0.0, 2.0, STEP_S, STEP_M)]
	var bad := func(_epoch, t): return {} if t > 1.0 else {"position_m": F.ZERO, "velocity_mps": F.ZERO}
	var missing := map.vessel(frames.root(), 0.0, 3.0, bad, 1.0)
	errors.append(map.extrema(missing, child, 0.0, 3.0, STEP_S, STEP_M))
	var rejected := []
	for i in errors.size():
		var item: Dictionary = errors[i]
		if item.ok or item.cancelled or not item.reason or item.closest or item.farthest or item.extrema:
			rejected.append(i)
	check("relative.clean_errors", rejected, [])
	var polls := [0]
	var stop := func():
		polls[0] += 1
		return polls[0] >= 5
	var interrupted := map.extrema(host, child, 0.0, 50000.0, STEP_S, STEP_M, stop)
	check("relative.cancelled", interrupted.cancelled and not interrupted.ok, true)
	check("relative.cancelled_count", polls[0], 5)
	check("relative.cancelled_empty", not interrupted.closest and not interrupted.farthest and not interrupted.extrema, true)


func partial() -> void:
	var data := definition()
	data.companion.erase("sphere_m")
	var frames := Frames.create("partial", 1, DATE, data)
	var map := Motion.new(frames, PERI_S - LEAD)
	var host := map.body(frames.root())
	var moon_key := frames.key("companion")
	var peer := map.body(moon_key)
	check("relative.no_encounter", frames.track(moon_key) == null and frames.inside_m(frames.root()) == 0.0, true)
	var result := map.extrema(host, peer, 0.0, 2.0 * LEAD, STEP_S, STEP_M)
	check("relative.no_sphere", result.ok, true)
	check("relative.bounded", result.closest.get("time_s"), LEAD, 1e-8)
	data.companion.erase("fourth_mps4")
	data.companion.sphere_m = RADIUS
	var basic := Frames.create("acceleration", 1, DATE, data)
	var fallback := Motion.new(basic, PERI_S - LEAD)
	var near := fallback.closest(fallback.body(basic.root()), fallback.body(basic.key("companion")),
		0.0, 2.0 * LEAD, STEP_S, STEP_M)
	check("relative.acceleration_only", near.time_s, LEAD, 1e-8)
	data.companion.fourth_mps4 = -1.0
	check("relative.invalid_fourth", Frames.create("bad", 1, DATE, data).ok, false)
	data.companion.erase("fourth_mps4")
	data.companion.erase("acceleration_mps2")
	var missing := Frames.create("unbounded", 1, DATE, data)
	var local := Motion.new(missing, PERI_S - LEAD)
	var primary := local.body(missing.root())
	var key := missing.key("companion")
	var target := local.body(key)
	check("relative.unbounded_read", local.read(primary, target, LEAD).distance_m, NEAR, 1e-8)
	check("relative.unbounded", local.extrema(primary, target, 0.0, 2.0 * LEAD, STEP_S, STEP_M).ok, false)
	var callback := func(_epoch, t): return {"position_m": [t - 1.0, 5.0, 0.0], "velocity_mps": [1.0, 0.0, 0.0]}
	var close := local.vessel(key, 0.0, 2.0, callback, 0.0)
	check("relative.cancel_trunk", local.closest(target, close, 0.0, 2.0, STEP_S, STEP_M).time_s, 1.0)


func level() -> void:
	var frames := Frames.vela()
	var map := Motion.new(frames, 0.0)
	var home := frames.key("vela")
	# Flat minimum on [1,2], with an exact Hermite square on either side.
	var ticks := []
	for i in 4:
		var x := float(i - 1) if i < 2 else float(i - 2)
		ticks.append({"primary": "vela", "position_m": [0.0, 1.81e6 + x * x, 0.0],
			"velocity_mps": [0.0, 2.0 * x, 0.0], "epoch_s": float(i)})
	var firing := Motion.Forecast.Firing.new()
	check("relative.record", firing.record(ticks, "vela", System.environment("vela")), true)
	var peer := map.coast(home, firing, 0.0, 3.0)
	var result := map.extrema(map.body(home), peer, 0.0, 3.0, STEP_S, STEP_M)
	check("relative.plateau_time", result.closest.time_s, 1.0)
	check("relative.plateau_until", result.closest.get("stationary_until_s"), 2.0)
	check("relative.plateau_no_isolated", result.extrema.is_empty(), true)
	check("relative.plateau_class", result.closest.interior, false)
	check("relative.plateau_distance", result.closest.distance_m, 1.81e6)


func _initialize() -> void:
	orient()
	guards()
	partial()
	level()
	print("DONE ", count)
	quit(1 if failed else 0)
