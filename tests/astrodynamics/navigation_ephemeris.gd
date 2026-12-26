extends "res://tests/astrodynamics/navigation_frames.gd"
## Eccentric inclined test orbits are solved in the fixture by eccentric
## anomaly. Different systems can lawfully reuse a name or physical data.


func reverse(epoch: float, dt: float) -> Dictionary:
	var point := moon_split(-epoch, 2.0 * PERI_S - dt)
	point.velocity_mps = F.scale(point.velocity_mps, -1.0)
	return point


func twins() -> Dictionary:
	var data := definition()
	data.twin = data.companion.duplicate()
	data.twin.erase("local")
	data.twin.split_local = reverse
	return data


func moments() -> void:
	var data := twins()
	var date := DATE.duplicate()
	var context := Frames.create("test", 7, date, data)
	date.epoch = "later"
	data.companion.mu = 1.0
	data.companion.far_m = 2.0
	data.twin.split_local = Callable()
	data.clear()
	check("frames.test", context.ok, true)
	check("frames.origin_copy", context.date_origin, DATE)
	var host := context.root()
	var companion := context.key("companion")
	var twin := context.key("twin")
	check("frames.order", context.children(host), [companion, twin])
	check("frames.distinct", companion != twin, true)
	check("frames.same_mu", context.body(companion).mu, context.body(twin).mu)
	check("frames.same_radius", context.body(companion).radius_m, context.body(twin).radius_m)
	var path := context.track(companion)
	var retrograde := context.track(twin)
	check("frames.bounds_near", path.bounds.near_m, NEAR)
	check("frames.bounds_far", path.bounds.far_m, FAR)
	check("frames.bounds_acceleration", path.bounds.acceleration_mps2, MU / NEAR ** 2, 1e-15)
	check("frames.bounds_parent", path.bounds.source_key, host)
	check("frames.bounds_child", path.bounds.destination_key, companion)
	check("frames.bound_to_ellipse", context.inside_m(host), NEAR - RADIUS - path.uncertainty())
	check("frames.peri_shortcut", context.inside_m(host) < A - RADIUS, true)
	check("frames.inside_leaf", context.inside_m(twin), RADIUS - path.uncertainty())
	check("frames.parent_limit", is_inf(context.sphere_m(host)), true)
	check("frames.prograde_valid", path.valid("host"), true)
	check("frames.retrograde_valid", retrograde.valid("host"), true)
	var at := path.sample(PERI_S, 0.0)
	var other := retrograde.sample(PERI_S, 0.0)
	var p: Array = at.position_m
	var v: Array = at.velocity_mps
	check("frames.coincident", other.position_m, p)
	check("frames.opposite", other.velocity_mps, F.scale(v, -1.0))
	check("frames.inclined", absf(p[0]) > 1e6, true)
	check("frames.approach", F.dot(F.cross(p, v), F.cross(other.position_m, other.velocity_mps)) < 0.0, true)
	var jump := context.state(companion, twin, PERI_S)
	check("frames.translation", jump.position_m, F.ZERO)
	check("frames.velocity", jump.velocity_mps, F.scale(v, 2.0))
	var local_p := [0.00005, -0.000125, 0.00043]
	var local_v := [-1.0, 0.25, -0.125]
	var relative := context.convert(local_p, local_v, companion, twin, PERI_S)
	check("frames.fixed_position", relative.position_m, local_p)
	check("frames.changed_velocity", relative.velocity_mps, F.add(local_v, v, 2.0))
	var inertial := context.convert(relative.position_m, relative.velocity_mps, twin, host, PERI_S)
	check("frames.to_parent", inertial.position_m, F.add(local_p, p))
	check("frames.velocity_parent", F.norm(F.add(inertial.velocity_mps, F.add(local_v, v), -1.0)), 0.0, 1e-12)
	var max_energy_error := 0.0
	var max_momentum_error := 0.0
	var max_acceleration := 0.0
	var min_radius := INF
	var max_radius := 0.0
	var period := TAU * sqrt(A ** 3 / MU)
	for direction in [path, retrograde]:
		for i in 64:
			var sample: Dictionary = direction.sample(PERI_S, period * i / 64.0)
			var r := F.norm(sample.position_m)
			min_radius = minf(min_radius, r)
			max_radius = maxf(max_radius, r)
			var energy := F.dot(sample.velocity_mps, sample.velocity_mps) * 0.5 - MU / r
			var h := F.norm(F.cross(sample.position_m, sample.velocity_mps))
			max_energy_error = maxf(max_energy_error, absf(energy + MU / (2.0 * A)))
			max_momentum_error = maxf(max_momentum_error, absf(h / sqrt(MU * A * (1.0 - E * E)) - 1.0))
			max_acceleration = maxf(max_acceleration, MU / (r * r))
	check("frames.conserved_energy", max_energy_error, 0.0, 1e-8)
	check("frames.conserved_momentum", max_momentum_error, 0.0, 2e-15)
	check("frames.near_measured", min_radius, NEAR, 1e-8)
	check("frames.far_measured", max_radius, FAR, 1e-8)
	check("frames.acceleration_measured", max_acceleration, path.bounds.acceleration_mps2, 1e-15)


