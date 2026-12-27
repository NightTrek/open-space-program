extends "res://tests/rigid.gd"
## A restraint changes the source of a reaction, not the air flowing past
## the hardware. This fixture uses a 100 kg box at 0.5 m above sea level.

const DT := 1.0 / 120.0
const DOWN := [0.0, -50.0, 0.0]
const CLEAR := [0.0, 0.0, 0.0]
const Wire = preload("res://core/storage/wire.gd")


class Insulated:
	static func get_part(id: String) -> Dictionary:
		var p := Reference.get_part(id)
		p.specs = {"emissivity": 0.0}
		return p


func _initialize() -> void:
	_first_tick()
	_signs()
	_rotation()
	_heat_sink()
	_hot_and_cold()
	_warp()
	_aircraft()
	_touchdown()
	_tilted_touchdown()
	_manual_edge()
	_still_and_vacuum()
	_compatibility()
	print("DONE ", count)
	quit(1 if failed else 0)


func _panel(wind: Array, spin_axis := CLEAR, instrument := true, library = Reference) -> Craft:
	var c := Craft.new(library)
	var air := {"wind_mps": wind, "rotation_rps": spin_axis}
	assert(c.configure({"parts":[part(1, "panel")]}, {"environment":air, "analysis":instrument}), c.reason)
	return c


func _weight() -> float:
	return 100.0 * MU / ((R + 0.5) ** 2)


func _first_tick() -> void:
	var free := _panel(DOWN)
	var held := _panel(DOWN)
	var rho := 1.225 * exp(-0.5 / 7500.0)
	var pressure := 0.5 * rho * 50.0 ** 2
	var flux := 1.83e-4 * sqrt(rho / 0.5) * 50.0 ** 3
	check("held.engage", held.command("secure"), true)
	check("held.immediate_support", held.state.ground_n, _weight() + pressure, 0.0001)
	check("held.resting_tick", free.advance(DT), true)
	check("held.anchored_tick", held.advance(DT), true)
	check("held.speed", held.state.airspeed_mps, 50.0)
	check("held.pressure", held.state.dynamic_pressure_pa, pressure, 1e-8)
	# At unit frontal drag area the opposing support increment equals q.
	check("held.vertical_force", held.state.aero_body_n[1], -pressure, 0.0001)
	check("held.support", held.state.ground_n, free.state.ground_n, 0.0001)
	check("held.resting_flux", free.inspect(1).heat_flux_w_m2, flux, 1e-8)
	check("held.flux", held.inspect(1).heat_flux_w_m2, flux, 1e-8)
	check("held.surface_energy", held.inspect(1).absorbed_j, 2.0 * flux * DT, 1e-8)
	check("held.active_wall", held.inspect(1).temperature_k, free.inspect(1).temperature_k, 1e-10)
	check("held.stationary", held.state.velocity_mps, CLEAR)


func _signs() -> void:
	var lift := _panel([0.0, 50.0, 0.0], CLEAR, false)
	check("held.free", lift.support_reaction(), {})
	check("held.lift", lift.command("secure"), true)
	var up := lift.support_reaction()
	var q: float = lift.state.dynamic_pressure_pa
	check("held.tension", up.normal_n, _weight() - q, 0.0001)
	check("held.compression", lift.state.ground_n, 0.0)
	check("held.lift_balance", up.force_n[1] + lift.state.aero_body_n[1], _weight(), 1e-10)
	check("held.no_side", up.lateral_n, CLEAR)
	up.force_n[0] = 123.0
	check("held.detached", lift.support_reaction().force_n[0], 0.0)
	check("held.manual", lift.command("release"), true)
	check("held.released", lift.support_reaction(), {})
	check("held.liftoff", lift.advance(0.1) and lift.state.vertical_mps > 0.0, true)
	var crosswind := _panel([50.0, 0.0, 0.0])
	check("held.crosswind", crosswind.command("secure"), true)
	var reaction := crosswind.support_reaction()
	check("held.side", reaction.lateral_n[0], -q * 0.82, 0.0002)
	check("held.horizontal", reaction.lateral_n[1], 0.0)
	check("held.no_added_weight", crosswind.state.ground_n, _weight(), 1e-10)
	check("held.side_energy", crosswind.advance(DT), true)
	check("held.side_area", crosswind.inspect(1).absorbed_j, crosswind.inspect(1).heat_flux_w_m2 * DT, 1e-8)


