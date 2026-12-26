extends "res://tests/astrodynamics/coast_comparison.gd"
## Worker cancellation, unknown or mismatched identities and a chart
## with no remaining coverage each keep distinct outcomes.


# Stand in for a provider that publishes an explicit source identity.
class Declared extends Forecast:
	var issued := {}

	func initial_key() -> Dictionary:
		return issued


func declared() -> void:
	var path := Declared.new()
	assert(path.build(initial_state(), CLOCK, 2.0))
	var settings := {"duration_s": 0.1, "samples": 2}
	check("origin.isolated", rejected(Comparison.sample(frames, path, home, home, settings), "invalid"), true)
	var local := Comparison.snapshot(path, home)
	check("origin.snapshot_key", local.initial_key(), {})
	path.issued = home.merged({"version": home.version + 1}, true)
	check("origin.isolated_snapshot", rejected(Comparison.sample(frames, local, home, home, settings), "invalid"), true)
	check("origin.foreign", rejected(Comparison.sample(frames, path, home, home, settings), "invalid"), true)
	var foreign := Comparison.snapshot(path)
	check("origin.foreign_key", foreign.initial_key(), path.issued)
	path.issued.version = home.version
	check("origin.foreign_snapshot", rejected(Comparison.sample(frames, foreign, home, home, settings), "invalid"), true)
	var known := Comparison.snapshot(path, home)
	path.issued.body_id = moon.body_id
	check("origin.known", Comparison.sample(frames, known, home, home, settings).ok, true)
	check("origin.mismatch", rejected(Comparison.sample(frames, path, home, home, settings), "invalid"), true)
	check("origin.repeated", Comparison.sample(frames, Comparison.snapshot(known), home, home, settings).ok, true)


func host_binding() -> void:
	var primary := home.duplicate()
	var path := Forecast.new(primary)
	primary.version += 1
	var settings := {"duration_s": 0.1, "samples": 2}
	check("origin.host_built", path.build(initial_state(), CLOCK, 2.0), true)
	check("origin.host_solved", path.initial_key(), home)
	var baseline := Comparison.sample(frames, path, home, home, settings)
	check("origin.host_result", baseline.ok, true)
	var copy := Comparison.snapshot(path, home)
	check("origin.host_frozen", copy.initial_key(), home)
	var seen := copy.initial_key()
	seen.body_id = moon.body_id
	check("origin.host_detached", copy.initial_key(), home)
	var same_body := frames.body(home)
	var alternate := Frames.create(home.system_id, primary.version, DATE, {"vela": {
		"parent": "", "radius_m": same_body.radius_m, "mu": same_body.mu}})
	check("origin.host_equivalent", alternate.has(primary), true)
	check("origin.host_foreign", rejected(Comparison.sample(alternate, copy, primary, primary, settings), "invalid"), true)
	var wrong := Forecast.new(primary)
	check("origin.host_refused", wrong.build(initial_state(), CLOCK, 2.0), false)
	check("origin.host_unavailable", rejected(Comparison.sample(frames, wrong, home, home, settings), "unavailable"), true)
	var isolated := Forecast.new({})
	check("origin.host_local", isolated.build(initial_state(), CLOCK, 2.0), true)
	var plain := Comparison.snapshot(isolated, home)
	check("origin.host_empty", plain.initial_key(), {})
	check("origin.host_relabel", rejected(Comparison.sample(frames, plain, home, home, settings), "invalid"), true)


func rejected(data: Dictionary, expected: String) -> bool:
	return not data.ok and data.status == expected and not data.reason.is_empty() \
		and data.cancelled == (expected == "cancelled") and not data.points and not data.approaches \
		and not data.closest and not data.contact


