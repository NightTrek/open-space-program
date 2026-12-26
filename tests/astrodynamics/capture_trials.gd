extends "res://tests/astrodynamics/parking_preview.gd"
## Exercise just the final firing on a stock stage. A small outward
## impulse over a circular orbit has an independently known radial error.
const Search = preload("res://core/astrodynamics/capture_search.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const TARGET := 150000.0
var polls := 0


func stop() -> bool:
	polls += 1
	return polls >= 9


func run() -> void:
	var actor := configure("vela", TARGET)
	var launch := 1346.0723
	actor.reference = Reference.new(launch)
	check("probe.advance", actor.advance(3.0490192), true)
	var s := actor.state
	check("probe.fraction", s.partial_tick > 0.0, true)
	var initial := actor.snapshot()
	var clock: float = launch + s.elapsed_s
	var tick_epoch: float = launch + s.tick / float(s.hz)
	var coast := Trial.Patch.arc(s.position_m, s.velocity_mps, "vela", tick_epoch)
	var inbound := {"cutoff": actor, "hit": {"epoch_s": tick_epoch, "destination": "vela"}, "coast": coast}
	var node := {"epoch_s": s.elapsed_s + 2.0, "forward_mps": 0.0, "outward_mps": 0.08, "normal_mps": 0.0}
	var nominal := Trial.ignite(actor, node, s.elapsed_s + 20.0, Callable())
	check("probe.first", nominal.ok, true)
	if not nominal.ok:
		return
	nominal.trials = 1
	nominal.approach_mps = F.norm(s.velocity_mps)
	var original: Dictionary = nominal.cutoff.snapshot()
	var scales := PackedFloat64Array([1e15, -0.5, 0.25, 0.91])
	# Cancel during a later trial. Even the completed rows must disappear.
	var halted := Search._compare(inbound, clock, nominal, TARGET, scales, stop)
	check("probe.cancel", halted, G.reject("Cancelled"))
	check("probe.polls", polls, 9)
	var only_worse := Search._compare(inbound, clock, nominal, TARGET, scales.slice(0, 2), Callable())
	check("probe.retain", only_worse.node == node and only_worse.cutoff.snapshot() == original, true)
	check("probe.worse", only_worse.capture_search.improved, false)
	check("probe.baseline", only_worse.capture_search.selected_scale, 0.0)
	var partial := Search._compare(inbound, clock, nominal, TARGET, scales.slice(0, 3), Callable())
	check("probe.partial", partial.capture_search.improved and partial.speed_mps > Search.Finite.MATCH_MPS, true)
	check("probe.fractional", partial.speed_mps, 0.06, 1e-6)
	var chosen := Search._compare(inbound, clock, nominal, TARGET, scales, Callable())
	var report: Dictionary = chosen.capture_search
	check("probe.count", report.attempts.size(), 4)
	if report.attempts.size() != 4:
		return
	check("probe.budget", report.attempts[0].ok, false)
	check("probe.reason", report.attempts[0].reason.contains("budget"), true)
	check("probe.fit", report.attempts[1].speed_mps, 0.12, 1e-6)
	check("probe.selected", report.selected_scale, 0.91)
	check("probe.velocity", chosen.speed_mps, 0.0072, 1e-6)
	check("probe.trigger", chosen.node.epoch_s, node.epoch_s)
	check("probe.trials", chosen.trials, 4)
	check("probe.fuel", chosen.record.used_kg < nominal.record.used_kg, true)
	var done := Search._compare(inbound, clock, chosen, TARGET, scales, Callable())
	check("probe.skip", done.capture_search.attempts.is_empty(), true)
	check("probe.same", done.node == chosen.node and done.trials == chosen.trials, true)
	# A different first trial must have no effect on a later command.
	var fresh := Search._compare(inbound, clock, nominal, TARGET, PackedFloat64Array([0.91]), func(): return false)
	check("probe.history", chosen.record == fresh.record, true)
	check("probe.trace", chosen.trace == fresh.trace, true)
	check("probe.cutoff", chosen.cutoff.snapshot() == fresh.cutoff.snapshot(), true)
	check("probe.detached", not nominal.has("capture_search") and nominal.cutoff.snapshot() == original, true)
	check("probe.untouched", actor.snapshot() == initial, true)


func _initialize() -> void:
	run()
	print("DONE ", count)
	quit(1 if failed else 0)
