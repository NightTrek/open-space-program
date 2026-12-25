extends SceneTree
## The horizon may include many more orbital periods than the viewer can
## draw. Resonance alone does not imply either an encounter or a safe coast.
const Patch = preload("res://core/astrodynamics/patch.gd")
const F = Patch.F
const R := 6.8e6
const MU := 2.4e13
const SPAN := 1e13
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "REPEAT." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func orbit(ratio: float, e: float, i: float) -> Patch.Coast:
	var peri := R * pow(ratio, 2.0 / 3.0) * (1.0 - e)
	var speed := sqrt((1.0 + e) * MU / peri)
	return Patch.arc([0.0, peri, 0.0], [-speed * sin(i), 0.0, -speed * cos(i)], "vela", 0.0)


func passage(id: String, ratio: float, e: float, turn: int) -> void:
	var c := orbit(ratio, e, 0.0)
	var short := Patch.next(c, "vela", 0.0, (turn + 1) * c.period_s)
	check(id + ".destination", short.get("destination"), "skein")
	check(id + ".earlier", Patch.next(c, "vela", 0.0, turn * c.period_s), {})
	var long := Patch.next(c, "vela", 0.0, SPAN)
	check(id + ".horizon", long, short)
	if not long:
		return
	check(id + ".radius", F.norm(long.position_m), Patch.System.sphere("skein"), 1e-5)
	check(id + ".inbound", F.dot(long.position_m, long.velocity_mps) < 0.0, true)


func inclined() -> void:
	var c := orbit(1.0, 0.0, PI * 0.5)
	var epoch := (TAU - 1.5) / Patch.System.rate("skein") - 600.0
	var before := c.at(-600.0)
	var path := Patch.arc(before.position_m, before.velocity_mps, "vela", epoch)
	var hit := Patch.next(path, "vela", epoch, SPAN)
	check("polar.crossing", hit.get("destination"), "skein")
	check("polar.short", hit, Patch.next(path, "vela", epoch, 1200.0))
	# Both apsides on the line of nodes miss the moon's radius. The
	# spacecraft crosses the radial envelope well above and below it.
	var peri := 3e6
	var velocity := sqrt(1.65 * MU / peri)
	var polar := Patch.arc([0.0, peri, 0.0], [-velocity, 0.0, 0.0], "vela", 0.0)
	check("polar.reaches", polar.apo_m + polar.radius_m > R, true)
	check("polar.miss", Patch.next(polar, "vela", 0.0, SPAN), {})


func _initialize() -> void:
	passage("two_to_one", 0.5, 0.5, 0)
	passage("drift.inward", 0.98, 0.25, 7)
	passage("drift.outward", 1.02, 0.25, 33)
	check("inclined.locked", Patch.next(orbit(1.0, 0.0, 0.3), "vela", 0.0, SPAN), {})
	check("eccentric.locked", Patch.next(orbit(1.0, 0.25, 0.0), "vela", 0.0, SPAN), {})
	check("three_to_two.locked", Patch.next(orbit(1.5, 0.3, 0.0), "vela", 0.0, SPAN), {})
	inclined()
	var v := sqrt((2.0 - 1e-7) * 1.6e18 / 1.5e10)
	var near := Patch.arc([0.0, 1.5e10, 0.0], [0.0, 0.0, -v], "star", 0.0)
	check("almost_open.kind", near.kind, "Ellipse")
	check("almost_open.turn", near.period_s > SPAN, true)
	check("almost_open.clear", Patch.next(near, "star", 0.0, SPAN), {})
	print("DONE ", count)
	quit(1 if failed else 0)
