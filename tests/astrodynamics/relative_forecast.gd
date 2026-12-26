extends "res://tests/astrodynamics/powered_pass.gd"
## Real forecast legs, including physical firing knots and both sides of
## an impulse. The caller never needs to construct a display curve.
const Motion = preload("res://core/astrodynamics/relative_frames.gd")
const Frames = Motion.Frames
const DT := 1e-7
const DX := 1e-6
var frames := Frames.vela()
var home := frames.key("vela")
var moon := frames.key("skein")


func burns() -> void:
	var map := Motion.new(frames, CLOCK)
	var own := map.forecast(measured("flight", [0.0, 3.125, 8.0]), home)
	var peer := map.forecast(measured("passes", [0.25, 0.5, 4.25, 8.0]), home)
	var result := map.extrema(own, peer, 0.0, 8.0, DT, DX)
	check("frames.fire_shared", result.first_s, 0.25)
	check("frames.fire_ok", result.ok, true)
	check("frames.fire_min", result.closest.time_s, 1.0, 1e-8)
	check("frames.fire_near", result.closest.distance_m, 17.0, 1e-8)
	# x(t) = (t - 1)(t - 3)(t - 7) and y(t) = 17. The range
	# derivative vanishes at all three roots and both roots of x'.
	var times := [1.0, (11.0 - sqrt(28.0)) / 3.0, 3.0, (11.0 + sqrt(28.0)) / 3.0, 7.0]
	check("frames.fire_turns", result.extrema.size(), times.size())
	for i in mini(times.size(), result.extrema.size()):
		var event: Dictionary = result.extrema[i]
		var t: float = times[i]
		var x := (t - 1.0) * (t - 3.0) * (t - 7.0)
		var tag := "frames.fire_turn.%d" % i
		check(tag + ".time", event.time_s, t, 1e-8)
		check(tag + ".distance", event.distance_m, sqrt(17.0 ** 2 + x ** 2), 1e-7)
		check(tag + ".position", F.norm(F.add(event.position_m, [x, 17.0, 0.0], -1.0)), 0.0, 1e-7)
		check(tag + ".kind", event.kind, "maximum" if i % 2 else "minimum")
	var steady := map.forecast(measured("steady", [0.0, 8.0]), home)
	var level := map.extrema(own, steady, 0.0, 8.0, DT, DX)
	check("frames.steady", level.extrema, [])
	check("frames.earliest", level.closest.time_s, 0.0)
	check("frames.steady_interior", level.closest.interior, false)
	for t in [false, true]:
		var crossing := map.forecast(measured("tangent", [0.0, 2.0, 8.0] if t else [0.0, 8.0]), home)
		var turn := map.extrema(own, crossing, 0.0, 8.0, DT, DX)
		check("frames.flat." + str(t), turn.closest.time_s, 2.0, 1e-8)
		check("frames.isolated." + str(t), turn.extrema.size(), 1)
	var outside := map.forecast(measured("moon", [0.0, 0.75, 8.0]), home)
	var inside := map.forecast(measured("remote", [0.25, 1.5, 6.25, 8.0]), moon)
	var pass_by := map.closest(outside, inside, 0.0, 8.0, DT, DX)
	check("frames.neighbour", pass_by.time_s, 2.0, 1e-7)
	check("frames.neighbour_gap", pass_by.distance_m, 520000.0, 1e-7)
	check("frames.neighbour_home", pass_by.source_key, home)
	check("frames.neighbour_moon", pass_by.target_key, moon)
	var reverse := map.closest(inside, outside, 0.0, 8.0, DT, DX)
	check("frames.neighbour_back", reverse.time_s, pass_by.time_s, 1e-8)
	check("frames.neighbour_axis", reverse.position_m, F.scale(pass_by.position_m, -1.0))
	var arc := Forecast.Patch.arc([0.0, R - 55.0, 0.0], [0.0, 0.0, -sqrt(2.4e13 / (R - 55.0))], "vela", CLOCK + 2.0)
	var state := arc.at(-2.0)
	state.environment = System.environment("vela")
	var path := Forecast.new()
	check("frames.ballistic", path.build(state, CLOCK, 8.0), true)
	var dip := map.forecast(measured("dip", [0.0, 8.0]), home)
	var other := map.coast(home, path.legs[0].coast, 0.0, 8.0)
	var approach := map.closest(dip, other, 0.0, 8.0, DT, DX)
	check("frames.ballistic_time", approach.time_s, 2.0, 1e-8)
	check("frames.ballistic_distance", approach.distance_m, 17.0, 1e-6)


func impulse() -> void:
	# A radial impulse reverses the instantaneous slope. The minimum
	# belongs exactly to the knot, where the map publishes outgoing speed.
	var motion := Motion.new(frames, CLOCK)
	var state := {"position_m": [0.0, R, 0.0], "velocity_mps": [0.0, -10.0, -sqrt(2.4e13 / R)],
		"environment": System.environment("vela")}
	var node := {"epoch_s": 2.0, "forward_mps": 0.0, "outward_mps": 40.0, "normal_mps": 0.0}
	var path := Forecast.new()
	check("frames.impulse", path.build(state, CLOCK, 4.0, [node]), true)
	var ship := motion.forecast(path, home)
	var planet := motion.body(home)
	var pass_by := motion.extrema(planet, ship, 0.0, 4.0, DT, DX)
	check("frames.cusp", pass_by.closest.time_s, 2.0)
	check("frames.cusp_kind", pass_by.closest.kind, "minimum")
	check("frames.cusp_live", pass_by.closest.velocity_mps, path.at(2.0).velocity_mps)
	check("frames.cusp_count", pass_by.extrema.size(), 1)
	check("frames.cusp_before", motion.read(planet, ship, 1.99999).closure_mps > 0.0, true)
	check("frames.cusp_after", motion.read(planet, ship, 2.0).closure_mps < 0.0, true)
	var endpoint := motion.closest(planet, ship, 0.0, 2.0, DT, DX)
	check("frames.window_end", endpoint.interior, false)
	check("frames.window_outgoing", endpoint.velocity_mps, path.at(2.0).velocity_mps)


