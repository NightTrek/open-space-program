extends SceneTree
## SIM-02 • Independent numerical references for separate tanks and shared feeds.
const Catalog := preload("res://core/parts/catalog.gd")
const Plan := preload("res://core/drafting/plan.gd")
const Review := preload("res://core/drafting/review.gd")
const Craft := preload("res://core/rigid/craft.gd")
const Drive := preload("res://core/maneuvers/drive.gd")
const Bench := preload("res://tools/bench_solver.gd")
const SPACE := {"position_m": [0.0, 1800000.0, 0.0],
	"environment": {"mu": 0.0, "density_kg_m3": 0.0, "pressure_pa": 0.0}}
const PAIR := ["pod", "ethanol_160", "oxygen_160", "cinderleaf_160"]
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected if tolerance == 0.0 else absf(actual - expected) <= tolerance
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "PROPELLANTS." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}, "", true, true))


func _legacy() -> void:
	# Observations on the unmodified solver at t = 3 s, 120 ticks per second.
	for sample in [
		["spire", 1600023.510810725, 13.387777459137453, 421.5000039588, 1224899.8009498466],
		["swift", 1600001.7947575366, 0.00030902033880329804, 0.6832422734658673, 31426.41222252199]
	]:
		var craft := Bench.specimen(sample[0])
		craft.advance(3.0)
		var s := craft.state
		check(sample[0] + ".position", s.position_m[1], sample[1], 1e-6)
		check(sample[0] + ".velocity", s.velocity_mps[1], sample[2], 1e-7)
		check(sample[0] + ".burned", s.burned_kg, sample[3], 1e-9)
		check(sample[0] + ".impulse", s.impulse_ns, sample[4], 1e-6)


func _stack(ids: Array) -> Plan:
	var plan := Plan.new()
	for id in ids:
		if not plan.place(id, plan.selected):
			return null
	return plan


func _configured(plan: Plan, hz := 120) -> Craft:
	var craft := Craft.new()
	if not craft.configure(plan.resolved(), SPACE.merged({"hz": hz})):
		return null
	craft.stage()
	craft.command("throttle", 1.0)
	return craft


func _ratings() -> void:
	for sample in [
		["bellvine_125", "ethanol", "nitrous", 56100.0, 2550.0, 0.065, 0.045],
		["cinderleaf_160", "ethanol", "oxygen", 157500.0, 3150.0, 0.085, 0.095],
		["highwind_160", "propane", "oxygen", 168000.0, 3500.0, 0.153, 0.18]
	]:
		var id: String = sample[0]
		var motor := Catalog.get_part(id)
		for species in ["ethanol", "nitrous", "propane", "oxygen"]:
			var tank := Catalog.get_part(species + "_160")
			check(id + ".supply." + species, Catalog.compatible(tank, motor), species in [sample[1], sample[2]])
		check(id + ".sealed", Catalog.compatible(Catalog.get_part("drum"), motor), false)
		var vac := Catalog.performance(motor, 0.0)
		var part := Catalog.performance(motor, 0.5 * Catalog.P0, 0.25)
		check(id + ".thrust", vac.thrust_n, sample[3])
		check(id + ".exhaust", vac.exhaust_mps, sample[4])
		check(id + ".pressure", part.thrust_n, sample[3] * 0.25 * (1.0 - 0.5 * sample[5]), 1e-7)
		check(id + ".partial", part.flow_kg_s, 0.25 * sample[3] / sample[4] * (1.0 + 0.75 * sample[6]), 1e-10)


func _missing() -> void:
	for fixture in [
		["wrong", ["pod", "ethanol_160", "nitrous_160", "cinderleaf_160"]],
		["sealed", ["pod", "ethanol_160", "drum", "cinderleaf_160"]],
		["empty", PAIR], ["isolated", PAIR]
	]:
		var plan := _stack(fixture[1])
		var id: String = fixture[0]
		if id == "empty":
			plan.edit(3, {"fill": 0.0})
		if id == "isolated":
			plan.edit(3, {"enabled": false})
		var forecast := Review.inspect(plan.resolved())
		check(id + ".no_thrust", forecast.thrust_n, 0.0)
		check(id + ".warning", " ".join(forecast.problems).to_lower().contains("oxygen"), true)
		var craft := _configured(plan)
		var loaded: float = craft.state.fuel_kg
		craft.advance(1.0)
		check(id + ".starved", craft.state.starved, true)
		check(id + ".no_flow", craft.state.fuel_kg, loaded)
		check(id + ".no_impulse", craft.state.impulse_ns, 0.0)
		check(id + ".no_budget", Drive.read(craft).usable_kg, 0.0)


