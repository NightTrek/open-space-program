extends "res://tests/maneuvers.gd"
## Reuse Pearl, the existing orbital test vehicle. The only state forks are
## losslessly encoded craft and controller snapshots.
const EPOCH := 30.0
const FINISH := 40.0
const REQUESTS := {
	"prograde": [12.0, 0.0, 0.0],
	"radial": [0.0, 12.0, 0.0],
	"inclined": [9.6, 0.0, 7.2],
	"interrupted": [12.0, 0.0, 0.0],
	"shortfall": [120.0, 0.0, 0.0],
}


func _sample(craft: Craft) -> Dictionary:
	var s := craft.state
	return {"tick": s.tick, "hz": s.hz, "phase": s.partial_tick,
		"position_m": s.position_m.duplicate(), "velocity_mps": s.velocity_mps.duplicate(),
		"mass_kg": s.mass_kg, "fuel_kg": s.fuel_kg, "burned_kg": s.burned_kg,
		"impulse_ns": s.impulse_ns, "throttle": s.throttle, "thrust_n": s.thrust_n}


func _trial(test: String, saved: Dictionary) -> Dictionary:
	var craft := Craft.new()
	var coast := Craft.new()
	if not craft.restore(saved) or not coast.restore(saved):
		return {}
	if craft.snapshot() != saved or coast.snapshot() != saved:
		return {}
	var queue := Burns.new()
	var dv: Array = REQUESTS[test]
	var order := node(EPOCH, dv[0], dv[1], dv[2])
	if not queue.command(craft, "add", order):
		return {}
	var draft := queue.snapshot()
	var quick := queue.estimate(craft, FINISH, 8)
	var preview := queue.preview(craft, FINISH, 8)
	if not quick.ok or not preview.ok or preview.history.size() != 1:
		printerr(test, " forecast: ", quick.get("reason", ""), " ", preview.get("status", ""))
		return {}
	if craft.snapshot() != saved or queue.snapshot() != draft or not queue.command(craft, "arm"):
		return {}
	var hz: int = craft.state.hz
	var trigger := roundi(EPOCH * hz)
	var cutoff := roundi(preview.history[0].ended_s * hz)
	var ticks := [0, trigger, trigger + 1, trigger + 15, trigger + 30, trigger + 60,
		trigger + 120, trigger + 240, roundi(FINISH * hz)]
	if not ticks.has(cutoff):
		ticks.append(cutoff)
		ticks.sort()
	var samples := []
	var events := []
	var note := func(kind: String, at: float): events.append({"kind": kind, "epoch_s": at})
	var action := {}
	var replay: Craft
	var resumed := Burns.new()
	for tick in ticks:
		var dt: float = (tick - craft.state.tick) / float(hz)
		if not queue.advance(craft, dt, note) or not coast.advance_to_tick(tick):
			return {}
		if craft.state.tick != tick or coast.state.tick != tick:
			return {}
		if replay and not resumed.advance(replay, dt):
			return {}
		if tick == trigger + 30 and test in ["prograde", "interrupted"]:
			if not queue.active() or craft.state.thrust_n <= 0 or craft.state.burned_kg <= 0:
				printerr(test, " not firing at ", tick)
				return {}
			action = {"tick": tick, "before": _sample(craft)}
			if test == "interrupted":
				action.kind = "cancel"
				if not queue.command(craft, "cancel"):
					return {}
			else:
				action.kind = "restore"
				var fork := disk({"craft": craft.snapshot(), "queue": queue.snapshot()})
				replay = Craft.new()
				if not replay.restore(fork.craft) or not resumed.restore(fork.queue, replay):
					return {}
				action.matched_ticks = []
		if replay:
			if replay.snapshot() != craft.snapshot() or resumed.snapshot() != queue.snapshot():
				printerr("Checkpoint diverged at ", tick)
				return {}
			action.matched_ticks.append(tick)
		var view := queue.view(craft)
		var reading: Dictionary = view.progress if queue.active() else view.history.back()
		samples.append({"burn": _sample(craft), "coast": _sample(coast), "status": view.status,
			"delta_mps": reading.delta_mps, "spent_mps": reading.spent_mps})
	var result := queue.snapshot()
	if queue.active() or result.history.size() != 1:
		return {}
	return {"request": order, "samples": samples, "events": events, "receipt": result.history[0],
		"action": action,
		"estimate": {"fuel_kg": quick.fuel_kg, "status": quick.status, "end": quick.points.back()},
		"rehearsal": {"fuel_kg": preview.fuel_kg, "impulse_ns": preview.impulse_ns,
			"end": preview.points.back(), "receipt": preview.history[0]}}


func _initialize() -> void:
	var pearl := vehicle(R, 0.0, true, 0.01)
	var saved := disk(pearl.snapshot())
	var results := {}
	for test in REQUESTS:
		results[test] = _trial(test, saved)
		if results[test].is_empty():
			printerr("Could not record ", test)
			quit(1)
			return
	var data := {"name": saved.name, "mu_m3_s2": saved.environment.mu,
		"accuracy_mps": Burns.Pilot.ACCURACY_MPS, "cases": results}
	print("BURNS ", JSON.stringify(data, "", true, true))
	quit()