func fixed(host: String, p: Array, v: Array) -> Dictionary:
	return {"parent": host, "mu": 7.5e9, "radius_m": 8000.0, "sphere_m": RADIUS,
		"local": func(_t: float): return {"position_m": p, "velocity_mps": v}}


func precision() -> void:
	# Two planets with identical remote position and speed and distinct
	# satellites. Summing from a satellite outwards and then subtracting
	# the other planet would remove the satellite baseline from both axes.
	var data := {"root": {"parent": "", "mu": MU, "radius_m": 1.0e6}}
	var remote := [1e21, -1e22, 1e22]
	var drift := [1e12, 1e12, -1e11]
	var first := [2.0 ** -14, -2.0 ** -12, 2.0 ** -18]
	var second := F.scale(first, -1.0)
	data.east = fixed("root", remote, drift)
	data.west = fixed("root", remote, drift)
	data.one = fixed("east", first, second)
	data.two = fixed("west", second, first)
	data.three = fixed("east", second, first)
	var context := Frames.create("remote", 7, DATE, data)
	var one := context.key("one")
	var two := context.key("two")
	var identical := context.state(one, one, 1.0)
	check("frames.same_frame", identical, {"position_m": F.ZERO, "velocity_mps": F.ZERO})
	var same_host := context.state(one, context.key("three"), 1.0)
	check("frames.common_ancestor", same_host.position_m, F.scale(first, 2.0))
	check("frames.common_drift", same_host.velocity_mps, F.scale(second, 2.0))
	var peers := context.state(one, two, 1.0)
	check("frames.parallel_origins", peers.position_m, same_host.position_m)
	check("frames.parallel_motion", peers.velocity_mps, same_host.velocity_mps)
	var point := context.convert(remote, drift, context.root(), one, 1.0)
	check("frames.small_baseline", point.position_m, second)
	check("frames.small_drift", point.velocity_mps, first)
	# If the shared trunk is not sampled, no provider gap above the
	# common ancestor can prevent a measurement between its children.
	data.east.local = func(_t: float): return {}
	var gap_context := Frames.create("remote", 8, DATE, data)
	check("frames.trunk_missing", gap_context.state(gap_context.key("one"), gap_context.root(), 0.0), {})
	check("frames.trunk_skipped", gap_context.state(gap_context.key("one"), gap_context.key("three"), 0.0), same_host)
	var epoch := 9007199254740992.0
	var dt := 0.000125
	check("frames.lost_epoch", epoch + dt, epoch)
	var tilted := Frames.create("inclined", 7, DATE, definition())
	var key := tilted.key("companion")
	var centre := tilted.local(key, epoch)
	var shifted := tilted.state(key, tilted.root(), epoch, dt)
	var displaced := F.add(shifted.position_m, centre.position_m, -1.0)
	check("frames.split_sample", shifted, moon_split(epoch, dt))
	check("frames.split_track", tilted.track(key).sample(epoch, dt), shifted)
	check("frames.split_velocity", F.norm(F.add(displaced, centre.velocity_mps, -dt)), 0.0, 2e-8)
	check("frames.split_resolved", F.norm(displaced) > 0.1, true)
	var physical := Frames.vela()
	var moon_key := physical.key("skein")
	var moved := physical.convert(F.ZERO, F.ZERO, moon_key, Origins.HOME, epoch, dt)
	var start := physical.local(moon_key, epoch)
	check("frames.vela_split", moved, Survey.track("skein").sample(epoch, dt))
	check("frames.vela_displacement", F.norm(F.add(moved.position_m, start.position_m, -1.0)) > 0.1, true)


func orient() -> void:
	var node := [0.0, cos(0.47), -sin(0.47)]
	var northward := [sin(0.73), -sin(0.47) * cos(0.73), -cos(0.47) * cos(0.73)]
	axis = F.add(F.scale(node, cos(0.61)), northward, sin(0.61))
	across = F.add(F.scale(node, -sin(0.61)), northward, cos(0.61))


func _initialize() -> void:
	orient()
	moments()
	precision()
	print("DONE ", count)
	quit(1 if failed else 0)