func flyby() -> void:
	var noon := 50000.0
	var peri := [0.0, 371000.0, 0.0]
	var tangent := [-800.0, 0.0, -1200.0]
	var arc := Forecast.Patch.arc(peri, tangent, "skein", noon)
	var dt := arc.crossing_time(System.sphere("skein"), true)
	var earlier := arc.at(-dt)
	var entry := System.convert(earlier.position_m, earlier.velocity_mps, "skein", "vela", noon - dt)
	var before := Forecast.Patch.arc(entry.position_m, entry.velocity_mps, "vela", noon - dt)
	var seed := before.at(-450.0)
	seed.environment = System.environment("vela")
	seed.elapsed_s = 1500.0
	var path := Forecast.new()
	check("frames.flyby", path.build(seed, noon - dt - 450.0, 950.0 + 2.0 * dt), true)
	var motion := Motion.new(frames, path.world_s)
	var ship := motion.forecast(path, home)
	var peer := motion.body(moon)
	var report := motion.extrema(peer, ship, 0.0, path.end_s, DT, DX)
	check("frames.flyby_ok", report.ok, true)
	check("frames.flyby_once", report.extrema.size(), 1)
	check("frames.flyby_noon", report.closest.epoch_s, noon, 1e-8)
	check("frames.flyby_primary", report.closest.target_key, moon)
	check("frames.flyby_position", F.norm(F.add(report.closest.position_m, peri, -1.0)), 0.0, 1e-5)
	check("frames.flyby_velocity", F.norm(F.add(report.closest.velocity_mps, tangent, -1.0)), 0.0, 1e-8)
	var i := 0
	for t in [0.0, path.legs[0].finish_s, path.legs[1].finish_s, path.end_s]:
		var expected := path.at(t, "skein")
		var actual := motion.read(peer, ship, t)
		var tag := "frames.patch.%d" % i
		check(tag + ".key", actual.target_key, frames.key(expected.primary))
		check(tag + ".position", F.norm(F.add(actual.position_m, expected.position_m, -1.0)), 0.0, 1e-5)
		check(tag + ".velocity", F.norm(F.add(actual.velocity_mps, expected.velocity_mps, -1.0)), 0.0, 1e-8)
		i += 1


func shadow() -> void:
	var map := Motion.new(frames, CLOCK)
	var shadowing := map.forecast(measured("shadow", [0.0, 1.0, 8.0]), home)
	var limits := frames.bounds(moon)
	var rate := System.rate("skein")
	check("frames.circular_fourth", limits.get("fourth_mps4", 0.0), limits.far_m * rate ** 4, 1e-21)
	var quiet := map.extrema(shadowing, map.body(moon), 0.0, 8.0, DT, DX)
	check("frames.shadow_none", quiet.extrema, [])
	check("frames.shadow_earliest", quiet.closest.time_s, 0.0)
	check("frames.shadow_distance", quiet.closest.distance_m, 900000.0, 1e-6)
	check("frames.shadow_window", quiet.unresolved.size(), 1)
	check("frames.shadow_span", quiet.unresolved[0].variation_m <= DX, true)


func solver_clocks() -> void:
	var epoch := 9007199254740992.0
	var lag := 0.000125
	var map := Motion.new(frames, epoch)
	var rate := sqrt(System.BODIES.vela.mu / R ** 3)
	var local := {"position_m": [0.0, R, 0.0], "velocity_mps": [0.0, 0.0, -rate * R],
		"environment": System.environment("vela")}
	var first := Forecast.new()
	var next := Forecast.new()
	check("frames.solved_first", first.build(local, epoch, 0.01), true)
	check("frames.solved_peer", next.build(local, epoch + lag, 0.01), true)
	check("frames.rounded_epoch", first.world_s, next.world_s)
	var own := map.forecast(first, home)
	var peer := map.forecast(next, home, lag)
	check("frames.wrong_origin", map.forecast(first, moon) == null, true)
	check("frames.before_peer", map.read(own, peer, 0.5 * lag), {})
	var point := map.read(own, peer, 3.0 * lag)
	var separation := 2.0 * R * sin(rate * lag * 0.5)
	check("frames.split_range", point.distance_m, separation, 1e-8)
	check("frames.split_speed", point.speed_mps, rate * separation, 1e-9)
	var shared := map.extrema(own, peer, 0.0, 1.0, DT, DX)
	check("frames.split_start", shared.first_s, lag)
	check("frames.split_finish", shared.last_s, 0.01)
	check("frames.split_no_pass", shared.extrema, [])


func _initialize() -> void:
	burns()
	impulse()
	flyby()
	shadow()
	solver_clocks()
	print("DONE ", count)
	quit(1 if failed else 0)