func _rotation() -> void:
	# A quarter rotation takes the same steady inertial wind from head-on
	# to side-on. The exposed box area integrates to 3 / spin over this arc.
	var spin_rate := 0.5 * PI / 1000.0
	var c := _panel(DOWN, [0.0, 0.0, spin_rate], true, Insulated)
	check("held.spin", c.command("secure"), true)
	check("held.turn", c.advance(1000.0), true)
	var reaction := c.support_reaction()
	var weight := _weight() - 100.0 * spin_rate ** 2 * (R + 0.5)
	check("held.turned_speed", c.state.airspeed_mps, 50.0, 1e-9)
	check("held.centripetal", reaction.normal_n, weight, 1e-9)
	check("held.turned_support", c.state.ground_n, weight, 1e-9)
	check("held.cross_load", reaction.lateral_n[1], 0.82 * c.state.dynamic_pressure_pa, 0.0002)
	var rise := 50.0 ** 2 / 2010.0
	var flux := 1.83e-4 * sqrt(c.state.density_kg_m3 / 0.5) * 50.0 ** 3
	var expected := 288.0 + rise * (1.0 - exp(-flux * (3.0 / spin_rate) / (90000.0 * rise)))
	check("held.projected_area", c.inspect(1).temperature_k, expected, 0.0002)
	check("held.turn_balance", c.inspect(1).absorbed_j, (c.inspect(1).temperature_k - 288.0) * 90000.0, 1e-5)
	check("held.reverse", c.advance(1000.0), true)
	check("held.reversed_normal", c.support_reaction().normal_n, weight - c.state.dynamic_pressure_pa, 0.0001)
	check("held.reversed_compression", c.state.ground_n, 0.0)


func _heat_sink() -> void:
	var c := _panel(DOWN, CLEAR, true, Insulated)
	check("held.insulated", c.command("secure"), true)
	check("held.transient", c.advance(1200.0), true)
	var flux := 1.83e-4 * sqrt(c.state.density_kg_m3 / 0.5) * 50.0 ** 3
	var rise := 50.0 ** 2 / 2010.0
	var exposure := exp(-2.0 * flux / (90000.0 * rise) * 1200.0)
	check("held.close_form", c.inspect(1).temperature_k, 288.0 + rise * (1.0 - exposure), 1e-8)
	check("held.transient_flux", c.inspect(1).heat_flux_w_m2, flux * exposure, 0.0002)
	check("held.no_radiation", c.inspect(1).radiated_j, 0.0, 1e-7)
	check("held.century", c.advance(36500.0 * 86400.0), true)
	check("held.stagnation", c.inspect(1).temperature_k, 288.0 + rise, 1e-9)
	check("held.finite_energy", c.inspect(1).absorbed_j, 90000.0 * rise, 1e-5)
	check("held.shutdown", c.inspect(1).heat_flux_w_m2, 0.0, 1e-9)


func _hot_and_cold() -> void:
	# These walls stay on one of the two constant-input branches. Invert
	# C dT/dt = k (E^4 - T^4) independently using its exact time integral.
	for start in [0.0, 1000.0]:
		var c := Craft.new(Reference)
		var prefix := "held.initial_" + str(int(start)) + "."
		var initial := {"environment": {"wind_mps": DOWN}, "analysis": true, "temperatures_k": {"1": start}}
		check(prefix + "install", c.configure({"parts": [part(1, "panel")]}, initial), true)
		var duration := 40000.0 if start == 0.0 else 3600.0
		check(prefix + "rest", c.command("secure") and c.advance(duration), true)
		var k := 0.22 * 5.670374419e-8 * 6.0
		var density := 1.225 * exp(-0.5 / 7500.0)
		var power := 2.0 * 1.83e-4 * sqrt(density / 0.5) * 50.0 ** 3 if start == 0.0 else 0.0
		var equilibrium := (288.0 ** 4 * (density / 1.225) + power / k) ** 0.25
		var target := _integral(start / equilibrium) + k * equilibrium ** 3 * duration / 90000.0
		var low: float = start
		var high := equilibrium
		for i in 48:
			var middle := (low + high) * 0.5
			if _integral(middle / equilibrium) < target:
				low = middle
			else:
				high = middle
		var t := c.inspect(1)
		check(prefix + "temperature", t.temperature_k, low, 0.01)
		check(prefix + "flux", t.heat_flux_w_m2, 0.5 * power, 1e-8)
		check(prefix + "energy", t.absorbed_j - t.radiated_j, (t.temperature_k - start) * 90000.0, 1e-5)


