extends "res://tests/descent/cases.gd"
## Independently propagate the departure estimate to an actual Keplerian
## surface crossing. No launch latitude, equatorial plane or fixed spin is
## implicit in the target. Measurements are metres of great-circle arc.
const Arc = preload("res://core/descent/arc.gd")
const Ground = preload("res://core/descent/ground.gd")
const Coast = preload("res://core/projection/coast.gd")
const System = preload("res://core/astrodynamics/system.gd")


func _arc(key: String, origin: Dictionary, target: Dictionary, spin: Array, epoch: float) -> void:
	var env := System.environment("skein")
	env.rotation_rps = spin
	var point := {"position_m": F.scale(origin.up, 420000.0), "velocity_mps": [-100.0, 0.0, -554.0]}
	var path := Arc.new()
	check(key + ".prepare", path.prepare(point, env, target, epoch), true)
	var estimate := path.seed()
	check(key + ".ahead", estimate.arrival_s > epoch, true)
	check(key + ".tangent", F.dot(estimate.velocity_mps, origin.up), 0.0, 1e-10)
	var flight := Coast.new()
	var state := {"position_m": point.position_m, "velocity_mps": estimate.velocity_mps,
		"environment": env, "elapsed_s": epoch}
	check(key + ".propagate", flight.read(state), true)
	var t := flight.crossing_time(env.radius_m, false)
	check(key + ".first", t + epoch, estimate.arrival_s, 1e-6)
	var crossing := flight.at(t)
	var reached := Ground.sample(crossing, env, epoch + t)
	var residual := path.miss(reached, epoch + t)
	check(key + ".height", reached.altitude_m, 0.0, 1e-6)
	check(key + ".impact", residual.distance_m, 0.0, 1e-5)
	check(key + ".velocity", F.norm(path.correction(reached, epoch + t)), 0.0, 1e-7)


func _directions() -> void:
	var point := {"position_m": [0.0, 420000.0, 0.0], "velocity_mps": [0.0, 0.0, -565.0]}
	var env := System.environment("skein")
	var path := Arc.new()
	var actual := Ground.site(0.0, 0.0)
	check("arc.bad_lat", path.prepare(point, env, {"lat_rad": PI, "lon_rad": 1.0}, 0.0), false)
	check("arc.no_site", path.prepare(point, env, {}, 0.0), false)
	check("arc.bad_epoch", path.prepare(point, env, actual, NAN), false)
	check("arc.north", path.prepare(point, env, Ground.site(0.01, 0.0), 0.0), true)
	var north := path.miss(actual, 400.0)
	check("arc.north_along", north.along_m, 0.0, 1e-9)
	check("arc.north_cross", north.cross_m, -3000.0, 1e-9)
	check("arc.east", path.prepare(point, env, Ground.site(0.0, 0.02), 0.0), true)
	var east := path.miss(actual, 400.0)
	check("arc.east_along", east.along_m, 6000.0, 1e-9)
	check("arc.east_cross", east.cross_m, 0.0, 1e-9)
	point.velocity_mps = [-565.0, 0.0, 0.0]
	check("arc.polar", path.prepare(point, env, Ground.site(0.0, 0.02), 0.0), true)
	var right := path.miss(actual, 400.0)
	check("arc.polar_along", right.along_m, 0.0, 1e-9)
	check("arc.polar_cross", right.cross_m, 6000.0, 1e-9)


func _initialize() -> void:
	_directions()
	_arc("fixed", Ground.site(0.0, 0.0), Ground.site(0.07, 0.2), F.ZERO, 37.5)
	_arc("spin", Ground.site(0.4, 1.7), Ground.site(0.5, 0.7), [-0.0006, 0.0, 0.0], 9923.75)
	_arc("dateline", Ground.site(0.71, PI-0.13), Ground.site(0.72, -PI+0.12), F.ZERO, 15.375)
	_arc("polar", Ground.site(1.48, 0.5), Ground.site(PI/2, -2.0), [-0.00016, 0.0, 0.0], 440.0)
	_arc("tilt", Ground.site(-0.49, -1.12), Ground.site(0.04, -1.24), [-0.0005, 0.00015, 0.0], 762.375)
	finish()
