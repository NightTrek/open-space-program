extends SceneTree
## The time of a physical pass must be independent of tessellation and
## visual frame. Use known extrema that lie strictly between plotted points.
const Relative = preload("res://core/astrodynamics/relative.gd")
const Forecast = Relative.Forecast
const Patch = Forecast.Patch
const F = Relative.F
const MU := 2.4e13
const R := 1.8e6
const T := 117.12
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "PASS." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func orbit(r: float, v: Array, duration: float, clock := 0.0) -> Forecast:
	var pass_by := Patch.arc([0.0, r, 0.0], v, "vela", T)
	var state := pass_by.at(clock - T)
	state.environment = {}
	var path := Forecast.new()
	path.build(state, clock, duration)
	return path


func sweeps() -> void:
	var duration := TAU * sqrt(R ** 3 / MU)
	var path := orbit(R, [0.0, 0.0, -sqrt(MU / R)], duration)
	# At T the active flight lies at the second craft's periapsis azimuth.
	# Its altitude is 17 metres lower. The radius difference is a lower
	# bound on separation, so no other pass can be closer.
	for i in 5:
		var e: float = [0.0, 0.05, 0.45, 1.0, 1.25][i]
		var r := R + 17.0
		var speed := sqrt((1.0 + e) * MU / r)
		var tilt := 0.0 if i == 0 else 0.3
		var peer := orbit(r, [speed * sin(tilt), 0.0, speed * cos(tilt)], duration, 0.003)
		for steps in [1, 2, 3, 72]:
			var curves := path.paths(steps, "star" if steps == 2 else "vela")
			var seen := Relative.closest(path, peer, curves)
			var id := "sweep%d.%d" % [i, steps]
			check(id + ".time", seen.get("time_s"), T, 1e-8)
			check(id + ".distance", seen.get("distance_m"), 17.0, 1e-6)
			check(id + ".inside", seen.get("interior"), true)


func late_window() -> void:
	# Common time lies in a selected later revolution, not in the first
	# one. Opposing circular passes repeat twice per local period.
	var period := TAU * sqrt(R ** 3 / MU)
	var speed := sqrt(MU / R)
	var length := 12.0 * period
	var path := orbit(R, [0.0, 0.0, -speed], length)
	var peer := orbit(R, [0.0, 0.0, speed], length)
	var local := Relative.closest(path, peer, path.paths(1, "vela", 8.3 * period))
	check("lap.epoch", local.get("time_s"), T + 8.0 * period, 1e-8)
	check("lap.distance", local.get("distance_m"), 0.0, 1e-6)
	var all := Relative.closest(path, peer, path.paths(1, "star", 8.3 * period, true))
	check("all.epoch", all.get("time_s"), T, 1e-8)
	check("all.distance", all.get("distance_m"), 0.0, 1e-6)


func shared_ellipse() -> void:
	# Two vehicles pass periapsis a tenth of a millisecond apart.
	# They are closest when symmetrically placed about apoapsis.
	var offset := 0.0001
	for e in [0.05, 0.001, 0.00001]:
		var speed := sqrt((1.0 + e) * MU / R)
		var period := TAU * sqrt((R / (1.0 - e)) ** 3 / MU)
		var path := orbit(R, [0.0, 0.0, -speed], period)
		var state := path.at(offset)
		state.environment = {}
		var peer := Forecast.new()
		peer.build(state, 0.0, period)
		var seen := Relative.closest(path, peer, path.paths(11))
		var id := "symmetric." + str(e)
		check(id + ".time", seen.get("time_s"), T + period * 0.5 - offset * 0.5, 1e-5)
		check(id + ".distance", seen.get("distance_m"), speed * offset * (1.0 - e) / (1.0 + e), 1e-6)
		check(id + ".inside", seen.get("interior"), true)


func segmented() -> void:
	var duration := TAU * sqrt(R ** 3 / MU)
	var path := orbit(R, [0.0, 0.0, -sqrt(MU / R)], duration)
	var r := R + 17.0
	var peer := orbit(r, [0.0, 0.0, sqrt(1.05 * MU / r)], duration)
	var state := peer.at(0.0)
	state.environment = {}
	var burn := {"epoch_s": 500.0, "forward_mps": 0.0, "outward_mps": 0.25, "normal_mps": 0.0}
	check("peer.burn", peer.build(state, 0.0, duration, [burn]), true)
	var result := Relative.closest(path, peer, path.paths(1))
	check("peer.time", result.get("time_s"), T, 1e-8)
	check("peer.distance", result.get("distance_m"), 17.0, 1e-6)
	check("peer.interior", result.get("interior"), true)


