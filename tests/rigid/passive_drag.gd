extends "res://tests/rigid.gd"
## M58-01. Free flight, no gravity or thrusters. Measure in the gas frame.

const STILL := [0.0, 0.0, 0.0]
const WIND := [-750.0, 0.0, 0.0]
const Wire = preload("res://core/storage/wire.gd")


class Cubes:
	# The exposed, thermally connected pair from #90. The only aerodynamic
	# force on a single cube moving along X is its projected side drag.
	static func get_part(id: String) -> Dictionary:
		var child := id == "collar_exposed"
		var specs := {"specific_heat_j_kg_k": 150.0 if child else 100.0,
			"conductivity_w_m_k": 240.0 if child else 120.0, "emissivity": 0.25}
		if child:
			specs.release_ns = 2.0
		else:
			specs.ablator_kg = 0.1
			specs.ablation_j_kg = 10000.0
		var chute := id == "pilot_chute"
		if chute:
			specs.merge({"area_m2": 0.02, "cd": 1.0, "inflate_s": 3.8})
		return {"id": id, "name": id, "shape": "chute" if chute else "box", "size_m": Vector3.ONE,
			"radius_m": 0.5, "length_m": 1.0, "dry_kg": 4.0 if child else 2.0,
			"temperature_k": 650.0, "fuel_kg": 0.0, "propellant": "", "engine": {},
			"gear": {}, "specs": specs, "surfaces": [], "aero": {"area_m2": 1.0, "cd": 0.0}}


func cubes(pair: bool, hz: int, wind: Array, speed := 1000.0, spin := 0.0, analysis := true) -> Craft:
	var parts := [part(1, "block_exposed")]
	var temperatures := {"1": 900.0}
	if pair:
		parts.append(part(2, "collar_exposed", Vector3.UP))
		temperatures["2"] = 300.0
	var c := Craft.new(Cubes)
	var ok := c.configure({"parts": parts}, {"environment": {"mu": 0.0, "wind_mps": wind},
		"position_m": [0.0, R + 100.0, 0.0], "velocity_mps": Frame.add(wind, [speed, 0.0, 0.0]),
		"angular_rps": [0.0, 0.0, spin], "hz": hz,
		"analysis": analysis, "temperatures_k": temperatures if analysis else {}})
	assert(ok, c.reason)
	return c


func reading(c: Craft) -> Dictionary:
	var s := c.state
	var relative := Frame.add(s.velocity_mps, s.environment.wind_mps, -1.0)
	var body_l := Frame.apply(s.inertia_kg_m2, s.angular_rps)
	var force := Frame.rotate(s.attitude_q, s.aero_body_n)
	var moment := Frame.rotate(s.attitude_q, s.torque_nm)
	var energy: float = 0.5 * (s.mass_kg * Frame.dot(relative, relative) + Frame.dot(s.angular_rps, body_l))
	return {"tick": s.tick, "velocity_mps": s.velocity_mps, "relative_mps": relative,
		"angular_momentum_nms": Frame.rotate(s.attitude_q, body_l),
		"force_n": force, "moment_nm": moment, "energy_j": energy,
		"power_w": Frame.dot(force, relative) + Frame.dot(s.torque_nm, s.angular_rps)}


func _pair(id: String, wind: Array) -> void:
	var c := cubes(true, 120, wind)
	var prior := reading(c)
	check(id + ".initial_j", prior.energy_j, 3000000.0)
	for tick in range(1, 5):
		var tag := id + ".tick%d" % tick
		check(tag + ".solved", c.advance_to_tick(tick), true)
		var current := reading(c)
		check(tag + ".input", prior.power_w < 0 and c.state.thrust_n == 0 and c.state.contact_count == 0, true)
		check(tag + ".work", current.energy_j < prior.energy_j, true)
		prior = current


func _single(id: String, wind: Array, speed: float) -> void:
	var c := cubes(false, 120, wind, speed)
	check(id + ".solved", c.advance_to_tick(1), true)
	var v: Array = reading(c).relative_mps
	check(id + ".direction", speed * v[0] > 0.0, true)
	check(id + ".loss", absf(v[0]) < absf(speed), true)
	check(id + ".transverse", [v[1], v[2], c.state.angular_rps], [0.0, 0.0, STILL])


func _balanced() -> void:
	# The frozen load needs just over one sample per tick. Taking the
	# entire limit at once would leave a very short final contact solve.
	var c := cubes(false, 120, STILL, 4.0)
	var start := reading(c)
	var quantum := 1.0 / 120.0
	var rate: float = Frame.dot(start.force_n, start.force_n) / c.state.mass_kg / -start.power_w
	check("passive.partition.split", 1.0 < 128.0 * quantum * rate and 128.0 * quantum * rate < 2.0, true)
	var first := c._step(quantum, Callable(), 0.0, Callable(), null, Callable())
	check("passive.partition.first", first, 0.5 * quantum)
	var second := c._step(quantum - first, Callable(), first, Callable(), null, Callable())
	check("passive.partition.second", second, first)
	check("passive.partition.work", first + second == quantum and reading(c).energy_j < start.energy_j, true)


