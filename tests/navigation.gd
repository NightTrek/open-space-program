extends SceneTree

const Planner = preload("res://core/navigation/planner.gd")
const Ship = preload("res://core/flight/vehicle.gd")
const KESTREL := {
	"payload_kg": 900.0,
	"stages": [
		{"dry_kg": 3000, "fuel_kg": 20000, "thrust_n": 480000, "exhaust_mps": 3200, "area_m2": 8},
		{"dry_kg": 800, "fuel_kg": 5700, "thrust_n": 105000, "exhaust_mps": 3500, "area_m2": 4}
	]
}
var count := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "NAV-02." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": tolerance}))


func _initialize() -> void:
	burns()
	rollback()
	staged()
	clock_edges()
	timing()
	close_pass()
	meet("outward", 150000, 200000, 600)
	meet("inward", 200000, 150000, 0)
	meet("phasing", 150000, 150000, 500)
	print("DONE ", count)
	quit(1 if failures else 0)


func orbit(altitude := 150000.0, coast := 0.0):
	var ship := Ship.new()
	ship.configure(KESTREL)
	ship.command("target", altitude)
	ship.command("launch")
	ship.advance(500.0 + coast)
	return ship


func node(at: float, east: float, radial: float) -> Dictionary:
	return {"offset_s": at, "tangential_mps": east, "radial_mps": radial}


func burns() -> void:
	var ship = orbit()
	var original: Dictionary = ship.state.duplicate(true)
	var items := [node(5.25, 30, 40), node(60, -55, 0)]
	var preview := Planner.preview(ship, items)
	check("preview", preview.ok, true)
	check("unchanged", ship.state == original, true)
	check("cost", preview.delta_v_mps, 105.0, 1e-10)
	check("fuel", preview.fuel_kg, original.mass_kg * (1.0 - exp(-105.0 / 3500.0)), 1e-8)
	check("duration", preview.duration_s > 60, true)
	check("burns", preview.burns.size(), 2)
	check("samples", preview.path.size() > 2, true)
	var plan := Planner.new()
	check("queue", plan.set_plan(ship, items), true)
	items[0].radial_mps = 0.0
	check("owned", plan.nodes[0].radial_mps, 40.0)
	check("wait", plan.next_offset_s(ship), 5.25, 1e-10)
	var logbook := []
	var note := func(event, at): logbook.append([event, at])
	plan.advance(ship, 5.0, note)
	check("preburn", ship.state.fuel_kg, original.fuel_kg)
	plan.advance(ship, 0.4, note)
	check("burning", plan.active and ship.state.throttle > 0, true)
	check("partial", ship.state.fuel_kg < original.fuel_kg, true)
	check("attitude", ship.state.pitch_deg, rad_to_deg(atan2(30, 40)), 1e-10)
	var backup := Ship.new()
	backup.restore(JSON.parse_string(JSON.stringify(ship.state, "", true, true)))
	var restored := Planner.new()
	check("resume", restored.restore(JSON.parse_string(JSON.stringify(plan.snapshot(), "", true, true)), backup), true)
	check("resume_active", restored.active, true)
	plan.advance(ship, plan.remaining_s(ship), note)
	check("idle", plan.pending(), false)
	check("coast", ship.state.throttle, 0.0)
	check("fuel_residual", ship.state.fuel_kg, preview.final.fuel_kg, 1e-6)
	check("height_residual", ship.state.altitude_m, preview.final.altitude_m, 1e-4)
	check("velocity_residual", ship.state.horizontal_mps, preview.final.horizontal_mps, 1e-6)
	for i in 100:
		restored.advance(backup, 0.25)
	restored.advance(backup, restored.remaining_s(backup))
	check("resume_fuel", backup.state.fuel_kg, ship.state.fuel_kg, 1e-6)
	check("resume_path", backup.state.angle_rad, ship.state.angle_rad, 1e-8)
	check("event_start", logbook[0][1] - original.elapsed_s, 5.25, 1e-8)
	check("event_count", logbook.size(), 4)