func _integral(x: float) -> float:
	return 0.25 * log((1.0 + x) / absf(1.0 - x)) + 0.5 * atan(x)


func _warp() -> void:
	var duration := 86400.0 * 300.0 + 1.0 / 128.0
	for tag in ["static", "rotating"]:
		var spin_axis := CLEAR if tag == "static" else [-0.000125, 0.0, 0.0]
		var prefix: String = "held.warp." + tag + "."
		var c := _panel(DOWN, spin_axis)
		check(prefix + "start", c.command("secure"), true)
		var fork := Craft.new(Reference)
		check(prefix + "copy", fork.restore(c.snapshot()), true)
		check(prefix + "jump", c.advance(duration), true)
		var cut := 12.125 + 1.0 / 256.0
		check(prefix + "step", fork.advance(cut), true)
		var resumed := Craft.new(Reference)
		var saved: Dictionary = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(fork.snapshot()))))
		check(prefix + "reload", resumed.restore(saved), true)
		check(prefix + "preserved", resumed.snapshot() == fork.snapshot(), true)
		check(prefix + "finish", resumed.advance(duration - cut), true)
		check(prefix + "partition", resumed.snapshot() == c.snapshot(), true)
		check(prefix + "elapsed", c.state.elapsed_s, duration)
		check(prefix + "samples", c.inspect(1).history, [])
		check(prefix + "paid", c.state.burned_kg, 0.0)
		var t := c.inspect(1)
		check(prefix + "steady", t.temperature_k > 288.0 and t.temperature_k < 288.0 + 2500.0 / 2010.0, true)
		check(prefix + "balance", t.absorbed_j - t.radiated_j, (t.temperature_k - 288.0) * 90000.0, 1e-5)
		check(prefix + "convective", t.absorbed_j > 0.0 and t.peak_flux_w_m2 >= t.heat_flux_w_m2, true)
		if tag == "static":
			var bath: float = 288.0 * (c.state.density_kg_m3 / 1.225) ** 0.25
			var loss: float = 0.22 * 5.670374419e-8 * 6.0 * (t.temperature_k ** 4 - bath ** 4)
			check(prefix + "radiative_balance", t.heat_flux_w_m2 * 2.0, loss, 1e-7)
		check(prefix + "release", resumed.command("release"), true)
		check(prefix + "free_restore", c.restore(resumed.snapshot()), true)


