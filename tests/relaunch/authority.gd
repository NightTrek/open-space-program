extends "res://tests/relaunch/cases.gd"
## Arming, liftoff and manual handover all use the live flight interfaces.
const Workshop = preload("res://core/flightline/workshop.gd")
const Computer = preload("res://core/autopilot/computer.gd")
const Course = preload("res://core/autopilot/course.gd")
const System = preload("res://core/astrodynamics/system.gd")
const Craft = Computer.Craft


func surface(lat_deg: float, lon_deg: float, spin: Array, hz: int, fill := 1.0, epoch := 0.0) -> Craft:
	var book := Workshop.Library.new()
	book.example("dart")
	var plan := book.bench.resolved()
	for part in plan.parts:
		if part.part_id == "drum":
			part.fill = fill
	var env := System.environment("skein")
	env.rotation_rps = spin
	var ship := Craft.new()
	ship.configure(plan, {"environment": env, "hz": hz})
	var around := F.spin(F.IDENTITY, [-1.0, 0.0, 0.0], deg_to_rad(lon_deg))
	var q := F.spin(around, [0.0, 0.0, 1.0], deg_to_rad(lat_deg))
	var point := F.rotate(q, ship.state.position_m)
	var initial := {"position_m": point, "velocity_mps": F.cross(spin, point), "attitude_q": q,
		"angular_rps": F.rotate(F.conjugate(q), spin), "environment": env, "hz": hz}
	if not ship.configure(plan, initial) or not ship.command("secure") or not ship.advance(epoch):
		push_error(ship.reason)
	return ship


func _vela() -> void:
	var range_site := Workshop.new()
	range_site.rollout()
	var line = range_site.line
	var before: Dictionary = line.active().snapshot()
	check("guide.default", line.guide(150000.0), true)
	var legacy: Dictionary = line.computer().snapshot()
	check("guide.normal", legacy.program.normal, [-1.0, 0.0, 0.0])
	check("guide.schema", legacy.schema, "vela-guidance/1")
	check("guide.layout", legacy.program.size(), 9)
	check("guide.restore", Computer.new().restore(legacy, line.active()), true)
	check("guide.east", line.guide(150000.0, 90.0), true)
	check("guide.equatorial", line.computer().snapshot(), legacy)
	check("guide.inclined", line.guide(150000.0, 30.0), true)
	var current: Dictionary = line.snapshot()
	check("guide.selected", line.computer().state.normal[0], -0.5, 1e-14)
	check("guide.reject", line.guide(150000.0, INF), false)
	check("guide.unchanged", line.snapshot() == current, true)
	check("guide.pending", line.active().snapshot() == before, true)
	check("guide.serialized", Workshop.new().restore(range_site.snapshot()), true)
	check("guide.start", line.advance_to(0.1), true)
	check("guide.controller", line.computer().active(), true)
	check("guide.decline", line.command("pitch", 2.0), false)
	check("guide.still_active", line.computer().active(), true)
	check("guide.manual", line.command("pitch", -0.5), true)
	check("guide.handback", line.computer().active(), false)
	check("guide.stick", line.active().state.controls.pitch, -0.5)
	check("guide.cut", line.active().state.thrust_n, 0.0)


func _skein() -> void:
	var ship := surface(41.0, 135.0, [-0.0007, 0.0, 0.0], 120, 0.2, 72.0125)
	var pilot := Computer.new()
	var original := ship.snapshot()
	check("leave.secure", ship.state.secured, true)
	check("leave.unlit", pilot.engage(ship, 120000.0, 90.0), false)
	check("leave.no_stage", ship.snapshot() == original, true)
	ship.stage()
	ship.command("secure")
	ship.command("secure_on_contact", 1.0)
	var ready := ship.snapshot()
	check("leave.staged", ship.state.stage, -1)
	check("leave.accepted", pilot.engage(ship, 120000.0), true)
	var expected := Course.resolve(ship.state, 90.0)
	check("leave.default", pilot.state.normal, expected.normal)
	check("leave.epoch", pilot.state.tick, ship.state.tick)
	check("leave.zero", pilot.advance(ship, 0.0), true)
	check("leave.no_effect", ready == ship.snapshot(), true)
	pilot.cancel()
	check("leave.cancelled", pilot.active(), false)
	check("leave.attached", ship.state.secured, true)
	check("leave.arm", pilot.engage(ship, 120000.0, 225.0), true)
	check("leave.restore", Computer.new().restore(pilot.snapshot(), ship), true)
	check("leave.go", pilot.advance(ship, 1.125), true)
	check("leave.released", not ship.state.secured and not ship.state.secure_on_contact, true)
	check("leave.burn", ship.state.fuel_kg < 1140.0 and ship.state.thrust_n > 0.0, true)
	check("leave.flying", ship.state.altitude_m > 10.0 and ship.state.vertical_mps > 0.0, true)
	pilot.cancel(ship)
	check("leave.cancel", pilot.active(), false)
	check("leave.cut", ship.state.thrust_n, 0.0)
	check("leave.pitch", ship.state.controls.pitch, 0.0)
	check("leave.yaw", ship.state.controls.yaw, 0.0)
	var empty := surface(0.0, 0.0, F.ZERO, 30, 0.0)
	empty.stage()
	check("leave.empty", pilot.engage(empty, 100000.0, 45.0), false)


func _initialize() -> void:
	_vela()
	_skein()
	finish()
