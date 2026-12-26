extends "res://tests/astrodynamics/restricted_binary.gd"
## Rejected states and missing ephemerides cannot return live or partial
## navigation. Different system editions may share physical constants.


func guarded(result: Dictionary, expected: String) -> bool:
	return not result.ok and result.status == expected and not result.reason.is_empty() \
		and result.cancelled == (expected == "cancelled") and not result.points and not result.approaches and not result.contact


func editions() -> void:
	var frames := binary()
	var next := binary(2)
	var primary := frames.key("a")
	var moon := frames.key("b")
	var other := next.key("b")
	var seed := exact(0.0, 0.0)
	var unknown := frames.key("b")
	unknown.body_id = "unavailable"
	check("editions.same_mass", frames.body(moon).mu, next.body(other).mu)
	check("editions.same_radius", frames.body(moon).radius_m, next.body(other).radius_m)
	var invalid := [
		[null, primary, [moon], seed], [frames, null, [moon], seed],
		[frames, next.key("a"), [moon], seed], [frames, primary, [moon, other], seed],
		[frames, primary, [moon, moon], seed], [frames, primary, [moon, primary], seed],
		[frames, primary, [unknown], seed], [frames, primary, ["b"], seed],
		[frames, primary, [moon], seed.merged({"frame_key": other})],
		[frames, primary, [moon], seed.merged({"position_m": [0.0, 0.0]}, true)],
		[frames, primary, [moon], seed.merged({"velocity_mps": [0.0, NAN, 0.0]}, true)]]
	for i in invalid.size():
		var args: Array = invalid[i]
		var item := Restricted.compare(args[0], args[1], args[2], 0.0, args[3], [0.0, 1.0], 1.0, 1.0, 1.0)
		check("guards.identity.%d" % i, guarded(item, "invalid"), true)
	var requests := [[0.0, [], 1.0, 1.0, 1.0], [INF, [0.0], 1.0, 1.0, 1.0],
		[0.0, [-1.0], 1.0, 1.0, 1.0], [0.0, [0.0, NAN], 1.0, 1.0, 1.0],
		[0.0, [0.0, "x"], 1.0, 1.0, 1.0], [0.0, [1.0, 1.0], 1.0, 1.0, 1.0],
		[0.0, [1.0, 0.0], 1.0, 1.0, 1.0], [0.0, [1.0], 0.0, 1.0, 1.0],
		[0.0, [1.0], 1.0, -0.5, 1.0], [0.0, [1.0], 1.0, 1.0, INF]]
	for i in requests.size():
		var args: Array = requests[i]
		var item := Restricted.compare(frames, primary, [moon], args[0], seed, args[1], args[2], args[3], args[4])
		check("guards.settings.%d" % i, guarded(item, "invalid"), true)
	var bad := Restricted.compare(frames, primary, [moon], 0.0, seed, [0.0], 1.0, 1.0, 1.0, func(_t): return false)
	check("guards.callback", guarded(bad, "invalid"), true)


func missing() -> void:
	var seed := {"position_m": [1000.0, 0.0, 0.0], "velocity_mps": [0.0, 2.0, 0.0]}
	var callbacks := [func(_t): return {},
		func(t): return seed if t < 0.25 else {"position_m": F.ZERO},
		func(_t): return {"position_m": F.ZERO, "velocity_mps": F.ZERO}]
	for i in callbacks.size():
		var data := {"root": {"parent": "", "mu": 0.0, "radius_m": 0.0},
			"moon": {"parent": "root", "radius_m": 0.0, "mu": 1.0, "local": callbacks[i]}}
		var frames := Frames.create("gap", 1, DATE, data)
		var observer := {"position_m": [10.0, 0.0, 0.0], "velocity_mps": F.ZERO}
		var result := Restricted.compare(frames, frames.root(), [frames.key("moon")], 0.0,
			observer, [0.0, 1.0], 1.0, 1.0, 1.0)
		check("guards.missing.%d" % i, guarded(result, "unavailable"), true)
	var point := Frames.create("point", 1, DATE, {"centre": {"parent": "", "mu": 1.0, "radius_m": 0.0}})
	var singular := Restricted.compare(point, point.root(), [], 0.0,
		{"position_m": F.ZERO, "velocity_mps": F.ZERO}, [0.0], 1.0, 1.0, 1.0)
	check("guards.singular", guarded(singular, "unavailable"), true)


