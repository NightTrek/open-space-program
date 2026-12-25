extends SceneTree

const Capture = preload("res://core/capture.gd")
var failures := 0
var count := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "CAP." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://fixtures/approach.json"))
	check("initial.distant", Capture.eligible(state), false)
	state.tick = 1
	state.range_m = 0.25
	state.closing_mps = 0.1
	boundaries(state)
	dwell_and_abort(state)
	joint(state)
	print("DONE ", count)
	quit(1 if failures else 0)


func boundaries(state: Dictionary) -> void:
	# The same snapshot must qualify exactly on the limit and lose its entire
	# dwell on a single tick outside it, even immediately before hard lock.
	var cases := [
		["range", "range_m", 0.25, 0.250000001],
		["offset", "lateral_m", [0.048, -0.064], [0.048, -0.064000001]],
		["alignment", "axis_error_deg", 3.0, 3.000000001],
		["alignment_neg", "axis_error_deg", -3.0, -3.000000001],
		["speed", "closing_mps", 0.2, 0.200000001],
		["rate", "angular_rate_deg_s", 1.0, 1.000000001],
		["rate_neg", "angular_rate_deg_s", -1.0, -1.000000001],
		["closure", "closing_mps", 0.0, -1e-9],
		["clearance", "clearance", true, false],
		["plane", "missed", false, true],
	]
	for row in cases:
		var s := state.duplicate(true)
		s.tick = 240
		s.capture_tick = 239
		s.dwell_ticks = 239
		s[row[1]] = row[2]
		check(row[0] + ".inclusive", Capture.step(s, false).locked, true)
		s[row[1]] = row[3]
		var missed := Capture.step(s, false)
		check(row[0] + ".outside", [missed.locked, missed.dwell_ticks], [false, 0])
		missed[row[1]] = row[2]
		missed.tick += 1
		check(row[0] + ".restart", Capture.step(missed, false).dwell_ticks, 1)

	# 0.12 axial and 0.16 lateral produce exactly 0.20 m/s.
	var skew := state.duplicate(true)
	skew.closing_mps = 0.12
	skew.lateral_mps = [0.0, -0.16]
	check("combined.limit", Capture.eligible(skew), true)
	skew.lateral_mps = [0.0, -0.160000001]
	check("combined.fast", Capture.reason(skew), "speed")

	# At (0.08, 0.06, 0) the axial velocity is -0.2 m/s for a closure
	# of 0.16 m/s. Comparing closure to the limit would miss overspeed.
	skew.range_m = 0.10
	skew.lateral_m = [0.06, 0.0]
	skew.lateral_mps = [0.0, 0.0]
	skew.closing_mps = 0.16
	check("skew.limit", Capture.eligible(skew), true)
	skew.closing_mps = 0.161
	check("skew.fast", Capture.reason(skew), "speed")
	skew.lateral_mps = [-0.1, 0.0]
	check("skew.inward", Capture.eligible(skew), true)
	skew.lateral_mps = [0.1, 0.0]
	check("skew.outward", Capture.eligible(skew), false)
	skew.lateral_m = [0.06, 0.0]
	skew.range_m = 0.06
	skew.closing_mps = 0.0
	skew.lateral_mps = [0.0, 0.0]
	check("plane.unknown", Capture.eligible(skew), false)
	skew.axial_mps = -0.2
	check("plane.measured", Capture.eligible(skew), true)
	skew.axial_mps = -0.21
	check("plane.fast", Capture.eligible(skew), false)

	var invalid := {
		"range_m": -1, "closing_mps": NAN, "angular_rate_deg_s": INF,
		"axial_mps": NAN, "lateral_m": [0.0], "lateral_mps": [0.0, NAN],
		"axis_error_deg": null, "clearance": "yes",
	}
	for key in invalid:
		var bad := state.duplicate(true)
		bad[key] = invalid[key]
		check("invalid." + key, Capture.eligible(bad), false)
	check("invalid.missing", Capture.eligible({}), false)
	check("invalid.impossible", Capture.eligible(state.merged({
		"range_m": 0.02, "lateral_m": [0.03, 0.0]}, true)), false)


func dwell_and_abort(state: Dictionary) -> void:
	var s := state.duplicate(true)
	s.tick = 0
	check("epoch", Capture.step(s, false).dwell_ticks, 0)
	var divergence := -1
	for tick in range(1, 240):
		s.tick = tick
		s = Capture.step(s, false)
		if s.locked or s.dwell_ticks != tick or s.tick != tick:
			divergence = tick
			break
	check("dwell.first_divergence", divergence, -1)
	check("dwell.tick239", s.dwell_ticks, 239)
	check("dwell.idempotent", Capture.step(s, false), s)
	var aborted := Capture.step(s, true)
	check("abort.at239", [aborted.dwell_ticks, aborted.locked], [0, false])
	check("abort.no_reentry", Capture.step(aborted, false).dwell_ticks, 0)
	var skipped := s.duplicate(true)
	skipped.tick += 2
	check("dwell.gap", Capture.step(skipped, false).dwell_ticks, 1)

	var restored: Dictionary = JSON.parse_string(JSON.stringify(s, "", true, true))
	restored.tick += 1
	aborted = Capture.step(restored, true)
	check("abort.tie", [aborted.dwell_ticks, aborted.locked], [0, false])
	var locked := Capture.step(restored, false)
	check("resume.lock", [locked.dwell_ticks, locked.locked], [240, true])
	check("resume.sticky", Capture.step(locked, true), locked)
	var transitions := 1
	for tick in range(241, 480):
		locked.tick = tick
		var after := Capture.step(locked, false)
		if after.locked != locked.locked:
			transitions += 1
		locked = after
	check("resume.one_transition", transitions, 1)


func joint(state: Dictionary) -> void:
	var sample := state.duplicate(true)
	sample.axial_m = 0.25
	sample.axial_mps = -0.1
	sample.lateral_mps = [0.05, 0.03]
	sample.angular_rate_deg_s = -0.25
	sample.extension = {"ports": ["tug", "loom"]}
	var before := sample.duplicate(true)
	var s := Capture.step(sample, false)
	check("ownership.untouched", sample, before)
	check("ownership.extension", s.extension, sample.extension)
	s.extension.ports[0] = "change"
	s.lateral_m[0] = 0.01
	check("ownership.detached", sample, before)

	s = sample.duplicate(true)
	var divergence := -1
	for tick in range(1, 241):
		s.tick = tick
		var after := Capture.step(s, false)
		if not (after.range_m == s.range_m and after.lateral_m == s.lateral_m
				and after.closing_mps < s.closing_mps and after.closing_mps >= 0.0
				and after.closing_mps == -after.axial_mps
				and absf(after.angular_rate_deg_s) < absf(s.angular_rate_deg_s)
				and after.lateral_mps[0] < s.lateral_mps[0]
				and after.lateral_mps[1] < s.lateral_mps[1]):
			divergence = tick
			break
		s = after
	check("joint.first_divergence", divergence, -1)
	check("joint.locked", [s.locked, s.axial_mps, s.closing_mps, s.lateral_mps, s.angular_rate_deg_s],
		[true, 0.0, 0.0, [0.0, 0.0], 0.0])