func _aircraft() -> void:
	# Real installed flaps alter both lift and drag while the ground crew
	# holds the aircraft still. Mechanical measurements need no analyzer.
	var plane := Craft.new()
	var options := {"environment": {"wind_mps": [6.25, 0.0, 28.75]}}
	check("held.swift", plane.configure(_jet(), options) and plane.command("secure"), true)
	var before := plane.support_reaction()
	check("held.flaps", plane.command("flap", 1.0), true)
	var after := plane.support_reaction()
	check("held.less_compression", after.normal_n < before.normal_n, true)
	check("held.lift_readout", plane.state.ground_n, after.normal_n, 1e-9)
	check("held.extra_drag", absf(after.lateral_n[2]) > absf(before.lateral_n[2]), true)
	var s := plane.state
	var aero := Frame.rotate(s.attitude_q, s.aero_body_n)
	var force := Frame.add(aero, after.force_n)
	for axis in 3:
		var expected: float = s.mass_kg * MU / (R + s.altitude_m) ** 2 if axis == 1 else 0.0
		check("held.airframe_axis." + str(axis), force[axis], expected, 1e-8)
	var clean := Craft.new()
	check("held.airframe_copy", clean.restore(plane.snapshot()), true)
	check("held.thermal", plane.command("analysis", 1.0), true)
	var fuel: float = s.fuel_kg
	var day := 86400.0
	check("held.day", plane.advance(day) and clean.advance(day), true)
	check("held.no_fuel", s.fuel_kg, fuel)
	check("held.live_hardware", s.analysis.hot_part > 0 and s.analysis.absorbed_j > 0.0, true)
	var stored := 0.0
	for t in s.analysis.records.values():
		stored += (t.temperature_k - 288.0) * t.capacity_j_k + t.phase_j
	check("held.linked_energy", s.analysis.absorbed_j - s.analysis.radiated_j, stored, 1e-5)
	var airframe := plane.snapshot()
	airframe.erase("analysis")
	var unmeasured := clean.snapshot()
	unmeasured.erase("analysis")
	check("held.mechanical_identity", airframe == unmeasured, true)
	plane.stage()
	check("held.ignition_release", plane.support_reaction(), {})
	check("held.released_reload", clean.restore(plane.snapshot()), true)
	check("held.power", clean.command("throttle", 0.5) and clean.advance(0.25), true)
	check("held.resumed_flight", clean.state.fuel_kg < fuel and clean.state.thrust_n > 0.0, true)


func _touchdown() -> void:
	var c := make([part(1, "panel")], {"environment": {"wind_mps": DOWN}, "analysis": true,
		"position_m": [0.0, R + 1.0, 0.0]})
	check("held.auto_capture", c.command("secure_on_contact", 1.0), true)
	var events := []
	check("held.auto_hold", c.advance(1.0, func(kind, at): events.append([kind, at])), true)
	check("held.impact_kept", c.state.secured and c.state.impact_mps > 0.0, true)
	check("held.signed_after_contact", c.state.ground_n, c.support_reaction().normal_n, 1e-8)
	check("held.captured_flux", c.inspect(1).heat_flux_w_m2 > 0.0, true)
	check("held.auto_epoch", c.state.analysis.passive.tick, c.state.anchor.tick)
	check("held.events", events.size(), 2)
	check("held.command_epoch", events.back()[1], c.state.anchor.tick * DT, 1e-12)
	var restored := Craft.new(Reference)
	check("held.auto_restore", restored.restore(c.snapshot()), true)
	check("held.resume", c.advance(40000.0) and restored.advance(40000.0), true)
	check("held.auto_replay", c.snapshot() == restored.snapshot(), true)


func _tilted_touchdown() -> void:
	# A tilted box lands on an edge. The contact solver corrects penetration
	# along the unit normal, which can differ from its float conversion.
	var half := deg_to_rad(21.0) / 2.0
	var c := make([part(1, "block")], {"position_m": [0.0, R + 4.0, 0.0],
		"velocity_mps": [0.0, -10.0, 0.0], "attitude_q": [sin(half), 0.0, 0.0, cos(half)]})
	check("held.tilt.capture", c.command("secure_on_contact", 1.0) and c.advance(1.0) and c.state.secured, true)
	var saved := c.snapshot()
	var copy := Craft.new(Reference)
	check("held.tilt.reload", copy.restore(saved) and copy.snapshot() == saved, true)
	# Move the anchor with the box so only ground clearance can reject it.
	var raised := saved.duplicate(true)
	raised.position_m[1] += 0.000001
	raised.anchor.p = raised.position_m.duplicate()
	check("held.tilt.airborne", Craft.new(Reference).restore(raised), false)