func _glancing() -> void:
	# The drag sample is nearly perpendicular to travel. Even a small turn
	# can carry a held force across the direction of zero work.
	var c := cubes(false, 120, STILL, 1.0, -1.0)
	var start := c.snapshot()
	start.velocity_mps[1] = 1000.0
	check("passive.glancing.pose", c.restore(start), true)
	var before := reading(c)
	check("passive.glancing.load", before.power_w < 0.0 and before.moment_nm == STILL, true)
	check("passive.glancing.step", c.advance_to_tick(1), true)
	var after := reading(c)
	check("passive.glancing.work", after.energy_j < before.energy_j, true)
	check("passive.glancing.spin", c.state.angular_rps, [0.0, 0.0, -1.0])


func _refinement() -> void:
	# For v'(t) = -k v(t)² the uniform-gas reference is v0/(1 + k v0 t).
	# Compare the same solved age. The radial drift in this horizontal
	# graze is less than 22 micrometres even at the initial speed.
	var error := INF
	for hz in [120, 1920, 30720, 61440]:
		var c := cubes(false, hz, STILL, 1000.0, 0.0, false)
		var initial := reading(c)
		var k: float = 0.5 * c.state.density_kg_m3 * 0.82 / 2.0
		var reference := 1000.0 / (1.0 + 1000.0 * k / 120.0)
		var tag := "passive.refine.%d." % hz
		check(tag + "step", c.advance_to_tick(int(hz / 120.0)), true)
		check(tag + "age", c.state.elapsed_s, 1.0 / 120.0)
		var current := reading(c)
		var drift := absf(current.relative_mps[0] / reference - 1.0)
		check(tag + "bound", drift < 1.0 / 128.0, true)
		check(tag + "improves", drift < error, true)
		check(tag + "drag", current.power_w < 0.0 and initial.power_w < current.power_w, true)
		error = drift


func _touchdown() -> void:
	# A lateral skim touches, unloads and separates during the first tick.
	# Initial support geometry must not seed fresh liftoffs on every substep.
	var c := Craft.new(Cubes)
	check("passive.graze.setup", c.configure({"parts": [part(1, "block_exposed")]},
		{"environment": {"mu": 0.0}, "position_m": [0.0, R + 0.51, 0.0],
		"velocity_mps": [1000.0, -3.0, 0.0], "analysis": true, "hz": 120}), true)
	var events := []
	var times := []
	var observer := func(kind, at):
		events.append(kind)
		times.append(at)
	check("passive.graze.start", c.state.contact_count, 0)
	check("passive.graze.step", c.advance_to_tick(1, 0.0, observer), true)
	check("passive.graze.events", events, ["Touchdown", "Liftoff"])
	check("passive.graze.order", times.size() == 2 and times[0] > 0.0
		and times[1] > times[0] and times[1] <= c.state.elapsed_s, true)
	var record := c.inspect(1, false)
	check("passive.graze.impact", record.impact_ns > 0.0
		and record.impact_ns == c.state.analysis.peak_impact_ns and c.state.impact_mps > 0.0, true)
	check("passive.graze.part", c.state.analysis.impact_part, 1)
	check("passive.graze.epoch", not times.is_empty() and record.impact_s == times[0]
		and c.state.analysis.arrival_s == times[0], true)
	check("passive.graze.end", c.state.contact_count, 0)
	check("passive.graze.clear", c.state.altitude_m >= 0.5 and c.state.velocity_mps[0] > 0.0, true)


func _opening() -> void:
	# An opening canopy can dominate the tentative drag. Once the spin
	# shortens the step, the side load dominates the accepted impulse.
	var c := Craft.new(Cubes)
	check("passive.opening.setup", c.configure({"parts": [part(1, "pilot_chute")]},
		{"environment": {"mu": 0.0}, "position_m": [0.0, R + 100.0, 0.0],
		"velocity_mps": [1.0, 1000.0, 0.0], "angular_rps": [0.0, 0.0, -120.0], "hz": 120}), true)
	check("passive.opening.command", c.command("parachute"), true)
	var before := reading(c)
	var initial := c.snapshot()
	# Inspect the first accepted impulse. Later drag in the same public
	# tick can mask a reversal of work in this interval.
	var h := c._step(1.0 / 120.0, Callable(), 0.0, Callable(), null, Callable())
	check("passive.opening.short", h > 0.0 and h < 1.0 / 120.0, true)
	check("passive.opening.fraction", c.state.parts[0].canopy, h / 3.8)
	check("passive.opening.work", reading(c).energy_j < before.energy_j, true)
	# Keep the exact same inertia solve and rotation rounding on the
	# torque-free reference. Any canopy moment would change that result.
	var free := Frame.turn(initial.attitude_q, initial.angular_rps, STILL, c._mass, h)
	check("passive.opening.spin", c.state.angular_rps, free[1])
	check("passive.opening.pose", c.state.attitude_q, free[0])


