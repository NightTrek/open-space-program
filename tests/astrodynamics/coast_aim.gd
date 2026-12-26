extends "res://tests/astrodynamics/restricted_coast.gd"
## With no accelerations the closest distance follows directly from
## projection onto the relative velocity. This is independent of the
## adaptive integration and of the choice of chart samples.
const Aim = preload("res://core/astrodynamics/coast_aim.gd")
const Chart = preload("res://core/astrodynamics/coast_comparison.gd")
const Forecast = Chart.Forecast
const CLOCK := 2.0 ** 59
const BASE := {"start_s": 0.0, "duration_s": 10.0, "samples": 2, "position_tolerance_m": 1e-8,
	"velocity_tolerance_mps": 1e-9, "time_tolerance_s": 1e-10}


class Declared extends Forecast:
	var issued := {}

	func initial_key() -> Dictionary:
		return issued


func fixture(provider: Callable, radius := 1.0, acceleration := 0.0, uncertainty := 0.0) -> Frames.Context:
	var target := {"parent": "fixture", "radius_m": radius, "mu": 0.0, "split_local": provider,
		"near_m": 0.0, "far_m": 2.0e4, "acceleration_mps2": acceleration}
	if uncertainty >= 0.0:
		target.uncertainty_m = uncertainty
	return Frames.create("survey", 1, DATE, {"fixture": {"parent": "", "radius_m": 1.0, "mu": 0.0},
		"observer": target})


func stationary(x: float, y: float, z: float) -> Callable:
	return func(_epoch, _t):
		return {"position_m": [10000.0 + x, y, z], "velocity_mps": F.ZERO}


func source(frames: Frames.Context) -> Forecast:
	var path := Declared.new()
	var state := {"position_m": [10000.0, 0.0, 0.0], "velocity_mps": [0.0, 20.0, 0.0],
		"environment": {"mu": 0.0, "radius_m": 1.0, "surface": false, "density_kg_m3": 0.0, "pressure_pa": 0.0}}
	assert(path.build(state, CLOCK, 10.0))
	path.issued = frames.root()
	path.primary = path.issued.body_id
	path.legs.front().primary = path.primary
	return Chart.snapshot(path, frames.root())


func double_pass(epoch: float, t: float) -> Dictionary:
	if epoch != CLOCK:
		return {}
	var gap := 8.0 + cos(PI * t / 2.0) + 0.25 * sin(PI * t / 4.0)
	var rate := -PI / 2.0 * sin(PI * t / 2.0) + PI / 16.0 * cos(PI * t / 4.0)
	return {"position_m": [10000.0 + gap, 20.0 * t, 0.0], "velocity_mps": [rate, 20.0, 0.0]}


func first_pass() -> void:
	var frames := fixture(double_pass, 1.0, 3.0)
	var chart := Chart.sample(frames, source(frames), frames.root(), frames.key("observer"),
		BASE.merged({"duration_s": 8.0}, true))
	check("aim.both", chart.status, "ok")
	check("aim.deepest", chart.closest.elapsed_s, 6.0, 1e-8)
	check("aim.first", chart.get("first_approach", chart.closest).elapsed_s, 2.0, 1e-8)
	frames = fixture(stationary(0.0, 100.0, 500.0))
	var join := Chart.sample(frames, source(frames), frames.root(), frames.key("observer"), BASE)
	check("aim.join", join.get("first_approach", join.closest).kind, "minimum")


func request(axis: String, lo: float, hi: float, intervals: int, height: float) -> Dictionary:
	return {"axis": axis, "lower_mps": lo, "upper_mps": hi, "intervals": intervals,
		"target_altitude_m": height, "altitude_tolerance_m": 1e-7, "speed_tolerance_mps": 1e-10}


func aim(frames: Frames.Context, query: Dictionary, options := {}) -> Dictionary:
	return Aim.solve(frames, source(frames), frames.root(), frames.key("observer"),
		BASE.merged(options, true), query)


