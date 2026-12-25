extends SceneTree

const Route = preload("res://core/routes/route.gd")
const Paths = preload("res://core/routes/paths.gd")
const Stages = preload("res://core/routes/stages.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const Yard = preload("res://core/yard/yard.gd")

var failures := 0
var count := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = is_finite(actual) and absf(actual - expected) <= tolerance
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "ROUTES." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": tolerance}))


func _initialize() -> void:
	engineering()
	conics()
	windows()
	stages()
	field_trip()
	outer_trip()
	rejections()
	print("DONE ", count)
	quit(1 if failures else 0)


func engineering() -> void:
	var ship := Vehicle.new()
	var route := Route.new()
	var design := Route.carrier("filters")
	check("yard.valid", Yard.valid(design), true)
	check("vehicle.valid", ship.configure(design), true)
	check("deck.reject", route.preview(ship, "skein", 0.0).ok, false)
	var before: float = ship.state.mass_kg
	check("lander.attach", route.fit_lander(ship), true)
	check("lander.weight", ship.state.mass_kg, before + 1120.0)
	check("lander.original", design.payload_kg, 900)
	ship.command("launch")
	ship.advance(1500)
	check("vehicle.orbit", ship.state.phase, "orbit")
	var initial := ship.state.duplicate(true)
	var plan := route.preview(ship, "skein", 1500.0)
	check("preview.valid", plan.ok, true)
	check("preview.pure", ship.state == initial, true)
	check("preview.elapsed", plan.arrival_s, 1500.0 + plan.wait_s + plan.travel_s, 1e-8)
	check("skein.start", route.begin(ship, "skein", 1500.0), true)
	check("skein.advance", route.advance_to(ship, plan.arrival_s), true)
	check("skein.body", route.state.body, "skein")
	check("skein.phase", route.state.phase, "parking")
	check("skein.descent", route.descend(ship), true)
	check("skein.land", route.advance_to(ship, route.state.plan.arrival_s), true)
	check("skein.handoff", route.state.phase, "surface")
	check("skein.ascent", route.ascend(ship, 600.0, route.state.lander.fuel_kg - 20.0), true)
	check("skein.return", route.advance_to(ship, route.state.plan.arrival_s), true)
	check("skein.rendezvous", route.state.phase, "parking")
	check("vela.start", route.begin(ship, "vela", route.state.clock_s), true)
	check("vela.advance", route.advance_to(ship, route.state.plan.arrival_s), true)
	check("vela.home", route.active(), false)
	check("vela.captured", ship.state.phase, "orbit")


func circular_ship(height := 150000.0) -> Vehicle:
	var ship := Vehicle.new()
	ship.configure(Route.carrier())
	var s := ship.state.duplicate(true)
	s.altitude_m = height
	s.max_altitude_m = height
	s.horizontal_mps = sqrt(Vehicle.MU / (Vehicle.RADIUS + height))
	s.phase = "orbit"
	s.angle_rad = 0.41
	ship.restore(s)
	return ship


func conics() -> void:
	var ship := circular_ship()
	var r := Route.new()
	var x := r.preview(ship, "skein", 1500)
	# Independent fixture from the endpoint energy and local angular momentum
	# equations, R_patch = 6.8e6 * (1.35e11/2.4e13)^0.4.
	check("analytic.patch.radius", Paths.sphere("skein"), 856165.8940350951, 1e-7)
	check("analytic.departure", x.depart_mps, 948.460387302028, 1e-7)
	check("analytic.capture", x.capture_mps, 329.819175879558, 1e-7)
	check("analytic.moon.phase", x.wait_s, 3404.35240806426, 1e-7)
	check("analytic.moon.coast", x.travel_s, 6606.56287226343, 1e-7)
	check("analytic.moon.burn", x.total_mps, x.depart_mps + x.capture_mps, 1e-8)
	var cruise: Dictionary = x.segments[1]
	var mu := Vehicle.MU
	var duration: float = cruise.end_s - cruise.start_s
	check("analytic.period", duration, PI * sqrt(cruise.a_m ** 3 / mu), 1e-8)
	var initial: Dictionary = Route.sample(x, cruise.start_s, "vela")
	var p := Route.sample(x, cruise.start_s + duration / 3.0, "vela")
	check("analytic.energy", 0.5 * p.speed_mps ** 2 - mu / p.radius_m, -mu / (2 * cruise.a_m), 1e-6)
	check("analytic.momentum", p.horizontal_mps * p.radius_m, initial.horizontal_mps * initial.radius_m, 1e-5)
	check("analytic.current", r.begin(ship, "skein", 1500), true)
	check("analytic.at.departure", r.advance_to(ship, x.departure_s), true)
	check("analytic.departure.boost", ship.state.horizontal_mps, initial.horizontal_mps, 1e-7)
	check("analytic.capture.unpaid", ship.state.fuel_kg > x.remaining_kg, true)
	check("analytic.at.capture", r.advance_to(ship, x.arrival_s), true)
	check("analytic.capture.paid", ship.state.fuel_kg, x.remaining_kg, 1e-7)
	var moon := Route.ephemeris("skein", x.arrival_s, "vela")
	var relative := r.position(x.arrival_s, "skein")
	check("analytic.moon.distance", moon.radius_m, 6800000.0, 1e-7)
	check("analytic.park.altitude", relative.altitude_m, 30000.0, 1e-7)
	check("analytic.park.speed", relative.speed_mps, sqrt(1.35e11 / 330000.0), 1e-7)
	var first := Route.ephemeris("orra", 0)
	var quarter := Route.ephemeris("orra", 0.5 * PI / Paths.rate("orra"))
	check("analytic.planet.east", quarter.y_m, first.x_m, 1e-4)
	check("analytic.planet.north", quarter.x_m, -first.y_m, 1e-4)
	check("analytic.unspecified", Route.ephemeris("missing", 0), {})
	var y := Route.new().preview(circular_ship(), "orra", 1500)
	check("analytic.planet.coast", y.travel_s, 8842114.91841367, 1e-6)
	check("analytic.planet.phase", y.wait_s, 1944711.33558505, 1e-6)
	check("analytic.planet.departure", y.depart_mps, 1538.9339179369772, 1e-7)
	check("analytic.planet.capture", y.capture_mps, 469.2577642797921, 1e-7)
	check("analytic.phasing.charged", y.total_mps, y.phase_mps + y.depart_mps + y.capture_mps, 1e-7)
	check("analytic.phase.next", y.window_period_s, TAU / absf(Paths.rate("vela") - Paths.rate("orra")), 1e-7)


func stages() -> void:
	var s := circular_ship().state
	var original: float = s.mass_kg
	var first: Dictionary = s.design.stages[0]
	var second: Dictionary = s.design.stages[1]
	var first_dv: float = first.exhaust_mps * log(original / (original - first.fuel_kg))
	var after: float = original - first.fuel_kg - first.dry_kg
	var burn := Stages.spend(s, first_dv + 225.0)
	check("stages.count", burn.stages.size(), 2)
	check("stages.first", burn.stages[0].fuel_kg, first.fuel_kg, 1e-8)
	check("stages.stage", s.stage, 1)
	check("stages.second", s.mass_kg, after * exp(-225.0 / second.exhaust_mps), 1e-8)
	check("stages.dropped", s.dropped_kg, first.dry_kg, 1e-8)
	check("stages.mass", s.mass_kg + s.burned_kg + s.dropped_kg, original, 1e-8)
	check("stages.persist", Vehicle.new().restore(s), true)


func clone(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func checkpoint(id: String, route: Route, ship: Vehicle, epoch: float) -> void:
	var x := Route.new()
	var v := Vehicle.new()
	var record: Dictionary = clone(route.snapshot())
	check(id + ".vehicle", v.restore(clone(ship.state)), true)
	check(id + ".restore", x.restore(record, v, epoch), true)
	check(id + ".phase", x.state.phase, route.state.phase)
	check(id + ".left", x.time_left(), route.time_left(), 1e-7)
	check(id + ".lander", x.lander_kg(), route.lander_kg(), 1e-7)
	if route.active():
		var a := x.carrier_position(epoch, "vela")
		var b := route.carrier_position(epoch, "vela")
		check(id + ".east", a.get("x_m", -1.0), b.x_m, 0.001)
		check(id + ".north", a.get("y_m", -1.0), b.y_m, 0.001)
	# Continue the live trip with the restored version, rather than only
	# checking a round trip through two fresh objects.
	if not route.restore(record, ship, epoch):
		check(id + ".live_restore", false, true)


func crossing(id: String, plan: Dictionary) -> void:
	for i in range(1, plan.segments.size()):
		var a: Dictionary = plan.segments[i - 1]
		var b: Dictionary = plan.segments[i]
		var frame: String = plan.get("parent", "skein")
		var left := Paths.on_leg(a, a.end_s, frame)
		var right := Paths.on_leg(b, b.start_s, frame)
		var label := "%s.%d." % [id, i]
		check(label + "same_time", a.end_s, b.start_s, 1e-7)
		check(label + "x", left.x_m, right.x_m, 0.001)
		check(label + "y", left.y_m, right.y_m, 0.001)
		if a.primary != b.primary:
			check(label + "vx", left.vx_mps, right.vx_mps, 0.000001)
			check(label + "vy", left.vy_mps, right.vy_mps, 0.000001)


func partition(id: String, route: Route, ship: Vehicle) -> void:
	var direct := Route.new()
	var reference := Vehicle.new()
	reference.restore(ship.state)
	check(id + ".direct_restore", direct.restore(route.snapshot(), reference, route.state.clock_s), true)
	var plan: Dictionary = route.state.plan
	var end: float = plan.arrival_s
	check(id + ".whole", direct.advance_to(reference, end), true)
	crossing(id + ".segment", plan)
	for i in plan.segments.size():
		var leg: Dictionary = plan.segments[i]
		var mid: float = leg.start_s + (leg.end_s - leg.start_s) * 0.53
		if mid <= route.state.clock_s:
			continue
		check("%s.leg.%d" % [id, i], route.advance_to(ship, mid), true)
		check("%s.kind.%d" % [id, i], route.state.leg, leg.kind)
		checkpoint("%s.persist.%d" % [id, i], route, ship, mid)
	check(id + ".split", route.advance_to(ship, end), true)
	check(id + ".equal.phase", route.state.phase, direct.state.phase)
	for key in ["fuel_kg", "mass_kg", "stage_fuel_kg", "dropped_kg", "burned_kg", "elapsed_s",
			"altitude_m", "angle_rad", "vertical_mps", "horizontal_mps"]:
		var tolerance := 0.001 if key == "altitude_m" else 1e-7
		check(id + ".equal." + key, ship.state[key], reference.state[key], tolerance)
	checkpoint(id + ".end", route, ship, end)


func field_trip() -> void:
	var ship := Vehicle.new()
	var route := Route.new()
	ship.configure(Route.carrier("filters"))
	check("freight.attach", route.fit_lander(ship, 600.0, 640.0), true)
	var wet: float = ship.state.mass_kg
	ship.command("launch")
	var t := 1500.003
	ship.advance(t)
	check("freight.orbit", ship.state.phase, "orbit")
	check("freight.partial_tick", ship.state.partial_tick, 0.36, 1.0e-8)
	check("freight.begin", route.begin(ship, "skein", t), true)
	partition("freight.out", route, ship)
	var carrier_with_lander: float = ship.state.mass_kg
	var descent := route.preview_descent(300, 200)
	check("freight.thrust", descent.max_thrust_n < 4500.0, true)
	check("freight.descent", route.descend(ship, 300, 200), true)
	check("freight.detached", route.detached_cargo_kg(), 200.0)
	check("freight.carrier", ship.state.design.payload_kg, 700.0, 1e-7)
	check("freight.held", ship.state.mass_kg, carrier_with_lander - 1440.0, 1e-7)
	partition("freight.descent", route, ship)
	var local := route.position(route.state.clock_s, "skein")
	check("freight.height", local.altitude_m, 90.0, 1e-7)
	check("freight.sink", local.vertical_mps, -5.0, 1e-7)
	check("freight.horizontal", local.horizontal_mps, 0.0, 1e-7)
	check("freight.dry", route.state.lander.dry_kg, 800.0)
	check("freight.fuel", route.state.lander.fuel_kg, descent.remaining_kg, 1e-7)
	# Surface fixture accounts for 150 kg sold, a 65 kg rover and 5 kg
	# beacon left behind, one 0.8 kg sample collected and 20 kg burned.
	var fuel: float = route.state.lander.fuel_kg - 20.0
	var dry: float = 800.0 - 150.0 - 65.0 - 5.0 + 0.8
	var end_surface: float = route.state.clock_s + 480.3
	check("freight.wait", route.advance_to(ship, end_surface), true)
	checkpoint("freight.surface", route, ship, end_surface)
	check("freight.fuel_invention", route.ascend(ship, dry, fuel + 21.0), false)
	check("freight.ascent", route.ascend(ship, dry, fuel, 11.85, 90.08, 0.2, 43.0, 300.0, 50.0), true)
	var ascent: Dictionary = route.state.plan
	check("freight.rendezvous", ascent.phase_mps > 0.0, true)
	check("freight.held_return", route.detached_cargo_kg(), 50.0)
	var finish: float = ascent.arrival_s
	var approach := Paths.on_leg(ascent.segments[-1], finish, "skein")
	var carrier := route.carrier_position(finish, "skein")
	check("freight.rejoin_x", approach.x_m, carrier.x_m, 0.001)
	check("freight.rejoin_y", approach.y_m, carrier.y_m, 0.001)
	partition("freight.ascent", route, ship)
	check("freight.dry_return", route.state.lander.dry_kg, 530.8, 1e-7)
	check("freight.accounted", route.lander_kg(), 530.8 + ascent.remaining_kg, 1e-7)
	check("freight.payload", ship.state.design.payload_kg, 750.0 + route.lander_kg(), 1e-7)
	check("freight.depart", route.begin(ship, "vela", finish), true)
	partition("freight.home", route, ship)
	check("freight.orbit_return", ship.state.phase, "orbit")
	check("freight.elapsed", ship.state.elapsed_s + ship.state.partial_tick * Vehicle.DT, route.state.clock_s, 1e-7)
	var lost := 150.0 + 65.0 + 5.0 - 0.8 + 640.0 - float(route.state.lander.fuel_kg)
	check("freight.conserved", ship.state.mass_kg + ship.state.dropped_kg + ship.state.burned_kg, wet - lost, 1e-6)


func outer_trip() -> void:
	var ship := Vehicle.new()
	var route := Route.new()
	ship.configure(Route.carrier("filters"))
	var wet: float = ship.state.mass_kg
	ship.command("target", 200000.0)
	ship.command("launch")
	ship.advance(1500.007)
	var epoch := 2400.007 # vessel launched 900 seconds after the world began
	check("orra.orbit", ship.state.phase, "orbit")
	check("orra.begin", route.begin(ship, "orra", epoch), true)
	check("orra.epoch", route.state.clock_offset_s, -900.0, 1e-7)
	partition("orra.out", route, ship)
	check("orra.parking", route.state.body, "orra")
	check("orra.altitude", route.position(route.state.clock_s, "orra").altitude_m, 100000.0, 1e-6)
	var sale := ship.state.duplicate(true)
	sale.design.payload_kg -= 150.001
	sale.mass_kg -= 150.001
	check("orra.sale", ship.restore(sale), true)
	var leave: float = route.state.clock_s + 30000
	check("orra.port_time", route.advance_to(ship, leave), true)
	checkpoint("orra.sale", route, ship, leave)
	check("orra.turn_back", route.begin(ship, "vela", leave), true)
	partition("orra.in", route, ship)
	check("orra.return", ship.state.phase, "orbit")
	check("orra.reserve", ship.state.fuel_kg > 0, true)
	check("orra.elapsed", ship.state.elapsed_s + ship.state.partial_tick * Vehicle.DT, route.state.clock_s - 900.0, 1e-7)
	check("orra.conserved", ship.state.mass_kg + ship.state.dropped_kg + ship.state.burned_kg, wet - 150.001, 1e-6)
	check("orra.return_command", ship.command("return"), true)
	ship.advance(4500.0)
	check("orra.recovery", ship.state.phase, "landed")


func rejections() -> void:
	var ship := circular_ship()
	var route := Route.new()
	check("reject.bad_time", route.preview(ship, "skein", INF).ok, false)
	check("reject.invalid_body", route.begin(ship, "nowhere", 0.0), false)
	check("reject.airborne_fit", route.fit_lander(ship), false)
	check("reject.no_lander", route.descend(ship), false)
	check("reject.no_surface", route.ascend(ship, 600.0, 400.0), false)
	var fuel_free := ship.state.duplicate(true)
	fuel_free.stage = fuel_free.design.stages.size()
	fuel_free.dropped_kg = fuel_free.mass_kg - fuel_free.design.payload_kg
	fuel_free.mass_kg = fuel_free.design.payload_kg
	fuel_free.stage_fuel_kg = 0.0
	fuel_free.fuel_kg = 0.0
	var pod := Vehicle.new()
	check("reject.pod", pod.restore(fuel_free), true)
	var before := pod.state.duplicate(true)
	var preview := route.preview(pod, "skein", 0.0)
	check("reject.no_engine", preview.ok, false)
	check("reject.deficit", preview.margin_mps < 0 and preview.reason != "", true)
	check("reject.no_go", route.begin(pod, "skein", 0.0), false)
	check("reject.pure", pod.state == before, true)
	check("reject.control", route.begin(ship, "skein", 0.0), true)
	check("reject.reentry", route.begin(ship, "orra", 0.0), false)
	check("reject.rewind", route.advance_to(ship, -1.0), false)
	check("reject.nonfinite", route.advance_to(ship, NAN), false)
	var snapshot := route.snapshot()
	for key in ["phase", "clock_s", "schema", "origin", "command"]:
		var bad := snapshot.duplicate(true)
		bad[key] = null
		check("reject." + key, route.restore(bad, ship, 0.0), false)
	var corrupt := snapshot.duplicate(true)
	corrupt.origin.vehicle.mass_kg += 1.0
	check("reject.corrupt_mass", route.restore(corrupt, ship, 0.0), false)
	corrupt = snapshot.duplicate(true)
	corrupt.origin.route.lander = {"dry_kg": "invalid"}
	check("reject.corrupt_payload", route.restore(corrupt, ship, 0.0), false)
	corrupt = snapshot.duplicate(true)
	corrupt.command = ["descent", "bad", 0.0]
	check("reject.invalid_intent", route.restore(corrupt, ship, 0.0), false)
	check("reject.later_epoch", route.restore(snapshot, ship, 1.0), false)
	check("reject.atomic", snapshot == route.snapshot(), true)


func windows() -> void:
	var route := Route.new()
	var ship := circular_ship()
	var next := route.preview(ship, "skein", 1.0, 1)
	var first := route.preview(ship, "skein", 1.0)
	check("windows.later", next.wait_s - first.wait_s, first.window_period_s, 1e-8)
	check("windows.negative", route.begin(ship, "skein", 1.0, -1), false)
	check("windows.hold", route.begin(ship, "skein", 1.0, 1), true)
	var before := ship.state.duplicate(true)
	var stale := before.duplicate(true)
	stale.design.payload_kg += 0.500
	stale.mass_kg += 0.500
	check("windows.modified", ship.restore(stale), true)
	check("windows.stale", route.advance_to(ship, next.departure_s), false)
	check("windows.no_overwrite", ship.state.mass_kg, stale.mass_kg)
	ship.restore(before)
	check("windows.cancel", route.cancel(ship), true)
	check("windows.release", route.active(), false)
	check("windows.next", route.begin(ship, "orra", 1.0), true)
	check("windows.coast", route.advance_to(ship, route.state.plan.departure_s), true)
	check("windows.no_magic_turn", route.cancel(ship), false)
	check("windows.arrive", route.advance_to(ship, route.state.plan.arrival_s), true)
	check("windows.turn", route.begin(ship, "vela", route.state.clock_s), true)
	var end: float = route.state.plan.segments[0].end_s
	check("windows.phasing", route.advance_to(ship, route.state.clock_s + 20.0), true)
	check("windows.defer", route.cancel(ship), true)
	check("windows.pause", route.state.plan.destination, "orra")
	checkpoint("windows.save", route, ship, route.state.clock_s)
	check("windows.park", route.advance_to(ship, end), true)
	check("windows.confirmed", route.state.phase == "parking" and route.state.body == "orra", true)
	checkpoint("windows.cancelled", route, ship, end)
