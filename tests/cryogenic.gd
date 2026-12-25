extends "res://tests/propulsion.gd"
## M9-08 • Independently check the two cryogenic feeds, their installed
## performance and the propellant available to each event.
const SIZES := [125, 160, 225, 320, 480]
const MISSION := ["pod", "hydrogen_225", "oxygen_225", "sundew_225", "split_320",
	"methane_320", "oxygen_320", "juniper_320"]


func _model(id: String, fuel: String, size: int, ratio: float, oxygen_kg: float) -> void:
	var model := Catalog.get_part(id)
	var tank := Catalog.get_part(fuel + "_" + str(size))
	var oxidizer := Catalog.get_part("oxygen_" + str(size))
	var volume: float = tank.fuel_kg / (70.8 if fuel == "hydrogen" else 423.0)
	check(id + ".species", model.engine.mixture, {fuel: 1.0, "oxygen": ratio})
	check(id + ".load", tank.fuel_kg, oxygen_kg / ratio, 1e-8)
	check(id + ".volume", tank.tank.volume_m3, volume, 1e-8)
	check(id + ".insulation", tank.tank.insulation_m > 0.0, true)
	check(id + ".oxygen", oxidizer.fuel_kg, oxygen_kg)
	check(id + ".fits", tank.radius_m == model.radius_m and model.radius_m == oxidizer.radius_m, true)
	check(id + ".separate", Catalog.compatible(tank, model) and Catalog.compatible(oxidizer, model), true)
	check(id + ".wrong_fuel", Catalog.compatible(Catalog.get_part("propane_125"), model), false)
	check(id + ".wrong_oxidizer", Catalog.compatible(Catalog.get_part("nitrous_160"), model), false)
	var sealed := Catalog.get_part("floe_long" if fuel == "hydrogen" else "rapids_long")
	var legacy := Catalog.get_part("beacon" if fuel == "hydrogen" else "firn")
	check(id + ".legacy", Catalog.compatible(sealed, legacy), true)
	check(id + ".no_tap", Catalog.compatible(sealed, model), false)
	check(id + ".no_backflow", Catalog.compatible(tank, legacy), false)
	var total := oxygen_kg + oxygen_kg / ratio
	var plan := _stack(["pod", tank.id, oxidizer.id, model.id])
	var events: Array = Review.inspect(plan.resolved(), 0.0, 0.0).stages
	check(id + ".balanced", events[0].propellants.limiting, [fuel, "oxygen"])
	check(id + ".available", events[0].propellants.usable_kg, total, 1e-8)
	check(id + ".cutoff", events[0].burn_s, total * model.engine.exhaust_mps / model.engine.thrust_n, 1e-8)


func _ratings_in_flight() -> void:
	for sample in [
		["sundew_225", "hydrogen", 6.0, 180000.0, 4500.0, 0.38, 0.128, 0.3],
		["juniper_320", "methane", 3.2, 864000.0, 3600.0, 0.093, 0.068, 0.39]
	]:
		var id: String = sample[0]
		var fuel: String = sample[1]
		var code := "_" + id.get_slice("_", 1)
		var model := Catalog.get_part(id)
		var half := Catalog.performance(model, Catalog.P0, 0.5)
		check(id + ".deck_partial", half.thrust_n, sample[3] * 0.5 * (1.0 - sample[5]), 1e-8)
		check(id + ".partial_isp", half.exhaust_mps, sample[4] * (1.0 - sample[5]) / (1.0 + 0.5 * sample[6]), 1e-8)
		var craft := _configured(_stack(["pod", fuel + code, "oxygen" + code, id]))
		craft.command("throttle", 0.63)
		var before := craft.propellants()
		craft.advance(1.0)
		var mass: float = _duty(1.0, sample[7], sample[6], 0.63) * sample[3] / sample[4]
		var after := craft.propellants()
		check(id + ".mass", craft.state.burned_kg, mass, 1e-8)
		check(id + ".debit", before.contents_kg[fuel] - after.contents_kg[fuel], mass / (1.0 + sample[2]), 1e-8)
		check(id + ".oxidizer", before.contents_kg.oxygen - after.contents_kg.oxygen, mass * sample[2] / (1.0 + sample[2]), 1e-8)
		check(id + ".impulse", craft.state.impulse_ns, sample[3] * _duty(1.0, sample[7], 0.0, 0.63), 1e-7)
		var copy := Craft.new()
		check(id + ".restore", copy.restore(craft.snapshot()), true)
		craft.advance(2.0)
		copy.advance(2.0)
		check(id + ".resumed", copy.snapshot() == craft.snapshot(), true)


