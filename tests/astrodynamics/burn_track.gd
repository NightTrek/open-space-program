extends "res://tests/encounter_flight.gd"
## A finite burn desk and a geometric chart must not draw a line from one
## world's origin to another. Times are local to the active launch.


func _initialize() -> void:
	var seed := _lunar_seed(450.0, 50000.0)
	var line := _start(seed.position_m, seed.velocity_mps, seed.epoch)
	var duration := 650.0
	var craft = line.active()
	var path := Forecast.new()
	check("track.forecast", path.build(craft.state, line.clock_s, duration), true)
	var point := path.at(duration, "vela")
	var initial := line.snapshot()
	var guide := line.burns()
	var estimate := guide.estimate(craft, duration, 13)
	var actual := guide.preview(craft, duration, 13)
	check("track.pristine", line.snapshot() == initial, true)
	for item in [["draft", estimate], ["rehearsal", actual]]:
		var trace: Dictionary = item[1]
		var name: String = item[0]
		check(name + ".accepted", trace.ok, true)
		if not trace.ok:
			continue
		var last: Dictionary = trace.points.back()
		check(name + ".primary", last.get("primary", ""), "skein")
		check(name + ".frame", last.get("frame", ""), "vela")
		check(name + ".clock", last.epoch_s, duration, 1e-8)
		check(name + ".position", _delta(last.position_m, point.position_m), 0.0, 0.00005)
		check(name + ".speed", _delta(last.velocity_mps, point.velocity_mps), 0.0, 1e-7)
		check(name + ".local", last.get("altitude_m", -1.0), point.altitude_m, 0.00005)
		check(name + ".event", trace.events.any(func(e): return absf(e.time_s - 450.0) < 1e-5), true)
		check(name + ".orbit", trace.orbit.peri_m, 71000.0, 0.00005)
		check(name + ".relative", trace.orbit.get("primary", ""), "skein")
	var before := {"epoch_s": 590.0, "forward_mps": 15.0, "outward_mps": 1.0, "normal_mps": -3.0}
	check("track.add", line.burn("add", before), true)
	check("track.plan", path.build(craft.state, line.clock_s, duration, [before]), true)
	var expected: Dictionary = path.burns.front()
	var mark := guide.estimate(craft, duration, 20)
	var node: Dictionary = mark.nodes.front()
	var position := path.at(590.0, "vela")
	check("track.node", node.get("primary", ""), "skein")
	check("track.outward", _delta(node.axes.outward, expected.axes.outward), 0.0, 1e-10)
	check("track.forward", _delta(node.axes.forward, expected.axes.forward), 0.0, 1e-10)
	check("track.location", _delta(node.position_m, position.position_m), 0.0, 1e-6)
	check("track.velocity", _delta(mark.points.back().velocity_mps, path.at(duration, "vela").velocity_mps), 0.0, 1e-6)
	check("track.time", node.epoch_s, 590.0)
	check("track.non_mutating", guide.view(craft).nodes.size(), 1)
	# Two vehicles can have similar local vectors around entirely different
	# primaries. A one-primary Lambert seed is invalid at those endpoints.
	var peer := _start([0.0, 1750000.0, 0.0], [0.0, 0.0, -3703.28], seed.epoch)
	var invalid := guide.rendezvous(craft, peer.active(), 600.0, 100.0)
	check("rendezvous.distinct", invalid.get("reason", "").contains("gravity"), true)
	var opposite := guide.rendezvous(peer.active(), craft, 200.0, 400.0)
	check("rendezvous.switch", opposite.get("reason", "").contains("gravity"), true)
	check("rendezvous.clean", line.active().state.elapsed_s, 0.0)
	var other: Dictionary = guide.estimate(peer.active(), duration, 13, craft)
	check("rendezvous.common", _delta(other.companion.back().position_m, point.position_m), 0.0, 0.00005)
	check("rendezvous.speed", _delta(other.companion.back().velocity_mps, point.velocity_mps), 0.0, 1e-7)
	check("rendezvous.same_time", other.companion.back().epoch_s, other.points.back().epoch_s)
	print("DONE ", count)
	quit(1 if failed else 0)
