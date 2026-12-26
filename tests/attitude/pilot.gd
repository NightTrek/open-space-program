extends "res://tests/rigid.gd"
## Independent free-flight fixtures, a known wheel and an orbital workshop vehicle.
const X := [1.0, 0.0, 0.0]
const Y := [0.0, 1.0, 0.0]
const Z := [0.0, 0.0, 1.0]
const Controller = preload("res://core/attitude/controller.gd")
const Kit = preload("res://core/berthing/kit.gd")


func _initialize() -> void:
	reversal()
	hold_and_roll()
	free_drift()
	directions()
	workshop()
	checkpoint_turn()
	staging()
	print("DONE ", count)
	quit(1 if failed else 0)


func momentum(c: Craft) -> Array:
	var s := c.state
	return Frame.rotate(s.attitude_q, Frame.add(Frame.apply(s.inertia_kg_m2, s.angular_rps), s.wheel_nms))


func reversal() -> void:
	var c := make([part(1, "wheel")], {"velocity_mps": Y})
	var before := momentum(c)
	var initial := c.snapshot()
	var controller := Controller.new()
	check("att.engage", controller.engage(c, "retrograde"), true)
	var view := controller.view(c)
	check("att.inspect", initial == c.snapshot(), true)
	check("att.initial", view.error_deg, 180.0, 1e-8)
	check("att.limit", view.command_nm[0], 10.0, 1e-10)
	check("att.demand", view.request_nm[0] > view.command_nm[0], true)
	check("att.wheel", view.wheel_nm, 10.0)
	check("att.storage", view.wheel_capacity_nms, 5.0)
	# The estimate must remain an observation of this instant even if a
	# subsequent guidance step fills the last available wheel storage.
	var bank := Controller.Authority.new(c, false, 0.05)
	check("att.snapshot_forward", bank.applied(X)[0], 10.0, 1e-8)
	check("att.first", controller.advance(c, 0.1), true)
	check("att.rate", c.state.angular_rps[0], 0.06, 1e-8)
	check("att.angle", Frame.rotate(c.state.attitude_q, Y)[2], sin(0.003), 1e-8)
	check("att.wheel_storage", c.state.wheel_nms[0], -1.0, 1e-8)
	check("att.moving", controller.advance(c, 0.9), true)
	view = controller.view(c)
	check("att.saturated", view.saturated, true)
	check("att.momentum", view.wheel_nms[0], -5.0, 1e-8)
	check("att.snapshot_retained", bank.applied(X)[0], 10.0, 1e-8)
	check("att.forward", view.positive_nm[0], 0.0, 1e-8)
	check("att.brake", view.negative_nm[0], -10.0, 1e-8)
	check("att.saturated.rate", c.state.angular_rps[0], 0.3, 1e-8)
	check("att.advance", controller.advance(c, 21.0), true)
	check("att.reversal", Frame.dot(Frame.rotate(c.state.attitude_q, Y), Y), -1.0, 1e-8)
	check("att.stopped", Frame.norm(c.state.angular_rps), 0.0, 1e-6)
	check("att.balanced", Frame.norm(Frame.add(momentum(c), before, -1.0)), 0.0, 1e-8)
	check("att.unloaded", Frame.norm(c.state.wheel_nms), 0.0, 1e-6)
	check("att.fuel", c.state.burned_kg, 0.0)


func hold_and_roll() -> void:
	var c := make([part(1, "wheel")], {"angular_rps": [0.09, 0.12, -0.07]})
	var before := momentum(c)
	var a := Controller.new()
	check("att.hold", a.engage(c, "hold"), true)
	check("att.drift", a.advance(c, 9.0), true)
	check("att.held", a.view(c).error_deg, 0.0, 1e-5)
	check("att.braked", Frame.norm(c.state.angular_rps), 0.0, 1e-6)
	check("att.spin", Frame.norm(Frame.add(momentum(c), before, -1.0)), 0.0, 1e-8)
	check("att.roll.engage", a.engage(c, "hold", {"roll_deg": 37.5}), true)
	check("att.roll.signed", a.view(c).roll_deg, 37.5, 1e-7)
	check("att.roll.advance", a.advance(c, 14.0), true)
	check("att.roll.settle", a.view(c).error_deg, 0.0, 0.0001)
	check("att.roll.nose", Frame.dot(Frame.rotate(c.state.attitude_q, Y), Y), 1.0, 1e-8)
	check("att.roll.balance", Frame.norm(Frame.add(momentum(c), before, -1.0)), 0.0, 1e-8)
	c = make([part(1, "wheel")], {"angular_rps": Frame.scale(Y, 0.2)})
	a.engage(c, "hold", {"roll_lock": false})
	a.advance(c, 1.5)
	check("att.roll.free", c.state.angular_rps[1], 0.2, 1e-8)
	check("att.roll.free.momentum", Frame.norm(c.state.wheel_nms), 0.0, 1e-8)
	check("att.roll.free.error", a.view(c).error_deg, 0.0, 1e-8)


