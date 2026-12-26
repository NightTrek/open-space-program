extends "res://tests/astrodynamics/pass_report.gd"
## Closed-form reference times on a sparse chart spanning three laps.
const LEAD := 17.125


func circular(speed: float, shift: float, duration: float) -> Forecast:
	var arc := Forecast.Patch.arc([0.0, R, 0.0], [0.0, 0.0, speed], "vela", CLOCK + shift)
	var seed := arc.at(-shift)
	seed.environment = System.environment("vela")
	var path := Forecast.new()
	assert(path.build(seed, CLOCK, duration))
	return path


func periodic() -> void:
	var rate := sqrt(System.BODIES.vela.mu / R ** 3)
	var period := TAU / rate
	var ship := circular(-rate * R, LEAD, 3.0 * period)
	var other := circular(rate * R, LEAD, 3.0 * period)
	var report := Report.sample(frames, ship, home, home, other, 0.0, 0.0, ship.end_s, DT, DX, 2)
	check("report.complete", report.ok and not report.clipped, true)
	check("report.repeat_turns", report.extrema.size(), 12)
	check("report.repeat_count", report.points.filter(func(p): return p.verified_pass).size(), 6)
	for i in mini(12, report.extrema.size()):
		var event: Dictionary = report.extrema[i]
		var tag := "report.repeat.%d" % i
		check(tag + ".time", event.time_s, LEAD + i * period * 0.25, 1e-8)
		check(tag + ".distance", event.distance_m, 2.0 * R if i % 2 else 0.0, DX)
		check(tag + ".pass", event.verified_pass, i % 2 == 0)


func apsides() -> void:
	var e := 1e-8
	var period := TAU * sqrt((R / (1.0 - e)) ** 3 / System.BODIES.vela.mu)
	var speed := sqrt((1.0 + e) * System.BODIES.vela.mu / R)
	var ship := circular(-speed, LEAD, 3.0 * period)
	var report := Report.sample(frames, ship, home, home, null, 0.0, 0.0, ship.end_s, 1.0, 1.0, 2)
	check("report.apsides", report.extrema.size(), 6)
	check("report.analytic", report.unresolved.is_empty(), true)
	check("report.apsis_passes", report.points.filter(func(p): return p.verified_pass).size(), 3)
	for i in mini(6, report.extrema.size()):
		var event: Dictionary = report.extrema[i]
		var tag := "report.apsis.%d" % i
		check(tag + ".time", event.time_s, LEAD + i * period * 0.5, 1e-5)
		check(tag + ".radius", event.distance_m, R * (1.0 + e) / (1.0 - e) if i % 2 else R, 1e-6)


func at_apsis() -> void:
	var speed := sqrt(System.BODIES.vela.mu * 1.1 / R)
	var natural := circular(-speed, LEAD, 40.0)
	var state := natural.at(0.0)
	state.environment = System.environment("vela")
	state.elapsed_s = 0.0
	var t: float = natural.legs[0].coast.events.PE.time_s
	for impulse in [0.0, 10.0, -10.0]:
		var tag := "report.exact.%s" % str(impulse)
		var chart := Forecast.new()
		var node := {"epoch_s": t, "forward_mps": 0.0, "outward_mps": impulse, "normal_mps": 0.0}
		check(tag + ".built", chart.build(state, CLOCK, 40.0, [node]), true)
		var result := Report.sample(frames, chart, home, home, null, 0.0, 0.0, 40.0, DT, DX, 2)
		var event: Dictionary = result.points.filter(func(p): return not p.boundaries.is_empty()).front()
		check(tag + ".instant", event.time_s, t)
		check(tag + ".turn", event.verified_pass, impulse >= 0.0)
		check(tag + ".count", result.extrema.size(), 1)
		check(tag + ".departure", event.closure_mps, -impulse, 1e-8)
		check(tag + ".later", result.closest.time_s > t, impulse < 0.0)


func _initialize() -> void:
	periodic()
	apsides()
	at_apsis()
	print("DONE ", count)
	quit(1 if failed else 0)
