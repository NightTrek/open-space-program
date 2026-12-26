extends "res://tests/astrodynamics/parking_preview.gd"
## Short worker checks. No full nominal voyage is necessary to prove
## an abandoned search leaves its source and draft unchanged.
const Search = preload("res://core/astrodynamics/capture_search.gd")
const Finite = Search.Finite
const Reference = preload("res://core/astrodynamics/reference.gd")
var polls := 0


func stop() -> bool:
	polls += 1
	return polls >= 12


func _initialize() -> void:
	var actor := configure("orra", 120000.0)
	var clock := 10782000.0
	actor.reference = Reference.new(clock)
	var original := actor.snapshot()
	var q := request(actor, clock, "vela", 150000.0, 0.5, 16)
	var proposal := Planner.solve(q).rehearsal(q.window.revision)
	check("stop.preview", proposal.get("ok"), true)
	var before := proposal.duplicate(true)
	var scales := PackedFloat64Array([0.75])
	var halted := Search.refine(actor, clock, proposal, scales, func(): return true)
	check("stop.early", halted, G.reject("Cancelled"))
	var mid := Search.refine(actor, clock, proposal, scales, stop)
	check("stop.mid", mid, G.reject("Cancelled"))
	check("stop.count", polls, 12)
	for value in [INF, -INF, NAN]:
		var invalid := Search.refine(actor, clock, proposal, PackedFloat64Array([0.5, value]))
		check("stop." + str(value), invalid, G.reject("Capture scales must be finite."))
	var over := before.duplicate(true)
	over.required_mps = Trial.Drive.read(actor).available_mps + 1.0
	var old := Finite.refine(actor, clock, over)
	check("stop.budget", old.ok, false)
	check("stop.empty", Search.refine(actor, clock, over, PackedFloat64Array()), old)
	check("stop.forward", Search.refine(actor, clock, over, scales), old)
	check("stop.flight", actor.snapshot() == original, true)
	check("stop.estimate", proposal == before, true)
	check("stop.scales", scales == PackedFloat64Array([0.75]), true)
	print("DONE ", count)
	quit(1 if failed else 0)