func _mission() -> Plan:
	var plan := _stack(MISSION)
	plan.edit(4, {"stage": 1})
	plan.edit(5, {"stage": 1})
	return plan


func _budgets() -> void:
	var plan := _mission()
	var stats := Review.inspect(plan.resolved())
	var craft := Craft.new()
	check("budget.configure", craft.configure(plan.resolved(), SPACE), true)
	check("budget.workshop", stats.has("vacuum"), true)
	check("budget.flight", craft.propellants().has("vacuum"), true)
	if not stats.has("vacuum") or not craft.propellants().has("vacuum"):
		return
	var before := craft.snapshot()
	var budget: Dictionary = stats.vacuum
	var lower := 3600.0 * log(39687.91 / 11337.91)
	var upper := 4500.0 * log(8805.0 / 1805.0)
	check("budget.deck_independent", stats.dv_mps < budget.dv_mps, true)
	check("budget.mass", stats.mass_kg, 39687.91, 1e-8)
	check("budget.usable", budget.usable_kg, 35350.0, 1e-8)
	check("budget.trapped", budget.trapped_kg, 0.0, 1e-8)
	check("budget.both", budget.dv_mps, lower + upper, 1e-8)
	check("budget.pad", craft.propellants().vacuum, budget)
	check("budget.events", budget.stages.size(), 2)
	if budget.stages.size() != 2:
		return
	check("budget.breakdown", budget.stages[0].has("consumed_kg"), true)
	if not budget.stages[0].has("consumed_kg"):
		return
	check("budget.methane", budget.stages[0].consumed_kg.methane, 6750.0, 1e-8)
	check("budget.first_oxygen", budget.stages[0].consumed_kg.oxygen, 21600.0, 1e-8)
	check("budget.hydrogen", budget.stages[1].consumed_kg.hydrogen, 1000.0, 1e-8)
	check("budget.second_oxygen", budget.stages[1].consumed_kg.oxygen, 6000.0, 1e-8)
	for i in 2:
		var s: Dictionary = budget.stages[i]
		var key := "stage.%d." % i
		check(key + "index", s.index, i)
		check(key + "mass", s.mass_kg, [39687.91, 8805.0][i], 1e-8)
		check(key + "delta", s.dv_mps, [lower, upper][i], 1e-8)
		check(key + "mixed", s.usable_kg, [28350.0, 7000.0][i], 1e-8)
		check(key + "duration", s.burn_s, [118.125, 175.0][i], 1e-9)
	var detached: Dictionary = craft.propellants().vacuum
	detached.stages.clear()
	check("budget.pure", craft.snapshot() == before and craft.propellants().vacuum == budget, true)
	craft.stage()
	craft.command("throttle", 0.42)
	craft.advance(1.0)
	craft.command("cut")
	var left: Dictionary = craft.propellants().vacuum
	var kg: float = craft.state.burned_kg
	check("budget.idle", left.stages[0].current and craft.state.thrust_n == 0.0, true)
	check("budget.debit", left.usable_kg, 35350.0 - kg, 1e-8)
	check("budget.coasting", left.dv_mps, 3600.0 * log((39687.91 - kg) / 11337.91) + upper, 1e-8)
	var pieces := craft.stage()
	check("budget.retained", craft.propellants().vacuum.dv_mps, upper, 1e-8)
	check("budget.released", pieces[0].propellants().vacuum.usable_kg, 28350.0 - kg, 1e-8)
	check("budget.no_repeat", pieces[0].propellants().vacuum.stages.size(), 1)

	# Excess oxygen goes with its own stage. The other stage's future load
	# must never appear here as trapped, even while the lower motor is lit.
	plan.edit(2, {"fill": 0.5})
	plan.edit(6, {"fill": 0.5})
	var uneven: Dictionary = Review.inspect(plan.resolved()).vacuum
	var read: Dictionary = Review.inspect(plan.resolved()).propellants.engines[4]
	check("uneven.advice", read.has("balance"), true)
	if read.has("balance"):
		check("uneven.short", read.balance.need, "hydrogen")
		check("uneven.missing", read.balance.add_kg, 500.0, 1e-8)
		check("uneven.extra", read.balance.surplus, "oxygen")
		check("uneven.left", read.balance.left_kg, 3000.0, 1e-8)
		check("uneven.matched", stats.propellants.engines[4].balance.is_empty(), true)
	check("uneven.unused", uneven.trapped_kg, 13800.0, 1e-8)
	check("uneven.spent", uneven.usable_kg, 17675.0, 1e-8)
	check("uneven.booster", uneven.stages[0].trapped_kg, 10800.0, 1e-8)
	check("uneven.payload", uneven.stages[1].trapped_kg, 3000.0, 1e-8)
	check("uneven.dead_weight", uneven.stages[1].dv_mps, 4500.0 * log(8305.0 / 4805.0), 1e-8)
	check("uneven.conserved", uneven.usable_kg + uneven.trapped_kg, 35350.0 - 3875.0, 1e-8)