func ephemeris() -> void:
	var rate := sqrt(MU / R ** 3)
	var local := orbit(R, [0.0, 0.0, -rate * R], TAU / rate)
	var synodic := rate - sqrt(MU / 6.8e6 ** 3)
	var time := (1.5 + rate * T) / synodic
	var pass_by := Relative.closest(local, "skein", local.paths(1))
	check("lunar.time", pass_by.get("time_s"), time, 1e-8)
	check("lunar.distance", pass_by.get("distance_m"), 6.8e6 - R, 1e-6)
	check("lunar.interior", pass_by.get("interior"), true)
	# A polar escape is carried away from the equatorial planet.
	# Its closest approach at departure is an endpoint, not a flyby.
	var path := Forecast.new()
	var state := {"position_m": [0.0, 1.5e10, 0.0], "velocity_mps": [-sqrt(3.2e18 / 1.5e10), 0.0, 0.0],
		"environment": Relative.System.environment("star")}
	path.build(state, 0.0, 1e13)
	var escape := Relative.closest(path, "vela", path.paths(1))
	check("escape.time", escape.get("time_s"), 0.0)
	check("escape.distance", escape.get("distance_m"), 5.0e9, 1e-5)
	check("escape.interior", escape.get("interior"), false)


func satellite(body: String, p: Array, v: Array, clock: float, seconds: float, delay := T) -> Forecast:
	var pass_by := Patch.arc(p, v, body, clock + delay)
	var state := pass_by.at(-delay)
	state.environment = Relative.System.environment(body)
	var path := Forecast.new()
	path.build(state, clock, seconds)
	return path


func different_primaries() -> void:
	# At T each radius lies on the same line. The stellar or lunar
	# centre distance minus the two local radii is a global lower bound.
	var epoch := (TAU - 1.5) / Relative.System.rate("skein")
	var outer := 5.0e6
	var inner := 380000.0
	var period := TAU * sqrt(outer ** 3 / MU)
	var outside := satellite("vela", [0.0, outer, 0.0], [0.0, 0.0, sqrt(MU / outer)], epoch - T, period)
	var inside := satellite("skein", [0.0, -inner, 0.0], [0.0, 0.0, sqrt(1.35e11 / inner)], epoch - T, period)
	for path in [outside, inside]:
		var other := inside if path == outside else outside
		var seen := Relative.closest(path, other, path.paths(1, "star", 0.0, true))
		var id: String = "frames." + path.primary
		check(id + ".time", seen.get("time_s"), T, 1e-6)
		check(id + ".distance", seen.get("distance_m"), 6.8e6 - inner - outer, 1e-6)
		check(id + ".inside", seen.get("interior"), true)
	var rate := Relative.System.rate("vela") - Relative.System.rate("orra")
	epoch = 0.76 / rate
	var axis := F.scale(Relative.System.local("vela", epoch).position_m, 1.0 / 2.0e10)
	var speed := F.scale(F.cross([-1.0, 0.0, 0.0], axis), sqrt(MU / R))
	var local := satellite("vela", F.scale(axis, R), speed, epoch - T, TAU * sqrt(R ** 3 / MU))
	var pass_by := Relative.closest(local, "orra", local.paths(1))
	check("sibling.time", pass_by.get("time_s"), T, 1e-5)
	check("sibling.distance", pass_by.get("distance_m"), 5e9 - R, 1e-5)
	check("sibling.inside", pass_by.get("interior"), true)


