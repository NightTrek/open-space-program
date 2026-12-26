extends "res://tests/descent/cases.gd"
## Survey bearings, surface-relative motion and constant-acceleration limits.
const Ground = preload("res://core/descent/ground.gd")
const Brake = preload("res://core/descent/braking.gd")
const BODY := {"radius_m": 300000.0, "rotation_rps": [0.0, 0.0, 0.0]}


func at(p: Array, v: Array, omega := F.ZERO, age := 0.0) -> Dictionary:
	return Ground.sample({"position_m": p, "velocity_mps": v},
		{"radius_m": BODY.radius_m, "rotation_rps": omega}, age)


func _directions() -> void:
	var track := at([0.0, 300100.0, 0.0], [-4.0, -12.0, -3.0])
	check("ground.read", not track.is_empty(), true)
	if not track:
		return
	check("ground.height", track.altitude_m, 100.0)
	check("ground.radial", track.vertical_mps, -12.0)
	check("ground.horizontal", track.horizontal_mps, 5.0)
	check("ground.speed", track.speed_mps, 13.0)
	check("ground.north", track.north_mps, 4.0)
	check("ground.east", track.east_mps, 3.0)
	check("ground.heading", rad_to_deg(track.heading_rad), 36.86989764584402, 1e-12)
	check("ground.zero_latitude", track.lat_rad, 0.0)
	check("ground.zero_longitude", track.lon_rad, 0.0)
	var up_east := at([0.0, 300000.0, 0.0], [0.0, 3.0, -2.0])
	var right := Ground.offset(up_east, Ground.site(-0.2, 0.0))
	var ahead := Ground.offset(up_east, Ground.site(0.0, 0.4))
	check("ground.right_south", right.cross_m, 60000.0, 1e-9)
	check("ground.right_along", right.along_m, 0.0, 1e-9)
	check("ground.along", ahead.along_m, 120000.0, 1e-9)
	check("ground.ahead_cross", ahead.cross_m, 0.0, 1e-9)
	check("ground.east_heading", up_east.heading_rad, PI * 0.5, 1e-15)
	check("ground.reverse", Ground.offset(up_east, Ground.site(0.0, -0.5)).along_m, -150000.0, 1e-9)
	var overhead := Ground.offset(track, Ground.site(0.0, 0.0))
	check("ground.overhead", overhead.distance_m, 0.0)
	check("ground.bearing", overhead.bearing_rad, null)
	var far := Ground.offset(track, Ground.site(0.0, PI))
	check("ground.antipode", far.distance_m, PI * BODY.radius_m, 1e-8)
	check("ground.antipode_bearing", far.bearing_rad, null)
	check("ground.antipode_direction", far.cross_m, null)
	var wrap := at([0.0, -300000.0, 0.0], [0.0, 0.0, 1.0])
	var destination := Ground.site(0.0, -PI + 1e-8)
	check("ground.wrap", Ground.offset(wrap, destination).along_m, 0.003, 1e-9)
	var pole := at([-300000.0, 0.0, 0.0], F.ZERO)
	check("ground.pole", pole.lat_rad, PI * 0.5, 1e-15)
	check("ground.north_default", pole.heading_rad, null)
	check("ground.polar_distance", Ground.offset(pole, Ground.site(0.0, 0.0)).distance_m, PI * 150000.0, 1e-9)


func _motion() -> void:
	var spin := [-0.002, 0.0, 0.0]
	var r := 300500.0
	var fixed := at([0.0, 0.0, -r], [0.0, -0.002*r, 0.0], spin, PI / 0.004)
	check("motion.read", not fixed.is_empty(), true)
	if not fixed:
		return
	check("motion.stationary", fixed.speed_mps, 0.0, 1e-10)
	check("motion.heading", fixed.heading_rad, null)
	check("motion.meridian", fixed.lon_rad, 0.0, 1e-14)
	var west := at([0.0, 0.0, -r], [0.0, -0.002*r + 7.0, -5.0], spin, PI / 0.004)
	check("motion.west", west.east_mps, -7.0, 1e-12)
	check("motion.north", west.north_mps, 0.0, 1e-12)
	check("motion.outward", west.vertical_mps, 5.0, 1e-12)
	check("motion.bearing", west.heading_rad, 1.5 * PI, 1e-14)
	var tilted := [0.0007, 0.0003, -0.002]
	var x := [-4011.0, 347222.0, -4500.0]
	var locked := at(x, F.cross(tilted, x), tilted, 1234567.89)
	check("motion.tilt", locked.speed_mps, 0.0)
	check("motion.unit", F.norm(locked.up), 1.0, 1e-13)
	check("motion.orthogonal", F.dot(locked.forward, locked.right), 0.0, 1e-13)
	check("motion.right_handed", F.dot(F.cross(locked.forward, locked.up), locked.right), 1.0, 1e-13)
	check("motion.invalid_origin", at(F.ZERO, F.ZERO), {})
	check("motion.invalid_velocity", at(x, [NAN, 1.0, 2.0]), {})
	check("motion.invalid_radius", Ground.sample({"position_m": x, "velocity_mps": F.ZERO},
		{"radius_m": 0.0, "rotation_rps": F.ZERO}, 1.0), {})
	check("motion.invalid_lat", Ground.site(PI, 0.0), {})
	check("motion.invalid_lon", Ground.site(0.0, INF), {})
	check("motion.unwrapped", Ground.site(0.0, -7.0 * PI / 4.0).lon_rad, PI / 4.0, 1e-13)