func _directions() -> void:
	var design := _stack(["pod", "hydrogen_225", "oxygen_225", "sundew_225", "sundew_225"]).resolved()
	var mass := 8805.0 + 432.0
	for sample in [
		["parallel", Basis.IDENTITY, 1.0],
		["opposed", Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD), 0.0],
		["square", Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), sqrt(0.5)]
	]:
		design.parts[4].transform.basis = sample[1]
		var stats: Dictionary = Review.inspect(design).vacuum
		var key: String = "vectors." + sample[0] + "."
		check(key + "velocity", stats.dv_mps, sample[2] * 4500.0 * log(mass / (mass - 7000.0)), 0.001)
		check(key + "spent_once", stats.usable_kg, 7000.0, 1e-8)
		check(key + "twice_flow", stats.stages[0].burn_s, 87.5, 1e-8)

	# After seven seconds the 40 kg of hydrogen run out. Juniper alone
	# then uses the remaining 20,080 kg oxygen and strands 75 kg methane.
	var pair := _stack(["pod", "hydrogen_225", "methane_320", "oxygen_320", "sundew_225", "juniper_320"])
	pair.edit(2, {"fill": 0.04})
	var stats := Review.inspect(pair.resolved())
	var mixed: Dictionary = stats.vacuum
	var start: float = stats.mass_kg
	var delta := 1044000.0 / 280.0 * log(start / (start - 1960.0))
	delta += 3600.0 * log((start - 1960.0) / (start - 28315.0))
	check("shared.first", stats.burn_s, 7.0, 1e-9)
	check("shared.continue", mixed.stages[0].burn_s, 7.0 + 26355.0 / 240.0, 1e-8)
	check("shared.mass", mixed.usable_kg, 28315.0, 1e-8)
	check("shared.residual", mixed.trapped_kg, 75.0, 1e-8)
	check("shared.velocity", mixed.dv_mps, delta, 1e-8)
	var craft := _configured(pair)
	check("shared.planner_mass", mixed.usable_kg, Drive.read(craft).usable_kg, 1e-8)
	check("shared.flight", craft.propellants().vacuum.dv_mps, delta, 1e-8)


