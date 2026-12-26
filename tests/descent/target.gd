extends "res://tests/descent/landing.gd"
## Change the launch epoch, orbit plane and selected subpoint. The only
## operations after configuration are normal stage, coast and finite burns.
const Targeted = preload("res://core/descent/target.gd")


func _unavailable() -> void:
	var target := Ground.site(0.03, 0.1)
	var ship := _body(120000.0, [0.0, 0.0, -565.0], 0.001)
	ship.stage()
	var before := ship.snapshot()
	check("site.short", Targeted.plan(ship, 30.0, target).ok, false)
	check("site.none", Targeted.plan(ship, 30.0, {}).ok, false)
	check("site.invalid", Targeted.plan(ship, 30.0, {"lat_rad": NAN, "lon_rad": 0.0}).ok, false)
	check("site.negative", Targeted.plan(ship, -1.0, target).ok, false)
	check("site.worker", Targeted.plan(ship, 30.0, target, func(): return true).reason, "Cancelled")
	check("site.preserved", before == ship.snapshot(), true)
	var direct := _body(400.0, [0.0, -30.0, 0.0])
	direct.stage()
	check("site.past_release", Targeted.plan(direct, 0.0, target).ok, false)


func _target(tag: String, inclination: float, phase: float, lat: float, lon: float, spin: Array) -> void:
	var speed := sqrt(1.35e11/420000.0)
	var angle := deg_to_rad(inclination)
	var ship := _body(120000.0, [-sin(angle)*speed, 0.0, -cos(angle)*speed], 0.3, {"rotation_rps": spin})
	ship.stage()
	var delay := 30.125
	var wait: float = phase * ship.state.period_s + 0.317
	ship.advance(wait)
	var before := ship.snapshot()
	var site := Ground.site(deg_to_rad(lat), deg_to_rad(lon))
	var result := Targeted.plan(ship, delay, site)
	check(tag + ".proposal", result.reason, "")
	check(tag + ".measured", result.ok, true)
	check(tag + ".readonly", ship.snapshot() == before, true)
	if not result.ok:
		return
	print("Physical target ", tag, "   trials ", result.trials, "   miss ", result.miss.distance_m, " m   forward ",
		result.miss.along_m, " m   across ", result.miss.cross_m, " m   impact ", result.impact_mps, " m/s")
	check(tag + ".site", result.target.up, site.up)
	check(tag + ".scheduled", result.nodes.size(), 3)
	check(tag + ".timing", result.nodes.front().epoch_s, ship.state.elapsed_s + delay, 1e-8)
	check(tag + ".axis", result.miss.axes, "release")
	check(tag + ".predicted", result.miss.distance_m, 0.0, 10.0)
	check(tag + ".components", sqrt(pow(result.miss.along_m, 2.0) + pow(result.miss.cross_m, 2.0)),
		result.miss.distance_m, 1e-8)
	check(tag + ".soft", result.impact_mps, 0.0, 1.0)
	check(tag + ".side", result.horizontal_mps, 0.0, 0.5)
	var queue := Queue.new()
	check(tag + ".install", queue.command(ship, "replace", {"nodes": result.nodes}), true)
	check(tag + ".arm", queue.command(ship, "arm"), true)
	var contacts := []
	var observe := func(kind, time):
		if kind == "Touchdown":
			var epoch: float = ship.reference.launch_epoch_s + time
			contacts.append({"age": time, "point": Ground.sample(ship.state, ship.state.environment, epoch)})
	check(tag + ".advance", queue.advance(ship, result.arrival_s + 1.0/ship.state.hz - ship.state.elapsed_s, observe), true)
	check(tag + ".actual", not contacts.is_empty(), true)
	check(tag + ".status", queue.status, "Maneuver complete")
	if contacts:
		var physical: Dictionary = contacts.front().point
		check(tag + ".replay", Ground.offset(physical, site).distance_m, result.miss.distance_m, 1e-5)
		check(tag + ".epoch", contacts.front().age, result.arrival_s, 1e-8)
	check(tag + ".record", ship.state.impact_mps, result.impact_mps, 1e-5)
	check(tag + ".fuel", ship.state.fuel_kg, result.remaining_kg, 1e-6)


func _initialize() -> void:
	var phase := OS.get_cmdline_user_args()[0]
	match phase:
		"site_input": _unavailable()
		"site_inclined": _target(phase, 32.0, 0.0, 3.25, 4.0, [-0.00004, 0.0, 0.0])
		"site_polar": _target(phase, 90.0, 0.24, 89.9, 179.0, F.ZERO)
		"site_wrap": _target(phase, 0.0, 0.484, -1.2, -179.9, F.ZERO)
		_: check("site.unknown", phase, "known test")
	finish()
