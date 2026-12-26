extends "res://tests/rigid.gd"
## Analytical, body-fixed launch sites. Compare the physical support plane
## and co-rotating velocity field with independent scalar constructions.
const Contact = preload("res://core/rigid/contact.gd")
const Structure = preload("res://core/rigid/structure.gd")
const DT := 1.0/120.0
const Pad = preload("res://core/rigid/pad.gd")
const Library = preload("res://core/drafting/library.gd")
const Ground = preload("res://core/descent/ground.gd")
const Wire = preload("res://core/storage/wire.gd")
const UP := [0.0, 1.0, 0.0]
const DORSAL := [0.0, 0.0, 1.0]
const RIGHT := [1.0, 0.0, 0.0]
const TILT := [-1.6e-4, 7.0e-5, -8.0e-5]
const EPOCH := 3295.75
const LAT := 0.687
const LON := -1.754
const BEARING := 0.853


func _initialize() -> void:
	_east_quarter()
	_reference_frames()
	_poles()
	_mass_and_rest()
	_runway()
	_compatibility()
	_failure()
	_balanced_footing()
	_lateral_contact()
	_lifting_feet()
	_real_impacts()
	print("DONE ", count)
	quit(1 if failed else 0)


func _vec(label: String, actual: Array, expected: Array, tol := 1e-13) -> void:
	check("pad." + label, Frame.norm(Frame.add(actual, expected, -1.0)), 0.0, tol)


func _east_quarter() -> void:
	var c := Craft.new(Reference)
	var design := {"parts":[part(1, "block")]}
	check("pad.rollout", c.configure_on_surface(design, {}, 0.0, 0.0, PI/2, 0.0), true)
	# At 90° E the local up is -Z and true north is -X.
	_vec("position", c.state.position_m, [0.0, 0.0, -R - 2.0], 1e-8)
	_vec("rocket_up", Frame.rotate(c.state.attitude_q, UP), [0.0, 0.0, -1.0])
	_vec("rocket_aft", Frame.rotate(c.state.attitude_q, DORSAL), [1.0, 0.0, 0.0])


# Independent Rodrigues rotation of an inertial vector.
func _turn(v: Array, epoch: float, omega: Array) -> Array:
	var rate := Frame.norm(omega)
	if rate == 0.0:
		return v
	var n := Frame.scale(omega, 1.0 / rate)
	var angle := rate * epoch
	var out := Frame.add(Frame.scale(v, cos(angle)), Frame.cross(n, v), sin(angle))
	return Frame.add(out, n, Frame.dot(n, v) * (1.0 - cos(angle)))


func _reference_frames() -> void:
	var env := {"rotation_rps":TILT}
	var base := Pad.frame({}, 0.0, 0.0, 0.0)
	check("pad.default_north", base.north, [-1.0, 0.0, 0.0])
	check("pad.default_east", base.forward, [0.0, 0.0, -1.0])
	check("pad.default_right", base.right, RIGHT)
	for row in [["north", LAT, LON, 0.0, EPOCH], ["south", -LAT, -LON, PI, -EPOCH],
			["west", 0.0, -PI, -PI/2, EPOCH], ["runway", LAT, LON, BEARING, EPOCH],
			["winding", LAT, LON + 7*TAU, BEARING - 13*TAU, EPOCH]]:
		var label: String = row[0] + "."
		var lat: float = row[1]
		var lon: float = row[2]
		var az: float = row[3]
		var epoch: float = row[4]
		var axes := Pad.frame(env, epoch, lat, lon, az)
		var up := _turn([-sin(lat), cos(lat)*cos(lon), -cos(lat)*sin(lon)], epoch, TILT)
		var east := _turn([0.0, -sin(lon), -cos(lon)], epoch, TILT)
		var north := _turn([-cos(lat), -sin(lat)*cos(lon), sin(lat)*sin(lon)], epoch, TILT)
		var heading := Frame.add(Frame.scale(north, cos(az)), east, sin(az))
		_vec(label + "up", axes.up, up)
		_vec(label + "east", axes.east, east)
		_vec(label + "north", axes.north, north)
		_vec(label + "heading", axes.forward, heading)
		_vec(label + "right", axes.right, Frame.cross(heading, up))
		_vec(label + "handed", Frame.cross(axes.right, axes.forward), axes.up)
		_vec(label + "vertical", Frame.rotate(axes.vertical_q, UP), up)
		_vec(label + "vertical_aft", Frame.rotate(axes.vertical_q, DORSAL), Frame.scale(heading, -1.0))
		_vec(label + "horizontal", Frame.rotate(axes.horizontal_q, UP), heading)
		_vec(label + "wing", Frame.rotate(axes.horizontal_q, RIGHT), axes.right)