func _releases() -> void:
	var ids := MISSION.duplicate()
	ids[4] = "flume_225"
	var shared := _stack(ids)
	shared.edit(4, {"stage": 1})
	shared.edit(5, {"stage": 1})
	var forecast := Review.inspect(shared.resolved())
	var budget: Dictionary = forecast.vacuum
	# Both LOX tanks drain proportionally. Only the smaller tank's share
	# of the remaining 6000 kg stays with the upper motor.
	var remaining := 6000.0 * 6000.0 / 27600.0
	var upper := remaining * 7.0 / 6.0
	check("flume.booster", budget.stages[0].usable_kg, 28350.0, 1e-8)
	check("flume.departing", budget.stages[0].residual_kg.oxygen, 6000.0 - remaining, 1e-8)
	check("flume.retained", budget.stages[1].usable_kg, upper, 1e-8)
	check("flume.ballast", budget.stages[1].residual_kg.hydrogen, 1000.0 - remaining / 6.0, 1e-8)
	check("flume.mass", budget.stages[1].mass_kg, 2805.0 + remaining, 1e-8)
	check("flume.conservation", budget.usable_kg + budget.trapped_kg, forecast.fuel_kg, 1e-8)
	check("flume.order", _configured(shared).propellants().vacuum.stages[1], budget.stages[1])
	# A tank visible in the workshop may leave before the matching motor
	# fires, even if its outlet had a route through a crossfeed collar.
	for collar in ["split_320", "flume_225"]:
		var away := _stack(["pod", "hydrogen_225", "sundew_225", collar, "oxygen_225"])
		away.edit(3, {"stage": 1})
		away.edit(4, {"stage": 1})
		var loss := Review.inspect(away.resolved())
		var short: Dictionary = loss.stages[0].propellants.engines[3].shortages.oxygen
		check("drop." + collar + ".cause", short.cause, "separated")
		check("drop." + collar + ".tank", short.tank, 5)
		check("drop." + collar + ".reason", loss.problems[0].contains("stage 1"), true)
		check("drop." + collar + ".consumption", loss.vacuum.usable_kg, 0.0)
		check("drop." + collar + ".mass", loss.vacuum.trapped_kg, 7000.0)
	# A simultaneous release and ignition can start a motor on a detached
	# craft, but that motor cannot accelerate the retained body.
	var early := _mission()
	early.edit(5, {"stage": 0})
	var dropped: Dictionary = Review.inspect(early.resolved()).vacuum
	check("early.release_only", dropped.stages[0].motors, {})
	check("early.boost", dropped.stages[0].dv_mps, 0.0)
	check("early.usable", dropped.usable_kg, 7000.0, 1e-8)
	check("early.departing", dropped.trapped_kg, 28350.0, 1e-8)
	var pod := _stack(["pod", "hydrogen_225", "oxygen_225", "sundew_225"])
	pod.edit(4, {"enabled": false})
	var quiet: Dictionary = Review.inspect(pod.resolved()).vacuum
	check("off.unlit", quiet.stages.is_empty(), true)
	check("off.available", quiet.usable_kg, 0.0)
	check("off.trapped", quiet.trapped_kg, 7000.0)
	var swift := Bench.specimen("swift")
	var jets: Dictionary = swift.propellants().vacuum
	check("airbreathing.vacuum", jets.dv_mps, 0.0)
	check("airbreathing.mass", jets.trapped_kg, swift.state.fuel_kg, 1e-8)
	var sealed := _stack(["pod", "floe_long", "beacon"])
	var stock := Review.inspect(sealed.resolved())
	check("sealed.usable", stock.vacuum.usable_kg, stock.fuel_kg, 1e-8)
	check("sealed.velocity", stock.vacuum.dv_mps, Catalog.get_part("beacon").engine.exhaust_mps *
		log(stock.mass_kg / stock.dry_kg), 1e-8)


