extends "res://tests/descent/cases.gd"
## No synthetic translation at ignition, braking, contact or restart. The
## published nodes go through the ordinary finite-burn controller and hull.
const Craft = preload("res://core/rigid/craft.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const Ground = preload("res://core/descent/ground.gd")
const Landing = preload("res://core/descent/landing.gd")
const Queue = preload("res://core/maneuvers/queue.gd")


func _body(altitude_m: float, velocity: Array, fill := 0.3, extra := {}) -> Craft:
	var ship := Craft.new()
	var environment := Reference.System.environment("skein")
	environment.merge(extra, true)
	var initial := {"environment": environment, "velocity_mps": velocity,
		"position_m": [0.0, environment.radius_m + altitude_m, 0.0]}
	var parts := [
		{"id": 1, "parent": 0, "part_id": "pod", "transform": Transform3D.IDENTITY},
		{"id": 2, "parent": 1, "part_id": "drum", "fill": fill,
			"transform": Transform3D(Basis.IDENTITY, Vector3.DOWN * 3.5)},
		{"id": 3, "parent": 2, "part_id": "kite",
			"transform": Transform3D(Basis.IDENTITY, Vector3.DOWN * 6.1)}]
	if not ship.configure({"parts": parts}, initial):
		push_error(ship.reason)
	ship.reference = Reference.new(81.25)
	return ship


func _errors() -> void:
	var craft := _body(120000.0, [0.0, 0.0, -sqrt(1.35e11/420000.0)])
	check("land.empty", Landing.plan(null, 0.0).ok, false)
	check("land.unlit", Landing.plan(craft, 0.0).ok, false)
	craft.stage()
	var unchanged := craft.snapshot()
	check("land.negative", Landing.plan(craft, -1.0).ok, false)
	check("land.invalid", Landing.plan(craft, NAN).ok, false)
	check("land.overflow", Landing.plan(craft, 1e22).ok, false)
	var count_calls := [0]
	var stop := func():
		count_calls[0] += 1
		return count_calls[0] > 4
	check("land.cancel", Landing.plan(craft, 5.0, stop).reason, "Cancelled")
	check("land.discard", unchanged == craft.snapshot(), true)
	var air := _body(12000.0, [0.0, -1.0, 0.0], 0.3, {"density_kg_m3": 1.225})
	air.stage()
	check("land.drag_limit", Landing.plan(air, 0.0).ok, false)
	var poor := _body(120000.0, [0.0, 0.0, -565.0], 0.001)
	poor.stage()
	check("land.short", Landing.plan(poor, 30.0).ok, false)
	var low := _body(18.0, [0.0, -300.0, 0.0])
	low.stage()
	check("land.too_late", Landing.plan(low, 0.0).ok, false)


func _orbit() -> void:
	var ship := _body(120000.0, [0.0, 0.0, -sqrt(1.35e11/420000.0)])
	ship.stage()
	check("land.light", Queue.Drive.read(ship).thrust_n > 0.0, true)
	ship.advance(0.123)
	var saved := ship.snapshot()
	var plan := Landing.plan(ship, 30.0)
	check("land.rehearsed", plan.get("reason", ""), "")
	check("land.success", plan.ok, true)
	check("land.untouched", saved == ship.snapshot(), true)
	if not plan.ok:
		return
	check("land.segments", plan.nodes.size(), 3)
	check("land.brake", plan.nodes[1].epoch_s > plan.nodes[0].epoch_s, true)
	check("land.final", plan.nodes[2].epoch_s > plan.nodes[1].epoch_s, true)
	check("land.first", plan.nodes[0].epoch_s, ship.state.elapsed_s + 30.0, 1e-10)
	check("land.drift", plan.horizontal_mps, 0.0, 0.9)
	check("land.sink", plan.vertical_mps, 0.0, 1.0)
	check("land.free", ship.state.secure_on_contact, false)
	var queue := Queue.new()
	check("land.replace", queue.command(ship, "replace", {"nodes": plan.nodes}), true)
	check("land.arm", queue.command(ship, "arm"), true)
	var middle: float = plan.nodes[1].epoch_s - ship.state.elapsed_s + 1.375
	check("land.pilot", queue.advance(ship, middle), true)
	check("land.running", queue.active(), true)
	var copy := Craft.new()
	copy.reference = ship.reference
	check("land.restart", copy.restore(ship.snapshot()), true)
	var resumed := Queue.new()
	check("land.orders", resumed.restore(queue.snapshot(), copy), true)
	var interval: float = plan.arrival_s - ship.state.elapsed_s + 1.0/ship.state.hz
	var touchdown := []
	var on_event := func(kind, at):
		if kind == "Touchdown":
			touchdown.append(at)
	check("land.into_contact", resumed.advance(copy, interval, on_event), true)
	check("land.event", not touchdown.is_empty(), true)
	if touchdown:
		check("land.time", touchdown.front(), plan.arrival_s, 1e-8)
	check("land.stopped", resumed.status, "Maneuver complete")
	check("land.soft", copy.state.impact_mps, 0.0, 1.0)
	check("land.measured", copy.state.impact_mps, plan.impact_mps, 1e-5)
	check("land.propellant", copy.state.fuel_kg, plan.remaining_kg, 1e-6)
	check("land.use", saved.burned_kg + plan.propellant_kg, copy.state.burned_kg, 1e-6)
	var here := Ground.sample(copy.state, copy.state.environment, copy.state.tick / float(copy.state.hz))
	check("land.location", Ground.offset(here, plan.site).distance_m, 0.0, 0.02)


func _terminal() -> void:
	var ship := _body(44.0, [0.0, -5.0, 0.0])
	ship.stage()
	ship.advance(0.103)
	var original := ship.snapshot()
	var plan := Landing.plan(ship, 0.0)
	check("land.last", plan.get("reason", ""), "")
	check("land.no_commands", ship.snapshot() == original, true)
	if plan.ok:
		check("land.pulse_only", plan.nodes.size(), 1)
		check("land.terminal_speed", plan.impact_mps, 0.0, 1.0)
		check("land.terminal_drift", plan.horizontal_mps, 0.0, 0.001)
		check("land.receipt", plan.history.back().outcome, "Maneuver complete")


func _initialize() -> void:
	_errors()
	_orbit()
	_terminal()
	finish()
