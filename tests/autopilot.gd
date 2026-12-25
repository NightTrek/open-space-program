extends SceneTree
# End-to-end flight of a real assembly using the same controller and scheduler
# as a player. No orbit fixture is injected into the vehicle.
const Computer = preload("res://core/autopilot/computer.gd")
const Craft = Computer.Craft
const Library = preload("res://core/drafting/library.gd")
const F = Craft.F
var count := 0
var failed := false


class Mission:
	var craft := Craft.new()
	var pilot := Computer.new()
	var fragments := []
	var releases := []
	var events := []
	var stamps := {}
	var controlled := true
	var residual := 0.0


	func setup(design: Dictionary, target: float, hz: int) -> bool:
		return craft.configure(design, {"hz": hz}) and pilot.engage(craft, target)


	func notice(kind: String, at: float) -> void:
		events.append(kind)
		stamps[kind] = at


	func stage() -> bool:
		var s: Dictionary = craft.state
		var mass: float = s.mass_kg
		var momentum := F.scale(s.velocity_mps, mass)
		var stage_id: int = s.stage
		releases.append([stage_id, s.elapsed_s])
		var emitted := craft.stage()
		fragments.append_array(emitted)
		for piece in emitted:
			mass -= piece.state.mass_kg
			momentum = F.add(momentum, piece.state.velocity_mps, -piece.state.mass_kg)
		mass -= craft.state.mass_kg
		momentum = F.add(momentum, craft.state.velocity_mps, -craft.state.mass_kg)
		residual = maxf(residual, maxf(F.norm(momentum), absf(mass)))
		return craft.state.stage != stage_id


	func step(duration: float) -> bool:
		if not pilot.advance(craft, duration, notice, stage):
			controlled = false
			return false
		return true


	func reload(disk: bool) -> bool:
		var data := {"vehicle": craft.snapshot(), "controller": pilot.snapshot()}
		if disk:
			data = JSON.parse_string(JSON.stringify(data, "", true, true))
		var other := Craft.new()
		var control := Computer.new()
		if not other.restore(data.vehicle) or not control.restore(data.controller, other):
			return false
		craft = other
		pilot = control
		return true


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "AUTOPILOT." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	var design := Library.new().bench.resolved()
	_checks(design)
	_nominal(design)
	_split(design)
	_variants(design)
	print("DONE ", count)
	quit(1 if failed else 0)


func _checks(design: Dictionary) -> void:
	var m := Mission.new()
	var c := m.craft
	var pilot := m.pilot
	check("empty", pilot.engage(c, 150000.0), false)
	check("configure", c.configure(design), true)
	for x in [-1, 0, NAN, INF]:
		check("target." + str(x), pilot.engage(c, x), false)
	var saved := c.snapshot()
	check("engage", pilot.engage(c, 150000.0), true)
	check("no_launch_rewrite", c.snapshot() == saved, true)
	check("zero", m.step(0.0), true)
	check("no_time_no_staging", m.releases, [])
	check("negative", m.step(-1.0), false)
	check("nonfinite", m.step(INF), false)
	check("oversized", m.step(1e20), false)
	check("no_time_mutation", c.snapshot() == saved, true)
	var invalid := pilot.snapshot()
	invalid.program.target_m = -4
	check("copy", pilot.state.target_m, 150000.0)
	check("bad_target", pilot.restore(invalid, c), false)
	var valid := pilot.snapshot()
	check("invalid_wire", pilot.restore([1], c), false)
	for key in ["schema", "phase", "target_m", "normal", "align", "hz", "tick", "next_tick", "flying"]:
		var corrupt := valid.duplicate(true)
		corrupt.program[key] = null
		check("missing." + key, pilot.restore(corrupt, c), false)
	check("atomic", pilot.snapshot() == valid, true)
	for key in ["schema", "program", "status", "reason"]:
		var corrupt := valid.duplicate(true)
		corrupt.erase(key)
		check("envelope." + key, pilot.restore(corrupt, c), false)
	var future := valid.duplicate(true)
	future.program.tick += 1
	check("clock", pilot.restore(future, c), false)
	future = valid.duplicate(true)
	future.program.next_tick = 99999
	check("future", pilot.restore(future, c), false)
	future = valid.duplicate(true)
	future.program.normal = [0.0, 0.0, 0.0]
	check("plane", pilot.restore(future, c), false)
	check("old_flight", pilot.restore({}, c) and not pilot.active(), true)
	check("manual", pilot.advance(c, 0.02), true)
	check("manual_time", c.state.elapsed_s, 0.02)
	check("reset", c.configure(design), true)
	check("rearm", pilot.engage(c, 175000), true)
	check("partial", m.step(0.0025) and c.state.tick == 0 and c.state.partial_tick > 0.0, true)
	check("one_ignition", m.releases.size(), 1)
	check("partial_propagation", m.step(1.0), true)
	check("power", c.state.controls.throttle, 1.0)
	pilot.cancel()
	check("manual_takeover", not pilot.active() and c.state.controls.throttle == 1.0, true)
	check("resume", pilot.engage(c, 175000) and m.step(0.3), true)
	check("no_repeated_stage", m.releases.size(), 1)
	pilot.cancel(c)
	check("cancel", c.state.controls.throttle == 0.0 and c.state.thrust_n == 0.0, true)
	var refused := Mission.new()
	check("refused_setup", refused.setup(design, 150000, 30), true)
	check("refused", refused.pilot.advance(refused.craft, 0.2, refused.notice, func(): return false), true)
	check("refused_message", not refused.pilot.active() and refused.pilot.reason != "", true)
	check("refused_ignition", refused.craft.state.burned_kg, 0.0)
	var empty := design.duplicate(true)
	for row in empty.parts:
		row.fill = 0.0
	check("empty_tanks", c.configure(empty) and not pilot.engage(c, 150000), true)
	for row in empty.parts:
		row.fill = 1.0
		row.enabled = false
	check("disabled", c.configure(empty) and not pilot.engage(c, 150000), true)


