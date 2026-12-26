extends "res://tests/rigid.gd"
## Measured off-axis thrust on stock jet couples and a reference gimbal.
const Controller = preload("res://core/attitude/controller.gd")
const X := [1.0, 0.0, 0.0]
const Z := [0.0, 0.0, 1.0]


func _initialize() -> void:
	gimbal()
	jet_bank()
	starvation()
	unbalanced()
	print("DONE ", count)
	quit(1 if failed else 0)


func gimbal() -> void:
	var c := make([part(1, "bus"), part(2, "tank", Vector3.UP), part(3, "test", Vector3.DOWN)])
	var a := Controller.new()
	var goal := Frame.spin(Frame.IDENTITY, X, deg_to_rad(6.0))
	check("act.gimbal", a.engage(c, "hold", {"attitude_q": goal}), true)
	check("act.dormant", a.view(c).gimbal_nm, 0.0)
	c.stage()
	a.refresh(c)
	check("act.unpowered", a.view(c).gimbal_nm, 0.0)
	c.command("throttle", 0.1)
	a.refresh(c)
	var view := a.view(c)
	var lever: float = 1.0 + c.state.com_m[1]
	var limit := 980.665 * sin(0.1) * lever
	check("act.available", view.gimbal_nm, limit, 0.0001)
	check("act.axis.positive", view.positive_nm[0], limit, 0.0001)
	check("act.axis.negative", view.negative_nm[0], -limit, 0.0001)
	check("act.axis.no_roll", view.positive_nm[1], 0.0)
	check("act.axis.no_wheel", view.wheel_nm, 0.0)
	check("act.refresh", view.authority_changed, true)
	a.advance(c, 0.05)
	check("act.torque", c.state.torque_nm[0], 980.665 * sin(0.1) * (1.0 + c.state.com_m[1]), 0.0001)
	check("act.commanded", c.state.controls.pitch, 1.0, 1e-8)
	check("act.paid", c.state.burned_kg, 0.02, 1e-8)
	check("act.no_spurious_roll", c.state.angular_rps[1], 0.0)
	a.advance(c, 8.0)
	check("act.turn", a.view(c).pointing_deg, 0.0, 0.001)
	check("act.budget", a.view(c).used_kg, 3.22, 1e-7)
	check("act.sustain", c.state.controls.throttle, 0.1)
	a.cancel(c)
	check("act.off", a.active(), false)
	check("act.retain", c.state.controls.throttle, 0.1)
	check("act.neutral", c.state.controls.pitch, 0.0)
	a.engage(c, "hold", {"roll_deg": 50.0})
	a.advance(c, 0.5)
	check("act.no_roll.motion", c.state.angular_rps[1], 0.0, 1e-7)
	check("act.no_roll.indicated", a.view(c).limited, true)


func jets(fill := 1.0, balanced := true) -> Craft:
	var c := Craft.new()
	var reverse := Basis(Vector3.LEFT, Vector3.DOWN, Vector3.BACK)
	var parts := [part(1, "droplet_65", Vector3.ZERO, 0, 0, fill),
		part(2, "darter", Vector3(-1, 0.25, 0))]
	if balanced:
		parts.append_array([part(3, "darter", Vector3(1, -0.25, 0), 1, 0, 1.0, reverse),
			part(4, "darter", Vector3(1, 0.25, 0)),
			part(5, "darter", Vector3(-1, -0.25, 0), 1, 0, 1.0, reverse)])
	assert(c.configure({"parts": parts}, {"environment": VACUUM, "position_m": [0.0, 1.8e6, 0.0]}))
	c.stage()
	return c


func command_turn(a: Controller, c: Craft, consent: bool) -> bool:
	var goal := Frame.spin(Frame.IDENTITY, Z, -PI * 0.5)
	return a.engage(c, "hold", {"attitude_q": goal, "jets": consent})


