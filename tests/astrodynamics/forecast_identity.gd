extends "res://tests/encounter_flight.gd"
## Bound forecasts fail closed on a different flight or catalogue.
## The legacy prediction API still accepts unbound, stand-alone callers.
const Reports = preload("res://core/astrodynamics/pass_report.gd")
const HOME := {"system_id":"vela", "version":1, "body_id":"vela"}
const MOON := {"system_id":"vela", "version":1, "body_id":"skein"}
const SUN := {"system_id":"vela", "version":1, "body_id":"star"}


func _initialize() -> void:
	var path := Forecast.new()
	check("identity.api", path.has_method("initial_key"), true)
	if not failed:
		_ordinary()
		_unknown()
		_independent()
		_edition()
	print("DONE ", count)
	quit(1 if failed else 0)


func _bound(key: Dictionary):
	return load("res://core/astrodynamics/forecast.gd").new(key)


func _ordinary() -> void:
	var lead := 450.00381
	var seed := _lunar_seed(lead, 50000.0)
	var line := _start(seed.position_m, seed.velocity_mps, seed.epoch)
	var key: Dictionary = line.primary_key()
	var path = _bound(key)
	key.body_id = "skein"
	var span: float = lead + 2.0 * float(seed.half) + 60.0
	var before := line.snapshot()
	check("identity.forecast", path.build(line.active().state, line.clock_s, span), true)
	check("identity.origin", path.initial_key(), HOME)
	check("identity.sequence", path.legs.map(func(leg): return leg.primary), ["vela","skein","vela"])
	var historic := Forecast.new()
	check("identity.legacy", historic.build(line.active().state, line.clock_s, span), true)
	check("identity.legacy_home", historic.initial_key(), HOME)
	for t in [0.0, lead+1, 1500.0, span]:
		check("identity.equal." + str(t), path.at(t, "star") == historic.at(t, "star"), true)
	var readback: Dictionary = path.initial_key()
	readback.version = 2
	check("identity.sealed", path.initial_key(), HOME)
	check("identity.live", line.snapshot() == before, true)
	check("identity.approach", line.advance(lead+1), true)
	check("identity.crossing", line.primary_key(), MOON)
	check("identity.stale", path.build(line.active().state, line.clock_s, 100.0), false)
	check("identity.no_legs", path.legs.is_empty() and not path.reason.is_empty(), true)
	check("identity.no_key", path.initial_key(), {})
	var current = _bound(line.primary_key())
	check("identity.again", current.build(line.active().state, line.clock_s, 100.0), true)
	check("identity.current", current.initial_key(), MOON)


func _unknown() -> void:
	var seed := _lunar_seed(30.0, 13000.0)
	var line := _start(seed.position_m, seed.velocity_mps, seed.epoch)
	for entry in ["system_id", "version", "body_id", "unknown", "missing"]:
		var key := HOME.duplicate()
		if entry == "missing":
			key.erase("body_id")
		elif entry == "version":
			key.version += 1
		else:
			key[entry] = "unknown"
		var path = _bound(key)
		check("identity.stale." + entry, path.build(line.active().state, line.clock_s, 20.0), false)
		check("identity.unavailable." + entry, path.reason != "" and not path.initial_key(), true)
	var local = _bound({})
	check("identity.isolated", local.build(line.active().state, line.clock_s, 9.0), true)
	check("identity.no_confusion", local.initial_key(), {})
	check("identity.no_alias", local.primary, "local")
	var field: Dictionary = line.active().state.duplicate(true)
	field.environment.wind_mps = [20.0,0.0,0.0]
	check("identity.changed_gas", _bound(HOME).build(field, line.clock_s, 30.0), false)


func _independent() -> void:
	var line := _start([0.0,1850000.0,0.0], [0.0,0.0,-3600.0], 24.0)
	var s: Dictionary = line.active().state.duplicate(true)
	s.environment = System.environment("star")
	s.position_m = [0.0, System.BODIES.vela.orbit_m, 0.0]
	s.velocity_mps = [0.0, 0.0, -sqrt(s.environment.mu / s.position_m[1])]
	var path = _bound(SUN)
	check("identity.star", path.build(s, line.clock_s, 12.0), true)
	check("identity.star_key", path.initial_key(), SUN)
	check("identity.star_frame", path.primary, "star")
	check("identity.star_no_launch", line.select_site(SUN), false)


func _edition() -> void:
	var path = _bound(HOME)
	var env: Dictionary = Forecast.System.environment("vela")
	var start := {"position_m": [0.0, 1750000.0, 0.0],
		"velocity_mps": [0.0, 0.0, -3703.1], "environment": env, "elapsed_s": 0.0}
	check("identity.first.model", path.build(start, 0.0, 200.0), true)
	var origin := {"scale":"simulation","epoch":"range zero"}
	var definitions := {"vela":{"parent":"", "mu":env.mu, "radius_m":env.radius_m}}
	for item in [["vela",2],["other",1]]:
		var frames := Reports.Frames.create(item[0], item[1], origin, definitions)
		var primary := frames.key("vela")
		var tag := "identity." + str(item[0])
		check(tag + ".valid", frames.ok, true)
		var report := Reports.sample(frames, path, primary, primary, null, 0.0, 0.0, 1.0, 0.01, 1.0, 3)
		check(tag + ".incompatible", report.ok, false)
		check(tag + ".no_chart", report.points.is_empty(), true)
		var motion := Reports.Motion.new(frames, 0.0)
		check(tag + ".no_track", motion.forecast(path, primary) == null, true)