func _poles() -> void:
	var c := Craft.new(Reference)
	var design := {"bay":"horizontal", "parts":[part(1, "block")]}
	var env := {"rotation_rps":[-1.6e-4, 0.0, 0.0], "pressure_pa":0.0, "density_kg_m3":0.0}
	for pole in [-1, 1]:
		var tag := "pole%d." % pole
		var lat: float = pole * PI / 2.0
		var meridian := Pad.frame(env, EPOCH, lat, 0.0, 0.0)
		check("pad." + tag + "meridian", Pad.frame(env, EPOCH, lat, LON, 0.0), meridian)
		_vec(tag + "north", meridian.north, _turn([0.0, -pole, 0.0], EPOCH, env.rotation_rps))
		check("pad." + tag + "launch", c.configure_on_surface(design, env, EPOCH, lat, LON, 0.0), true)
		var s := c.state
		check("pad." + tag + "radius", s.position_m, [-pole * (R + 3.0), 0.0, 0.0])
		check("pad." + tag + "speed", s.velocity_mps, Frame.ZERO)
		_vec(tag + "rates", Frame.rotate(s.attitude_q, s.angular_rps), env.rotation_rps)
		check("pad." + tag + "ground_meridian", Ground.sample(s, s.environment, EPOCH).lon_rad, 0.0)
		check("pad." + tag + "vacuum", s.density_kg_m3, 0.0)
		# A tilted rotation axis moves the coordinate poles themselves.
		env.rotation_rps = TILT
		check("pad." + tag + "tilted", c.configure_on_surface(design, env, EPOCH, lat, LON), true)
		var p := _turn([-pole * (R + 3.0), 0.0, 0.0], EPOCH, TILT)
		_vec(tag + "tilted_position", c.state.position_m, p, 2e-9)
		_vec(tag + "tilted_velocity", c.state.velocity_mps, Frame.cross(TILT, p), 1e-12)
		check("pad." + tag + "tilted_ground", Ground.sample(c.state, c.state.environment, EPOCH).lon_rad, 0.0)
		# A metre from either pole, the supplied longitude remains meaningful.
		var nearby: float = lat - pole / R
		check("pad." + tag + "near", c.configure_on_surface(design, env, EPOCH, nearby, LON), true)
		var sampled := Ground.sample(c.state, c.state.environment, EPOCH)
		check("pad." + tag + "near_lon", sampled.lon_rad, LON, 2e-9)
		check("pad." + tag + "near_lat", sampled.lat_rad, nearby, 1e-14)
		env.rotation_rps = [-1.6e-4, 0.0, 0.0]


