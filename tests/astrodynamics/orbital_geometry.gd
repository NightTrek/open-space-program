extends SceneTree
## Construct independent states from classical elements, and integrate one
## oblique arc by RK4. Test angular conventions and singular cases separately.
const Elements = preload("res://core/astrodynamics/elements.gd")
const Coast = preload("res://core/projection/coast.gd")
const F = preload("res://core/rigid/frame.gd")
const MU := 2.4e13
const NORTH := [-1.0, 0.0, 0.0]
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "GEOMETRY." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func orbit(e: float, inclination_deg: float, angle_deg: float) -> Dictionary:
	var i := deg_to_rad(inclination_deg)
	var longitude := deg_to_rad(62.0)
	var theta := deg_to_rad(angle_deg)
	var omega := deg_to_rad(132.0)
	var node := [0.0, cos(longitude), -sin(longitude)]
	var across := [-sin(i), -cos(i) * sin(longitude), -cos(i) * cos(longitude)]
	var x := F.add(F.scale(node, cos(omega)), across, sin(omega))
	var y := F.add(F.scale(node, -sin(omega)), across, cos(omega))
	var latus := 1920000.0 * (1.0 + e)
	var r := latus / (1.0 + e * cos(theta))
	return {"position_m": F.scale(F.add(F.scale(x, cos(theta)), y, sin(theta)), r),
		"velocity_mps": F.scale(F.add(F.scale(x, -sin(theta)), y, e + cos(theta)), sqrt(MU / latus)),
		"environment": {}, "elapsed_s": 260.0}


func classical() -> void:
	for i in 4:
		var e: float = [0.21, 0.91, 1.0, 1.4][i]
		var prefix := "orbit%d." % i
		var initial := orbit(e, 118, 37)
		var data := Elements.read(initial)
		var p := 1920000.0 * (1.0 + e)
		check(prefix + "peri", data.peri_m, 320000.0, 1e-7)
		check(prefix + "latitude", data.inclination_deg, 118.0, 1e-11)
		check(prefix + "raan", data.raan_deg, 62.0, 1e-11)
		check(prefix + "argument", data.argument_deg, 132.0, 1e-11)
		check(prefix + "true", data.true_anomaly_deg, 37.0, 1e-11)
		check(prefix + "latus", data.semilatus_m, p, 1e-7)
		check(prefix + "e", data.eccentricity, e, 1e-13)
		check(prefix + "h", F.norm(data.momentum_m2ps), sqrt(p * MU), 1e-4)
		check(prefix + "energy", data.energy_m2ps2, -MU * (1.0 - e) / 3840000.0, 1e-7)
		if e == 1.0:
			check(prefix + "axis", data.axis_m, null)
		else:
			check(prefix + "axis", data.axis_m, 1920000.0 / (1.0 - e), 1e-5)
		if e >= 1.0:
			check(prefix + "open", data.period_s, null)
			check(prefix + "escape", data.excess_mps, sqrt(MU * (e - 1.0) / 1920000.0), 1e-7)
		else:
			var E := 2.0 * atan(sqrt((1.0 - e) / (1.0 + e)) * tan(deg_to_rad(37.0) * 0.5))
			check(prefix + "mean", data.mean_anomaly_deg, rad_to_deg(E - e * sin(E)), 1e-10)


func singular() -> void:
	var circular := Elements.read(orbit(0.0, 0.0, -126.0))
	check("circular.argument", circular.argument_deg, null)
	check("circular.true", circular.true_anomaly_deg, null)
	check("circular.raan", circular.raan_deg, null)
	check("circular.longitude", circular.longitude_deg, 68.0, 1e-10)
	check("retrograde.raan", Elements.read(orbit(0.5, 180.0, 0.0)).raan_deg, null)
	var s := orbit(0.2, 0, 37)
	s.velocity_mps = F.ZERO
	var fall := Elements.read(s)
	check("fall.tilt", fall.inclination_deg, null)
	check("fall.period", fall.period_s, null)
	check("fall.true", fall.true_anomaly_deg, null)
	s.environment = {"mu": 0.0}
	check("linear", Elements.read(s).energy_m2ps2, null)
	check("invalid", Elements.read({}), {})