func _end_of_burn() -> void:
	# 20 kg/s ethanol, 30 kg/s oxygen. Exactly 0.125 effective seconds.
	for hz in [30, 120, 144]:
		for limited in ["ethanol", "oxygen"]:
			var name := "%s.%d." % [limited, hz]
			var plan := _stack(PAIR)
			plan.edit(2, {"fill": (2.5 if limited == "ethanol" else 10.0) / 1200.0})
			plan.edit(3, {"fill": (3.75 if limited == "oxygen" else 15.0) / 1800.0})
			var forecast := Review.inspect(plan.resolved(), 0.0, 0.0)
			check(name + "cutoff", forecast.burn_s, 0.125, 1e-13)
			var craft := _configured(plan, hz)
			var mass: float = craft.state.mass_kg
			check(name + "usable", Drive.read(craft).usable_kg, 6.25, 1e-12)
			var events := []
			craft.advance(2.0, func(kind, at): events.append([kind, at]))
			var s := craft.state
			check(name + "one_event", events.size(), 1)
			if not events.is_empty():
				var t: float = events[0][1]
				check(name + "inside_tick", t * hz != floorf(t * hz), true)
				check(name + "integral", 1.095 * (t - 0.24 * (1.0 - exp(-t / 0.24))) -
					0.095 * (t - 0.48 * (1.0 - exp(-t / 0.24)) + 0.12 * (1.0 - exp(-2.0 * t / 0.24))),
					0.125, 1e-11)
				check(name + "impulse", s.impulse_ns, 157500.0 * (t - 0.24 * (1.0 - exp(-t / 0.24))), 1e-6)
			check(name + "spent", s.burned_kg, 6.25, 1e-10)
			check(name + "ethanol_left", s.parts[1].fuel_kg, 0.0 if limited == "ethanol" else 7.5, 1e-10)
			check(name + "oxygen_left", s.parts[2].fuel_kg, 0.0 if limited == "oxygen" else 11.25, 1e-10)
			check(name + "conservation", s.mass_kg + s.burned_kg, mass, 1e-9)
			check(name + "off", s.thrust_n, 0.0)
			check(name + "starved", s.starved, true)


# Analytical integral of q and q squared for a cold motor driven at constant command.
func _duty(time: float, tau: float, loss: float, setting := 1.0) -> float:
	var first := time - tau * (1.0 - exp(-time / tau))
	var second := 2.0 * first - time + 0.5 * tau * (1.0 - exp(-2.0 * time / tau))
	return (1.0 + loss) * setting * first - loss * setting * setting * second


func _precision() -> void:
	# A balanced load stays balanced in the instruments after repeated
	# floating-point tank draws, even if the last bits differ.
	var plan := _stack(PAIR)
	var craft := _configured(plan)
	craft.advance(1.0)
	var sensors := craft.propellants()
	check("precision.balanced_motor", sensors.engines[4].limiting, ["ethanol", "oxygen"])
	check("precision.balanced_stage", sensors.limiting, ["ethanol", "oxygen"])

	# Very small residuals exercise the same cold-start integral near zero.
	# In this limit flow is linear in time and exhaust tends to ve/(1+k).
	plan.edit(2, {"fill": 1e-20})
	craft = _configured(plan)
	var events := []
	craft.advance(1.0 / 120.0, func(kind, at): events.append([kind, at]))
	check("precision.one_stop", events.size(), 1)
	var spent := craft.state.burned_kg as float
	check("precision.residual", spent / 3e-17, 1.0, 1e-12)
	if events and spent > 0.0:
		var time := sqrt(2.0 * 0.24 * 3e-17 / (50.0 * 1.095))
		check("precision.instant", events[0][1] / time, 1.0, 1e-9)
		check("precision.exhaust", craft.state.impulse_ns / spent, 3150.0 / 1.095, 1e-6)