func _mass_and_rest() -> void:
	var c := Craft.new(Reference)
	for bay in ["horizontal", "vertical"]:
		for fill in [0.0, 1.0]:
			# A wet tank on one shoulder shifts the centre on all three axes.
			# The original 2 × 4 × 6 m block still defines the support plane.
			var tag := "%s%d." % [bay, int(fill)]
			var design := {"bay":bay, "parts":[part(1, "block"),
				part(2, "tank", Vector3(0.75, 2.5, 2.25), 1, 0, fill)]}
			var env := {"rotation_rps":TILT, "radius_m":300000.0, "mu":1.35e11,
				"density_kg_m3":0.0, "pressure_pa":0.0}
			var share: float = (100.0 + 12.0 * fill) / (200.0 + 12.0 * fill)
			var height := 2.0 + 2.5 * share if bay == "vertical" else 3.0 + 2.25 * share
			check("pad." + tag + "launch", c.configure_on_surface(design, env, EPOCH, LAT, LON, BEARING), true)
			_vec(tag + "com", c.state.com_m, Frame.scale([0.75, 2.5, 2.25], share))
			_rest(tag + "initial.", c, EPOCH, height)
			check("pad." + tag + "secured", c.command("secure"), true)
			check("pad." + tag + "linear", c.state.anchor.impulse_ns, Frame.ZERO)
			check("pad." + tag + "angular", c.state.anchor.angular_nms, Frame.ZERO)
			check("pad." + tag + "partial", c.advance(0.003125), true)
			var saved: Dictionary = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(c.snapshot()))))
			var replay := Craft.new(Reference)
			check("pad." + tag + "restore", replay.restore(saved), true)
			check("pad." + tag + "resumed", replay.advance(184.0), true)
			check("pad." + tag + "direct", c.advance(184.0), true)
			check("pad." + tag + "replay", replay.snapshot() == c.snapshot(), true)
			_rest(tag + "held.", replay, EPOCH + 184.0, height)
			var support := replay.support_reaction()
			var s := replay.state
			var r := Frame.norm(s.position_m)
			var weight := Frame.scale(s.position_m, -s.mass_kg * env.mu / (r * r * r))
			_vec(tag + "reaction", Frame.add(weight, support.force_n),
				Frame.scale(Frame.cross(TILT, s.velocity_mps), s.mass_kg), 1e-10)


func _rest(tag: String, c: Craft, epoch: float, height: float) -> void:
	var s := c.state
	var ground := Ground.sample(s, s.environment, epoch)
	check("pad." + tag + "lat", ground.lat_rad, LAT, 1e-13)
	check("pad." + tag + "lon", ground.lon_rad, LON, 1e-13)
	check("pad." + tag + "rest", ground.speed_mps, 0.0)
	check("pad." + tag + "height", ground.altitude_m, height, 3e-7)
	check("pad." + tag + "air", s.airspeed_mps, 0.0)
	var up := Frame.scale(s.position_m, 1.0 / Frame.norm(s.position_m))
	var local_up := Frame.vector(Frame.rotate(Frame.conjugate(s.attitude_q), up))
	check("pad." + tag + "gap", ground.altitude_m + c.clearance(local_up), 0.0, 5e-9)
	var forward := UP if s.bay == "horizontal" else [0.0, 0.0, -1.0]
	var nose := _turn(Frame.rotate(s.attitude_q, forward), -epoch, TILT)
	check("pad." + tag + "bearing", atan2(Frame.dot(nose, ground.east), Frame.dot(nose, ground.north)),
		BEARING, 1e-13)
	_vec(tag + "omega", Frame.rotate(s.attitude_q, s.angular_rps), TILT)
	# The outboard tip shares the local surface velocity, not just the COM.
	var arm := Frame.rotate(s.attitude_q, Frame.add([1.0, -2.0, -3.0], s.com_m, -1.0))
	var tip := Frame.add(s.position_m, arm)
	var omega := Frame.rotate(s.attitude_q, s.angular_rps)
	var tip_velocity := Frame.add(s.velocity_mps, Frame.cross(omega, arm))
	_vec(tag + "tip", tip_velocity, Frame.cross(TILT, tip), 2e-12)


func _runway() -> void:
	var book := Library.new()
	book.example("swift")
	var design := book.bench.resolved()
	var c := Craft.new()
	check("pad.swift.launch", c.configure_on_surface(design, {"rotation_rps":TILT},
		EPOCH, LAT, LON, BEARING), true)
	var height := -INF
	for piece in design.parts:
		var gear: Dictionary = Catalog.get_part(piece.part_id).gear
		if gear:
			var foot: Vector3 = piece.transform * gear.point_m
			height = maxf(height, c.state.com_m[2] - foot.z)
	_rest("swift.", c, EPOCH, height)
	check("pad.swift.runway", c.state.phase, "runway")
	check("pad.swift.initial_step", c.advance(1.0/120.0), true)
	check("pad.swift.loading", c.state.ground_n > 0.0, true)
	check("pad.swift.settle", c.advance_to_tick(120), true)
	check("pad.swift.wheels", c.state.contact_count, 3)
	check("pad.swift.stable", Ground.sample(c.state, c.state.environment, EPOCH+1.0).speed_mps < 0.01, true)
	check("pad.swift.damped", c.state.ground_n / c.state.mass_kg, MU/(R*R), 0.1)
	var wind := {"rotation_rps":TILT, "wind_mps":[-5.0, 3.0, 4.0]}
	check("pad.swift.wind", c.configure_on_surface(design, wind, EPOCH, LAT, LON, BEARING), true)
	check("pad.swift.crosswind", c.state.airspeed_mps, sqrt(50.0), 1e-12)
	check("pad.swift.deck", Ground.sample(c.state, c.state.environment, EPOCH).speed_mps, 0.0)