func free_drift() -> void:
	var c := make([part(1, "rack")], {"angular_rps": Frame.scale(Z, 0.5)})
	var a := Controller.new()
	check("att.no_power.engage", a.engage(c, "hold"), true)
	var view := a.view(c)
	check("att.no_power.status", view.status, "No steering authority")
	check("att.no_power.available", view.positive_nm, Frame.ZERO)
	check("att.no_power.request", view.request_nm[2] > 0.0, true)
	a.advance(c, 1.0)
	check("att.no_power.bearing", a.view(c).yaw_deg, rad_to_deg(0.5), 1e-7)
	check("att.no_power.rates", a.view(c).rate_dps[2], -rad_to_deg(0.5), 1e-7)
	check("att.no_power.drift", c.state.angular_rps, Frame.scale(Z, 0.5))
	check("att.no_power.impulse", c.state.impulse_ns, 0.0)
	c = make([part(1, "wheel")], {"angular_rps": Frame.scale(X, 0.7)})
	a.engage(c, "hold")
	a.advance(c, 1.0)
	check("att.overrun.residual", c.state.angular_rps[0], 0.4, 1e-8)
	check("att.overrun.saturated", a.view(c).saturated, true)
	check("att.overrun.h", c.state.wheel_nms[0], 5.0, 1e-8)


func directions() -> void:
	for inc in [0, 67, 151]:
		var tilt := Frame.spin(Frame.IDENTITY, Z, deg_to_rad(inc))
		var p := Frame.rotate(tilt, Y)
		var v := Frame.rotate(tilt, Frame.scale(Z, -1.0))
		var h := Frame.cross(p, v)
		var c := make([part(1, "wheel")], {"position_m": Frame.scale(p, 1.8e6),
			"velocity_mps": Frame.scale(v, sqrt(MU / 1.8e6)), "environment": {}})
		var a := Controller.new()
		var axes := {"prograde": v, "retrograde": Frame.scale(v, -1.0),
			"radial": p, "inward": Frame.scale(p, -1.0), "normal": h, "antinormal": Frame.scale(h, -1.0)}
		for mode in axes:
			var id := "att.%s.%d." % [mode, inc]
			check(id + "set", a.engage(c, mode), true)
			var q: Array = a.view(c).goal_q
			check(id + "nose", Frame.dot(Frame.rotate(q, Y), axes[mode]), 1.0, 1e-12)
			var top: Array = Frame.scale(v, -1.0) if mode in ["radial", "inward"] else p
			check(id + "roll", Frame.dot(Frame.rotate(q, Z), top), 1.0, 1e-12)
		var goal: String = ["prograde", "normal", "inward"][[0, 67, 151].find(inc)]
		a.engage(c, goal)
		a.advance(c, 22.0)
		var report := a.view(c)
		check("att.track.%s.angle" % goal, report.error_deg, 0.0, 0.001)
		check("att.track.%s.rate" % goal, Frame.norm(report.error_dps), 0.0, 0.001)
		check("att.track.%s.momentum" % goal, Frame.norm(momentum(c)), 0.0, 1e-7)


func workshop() -> void:
	var plan := Kit.blueprint(true)
	var c := Craft.new()
	var options := {"position_m": [0.0, 1.8e6, 0.0], "velocity_mps": [0.0, 0.0, -sqrt(MU / 1.8e6)],
		"attitude_q": Frame.spin(Frame.IDENTITY, X, deg_to_rad(-83.0))}
	check("att.stock.resolve", c.configure(plan.resolved(), options), true)
	c.stage()
	var a := Controller.new()
	check("att.stock.engage", a.engage(c, "prograde"), true)
	check("att.stock.wheel", a.view(c).wheel_nm > 0.0, true)
	check("att.stock.installed", a.view(c).jet_count, 8)
	check("att.stock.angle", a.view(c).pointing_deg, 7.0, 1e-7)
	check("att.stock.fly", a.advance(c, 18.0), true)
	check("att.stock.chase", a.view(c).pointing_deg, 0.0, 0.002)
	check("att.stock.no_jet_burn", c.state.burned_kg, 0.0)
	check("att.stock.wheel.reaction", Frame.norm(momentum(c)), 0.0, 1e-7)


