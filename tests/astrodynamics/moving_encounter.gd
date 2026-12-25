extends SceneTree
## A deterministic test ephemeris, independent of the catalogue and its
## coastal propagator. The companion follows a tilted eccentric ellipse.
const Encounter = preload("res://core/astrodynamics/encounter.gd")
const Coast = preload("res://core/projection/coast.gd")
const F = Coast.F
const MU := 2.4e13
const A := 8.0e6
const E := 0.36
const PERI_S := 12000.125
const NEAR := A * (1.0 - E)
const FAR := A * (1.0 + E)
var count := 0
var failed := 0
var axis: Array
var across: Array


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "MOVING." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func moon(epoch_s: float) -> Dictionary:
	# Solve eccentric anomaly directly. P and Q span the moon's tilted
	# plane. Its periapsis is clear of both equatorial nodes.
	var n := sqrt(MU / A ** 3)
	return _ellipse(n * fmod(epoch_s - PERI_S, TAU / n), n)


func moon_split(epoch_s: float, offset_s: float) -> Dictionary:
	var n := sqrt(MU / A ** 3)
	var period := TAU / n
	var elapsed := fmod(epoch_s - PERI_S, period) + fmod(offset_s, period)
	return _ellipse(n * fmod(elapsed, period), n)


func _ellipse(mean: float, n: float) -> Dictionary:
	var u := mean
	for i in 12:
		u -= (u - E * sin(u) - mean) / (1.0 - E * cos(u))
	var rate := n / (1.0 - E * cos(u))
	var minor := A * sqrt(1.0 - E ** 2)
	return {"position_m": F.add(F.scale(axis, A * (cos(u) - E)), across, minor * sin(u)),
		"velocity_mps": F.add(F.scale(axis, -rate * A * sin(u)), across, rate * minor * cos(u))}


func bounds(radius: float) -> Dictionary:
	return {"source": "host", "destination": "companion", "sphere_m": radius, "near_m": NEAR,
		"far_m": FAR, "acceleration_mps2": MU / NEAR ** 2, "uncertainty_m": 0.0}


func approach(instant: float, lead: float, d: Array, v: Array) -> Coast:
	var body := moon(instant)
	var env := {"mu": MU, "radius_m": 1.0e6, "density_kg_m3": 0.0, "pressure_pa": 0.0}
	var through := Coast.new()
	assert(through.read({"environment": env, "position_m": F.add(body.position_m, d),
		"velocity_mps": F.add(body.velocity_mps, v)}))
	var earlier := through.at(-lead)
	earlier.environment = env
	var start := Coast.new()
	assert(start.read(earlier))
	return start


func gap(c: Coast, epoch: float, t: float) -> float:
	return F.norm(F.add(c.at(t).position_m, moon(epoch + t).position_m, -1.0))


func flyby(id: String, instant: float, lead: float, span: float, radius: float, velocity: Array) -> void:
	var epoch := instant - lead
	var position := [radius, 0.0, 0.0]
	var c := approach(instant, lead, position, velocity)
	var envelope := bounds(radius)
	check(id + ".start_outside", gap(c, epoch, 0.0) > radius, true)
	check(id + ".end_outside", gap(c, epoch, span) > radius, true)
	var scan := Encounter.scan(c, MU, epoch, 0.0, span, envelope, moon)
	check(id + ".valid", scan.ok, true)
	var hit: Dictionary = scan.event
	check(id + ".destination", hit.get("destination"), "companion")
	if not hit:
		return
	check(id + ".source", hit.source, "host")
	check(id + ".time", hit.time_s, lead, 1e-8)
	check(id + ".epoch", hit.epoch_s, instant, 1e-8)
	check(id + ".radius", F.norm(hit.position_m), radius, 1e-6)
	check(id + ".position", F.norm(F.add(hit.position_m, position, -1.0)), 0.0, 1e-6)
	check(id + ".velocity", F.norm(F.add(hit.velocity_mps, velocity, -1.0)), 0.0, 1e-8)
	check(id + ".inbound", F.dot(hit.position_m, hit.velocity_mps) < 0.0, true)
	var early := Encounter.scan(c, MU, epoch, 0.0, lead - 1e-6, envelope, moon)
	check(id + ".early", early.event, {})
	var exact := Encounter.scan(c, MU, epoch, 0.0, hit.time_s, envelope, moon)
	check(id + ".endpoint", exact.event == hit, true)
	var trimmed := Encounter.scan(c, MU, epoch, lead * 0.73, lead + 1e-6, envelope, moon)
	check(id + ".partial", trimmed.event == hit, true)
	var inside := Encounter.scan(c, MU, epoch, lead + 1e-6, span, envelope, moon)
	check(id + ".already_inside", inside.event.get("time_s"), lead + 1e-6)
	var late := Encounter.scan(c, MU, epoch, span * 0.95, span, envelope, moon)
	check(id + ".after", late.event, {})
	if id == "tick":
		# Rebase on ingress and continue in the new gravity until the
		# actual egress. Both transitions fit inside the original tick.
		var local := Coast.new()
		var env := {"mu": 0.25, "radius_m": 0.1, "density_kg_m3": 0.0, "pressure_pa": 0.0}
		check("tick.local", local.read({"environment": env, "position_m": hit.position_m,
			"velocity_mps": hit.velocity_mps}), true)
		var outbound := local.crossing_time(radius, true)
		check("tick.remainder", outbound > 0.0 and hit.time_s + outbound < span, true)
		var release := local.at(outbound)
		check("tick.exit", F.norm(release.position_m), radius, 1e-6)
		check("tick.direction", F.dot(release.position_m, release.velocity_mps) > 0.0, true)