func _compatibility() -> void:
	var book := Library.new()
	for kind in ["spire", "swift"]:
		book.example(kind)
		var d := book.bench.resolved()
		var env := {"rotation_rps":TILT}
		var legacy := Craft.new()
		var c := Craft.new()
		check("pad." + kind + ".standard", legacy.configure(d, {"environment":env}), true)
		check("pad." + kind + ".origin", c.configure_on_surface(d, env, 0.0), true)
		check("pad." + kind + ".old_zero", c.snapshot() == legacy.snapshot(), true)
		var expected := legacy.snapshot()
		var q := Frame.spin(Frame.IDENTITY, TILT, EPOCH)
		expected.position_m = Frame.rotate(q, expected.position_m)
		expected.attitude_q = Frame.spin(expected.attitude_q, expected.angular_rps, EPOCH)
		expected.velocity_mps = Frame.cross(TILT, expected.position_m)
		expected.angular_rps = Frame.rotate(Frame.conjugate(expected.attitude_q), TILT)
		check("pad." + kind + ".epoch", c.configure_on_surface(d, env, EPOCH, 0.0, 0.0), true)
		check("pad." + kind + ".old_epoch", c.snapshot() == expected, true)
		var pose := {"position_m":[-3e5, 1.79e6, -6.0], "velocity_mps":[5.0, 2.0, -16.0],
			"angular_rps":[0.03, -0.02, 0.0], "attitude_q":[0.0, 1.0, 0.0, 0.0]}
		check("pad." + kind + ".custom", c.configure(d, pose), true)
		for key in pose:
			check("pad." + kind + "." + key, c.state[key], pose[key])


func _failure() -> void:
	var c := Craft.new(Reference)
	var d := {"parts":[part(1, "block")]}
	assert(c.configure_on_surface(d, {}, EPOCH, LAT, LON))
	var before := c.snapshot()
	for item in [["latitude", {}, EPOCH, PI, LON, BEARING], ["south", {}, EPOCH, -PI, 0.0, 0.0],
			["pole", {}, EPOCH, NAN, 0.0, BEARING], ["longitude", {}, EPOCH, LAT, INF, BEARING],
			["azimuth", {}, EPOCH, LAT, LON, NAN], ["epoch", {}, -INF, LAT, LON, BEARING],
			["surface", {"surface":false}, EPOCH, LAT, LON, BEARING],
			["radius", {"radius_m":-1.0}, EPOCH, LAT, LON, BEARING],
			["overflow", {"rotation_rps":[0.0, 7.0, 0.0]}, 1e308, LAT, LON, BEARING]]:
		var label: String = "pad.invalid." + item[0]
		check(label + ".frame", Pad.frame(item[1], item[2], item[3], item[4], item[5]).is_empty(), true)
		check(label + ".result", c.configure_on_surface(d, item[1], item[2], item[3], item[4], item[5]), false)
		check(label + ".reason", c.reason.is_empty(), false)
		check(label + ".atomic", c.snapshot() == before, true)


