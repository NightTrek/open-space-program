extends "res://tests/propulsion.gd"
## Compare the finite maneuver rehearsal with numerical cold starts and the
## execution of a draft using separately stored fuel and oxidizer.
const Burn := preload("res://core/maneuvers/queue.gd")


func _craft(parts: Array, pressure: float, fuel_fill := 1.0, oxidizer_fill := 1.0) -> Craft:
	var plan := _stack(parts)
	if not plan or not plan.edit(2, {"fill": fuel_fill}) or not plan.edit(3, {"fill": oxidizer_fill}):
		return null
	var craft := Craft.new()
	# The craft points along +Y, initially tangent. Suppress gravity, drag and
	# contact so that the local pressure curve can be measured in isolation.
	var initial := {"position_m": [1600100.0, 0.0, 0.0], "velocity_mps": [0.0, 20.0, 0.0],
		"environment": {"mu": 0.0, "surface": false, "pressure_pa": pressure, "density_kg_m3": 0.0}}
	if not craft.configure(plan.resolved(), initial):
		return null
	craft.stage()
	return craft


func _draft(craft: Craft, speed: float) -> Burn:
	var queue := Burn.new()
	if not queue.command(craft, "add", {"epoch_s": 0.0, "forward_mps": speed, "outward_mps": 0.0, "normal_mps": 0.0}):
		return null
	return queue


func _response(model: Array, pressure: float) -> Dictionary:
	var id := "%s.%s." % [model[0], "air" if pressure else "vac"]
	var craft := _craft(model[1], pressure)
	var tau: float = model[2]
	var loss: float = model[3]
	var thrust: float = model[4]
	var exhaust: float = model[5]
	var deck_loss: float = model[6]
	var flow := thrust / exhaust
	var queue := _draft(craft, 50.0)
	var dt := 0.25
	var expected := flow * _duty(dt, tau, loss)
	var partial := queue.preview(craft, dt, 3)
	check(id + "early_flow", partial.fuel_kg, expected, 1e-10)
	check(id + "early_status", partial.status, "Firing")
	check(id + "extra_flow", partial.fuel_kg > flow * (dt - tau * (1.0 - exp(-dt / tau))), true)
	var trial := queue.preview(craft, 8.0, 17)
	check(id + "completed", trial.status, "Maneuver complete")
	check(id + "untouched", craft.state.burned_kg, 0.0)
	var full := Drive.read(craft)
	var rated: float = thrust * (1.0 - deck_loss * craft.state.pressure_pa / Catalog.P0)
	check(id + "pressure", full.thrust_n, rated, 1e-8)
	check(id + "draw", full.flow_kg_s, flow, 1e-10)
	check(id + "armed", queue.command(craft, "arm"), true)
	check(id + "begin", queue.advance(craft, dt), true)
	var s := craft.state
	var q := 1.0 - exp(-dt / tau)
	check(id + "lag", s.parts.back().spool, q, 1e-12)
	check(id + "thrust", s.thrust_n, thrust * q * (1.0 - deck_loss * s.pressure_pa / Catalog.P0), 1e-8)
	check(id + "flow", s.flow_kg_s, flow * q * (1.0 + loss * (1.0 - q)), 1e-10)
	check(id + "integral", s.burned_kg, expected, 1e-10)
	check(id + "instant", s.impulse_ns, partial.impulse_ns)
	check(id + "partial", craft.propellants() == partial.propellants, true)
	if not pressure:
		check(id + "analytic", s.impulse_ns, thrust * (dt - tau * q), 1e-7)
	check(id + "finish", queue.advance(craft, 8.0 - dt), true)
	check(id + "fired", s.impulse_ns, trial.impulse_ns)
	check(id + "mass", s.burned_kg, trial.fuel_kg)
	check(id + "tanks", craft.propellants() == trial.propellants, true)
	check(id + "receipt", queue.view(craft).history == trial.history, true)
	check(id + "achieved", trial.history.front().achieved_mps, 50.0, 1e-4)
	return {"cost": trial.fuel_kg, "early_ns": partial.impulse_ns}


func _response_pairs() -> void:
	for model in [
		["bellvine", ["pod", "ethanol_160", "nitrous_160", "bellvine_160"],
			0.105, 0.045, 112200.0, 2550.0, 0.058],
		["cinderleaf", PAIR, 0.24, 0.095, 157500.0, 3150.0, 0.085],
		["highwind", ["pod", "propane_160", "oxygen_160", "highwind_160"],
			0.46, 0.18, 168000.0, 3500.0, 0.153]
	]:
		var vacuum := _response(model, 0.0)
		var lower := _response(model, Catalog.P0)
		check(model[0] + ".pressure_cost", lower.cost > vacuum.cost, true)
		check(model[0] + ".pressure_impulse", lower.early_ns < vacuum.early_ns, true)