func tangencies() -> void:
	var instant := PERI_S + 211.7
	var radius := 32000.0
	for label in ["outside", "touch", "inside"]:
		var shift: float = {"outside": 0.0001, "touch": 0.0, "inside": -0.0001}[label]
		var c := approach(instant, 90.0, [radius + shift, 0.0, 0.0], [0.0, 3700.0, 260.0])
		var sweep := Encounter.scan(c, MU, instant - 90.0, 0.0, 180.0, bounds(radius), moon)
		check(label + ".valid", sweep.ok, true)
		check(label + ".event", not sweep.event.is_empty(), shift < 0.0)
		if shift < 0.0 and sweep.event:
			check(label + ".time", sweep.event.time_s < 90.0, true)
			check(label + ".radius", F.norm(sweep.event.position_m), radius, 1e-6)


func validation() -> void:
	var c := approach(PERI_S, 126.0, [32000.0, 0.0, 0.0], [-2200.0, 430.0, 810.0])
	var envelope := bounds(32000.0)
	var bad := envelope.duplicate()
	bad.acceleration_mps2 = -1.0
	check("invalid.acceleration", Encounter.scan(c, MU, PERI_S - 126.0, 0.0, 200.0, bad, moon).ok, false)
	check("invalid.range", Encounter.scan(c, MU, PERI_S, 2.0, 1.0, envelope, moon).ok, false)
	check("invalid.callback", Encounter.scan(c, MU, PERI_S, 0.0, 1.0, envelope, Callable()).ok, false)
	var empty := func(_t): return {}
	check("invalid.sample", Encounter.scan(c, MU, PERI_S, 0.0, 1.0, envelope, empty).ok, false)
	var interrupted := func(t: float): return moon(t) if t != PERI_S - 26.0 else {}
	check("invalid.interior", Encounter.scan(c, MU, PERI_S - 126.0, 0.0, 200.0, envelope, interrupted).ok, false)
	var initial := Encounter.scan(c, MU, PERI_S - 126.0, 0.0, 0.0, envelope, moon)
	check("instant.exterior", initial.event, {})
	var current := Encounter.scan(c, MU, PERI_S - 126.0, 126.1, 126.1, envelope, moon)
	check("instant.interior", current.event.get("time_s"), 126.1)
	check("bounds.apse", F.norm(moon(PERI_S).position_m), NEAR, 1e-7)
	check("bounds.off_plane", absf(moon(PERI_S).position_m[0]) > envelope.sphere_m, true)
	check("bounds.off_radius", absf(NEAR - A) > envelope.sphere_m, true)


func late_grazes() -> void:
	# The normal velocity is orthogonal to the moon's velocity. Put the
	# line of centres along the latter so time roundoff affects range.
	var epoch := 10782000.123
	var dt := 1.0 / 120.0
	var radius := 220000.0
	var normal := F.scale(F.cross(axis, across), 6500.0)
	var spurious := 0
	var missed := 0
	var shifted := 0
	var worst := 0.0
	for i in range(5, 96):
		var instant := epoch + dt * i * 0.01
		var state := moon(instant)
		var along := F.scale(state.velocity_mps, 1.0 / F.norm(state.velocity_mps))
		for depth in [0.0, 0.000001]:
			var p := F.scale(along, radius - depth)
			var path := approach(instant, instant - epoch, p, normal)
			var hit := Encounter.scan(path, MU, epoch, 0.0, dt, bounds(radius), moon, moon_split)
			if not depth:
				spurious += int(not hit.event.is_empty() or not hit.ok)
			elif not hit.event or not hit.ok:
				missed += 1
			else:
				worst = maxf(worst, absf(F.norm(hit.event.position_m) - radius))
				var later := Encounter.scan(path, MU, epoch, 0.0, dt * 1.75, bounds(radius), moon, moon_split)
				shifted += int(later != hit)
	check("late.spurious", spurious, 0)
	check("late.missed", missed, 0)
	check("late.radius", worst, 0.0, 1e-7)
	check("late.same_root", shifted, 0)


func _initialize() -> void:
	var node := [0.0, cos(0.47), -sin(0.47)]
	var northward := [sin(0.73), -sin(0.47) * cos(0.73), -cos(0.47) * cos(0.73)]
	axis = F.add(F.scale(node, cos(0.61)), northward, sin(0.61))
	across = F.add(F.scale(node, -sin(0.61)), northward, cos(0.61))
	flyby("peri", PERI_S, 126.0, 300.0, 32000.0, [-2200.0, 430.0, 810.0])
	flyby("apo", PERI_S + PI * sqrt(A ** 3 / MU), 133.0, 300.0, 32000.0, [-3100.0, -40.0, 150.0])
	flyby("tick", PERI_S - 513.34, 0.002, 1.0 / 120.0, 7.5, [-6300.0, 1300.0, 500.0])
	tangencies()
	validation()
	late_grazes()
	print("DONE ", count)
	quit(1 if failed else 0)