func _sharing() -> void:
	var plan := _stack(["pod", "ethanol_160", "ethanol_160", "oxygen_160", "oxygen_160",
		"cinderleaf_160", "cinderleaf_160"])
	plan.edit(3, {"fill": 0.5})
	plan.edit(4, {"fill": 0.25})
	var craft := _configured(plan)
	var estimate := Review.inspect(plan.resolved())
	check("twin.first_cutoff", estimate.burn_s, 37.5, 1e-10)
	check("twin.rated_flow", estimate.flow_kg_s, 100.0, 1e-10)
	check("twin.usable", Drive.read(craft).usable_kg, 3750.0, 1e-10)
	craft.advance(1.0)
	var s := craft.state
	var expected := 100.0 * _duty(1.0, 0.24, 0.095)
	check("twin.spent", s.burned_kg, expected, 1e-9)
	check("twin.fuel_sharing", s.parts[1].fuel_kg, s.parts[2].fuel_kg * 2.0, 1e-10)
	check("twin.oxidizer_sharing", s.parts[3].fuel_kg, s.parts[4].fuel_kg / 4.0, 1e-10)
	check("twin.fuel", s.parts[1].fuel_kg + s.parts[2].fuel_kg, 1800.0 - expected * 0.4, 1e-9)
	check("twin.oxidizer", s.parts[3].fuel_kg + s.parts[4].fuel_kg, 2250.0 - expected * 0.6, 1e-9)
	var read := craft.propellants()
	check("twin.connections", read.engines[6].tanks, [2, 3, 4, 5])
	check("twin.limit", read.limiting, ["oxygen"])
	check("twin.connected", read.engines[7].available_kg, 3750.0 - expected, 1e-8)
	check("twin.live", read.flow_kg_s.ethanol + read.flow_kg_s.oxygen, s.flow_kg_s, 1e-9)
	check("twin.ratio", read.flow_kg_s.oxygen / read.flow_kg_s.ethanol, 1.5, 1e-12)
	read.engines[6].tanks.clear()
	read.contents_kg.oxygen = 0.0
	check("twin.immutable", craft.propellants().engines[6].tanks, [2, 3, 4, 5])
	check("twin.detached", craft.propellants().contents_kg.oxygen, 2250.0 - expected * 0.6, 1e-9)


func _competing() -> void:
	var mixed := _stack(["pod", "ethanol_160", "oxygen_160", "propane_160",
		"highwind_160", "cinderleaf_160"])
	var t := 0.237
	var cane := 20.0 * _duty(t, 0.24, 0.095)
	var gas := 12.0 * _duty(t, 0.46, 0.18)
	var oxygen := cane * 1.5 + gas * 3.0
	mixed.edit(3, {"fill": oxygen / 1800.0})
	var craft := _configured(mixed)
	var estimate := Review.inspect(mixed.resolved(), 0.0, 0.0)
	check("mixed.shared_cutoff", estimate.burn_s, oxygen / 66.0, 1e-12)
	check("mixed.usable", Drive.read(craft).usable_kg, oxygen * 98.0 / 66.0, 1e-12)
	var events := []
	craft.advance(1.0, func(kind, at): events.append([kind, at]))
	check("mixed.one_event", events.size(), 1)
	if events:
		check("mixed.instant", events[0][1], t, 1e-10)
	var s := craft.state
	check("mixed.oxygen", s.parts[2].fuel_kg, 0.0)
	check("mixed.ethanol", s.parts[1].fuel_kg, 1200.0 - cane, 1e-9)
	check("mixed.propane", s.parts[3].fuel_kg, 600.0 - gas, 1e-9)
	check("mixed.spent", s.burned_kg, oxygen + gas + cane, 1e-9)
	check("mixed.all_stopped", s.thrust_n, 0.0)
	check("mixed.missing", craft.propellants().missing, ["oxygen"])

	# Starve one motor mid-tick. Its neighbour must finish that same tick
	# and keep drawing oxygen. The preview counts only one shared store.
	mixed.edit(3, {"fill": 1.0})
	mixed.edit(2, {"fill": cane / 1200.0})
	craft = _configured(mixed)
	check("mixed.reserve", Drive.read(craft).usable_kg, cane + 1800.0 + (1800.0 - 1.5 * cane) / 3.0, 1e-9)
	craft.advance(1.0)
	s = craft.state
	var longer := 12.0 * _duty(1.0, 0.46, 0.18)
	check("mixed.exhausted", s.parts[1].fuel_kg, 0.0)
	check("mixed.remaining", s.parts[2].fuel_kg, 1800.0 - 1.5 * cane - 3.0 * longer, 1e-8)
	check("mixed.continues", s.parts[3].fuel_kg, 600.0 - longer, 1e-8)
	check("mixed.only_running", s.thrust_n, 168000.0 * (1.0 - exp(-1.0 / 0.46)), 1e-7)
	check("mixed.starved", s.starved, true)
	check("mixed.other_feed", craft.propellants().missing, ["ethanol"])
	check("mixed.no_waste", craft.propellants().engines[6].flow_kg_s, {})


