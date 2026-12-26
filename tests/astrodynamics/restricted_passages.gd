extends "res://tests/astrodynamics/restricted_coast.gd"
## A moving sphere with no field isolates the contact and passage
## geometry. The entire visit fits inside one 120 Hz flight tick.
const SPEED := 4.0e6
const T := 0.0050132
const LATE := 9007199254740992.0
const SPAN := 1.0 / 120.0
const SEED := {"position_m": [10000.0, 0.0, 0.0], "velocity_mps": [0.0, 10.0, 0.0]}


func transit(impact: float, bounded := true, acceleration := 0.0) -> Frames.Context:
	var reader := func(_epoch: float, t: float):
		return {"position_m": [10000.0 + SPEED * (t - T), 10.0 * t, impact], "velocity_mps": [SPEED, 10.0, 0.0]}
	var body := {"parent": "root", "radius_m": 1.0, "mu": 0.0, "split_local": reader}
	if bounded:
		body.merge({"acceleration_mps2": acceleration, "near_m": 0.0, "far_m": 1e5, "uncertainty_m": 0.0})
	return Frames.create("transit", 1, DATE, {"root": {"parent": "", "mu": 0.0, "radius_m": 0.0}, "moon": body})


func crossing(impact: float, bounded: bool) -> void:
	var frames := transit(impact, bounded)
	var moon := frames.key("moon")
	var result := Restricted.compare(frames, frames.root(), [moon], LATE, SEED, [0.0, SPAN], 1e-7, 1e-8, 1e-13)
	var tag := "cross." + str(impact) + str(bounded)
	var hit := impact < 1.0
	check(tag + ".status", result.status, "collision" if hit else "ok")
	check(tag + ".success", result.ok, not hit)
	check(tag + ".scope", result.bounded_motion, bounded)
	check(tag + ".times", result.points.size(), 1 if hit else 2)
	check(tag + ".approaches", result.approaches.size(), 2)
	var pass_by: Dictionary = result.approaches.back()
	var expected := T - sqrt(1.0 - impact * impact) / SPEED if hit else T
	check(tag + ".body", pass_by.body_key, moon)
	check(tag + ".clock", pass_by.time_s, expected, 1e-13)
	check(tag + ".epoch", pass_by.epoch_s, LATE)
	check(tag + ".altitude", pass_by.altitude_m, 0.0 if hit else impact - 1.0, 1e-7)
	check(tag + ".speed", pass_by.speed_mps, SPEED)
	check(tag + ".field_precision", pass_by.get("ephemeris_uncertainty_m", INF), 0.0 if bounded else null)
	check(tag + ".mesh", pass_by.get("error_estimate_m", INF), 0.0)
	check(tag + ".velocity_mesh", pass_by.get("error_estimate_mps", INF), 0.0)
	check(tag + ".bracket", pass_by.bracket_s <= 1e-13, true)
	check(tag + ".ends", result.last_s, expected if hit else SPAN, 1e-13)
	check(tag + ".kind", pass_by.kind, "collision" if hit else "minimum")
	if hit:
		check(tag + ".inbound", result.contact.closure_mps, SPEED * sqrt(1.0 - impact * impact), 0.5)
		check(tag + ".interior", result.contact.altitude_m <= 0.0, true)
	else:
		check(tag + ".separation", result.points.back().separation_m, 0.0)
		check(tag + ".contact", result.contact, {})


func analytic_contact() -> void:
	var context := Frames.vela()
	var home := context.key("vela")
	var start := {"position_m": [0.0, 1750000.0, 0.0], "velocity_mps": [0.0, -256.0, -1200.0]}
	var ref := Coast.new()
	assert(ref.read(start.merged({"environment": Frames.System.environment("vela")})))
	var result := Restricted.compare(context, home, [], 2.0, start, [0.0, 1.0, 500.0], 0.1, 0.01, 1e-6)
	check("ballistic.stop", result.status, "collision")
	check("ballistic.primary", result.contact.body_key, home)
	check("ballistic.instant", result.contact.time_s, ref.events.CONTACT.time_s, 1e-9)
	check("ballistic.times", result.points.size(), 2)
	var inside := start.duplicate(true)
	inside.position_m[1] = 1000000.0
	var early := Restricted.compare(context, home, [], 2.0, inside, [0.0, 3.0], 0.1, 0.01, 1e-6)
	check("ballistic.early", early.contact.time_s, 0.0)
	check("ballistic.inside", early.contact.altitude_m, -600000.0)
	var linear := Frames.create("direct", 1, DATE, {"x": {"parent": "", "radius_m": 1.0, "mu": 0.0}})
	var aimed := {"position_m": [-4.0, 0.6, 0.0], "velocity_mps": [4.0, 0.0, 0.0]}
	var hit := Restricted.compare(linear, linear.root(), [], 0.0, aimed, [0.0, 2.0], 0.1, 0.01, 1e-6)
	check("linear.stop", hit.status, "collision")
	check("linear.time", hit.last_s, 0.8, 1e-14)
	check("linear.relative", hit.contact.speed_mps, 4.0)


func grazing() -> void:
	# A deliberately loose motion certificate and a coarse reported
	# time cannot prove this near miss clear. Ask again for a tiny bracket.
	var context := transit(1.00001, true, 1e13)
	var key := context.key("moon")
	var loose := Restricted.compare(context, context.root(), [key], LATE, SEED, [0.0, SPAN], 0.1, 0.1, 1e-6)
	check("grazing.declined", loose.ok, false)
	check("grazing.interrupted", loose.status, "unresolved")
	check("grazing.possible", loose.contact.altitude_m > 0.0, true)
	var fine := Restricted.compare(context, context.root(), [key], LATE, SEED, [0.0, SPAN], 1e-7, 0.1, 1e-12)
	check("grazing.resolved", fine.ok, true)
	check("grazing.miss", fine.approaches.back().altitude_m, 1e-5, 1e-8)


func _initialize() -> void:
	crossing(1.001, true)
	crossing(1.001, false)
	crossing(0.6, true)
	crossing(0.0, true)
	analytic_contact()
	grazing()
	finish()