func _nominal(design: Dictionary) -> void:
	var m := Mission.new()
	check("spire.setup", m.setup(design, 150000.0, 120), true)
	var launch: float = m.craft.state.mass_kg
	var propellant: float = m.craft.state.fuel_kg
	check("spire.initial", m.craft.state.velocity_mps, F.ZERO)
	check("spire.before", m.reload(true), true)
	check("spire.turn", m.step(71.00375), true)
	check("spire.turn_phase", m.pilot.state.get("phase"), "turn")
	check("spire.lift", m.craft.state.vertical_mps > 0.0 and m.craft.state.horizontal_mps > 0.0, true)
	check("spire.level", m.craft.state.altitude_m > 0.0 and m.craft.state.altitude_m < 80000.0, true)
	check("spire.turn_save", m.reload(true), true)
	check("spire.second", m.step(70.0), true)
	check("spire.fragment", m.fragments.size(), 1)
	if m.fragments.size() != 1:
		return
	check("spire.stages", m.releases.map(func(r): return r[0]), [0, 1])
	check("spire.delay", m.releases[1][1] >= m.stamps.get("Fuel depleted", INF), true)
	check("spire.momentum", m.residual < 1e-6, true)
	check("spire.spent", m.fragments[0].state.fuel_kg, 0.0)
	check("spire.detached", m.fragments[0].state.parts.size(), 3)
	check("spire.powered_save", m.reload(true), true)
	check("spire.cutoff", m.step(59.0), true)
	check("spire.phase", m.pilot.state.get("phase"), "coast")
	check("spire.cut", m.craft.state.thrust_n, 0.0)
	var coast: float = m.craft.state.fuel_kg
	var saved := m.pilot.snapshot()
	var bad := saved.duplicate(true)
	bad.program.align = [0, 0, 0]
	check("spire.invalid_alignment", m.pilot.restore(bad, m.craft), false)
	check("spire.coast_save", m.reload(true), true)
	check("spire.thrustless", m.step(65.0) and absf(m.craft.state.fuel_kg - coast) < 1e-8, true)
	check("spire.restart", m.step(45.0) and m.craft.state.thrust_n > 0.0, true)
	check("spire.insertion", m.pilot.state.get("phase"), "insert")
	check("spire.restart_save", m.reload(true), true)
	check("spire.finish", m.step(189.99625), true)
	_orbit(m, "spire", 150000.0)
	var s: Dictionary = m.craft.state
	check("spire.epoch", absf(s.elapsed_s - 500.0) < 1e-9, true)
	check("spire.mass", absf(m.fragments[0].state.mass_kg + m.fragments[0].state.burned_kg
			+ s.mass_kg + s.burned_kg - launch) < 1e-6, true)
	check("spire.propellant", absf(propellant - m.fragments[0].state.burned_kg - s.fuel_kg - s.burned_kg) < 1e-6, true)
	check("spire.sequence", m.events, ["Gravity turn", "Liftoff", "Targeting apoapsis", "Fuel depleted",
		"Align for cutoff", "Coast to insertion", "Circularization", "Orbit established"])
	check("spire.after_save", m.reload(true), true)
	check("spire.after_status", m.pilot.status, Computer.COMPLETE)
	var p: Array = m.craft.state.position_m
	var v: Array = m.craft.state.velocity_mps
	check("spire.advance_revolution", m.step(m.craft.state.period_s), true)
	check("spire.period_distance", F.norm(F.add(p, m.craft.state.position_m, -1.0)) < 32.0, true)
	check("spire.period_velocity", F.norm(F.add(v, m.craft.state.velocity_mps, -1.0)) < 0.08, true)
	check("spire.period_fuel", s.fuel_kg, m.craft.state.fuel_kg)


