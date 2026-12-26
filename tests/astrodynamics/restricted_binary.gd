extends "res://tests/astrodynamics/restricted_coast.gd"
## Equal masses make the acceleration of their barycentre zero. The
## triangular Lagrange point rotates rigidly in this inclined plane.
const DISTANCE := 8388608.0
const MASS := 1099511627776.0
const RATE := 1.0 / 16384.0
const PERIOD := TAU / RATE
const X := [0.6, 0.8, 0.0]
const Y := [-0.64, 0.48, 0.6]


func pose(epoch: float, dt: float, amplitude: float, lead: float) -> Dictionary:
	var angle := RATE * (fmod(epoch, PERIOD) + fmod(dt, PERIOD)) + lead
	var x := amplitude * cos(angle)
	var y := amplitude * sin(angle)
	return {"position_m": F.add(F.scale(X, x), Y, y),
		"velocity_mps": F.add(F.scale(X, -RATE * y), Y, RATE * x)}


func binary(edition := 1) -> Frames.Context:
	var data := {"barycentre": {"parent": "", "radius_m": 0.0, "mu": 0.0}}
	for name in ["a", "b"]:
		var size := DISTANCE * (-0.5 if name == "a" else 0.5)
		var read := func(epoch: float, dt: float): return pose(epoch, dt, size, 0.0)
		var radius := absf(size)
		data[name] = {"parent": "barycentre", "radius_m": 120000.0, "mu": MASS,
			"near_m": radius, "far_m": radius, "acceleration_mps2": radius * RATE * RATE,
			"uncertainty_m": 0.0, "split_local": read}
	return Frames.create("binary", edition, DATE, data)


func exact(epoch: float, dt: float) -> Dictionary:
	return pose(epoch, dt, DISTANCE * sqrt(3.0) * 0.5, 0.5 * PI)


func solve(frames: Frames.Context, epoch: float, times: Array, mode: String, dx: float) -> Dictionary:
	var a := frames.key("a")
	var b := frames.key("b")
	var keys := [b, a] if mode == "inertial" else [b]
	var centre := frames.root() if mode == "inertial" else a
	var seed := exact(epoch, 0.0)
	seed.frame_key = frames.root()
	if mode == "local":
		seed = frames.convert(seed.position_m, seed.velocity_mps, frames.root(), a, epoch)
	return Restricted.compare(frames, centre, keys, epoch, seed, times, dx, dx * RATE, 1e-6)


func errors(result: Dictionary) -> Array:
	var dx := 0.0
	var dv := 0.0
	for point in result.points:
		var expected := exact(result.origin_s, point.time_s)
		dx = maxf(dx, F.norm(F.add(point.position_m, expected.position_m, -1.0)))
		dv = maxf(dv, F.norm(F.add(point.velocity_mps, expected.velocity_mps, -1.0)))
	return [dx, dv]


func convergence() -> void:
	var frames := binary()
	var times := [0.0, 0.125, 1024.5, 2345.67, 12345.0, PERIOD * 0.5]
	var epoch := 5123.0
	for mode in ["inertial", "translated"]:
		var prior := [INF, INF]
		var count_before := 0
		for dx in [0.1, 0.001, 0.00001]:
			var result := solve(frames, epoch, times, mode, dx)
			var tag: String = mode + "." + str(dx)
			check(tag + ".status", result.status, "ok")
			if not result.ok:
				continue
			var measured := errors(result)
			check(tag + ".samples", result.points.size(), times.size())
			check(tag + ".bounded", result.bounded_motion, true)
			check(tag + ".edition", result.frame_key, frames.root())
			check(tag + ".time", result.last_s, times.back())
			check(tag + ".position", measured[0], 0.0, dx)
			check(tag + ".velocity", measured[1], 0.0, dx * RATE)
			check(tag + ".local", result.max_local_m <= dx and result.max_local_mps <= dx * RATE, true)
			check(tag + ".position_gain", measured[0] < prior[0] * 0.02, true)
			check(tag + ".velocity_gain", measured[1] < prior[1] * 0.02, true)
			check(tag + ".mesh", result.steps > count_before and result.rejected > 0, true)
			check(tag + ".cost", result.evaluations, (result.steps + result.rejected) * 21)
			check(tag + ".global_x", result.max_estimate_m / measured[0], 1.0, 0.4)
			check(tag + ".global_v", result.max_estimate_mps / measured[1], 1.0, 0.4)
			check(tag + ".detached", result.estimated_within_tolerance, true)
			prior = measured
			count_before = result.steps


