extends SceneTree
## Fly a gimbal-only stage from an arbitrary parked attitude. Replay the
## corrected command from scratch and check the measured lunar approach.
const WindowSolver = preload("res://core/astrodynamics/window.gd")
const Finite = preload("res://core/astrodynamics/finite.gd")
const Library = preload("res://core/drafting/library.gd")
const Queue = preload("res://core/maneuvers/queue.gd")
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "FINITE." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func _initialize() -> void:
	var library := Library.new()
	library.example("dart")
	var actor := Craft.new()
	var initial := {"position_m": [0.0, 1750000.0, 0.0], "velocity_mps": [0.0, 0.0, -sqrt(2.4e13 / 1750000.0)],
		"attitude_q": F.spin(F.IDENTITY, [-1.0, 0.0, 0.0], 1.12)}
	check("configure", actor.configure(library.bench.resolved(), initial), true)
	var clock := 450.25
	var offer := WindowSolver.solve(actor.state, clock, "skein", 120000.0)
	check("cold", Finite.departure(actor, clock, offer).ok, false)
	actor.stage()
	var source := actor.snapshot()
	offer = WindowSolver.solve(actor.state, clock, "skein", 120000.0, 0.0, Queue.Drive.read(actor))
	var copy := offer.duplicate(true)
	check("cancel", Finite.departure(actor, clock, offer, func(): return true).reason, "Cancelled")
	var result := Finite.departure(actor, clock, offer)
	check("solved", result.ok, true)
	check("immutable", source == actor.snapshot() and copy == offer, true)
	if not result.ok:
		print(result.reason)
		quit(1)
		return
	check("fuel", result.actor.state.burned_kg > actor.state.burned_kg, true)
	check("target", result.coast.peri_m, 120000.0, 250.0)
	check("timing", result.node.epoch_s < offer.nodes[0].epoch_s, true)
	var orders := Queue.new()
	check("queue", orders.command(actor, "add", result.node) and orders.command(actor, "arm"), true)
	check("fly", orders.advance(actor, result.actor.state.elapsed_s), true)
	check("closed", orders.status, "Maneuver complete")
	check("replay", F.norm(F.add(actor.state.velocity_mps, result.actor.state.velocity_mps, -1.0)), 0.0, 1e-8)
	check("propellant", actor.state.burned_kg, result.actor.state.burned_kg, 1e-8)
	var path := WindowSolver.Forecast.new()
	path.build(actor.state, clock + actor.state.elapsed_s, 9000.0)
	check("reached", path.legs[1].primary, "skein")
	check("altitude", path.legs[1].coast.peri_m, 120000.0, 250.0)
	# Rebase the isolated hardware at the computed transition. The attitude
	# and all resources follow the original physical coast through this tick.
	var tick := ceili((result.hit.epoch_s - clock) * actor.state.hz)
	var at := tick / float(actor.state.hz)
	check("coast", actor.advance(at - actor.state.elapsed_s), true)
	var raw := actor.snapshot()
	var local: Dictionary = result.coast.at(at + clock - result.hit.epoch_s)
	raw.coast = {}
	raw.position_m = local.position_m
	raw.velocity_mps = local.velocity_mps
	raw.environment = Finite.System.environment("skein")
	check("arrival.state", actor.restore(raw), true)
	var capture := Finite.capture(actor, clock + actor.state.elapsed_s, result, 120000.0)
	check("capture", capture.ok, true)
	if not capture.ok:
		print(capture.reason)
		quit(1)
		return
	check("capture.detached", actor.snapshot() == raw, true)
	check("capture.peri", capture.periapsis_m, 120000.0, 1000.0)
	check("capture.apo", capture.apoapsis_m, 120000.0, 1000.0)
	check("capture.residual", capture.speed_mps, 0.0, 0.2)
	# Compare a time-continuous chart against each accepted engine trace.
	var rehearsed := WindowSolver.Forecast.new()
	var proposal := {"nodes": [result.node, capture.node], "firings": [result.trace, capture.trace],
		"finite": true, "ok": true}
	var after: float = capture.actor.state.tick / float(capture.actor.state.hz)
	check("trace.start", result.trace.front().epoch_s, ceili(result.node.epoch_s * source.hz) / float(source.hz), 1e-8)
	check("trace.cutoff", capture.trace.back().epoch_s, capture.record.ended_s, 1e-8)
	check("trace.gap", capture.trace.back().epoch_s > capture.trace.front().epoch_s, true)
	check("trace.valid", rehearsed.rehearse(source, clock, after + 9000.0, proposal), true)
	check("trace.frames", rehearsed.legs.map(func(leg): return leg.primary),
		["vela", "vela", "vela", "skein", "skein", "skein"])
	check("trace.commands", rehearsed.burns.size(), 2)
	check("trace.count", rehearsed.events.filter(func(row): return row.kind == "CUTOFF").size(), 2)
	var during: Dictionary = result.trace[result.trace.size() / 2]
	var point: Dictionary = rehearsed.at(during.epoch_s)
	check("trace.position", F.norm(F.add(point.position_m, during.position_m, -1.0)), 0.0, 1e-6)
	check("trace.velocity", F.norm(F.add(point.velocity_mps, during.velocity_mps, -1.0)), 0.0, 1e-7)
	var cut: Dictionary = rehearsed.at(after)
	check("trace.end", F.norm(F.add(cut.position_m, capture.actor.state.position_m, -1.0)), 0.0, 1e-4)
	check("trace.thrust", rehearsed.legs[1].coast.kind, "Firing")
	var truncated := WindowSolver.Forecast.new()
	check("trace.trim", truncated.rehearse(source, clock, during.epoch_s, proposal), true)
	check("trace.trim_end", truncated.end_s, during.epoch_s, 1e-7)
	check("trace.trim_position", F.norm(F.add(truncated.at(truncated.end_s).position_m, during.position_m, -1.0)), 0.0, 1e-4)
	var broken := proposal.duplicate(true)
	broken.firings[0].reverse()
	check("trace.reject", truncated.rehearse(source, clock, after, broken), false)
	check("trace.clear", truncated.legs, [])
	broken = proposal.duplicate(true)
	broken.firings[1][1].primary = "vela"
	check("trace.frame_reject", truncated.rehearse(source, clock, after, broken), false)
	broken = proposal.duplicate(true)
	broken.nodes[0].epoch_s += 4.0
	check("trace.command_reject", truncated.rehearse(source, clock, after, broken), false)
	broken = proposal.duplicate(true)
	broken.nodes[1].outward_mps += 1.0
	check("trace.vector_reject", truncated.rehearse(source, clock, after, broken), false)

	check("capture.reuse", orders.command(actor, "add", capture.node) and orders.command(actor, "arm"), true)
	check("capture.execute", orders.advance(actor, capture.actor.state.elapsed_s - actor.state.elapsed_s), true)
	check("capture.closed", orders.status, "Maneuver complete")
	check("capture.replay", actor.state.periapsis_m, capture.periapsis_m, 1e-4)
	check("capture.hold", actor.advance(9000.0), true)
	check("capture.orbit", actor.state.phase, "orbit")
	check("capture.altitude", actor.state.altitude_m, 120000.0, 1000.0)
	var held: Dictionary = rehearsed.at(after + 9000.0)
	check("trace.hold", F.norm(F.add(held.position_m, actor.state.position_m, -1.0)), 0.0, 1e-3)
	print("DONE ", count)
	quit(1 if failed else 0)
