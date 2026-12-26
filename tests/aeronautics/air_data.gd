extends SceneTree
## Check actuator authority, trim and surface geometry numerically,
## including underpowered, unpowered and ill-conditioned designs.
const Craft = preload("res://core/rigid/craft.gd")
const Library = preload("res://core/drafting/library.gd")
const Pilot = preload("res://core/aeronautics/pilot.gd")
const Trim = Pilot.Trim
const F = Craft.F
const R := Craft.O.Flight.RADIUS
const Runway = Pilot.AirData.Runway
var checks := 0
var failed := 0
var swift: Dictionary


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected if tolerance == 0.0 else absf(actual - expected) <= tolerance
	failed += int(not ok)
	checks += 1
	print("CASE ", JSON.stringify({"id": "AIR." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func aircraft(initial := {}, design := {}) -> Craft:
	var c := Craft.new()
	assert(c.configure(design if design else swift, initial), c.reason)
	return c


func _initialize() -> void:
	var library := Library.new()
	check("design", library.example("swift"), true)
	swift = library.bench.resolved()
	geometry()
	steady()
	authority()
	owner()
	glide()
	depletion()
	crosswind()
	print("DONE ", checks)
	quit(1 if failed else 0)


func geometry() -> void:
	var rate := [-0.0002, 0.0001, -0.00003]
	var c := aircraft({"environment": {"rotation_rps": rate}})
	var p := Pilot.new()
	var site := p.view(c)
	check("ground.strip", site.over, true)
	check("ground.altitude", site.clearance_m, 0.0, 1e-6)
	check("ground.wheel", site.wheel_gap_m, 0.0, 1e-6)
	check("ground.orientation", site.heading_deg, 90.0, 1e-9)
	check("ground.airspeed", site.airspeed_mps, 0.0, 1e-9)
	check("ground.groundspeed", site.ground_mps, 0.0, 1e-9)
	check("ground.inertial", c.state.speed_mps > 200.0, true)
	check("ground.start", site.along_m, 76.0)
	check("ground.width", site.remaining_m, 2024.0)
	check("ground.tip", site.wing.wheels, [15, 16, 17])
	check("ground.wing", site.wing.area_m2, 35.3, 1e-7)
	check("ground.pitch", site.wing.controls.pitch, [12, 13])
	check("ground.roll", site.wing.controls.roll, [8, 10])
	check("ground.yaw", site.wing.controls.yaw, [14])
	check("ground.no_control", site.authority.positive_nm, [0.0, 0.0, 0.0])
	check("ground.rotation", site.rotation_mps, 43.02, 0.02)
	check("ground.pressure", 0.5 * site.density_kg_m3 * site.wing_speed_mps ** 2 * site.wing.peak_m2,
		c.state.environment.mu * site.mass_kg / (R + site.altitude_m) ** 2, 1e-6)
	var origin: Array = c.state.position_m.duplicate()
	check("ground.tether", c.command("secure"), true)
	check("ground.move", c.advance(4050.0), true)
	var moved := p.view(c)
	check("ground.changed_inertial", F.norm(F.add(c.state.position_m, origin, -1.0)) > 1e5, true)
	check("ground.phase", moved.along_m, 76.0, 1e-6)
	check("ground.cross", moved.cross_m, 0.0, 1e-6)
	check("ground.heading", moved.heading_deg, 90.0, 1e-7)
	check("ground.motionless", moved.ground_mps, 0.0, 1e-7)
	check("ground.changed_width", p.view(c, {"runway": {"threshold_m": 2.0}}).over, false)
	check("ground.invalid", Runway.resolve({"forward": [0.0, 1.0, 0.0]}), {})
	check("ground.invalid_axis", Runway.resolve({"up": [0.0, 1.0, INF]}), {})
	var narrow := Runway.resolve({"threshold_m": -1.0, "length_m": 810.0, "width_m": 4.0})
	var shifted := c.state.duplicate()
	shifted.position_m = F.rotate(F.spin(F.IDENTITY, rate, c.state.elapsed_s), [3.0, R, 0.0])
	check("ground.side", Runway.read(shifted, narrow).over, false)
	check("ground.anchored", p.engage(c, "circuit") and p.advance(c, 0.25), true)
	check("ground.unlit", c.state.burned_kg, 0.0)
	check("ground.held", c.state.secured, true)
	check("ground.unstaged", p.view(c).lit, false)
	check("ground.warn", not p.view(c).warnings.is_empty(), true)


func steady() -> void:
	var c := aircraft({"position_m": [0.0, R + 150.0, 0.0], "velocity_mps": [0.0, 0.0, -65.0]})
	c.stage()
	var before := c.snapshot()
	var trim := Trim.solve(c, 65.0, {"gear": 0.0})
	check("trim.level", trim.converged, true)
	check("trim.spooled", trim.throttle, 0.24, 0.02)
	check("trim.incidence", trim.incidence_deg, 3.1, 0.15)
	check("trim.elevator", trim.pitch, 0.28, 0.015)
	var heavy := Trim.solve(c, 65.0, {"bank_deg": 40.0, "gear": 0.0})
	check("trim.turn", heavy.converged and heavy.alpha > trim.alpha and heavy.throttle > trim.throttle, true)
	var slow := Trim.solve(c, 30.0, {"gear": 0.0})
	check("trim.miss", slow.converged, false)
	check("trim.full_elevator", slow.pitch, 1.0)
	check("trim.unbalanced", slow.moment_nm < -1000.0, true)
	check("trim.impossible_vz", Trim.solve(c, 25.0, {"climb_mps": 50.0}), {})
	check("trim.vacuum", Trim.solve(c, 65.0, {"altitude_m": 2e5}), {})
	check("trim.invalid", Trim.solve(c, NAN), {})
	check("trim.detached", c.snapshot() == before, true)
	# Install the prediction on a separate physical body. Its actual
	# instantaneous six-axis forces must agree in the inertial frame.
	var initial := before.duplicate(true)
	initial.attitude_q = F.spin(F.IDENTITY, [1.0, 0.0, 0.0], trim.alpha - 0.5 * PI)
	initial.controls.throttle = trim.throttle
	initial.controls.pitch = trim.pitch
	initial.controls.gear = 0.0
	for r in initial.parts:
		if r.lit:
			r.spool = trim.throttle
	var held := Craft.new()
	check("trim.install", held.restore(initial), true)
	var s := held.state
	var force := F.rotate(s.attitude_q, s.force_body_n)
	var residual := F.add(force, Craft.O.gravity(s.position_m, s.environment.mu), s.mass_kg)
	check("trim.force_balance", F.norm(residual), 0.0, 0.1)
	check("trim.torque_balance", F.norm(s.torque_nm), 0.0, 0.1)
	check("trim.integrate", held.advance(0.5), true)
	check("trim.keep_height", s.altitude_m, 150.0, 0.03)
	check("trim.keep_speed", s.airspeed_mps, 65.0, 0.03)
	check("trim.spent", s.burned_kg > 0.0, true)


func authority() -> void:
	var opts := {"position_m": [0.0, R + 250.0, 0.0], "velocity_mps": [0.0, 0.0, -52.0]}
	var c := aircraft(opts)
	var p := Pilot.new()
	var report := p.view(c)
	var axes := ["pitch", "roll", "yaw"]
	for i in 3:
		var sign_axis := -1.0 if i == 2 else 1.0
		var axis: String = axes[i]
		var neutral: float = c.state.torque_nm[i]
		c.command(axis, 1.0)
		var up: float = (c.state.torque_nm[i] - neutral) * sign_axis
		check(axis + ".positive", report.authority.positive_nm[i], up, 0.1)
		c.command(axis, -1.0)
		var down: float = (c.state.torque_nm[i] - neutral) * sign_axis
		check(axis + ".negative", report.authority.negative_nm[i], down, 0.1)
		check(axis + ".directions", up > 0.0 and down < 0.0, true)
		c.command(axis, 0.0)
	var reduced := swift.duplicate(true)
	for part in reduced.parts:
		if part.part_id == "swift_aileron":
			part.enabled = false
	var disabled := aircraft(opts, reduced)
	var weak := p.view(disabled)
	check("missing.stable_ids", weak.wing.controls.roll, [])
	check("missing.no_moment", weak.authority.positive_nm[1], 0.0, 1e-6)
	check("missing.warn", weak.warnings.has("No enabled roll surface."), true)
	check("missing.steer", p.engage(disabled, "cruise", {"heading_deg": 270.0}), true)
	# The remaining rudder is mounted above the centre of mass and
	# contributes real roll. Replay its commands on an independent body.
	var manual := aircraft(opts, reduced)
	var ok := true
	for tick in 10:
		ok = ok and p.advance(disabled, 0.05)
		for key in ["throttle", "yaw", "pitch", "roll", "gear", "flap"]:
			ok = ok and manual.command(key, disabled.state.controls[key])
		ok = ok and manual.advance(0.05)
	check("missing.advance", ok, true)
	check("missing.roll", disabled.state.controls.roll, 0.0, 1e-6)
	check("missing.rudder", absf(disabled.state.controls.yaw) > 0.0, true)
	check("missing.cross_coupling", absf(p.view(disabled).bank_deg) > 0.1, true)
	check("missing.physical_only", manual.snapshot() == disabled.snapshot(), true)
	for part in reduced.parts:
		if part.part_id == "swift_fin":
			part.enabled = false
	var no_lateral := aircraft(opts, reduced)
	check("missing.unsteerable", p.engage(no_lateral, "cruise", {"heading_deg": 270.0}), true)
	check("missing.coast", p.advance(no_lateral, 0.5), true)
	check("missing.no_jump", absf(p.view(no_lateral).bank_deg) < 0.1, true)


func owner() -> void:
	var c := aircraft({"position_m": [0.0, R + 150.0, 0.0], "velocity_mps": [0.0, 0.0, -65.0]})
	c.stage()
	var a := Pilot.new()
	check("owner.clock", c.advance(0.03125), true)
	var opts := {"heading_deg": 57.0, "bank_deg": 20.0, "runway": {"aim_m": 296.0}}
	check("owner.arm", a.engage(c, "cruise", opts), true)
	opts.runway.aim_m = 0.0
	check("owner.options", a.snapshot().options.runway.aim_m, 296.0)
	check("owner.fly", a.advance(c, 4.53125), true)
	check("owner.roll", a.view(c).bank_deg, -20.0, 0.5)
	check("owner.change", a.view(c).heading_deg < 86.0, true)
	var original := a.snapshot()
	var pose := c.snapshot()
	var copy := Pilot.new()
	check("owner.match_idle", not copy.matches(c), true)
	check("owner.restore", copy.restore(original, c), true)
	check("owner.match_live", copy.matches(c), true)
	for choice in [{"mode": "bad"}, {"phase": "Downwind"}, {"next_tick": 0}, {"fuel_start": INF},
			{"trim_tick": -1}, {"schema": "outdated"}, {"unexpected": true}, {"start_tick": 2.5},
			{"stamp": {}}, {"options": {"bank_deg": false}}, {"trim": {"alpha": 0.0}}]:
		var broken := original.duplicate(true)
		broken.merge(choice, true)
		check("owner.reject_" + choice.keys()[0], copy.restore(broken, c), false)
	var broken := original.duplicate(true)
	broken.trim.alpha = NAN
	check("owner.nan_trim", copy.restore(broken, c), false)
	broken = original.duplicate(true)
	broken.stamp.controls.throttle = -1.0
	check("owner.stale_command", copy.restore(broken, c), false)
	broken = original.duplicate(true)
	broken.stamp.hardware[0][2] = false
	check("owner.stale_hardware", copy.restore(broken, c), false)
	check("owner.bad_speed", copy.engage(c, "cruise", {"airspeed_mps": INF}), false)
	check("owner.bad_grade", copy.engage(c, "approach", {"slope_deg": 0.0}), false)
	check("owner.bad_interval", copy.advance(c, -1.0), false)
	check("owner.atomic", copy.snapshot() == original and c.snapshot() == pose, true)
	check("owner.align", c.finish_interval(c.state.elapsed_s + 0.00001), true)
	check("owner.match_old_phase", not a.matches(c), true)
	check("owner.reconcile", a.advance(c, 0.0), true)
	check("owner.match_reconciled", a.matches(c), true)
	check("owner.old_phase", copy.restore(original, c), false)
	check("owner.new_phase", copy.restore(a.snapshot(), c), true)
	a.cancel(c)
	check("owner.inactive", a.snapshot(), {})
	check("owner.manual", a.active(), false)
	for key in ["throttle", "gear", "brake", "flap"]:
		check("owner.preserve_" + key, c.state.controls[key], pose.controls[key])
	for key in ["pitch", "roll", "yaw", "damping"]:
		check("owner.neutral_" + key, c.state.controls[key], 0.0)
	for key in ["position_m", "velocity_mps", "attitude_q", "angular_rps"]:
		check("owner.keep_" + key, c.state[key], pose[key])
	check("owner.input", c.command("roll", 0.6) and a.advance(c, 0.1), true)
	check("owner.match_manual", not copy.matches(c), true)
	check("owner.retained", c.state.controls.roll, 0.6)
	check("owner.independent_step", copy.advance(c, 1.0), false)
	check("owner.empty", copy.restore({}, c), true)
	check("owner.unknown", copy.restore("empty", c), false)


func glide() -> void:
	var c := aircraft({"hz": 60, "position_m": [0.0, R + 400.0, 0.0],
		"velocity_mps": [0.0, -10.0, -64.23]})
	var p := Pilot.new()
	check("glide.engage", p.engage(c, "cruise", {"altitude_m": 400.0}), true)
	check("glide.interval", p.advance(c, 10.0), true)
	var v := p.view(c)
	check("glide.gliding", v.climb_mps, -10.0, 1.0)
	check("glide.speed", v.airspeed_mps, 65.0, 0.3)
	check("glide.cost", v.altitude_m, 300.0, 5.0)
	check("glide.no_power", v.thrust_n, 0.0)
	check("glide.no_stage", v.stage, 0)
	check("glide.no_fuel", v.burned_kg, 0.0)
	check("glide.no_balance", v.trim.converged, false)
	check("glide.energy", v.drag_n * v.airspeed_mps, -v.weight_n * v.climb_mps, 2200.0)


func depletion() -> void:
	# Consume the last fraction of a tick on a live motor. Snapshot on
	# each side of the event, never adjusting the tank after ignition.
	var lean := swift.duplicate(true)
	for part in lean.parts:
		if part.part_id == "swift_fuselage":
			part.fill = 0.0007
	var c := aircraft({"hz": 60, "position_m": [0.0, R + 400.0, 0.0],
		"velocity_mps": [0.0, 0.0, -65.0]}, lean)
	var kg: float = c.state.mass_kg
	var pilot := Pilot.new()
	c.stage()
	check("depletion.stock", c.state.fuel_kg, 0.35, 1e-12)
	check("depletion.arm", pilot.engage(c, "cruise", {"altitude_m": 400.0}), true)
	var events := []
	var observer := func(kind, at): events.append([kind, at])
	check("depletion.before", pilot.advance(c, 5.8046875, observer), true)
	check("depletion.paid", c.state.thrust_n > 0.0 and c.state.fuel_kg > 0.0, true)
	check("depletion.fraction", c.state.partial_tick > 0.0, true)
	var shadow := Craft.new()
	var copy := Pilot.new()
	check("depletion.duplicate", shadow.restore(c.snapshot()) and copy.restore(pilot.snapshot(), shadow), true)
	check("depletion.whole", pilot.advance(c, 12.0, observer), true)
	check("depletion.once", events.size(), 1)
	var event: Array = events[0] if events else ["", 0.0]
	check("depletion.kind", event[0], "Fuel depleted")
	check("depletion.intermediate", event[1] > 349.0 / 60.0 and event[1] < 350.0 / 60.0, true)
	var replay := []
	var notify := func(kind, at): replay.append([kind, at])
	check("depletion.approach", copy.advance(shadow, 0.015625, notify), true)
	check("depletion.no_early_event", replay, [])
	check("depletion.cross", copy.advance(shadow, 0.015625, notify), true)
	check("depletion.exact", replay, events)
	check("depletion.empty", shadow.state.fuel_kg, 0.0)
	check("depletion.thrust", shadow.state.thrust_n, 0.0)
	check("depletion.charged", shadow.state.burned_kg, 0.35, 1e-12)
	var impulse: float = shadow.state.impulse_ns
	var after := shadow.snapshot()
	var active := copy.snapshot()
	shadow = Craft.new()
	copy = Pilot.new()
	check("depletion.after", shadow.restore(after) and copy.restore(active, shadow), true)
	check("depletion.remaining", copy.advance(shadow, 11.96875, notify), true)
	check("depletion.no_borrow", shadow.state.impulse_ns, impulse)
	check("depletion.mass", kg - shadow.state.mass_kg, 0.35, 1e-9)
	check("depletion.no_repeat", replay, events)
	check("depletion.same_body", c.snapshot() == shadow.snapshot(), true)
	check("depletion.same_control", pilot.snapshot() == copy.snapshot(), true)
	var state := copy.view(shadow)
	check("depletion.warning", state.starved and not state.warnings.is_empty(), true)
	check("depletion.glide", state.climb_mps, -12.0, 1.0)
	check("depletion.speed", state.airspeed_mps, 65.0, 0.25)
	check("depletion.loss", state.altitude_m < 300.0 and state.altitude_m > 220.0, true)


func crosswind() -> void:
	var spin := [-0.0001, 0.00004, 0.0]
	var r := [0.0, R + 50.0, 690.0]
	var v := F.add(F.cross(spin, r), [0.0, -2.7, -48.9])
	var c := aircraft({"hz": 60, "position_m": r, "velocity_mps": v,
		"environment": {"rotation_rps": spin, "wind_mps": [3.0, 0.0, -1.0]}})
	c.stage()
	var p := Pilot.new()
	check("wind.engage", p.engage(c, "approach"), true)
	check("wind.acquire", p.advance(c, 11.0), true)
	var track := p.view(c)
	check("wind.crab", track.nose_deg, -rad_to_deg(asin(3.0 / 48.0)), 0.25)
	check("wind.track", track.track_deg, 0.0, 0.2)
	check("wind.sideslip", track.beta_deg, 0.0, 0.15)
	check("wind.inertial", c.state.speed_mps > 180.0, true)
	check("wind.late", p.advance(c, 8.0), true)
	var flare := p.view(c)
	check("wind.flare", p.status, "Flare")
	check("wind.decrab", flare.nose_deg, 0.0, 0.25)
	check("wind.wing_low", flare.bank_deg < -0.1 and flare.controls.yaw > 0.0, true)
	check("wind.land", p.advance(c, 14.0), true)
	var stopped := p.view(c)
	check("wind.parked", p.status, "Parked")
	check("wind.stationary", stopped.ground_mps, 0.0, 0.12)
	check("wind.in_motion", c.state.speed_mps > 150.0, true)
	check("wind.relative_air", stopped.airspeed_mps, sqrt(10.0), 0.2)
	check("wind.line", stopped.cross_m, 0.0, 2.0)
	check("wind.impact", stopped.impact_mps < 2.2, true)
	check("wind.support", stopped.contact_count, 3)
	check("wind.position", stopped.along_m, 580.0, 12.0)
	check("wind.runway", stopped.over, true)