func _orbit(m: Mission, id: String, target_m: float) -> void:
	var s: Dictionary = m.craft.state
	check(id + ".guidance", m.controlled and not m.pilot.active() and m.pilot.reason.is_empty(), true)
	check(id + ".result", m.pilot.status, Computer.COMPLETE)
	check(id + ".orbit", s.phase, "orbit")
	check(id + ".energy", s.specific_energy < 0.0 and s.period_s != null and s.periapsis_m > 80000.0, true)
	check(id + ".apsides", absf(s.periapsis_m - target_m) < 150.0 and absf(s.apoapsis_m - target_m) < 150.0, true)
	check(id + ".spin", F.norm(s.angular_rps) < 0.005, true)
	check(id + ".engine", s.thrust_n == 0.0 and s.controls.throttle == 0.0 and s.fuel_kg > 0, true)
	var r := F.norm(s.position_m)
	var mu: float = s.environment.mu
	var energy: float = F.dot(s.velocity_mps, s.velocity_mps) * 0.5 - mu / r
	var h := F.cross(s.position_m, s.velocity_mps)
	var eccentricity := sqrt(maxf(0.0, 1.0 + 2.0 * energy * F.dot(h, h) / (mu * mu)))
	var major: float = -mu / (2.0 * energy)
	check(id + ".independent", absf(major * (1.0 - eccentricity) - s.environment.radius_m - s.periapsis_m) < 0.1, true)


func _split(design: Dictionary) -> void:
	var whole := Mission.new()
	var split := Mission.new()
	check("split.setup", whole.setup(design, 200000, 30) and split.setup(design, 200000, 30), true)
	check("split.full", whole.step(500.0), true)
	var previous := 0.0
	for end in [0.002, 0.163, 13.2215, 95.35, 133.6, 133.611, 136.009, 218.89, 339.165, 376.2, 500.0]:
		split.step(end - previous)
		previous = end
		if end == 218.89:
			check("split.restore", split.reload(false), true)
	_orbit(split, "split", 200000)
	check("split.trace", split.events, whole.events)
	check("split.staging", split.releases, whole.releases)
	check("split.timeline", split.stamps, whole.stamps)
	var a: Dictionary = whole.craft.state
	var b: Dictionary = split.craft.state
	check("split.ticks", a.tick, b.tick)
	check("split.remaining", a.fuel_kg, b.fuel_kg)
	check("split.position", a.position_m, b.position_m)
	check("split.velocity", a.velocity_mps, b.velocity_mps)
	check("split.orientation", a.attitude_q, b.attitude_q)


func _variants(design: Dictionary) -> void:
	var heavy := design.duplicate(true)
	for part in heavy.parts:
		if part.part_id == "towline":
			part.part_id = "anchor"
	var other := Mission.new()
	check("anchor.setup", other.setup(heavy, 150000, 30), true)
	check("anchor.launch", other.step(500.0), true)
	_orbit(other, "anchor", 150000)
	var short := Mission.new()
	var single := Library.new()
	check("dart.preset", single.example("dart"), true)
	check("dart.setup", short.setup(single.bench.resolved(), 150000, 30), true)
	check("dart.launch", short.step(210.0), true)
	check("dart.exhausted", short.craft.state.fuel_kg, 0.0)
	check("dart.released", not short.pilot.active() and short.pilot.reason != "", true)
	check("dart.failed", short.craft.state.phase == "orbit", false)
	check("dart.manual", short.craft.state.controls.throttle, 0.0)
	check("dart.save", short.reload(true) and short.pilot.reason != "", true)
