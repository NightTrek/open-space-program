extends "res://tests/astrodynamics/pass_report.gd"
## Worker observations share immutable inputs. A declined or interrupted
## request cannot leak a partial plot or a result from another worker.


func failed_report(item: Dictionary, expected: String) -> bool:
	return not item.ok and item.status == expected and not item.reason.is_empty() \
		and item.cancelled == (expected == "cancelled") and not item.points and not item.events \
		and not item.closest and not item.farthest and not item.extrema and not item.stationary and not item.unresolved


func unavailable() -> void:
	var ship := measured("flight", [0.0, 3.125, 8.0])
	var peer := measured("passes", [0.25, 0.5, 4.25, 8.0])
	var invalid := home.merged({"version": home.version + 1}, true)
	var broken := measured("passes", [0.0, 8.0])
	broken.legs[1].erase("coast")
	var cases := [
		Report.sample(frames, ship, invalid, home, peer, 0.25, 0.0, 8.0, DT, DX, 2),
		Report.sample(frames, ship, home, invalid, peer, 0.25, 0.0, 8.0, DT, DX, 2),
		Report.sample(frames, ship, home, home, peer, NAN, 0.0, 8.0, DT, DX, 2),
		Report.sample(frames, ship, home, home, peer, 0.25, 0.0, INF, DT, DX, 2),
		Report.sample(frames, ship, home, home, peer, 0.25, 1.0, 0.0, DT, DX, 2),
		Report.sample(frames, ship, home, home, peer, 0.25, 0.0, 8.0, 0.0, DX, 2),
		Report.sample(frames, ship, home, home, peer, 0.25, 0.0, 8.0, DT, -DX, 2),
		Report.sample(frames, ship, home, home, peer, 0.25, 0.0, 8.0, DT, DX, -1),
		Report.sample(frames, ship, home, home, peer, 0.25, 0.0, 8.0, DT, DX, 2, func(_t): return false)]
	for i in cases.size():
		check("guards.invalid.%d" % i, failed_report(cases[i], "invalid"), true)
	var missing := [Report.sample(frames, null, home, home, peer, 0.25, 0.0, 8.0, DT, DX, 2),
		Report.sample(frames, ship, home, home, Forecast.new(), 0.25, 0.0, 8.0, DT, DX, 2),
		Report.sample(frames, ship, moon, home, peer, 0.25, 0.0, 8.0, DT, DX, 2),
		Report.sample(frames, ship, home, moon, peer, 0.25, 0.0, 8.0, DT, DX, 2),
		Report.sample(frames, broken, home, home, peer, 0.25, 0.0, 8.0, DT, DX, 2)]
	for i in missing.size():
		check("guards.missing.%d" % i, failed_report(missing[i], "unavailable"), true)
	var late := Report.sample(frames, ship, home, home, peer, 20.0, 0.0, 8.0, DT, DX, 2)
	check("guards.disjoint", failed_report(late, "no_overlap"), true)
	var instant := Report.sample(frames, ship, home, home, peer, 8.0, 0.0, 8.0, DT, DX, 97)
	check("guards.instant", instant.points.size(), 1)
	check("guards.one_endpoint", instant.closest.tag, "endpoint")
	check("guards.zero", instant.closest.time_s, 8.0)
	check("guards.estimate", Report.sample(frames, ship, home, home, peer, 0.25, 0.0, 8.0, DT, 1e-15, 2).closest.tag, "estimate")
	var quiet := Report.sample(frames, ship, home, home, peer, 0.25, 0.0, 8.0, DT, 1e-15, 2)
	check("guards.no_claim", quiet.events.any(func(p): return p.verified_pass), false)


func detached() -> void:
	var ship := measured("flight", [0.0, 3.125, 8.0])
	var peer := measured("passes", [0.25, 0.5, 4.25, 8.0])
	var path := ship.at(3.125)
	var target := peer.at(1.0)
	var other := home.duplicate()
	var worker := func(): return Report.sample(frames, ship, home, other, peer, 0.25, 0.0, 8.0, DT, DX, 31)
	var a := Thread.new()
	var b := Thread.new()
	check("guards.thread_one", a.start(worker), OK)
	check("guards.thread_two", b.start(worker), OK)
	var one: Dictionary = a.wait_to_finish()
	var two: Dictionary = b.wait_to_finish()
	check("guards.consistent", one == two and one.ok, true)
	one.points.front().source_key.version = 32
	one.closest.position_m[0] = 100.0
	one.target_key.body_id = "another"
	check("guards.input_key", other, home)
	check("guards.input_ship", ship.at(3.125), path)
	check("guards.input_target", peer.at(1.0), target)
	check("guards.separate", two == worker.call(), true)
	for phase in [1, 5, 300]:
		var polls := [0]
		var cancel := func():
			polls[0] += 1
			return polls[0] == phase
		var stopped := Report.sample(frames, ship, home, home, peer, 0.25, 0.0, 8.0, DT, DX, 512, cancel)
		check("guards.cancelled.%d" % phase, failed_report(stopped, "cancelled"), true)
		check("guards.polls.%d" % phase, polls[0], phase)
	check("guards.reusable", worker.call() == two, true)


func late_epoch() -> void:
	var t := 9007199254740992.0
	var lag := 0.000125
	var rate := sqrt(System.BODIES.vela.mu / R ** 3)
	var local := {"position_m": [0.0, R, 0.0], "velocity_mps": [0.0, 0.0, -rate * R],
		"environment": System.environment("vela")}
	var a := Forecast.new()
	var b := Forecast.new()
	check("guards.first", a.build(local, t, 0.01), true)
	check("guards.second", b.build(local, t + lag, 0.01), true)
	var report := Report.sample(frames, a, home, home, b, lag, 0.0, 0.01, DT, DX, 5)
	check("guards.rounded", a.world_s, b.world_s)
	check("guards.precise_start", report.points.front().time_s, lag)
	check("guards.same_date", report.points.front().epoch_s, report.points.back().epoch_s)
	check("guards.distinct", report.points.size() >= 5, true)
	check("guards.vector", report.points.front().distance_m, 2.0 * R * sin(rate * lag * 0.5), 1e-8)
	check("guards.formation", not report.points.any(func(p): return p.verified_pass), true)


func _initialize() -> void:
	unavailable()
	detached()
	late_epoch()
	print("DONE ", count)
	quit(1 if failed else 0)
