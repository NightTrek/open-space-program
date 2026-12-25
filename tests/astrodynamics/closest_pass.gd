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


func _initialize() -> void:
	sweeps()
	late_window()
	shared_ellipse()
	segmented()
	ephemeris()
	print("DONE ", count)
	quit(1 if failed else 0)