func checkpoint_turn() -> void:
	var c := make([part(1, "wheel")])
	var a := Controller.new()
	var q := Frame.spin(Frame.IDENTITY, Z, deg_to_rad(-120.0))
	a.engage(c, "hold", {"attitude_q": q})
	q[0] = 9.0
	check("att.goal.private", a.view(c).yaw_deg, 120.0, 1e-8)
	var f := c.snapshot()
	var initial := a.snapshot()
	check("att.bad.move", a.advance(c, -0.1), false)
	check("att.bad.clock", a.advance(c, INF), false)
	check("att.bad.mutation", initial == a.snapshot() and f == c.snapshot(), true)
	a.advance(c, 5.125)
	var other := Craft.new(Reference)
	var b := Controller.new()
	check("att.restore.body", other.restore(f), true)
	check("att.restore.fresh", b.restore(initial, other), true)
	for step in [0.001953125, 0.03125, 0.1328125]:
		b.advance(other, step)
	var saved := b.snapshot()
	var body := other.snapshot()
	check("att.partial", body.partial_tick > 0.0, true)
	var clone := Craft.new(Reference)
	var pilot := Controller.new()
	check("att.resume.body", clone.restore(body), true)
	check("att.resume.pilot", pilot.restore(saved, clone), true)
	check("att.resume.no_motion", body == clone.snapshot(), true)
	check("att.resume.foreign", pilot.restore(saved, c), false)
	check("att.resume.atomic", pilot.snapshot() == saved, true)
	pilot.advance(clone, 5.125 - clone.state.elapsed_s)
	check("att.split.body", clone.snapshot() == c.snapshot(), true)
	check("att.split.owner", pilot.snapshot() == a.snapshot(), true)
	var rejected := {"mode": "bad", "roll_deg": INF, "roll_lock": 1, "target_id": -1,
		"jets": 1, "valves": {"1": 0.7}, "signature": [5], "schema": "bad",
		"start_tick": 900, "next_tick": -4, "base_q": [2, 3], "changed": "x", "stamp": {},
		"anchor_kg": 12.0, "past_kg": -1.0}
	for field in rejected:
		var broken := saved.duplicate(true)
		broken[field] = rejected[field]
		check("att.malformed." + field, b.restore(broken, other), false)
	check("att.rejected", saved == b.snapshot() and body == other.snapshot(), true)
	for mode in ["prograde", "retrograde", "normal", "antinormal", "target", "unknown"]:
		check("att.undefined." + mode, b.engage(other, mode), false)
	check("att.undefined.keep", saved == b.snapshot() and body == other.snapshot(), true)
	check("att.bad.manual", b.manual(other, "roll", 1.3), false)
	check("att.bad.keep", saved == b.snapshot() and body == other.snapshot(), true)
	check("att.manual", b.manual(other, "pitch", 0.25), true)
	check("att.manual.released", b.active(), false)
	check("att.manual.legacy", b.snapshot(), {})
	check("att.manual.stick", other.state.controls.pitch, 0.25)
	check("att.manual.yaw", other.state.controls.yaw, 0.0)
	check("att.manual.rates", other.state.angular_rps, body.angular_rps)
	check("att.legacy", b.restore({}, other), true)


func staging() -> void:
	var c := make([part(1, "rack"), part(2, "split", Vector3.DOWN), part(3, "wheel", Vector3.DOWN * 2, 2)])
	var a := Controller.new()
	a.engage(c, "hold", {"roll_deg": 23.0})
	a.advance(c, 0.28125)
	check("att.before.split", a.view(c).roll_deg > 0.0, true)
	var pieces := c.stage()
	check("att.pieces", pieces.size(), 1)
	check("att.refresh", a.refresh(c), true)
	check("att.retained", a.active(), true)
	check("att.changed", a.view(c).authority_changed, true)
	check("att.lost", a.view(c).wheel_nm, 0.0)
	check("att.lost.due", a.due(c), true)
	var spun: float = c.state.angular_rps[1]
	a.advance(c, 0.5)
	check("att.after.split", c.state.angular_rps[1], spun, 1e-8)
	check("att.after.restore", Controller.new().restore(a.snapshot(), c), true)