func _shared_cutoff() -> void:
	var plan := _stack(["pod", "hydrogen_225", "methane_320", "oxygen_320", "sundew_225", "juniper_320"])
	plan.edit(4, {"fill": 1520.0 / 21600.0})
	var stats := Review.inspect(plan.resolved())
	var simultaneous: Dictionary = stats.vacuum.stages.front()
	check("oxygen.first", simultaneous.burn_s, 7.0, 1e-9)
	check("oxygen.once", simultaneous.usable_kg, 1960.0, 1e-8)
	check("oxygen.hydrogen", simultaneous.residual_kg.hydrogen, 960.0, 1e-8)
	check("oxygen.methane", simultaneous.residual_kg.methane, 6350.0, 1e-8)
	check("oxygen.combined", simultaneous.dv_mps, 1044000.0 / 280.0 *
		log(stats.mass_kg / (stats.mass_kg - 1960.0)), 1e-8)
	# Let the hydrogen expire first with the two engines at right angles.
	# Compute the two velocity components independently across that cutoff.
	plan.edit(2, {"fill": 0.04})
	plan.edit(4, {"fill": 1.0})
	var angled := plan.resolved()
	angled.parts[4].transform.basis = Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
	stats = Review.inspect(angled)
	var mass: float = stats.mass_kg
	var first := log(mass / (mass - 1960.0)) / 280.0
	var axial := 864000.0 * first + 3600.0 * log((mass - 1960.0) / (mass - 28315.0))
	var transverse := 180000.0 * first
	check("angled.after_cutoff", stats.vacuum.dv_mps, sqrt(axial * axial + transverse * transverse), 0.001)
	check("angled.total_mass", stats.vacuum.usable_kg, 28315.0, 1e-8)
	check("angled.total_time", stats.vacuum.stages[0].burn_s, 7.0 + 26355.0 / 240.0, 1e-8)


func _faults() -> void:
	for sample in [
		["missing", ["pod", "oxygen_225", "sundew_225"]],
		["closed", MISSION.slice(0, 4)], ["empty", MISSION.slice(0, 4)],
		["isolated", ["pod", "hydrogen_225", "split_320", "oxygen_225", "sundew_225"]],
		["sealed", ["pod", "floe_long", "oxygen_225", "sundew_225"]]
	]:
		var cause: String = sample[0]
		var plan := _stack(sample[1])
		match cause:
			"closed": plan.edit(2, {"enabled": false})
			"empty": plan.edit(2, {"fill": 0.0})
			"isolated": plan.edit(3, {"stage": 1})
		var key := "fault." + cause + "."
		var stats := Review.inspect(plan.resolved())
		var id: int = sample[1].size()
		var engine: Dictionary = stats.stages[0].propellants.engines[id]
		check(key + "explained", engine.has("shortages"), true)
		if not engine.has("shortages"):
			continue
		check(key + "cause", engine.shortages.hydrogen.cause, cause)
		check(key + "advice", stats.problems[0].contains("Hydrogen"), true)
		check(key + "balanced", stats.vacuum.trapped_kg, stats.fuel_kg, 1e-8)
		check(key + "unusable", stats.vacuum.dv_mps, 0.0)
		var craft := _configured(plan)
		craft.advance(1.0)
		check(key + "live", craft.propellants().engines[id].shortages, engine.shortages)
		check(key + "uncharged", craft.state.burned_kg, 0.0)
		check(key + "unpowered", craft.state.impulse_ns, 0.0)


func _initialize() -> void:
	for size in SIZES:
		for family in ["sundew", "juniper", "hydrogen", "methane", "oxygen"]:
			var id := "%s_%d" % [family, size]
			check("cryo.catalog." + id, not Catalog.get_part(id).is_empty(), true)
	if not failed:
		for i in SIZES.size():
			var kg: float = [600.0, 1800.0, 6000.0, 21600.0, 72000.0][i]
			_model("sundew_%d" % SIZES[i], "hydrogen", SIZES[i], 6.0, kg)
			_model("juniper_%d" % SIZES[i], "methane", SIZES[i], 3.2, kg)
		_ratings_in_flight()
		_faults()
		_budgets()
		_directions()
		_releases()
		_shared_cutoff()
	print("DONE ", count)
	quit(1 if failed else 0)