func provider_boundaries() -> void:
	var probes := [0]
	var cancelled := func(): return probes[0] > 0
	var read := func(t: float):
		probes[0] += 1
		return {} if t > 0.0 else {"position_m": [0.0, 1000.0, 0.0], "velocity_mps": F.ZERO}
	var origin := func(_t): return {"position_m": F.ZERO, "velocity_mps": F.ZERO}
	var body := {"parent": "root", "radius_m": 1.0, "mu": 1.0, "local": read}
	var data := {"root": {"parent": "", "radius_m": 0.0, "mu": 0.0},
		"a": body, "b": body, "centre": body.merged({"local": origin}, true)}
	var context := Frames.create("local", 1, DATE, data)
	var seed := {"position_m": [50.0, 0.0, 0.0], "velocity_mps": F.ZERO}
	var interrupted := Restricted.compare(context, context.root(), [context.key("a"), context.key("b")],
		0.0, seed, [0.0, 1.0], 1.0, 1.0, 1.0, cancelled)
	check("provider.cancelled", guarded(interrupted, "cancelled"), true)
	check("provider.no_extra", probes[0], 1)
	var zero := Restricted.compare(context, context.root(), [context.key("centre")], 0.0, seed, [0.0], 1.0, 1.0, 1.0)
	check("provider.singular", guarded(zero, "unavailable"), true)
	seed.frame_key = context.key("a")
	var partial := Restricted.compare(context, context.root(), [], 0.0, seed, [0.0, 1.0], 1.0, 1.0, 1.0)
	check("provider.no_partial", guarded(partial, "unavailable"), true)


func isolation() -> void:
	var frames := binary()
	var other := binary(2)
	var seed := exact(0.0, 0.0)
	var times := [0.0, 0.25, 50.0, 8000.0]
	var before := seed.duplicate(true)
	var read := func(context: Frames.Context, cancel: Callable):
		var keys := [context.key("a"), context.key("b")]
		return Restricted.compare(context, context.root(), keys, 0.0, seed, times, 0.001, 1e-6, 1e-5, cancel)
	for phase in [1, 8, 64, 130]:
		var polls := [0]
		var stop := func():
			polls[0] += 1
			return polls[0] == phase
		var interrupted: Dictionary = read.call(frames, stop)
		check("guards.stop.%d" % phase, guarded(interrupted, "cancelled"), true)
		check("guards.prompt.%d" % phase, polls[0], phase)
	var first := Thread.new()
	var second := Thread.new()
	check("guards.first", first.start(read.bind(frames, Callable())), OK)
	check("guards.second", second.start(read.bind(other, Callable())), OK)
	var one: Dictionary = first.wait_to_finish()
	var two: Dictionary = second.wait_to_finish()
	check("guards.results", one.ok and two.ok, true)
	check("guards.keys", one.primary_key != two.primary_key, true)
	check("guards.same_motion", one.points == two.points, true)
	one.points.front().position_m[1] = -1.0
	one.points.front().two_body.velocity_mps[0] = 100.0
	one.approaches.front().body_key.body_id = "different"
	one.date_origin.epoch = "later"
	check("guards.detached", two == read.call(other, Callable()), true)
	check("guards.input", seed == before, true)
	check("guards.date", frames.date_origin, DATE)
	check("guards.timeline", times, [0.0, 0.25, 50.0, 8000.0])


func _initialize() -> void:
	editions()
	missing()
	provider_boundaries()
	isolation()
	finish()