func branches() -> void:
	var frames := fixture(stationary(0.0, 100.0, 6.0))
	# Distance^2 = z^2 + y^2 u^2 / (20^2 + u^2). Two equally good
	# reversals exist for +/-2 m/s, neither on the requested mesh.
	var target := sqrt(36.0 + 10000.0 * 4.0 / 404.0) - 1.0
	var query := request("outward", -4.0, 4.0, 2, target)
	var result := aim(frames, query, {"outward_mps": 1.5})
	check("aim.symmetric", result.status, "solved")
	check("aim.both_roots", result.solutions.size(), 2)
	if result.solutions.size() != 2:
		return
	check("aim.selected", result.selected == result.solutions.front(), true)
	check("aim.near", result.selected.offset_mps, 2.0, 3e-8)
	check("aim.far", result.solutions.back().offset_mps, -2.0, 3e-8)
	check("aim.requested", result.selected.altitude_m, target, 1e-7)
	check("aim.time", result.selected.elapsed_s, 2000.0 / 404.0, 5e-9)
	check("aim.offset", result.settings.outward_mps, result.selected.offset_mps)
	check("aim.signed", result.comparison.adjustment_mps, [result.selected.offset_mps, 0.0, 0.0])
	check("aim.confirmed", result.comparison.first_approach.altitude_m, result.selected.altitude_m)
	check("aim.dated", result.comparison.origin_s, CLOCK)
	check("aim.cost", result.evaluations == result.trials.size() and result.force_evaluations > 0, true)
	var opposite := aim(frames, query, {"outward_mps": -0.5, "samples": 41})
	check("aim.reverse", opposite.selected.offset_mps, result.solutions.back().offset_mps)
	check("aim.density", opposite.trials == result.trials, true)
	check("aim.replay", opposite.comparison.samples, 41)


func tangencies() -> void:
	var frames := fixture(stationary(6.0, 100.0, 10.0))
	# The line in Y,Z contains (100,10) at t=5 with normal=+2.
	# The target minimum just touches 5 m between 1.5 and 3.5 m/s.
	var query := request("normal", -0.5, 5.5, 3, 5.0)
	var result := aim(frames, query)
	check("aim.tangent", result.status, "solved")
	if result.ok:
		check("aim.tangent_speed", result.selected.offset_mps, 2.0, 0.00023)
		check("aim.tangent_height", result.selected.altitude_m, 5.0, 1e-7)
	# A narrow dip below a slightly higher goal contains two roots
	# hidden from sign tests on the original mesh.
	query.target_altitude_m = 5.02
	result = aim(frames, query)
	check("aim.narrow", result.solutions.size(), 2)
	for trial in result.solutions:
		var u: float = trial.offset_mps
		var distance := sqrt(36.0 + (100.0 * u - 200.0) ** 2 / (400.0 + u * u))
		check("aim.narrow_" + str(signf(u - 2.0)), distance, 6.02, 1e-7)


func first_versus_later() -> void:
	var query := request("outward", 0.0, 0.0, 1, 6.25)
	var result := aim(fixture(double_pass, 1.0, 3.0), query, {"duration_s": 8.0})
	check("aim.earliest", result.status, "solved")
	if result.ok:
		check("aim.earliest_stamp", result.selected.elapsed_s, 2.0, 1e-8)
		check("aim.deepest_stamp", result.comparison.closest.elapsed_s, 6.0, 1e-8)
		var reading: Dictionary = result.comparison.first_approach.point
		check("aim.earliest_reading", reading in result.comparison.points, true)
		check("aim.earliest_height", reading.altitude_m, 6.25, 1e-8)
	query.target_altitude_m = 5.75
	result = aim(fixture(double_pass, 1.0, 3.0), query, {"duration_s": 8.0})
	check("aim.later_rejected", result.status, "outside_bracket")
	query.target_altitude_m = 0.25
	result = aim(fixture(double_pass, 7.0, 3.0), query, {"duration_s": 8.0})
	check("aim.later_hit", result.status, "solved")
	if result.ok:
		check("aim.hazard", result.selected.later_contact, true)
		check("aim.stopped", result.comparison.status, "collision")
		check("aim.chronology", result.selected.time_s < result.comparison.contact.time_s, true)


func _initialize() -> void:
	first_pass()
	branches()
	tangencies()
	first_versus_later()
	finish()