func _braking() -> void:
	# A constant upward thrust equal to 6 m/s² against 2 m/s² gravity
	# stops 20 m/s after 50 m. The final coast boundary is analytically
	# sqrt((20² + 2 g h) × (A-g)/A) in vertical speed.
	var straight := Brake.measure(200.0, -20.0, 0.0, 2.0, 6.0, 100.0)
	check("stop.read", not straight.is_empty(), true)
	if not straight:
		return
	check("stop.level", straight.hover_fraction, 1.0/3.0, 1e-12)
	check("stop.duration", straight.duration_s, 5.0, 1e-12)
	check("stop.drop", straight.height_m, 50.0, 1e-12)
	check("stop.now", straight.required_mps, 30.0, 1e-12)
	check("stop.net", straight.net_margin_m, 150.0, 1e-12)
	check("stop.latest", straight.delay_s, (sqrt(800.0) - 20.0) / 2.0, 1e-11)
	check("stop.need", straight.required_mps2, 3.0, 1e-12)
	check("stop.room", straight.reserve_mps, 70.0, 1e-12)
	var moving := Brake.measure(200.0, -20.0, 15.0, 2.0, 6.0, 10.0)
	var t: float = moving.duration_s
	check("stop.net_vector", sqrt(pow(20.0/t + 2.0, 2.0) + pow(15.0/t, 2.0)), 6.0, 1e-12)
	check("stop.drift", moving.drift_m, 7.5*t, 1e-11)
	check("stop.required_force", moving.required_mps2, sqrt(9.0 + 0.75*0.75), 1e-12)
	check("stop.ground_speed", moving.height_m > straight.height_m, true)
	check("stop.lost", moving.reserve_mps < 0, true)
	check("stop.earlier", moving.delay_s < straight.delay_s, true)
	check("stop.underpowered", Brake.measure(100.0, -10.0, 0.0, 2.0, 1.0, 100.0).delay_s, null)
	check("stop.at_weight", Brake.measure(100.0, -10.0, 0.0, 2.0, 2.0, 100.0).duration_s, null)
	check("stop.unlit", Brake.measure(100.0, -10.0, 0.0, 2.0, 0.0, 0.0).hover_fraction, null)
	var late := Brake.measure(10.0, -20.0, 0.0, 2.0, 6.0, 100.0)
	check("stop.past", late.delay_s, 0.0)
	check("stop.missing", late.net_margin_m, -40.0)
	check("stop.no_field", Brake.measure(100.0, -10.0, 0.0, 0.0, 10.0, 100.0).delay_s, 9.5, 1e-12)
	check("stop.ascending", Brake.measure(100.0, 10.0, 0.0, 2.0, 6.0, 100.0).delay_s, null)
	check("stop.invalid", Brake.measure(NAN, 0.0, 0.0, 2.0, 6.0, 100.0), {})
	check("stop.invalid_side", Brake.measure(50.0, 0.0, -1.0, 2.0, 6.0, 100.0), {})


func _verify_delay() -> void:
	# Propagate to each predicted ignition, then integrate its constant
	# thrust vector back to the surface. Both axes must stop together.
	var cases := [[260.0, 0.0, 13.0, 1.5, 6.0], [400.0, 17.0, 22.0, 0.0, 2.0],
		[50342.0, 89.0, 581.0, 1.49, 42.0], [65.0, 0.01, 0.0, 2.0, 2.001]]
	for i in cases.size():
		var a: Array = cases[i]
		var result := Brake.measure(a[0], -a[1], a[2], a[3], a[4], 1500.0)
		var waited: float = result.delay_s
		var h: float = a[0] - a[1]*waited - 0.5*a[3]*waited*waited
		var d: float = a[1] + a[3]*waited
		var burn_s := 2.0*h/d
		# Keep these two scalars as doubles even on a float32 game build.
		var upward: float = d / burn_s + a[3]
		var backward: float = a[2] / burn_s
		check("limit.%d.free" % i, waited > 0.0 and h > 0.0, true)
		check("limit.%d.magnitude" % i, sqrt(upward*upward + backward*backward), a[4], 1e-10)
		check("limit.%d.stop" % i, -d + (upward-a[3])*burn_s, 0.0, 1e-10)
		check("limit.%d.end" % i, h - d*burn_s + 0.5*(upward-a[3])*burn_s*burn_s, 0.0, 1e-9)


func _initialize() -> void:
	_directions()
	_motion()
	_braking()
	_verify_delay()
	finish()