func jet_bank() -> void:
	var c := jets()
	var a := Controller.new()
	check("act.consent.off", command_turn(a, c, false), true)
	a.advance(c, 0.5)
	check("act.consent.fuel", c.state.burned_kg, 0.0)
	check("act.consent.bearing", a.view(c).pointing_deg, 90.0, 1e-9)
	check("act.consent.on", command_turn(a, c, true), true)
	var before := a.view(c)
	check("act.lit", before.jet_count, 4)
	check("act.stock", before.jet_fuel_kg, c.state.fuel_kg)
	check("act.yaw", before.yaw_deg, 90.0, 1e-8)
	var seconds := 0.05
	var response := seconds - 0.018 * (1.0 - exp(-seconds / 0.018))
	var torque := 2.0 * 95.0 * response / seconds
	check("act.start.lag", before.positive_nm[2], torque, 1e-5)
	check("act.start.reverse", before.negative_nm[2], -torque, 1e-5)
	check("act.start.command", before.command_nm[2], torque, 1e-5)
	check("act.start.impulse", a.advance(c, seconds), true)
	check("act.start.mass", c.state.burned_kg, torque * seconds / 2110.0, 1e-8)
	check("act.start.budget", a.view(c).used_kg, c.state.burned_kg)
	check("act.start.kick", c.state.impulse_ns, torque * seconds, 1e-6)
	check("act.start.spin", c.state.angular_rps[2] < 0.0, true)
	check("act.start.zero_drift", Frame.norm(c.state.velocity_mps), 0.0, 1e-8)
	check("act.start.throttle", c.state.controls.throttle, 0.0)
	var spooling := a.view(c)
	var spool: float = 1.0 - exp(-seconds / 0.018)
	var memory := 2.0 * 95.0 * spool * 0.018 * (1.0 - exp(-seconds / 0.018)) / seconds
	var neutral: Array = spooling.bias_nm
	check("act.start.residual", neutral[2], memory, 1e-5)
	check("act.start.absolute_max", neutral[2] + spooling.positive_nm[2], torque + memory, 1e-5)
	a.advance(c, 0.015625)
	var body := c.snapshot()
	var saved := a.snapshot()
	var other := Craft.new()
	var b := Controller.new()
	check("act.jet.partial", body.partial_tick > 0.0 and not saved.valves.is_empty(), true)
	check("act.jet.body", other.restore(body), true)
	check("act.jet.pilot", b.restore(saved, other), true)
	check("act.jet.instant", other.state.thrust_n, c.state.thrust_n, 1e-10)
	for entry in [{"99": 0.1}, {"2": 1.1}, {"2": NAN}, {"1": 0.5}, {"2": -1}]:
		var broken := saved.duplicate(true)
		broken.valves = entry
		check("act.jet.bad." + str(entry.keys()[0]) + "." + str(entry.values()[0]), b.restore(broken, other), false)
	check("act.jet.rollback", b.snapshot() == saved and other.snapshot() == body, true)
	a.advance(c, 6.0)
	b.advance(other, 0.0625)
	b.advance(other, 5.9375)
	check("act.jet.authority", b.snapshot() == a.snapshot(), true)
	check("act.jet.replay", other.snapshot() == c.snapshot(), true)
	check("act.jet.heading", a.view(c).pointing_deg, 0.0, 0.001)
	check("act.jet.braked", Frame.norm(c.state.angular_rps), 0.0, 0.0001)
	check("act.jet.no_translation", Frame.norm(c.state.velocity_mps), 0.0, 1e-8)
	check("act.jet.closed_mass", c.state.fuel_kg + a.view(c).used_kg, before.jet_fuel_kg, 1e-7)
	check("act.jet.ledger", a.view(c).used_kg, c.state.impulse_ns / 2110.0, 1e-8)


func starvation() -> void:
	var small := 0.0002
	var c := jets(small / Catalog.get_part("droplet_65").fuel_kg)
	var a := Controller.new()
	command_turn(a, c, true)
	var events := []
	check("act.dry.advance", a.advance(c, 0.25, func(kind, at): events.append([kind, at])), true)
	check("act.dry.used", c.state.burned_kg, small, 1e-9)
	check("act.dry.impulse", c.state.impulse_ns, small * 2110.0, 1e-7)
	check("act.dry.no_gain", a.view(c).positive_nm, Frame.ZERO)
	check("act.dry.event", events.size(), 1)
	check("act.dry.kind", events[0][0], "Fuel depleted")
	check("act.dry.exact", events[0][1] > 0.0 and events[0][1] < 0.05, true)
	check("act.dry.changed", a.view(c).authority_changed, true)
	var spin: float = c.state.angular_rps[2]
	a.advance(c, 1.0)
	check("act.dry.free", c.state.angular_rps[2], spin, 1e-8)


func unbalanced() -> void:
	var c := jets(1.0, false)
	var a := Controller.new()
	command_turn(a, c, true)
	check("act.single.sign", a.view(c).positive_nm[2] > 0.0, true)
	check("act.single.reverse", a.view(c).negative_nm[2], 0.0)
	a.advance(c, 0.125)
	check("act.single.translate", c.state.velocity_mps[1] > 0.0, true)
	check("act.single.turn", c.state.angular_rps[2] < 0.0, true)
	var spent: float = c.state.burned_kg
	a.cancel(c)
	check("act.single.neutral", a.active(), false)
	check("act.single.spool", c.state.parts[1].spool > 0.0, true)
	c.advance(0.05)
	check("act.single.decay", c.state.burned_kg > spent, true)
