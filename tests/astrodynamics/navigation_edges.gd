extends SceneTree
## Massless two-body reference states. No propulsion, launch history or
## display samples participate in these crossings or long escape checks.
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Patch = Forecast.Patch
const System = Forecast.System
const F = System.F
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "NAVIGATION." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func graze(id: String, p: Array, v: Array, epoch: float, inside: bool) -> void:
	var crossing := Patch.arc(p, v, "vela", epoch)
	var before := crossing.at(-120.0)
	var hit := Patch.first(before.position_m, before.velocity_mps, "vela", epoch - 120.0, 240.0)
	check(id + ".crossed", hit.get("destination", ""), "skein" if inside else "")
	if inside and hit:
		check(id + ".before_minimum", hit.time_s < 120.0, true)
		check(id + ".radius", F.norm(hit.position_m), System.sphere("skein"), 1e-6)
		check(id + ".inward", F.dot(hit.position_m, hit.velocity_mps) < 0.0, true)


func tangencies() -> void:
	var epoch := (TAU - 1.5) / System.rate("skein")
	var moon := System.local("skein", epoch)
	var sphere := System.sphere("skein")
	for side in ["touch", "outside", "inside"]:
		var shift: float = {"touch": 0.0, "outside": 0.0001, "inside": -0.0001}[side]
		var offset := sphere + shift
		var inside := shift < 0.0
		# The outer apsis of the radial envelope. The flyby has both a
		# tangential and a cross-track component at closest approach.
		var r := 6.8e6 + offset
		for e in [0.0, 0.3, 1.0, 1.5]:
			var v := [-100.0, 0.0, sqrt((1.0 + e) * 2.4e13 / r - 1e4)]
			graze(side + ".e" + str(e), [0.0, r, 0.0], v, epoch, inside)
		# A tangency away from an apsis, in the interior of both radial
		# envelopes. Relative velocity is perpendicular to separation.
		var p := F.add(moon.position_m, [offset, 0.0, 0.0])
		var motions := [[0.0, -1800.0, 1300.0], [0.0, 2300.0, -2100.0], [0.0, 100.0, 600.0]]
		for i in motions.size():
			graze(side + ".side" + str(i), p, F.add(moon.velocity_mps, motions[i]), epoch, inside)


func passages() -> void:
	# Approach on both open radial branches. The inbound starts beyond
	# the outer envelope, the outbound ends far outside it.
	var epoch := (TAU - 1.5) / System.rate("skein")
	var moon := System.local("skein", epoch)
	for factor in [-1.5, -1.0, 1.0, 1.5]:
		var prefix := "radial." + str(factor)
		var velocity := [0.0, factor * sqrt(2.0 * 2.4e13 / 6.8e6), 0.0]
		var at_target := Patch.arc([0.0, 6.8e6, 0.0], velocity, "vela", epoch)
		var initial := at_target.at(-600.0)
		var coast := Patch.arc(initial.position_m, initial.velocity_mps, "vela", epoch - 600.0)
		var hit := Patch.next(coast, "vela", epoch - 600.0, 1e13)
		check(prefix + ".kind", coast.kind, "Parabola" if absf(factor) == 1.0 else "Hyperbola")
		check(prefix + ".target", hit.get("destination"), "skein")
		if not hit:
			continue
		check(prefix + ".before", hit.time_s < 600.0, true)
		check(prefix + ".radius", F.norm(hit.position_m), System.sphere("skein"), 1e-6)
		check(prefix + ".epoch", hit.epoch_s, epoch - 600.0 + hit.time_s, 1e-9)
		check(prefix + ".endpoint", Patch.next(coast, "vela", epoch - 600.0, hit.time_s), hit)
		var approach := F.add(coast.at(600.0).position_m, moon.position_m, -1.0)
		check(prefix + ".centre", F.norm(approach), 0.0, 1e-6)