func many_cycles() -> void:
	var delay := 732121.125
	var epoch := 2.0e6
	var near := 380000.0
	var axis := F.scale(Relative.System.local("skein", epoch).position_m, 1.0 / 6.8e6)
	var west := F.cross([1.0, 0.0, 0.0], axis)
	var outside := satellite("vela", F.scale(axis, R), F.scale(west, sqrt(MU / R)), epoch - delay, 1.1e6, delay)
	var inside := satellite("skein", F.scale(axis, -near), F.scale(west, sqrt(1.35e11 / near)), epoch - delay, 1.1e6, delay)
	for path in [outside, inside]:
		var other := inside if path == outside else outside
		var seen := Relative.closest(path, other, path.paths(1, "star", 0.0, true))
		var id: String = "many." + path.primary
		check(id + ".time", seen.get("time_s"), delay, 1e-6)
		check(id + ".distance", seen.get("distance_m"), 6.8e6 - near - R, 1e-6)
		check(id + ".inside", seen.get("interior"), true)
	# The inclined parking orbit reaches apoapsis precisely at the
	# planetary conjunction. Its nominal circle would not have that
	# radius. The reported minimum must still use the real ellipse.
	epoch = 0.76 / (Relative.System.rate("vela") - Relative.System.rate("orra"))
	delay = 5e6
	axis = F.scale(Relative.System.local("vela", epoch).position_m, 1.0 / 2.0e10)
	var east := F.cross([-1.0, 0.0, 0.0], axis)
	var direction := F.add(F.scale(east, cos(0.0001)), [sin(0.0001), 0.0, 0.0])
	var velocity := F.scale(direction, sqrt((1.0 - 0.00001) * MU / R))
	var eccentric := satellite("vela", F.scale(axis, R), velocity, epoch - delay, 1e7, delay)
	var result := Relative.closest(eccentric, "orra", eccentric.paths(1, "star", 0.0, true))
	check("many.ellipse", eccentric.legs.front().coast.kind, "Ellipse")
	check("many.planet_time", result.get("time_s"), delay, 1e-5)
	check("many.planet_range", result.get("distance_m"), 5e9 - R, 1e-5)
	check("many.planet_inside", result.get("interior"), true)


func inclined_turns() -> void:
	# Two circles at unequal rates meet at the common node. The
	# minimum cannot be smaller than the difference of the radii.
	var delay := 3562750.0
	var span := 5e6
	var r := R + 23000.0
	var own := satellite("vela", [0.0, R, 0.0], [0.0, 0.0, -sqrt(MU / R)], 500.0, span, delay)
	for i in 2:
		var lag := 0.003
		var tilt := 0.273 if i == 0 else PI - 0.273
		var v := F.scale([sin(tilt), 0.0, -cos(tilt)], sqrt(MU / r))
		var peer := satellite("vela", [0.0, r, 0.0], v, 500.0 + lag, span, delay - lag)
		var a := Relative._motion(own.legs.front())
		var b := Relative._motion(peer.legs.front())
		var windows := Relative.Phase.new()
		var reduced := windows.prepare(a, b, own.world_s, peer.world_s - own.world_s, lag, span)
		var id := "tilted." + str(i)
		check(id + ".reduced", reduced, true)
		if not reduced:
			continue
		var region := windows.next()
		var retained := false
		var examined := 0
		while region:
			examined += 1
			retained = retained or (region[0] <= delay and delay <= region[1])
			region = windows.next()
		check(id + ".retains_pass", retained, true)
		check(id + ".two_ends_one_complete", examined, 3)
		var closest := Relative.closest(own, peer, own.paths(1, "star", 0.0, true))
		check(id + ".time", closest.get("time_s"), delay, 1e-6)
		check(id + ".distance", closest.get("distance_m"), r - R, 1e-6)
		check(id + ".inside", closest.get("interior"), true)


func phases() -> void:
	# Exhaust every alignment for the short controls, including backward
	# motion, exact resonances and alignments on a wrap boundary.
	var error := 0.0
	for i in 128:
		var step := sin(0.237 * i) if i % 2 else (i - 64.0) / 80.0
		var offset := 0.75 * cos(i * 0.89) - 0.1
		var turns := 11 + (i * 37) % 233
		var best := INF
		for j in turns:
			var phase := offset + step * j
			best = minf(best, absf(phase - roundf(phase)))
		var chosen := offset + step * Relative.Phase.nearest(step, offset, turns)
		error = maxf(error, absf(chosen - roundf(chosen)) - best)
	check("phase.exhaustive", error, 0.0, 1e-12)
	check("phase.wrap", Relative.Phase.nearest(0.1, -0.3, 9.0), 3.0)
	check("phase.tie", Relative.Phase.nearest(0.25, 0.125, 31.0), 0.0)
	check("phase.reverse", Relative.Phase.nearest(-0.5, 0.5, 21.0), 1.0)
	# Subtracting or rounding each turn separately would hide this
	# slow secular drift. Its accumulated phase is readily measurable.
	var slow := 2.0 ** -48
	var index := 2.0 ** 29
	check("phase.slow", Relative.Phase.nearest(slow, -index * slow, 2.0 * index), index)
	check("phase.slow_reverse", Relative.Phase.nearest(-slow, index * slow, 2.0 * index), index)
	check("phase.half", Relative.Phase.nearest(0.5 - slow, index * slow, 2.0 * index), index)


func _initialize() -> void:
	sweeps()
	late_window()
	shared_ellipse()
	segmented()
	ephemeris()
	different_primaries()
	many_cycles()
	inclined_turns()
	phases()
	print("DONE ", count)
	quit(1 if failed else 0)
