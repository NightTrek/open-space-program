extends "res://tests/astrodynamics/restricted_coast.gd"
## A selected instant in an existing forecast is an offset, even when
## adding it to the absolute range epoch loses every elapsed bit.
const Comparison = preload("res://core/astrodynamics/coast_comparison.gd")
const Forecast = Comparison.Forecast
const EPOCH := 9007199254740992.0
const START := 0.000125


func split() -> void:
	var frames := Frames.vela()
	var home := frames.key("vela")
	var moon := frames.key("skein")
	var seed := {"position_m": [0.0, 1750000.0, 0.0], "velocity_mps": [0.0, 0.0, -3700.0]}
	var result := Restricted.compare(frames, home, [moon], EPOCH, seed, [0.0], 0.01, 1e-5, 1e-5, Callable(), START)
	var expected := frames.convert(seed.position_m, seed.velocity_mps, home, moon, EPOCH, START)
	check("epoch.rounded", EPOCH + START, EPOCH)
	check("epoch.position", result.approaches.back().position_m, expected.position_m)
	check("epoch.velocity", result.approaches.back().velocity_mps, expected.velocity_mps)
	check("epoch.event", result.approaches.back().has("point"), true)


func selection() -> void:
	var frames := Frames.vela()
	var home := frames.key("vela")
	var moon := frames.key("skein")
	var state := {"position_m": [0.0, 1750000.0, 0.0], "velocity_mps": [0.0, 0.0, -3700.0],
		"environment": Frames.System.environment("vela")}
	var path := Forecast.new()
	assert(path.build(state, EPOCH, 0.1))
	var settings := {"start_s": START, "duration_s": 0.01, "samples": 5, "frame_key": moon}
	var data := Comparison.sample(frames, path, home, moon, settings)
	check("epoch.status", data.status, "ok")
	check("epoch.start", data.start_s, START)
	check("epoch.offset", data.epoch_offset_s, START)
	check("epoch.origin", data.origin_s, EPOCH)
	check("epoch.count", data.points.size(), 5)
	var moved := 0.0
	for i in data.points.size():
		var p: Dictionary = data.points[i]
		var tag := "epoch." + str(i)
		var t: float = START + 0.0025 * i
		var witness := path.at(t)
		var correct := frames.convert(witness.position_m, witness.velocity_mps, home, moon, EPOCH, t)
		var rounded := path.at(t, "skein")
		moved = maxf(moved, F.norm(F.add(correct.position_m, rounded.position_m, -1.0)))
		check(tag + ".date", p.epoch_s, EPOCH)
		check(tag + ".elapsed", p.elapsed_s, 0.0025 * i)
		check(tag + ".time", p.time_s, t)
		check(tag + ".centre", p.target_position_m, F.ZERO)
		check(tag + ".chart", p.position_m, p.relative_position_m)
		check(tag + ".forecast", p.forecast.position_m, correct.position_m)
		check(tag + ".velocity", p.forecast.velocity_mps, correct.velocity_mps)
		check(tag + ".consistent", F.norm(F.add(p.two_body.position_m, correct.position_m, -1.0)), 0.0, 1e-8)
	check("epoch.correction", moved > 10.0, true)


func primary_contact() -> void:
	var frames := Frames.vela()
	var home := frames.key("vela")
	var state := {"position_m": [0.0, 1750000.0, 0.0], "velocity_mps": [0.0, -256.0, -1200.0],
		"environment": Frames.System.environment("vela")}
	var path := Forecast.new()
	assert(path.build(state, 20.0, 500.0))
	var settings := {"start_s": 5.0, "duration_s": 500.0, "samples": 2}
	var data := Comparison.sample(frames, path, home, home, settings)
	check("primary.status", data.status, "collision")
	if data.contact:
		check("primary.time", data.contact.time_s, path.end_s, 1e-8)
		check("primary.interval", data.contact.elapsed_s, path.end_s - settings.start_s, 1e-8)
		check("primary.marker", data.closest.time_s, data.contact.time_s)
		check("primary.end", data.points.back().time_s, data.contact.time_s)
		check("primary.last", data.last_s, data.contact.time_s)
	else:
		check("primary.event", data.contact.is_empty(), false)


func burn_boundary() -> void:
	# Adding the offset back to the selected start rounds one ulp
	# before ignition. The stored edge still identifies the outgoing arc.
	var frames := Frames.vela()
	var home := frames.key("vela")
	var start := 13.0 / 100.0
	var instant := 114.0 / 100.0
	var seed := {"position_m": [0.0, 1750000.0, 0.0], "velocity_mps": [0.0, 0.0, -3700.0],
		"environment": Frames.System.environment("vela")}
	var node := {"epoch_s": instant, "forward_mps": 60.0, "outward_mps": 45.0, "normal_mps": 22.0}
	var path := Forecast.new()
	assert(path.build(seed, 0.0, 2.0, [node]))
	var span := instant - start
	var expected := path.at(instant)
	check("rounding.witness", start + span < instant, true)
	for length in [1.5, span]:
		var data := Comparison.sample(frames, path, home, home, {"start_s": start, "duration_s": length, "samples": 2})
		var tag := "rounding." + str(length)
		var burns: Array = data.points.filter(func(p): return p.boundary == "impulse")
		check(tag + ".edge", burns.size(), 1)
		if burns:
			var p: Dictionary = burns.front()
			check(tag + ".instant", p.time_s, instant)
			check(tag + ".clock", p.epoch_s, instant)
			check(tag + ".outgoing", p.forecast.velocity_mps, expected.velocity_mps)
			check(tag + ".alert", "command" in data.warning_codes, true)


func _initialize() -> void:
	split()
	selection()
	primary_contact()
	burn_boundary()
	finish()