func _stage() -> void:
	for collar in ["split_160", "flume_160"]:
		var plan := _stack(["pod", "ethanol_160", "cinderleaf_160", collar, "oxygen_160",
			"propane_160", "highwind_160"])
		plan.edit(4, {"stage": 1})
		plan.edit(7, {"stage": 1})
		var estimate := Review.inspect(plan.resolved())
		var open: bool = collar == "flume_160"
		check(collar + ".estimate", estimate.thrust_n > 0.0, open)
		check(collar + ".no_phantom_mass", estimate.stages[1].mass_kg,
			700.0 + 87.0 + 255.0 + (0.0 if open else 1200.0), 1e-9)
		check(collar + ".no_feed_after_release", estimate.stages[1].thrust_n, 0.0)
		var craft := _configured(plan)
		var initial: float = craft.state.mass_kg
		craft.advance(0.5)
		check(collar + ".flows", craft.state.thrust_n > 0.0, open)
		var upper: float = craft.state.parts[1].fuel_kg
		var lower: float = craft.state.parts[4].fuel_kg
		var released := craft.stage()
		check(collar + ".release", released.size(), 1)
		if released.is_empty():
			continue
		var fragment: Craft = released[0]
		check(collar + ".retained", craft.state.parts[1].fuel_kg, upper)
		check(collar + ".released", fragment.state.parts[1].fuel_kg, lower)
		check(collar + ".lost_supply", craft.propellants().missing, ["oxygen"])
		check(collar + ".fragment_inputs", fragment.propellants().engines[7].stock_kg.oxygen, lower)
		craft.advance(0.5)
		fragment.advance(0.5)
		check(collar + ".inactive", craft.state.thrust_n, 0.0)
		check(collar + ".independent", fragment.state.thrust_n > 0.0, true)
		check(collar + ".no_cross_draw", craft.state.parts[1].fuel_kg, upper)
		check(collar + ".mass", craft.state.mass_kg + fragment.state.mass_kg +
			craft.state.burned_kg + fragment.state.burned_kg, initial, 1e-8)
		for vessel in [craft, fragment]:
			var copy := Craft.new()
			check(collar + (".restore_upper" if vessel == craft else ".restore_lower"),
				copy.restore(vessel.snapshot()) and copy.propellants() == vessel.propellants(), true)


func _restart() -> void:
	var craft := _configured(_stack(PAIR))
	craft.command("throttle", 0.35)
	craft.advance(0.137)
	var saved := craft.snapshot()
	var twin := Craft.new()
	check("reload.partial", twin.restore(saved), true)
	check("reload.phase", twin.state.partial_tick > 0.0, true)
	craft.advance(0.863)
	twin.advance(0.863)
	check("reload.same_state", var_to_bytes(craft.snapshot()) == var_to_bytes(twin.snapshot()), true)
	check("reload.same_flow", twin.propellants() == craft.propellants(), true)
	check("reload.partial_load", craft.state.burned_kg, 50.0 * _duty(1.0, 0.24, 0.095, 0.35), 1e-9)
	craft.command("throttle", 0.0)
	craft.advance(0.1)
	check("cut.spool", craft.state.thrust_n > 0.0 and craft.state.flow_kg_s > 0.0, true)
	craft.command("cut")
	var left: float = craft.state.fuel_kg
	craft.advance(1.0)
	check("cut.zero", craft.state.thrust_n, 0.0)
	check("cut.held", craft.state.fuel_kg, left)
	craft.command("throttle", 1.0)
	craft.advance(0.5)
	check("restart.burn", craft.state.thrust_n > 0 and craft.state.fuel_kg < left, true)
	var current := craft.snapshot()
	var damage := current.duplicate(true)
	damage.parts[2].fuel_kg = 1801.0
	check("restart.reject", craft.restore(damage), false)
	check("restart.atomic", var_to_bytes(current) == var_to_bytes(craft.snapshot()), true)
	var old := Bench.specimen("spire")
	var legacy := old.snapshot()
	legacy.erase("analysis")
	check("reload.legacy", twin.restore(legacy), true)
	var read := twin.propellants()
	check("reload.legacy_components", read.contents_kg.kerosene + read.contents_kg.oxygen, 25700.0, 1e-9)
	check("reload.legacy_ratio", read.contents_kg.oxygen / read.contents_kg.kerosene, 2.6, 1e-12)
	check("reload.legacy_usable", read.usable_kg, 20000.0)


func _initialize() -> void:
	_legacy()
	for id in ["bellvine_125", "cinderleaf_160", "highwind_160", "ethanol_160", "propane_160",
			"nitrous_160", "oxygen_160", "flume_160"]:
		check("catalog." + id, not Catalog.get_part(id).is_empty(), true)
	if not failed:
		_ratings()
		_missing()
		_end_of_burn()
		_precision()
		_sharing()
		_competing()
		_stage()
		_restart()
	print("DONE ", count)
	quit(1 if failed else 0)