func _shortage() -> void:
	# Ask for much more than 2.5 kg of ethanol can supply. The motor must
	# terminate on one feed, leave the unused oxygen and report partial Δv.
	var craft := _craft(PAIR, 0.0, 2.5 / 1200.0)
	var queue := _draft(craft, 100.0)
	check("shortage.budget", queue.view(craft).usable_kg, 6.25, 1e-12)
	var original := craft.snapshot()
	var before := queue.snapshot()
	var trial := queue.preview(craft, 1.0, 8)
	check("shortage.status", trial.status, "No usable thrust")
	check("shortage.outcome", trial.history.front().outcome, "No usable thrust")
	check("shortage.residual", trial.history.front().left_mps > 0.0, true)
	check("shortage.billed_once", trial.history.size(), 1)
	check("shortage.cause", trial.propellants.missing, ["ethanol"])
	check("shortage.burn", trial.fuel_kg, 6.25, 1e-10)
	check("shortage.ethanol", trial.propellants.contents_kg.ethanol, 0.0)
	check("shortage.oxygen", trial.propellants.contents_kg.oxygen, 1796.25, 1e-9)
	check("shortage.untouched", craft.snapshot() == original and queue.snapshot() == before, true)
	check("shortage.armed", queue.command(craft, "arm"), true)
	check("shortage.start", queue.advance(craft, 0.137), true)
	var live: Dictionary = queue.view(craft).progress
	check("shortage.partial", live.used_kg > 0.0 and live.used_kg < trial.fuel_kg, true)
	var fork := Drive.clone(craft)
	var restored := Burn.new()
	check("shortage.loaded", restored.restore(queue.snapshot(), fork), true)
	var rest := restored.preview(fork, 0.863, 7)
	check("shortage.remaining_kg", rest.fuel_kg + live.used_kg, trial.fuel_kg, 1e-10)
	check("shortage.remaining_ns", rest.impulse_ns + fork.state.impulse_ns, trial.impulse_ns, 1e-8)
	check("shortage.complete", restored.advance(fork, 0.863), true)
	check("shortage.no_overdraw", fork.propellants() == trial.propellants, true)
	check("shortage.no_extra_impulse", fork.state.impulse_ns, trial.impulse_ns)
	check("shortage.receipt", restored.view(fork).history == trial.history, true)
	var retry := _draft(fork, 1.0).preview(fork, 1.0)
	check("shortage.retry", retry.status, "No usable thrust")
	check("shortage.no_recharge", retry.fuel_kg, 0.0)
	check("shortage.no_free_pulse", retry.impulse_ns, 0.0)
	check("shortage.leftover", retry.propellants.contents_kg.oxygen, 1796.25, 1e-9)
	trial.propellants.contents_kg.clear()
	check("shortage.detached", fork.propellants().contents_kg.oxygen, 1796.25, 1e-9)


func _excess() -> void:
	# Enough ethanol for this request, but far less than the oxidizer load.
	var craft := _craft(PAIR, 0.0, 0.01)
	var queue := _draft(craft, 3.5)
	var trial := queue.preview(craft, 3.0, 21)
	check("excess.complete", trial.status, "Maneuver complete")
	check("excess.initial_budget", queue.view(craft).usable_kg, 30.0, 1e-12)
	check("excess.reserved", trial.fuel_kg > 0.0 and trial.fuel_kg < 30.0, true)
	var remains: Dictionary = trial.propellants.contents_kg
	check("excess.oxidizer", remains.oxygen - 1.5 * remains.ethanol, 1782.0, 1e-9)
	check("excess.reachable", trial.propellants.engines[4].available_kg, 30.0 - trial.fuel_kg, 1e-9)
	check("excess.arm", queue.command(craft, "arm"), true)
	check("excess.fly", queue.advance(craft, 3.0), true)
	check("excess.predicted", craft.propellants().contents_kg, remains)
	check("excess.no_double_count", Drive.read(craft).usable_kg, 30.0 - trial.fuel_kg, 1e-9)
	var empty := _craft(PAIR, 0.0, 1.0, 0.0)
	var stopped := _draft(empty, 3.5).preview(empty, 1.0)
	check("empty_oxidizer.stopped", stopped.status, "No usable thrust")
	check("empty_oxidizer.explained", stopped.propellants.missing, ["oxygen"])
	check("empty_oxidizer.no_impulse", stopped.impulse_ns, 0.0)
	check("empty_oxidizer.retained", stopped.propellants.contents_kg.ethanol, 1200.0)


func _initialize() -> void:
	var craft := _craft(PAIR, 0.0)
	check("rehearsal.configured", craft != null, true)
	if not failed:
		var burn := _draft(craft, 50.0)
		var trial := burn.preview(craft, 5.0)
		check("rehearsal.complete", trial.get("status", trial.reason), "Maneuver complete")
		check("rehearsal.impulse", trial.has("impulse_ns"), true)
		check("rehearsal.propellants", trial.has("propellants"), true)
	if not failed:
		_response_pairs()
		_excess()
		_shortage()
	print("DONE ", count)
	quit(1 if failed else 0)
