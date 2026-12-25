extends SceneTree
## Authoritative release physics, conservation, forecasts, persistence and recovery.

const Vehicle = preload("res://core/flight/vehicle.gd")
const Yard = preload("res://core/yard/yard.gd")
const Assembly = preload("res://core/structures/assembly.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Plan = preload("res://core/navigation/plan.gd")
const Route = preload("res://core/routes/route.gd")
const Routing = preload("res://core/routes/stages.gd")
const Release = preload("res://core/separation/release.gd")
var checks := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	failures += int(not ok)
	print("CASE ", JSON.stringify({"id": "SPLIT." + id, "ok": ok, "actual": actual, "expected": expected,
		"tolerance": 0.0}))


func near(id: String, actual: float, expected: float, tolerance := 0.000001) -> void:
	var ok := absf(actual - expected) <= tolerance
	checks += 1
	failures += int(not ok)
	print("CASE ", JSON.stringify({"id": "SPLIT." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func design() -> Dictionary:
	var m := Yard.new()
	m.mount({"part_id": "sprit", "socket": "lower", "symmetry": "mirror", "stand_off_m": 0.15})
	m.mount({"part_id": "weight", "socket": "upper", "angle_rad": PI * 0.17, "stand_off_m": 0.5})
	return m.draft


func launched(time := 15.0):
	var ship := Vehicle.new()
	ship.configure(design())
	ship.command("launch")
	ship.advance(time)
	return ship


func ledger() -> void:
	var ship = launched()
	var s: Dictionary = ship.state
	var initial := s.duplicate(true)
	var targets: Array = ship.release_targets()
	check("ledger.targets", targets.size(), 3)
	check("ledger.group", targets[1].group, 1)
	check("ledger.zero", ship.command("release", 0), false)
	check("ledger.foreign", ship.command("release", 4), false)
	check("ledger.fractional", ship.command("release", 1.1), false)
	check("ledger.unlinked", ship.command("release_group", 3), false)
	check("ledger.atomic", initial == s, true)
	var removed: float = s.stage_fuel_kg * 1500.0 / 23000.0
	near("ledger.fuel_share", targets[1].fuel_kg, removed)
	check("ledger.drop", ship.command("release", 2), true)
	check("ledger.guidance", s.guided and s.mode == "launch", true)
	check("ledger.design", s.design, initial.design)
	check("ledger.count", ship.release_targets().size(), 2)
	near("ledger.mass", initial.mass_kg - s.mass_kg, 240 + removed)
	near("ledger.remaining", s.stage_fuel_kg, initial.stage_fuel_kg - removed)
	near("ledger.total_fuel", initial.fuel_kg - s.fuel_kg, removed)
	near("ledger.dropped", s.dropped_kg, 240 + removed)
	near("ledger.thrust", s.thrust_n / s.throttle, 526000)
	near("ledger.exhaust", s.mass_flow_kg_s / s.throttle, 150 + 46000.0 / 3100.0)
	near("ledger.area", ship.active_stage().area_m2, 8.0 + 0.9 + 0.196)
	check("ledger.repeat", ship.command("release", 2), false)
	check("ledger.fragment", s.fragments.size(), 1)
	check("ledger.serial", s.fragments[0].kit_id, 2)
	near("ledger.detached", s.fragments[0].mass_kg, 240 + removed)
	check("ledger.view", ship.active_stage().attachments.size(), 2)
	check("ledger.quote", Routing.available(s) > 0, true)
	var projected := s.duplicate(true)
	var quote := Routing.spend(projected, 25.0)
	near("ledger.route", quote.fuel_kg, s.mass_kg * (1.0 - exp(-25.0 / ship.active_stage().exhaust_mps)))
	ship.advance(500.0)
	check("ledger.orbit", s.phase, "orbit")
	check("ledger.stage", s.stage, 1)
	check("ledger.separate_all", s.fragments.size(), 2)
	near("ledger.no_double_mass", s.fragments[1].mass_kg, 3340.0)
	near("ledger.reconcile", s.mass_kg + s.burned_kg + s.dropped_kg, Yard.stats(design()).wet_kg)
	near("ledger.total_dropped", s.fragments[0].mass_kg + s.fragments[1].mass_kg, s.dropped_kg)


func paired() -> void:
	var ship = launched()
	var s: Dictionary = ship.state
	var left: float = s.stage_fuel_kg
	check("group.commit", ship.command("release_group", 2), true)
	check("group.children", s.fragments.size(), 2)
	check("group.ids", [s.fragments[0].kit_id, s.fragments[1].kit_id], [1, 2])
	near("group.epoch", s.fragments[0].release_s, s.fragments[1].release_s)
	check("group.single", ship.release_targets()[0].id, 3)
	near("group.fuel", s.stage_fuel_kg, left * 20000.0 / 23000.0)
	near("group.engine", ship.active_stage().thrust_n, 480000)
	near("group.exhaust", ship.active_stage().exhaust_mps, 3200)
	check("group.velocity", s.fragments[0].horizontal_mps > s.fragments[1].horizontal_mps, true)
	check("group.cannot_repeat", ship.command("release_group", 1), false)


func sequence() -> void:
	var ship = launched()
	var s: Dictionary = ship.state
	check("queue.add", ship.command("queue_group", 1), true)
	check("queue.no_repeat", ship.command("queue_kit", 2), false)
	check("queue.single", ship.command("queue_kit", 3), true)
	check("queue.stage", ship.command("queue_stage"), true)
	check("queue.pending", s.release_queue.size(), 3)
	var copy := Vehicle.new()
	check("queue.load", copy.restore(JSON.parse_string(JSON.stringify(s, "", true, true))), true)
	check("queue.go", copy.command("next_release"), true)
	check("queue.one_at_time", copy.state.release_queue.size(), 2)
	check("queue.matched", copy.state.fragments.size(), 2)
	check("queue.go_one", copy.command("next_release"), true)
	check("queue.go_stage", copy.command("next_release"), true)
	check("queue.retained", copy.state.stage, 1)
	check("queue.finished", copy.command("next_release"), false)
	check("queue.spare", ship.command("clear_releases"), true)
	check("queue.empty", s.release_queue.size(), 0)
	check("queue.no_release", s.fragments.size(), 0)
	ship.command("queue_kit", 3)
	ship.command("abort")
	check("queue.abort", s.release_queue.is_empty() and s.parachute, true)
	check("queue.harmless", ship.command("next_release"), false)


func orbiting():
	var craft := Vehicle.new()
	craft.configure(design())
	var s: Dictionary = craft.state
	s.altitude_m = 210000.0
	s.max_altitude_m = s.altitude_m
	s.horizontal_mps = sqrt(Vehicle.MU / (Vehicle.RADIUS + s.altitude_m))
	s.vertical_mps = 0.0
	s.angle_rad = 0.86
	s.phase = "orbit"
	craft.command("pitch", 35.0)
	craft.command("spin", 0.31)
	return craft


func conservation(action: String, id: int) -> void:
	var prefix := ("moment." + action) + "."
	var craft = orbiting()
	var before: Dictionary = craft.state.duplicate(true)
	var initial: Dictionary = craft.balance()
	near(prefix + "I", initial.izz, Assembly.review(before.design).wet.izz_kgm2)
	near(prefix + "mass", initial.kg, before.mass_kg)
	check(prefix + "fire", craft.command(action, id), true)
	var s: Dictionary = craft.state
	var px := 0.0
	var py := 0.0
	var cx := 0.0
	var cy := 0.0
	var angular := 0.0
	var mass := 0.0
	for body in [s] + s.fragments:
		# Compare around one inertial origin in the pre-release rest frame.
		var a: float = body.angle_rad - before.angle_rad
		var r: float = Vehicle.RADIUS + body.altitude_m
		var x := r * sin(a)
		var y: float = r * cos(a) - (Vehicle.RADIUS + before.altitude_m)
		var vx: float = body.vertical_mps * sin(a) + body.horizontal_mps * cos(a) - before.horizontal_mps
		var vy: float = body.vertical_mps * cos(a) - body.horizontal_mps * sin(a) - before.vertical_mps
		var kg: float = body.mass_kg
		var iz: float = body.izz_kgm2 if body.has("kit_id") else craft.balance().izz
		mass += kg
		cx += kg * x
		cy += kg * y
		px += kg * vx
		py += kg * vy
		angular += kg * (x * vy - y * vx) + iz * body.spin_rad_s
	near(prefix + "total", mass, initial.kg)
	near(prefix + "cx", cx / mass, 0.0, 1e-8)
	near(prefix + "cy", cy / mass, 0.0, 1e-8)
	near(prefix + "Px", px, 0.0, 1e-5)
	near(prefix + "Py", py, 0.0, 1e-5)
	near(prefix + "L", angular, initial.izz * before.spin_rad_s, absf(initial.izz * before.spin_rad_s) * 1e-6)
	check(prefix + "coast", s.fragments[0].phase, "coast")
	var pitch: float = s.pitch_deg
	var spin: float = s.spin_rad_s
	craft.advance(1.0)
	near(prefix + "rotation", s.pitch_deg, pitch - rad_to_deg(spin))
	check(prefix + "orbiting", s.fragments[0].phase, "orbit")
	craft.advance(365.25 * 86400.0)
	check(prefix + "year", s.fragments[0].phase == "orbit" and s.fragments[0].tick > 3000000000, true)
	check(prefix + "save", Vehicle.new().restore(JSON.parse_string(JSON.stringify(s, "", true, true))), true)


func persistence() -> void:
	var craft = launched(80.0)
	var s: Dictionary = craft.state
	craft.command("release_group", 1)
	craft.advance(70.0)
	var data: Dictionary = JSON.parse_string(JSON.stringify(s, "", true, true))
	var restored := Vehicle.new()
	check("resume.read", restored.restore(data), true)
	var original := restored.state.duplicate(true)
	var patches := [{"touch_s": "faked"}, {"touch_s": -1}, {"id": 0}, {"kit_id": 2}, {"kit_id": 77}, {"stage_index": -1},
		{"fuel_kg": 100000}, {"dry_kg": 100}, {"mass_kg": -1}, {"altitude_m": -1}, {"phase": "n/a"},
		{"spin_rad_s": INF}, {"tick": 1000000000}, {"armed": "no"}, {"release_s": 200000}]
	for i in patches.size():
		var corrupt := data.duplicate(true)
		corrupt.fragments[0].merge(patches[i], true)
		check("resume.bad_%02d" % i, restored.restore(corrupt), false)
	check("resume.unchanged", restored.state == original, true)
	craft.advance(1050.0)
	for _i in 70:
		restored.advance(15.0)
	check("resume.orbit", s.phase, "orbit")
	near("resume.epoch", restored.fragment_time(), 1200.0)
	for i in 3:
		var dropped: Dictionary = s.fragments[i]
		var again: Dictionary = restored.state.fragments[i]
		check("resume.landed_%d" % i, dropped.phase, "landed")
		near("resume.impact_%d" % i, again.impact_mps, dropped.impact_mps)
		near("resume.time_%d" % i, again.touch_s, dropped.touch_s)
		near("resume.angle_%d" % i, again.angle_rad, dropped.angle_rad)
		check("resume.pressure_%d" % i, dropped.peak_pressure_pa > 0, true)
	var immobile: Array = s.fragments.duplicate(true)
	craft.sync_fragments(8100.0)
	craft.sync_fragments(3100.0)
	check("resume.stable", immobile == s.fragments and craft.fragment_time() == 8100.0, true)


func recovery() -> void:
	var ship = launched(80.0)
	check("safety.manual", ship.command("recovery", 0), true)
	ship.command("release_group", 1)
	check("safety.pilot", ship.command("fragment_chute", 1), true)
	ship.advance(750.0)
	check("safety.success", ship.state.fragments[0].phase, "landed")
	check("safety.loss", ship.state.fragments[1].phase, "crashed")
	check("safety.cut", ship.state.fragments[0].impact_mps < ship.state.fragments[1].impact_mps, true)
	check("safety.contact", ship.command("fragment_chute", 1), false)
	var stock := Vehicle.new()
	stock.configure(Yard.default_design())
	stock.command("launch")
	stock.advance(150.0)
	check("safety.stock", stock.state.fragments.size(), 1)
	near("safety.empty", stock.state.fragments[0].mass_kg, 3000.0)
	near("safety.instant", stock.state.fragments[0].release_s, 20000.0 / 150.0, 1e-8)
	stock.advance(1000.0)
	check("safety.recovered", stock.state.fragments[0].phase, "landed")
	var orbital = orbiting()
	orbital.command("release", 3)
	var local: Dictionary = orbital.state
	local.phase = "landed"
	local.altitude_m = 0.0
	local.vertical_mps = 0.0
	local.horizontal_mps = 0.0
	var old: float = local.fragments[0].angle_rad
	orbital.advance(800.0)
	check("safety.independent", local.fragments[0].angle_rad != old, true)
	near("safety.parent", local.elapsed_s, 0.0)
	near("safety.world", orbital.fragment_time(), 800.0)


func planning() -> void:
	var craft = orbiting()
	craft.command("release", 2)
	var plan := Plan.new()
	var stage: Dictionary = craft.active_stage()
	check("planner.accept", plan.set_plan(craft, [{"offset_s": 1.0, "radial_mps": 0.0, "tangential_mps": 100.0}]), true)
	var fuel: float = craft.state.mass_kg * (1.0 - exp(-100.0 / stage.exhaust_mps))
	near("planner.fuel", plan.fuel_kg, fuel)
	near("planner.duration", plan.burns[0].duration_s, fuel * stage.exhaust_mps / stage.thrust_n, Vehicle.DT)
	plan.advance(craft, plan.duration_s + 0.25)
	near("planner.burn", craft.state.burned_kg, fuel)
	check("planner.restore", Vehicle.new().restore(craft.state), true)


func route_release() -> void:
	var ship = orbiting()
	ship.command("spin", 0.0)
	var s: Dictionary = ship.state
	var target: float = (s.mass_kg - s.stage_fuel_kg) * (exp(1230.0 / ship.active_stage().exhaust_mps) - 1.0)
	var used: float = s.stage_fuel_kg - target
	s.stage_fuel_kg = target
	s.fuel_kg -= used
	s.mass_kg -= used
	s.burned_kg += used
	var route := Route.new()
	check("transfer.start", route.begin(ship, "skein", 0.0), true)
	var plan: Dictionary = route.state.plan
	check("transfer.capture_split", plan.depart_mps < 1230.0 and plan.total_mps > 1230.0, true)
	check("transfer.midpoint", route.advance_to(ship, (plan.departure_s + plan.arrival_s) * 0.5), true)
	check("transfer.fitted", ship.state.fragments.is_empty(), true)
	check("transfer.arrival", route.advance_to(ship, plan.arrival_s), true)
	check("transfer.primary", ship.state.fragments[0].primary, "skein")
	near("transfer.epoch", ship.state.fragments[0].release_s, plan.arrival_s)
	near("transfer.radius", ship.state.fragments[0].altitude_m, 30000.0)
	check("transfer.wait", route.advance_to(ship, plan.arrival_s + 2000), true)
	var inert: Dictionary = ship.state.fragments[0]
	check("transfer.arc", inert.phase, "orbit")
	check("transfer.distinct", inert.altitude_m > 30000.0, true)
	near("transfer.body_clock", inert.tick, 2000 * Vehicle.HZ)
	check("transfer.restore", Vehicle.new().restore(JSON.parse_string(JSON.stringify(ship.state, "", true, true))), true)
	var back: Dictionary = route.preview(ship, "vela", route.state.clock_s)
	check("transfer.preview", back.ok, true)
	check("transfer.return", route.begin(ship, "vela", route.state.clock_s), true)
	check("transfer.orbit", route.advance_to(ship, back.arrival_s), true)
	check("transfer.left_behind", ship.state.fragments[0].primary == "skein" and ship.state.phase == "orbit", true)
	near("transfer.clocks", ship.fragment_time(), back.arrival_s)
	near("transfer.mass", ship.state.mass_kg + ship.state.dropped_kg + ship.state.burned_kg, Yard.stats(design()).wet_kg)


func control() -> void:
	var ship = launched(22.0)
	ship.command("manual")
	ship.command("release", 2)
	ship.command("spin", 0.0)
	var before: Dictionary = ship.balance()
	var torque: float = before.fx - before.thrust * before.x
	check("control.nonzero", absf(torque) > 0.0, true)
	ship.advance(Vehicle.DT)
	check("control.rotation", signf(ship.state.spin_rad_s) == signf(torque), true)
	ship.command("pitch", 35)
	ship.advance(0.5)
	near("control.hold", ship.state.pitch_deg, 35.0)
	near("control.brake", ship.state.spin_rad_s, 0.0)
	var resumed := Vehicle.new()
	check("control.restore", resumed.restore(JSON.parse_string(JSON.stringify(ship.state, "", true, true))), true)
	near("control.adjusted", resumed.active_stage().thrust_n, 526000)
	near("control.fuel", resumed.state.stage_fuel_kg, ship.state.stage_fuel_kg)
	check("control.remaining", resumed.release_targets().size(), 2)


func point_mass() -> void:
	var ship := Vehicle.new()
	var stage := {"dry_kg": 0, "fuel_kg": 0, "thrust_n": 0, "exhaust_mps": 0, "area_m2": 0}
	var plan := {"schema": "yard/1", "payload_kg": 10, "stages": [stage]}
	check("point.valid", ship.configure(plan), true)
	ship.state.altitude_m = 100.0
	ship.state.max_altitude_m = 100.0
	ship.state.phase = "coast"
	ship.command("eject_speed", 2.0)
	check("point.zero", ship.command("stage"), true)
	check("point.pure", ship.state.fragments.is_empty(), true)
	check("point.restore", Vehicle.new().restore(ship.state), true)


func _initialize() -> void:
	point_mass()
	ledger()
	paired()
	sequence()
	conservation("release", 3)
	conservation("release_group", 2)
	conservation("stage", 0)
	persistence()
	recovery()
	planning()
	control()
	route_release()
	print("DONE ", checks)
	quit(1 if failures else 0)