func nodes() -> void:
	var c := Coast.new()
	c.read(orbit(0.25, 27, -12))
	var pair := Elements.nodes(c, NORTH)
	check("nodes.relative", pair.inclination_deg, 27.0, 1e-11)
	check("nodes.ascending", pair.ascending.velocity_mps[0] < 0.0, true)
	check("nodes.descending", pair.descending.velocity_mps[0] > 0.0, true)
	check("nodes.north", pair.ascending.position_m[0], 0.0, 1e-7)
	check("nodes.south", pair.descending.position_m[0], 0.0, 1e-7)
	check("nodes.order", pair.ascending.time_s > pair.descending.time_s, true)
	check("nodes.epoch", pair.descending.time_s > 0 and pair.ascending.time_s < c.period_s, true)
	var opposite := Elements.nodes(c, F.scale(c.normal, -1.0))
	check("nodes.opposite", opposite.inclination_deg, 180.0, 1e-11)
	check("nodes.coplanar", opposite.ascending, {})
	check("nodes.bad_reference", Elements.nodes(c, F.ZERO), {})
	c.read(orbit(0.0, 90, 48))
	check("nodes.now", Elements.nodes(c, NORTH).descending.time_s, 0.0, 1e-10)
	c.read(orbit(1.0, 22.0, 0))
	var outbound := Elements.nodes(c, NORTH)
	check("nodes.open.ascending", outbound.ascending, {})
	check("nodes.open.descending", outbound.descending.time_s > 0.0, true)
	c.read(orbit(2.0, 19.0, 81.0))
	check("nodes.beyond_asymptote", Elements.nodes(c, NORTH).ascending, {})


func acceleration(p: Array) -> Array:
	return F.scale(p, -MU / pow(F.norm(p), 3.0))


func oblique_reference() -> void:
	var s := orbit(0.31, 123, 302)
	var c := Coast.new()
	c.read(s)
	var el := Elements.read(s)
	var p: Array = s.position_m
	var v: Array = s.velocity_mps
	var dt := 0.5
	var worst := [0.0, 0.0, 0.0, 0.0]
	for step in range(1, 12001):
		var a1 := acceleration(p)
		var v2 := F.add(v, a1, 0.5 * dt)
		var a2 := acceleration(F.add(p, v, 0.5 * dt))
		var v3 := F.add(v, a2, 0.5 * dt)
		var a3 := acceleration(F.add(p, v2, 0.5 * dt))
		var v4 := F.add(v, a3, dt)
		var a4 := acceleration(F.add(p, v3, dt))
		p = F.add(p, F.add(F.add(v, v4), F.add(v2, v3), 2.0), dt / 6.0)
		v = F.add(v, F.add(F.add(a1, a4), F.add(a2, a3), 2.0), dt / 6.0)
		if step % 100 == 0:
			var row := c.at(step * dt)
			worst[0] = maxf(worst[0], F.norm(F.add(p, row.position_m, -1.0)))
			worst[1] = maxf(worst[1], F.norm(F.add(v, row.velocity_mps, -1.0)))
			var h := F.cross(row.position_m, row.velocity_mps)
			worst[2] = maxf(worst[2], F.norm(F.add(h, el.momentum_m2ps, -1.0)))
			var e := 0.5 * F.dot(row.velocity_mps, row.velocity_mps) - MU / F.norm(row.position_m)
			worst[3] = maxf(worst[3], absf(e - el.energy_m2ps2))
	check("rk4.position", worst[0], 0.0, 1e-4)
	check("rk4.velocity", worst[1], 0.0, 1e-7)
	check("rk4.momentum", worst[2], 0.0, 3e-5)
	check("rk4.energy", worst[3], 0.0, 1e-7)


func _initialize() -> void:
	classical()
	singular()
	nodes()
	oblique_reference()
	print("DONE ", count)
	quit(1 if failed else 0)
