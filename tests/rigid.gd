extends SceneTree
## SIM-01/02/03 + YARD-04. Analytical references use an independent test part
## book. The final flight cases use both actual assembly bay catalog families.
const Craft = preload("res://core/rigid/craft.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Frame = preload("res://core/rigid/frame.gd")
const R := 1600000.0
const MU := 2.4e13
const VACUUM := {"mu": 0.0, "density_kg_m3": 0.0, "pressure_pa": 0.0}
var count := 0
var failed := 0


class Reference:
	static func get_part(id: String) -> Dictionary:
		if id not in ["bus", "rack", "tank", "test", "fixed", "split", "panel", "block", "fan", "wheel", "radiator", "link"]:
			return {}
		var size := Vector3(1, 1, 1)
		var mass := 100.0
		var engine := {}
		var specs := {}
		var fuel := 0.0
		var surfaces := []
		match id:
			"bus": mass = 1000.0
			"tank": fuel = 12.0
			"radiator": specs = {"specific_heat_j_kg_k": 1000.0, "emissivity": 1.0}
			"link": specs = {"specific_heat_j_kg_k": 1000.0, "conductivity_w_m_k": 220.0, "emissivity": 0.0}
			"wheel": specs = {"torque_nm": 10.0, "momentum_nms": 5.0}
			"block": size = Vector3(2, 4, 6)
			"split": specs.release_ns = 120.0
			"test", "fixed":
				engine = {"thrust_n": 9806.65, "exhaust_mps": 2451.6625,
					"point_m": Vector3.ZERO, "direction": Vector3.UP, "kind": "liquid",
					"propellant": "water", "gimbal_rad": 0.1 if id == "test" else 0.0, "spool_s": 0.0}
			"fan": surfaces = [{"normal": Vector3.BACK, "chord": Vector3.UP,
				"area_m2": 1.0, "cl_alpha": 5.0, "cl_max": 1.0, "cd0": 0.02,
				"aspect": 4.0, "control": "roll", "deflect_rad": 0.25}]
		return {"id": id, "name": id, "shape": "box", "size_m": size, "radius_m": 0.5,
			"length_m": size.y, "dry_kg": mass, "fuel_kg": fuel, "propellant": "water",
			"engine": engine, "gear": {}, "specs": specs, "surfaces": surfaces,
			"aero": {"area_m2": 2.0, "cd": 0.5 if id == "panel" else 0.0}}


	static func performance(p: Dictionary, pressure: float, throttle: float, _mach: float, _rho: float) -> Dictionary:
		var factor := 1.0 - 0.15 * pressure / 101325.0
		return {"flow_kg_s": throttle * 4.0, "thrust_n": p.engine.thrust_n * throttle * factor,
			"exhaust_mps": p.engine.exhaust_mps * factor}


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected if tolerance == 0.0 else absf(actual - expected) <= tolerance
	if not ok:
		failed += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "RIGID." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func part(id: int, name: String, p := Vector3.ZERO, parent := 1, stage := 0, fill := 1.0, basis := Basis.IDENTITY) -> Dictionary:
	return {"id": id, "part_id": name, "parent": 0 if id == 1 else parent, "stage": stage,
		"fill": fill, "enabled": true, "transform": Transform3D(basis, p)}


func make(parts: Array, opts := {}) -> Craft:
	var initial := {"environment": VACUUM, "position_m": [0.0, 1800000.0, 0.0]}
	initial.merge(opts, true)
	var c := Craft.new(Reference)
	assert(c.configure({"name": "Test vehicle", "bay": "vertical", "parts": parts}, initial), c.reason)
	return c


func _initialize() -> void:
	geometry()
	engines()
	air()
	split()
	coast()
	transition()
	aeroflight()
	spin()
	rotors()
	suspension()
	checkpoint()
	refinement()
	heat()
	structure()
	entry_heat()
	pools()
	rocket()
	aircraft()
	print("DONE ", count)
	quit(1 if failed else 0)


func geometry() -> void:
	var pair := [part(1, "bus"), part(2, "rack", Vector3(2, 0, 0)), part(3, "rack", Vector3(-2, 0, 0))]
	var c := make(pair)
	check("mass", c.state.mass_kg, 1200.0)
	check("balanced", c.state.com_m, [0.0, 0.0, 0.0])
	check("ixx", c.state.inertia_kg_m2[0], 200.0, 1e-8)
	check("iyy", c.state.inertia_kg_m2[1], 1000.0, 1e-8)
	check("izz", c.state.inertia_kg_m2[2], 1000.0, 1e-8)
	var rack = c.detach([3])
	check("free", rack.state.mass_kg, 100.0)
	check("asymmetric", c.state.com_m[0], 2.0 / 11.0, 1e-9)
	check("moment", 22000.0 * c.state.com_m[0], 4000.0, 1e-8)
	var b := make([part(1, "block", Vector3.ZERO, 0, 0, 0.0, Basis(Vector3.BACK, PI / 4))])
	check("rotated.ixx", b.state.inertia_kg_m2[0], 100.0 * 46.0 / 12.0, 1e-4)
	check("rotated.ixy", b.state.inertia_kg_m2[3], 50.0, 1e-4)
	var prior := c.snapshot()
	pair[2].id = 2
	check("duplicate", c.configure({"parts": pair}), false)
	check("atomic", c.snapshot() == prior, true)


func engines() -> void:
	var assembly := [part(1, "bus"), part(2, "tank", Vector3.UP, 1, 0, 1.0 / 12.0),
		part(3, "test", Vector3.DOWN)]
	var c := make(assembly, {"hz": 30})
	var events := []
	c.stage()
	c.command("throttle", 1.0)
	c.advance(1.0, func(kind, at): events.append([kind, at]))
	check("burn.mass", c.state.mass_kg, 1200.0, 1e-9)
	check("burn.used", c.state.burned_kg, 1.0, 1e-10)
	check("burn.empty", c.state.fuel_kg, 0.0)
	check("burn.impulse", c.state.impulse_ns, 2451.6625, 1e-7)
	check("burn.velocity", c.state.velocity_mps[1], 2451.6625 * log(1201.0 / 1200.0), 2e-8)
	check("burn.balanced", c.state.angular_rps, [0.0, 0.0, 0.0])
	check("burn.event", events[0][0], "Fuel depleted")
	check("burn.epoch", events[0][1], 0.25, 1e-12)
	var p := make(assembly, {"environment": {"mu": 0.0}, "position_m": [0, R + 5.0, 0]})
	p.stage()
	p.command("throttle", 1.0)
	p.advance(1.0 / 120.0)
	check("pressure.thrust", p.state.thrust_n < 8500.0, true)
	check("pressure.flow", p.state.burned_kg, 4.0 / 120.0, 1e-9)
	check("pressure.isp", p.state.isp_s < 230.0, true)
	var g := make(assembly)
	g.stage()
	g.command("throttle", 1.0)
	g.command("pitch", 1.0)
	g.advance(0.1)
	check("gimbal.pitch", g.state.angular_rps[0] > 0.0, true)
	check("gimbal.angle", g.state.attitude_q[0] > 0.0, true)
	check("gimbal.mass_shift", g.state.com_m[1] < 1.0 / 1201.0, true)


func air() -> void:
	var env := {"mu": 0.0, "density_kg_m3": 1.2}
	var options := {"environment": env, "velocity_mps": [0, 100.0, 0], "position_m": [0, R, 0]}
	var c := make([part(1, "panel")], options)
	check("dynamic", c.state.dynamic_pressure_pa, 6000.0, 1e-7)
	check("drag", c.state.aero_body_n[1], -6000.0, 1e-4)
	env.wind_mps = [0, 100.0, 0]
	var still := make([part(1, "panel")], options)
	check("wind", still.state.airspeed_mps, 0.0)
	check("zero_drag", still.state.aero_body_n, [0.0, 0.0, 0.0])
	env.wind_mps = [0, 0, 0]
	options.position_m = [0, R + 10, 0]
	var wing := make([part(1, "bus"), part(2, "fan", Vector3(2, 0, 0)),
		part(3, "fan", Vector3(-2, 0, 0), 1, 0, 1.0, Basis(Vector3.UP, PI))], options)
	wing.command("roll", 1.0)
	wing.advance(0.05)
	check("roll", wing.state.angular_rps[1] > 0.0, true)
	check("asymmetry", wing.state.angular_rps[0], 0.0, 1e-5)


func split() -> void:
	var c := make([part(1, "bus"), part(2, "split", Vector3(0, -2, 0)),
		part(3, "rack", Vector3(0, -4, 0), 2)], {"angular_rps": [0, 0, 1], "velocity_mps": [5, 3, 0]})
	var children := c.stage()
	check("split.count", children.size(), 1)
	var falling: Craft = children[0]
	check("split.mass", c.state.mass_kg + falling.state.mass_kg, 1200.0)
	check("split.offset", c.state.position_m[1] - falling.state.position_m[1], 3.0, 1e-9)
	check("split.spin", falling.state.velocity_mps[0] - c.state.velocity_mps[0], 3.0, 1e-8)
	check("split.kick", c.state.velocity_mps[1], 3.12, 1e-8)
	check("split.balance", c.state.velocity_mps[1] * 1000.0 + falling.state.velocity_mps[1] * 200.0, 3600.0, 1e-7)
	check("split.once", c.stage().is_empty(), true)
	c.advance(1.0)
	falling.advance(1.0)
	check("split.distinct", c.state.position_m[1] - falling.state.position_m[1], 3.72, 1e-7)


func coast() -> void:
	var radius := R + 200000.0
	var speed := sqrt(MU / radius)
	var v := [speed * 0.6, 0.0, -speed * 0.8]
	var options := {"environment": {}, "velocity_mps": v}
	var c := make([part(1, "bus")], options)
	check("orbit.peri", c.state.periapsis_m, 200000.0, 1e-6)
	check("orbit.apo", c.state.apoapsis_m, 200000.0, 1e-6)
	var period := TAU * radius / speed
	var dt := roundf(40.0 * period * 120.0) / 120.0
	c.advance(dt)
	var theta := TAU * dt / period
	check("orbit.x", c.state.position_m[0], 0.6 * radius * sin(theta), 2e-5)
	check("orbit.y", c.state.position_m[1], radius * cos(theta), 2e-5)
	check("orbit.z", c.state.position_m[2], -0.8 * radius * sin(theta), 2e-5)
	check("orbit.speed", c.state.speed_mps, speed, 1e-8)


func spin() -> void:
	var r := 1800000.0
	var v := sqrt(MU / r)
	var o := {"environment": {}, "velocity_mps": [0.0, 0.0, -v], "angular_rps": [0.0, 0.314, 0.0]}
	var c := make([part(1, "block")], o)
	var dt := 80.0
	c.advance(dt)
	check("spin.orbit", c.state.altitude_m, 200000.0, 1e-5)
	check("spin.phase", c.state.attitude_q[1], sin(0.5 * dt * 0.314), 1e-8)
	check("spin.rate", c.state.angular_rps[1], 0.314, 1e-9)
	var t := make([part(1, "block")], {"angular_rps": [0.12, -0.3, 0.2]})
	var l0 := Frame.apply(t.state.inertia_kg_m2, t.state.angular_rps)
	var energy := Frame.dot(l0, t.state.angular_rps)
	t.advance(30.0)
	var l1 := Frame.apply(t.state.inertia_kg_m2, t.state.angular_rps)
	var inertial := Frame.rotate(t.state.attitude_q, l1)
	check("spin.momentum", Frame.norm(Frame.add(l0, inertial, -1.0)), 0.0, 1e-7)
	check("spin.energy", Frame.dot(l1, t.state.angular_rps), energy, 2e-5)
	check("spin.normalized", Frame.dot(t.state.attitude_q, t.state.attitude_q) + t.state.attitude_q[3] ** 2, 1.0, 1e-12)


func rotors() -> void:
	var c := make([part(1, "wheel")])
	c.command("roll", 1.0)
	c.advance(1.0)
	check("wheel.capacity", c.state.wheel_nms[1], -5.0, 1e-10)
	check("wheel.response", c.state.angular_rps[1], 0.3, 1e-9)
	check("wheel.saturated", c.state.wheel_saturated, true)
	c.advance(2.0)
	check("wheel.stop", c.state.angular_rps[1], 0.3, 1e-9)
	c.command("roll", -1.0)
	c.advance(0.5)
	check("wheel.unload", Frame.norm(c.state.wheel_nms), 0.0, 1e-9)
	check("wheel.angular", Frame.norm(c.state.angular_rps), 0.0, 1e-8)


func suspension() -> void:
	var c := make([part(1, "bus")], {"environment": {}, "position_m": [0, R + 10, 0]})
	check("anchor.in_air", c.command("secure"), false)
	check("anchor.arm", c.command("secure_on_contact", 1), true)
	var events := []
	c.advance(10.0, func(kind, at): events.append([kind, at]))
	check("anchor.event", events[0][0], "Touchdown")
	check("anchor.time", events[0][1], sqrt(19.0 / 9.375), 1.0 / 120.0)
	check("anchor.stopped", c.state.secured, true)
	check("anchor.impact", c.state.impact_mps, sqrt(19.0 * 9.375), 0.1)
	var before := c.snapshot()
	c.advance(300.0 * 86400.0)
	check("anchor.height", c.state.position_m, before.position_m)
	check("anchor.elapsed", c.state.elapsed_s, 10.0 + 300.0 * 86400.0)
	check("anchor.mass", c.state.burned_kg, 0.0)
	check("anchor.release", c.command("release"), true)
	check("anchor.free", c.state.secured, false)
	var spin := {"rotation_rps": [0.0, 0.0, 0.001]}
	var moving := Craft.new(Reference)
	check("rotating.ready", moving.configure({"parts": [part(1, "bus")]}, {"environment": spin}), true)
	check("rotating.secure", moving.command("secure"), true)
	moving.advance(1000.0)
	check("rotating.pos", moving.state.position_m[0], -(R + 0.5) * sin(1.0), 1e-6)
	check("rotating.air", moving.state.airspeed_mps, 0.0, 1e-8)


func checkpoint() -> void:
	var parts := [part(1, "bus"), part(2, "tank", Vector3.UP), part(3, "test", Vector3.DOWN)]
	var c := make(parts)
	c.stage()
	c.command("throttle", 0.75)
	c.command("yaw", 0.3)
	c.advance(0.125125)
	var saved := c.snapshot()
	var copy := Craft.new(Reference)
	check("resume.valid", copy.restore(saved), true)
	c.advance(1.25)
	for i in 5:
		copy.advance(0.25)
	check("resume.same", copy.snapshot() == c.snapshot(), true)
	var parsed := Craft.new(Reference)
	check("resume.json", parsed.restore(JSON.parse_string(JSON.stringify(saved, "", true, true))), true)
	parsed.advance(1.25)
	check("resume.speed", parsed.state.speed_mps, c.state.speed_mps, 1e-8)
	for id in ["q", "nan", "cycle", "orphan", "unknown", "negative", "fraction", "inflate", "tick", "axis", "receipt"]:
		var bad := saved.duplicate(true)
		match id:
			"q": bad.attitude_q = [0, 0, 0, 0]
			"nan": bad.position_m[0] = NAN
			"cycle":
				bad.parts[1].parent = 3
				bad.parts[2].parent = 2
			"orphan": bad.parts[1].parent = 100
			"unknown": bad.parts[0].part_id = "missing"
			"negative": bad.parts[1].fuel_kg = -1
			"fraction": bad.partial_tick = 1.0
			"inflate": bad.parts[1].fuel_kg += 0.1
			"tick": bad.tick = 2.5
			"axis": bad.controls.roll = 1.1
			"receipt": bad.impulse_ns = "unknown"
		check("reject." + id, copy.restore(bad), false)
	check("reject.atomic", copy.snapshot() == c.snapshot(), true)
	check("reject.interval", c.advance(-1.0), false)
	check("reject.control", c.command("throttle", INF), false)


func refinement() -> void:
	var speeds := []
	var duration := 1.0
	var density := 1.2
	var rho := density * exp(-10.0 / 7500.0)
	# Tangential wind-free reference in a nearly flat local tangent plane.
	var exact := 100.0 / (1.0 + 0.5 * rho * 100.0 * duration / 100.0)
	for hz in [30, 60, 120]:
		var options := {"hz": hz, "environment": {"mu": 0.0, "density_kg_m3": density},
			"position_m": [0.0, R + 10.0, 0.0], "velocity_mps": [0.0, 0.0, -100.0],
			"attitude_q": [-sqrt(0.5), 0.0, 0.0, sqrt(0.5)]}
		var c := make([part(1, "panel")], options)
		c.advance(duration)
		speeds.append(absf(c.state.speed_mps - exact))
	check("refine.60", speeds[1] < speeds[0], true)
	check("refine.120", speeds[2] < speeds[1], true)
	check("refine.absolute", speeds[2], 0.0, 0.11)


func pools() -> void:
	var all := [part(1, "bus"), part(2, "tank", Vector3.UP, 1, 0, 0.25),
		part(3, "tank", Vector3.DOWN, 1, 0, 0.75), part(4, "fixed"), part(5, "fixed")]
	var c := make(all)
	c.stage()
	c.command("throttle", 1.0)
	c.advance(0.75)
	check("pool.share1", c.state.parts[1].fuel_kg, 1.5, 1e-10)
	check("pool.share2", c.state.parts[2].fuel_kg, 4.5, 1e-10)
	check("pool.flow", c.state.flow_kg_s, 8.0, 1e-10)
	all[2].enabled = false
	var shut := make(all)
	shut.stage()
	shut.command("throttle", 1.0)
	shut.advance(1.0)
	check("pool.disabled", shut.state.parts[2].fuel_kg, 9.0)
	check("pool.used", shut.state.burned_kg, 3.0, 1e-12)
	check("pool.dry", shut.state.starved, true)
	all.append(part(6, "split", Vector3.DOWN, 1, 1))
	all[2].enabled = true
	all[2].parent = 6
	var isolated := make(all)
	isolated.stage()
	isolated.command("throttle", 1.0)
	isolated.advance(1.0)
	check("pool.isolated", isolated.state.fuel_kg, 9.0, 1e-10)
	var detached := isolated.stage()
	check("pool.released", detached.size(), 1)
	check("pool.retained", isolated.state.fuel_kg, 0.0, 1e-10)
	check("pool.child", detached[0].state.fuel_kg, 9.0, 1e-10)


func _stack(two: bool) -> Dictionary:
	var parts := [part(1, "pod")]
	var h: float = Catalog.get_part("pod").length_m / 2.0
	parts.append(part(2, "veil_400", Vector3(0, h + 0.5 * Catalog.get_part("veil_400").length_m, 0)))
	var names := ["drum", "kite"]
	if two:
		names.append_array(["split_160", "cask", "towline"])
	var parent := 1
	for id in names:
		var length: float = Catalog.get_part(id).length_m
		var stage := 1 if two and id in ["kite", "split_160"] else 0
		var row := part(parts.size() + 1, id, Vector3(0, -h - 0.5 * length, 0), parent, stage)
		parent = row.id
		parts.append(row)
		h += length
	return {"name": "Staged rocket" if two else "Sounding rocket", "bay": "vertical", "parts": parts}


func rocket() -> void:
	var dart := Craft.new()
	check("rocket.configure", dart.configure(_stack(false)), true)
	check("rocket.align", dart.state.attitude_q, Frame.IDENTITY)
	var events := []
	var callback := func(kind, at): events.append([kind, at])
	dart.stage()
	dart.command("throttle", 1.0)
	check("rocket.no_clamp", dart.command("secure"), false)
	dart.advance(9.0, callback)
	check("rocket.first_event", events[0][0], "Liftoff")
	check("rocket.ascent", dart.state.altitude_m > 100.0, true)
	check("rocket.no_drift", dart.state.angular_rps, Frame.ZERO)
	check("rocket.air", dart.state.dynamic_pressure_pa > 350.0, true)
	check("rocket.no_cross", dart.state.horizontal_mps, 0.0, 1e-6)
	dart.command("cut")
	dart.command("secure_on_contact", 1.0)
	dart.advance(4.0, callback)
	var bare := Craft.new()
	check("rocket.fork", bare.restore(dart.snapshot()), true)
	dart.command("parachute")
	dart.advance(2.0, callback)
	check("rocket.inflating", dart.state.parts[1].canopy > 0.0 and dart.state.parts[1].canopy < 1.0, true)
	dart.advance(10.0, callback)
	bare.advance(12.0)
	check("rocket.recovery", dart.state.secured and bare.state.secured, true)
	check("rocket.braking", dart.state.impact_mps < bare.state.impact_mps, true)
	check("rocket.contact", events[-2][0], "Touchdown")
	check("rocket.tied", events[-1][0], "Secured")
	check("rocket.time", events[-1][1] > 19.0 and events[-1][1] < 22.0, true)
	check("rocket.support", dart.state.ground_n < dart.state.mass_kg * 10.0, true)
	var reload := Craft.new()
	check("rocket.anchor_save", reload.restore(JSON.parse_string(JSON.stringify(dart.snapshot(), "", true, true))), true)
	check("rocket.held", reload.state.secured, true)
	check("rocket.relaunch", reload.command("throttle", 1.0), true)
	check("rocket.freed", reload.state.secured, false)
	var spire := Craft.new()
	check("stack.configure", spire.configure(_stack(true)), true)
	spire.stage()
	spire.command("throttle", 1.0)
	spire.advance(12.0)
	check("stack.first", spire.state.parts[2].fuel_kg, 5700.0)
	var total: float = spire.state.mass_kg
	var at: float = spire.state.elapsed_s
	var stages := spire.stage()
	check("stack.count", stages.size(), 1)
	var first: Craft = stages[0]
	check("stack.epoch", first.state.elapsed_s, at)
	check("stack.mass", first.state.mass_kg + spire.state.mass_kg, total, 1e-8)
	check("stack.split", first.state.parts.size(), 3)
	check("stack.power", spire.state.parts[3].lit, true)
	first.command("cut")
	first.command("secure_on_contact", 1.0)
	first.advance(60.0)
	spire.advance(2.0)
	check("stack.upper", spire.state.vertical_mps > 0, true)
	check("stack.consume", spire.state.fuel_kg < 5700.0, true)
	check("stack.lower", first.state.secured, true)
	check("stack.custody", first.state.fuel_kg > 0.0, true)
	check("stack.reload", reload.restore(first.snapshot()), true)


func _jet() -> Dictionary:
	var flip := Basis(Vector3.UP, PI)
	var parts := [part(1, "swift_cockpit", Vector3(0, 3.25, 0)),
		part(2, "swift_fuselage"), part(3, "swift_engine", Vector3(0, -3, 0), 2)]
	for side in [1, -1]:
		var basis := flip if side < 0 else Basis.IDENTITY
		var wing := parts.size() + 1
		parts.append(part(wing, "swift_wing", Vector3(3.8 * side, 0.1, 0), 2, 0, 1.0, basis))
		parts.append(part(wing + 1, "swift_tail", Vector3(2.05 * side, -3.25, 0), 3, 0, 1.0, basis))
		parts.append(part(wing + 2, "swift_aileron", Vector3(4.85 * side, -1.64, 0), wing, 0, 1.0, basis))
		parts.append(part(wing + 3, "swift_flap", Vector3(2.2 * side, -1.65, 0), wing, 0, 1.0, basis))
		parts.append(part(wing + 4, "swift_gear", Vector3(1.4 * side, -0.42, -1.35), 2))
		parts.append(part(wing + 5, "swift_intake", Vector3(1.1 * side, 1.15, 0), 2, 0, 1.0, basis))
	parts.append(part(16, "swift_fin", Vector3(0, -3, 1.625), 3))
	parts.append(part(17, "swift_gear", Vector3(0, 2.8, -1.35)))
	return {"name": "Swift flight test", "bay": "horizontal", "parts": parts}


func aircraft() -> void:
	var plane := Craft.new()
	check("jet.configure", plane.configure(_jet()), true)
	var s := plane.state
	check("jet.forward", Frame.rotate(s.attitude_q, [0.0, 1.0, 0.0])[2], -1.0, 1e-12)
	plane.advance(1.0)
	check("jet.support", s.ground_n, s.mass_kg * 9.375, 100.0)
	check("jet.rest", s.speed_mps, 0.0, 0.01)
	plane.stage()
	plane.command("throttle", 1.0)
	plane.command("damping", 0.75)
	plane.advance(8.0)
	check("jet.taxi", s.speed_mps > 40.0 and s.ground_n > 0.0, true)
	var brakes := Craft.new()
	check("jet.fork", brakes.restore(plane.snapshot()), true)
	brakes.command("cut")
	brakes.command("brake", 1.0)
	brakes.advance(1.0)
	check("jet.braking", brakes.state.speed_mps < s.speed_mps - 4.0, true)
	plane.command("pitch", 0.9)
	plane.advance(2.0)
	check("jet.lift", s.ground_n == 0.0 and s.altitude_m > 8.0, true)
	check("jet.climb", s.vertical_mps > 7.0, true)
	plane.command("pitch", 0.19)
	plane.command("gear", 0.0)
	plane.advance(3.0)
	check("jet.trim", s.altitude_m > 30.0, true)
	plane.command("roll", 0.4)
	plane.advance(1.15)
	check("jet.bank", s.angular_rps[1] > 0.2, true)
	plane.command("roll", 0)
	plane.command("pitch", 0.3)
	plane.advance(4.0)
	check("jet.turn", s.position_m[0] > 15.0 and s.velocity_mps[0] > 10.0, true)
	check("jet.sustained", s.position_m[2] < -700.0 and s.vertical_mps > 5.0, true)
	check("jet.usage", s.fuel_kg + s.burned_kg, 500.0, 1e-8)
	check("jet.inspect", Frame.array(plane.transform_of(1).origin), [0.0, 3.25, 0.0])


func transition() -> void:
	var ra := R + 180000.0
	var rp := R + 40000.0
	var a := 0.5 * (ra + rp)
	var e := 1.0 - rp / a
	var speed := sqrt(MU * (2.0 / ra - 1.0 / a))
	var boundary := TAU - acos((1.0 - (R + 80000.0) / a) / e)
	var entry := (boundary - e * sin(boundary) - PI) * sqrt(a ** 3 / MU)
	var p := {"position_m": [0.0, ra, 0.0], "velocity_mps": [0.0, 0.0, -speed],
		"environment": {}, "attitude_q": [-sqrt(0.5), 0.0, 0.0, sqrt(0.5)]}
	var probe := make([part(1, "panel")], p)
	probe.advance(1.0)
	check("entry.batched", not probe.state.coast.is_empty(), true)
	if probe.state.coast.is_empty():
		return
	var before := floorf(entry * 120.0 - 4.0) / 120.0
	probe.advance(before - 1.0)
	check("entry.vacuum", probe.state.altitude_m >= 80000.0, true)
	check("entry.airless", probe.state.dynamic_pressure_pa, 0.0)
	var other := Craft.new(Reference)
	check("entry.saved", other.restore(probe.snapshot()), true)
	probe.advance(10.0)
	for i in 10:
		other.advance(1.0)
	check("entry.partition", other.snapshot() == probe.snapshot(), true)
	check("entry.in_air", probe.state.altitude_m < 80000.0 and probe.state.dynamic_pressure_pa > 0.0, true)
	check("entry.drag", probe.state.specific_energy < -0.5 * MU / a, true)
	for id in ["outward", "parabola", "radial"]:
		var v := {"outward": [0.0, 2000.0, 5700.0], "parabola": [sqrt(2.0 * MU / ra), 0.0, 0.0],
			"radial": [0.0, 6500.0, 0.0]}
		p.velocity_mps = v[id]
		var vessel := make([part(1, "bus")], p)
		var en: float = vessel.state.specific_energy
		vessel.advance(1.0)
		check(id + ".batch", not vessel.state.coast.is_empty(), true)
		if vessel.state.coast.is_empty():
			continue
		vessel.advance(90.0 * 86400.0)
		check(id + ".range", vessel.state.altitude_m > 1e8, true)
		check(id + ".energy", vessel.state.specific_energy, en, 1e-6)
		check(id + ".restore", other.restore(vessel.snapshot()), true)


func aeroflight() -> void:
	var pair := [part(1, "bus"), part(2, "fan", Vector3(3, 0, 0)), part(3, "fan", Vector3(-3, 0, 0))]
	var env := {"mu": 0.0, "rotation_rps": [0.0, 1.0, 0.0]}
	var t := make(pair, {"environment": env, "position_m": [0.0, R + 10.0, 0.0], "angular_rps": env.rotation_rps})
	check("air.corotation", t.state.torque_nm, Frame.ZERO)
	var cls := []
	for degrees in [0.0, 12.0, 65.0]:
		var alpha := deg_to_rad(degrees)
		var heading := [0.0, cos(alpha), -sin(alpha)]
		var lift := [0.0, sin(alpha), cos(alpha)]
		var model := make(pair, {"environment": {"mu": 0.0}, "position_m": [0.0, R + 10.0, 0.0],
			"velocity_mps": Frame.scale(heading, 80.0)})
		check("air.drag." + str(degrees), Frame.dot(model.state.aero_body_n, heading) < 0.0, true)
		cls.append(Frame.dot(model.state.aero_body_n, lift) / (model.state.dynamic_pressure_pa * 2.0))
	check("air.symmetric", cls[0], 0.0, 1e-8)
	check("air.lift", cls[1] > 0.7, true)
	check("air.stall", cls[2] < cls[1] * 0.5, true)
	var options := {"environment": {}, "velocity_mps": [0.0, 0.0, -sqrt(MU / 1800000.0)],
		"angular_rps": [0.13, -0.21, 0.08]}
	var top := make(pair, options)
	var initial := top.state.duplicate(true)
	var h := Frame.apply(initial.inertia_kg_m2, initial.angular_rps)
	var energy := Frame.dot(initial.angular_rps, h)
	var short := Craft.new(Reference)
	check("precession.start", short.restore(top.snapshot()), true)
	top.advance(120.0)
	short.advance(10.0)
	short.advance(110.0)
	check("precession.partition", short.snapshot() == top.snapshot(), true)
	var after := Frame.apply(top.state.inertia_kg_m2, top.state.angular_rps)
	var world := Frame.rotate(top.state.attitude_q, after)
	check("precession.h", Frame.norm(Frame.add(world, h, -1.0)), 0.0, 1e-9)
	check("precession.energy", Frame.dot(top.state.angular_rps, after), energy, 1e-9)
	check("precession.reload", short.restore(top.snapshot()), true)


func heat() -> void:
	var surface := make([part(1, "radiator")], {"analysis": true, "temperatures_k": {"1": 1000.0}})
	surface.advance(2.0)
	var sigma := 5.670374419e-8
	var target := 1000.0 / pow(1.0 + 3.0 * sigma * 6.0 * 1000.0 ** 3 * 2.0 / 100000.0, 1.0 / 3.0)
	check("thermal.radiation", surface.inspect(1).temperature_k, target, 1e-8)
	check("thermal.emitted", surface.state.analysis.radiated_j, (1000.0 - target) * 100000.0, 1e-3)
	var pair := [part(1, "link"), part(2, "link", Vector3.UP)]
	var coupled := make(pair, {"analysis": true, "temperatures_k": {"1": 700.0, "2": 300.0}})
	coupled.advance(10.0)
	var a: Dictionary = coupled.inspect(1)
	var b: Dictionary = coupled.inspect(2)
	check("thermal.transferred", b.temperature_k > 300.0 and a.temperature_k < 700.0, true)
	check("thermal.balance", a.temperature_k + b.temperature_k, 1000.0, 1e-8)
	check("thermal.conduction", a.conducted_j + b.conducted_j, 0.0, 1e-8)
	check("thermal.energy", b.conducted_j, 100000.0 * (b.temperature_k - 300.0), 1e-3)
	b.temperature_k = 1.0
	check("thermal.detached", coupled.inspect(2).temperature_k > 300.0, true)
	var orbiting := make(pair, {"analysis": true, "temperatures_k": {"1": 700.0, "2": 300.0},
		"environment": {}, "velocity_mps": [0.0, 0.0, -sqrt(MU / 1800000.0)]})
	var fork := Craft.new(Reference)
	orbiting.advance(1.5)
	check("thermal.resume", fork.restore(orbiting.snapshot()), true)
	orbiting.advance(18.5)
	for i in 37:
		fork.advance(0.5)
	check("thermal.partition", fork.state.analysis == orbiting.state.analysis, true)
	check("thermal.coasting", orbiting.inspect(2).temperature_k > 300.0, true)


func structure() -> void:
	var parts := [part(1, "bus"), part(2, "tank", Vector3.DOWN), part(3, "fixed", Vector3.DOWN * 2, 2)]
	var instrumented := make(parts)
	var free := make(parts)
	check("loads.enable", instrumented.command("analysis", 1.0), true)
	for c in [instrumented, free]:
		c.stage()
		c.command("throttle", 1.0)
		c.advance(1.0 / 120.0)
	var link: Dictionary = instrumented.inspect(2)
	var accel := 9806.65 / (1212.0 - 2.0 / 120.0)
	check("loads.link", link.load_n, 1000.0 * accel, 0.01)
	check("loads.engine", instrumented.inspect(3).load_n, 9806.65 - 100.0 * accel, 0.01)
	check("loads.area", link.stress_pa, link.load_n / (PI * 0.25), 0.01)
	check("loads.axial", Frame.norm(link.moment_nm), 0.0, 1e-6)
	check("loads.order", instrumented.state.analysis.loaded_part, 3)
	check("loads.root", instrumented.inspect(1).load_n, 0.0, 1e-5)
	instrumented.advance(2.0)
	free.advance(2.0)
	check("loads.trajectory", instrumented.state.position_m, free.state.position_m)
	check("loads.velocity", instrumented.state.velocity_mps, free.state.velocity_mps)
	check("loads.mass", instrumented.state.mass_kg, free.state.mass_kg)
	check("loads.history", instrumented.inspect(2).history.size(), 3)
	var d = instrumented.detach([3])
	check("loads.separate", instrumented.inspect(3), {})
	check("loads.retained", d.inspect(3).peak_load_n > 0.0, true)
	check("loads.other", d.inspect(2), {})
	var save: Dictionary = d.snapshot()
	var copy := Craft.new(Reference)
	check("loads.restore", copy.restore(save), true)
	save.analysis.records["3"].temperature_k = -100.0
	check("loads.reject", copy.restore(save), false)
	check("loads.atomic", copy.snapshot() == d.snapshot(), true)
	var drop := make([part(1, "bus"), part(2, "rack", Vector3(1.5, -2, 0))], {"analysis": true,
		"position_m": [0, R + 5.0, 0], "velocity_mps": [0, -12, 0]})
	drop.command("secure_on_contact", 1.0)
	drop.advance(0.5)
	var impact: Dictionary = drop.inspect(2)
	check("strike.part", drop.state.analysis.impact_part, 2)
	check("strike.at", impact.impact_s > 0 and impact.impact_s < 0.5, true)
	check("strike.at_foot", impact.impact_point_m[1], -2.5, 1e-6)
	check("strike.load", impact.impact_ns > 1.0, true)
	check("strike.moment", impact.peak_moment_nm > 1.0, true)
	check("strike.bending", impact.peak_stress_pa > 1.0, true)
	var centered := make([part(1, "bus")], {"analysis": true,
		"position_m": [0, R + 5.0, 0], "velocity_mps": [0, -12, 0]})
	centered.command("secure_on_contact", 1.0)
	centered.advance(0.5)
	var footprint: Dictionary = centered.inspect(1)
	check("strike.symmetry", Frame.norm(footprint.impact_moment_nms), 0.0, 1e-5)
	check("strike.center", footprint.impact_point_m, [0.0, -0.5, 0.0])


func entry_heat() -> void:
	var options := {"analysis": true, "position_m": [0, R + 43000.0, 0], "velocity_mps": [0, -3450.0, 0]}
	var pod := part(1, "pod")
	var mount: float = -0.5 * (Catalog.get_part("pod").length_m + Catalog.get_part("emberguard_225").length_m)
	var guard := part(2, "emberguard_225", Vector3(0, mount, 0))
	var bare := Craft.new()
	var shield := Craft.new()
	check("entry.hot", bare.configure({"parts": [pod]}, options), true)
	check("entry.shielded", shield.configure({"parts": [pod, guard]}, options), true)
	bare.advance(3.0)
	shield.advance(3.0)
	var copy := Craft.new()
	check("entry.checkpoint", copy.restore(JSON.parse_string(JSON.stringify(shield.snapshot(), "", true, true))), true)
	bare.advance(5.0)
	shield.advance(5.0)
	copy.advance(5.0)
	var a: Dictionary = bare.inspect(1)
	var b: Dictionary = shield.inspect(1)
	var g: Dictionary = shield.inspect(2)
	check("entry.bare_gain", a.temperature_k > 310.0, true)
	check("entry.shield_effect", b.temperature_k < a.temperature_k, true)
	check("entry.hot_face", g.temperature_k > b.temperature_k, true)
	check("entry.flux", g.peak_flux_w_m2 > 100000.0, true)
	check("entry.heat_sink", g.absorbed_j > 0 and g.radiated_j > 0, true)
	check("entry.net", absf(g.conducted_j + b.conducted_j), 0.0, 1e-4)
	check("entry.peak", shield.state.analysis.hot_part, 2)
	check("entry.resume", copy.inspect(1).temperature_k, b.temperature_k, 1e-6)
	var no_meter := Craft.new()
	var legacy := shield.snapshot()
	legacy.erase("analysis")
	check("entry.legacy", no_meter.restore(legacy), true)
	check("entry.off", no_meter.state.analysis.enabled, false)
	options.temperatures_k = {"2": Catalog.get_part("emberguard_225").temperature_k}
	options.velocity_mps = [0.0, -7200.0, 0.0]
	var hot := Craft.new()
	check("entry.hot_start", hot.configure({"parts": [pod, guard]}, options), true)
	var kg: float = hot.state.mass_kg
	hot.advance(1.0)
	var material: Dictionary = hot.inspect(2)
	check("entry.enthalpy", material.phase_j > 0.0, true)
	check("entry.heat_accounted", material.absorbed_j + material.conducted_j - material.phase_j - material.radiated_j,
		(material.temperature_k - material.reference_k) * material.capacity_j_k, 1e-4)
	check("entry.mass_preserved", hot.state.mass_kg, kg)
	check("entry.pause", hot.command("analysis", 0), true)
	var halted: Dictionary = hot.inspect(2)
	hot.advance(1.0)
	check("entry.paused", hot.inspect(2) == halted, true)
	check("entry.resume_meter", hot.command("analysis", 1), true)
	hot.advance(0.5)
	check("entry.resumed_meter", hot.inspect(2).absorbed_j > halted.absorbed_j, true)
