extends SceneTree
## The arrival pole is ill-conditioned exactly where the old equatorial
## side selection vanished. Check the physical conic, not just the offset.
const Aim = preload("res://core/astrodynamics/transfer_aim.gd")
const Coast = preload("res://core/projection/coast.gd")
const F = Coast.F
const MU := 1.35e11
const SPHERE := 220000.0
const PERI := 100000.0
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "POLE." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func _initialize() -> void:
	for sign_x in [-1, 1]:
		var speed: float = sign_x * 1000.0
		var point := Aim.offset([speed, 0.0, 0.0], SPHERE, PERI, MU)
		var upper := Aim.offset([speed, 1e-12, 0.0], SPHERE, PERI, MU)
		var lower := Aim.offset([speed, -1e-12, 0.0], SPHERE, PERI, MU)
		var name := "north." if sign_x < 0 else "south."
		check(name + "defined", F.valid(point), true)
		check(name + "stable", F.norm(F.add(upper, lower, -1.0)), 0.0, 1e-6)
		if not point:
			continue
		var orbit := Coast.new()
		var env := {"mu": MU, "radius_m": 50000.0, "density_kg_m3": 0.0, "pressure_pa": 0.0}
		check(name + "sphere", F.norm(point), SPHERE, 1e-8)
		check(name + "direction", point[0] * speed < 0.0, true)
		check(name + "orbit", orbit.read({"environment": env, "position_m": point,
			"velocity_mps": [speed, 0.0, 0.0]}), true)
		check(name + "periapsis", orbit.peri_m + orbit.radius_m, PERI, 1e-7)
	var axis := [0.0, 0.0, -1.0]
	var speed := [0.0, 0.0, 1000.0]
	var p := Aim.offset(speed, SPHERE, PERI, MU, axis)
	check("custom.sphere", F.norm(p), SPHERE, 1e-8)
	var h := F.norm(F.cross(p, speed))
	var expected := PERI * sqrt(F.dot(speed, speed) + 2.0 * MU * (1.0 / PERI - 1.0 / SPHERE))
	check("custom.momentum", h, expected, 1e-7)
	check("no_energy", Aim.offset([1.0, 0.0, 0.0], SPHERE, PERI, MU), [])
	check("stationary", Aim.offset(F.ZERO, SPHERE, PERI, MU), [])
	print("DONE ", count)
	quit(1 if failed else 0)