# A physically axial load at a non-cardinal site acquires tiny transverse
# components when rotated to and from the world frame. Contact ordering
# must not inject a measurable turn, even on a tall, narrow stack.
func _balanced_footing() -> void:
	var c := Craft.new()
	var book := Library.new()
	var d := book.bench.resolved()
	for row in [["mid", LAT, LON], ["polar", PI/2, 0.0]]:
		var label: String = "pad.support." + row[0] + "."
		check(label + "stack", c.configure_on_surface(d, {}, EPOCH, row[1], row[2], BEARING), true)
		var p: Array = c.state.position_m.duplicate()
		check(label + "first", c.advance_to_tick(1), true)
		check(label + "loading", c.state.ground_n > 0.0, true)
		check(label + "slip", c.state.speed_mps, 0.0, 5e-9)
		check(label + "turn", Frame.norm(c.state.angular_rps), 0.0, 1e-13)
		check(label + "second", c.advance_to_tick(120), true)
		check(label + "creep", Frame.norm(Frame.add(c.state.position_m, p, -1.0)), 0.0, 2e-8)
		check(label + "drift", Frame.norm(c.state.angular_rps), 0.0, 1e-12)

	# Actual non-equatorial spin demands a lateral reaction. Over the first
	# second, a symmetric base stays loaded without a tie-down command.
	var field := {"rotation_rps":[-1.6e-4, 7.0e-6, -8.0e-6]}
	check("pad.support.tilt", c.configure_on_surface(d, field, EPOCH, LAT, LON, BEARING), true)
	check("pad.support.age", c.advance_to_tick(120), true)
	var s := c.state
	var ground := Ground.sample(s, s.environment, EPOCH + 1.0)
	check("pad.support.free", s.secured, false)
	check("pad.support.relative", ground.speed_mps < 1e-4, true)
	check("pad.support.latitude", ground.lat_rad, LAT, 2e-10)
	check("pad.support.longitude", ground.lon_rad, LON, 2e-10)
	var r := Frame.norm(s.position_m)
	var expected: float = s.mass_kg * (MU / (r * r) - Frame.dot(s.velocity_mps, s.velocity_mps) / r)
	check("pad.support.weight", s.ground_n / expected, 1.0, 1e-5)


func _lateral_contact() -> void:
	var c := Craft.new(Reference)
	var block := {"parts":[part(1, "block")]}
	for side in [-1, 1]:
		var tag := "pad.small%d." % side
		var lateral: float = side * 1e-14
		check(tag + "pose", c.configure_on_surface(block, {}, 0.0), true)
		c.state.velocity_mps = [lateral, -0.125, 0.0]
		var trace := Structure.begin(c._rows)
		Contact.solve(c.state, c._rows, c._mass, DT, c._reach, trace)
		var impulse: Vector3 = trace[1].impulse
		check(tag + "reaction", impulse.x * side < 0.0, true)
		check(tag + "normal", impulse.y, 12.5, 1e-6)
		check(tag + "slip", absf(c.state.velocity_mps[0]) < absf(lateral), true)
		check(tag + "transverse", absf(c.state.velocity_mps[2]) < absf(lateral), true)
		check(tag + "balance", impulse.x, 100.0 * (c.state.velocity_mps[0] - lateral), 1e-17)
	# Tilt the entire experiment and impose a measured translation and
	# spin. Compare changes in inertial 6D momentum to the contact ledger.
	assert(c.configure_on_surface(block, {}, 0.0, LAT, LON, BEARING))
	var s := c.state
	var q: Array = s.attitude_q.duplicate()
	var v := Frame.rotate(q, [0.27, -0.125, -0.19])
	var w := [0.04, -0.037, 0.019]
	s.position_m = Frame.scale(s.position_m, 1.0 - 1e-12)
	s.velocity_mps = v
	s.angular_rps = w
	var trace := Structure.begin(c._rows)
	Contact.solve(s, c._rows, c._mass, DT, c._reach, trace)
	check("pad.oblique.impulse", trace[1].impulse.length() > 0.0, true)
	check("pad.oblique.attitude", s.attitude_q, q)
	var linear := Frame.scale(Frame.add(s.velocity_mps, v, -1.0), s.mass_kg)
	var angular := Frame.apply(s.inertia_kg_m2, Frame.add(s.angular_rps, w, -1.0))
	_vec("oblique.linear", linear, Frame.rotate(q, Frame.array(trace[1].impulse)), 1e-5)
	_vec("oblique.angular", Frame.rotate(q, angular), Frame.rotate(q, Frame.array(trace[1].moment * DT)), 2e-5)
	check("pad.oblique.friction", Frame.dot(linear, v) < 0.0, true)
	check("pad.oblique.torque", Frame.norm(angular) > 0.0, true)


func _energy(s: Dictionary) -> float:
	var translation: float = s.mass_kg * Frame.dot(s.velocity_mps, s.velocity_mps)
	var spin := Frame.dot(s.angular_rps, Frame.apply(s.inertia_kg_m2, s.angular_rps))
	return 0.5 * (translation + spin)


