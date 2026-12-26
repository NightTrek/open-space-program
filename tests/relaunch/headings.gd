extends "res://tests/relaunch/cases.gd"
## Compass bearings, inclinations and projected surface rotation in local
## gravity frames. The analytic expectations use the launch geometry alone.
const Course = preload("res://core/autopilot/course.gd")
const Ground = preload("res://core/descent/ground.gd")
const System = preload("res://core/astrodynamics/system.gd")


func _state(latitude: float, longitude: float, turns: Array, seconds: float) -> Dictionary:
	var env := System.environment("skein")
	env.rotation_rps = turns
	var place := Ground.site(deg_to_rad(latitude), deg_to_rad(longitude))
	var up := F.rotate(F.spin(F.IDENTITY, turns, seconds), place.up)
	var position := F.scale(up, env.radius_m)
	return {"position_m": position, "velocity_mps": F.cross(turns, position),
		"environment": env, "tick": roundi(seconds*120), "hz": 120}


func _example(id: String, lat: float, lon: float, az: float, inclination: float) -> void:
	var s := _state(lat, lon, F.ZERO, 0.0)
	var course := Course.resolve(s, az)
	check(id+".inclination", course.inclination_deg, inclination, 1e-10)
	check(id+".compass", course.heading_deg, fposmod(az, 360.0), 1e-12)
	check(id+".plane", F.norm(course.normal), 1.0, 1e-13)
	check(id+".horizon", F.dot(s.position_m, course.forward), 0.0, 1e-9)
	check(id+".orthogonal", F.dot(course.normal, course.forward), 0.0, 1e-12)
	var basis := Ground.sample({"position_m": s.position_m, "velocity_mps": course.forward}, s.environment, 0.0)
	check(id+".bearing", wrapf(rad_to_deg(basis.heading_rad)-az, -180.0, 180.0), 0.0, 1e-10)


func _initialize() -> void:
	_example("east", 0.0, 0.0, 90.0, 0.0)
	_example("far", 0.0, 135.0, 90.0, 0.0)
	_example("parallel", 0.0, 141.0, 90.0, 0.0)
	_example("reverse", 0.0, -135.0, -90.0, 180.0)
	_example("north", 35.0, 180.0, 0.0, 90.0)
	_example("south", -35.0, -180.0, 180.0, 90.0)
	_example("prograde", 35.0, 177.0, 450.0, 35.0)
	_example("retrograde", -35.0, -177.0, 270.0, 145.0)
	_example("near_pole", 89.999, -75.0, 90.0, 89.999)
	_example("pole_n", 90.0, 86.0, 45.0, 90.0)
	_example("pole_s", -90.0, 171.0, 270.0, 90.0)
	# A normalized axial component can round below one in a perfectly
	# equatorial plane. The other two components remain exactly zero.
	var parallel := _state(0.0, 0.0, F.ZERO, 0.0)
	parallel.position_m = [0.0, 300051.0, 0.0]
	check("parallel.exact", Course.resolve(parallel, 90.0).inclination_deg, 0.0, 1e-10)
	var spin := [-0.0007, 0.00015, 0.0002]
	var age := 12007.125
	var q := F.spin(F.IDENTITY, spin, age)
	var initial := _state(23.0, -113.0, spin, 0.0)
	var moving := _state(23.0, -113.0, spin, age)
	var plane := Course.resolve(initial, 121.375)
	var rotated := Course.resolve(moving, 121.375)
	check("spin.normal", F.norm(F.add(rotated.normal, F.rotate(q, plane.normal), -1.0)), 0.0, 1e-12)
	check("spin.forward", F.norm(F.add(rotated.forward, F.rotate(q, plane.forward), -1.0)), 0.0, 1e-12)
	check("spin.inherited", rotated.inherited_mps, F.dot(moving.velocity_mps, rotated.forward), 1e-11)
	check("spin.across", rotated.across_mps, F.dot(moving.velocity_mps, rotated.normal), 1e-11)
	check("spin.moving", absf(rotated.across_mps) > 10.0, true)
	for invalid in [null, INF, NAN, "90", true]:
		check("reject." + str(invalid), Course.resolve(initial, invalid), {})
	check("reject.frame", Course.resolve({}, 90.0), {})
	finish()
