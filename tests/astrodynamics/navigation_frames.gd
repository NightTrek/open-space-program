extends "res://tests/astrodynamics/moving_encounter.gd"
## Navigation keys identify the edition as well as a local body. The
## existing ephemeris and a real rollout are independent Vela witnesses.
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
const Origins = preload("res://core/astrodynamics/origins.gd")
const Workshop = preload("res://core/flightline/workshop.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const Survey = preload("res://core/astrodynamics/survey.gd")
const System = Origins.System
const DATE := {"scale": "test seconds", "epoch": "synthetic origin"}
const RADIUS := 32000.0


func rollout() -> void:
	var frames := Frames.vela()
	var workshop := Workshop.new()
	check("frames.context", frames.ok, true)
	check("frames.system", frames.system_id, Origins.HOME.system_id)
	check("frames.version", frames.version is int and frames.version == 1, true)
	check("frames.date", frames.date_origin, {"scale": "simulation", "epoch": "range zero"})
	check("frames.rollout", workshop.rollout(), true)
	check("frames.identity", frames.key("vela"), workshop.line.current().origin)
	check("frames.home", frames.key("vela"), Origins.HOME)
	var craft = workshop.line.active()
	var env: Dictionary = craft.state.environment
	var home := frames.body(Origins.HOME)
	check("frames.mu", home.mu, env.mu)
	check("frames.radius", home.radius_m, env.radius_m)
	check("frames.star", home.parent, frames.root())
	check("frames.root", frames.parent(frames.root()), {})
	check("frames.children", frames.children(frames.root()), [frames.key("orra"), frames.key("vela")])
	check("frames.skein", frames.children(Origins.HOME), [frames.key("skein")])
	check("frames.leaf", frames.children(frames.key("orra")), [])
	check("frames.stationary", frames.track(frames.root()) == null, true)
	var witness := Reference.new(0.0)
	var p: Array = craft.state.position_m
	var v: Array = craft.state.velocity_mps
	for id in System.BODIES:
		var key := frames.key(id)
		var tag := "frames." + str(id)
		check(tag + ".sphere", frames.sphere_m(key) == System.sphere(id), true)
		check(tag + ".interior", frames.inside_m(key), witness.inside_m(System.environment(id)))
		var local_misses := []
		var state_misses := []
		var convert_misses := []
		var track_misses := []
		for epoch in [-14143.7, 0.0, 0.125, 23232323.313472, 9007199254740992.0]:
			if frames.local(key, epoch) != System.local(id, epoch):
				local_misses.append(epoch)
			if key != frames.root():
				var path := frames.track(key)
				var expected := Survey.track(id)
				if not path.valid(expected.bounds.source) or path.sample(epoch, 0.001) != expected.sample(epoch, 0.001):
					track_misses.append(epoch)
			for destination in System.BODIES:
				var target := frames.key(destination)
				if frames.state(key, target, epoch) != System.state(id, epoch, destination):
					state_misses.append([destination, epoch])
				if frames.convert(p, v, key, target, epoch) != System.convert(p, v, id, destination, epoch):
					convert_misses.append([destination, epoch])
		check(tag + ".ephemeris", local_misses, [])
		check(tag + ".states", state_misses, [])
		check(tag + ".points", convert_misses, [])
		check(tag + ".survey", track_misses, [])


func identity() -> void:
	var frames := Frames.vela()
	var home := frames.key("vela")
	# The range reader accepts JSON's integral float representation.
	check("frames.json", frames.has(JSON.parse_string(JSON.stringify(home))), true)
	var masquerade := System.environment("vela")
	check("frames.duplicate_witness", System.primary(masquerade), "vela")
	var changed := home.merged({"version": 2}, true)
	var other := home.merged({"system_id": "foreign"}, true)
	var unknown := home.merged({"body_id": "unknown"}, true)
	var invalid := [null, 1, "vela", {}, masquerade, {"body_id": "vela"}, changed, other, unknown,
		home.merged({"mu": masquerade.mu}), home.merged({"version": true}, true),
		home.merged({"version": 1.5}, true), home.merged({"version": "1"}, true),
		home.merged({"body_id": 1}, true)]
	var accepted := []
	for i in invalid.size():
		var bad: Variant = invalid[i]
		if frames.has(bad) or frames.parent(bad) or frames.children(bad) or frames.body(bad) \
				or frames.local(bad, 0.0) or frames.state(bad, bad, 0.0) or frames.state(home, bad, 0.0) \
				or frames.convert(F.ZERO, F.ZERO, bad, home, 0.0) or frames.bounds(bad) or frames.track(bad) \
				or not is_nan(frames.sphere_m(bad)) or frames.inside_m(bad) != 0.0:
			accepted.append(i)
	check("frames.invalid", accepted, [])
	check("frames.unknown", frames.key("missing"), {})
	check("frames.epoch", frames.state(home, home, INF), {})
	check("frames.offset", frames.state(home, home, 0.0, NAN), {})
	check("frames.overflow", frames.local(home, 1e308, 1e308), {})
	check("frames.bad_position", frames.convert([1, 2], F.ZERO, home, home, 0.0), {})
	check("frames.bad_velocity", frames.convert(F.ZERO, [1.0, NAN, 0.0], home, home, 0.0), {})
	var detached := frames.body(home)
	detached.key.version = 100
	detached.parent.body_id = "unrelated"
	detached.mu = 0.0
	frames.date_origin.epoch = "changed"
	frames.children(home)[0].body_id = "another"
	var track := frames.track(home)
	track.bounds.source_key.body_id = "wrong"
	track.bounds.destination_key.body_id = "changed"
	track.bounds.near_m = 0.0
	check("frames.copy_key", frames.body(home).key, Origins.HOME)
	check("frames.copy_body", frames.body(home).mu, System.BODIES.vela.mu)
	check("frames.copy_parent", frames.body(home).parent, frames.root())
	check("frames.copy_origin", frames.date_origin.epoch, "range zero")
	check("frames.copy_children", frames.children(home)[0], frames.key("skein"))
	check("frames.copy_source", frames.bounds(home).source_key, frames.root())
	check("frames.copy_track", frames.bounds(home).destination_key, Origins.HOME)
	check("frames.copy_bound", frames.track(home).bounds.near_m, System.BODIES.vela.orbit_m)


func definition() -> Dictionary:
	var child := {"parent": "host", "mu": 7.5e9, "radius_m": 8000.0, "sphere_m": RADIUS,
		"local": moon, "split_local": moon_split}
	child.merge(Frames.kepler_bounds(A, E, MU))
	return {"host": {"parent": "", "mu": MU, "radius_m": 1.0e6}, "companion": child}


func malformed() -> void:
	var source := definition()
	var rejected := [
		Frames.create("", 1, DATE, source), Frames.create("x", 0.1, DATE, source),
		Frames.create("x", 1, {"scale": "s"}, source), Frames.create("x", 1, {}, source),
		Frames.create("x", 1, DATE, null), Frames.create("x", 1, DATE, {}),
		Frames.create("x", 1, DATE, {"x": null}), Frames.create("x", 1, DATE, {2: source.host}),
		Frames.create("x", 1, DATE, {"": source.host}), Frames.create("x", 1, DATE, {"companion": source.companion})]
	for change in [{"parent": 42}, {"parent": "unknown"}, {"parent": "companion"}, {"parent": ""},
			{"mu": -1.0}, {"radius_m": INF}, {"sphere_m": 0.0}, {"local": []}, {"split_local": 1},
			{"local": Callable(), "split_local": Callable()}, {"local": moon_split}, {"split_local": moon},
			{"near_m": FAR + 10.0}, {"far_m": NAN}, {"acceleration_mps2": -1}, {"uncertainty_m": INF}]:
		var data := definition()
		data.companion.merge(change, true)
		rejected.append(Frames.create("x", 1, DATE, data))
	var cycle := definition()
	cycle.another = cycle.companion.merged({"parent": "companion"}, true)
	cycle.companion.parent = "another"
	rejected.append(Frames.create("x", 1, DATE, cycle))
	var errors := []
	for i in rejected.size():
		var result: Frames.Context = rejected[i]
		if result.ok or not result.reason or result.root() or result.key("host"):
			errors.append(i)
	check("frames.rejected", errors, [])
	check("frames.no_ellipse", Frames.kepler_bounds(A, 1.0, MU), {})
	check("frames.negative", Frames.kepler_bounds(A, -E, MU), {})
	check("frames.no_gravity", Frames.kepler_bounds(A, E, 0.0), {})
	check("frames.singular", Frames.kepler_bounds(0.0, E, MU), {})
	check("frames.nan", Frames.kepler_bounds(NAN, E, MU), {})
	check("frames.uncertainty", Frames.kepler_bounds(A, E, MU, -1.0), {})


func _initialize() -> void:
	rollout()
	identity()
	malformed()
	print("DONE ", count)
	quit(1 if failed else 0)