func rollback() -> void:
	var ship = orbit()
	var plan := Planner.new()
	plan.set_plan(ship, [node(2.0, 100, 0)])
	var initial := plan.snapshot()
	var before: Dictionary = ship.state.duplicate(true)
	var bad := [[node(-5, 0, 10)], [node(10, 0, NAN)], [{}], [42],
		[node(60, 10, 0), node(30, 20, 0)], [node(5, 50, 0), node(5.1, 50, 0)],
		[node(5, 100000, 0)]]
	for i in bad.size():
		check("reject.%d" % i, plan.set_plan(ship, bad[i]), false)
	check("queue_preserved", plan.snapshot() == initial, true)
	check("fuel_preserved", ship.state == before, true)
	check("bad_save", plan.restore({"schema": 4}, ship), false)
	check("save_atomic", plan.snapshot() == initial, true)
	plan.advance(ship, 3.0)
	plan.cancel(ship)
	check("cutoff", ship.state.throttle, 0.0)
	check("cancel", plan.pending(), false)
	var fuel: float = ship.state.fuel_kg
	plan.advance(ship, 500.0)
	check("no_restart", ship.state.fuel_kg, fuel)
	check("no_steal", fuel < before.fuel_kg, true)


func staged() -> void:
	var three := KESTREL.duplicate(true)
	three.stages.append({"dry_kg": 300, "fuel_kg": 1800, "thrust_n": 39000,
		"exhaust_mps": 3650, "area_m2": 2})
	three.payload_kg = 1200
	var ship := Ship.new()
	ship.configure(three)
	ship.command("launch")
	ship.advance(500.0)
	check("stage.initial", ship.state.stage, 1)
	var before := ship.state.duplicate(true)
	var plan := Planner.new()
	var events := []
	check("stage.plan", plan.set_plan(ship, [node(0, 100, -12)]), true)
	plan.advance(ship, plan.remaining_s(ship), func(event, _at): events.append(event))
	check("stage.finish", ship.state.stage, 2)
	check("stage.events", events, ["Ignition", "Cutoff", "Separation", "Ignition", "Cutoff"])
	check("stage.cost", before.fuel_kg - ship.state.fuel_kg, plan.fuel_kg, 1e-6)
	check("stage.hardware", ship.state.dropped_kg - before.dropped_kg, 800.0, 1e-6)
	check("stage.ledger", before.mass_kg - ship.state.mass_kg, plan.fuel_kg + 800.0, 1e-6)


func clock_edges() -> void:
	var ship = orbit()
	ship.advance(0.004)
	var plan := Planner.new()
	check("fraction.plan", plan.set_plan(ship, [node(0.001, -10.0, 0), node(9.0, 0, 0)]), true)
	check("fraction.start", plan.next_offset_s(ship), Ship.DT - 0.004, 1e-10)
	check("fraction.preview", Planner.preview(ship, plan.nodes).final.tick, ship.state.tick + 1081)
	var before := plan.snapshot()
	var loaded := Planner.new()
	check("fraction.load", loaded.restore(before, ship), true)
	var counterfeit = Planner.clone_ship(ship)
	counterfeit.command("guide")
	counterfeit.state.throttle = 0.0
	check("fraction.mismatched_mode", loaded.restore(before, counterfeit), false)
	check("fraction.atomic", loaded.snapshot() == before, true)
	var bad := before.duplicate(true)
	bad.nodes[0].offset_s = 1.0e307
	check("fraction.out_of_range", loaded.restore(bad, ship), false)
	check("fraction.invalid_epoch", Planner.preview(ship, [], null, NAN).ok, false)
	check("fraction.target", Planner.solve_rendezvous(ship, ship).ok, false)
	var events := []
	plan.advance(ship, plan.remaining_s(ship), func(event, _at): events.append(event))
	check("fraction.events", events, ["Ignition", "Cutoff", "Waypoint"])
	check("fraction.complete", plan.pending(), false)
	check("fraction.idle", plan.snapshot(), {})
	check("fraction.end", ship.state.partial_tick, 0.0, 1e-10)
	var target = Planner.clone_ship(ship)
	target.state.angle_rad += PI
	var estimate := Planner.phasing(ship, target)
	check("coorbital", estimate.get("coorbital", false), true)
	check("no_natural_window", estimate.get("wait_defined", true), false)