func reference(id: String, path: Forecast, time_s: float, p: Array, v: Array) -> void:
	var row := path.at(time_s)
	check(id + ".available", not row.is_empty(), true)
	if not row:
		return
	check(id + ".position", F.norm(F.add(row.position_m, p, -1.0)) / F.norm(p), 0.0, 5e-14)
	check(id + ".velocity", F.norm(F.add(row.velocity_mps, v, -1.0)) / F.norm(v), 0.0, 5e-14)


func escape() -> void:
	# Leave the planetary plane inside both orbital radii, crossing
	# their radial envelopes but missing both worlds by a large margin.
	var mu := 1.6e18
	var r := 1.5e10
	var environment := System.environment("star")
	var state := {"position_m": [0.0, r, 0.0], "velocity_mps": [-sqrt(2.0 * mu / r), 0.0, 0.0],
		"environment": environment}
	var path := Forecast.new()
	check("barker.projected", path.build(state, 0.0, 1e13), true)
	check("barker.frame", path.legs.size(), 1)
	check("barker.kind", path.legs.front().coast.kind, "Parabola")
	for d in [0.01, 1.0, 200.0]:
		var t: float = sqrt(2.0 * r ** 3 / mu) * (d + d ** 3 / 3.0)
		var p := [-2.0 * r * d, r * (1.0 - d * d), 0.0]
		var v := F.scale([-1.0, -d, 0.0], sqrt(2.0 * mu / r) / (1.0 + d * d))
		reference("barker." + str(d), path, t, p, v)
	var e := 1.25
	var a := r / (e - 1.0)
	var b := a * sqrt(e * e - 1.0)
	state.velocity_mps = [-sqrt((1.0 + e) * mu / r), 0.0, 0.0]
	check("hyperbolic.projected", path.build(state, 0.0, 1e13), true)
	check("hyperbolic.frame", path.legs.size(), 1)
	check("hyperbolic.kind", path.legs.front().coast.kind, "Hyperbola")
	for h in [0.01, 1.0, 14.0]:
		var t: float = sqrt(a ** 3 / mu) * (e * sinh(h) - h)
		var p := [-b * sinh(h), a * (e - cosh(h)), 0.0]
		var rate := sqrt(mu / a ** 3) / (e * cosh(h) - 1.0)
		var v := F.scale([-b * cosh(h), -a * sinh(h), 0.0], rate)
		reference("hyperbolic." + str(h), path, t, p, v)


func long_epoch() -> void:
	# At this epoch a floating-point timestamp is several micrometres
	# of lunar travel wide. Use known tangent epochs, then recover the
	# exact representable sub-tick offsets by subtraction.
	var epoch := 10782000.123
	var dt := 1.0 / 120.0
	var radius := System.sphere("skein")
	var spurious := 0
	var missed := 0
	var shifted := 0
	var worst := 0.0
	for i in range(1, 100):
		var instant := epoch + dt * i * 0.01
		var moon := System.local("skein", instant)
		var along := F.scale(moon.velocity_mps, 1.0 / F.norm(moon.velocity_mps))
		var velocity := F.add(moon.velocity_mps, [-6500.0, 0.0, 0.0])
		for depth in [0.0, 0.000001]:
			if depth and (i < 5 or i > 95):
				continue
			var p := F.add(moon.position_m, along, radius - depth)
			var start := Patch.arc(p, velocity, "vela", instant).at(epoch - instant)
			var hit := Patch.first(start.position_m, start.velocity_mps, "vela", epoch, dt)
			if not depth:
				spurious += int(not hit.is_empty())
			elif not hit:
				missed += 1
			else:
				worst = maxf(worst, absf(F.norm(hit.position_m) - radius))
				var longer := Patch.first(start.position_m, start.velocity_mps, "vela", epoch, dt * 1.75)
				shifted += int(hit != longer)
	check("late.spurious", spurious, 0)
	check("late.missed", missed, 0)
	check("late.radius", worst, 0.0, 1e-7)
	check("late.same_root", shifted, 0)


func _initialize() -> void:
	tangencies()
	long_epoch()
	passages()
	escape()
	print("DONE ", count)
	quit(1 if failed else 0)
