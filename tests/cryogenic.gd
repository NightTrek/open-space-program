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
	print("DONE ", count)
	quit(1 if failed else 0)