func timing() -> void:
	# Two circular orbits from NAV-01. Only this analytic comparison creates
	# synthetic states. Flight, replay and rendezvous tests launch from the sea.
	var a := Ship.new()
	var b := Ship.new()
	a.configure(KESTREL)
	b.configure(KESTREL)
	a.state.altitude_m = 200000.0
	b.state.altitude_m = 800000.0
	a.state.horizontal_mps = sqrt(2.4e13 / 1800000.0)
	b.state.horizontal_mps = sqrt(2.4e13 / 2400000.0)
	var estimate := Planner.phasing(a, b)
	check("phase_method", estimate.ok, true)
	check("departure", estimate.departure_mps, 252.116575093, 1e-7)
	check("arrival", estimate.arrival_mps, 234.577441323, 1e-7)
	check("lead", estimate.required_deg, 32.672240396, 1e-7)
	check("time", estimate.transfer_s, 1951.520842387, 1e-7)
	check("positive_wait", estimate.wait_s > 0, true)
	# Known conjunction at 500 s. Sample cadence is deliberately unrelated.
	for craft in [a, b]:
		craft.state.max_altitude_m = craft.state.altitude_m
		craft.command("coast")
	b.state.angle_rad = (a.state.horizontal_mps / 1800000.0 - b.state.horizontal_mps / 2400000.0) * 500
	var encounter := Planner.closest_approach(a, b, 1320)
	check("interior_epoch", encounter.offset_s, 500.0, Ship.DT)
	check("interior_distance", encounter.distance_m, 600000.0, 1e-4)


func close_pass() -> void:
	var a = orbit()
	var b = orbit(200000.0)
	var s: Dictionary = a.state.duplicate(true)
	var t: Dictionary = b.state.duplicate(true)
	var shortest := Planner.closest_approach(a, b, 7200)
	check("encounter", shortest.ok, true)
	check("closer", shortest.distance_m <= Planner.relative(a, b).distance_m, true)
	check("inside", shortest.offset_s >= 0 and shortest.offset_s <= 7200, true)
	check("source_safe", s == a.state and t == b.state, true)


func meet(tag: String, a: float, b: float, lead: float) -> void:
	var ship = orbit(a)
	var target = orbit(b, lead)
	var before: Dictionary = ship.state.duplicate(true)
	var other: Dictionary = target.state.duplicate(true)
	var solution := Planner.solve_rendezvous(ship, target)
	check(tag + ".solution", solution.reason, "")
	if not solution.ok:
		return
	check(tag + ".preview_safe", ship.state == before and target.state == other, true)
	check(tag + ".nonzero_propellant", solution.fuel_kg > 0.0, true)
	check(tag + ".corrected", solution.miss_m < 0.5, true)
	var plan := Planner.new()
	check(tag + ".setup", plan.set_plan(ship, solution.nodes), true)
	plan.advance(ship, solution.duration_s)
	target.advance(solution.duration_s)
	var actual := Planner.relative(ship, target)
	check(tag + ".separation", actual.distance_m, 1000.0, 0.5)
	check(tag + ".matched_mps", actual.relative_mps, 0.0, 0.005)
	check(tag + ".fuel", before.fuel_kg - ship.state.fuel_kg, solution.fuel_kg, 1e-6)
	check(tag + ".orbit", ship.state.phase, "orbit")
	check(tag + ".clock", ship.state.elapsed_s - before.elapsed_s, solution.duration_s, 1e-7)
	check(tag + ".preview_clock", solution.final.tick, ship.state.tick)
	check(tag + ".preview_fuel", solution.final.fuel_kg, ship.state.fuel_kg, 1e-6)
	check(tag + ".preview_path", solution.final.altitude_m, ship.state.altitude_m, 1e-4)
	check(tag + ".clearance", solution.closest.distance_m >= 999.0, true)