func _impact(c: Craft) -> Dictionary:
	var trace := Structure.begin(c._rows)
	Contact.solve(c.state, c._rows, c._mass, DT, c._reach, trace)
	return trace


func _lifting_feet() -> void:
	var c := Craft.new(Reference)
	var design := {"parts":[part(1, "block"),
		part(2, "rack", Vector3(-2, -2.5, 0)), part(3, "rack", Vector3(2, -2.5, 0))]}
	for side in [-1, 1]:
		var tag := "pad.lift%d." % side
		assert(c.configure_on_surface(design, {}, 0.0))
		var s := c.state
		s.velocity_mps = [0.0, -0.5, 0.0]
		s.angular_rps = [0.0, 0.0, side * 0.5]
		var energy := _energy(s)
		var trace := _impact(c)
		var rising := 3 if side > 0 else 2
		check(tag + "loose", trace[rising].impulse, Vector3.ZERO)
		check(tag + "loaded", trace[5 - rising].impulse.y > 0.0, true)
		check(tag + "kinetic", _energy(s) < energy, true)
		check(tag + "unilateral", s.ground_n > 0.0, true)
	assert(c.configure_on_surface(design, {}, 0.0))
	var s := c.state
	s.velocity_mps = [0.38, 0.5, -0.2]
	s.angular_rps = [0.0, 0.01, 0.08]
	var before := c.snapshot()
	_impact(c)
	check("pad.lift.departing", c.snapshot() == before, true)


func _real_impacts() -> void:
	var book := Library.new()
	for scenario in ["topple", "support", "gear"]:
		var gear: bool = scenario == "gear"
		book.example("swift" if gear else "spire")
		var d := book.bench.resolved()
		var v := [0.81, 30.0, -2.75] if gear else [0.81, -2.75, 0.36]
		var w := [0.034, -0.012, -0.087]
		if scenario == "support":
			v = [0.08, -2.75, 0.04]
			w = [0.001, -0.002, -0.003]
		var after := 0.0
		for i in 2:
			var tag := "pad.%s%d." % [scenario, i]
			var c := Craft.new()
			assert(c.configure_on_surface(d, {}, 0.0, LAT*i, LON*i, BEARING if i else PI/2))
			var s := c.state
			var q: Array = s.attitude_q
			# Put all feet a few micrometres through the plane to remove
			# sensitivity to the sign of a last-bit initial gap.
			s.position_m = Frame.scale(s.position_m, 1.0 - 1e-12)
			var velocity := Frame.rotate(q, v)
			s.velocity_mps = velocity
			s.angular_rps = w
			var before := _energy(s)
			var trace := _impact(c)
			check(tag + "energy", _energy(s) < before, true)
			check(tag + "compressive", s.ground_n > 0.0, true)
			if i:
				check(tag + "frame", _energy(s), after, 1e-6)
			elif gear:
				check(tag + "original", _energy(s), 960136.03091641, 0.1)
			elif scenario == "topple":
				check(tag + "original", _energy(s), 4115.62024978, 0.01)
			if scenario == "support":
				check(tag + "full_base", s.contact_count, 4)
				check(tag + "residual", _energy(s) < 0.001 * before, true)
			after = _energy(s)
			var impulse := Vector3.ZERO
			var moment := Vector3.ZERO
			var com := Frame.vector(s.com_m)
			for id in trace:
				var entry: Dictionary = trace[id]
				impulse += entry.impulse
				moment += entry.moment * DT + (c._rows[id].p - com).cross(entry.impulse)
			# The per-part trace uses local single-precision vectors.
			var dp := Frame.scale(Frame.add(s.velocity_mps, velocity, -1.0), s.mass_kg)
			var dl := Frame.apply(s.inertia_kg_m2, Frame.add(s.angular_rps, w, -1.0))
			_vec(tag.trim_prefix("pad.") + "linear", dp, Frame.rotate(q, Frame.array(impulse)), 0.01)
			_vec(tag.trim_prefix("pad.") + "angular", Frame.rotate(q, dl), Frame.rotate(q, Frame.array(moment)), 0.04)
