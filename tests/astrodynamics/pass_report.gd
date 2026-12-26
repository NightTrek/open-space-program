extends "res://tests/astrodynamics/relative_forecast.gd"
## Two chart samples are enough to render every physical pass. The
## independent analytic distances exercise same- and mixed-frame motion.
const Report = preload("res://core/astrodynamics/pass_report.gd")


func crossing() -> void:
	var own := measured("flight", [0.0, 3.125, 8.0])
	var peer := measured("passes", [0.25, 0.5, 4.25, 8.0])
	var sparse := Report.sample(frames, own, home, home, peer, 0.25, 0.0, 8.0, DT, DX, 2)
	var dense := Report.sample(frames, own, home, home, peer, 0.25, 0.0, 8.0, DT, DX, 113)
	check("report.ok", sparse.ok and dense.ok, true)
	check("report.status", sparse.status, "ok")
	check("report.spacecraft", sparse.target_kind, "vessel")
	check("report.origin", sparse.origin_s, CLOCK)
	check("report.clock", sparse.date_origin, frames.date_origin)
	check("report.clipped", sparse.clipped, true)
	check("report.first", sparse.first_s, 0.25)
	check("report.last", sparse.last_s, 8.0)
	check("report.same_events", sparse.events, dense.events)
	check("report.same_turns", sparse.extrema, dense.extrema)
	check("report.same_nearest", sparse.closest, dense.closest)
	check("report.unambiguous", sparse.closest.estimate, false)
	check("report.same_peak", sparse.farthest, dense.farthest)
	check("report.sparse", sparse.points.size(), 7)
	check("report.denser", dense.points.size() >= 113, true)
	check("report.turns", sparse.extrema.size(), 5)
	var passes: Array = sparse.points.filter(func(p): return p.verified_pass)
	check("report.count", passes.size(), 3)
	var map := Motion.new(frames, CLOCK)
	var exact := map.extrema(map.forecast(own, home), map.forecast(peer, home), 0.0, 8.0, DT, DX)
	check("report.unrounded", sparse.extrema.map(func(p): return p.time_s), exact.extrema.map(func(p): return p.time_s))
	for i in passes.size():
		var p: Dictionary = passes[i]
		var t: float = [1.0, 3.0, 7.0][i]
		var tag := "report.pass.%d" % i
		check(tag + ".time", p.time_s, t, 1e-8)
		check(tag + ".epoch", p.epoch_s, CLOCK + t, 1e-8)
		check(tag + ".kind", p.tag, "pass")
		check(tag + ".nearest", p.distance_m, 17.0, 1e-7)
		check(tag + ".speed", p.speed_mps, absf(3.0 * t ** 2 - 22.0 * t + 31.0), 1e-7)
		check(tag + ".closure", p.closure_mps, 0.0, 1e-7)
		check(tag + ".vector", F.norm(F.add(p.position_m, [0.0, 17.0, 0.0], -1.0)), 0.0, 1e-7)
	# If the roots themselves are knots these times are exactly representable.
	var marked := measured("passes", [0.25, 0.5, 1.0, 3.0, 4.25, 7.0, 8.0])
	var exact_knots := Report.sample(frames, own, home, home, marked, 0.25, 0.0, 8.0, DT, DX, 2)
	check("report.times", exact_knots.points.filter(func(p): return p.verified_pass).map(func(p): return p.time_s), [1.0, 3.0, 7.0])
	check("report.peaks", sparse.events.filter(func(p): return p.tag == "peak").size(), 2)
	var nonascending := 0
	for i in range(1, dense.points.size()):
		nonascending += int(dense.points[i].time_s <= dense.points[i - 1].time_s)
	check("report.ordered", nonascending, 0)
	check("report.common_ignition", sparse.points.front().boundaries[0].owner, "target")
	check("report.common_cutoff", sparse.points.back().boundaries.size(), 2)


func nearby() -> void:
	var outer := measured("moon", [0.0, 0.75, 8.0])
	var inner := measured("remote", [0.25, 1.5, 6.25, 8.0])
	var pair := Report.sample(frames, outer, home, moon, inner, 0.25, 0.0, 8.0, DT, DX, 0)
	var other := Report.sample(frames, inner, moon, home, outer, -0.25, 0.0, 8.0, DT, DX, 2)
	check("report.outer", pair.closest.time_s, 2.0, 1e-7)
	check("report.inner", other.closest.time_s, 1.75, 1e-7)
	check("report.simultaneous", pair.closest.epoch_s, other.closest.epoch_s, 1e-8)
	check("report.different", pair.closest.distance_m, 520000.0, 1e-6)
	check("report.opposite", F.norm(F.add(pair.closest.velocity_mps, other.closest.velocity_mps)), 0.0, 1e-8)
	check("report.home", pair.closest.source_key, home)
	check("report.moon", pair.closest.target_key, moon)
	var planet := Report.sample(frames, outer, home, moon, null, 0.0, 0.0, 8.0, DT, DX, 2)
	check("report.body", planet.target_kind, "body")
	check("report.sphere", planet.closest.distance_m, 900000.0, 1e-6)
	check("report.range", planet.closest.time_s, 2.0, 1e-7)
	var level := Report.sample(frames, measured("flight", [0.0, 3.0, 8.0]), home, home,
		measured("steady", [0.0, 8.0]), 0.0, 0.0, 8.0, DT, DX, 2)
	check("report.stationary", level.closest.tag, "stationary")
	check("report.duration", level.closest.until_s, 8.0)
	check("report.no_level_event", level.closest.verified_pass, false)
	var undetermined := Report.sample(frames, measured("shadow", [0.0, 1.0, 8.0]), home, moon,
		null, 0.0, 0.0, 8.0, DT, DX, 2)
	check("report.window", undetermined.unresolved.size(), 1)
	check("report.flat", undetermined.closest.tag, "unresolved")
	check("report.uncertain", undetermined.closest.verified_pass, false)
	check("report.unresolved_to", undetermined.closest.until_s, 8.0)


func impulse_edge() -> void:
	var state := {"position_m": [0.0, R, 0.0], "velocity_mps": [0.0, -10.0, -sqrt(2.4e13 / R)],
		"environment": System.environment("vela")}
	var node := {"epoch_s": 2.0, "forward_mps": 0.0, "outward_mps": 40.0, "normal_mps": 0.0}
	var path := Forecast.new()
	check("report.impulse", path.build(state, CLOCK, 4.0, [node]), true)
	var span := Report.sample(frames, path, home, home, null, 0.0, 0.0, 4.0, DT, DX, 3)
	check("report.knot_once", span.points.size(), 3)
	check("report.impulse_tag", span.closest.tag, "pass")
	check("report.impulse_epoch", span.closest.time_s, 2.0)
	check("report.impulse_boundary", span.closest.boundaries[0].kind, "impulse")
	check("report.impulse_owner", span.closest.boundaries[0].owner, "source")
	check("report.outgoing", span.closest.velocity_mps, F.scale(path.at(2.0).velocity_mps, -1.0))
	var edge := Report.sample(frames, path, home, home, null, 0.0, 0.0, 2.0, DT, DX, 2)
	check("report.edge", edge.closest.tag, "endpoint")
	check("report.edge_only", edge.closest.verified_pass, false)
	check("report.edge_outgoing", edge.closest.velocity_mps, span.closest.velocity_mps)


func _initialize() -> void:
	crossing()
	nearby()
	impulse_edge()
	print("DONE ", count)
	quit(1 if failed else 0)