func guards() -> void:
	var path := plan()
	var alternate := home.merged({"version": home.version + 1}, true)
	var unknown := home.merged({"body_id": "unavailable"}, true)
	var invalid := [{"start_s": NAN}, {"duration_s": -0.5}, {"samples": 1.5}, {"samples": -1},
		{"forward_mps": "x"}, {"normal_mps": INF}, {"outward_mps": NAN}, {"velocity_tolerance_mps": -1.0},
		{"position_tolerance_m": 0.0}, {"time_tolerance_s": INF}, {"frame_key": alternate},
		{"perturber_keys": []}, {"perturber_keys": [moon, unknown]}, {"perturber_keys": [moon, moon]},
		{"perturber_keys": [home, moon]}, {"perturber_keys": ["skein"]}]
	for i in invalid.size():
		var result := Comparison.sample(frames, path, home, moon, invalid[i])
		check("guards.input.%d" % i, rejected(result, "invalid"), true)
	var switched := Comparison.snapshot(path, alternate)
	check("guards.binding", rejected(Comparison.sample(frames, switched, home, moon, {}), "invalid"), true)
	check("guards.wrong", rejected(Comparison.sample(frames, path, moon, home, {}), "invalid"), true)
	check("guards.unknown", rejected(Comparison.sample(frames, path, home, unknown, {}), "invalid"), true)
	check("guards.edition", rejected(Comparison.sample(frames, path, home, alternate, {}), "invalid"), true)
	check("guards.missing", rejected(Comparison.sample(frames, null, home, moon, {}), "unavailable"), true)
	check("guards.future", rejected(Comparison.sample(frames, path, home, moon, {"start_s": 200.0}), "unavailable"), true)
	check("guards.no_time", rejected(Comparison.sample(frames, path, home, moon, {"duration_s": 1e-30}), "precision"), true)
	var broken := Comparison.snapshot(path, home)
	broken.legs[1].erase("coast")
	check("guards.detached", not Comparison.snapshot(broken), true)
	check("guards.incomplete", rejected(Comparison.sample(frames, broken, home, moon, {}), "unavailable"), true)
	var grounded := Forecast.new()
	assert(grounded.build(initial_state().merged({"phase": "pad"}), CLOCK, 0.0))
	check("guards.grounded", rejected(Comparison.sample(frames, grounded, home, moon, {}), "unavailable"), true)
	var stop := func(_stamp): return false
	check("guards.callback", rejected(Comparison.sample(frames, path, home, moon, {}, stop), "invalid"), true)
	var bad_mass := Frames.create("synthetic", 1, DATE, {"vela": {"parent": "", "radius_m": 1.6e6, "mu": 2.4e10}})
	var other := bad_mass.root()
	check("guards.gravity", rejected(Comparison.sample(bad_mass, path, other, other, {}), "invalid"), true)


func interruption() -> void:
	var path := Comparison.snapshot(plan(), home)
	var settings := {"samples": 97}
	var polls := [0]
	var stop := func():
		polls[0] += 1
		return false
	var result := Comparison.sample(frames, path, home, moon, settings, stop)
	check("guards.reference", result.ok, true)
	var total: int = polls[0]
	for step in [1, 42, total >> 1, total - 1]:
		var tag := "guards.cancel." + str(step)
		polls[0] = 0
		var cancelled := func():
			polls[0] += 1
			return polls[0] >= step
		var interrupted := Comparison.sample(frames, path, home, moon, settings, cancelled)
		check(tag + ".discarded", rejected(interrupted, "cancelled"), true)
		check(tag + ".prompt", polls[0], step)
	check("guards.unchanged", Comparison.sample(frames, path, home, moon, settings) == result, true)


func single_instant() -> void:
	var path := plan()
	var settings := {"duration_s": 0.0, "samples": 0}
	var result := Comparison.sample(frames, path, home, moon, settings)
	check("instant.ok", result.ok, true)
	check("instant.count", result.points.size(), 1)
	check("instant.departure", result.points.front().time_s, FIRST)
	check("instant.elapsed", result.points.front().elapsed_s, 0.0)
	check("instant.closest", result.closest.kind, "endpoint")
	check("instant.complete", result.last_s, FIRST)
	check("instant.reference", result.points.front().position_m, result.points.front().forecast.position_m)


func _initialize() -> void:
	guards()
	declared()
	host_binding()
	interruption()
	single_instant()
	finish()
