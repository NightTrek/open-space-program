extends SceneTree
## The return rehearsal starts with a parked Dart over Orra. Isolate
## each frame change at the exact crossing tick. The range integration
## exercises the same command sequence through its live gravity adapter.
const WindowSolver = preload("res://core/astrodynamics/window.gd")
const Finite = preload("res://core/astrodynamics/finite.gd")
const Library = preload("res://core/drafting/library.gd")
const Cruise = Finite.Cruise
const Trial = Finite.Trial
const F = Finite.F
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "CRUISE." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func rebase(trial: Dictionary, launch: float) -> bool:
	var actor: Trial.Craft = trial.cutoff
	var epoch: float = trial.hit.epoch_s
	var tick := ceili((epoch - launch) * actor.state.hz)
	var age := tick / float(actor.state.hz)
	if not actor.advance(age - actor.state.elapsed_s):
		return false
	var raw := actor.snapshot()
	var local: Dictionary = trial.coast.at(maxf(0.0, age + launch - epoch))
	raw.coast = {}
	raw.position_m = local.position_m
	raw.velocity_mps = local.velocity_mps
	raw.environment = Finite.System.environment(trial.hit.destination)
	return actor.restore(raw)


func _initialize() -> void:
	var library := Library.new()
	library.example("dart")
	var actor := Trial.Craft.new()
	var launch := 10782000.0
	var state := {"position_m": [0.0, 770000.0, 0.0], "velocity_mps": [0.0, 0.0, -sqrt(7.0e11 / 770000.0)],
		"environment": Finite.System.environment("orra")}
	check("configured", actor.configure(library.bench.resolved(), state), true)
	actor.stage()
	var source := actor.snapshot()
	var proposal := WindowSolver.solve(actor.state, launch, "vela", 150000.0, 0.0, Trial.Drive.read(actor))
	check("proposal", proposal.ok, true)
	var start := Trial.prepare(actor, launch, proposal, Callable())
	check("preparation", start.ok, true)
	var exit := Cruise.eject(actor, start, proposal, Callable())
	check("escape", exit.ok, true)
	if not exit.ok:
		print(exit.reason)
		quit(1)
		return
	check("exit.frame", exit.hit.destination, "star")
	check("exit.budget", exit.cutoff.state.burned_kg > 0.0, true)
	check("exit.transition", rebase(exit, launch), true)
	check("cancel", Cruise.correct(exit, launch, proposal, Finite.AIM_M, func(): return true).reason, "Cancelled")
	var corrected := Cruise.correct(exit, launch, proposal, Finite.AIM_M, Callable())
	check("corrected", corrected.ok, true)
	if not corrected.ok:
		print(corrected.reason)
		quit(1)
		return
	check("corrected.frame", corrected.hit.destination, "vela")
	check("corrected.altitude", corrected.coast.peri_m, 150000.0, 2000.0)
	check("corrected.budget", corrected.cutoff.state.burned_kg > exit.cutoff.state.burned_kg, true)
	check("corrected.transition", rebase(corrected, launch), true)
	var entry: Trial.Craft = corrected.cutoff
	var capture := Finite.capture(entry, launch + entry.state.elapsed_s, corrected, 150000.0)
	check("capture", capture.ok, true)
	if not capture.ok:
		print(capture.reason)
		quit(1)
		return
	var result := Trial.deliver(actor, launch, proposal, [exit, corrected, capture])
	check("capture.primary", Finite.System.primary(capture.actor.state.environment), "vela")
	check("capture.low", result.periapsis_m, 150000.0, 3000.0)
	check("capture.high", result.apoapsis_m, 150000.0, 3000.0)
	check("capture.spent", result.fuel_kg, capture.actor.state.burned_kg, 1e-8)
	check("capture.commands", result.nodes.size(), 3)
	check("capture.measurements", result.firings.size(), 3)
	check("capture.immutable", actor.snapshot() == source, true)
	var path := Finite.Forecast.new()
	check("capture.chart", path.rehearse(actor.state, launch, result.arrival_s + 4500.0, result), true)
	check("capture.frames", path.burns.map(func(item): return item.primary), ["orra", "star", "vela"])
	check("capture.hold", capture.cutoff.advance(4500.0), true)
	var last := path.at(path.end_s)
	check("capture.position", F.norm(F.add(capture.cutoff.state.position_m, last.position_m, -1.0)), 0.0, 0.02)
	check("capture.velocity", F.norm(F.add(capture.cutoff.state.velocity_mps, last.velocity_mps, -1.0)), 0.0, 0.0001)
	print("DONE ", count)
	quit(1 if failed else 0)