func _canopy() -> void:
	# A provisional force evaluation must never commit a canopy increment.
	var unobserved := Craft.new()
	var recorded := Craft.new()
	var initial := {"environment": {"mu": 0.0}, "position_m": [0.0, R + 100.0, 0.0],
		"velocity_mps": [1000.0, 0.0, 0.0], "hz": 120}
	var design := {"parts": [part(1, "veil_400")]}
	check("passive.canopy.setup", unobserved.configure(design, initial)
		and recorded.configure(design, initial), true)
	check("passive.canopy.watch", recorded.record_loads(true), true)
	check("passive.canopy.open", unobserved.command("parachute") and recorded.command("parachute"), true)
	for tick in [1, 12, 24]:
		var tag := "passive.canopy.%d." % tick
		check(tag + "step", unobserved.advance_to_tick(tick) and recorded.advance_to_tick(tick), true)
		check(tag + "time", recorded.state.parts[0].canopy, tick / 120.0 / 3.8, 1e-12)
		check(tag + "exact", unobserved.snapshot() == recorded.snapshot(), true)
		var load: Dictionary = recorded.load_observation().sample
		check(tag + "force", load.live and load.dt_s < 1.0 / 120.0 and load.dt_s > 0.0
			and load.trace[1].air_n.x < 0.0 and load.trace[1].force == load.trace[1].air_n, true)
	var near := recorded.snapshot()
	near.parts[0].canopy = 1.0 - 0.5 / (120.0 * 3.8)
	check("passive.canopy.restore", recorded.restore(near) and unobserved.restore(near), true)
	check("passive.canopy.finish", recorded.advance_to_tick(25) and unobserved.advance_to_tick(25), true)
	check("passive.canopy.full", recorded.state.parts[0].canopy, 1.0)
	check("passive.canopy.agree", recorded.snapshot() == unobserved.snapshot(), true)
	check("passive.canopy.cut", recorded.command("cut_chute") and recorded.state.parts[0].canopy == 0.0, true)


func _no_air_load() -> void:
	var c := Craft.new(Cubes)
	check("passive.vacuum.setup", c.configure({"parts": [part(1, "block_exposed")]},
		{"environment": VACUUM, "position_m": [0.0, R + 100.0, 0.0],
		"velocity_mps": [1000.0, 0.0, 0.0], "hz": 120}), true)
	check("passive.vacuum.step", c.advance_to_tick(1), true)
	check("passive.vacuum.velocity", c.state.velocity_mps, [1000.0, 0.0, 0.0])
	var carried := cubes(true, 120, WIND, 0.0)
	check("passive.carried.step", carried.advance_to_tick(1), true)
	check("passive.carried.velocity", carried.state.velocity_mps, WIND)
	check("passive.carried.spin", carried.state.angular_rps, STILL)
	check("passive.carried.force", carried.state.aero_body_n, STILL)


func _replay() -> void:
	var c := cubes(true, 120, WIND)
	var together := cubes(true, 120, WIND)
	var fresh := Craft.new(Cubes)
	check("passive.replay.monitor", c.record_loads(true), true)
	check("passive.replay.first", c.advance_to_tick(1, 0.375), true)
	var saved := c.snapshot()
	var wire := JSON.stringify(Wire.encode(saved))
	check("passive.replay.restore", fresh.restore(Wire.decode(JSON.parse_string(wire))), true)
	check("passive.replay.exact", fresh.snapshot() == saved, true)
	check("passive.replay.advance", c.advance_to_tick(12) and fresh.advance_to_tick(12)
		and together.advance_to_tick(12), true)
	check("passive.replay.partition", c.snapshot() == together.snapshot(), true)
	check("passive.replay.continue", c.snapshot() == fresh.snapshot(), true)
	var sample: Dictionary = c.load_observation().sample
	check("passive.replay.last", sample.live and sample.tick == 12 and sample.trace.size() == 2
		and sample.dt_s > 0 and sample.dt_s <= 1.0 / 120.0, true)
	var a := c.inspect(1, false)
	var b := c.inspect(2, false)
	check("passive.replay.heat", a.conducted_j < 0.0 and a.conducted_j == -b.conducted_j, true)
	# The 900 K part starts above the stagnation temperature. Only the
	# cold child absorbs convective heat. Both radiate and the hot part ablates.
	check("passive.replay.convection", a.absorbed_j == 0.0 and b.absorbed_j > 0.0, true)
	check("passive.replay.radiated", a.radiated_j > 0.0 and b.radiated_j > 0.0, true)
	check("passive.replay.phase", [a.phase_j, b.phase_j], [1000.0, 0.0])
	check("passive.replay.joint", b.peak_load_n > 0.0 and b.peak_stress_pa > 0.0, true)
	check("passive.replay.free", c.state.contact_count == 0 and c.state.burned_kg == 0.0, true)


func _initialize() -> void:
	_pair("passive.pair", STILL)
	_pair("passive.wind", WIND)
	_single("passive.single", STILL, 1000.0)
	_single("passive.reverse", WIND, -1000.0)
	_balanced()
	_glancing()
	_replay()
	_refinement()
	_touchdown()
	_opening()
	_canopy()
	_no_air_load()
	print("DONE ", count)
	quit(1 if failed else 0)