func simultaneous() -> void:
	var frames := binary()
	var a := frames.key("a")
	var b := frames.key("b")
	var epoch := 9007199254740992.0
	var times := [0.0, 0.000125, 0.003, 234.5, 6023.5, 20000.0]
	var direct := solve(frames, epoch, times, "inertial", 1e-5)
	var local := solve(frames, epoch, times, "local", 1e-5)
	var translated := solve(frames, epoch, times, "translated", 1e-5)
	for result in [direct, local, translated]:
		check("split.valid." + str(result.primary_key.body_id) + str(result.frame_key.body_id), result.ok, true)
	check("split.clock", translated.points[0].epoch_s, translated.points[1].epoch_s)
	check("split.dt", translated.points[1].time_s, 0.000125)
	var dx := 0.0
	var dv := 0.0
	var frame_error := 0.0
	var bias := 0.0
	for i in times.size():
		var p: Dictionary = direct.points[i]
		var q: Dictionary = translated.points[i]
		var y: Dictionary = local.points[i]
		var projected := frames.convert(y.position_m, y.velocity_mps, a, frames.root(), epoch, times[i])
		dx = maxf(dx, F.norm(F.add(p.position_m, q.position_m, -1.0)))
		dv = maxf(dv, F.norm(F.add(p.velocity_mps, q.velocity_mps, -1.0)))
		frame_error = maxf(frame_error, F.norm(F.add(q.position_m, projected.position_m, -1.0)))
		bias = maxf(bias, F.norm(F.add(q.velocity_mps, projected.velocity_mps, -1.0)))
		check("split.same_delta.%d" % i, y.delta_position_m, q.delta_position_m)
		check("split.same_velocity.%d" % i, y.delta_velocity_mps, q.delta_velocity_mps)
	check("split.direct_position", dx, 0.0, 1e-5)
	check("split.direct_velocity", dv, 0.0, 1e-9)
	check("split.translate_position", frame_error, 0.0, 5e-9)
	check("split.translate_velocity", bias, 0.0, 1e-12)
	check("split.moved", F.norm(F.add(direct.points[1].position_m, direct.points[0].position_m, -1.0)),
		sqrt(3.0) * DISTANCE * sin(0.5 * RATE * times[1]), 1e-8)
	var seed := exact(epoch, 0.0)
	var reordered := Restricted.compare(frames, frames.root(), [a, b], epoch, seed, times, 1e-5, 1e-5 * RATE, 1e-6)
	check("split.deterministic", reordered == direct, true)
	var sparse := solve(frames, epoch, [times.back()], "translated", 1e-5)
	check("split.sampling", sparse.points.back() == translated.points.back(), true)
	check("split.cost", sparse.evaluations, translated.evaluations)
	check("split.approaches", sparse.approaches == translated.approaches, true)


func instability() -> void:
	# The triangular solution with equal masses is unstable. Local
	# truncation errors grow and the two meshes reveal that growth.
	var data := solve(binary(), 0.0, [0.0, PERIOD * 2.0], "translated", 0.001)
	check("unstable.complete", data.ok, true)
	check("unstable.local", data.max_local_m < 0.001, true)
	var actual := errors(data)
	check("unstable.amplified", actual[0] > 0.01, true)
	check("unstable.warning", data.estimated_within_tolerance, false)
	check("unstable.estimate", data.max_estimate_m / actual[0], 1.0, 0.1)
	check("unstable.mesh", data.points.back().mesh_difference_m, data.points.back().error_estimate_m * 31.0, 1e-14)


func _initialize() -> void:
	convergence()
	simultaneous()
	instability()
	finish()