func _manual_edge() -> void:
	# Manual restraints can sit exactly at the original float projection.
	# This is the stored height of a spar secured using that projection.
	var spar := part(1, "spar_800", Vector3.ZERO, 1, 0, 1.0, Basis(Vector3.RIGHT, PI / 4))
	var half := deg_to_rad(38.8) / 2.0
	var c := Craft.new()
	check("held.manual.setup", c.configure({"parts": [spar]}, {"environment": VACUUM,
		"position_m": [0.0, R + 0.6382836103439331, 0.0],
		"attitude_q": [sin(half), 0.0, 0.0, cos(half)]}), true)
	check("held.manual.pad", c.state.phase, "pad")
	check("held.manual.secure", c.command("secure"), true)
	var saved: Dictionary = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(c.snapshot()))))
	var copy := Craft.new()
	check("held.manual.reload", saved.secured and copy.restore(saved) and copy.snapshot() == saved, true)


func _still_and_vacuum() -> void:
	var c := _panel(CLEAR, [-0.000125, 0.0, 0.0])
	check("held.calm_rotating", c.command("secure") and c.advance(123456.0), true)
	check("held.calm_support", c.support_reaction().normal_n, _weight() - 0.000125 ** 2 * 100.0 * (R + 0.5), 1e-8)
	check("held.calm_zero", c.state.airspeed_mps, 0.0)
	check("held.calm_rotating_flux", c.inspect(1).heat_flux_w_m2, 0.0)
	var vacuum := {"wind_mps": DOWN, "density_kg_m3": 0.0, "pressure_pa": 0.0}
	check("held.vacuum", c.configure({"parts": [part(1, "panel")]}, {"environment": vacuum, "analysis": true}), true)
	check("held.vacuum_hold", c.command("secure") and c.advance(1000.0), true)
	check("held.no_gas", c.state.aero_body_n, CLEAR)
	check("held.no_convection", c.inspect(1).heat_flux_w_m2, 0.0)
	check("held.vacuum_marker", c.state.analysis.passive.has("wind"), false)
	check("held.weight_only", c.state.ground_n, _weight(), 1e-9)
	var rate := 3.0 * 0.22 * 5.670374419e-8 * 6.0 * 288.0 ** 3 / 90000.0
	check("held.vacuum_radiation", c.inspect(1).temperature_k, 288.0 / (1.0 + 1000.0 * rate) ** (1.0 / 3.0), 1e-9)


func _compatibility() -> void:
	var c := _panel(CLEAR)
	check("held.calm", c.command("secure") and c.advance(3600.0), true)
	var old := c.snapshot()
	check("held.calm_marker", old.analysis.passive.has("wind"), false)
	check("held.calm_flux", c.inspect(1).heat_flux_w_m2, 0.0)
	# Old secured-wind records used the same thermal history as calm ones.
	# Preserve that history and its recorded energy on the first new tick.
	old.environment.wind_mps = DOWN
	var before := c.inspect(1)
	check("held.legacy", c.restore(old), true)
	check("held.legacy_wall", c.inspect(1), before)
	check("held.legacy_support", c.state.ground_n, _weight() + c.state.dynamic_pressure_pa, 0.0001)
	check("held.resume_tick", c.advance(DT), true)
	check("held.fresh_interval", c.state.analysis.passive.tick, old.tick)
	check("held.marker", c.state.analysis.passive.get("wind"), true)
	check("held.no_retroactive_heat", c.inspect(1).absorbed_j - before.absorbed_j, 0.596730750138731, 1e-8)
	var valid := c.snapshot()
	for bad in [false, 1, "true", null]:
		var broken := valid.duplicate(true)
		broken.analysis.passive.wind = bad
		check("held.invalid." + str(typeof(bad)), c.restore(broken), false)
	var empty_span := valid.duplicate(true)
	empty_span.analysis.passive.tick = empty_span.tick
	check("held.empty_span", c.restore(empty_span), false)
	var suspended := valid.duplicate(true)
	suspended.analysis.enabled = false
	check("held.inactive", c.restore(suspended), false)
	var unbound := valid.duplicate(true)
	unbound.secured = false
	unbound.anchor = {}
	check("held.unbound", c.restore(unbound), false)
	check("held.atomic", c.snapshot() == valid, true)
	old.environment.wind_mps = CLEAR
	old.analysis.passive.wind = true
	check("held.invalid_calm", c.restore(old), false)
	old.erase("analysis")
	check("held.no_instruments", c.restore(old) and not c.state.analysis.enabled, true)
