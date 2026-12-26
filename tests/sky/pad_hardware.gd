extends "res://tests/sky.gd"
## Verify the production viewport against launches from the physical workshop.
const Workshop = preload("res://core/flightline/workshop.gd")
const Ground = preload("res://core/aeronautics/runway.gd")
const Strip = preload("res://client/sky/strip.gd")
const SITE := {"lat_rad":-0.41, "lon_rad":-0.58, "azimuth_rad":1.19}
const EPOCH := 2198.125
const SEGMENTS := [Vector2(0, 4.65), Vector2(2.15, 2.32), Vector2(2.15, -2.32),
	Vector2(0, -4.65), Vector2(-2.15, -2.32), Vector2(-2.15, 2.32), Vector2.ZERO]


func follow(shop: Workshop) -> void:
	var line := shop.line
	view.present(line.active(), line.pieces(), line.current())


func support(id: String, craft: Craft) -> void:
	check(id + ".visible", view.site.visible, true)
	check(id + ".beneath", view.site.position.distance_to(Vector3.DOWN * craft.state.altitude_m) < 0.00001, true)
	check(id + ".level", view.site.basis.y.dot(Vector3.UP) > 0.99999, true)
	check(id + ".hand", absf(view.site.basis.determinant() - 1.0) < 0.00001, true)
	check(id + ".camera", view.camera.transform.is_finite() and framing(), true)


## A launch a fraction of a tick out of step still sees the same cloud field.
## Read the material actually attached to the production flight camera.
func _weather(shop: Workshop, tag: String, expected: float) -> void:
	var before := shop.snapshot()
	follow(shop)
	var sky: ShaderMaterial = view.camera.environment.sky.sky_material
	check("weather." + tag + ".clock", sky.get_shader_parameter("clock"), expected)
	check("weather." + tag + ".unchanged", shop.snapshot() == before, true)


func shared_weather() -> void:
	var shop := Workshop.new()
	var line := shop.line
	# Different launch epochs and tick phases. These fractions remain
	# exactly representable even after the clock reaches the shader.
	check("weather.pad", shop.place_pad(shop.launch_site().key, SITE), true)
	check("weather.early", line.advance_to(64036.0) and shop.rollout() and line.command("secure"), true)
	check("weather.late", line.advance_to(65036.001953125) and shop.rollout() and line.command("secure"), true)
	check("weather.before", line.advance_to(65535.5), true)
	_weather(shop, "before_wrap", 65535.5)
	check("weather.after", line.advance_to(66036.00390625), true)
	check("weather.late_phase", line.active().state.partial_tick, 0.234375)
	_weather(shop, "late", 500.00390625)
	check("weather.switch", line.select(0), true)
	check("weather.early_phase", line.active().state.partial_tick, 0.46875)
	_weather(shop, "early", 500.00390625)
	var saved := shop.snapshot()
	var loaded := Workshop.new()
	check("weather.restore", loaded.restore(saved), true)
	_weather(loaded, "restore", 500.00390625)
	check("weather.save", loaded.snapshot() == saved, true)
	check("weather.return", loaded.line.select(1), true)
	_weather(loaded, "return", 500.00390625)


func departure() -> void:
	var shop := Workshop.new()
	var line := shop.line
	check("hardware.site", shop.place_pad(shop.launch_site().key, SITE), true)
	check("hardware.delay", line.advance_to(EPOCH), true)
	check("hardware.launch", shop.rollout(), true)
	var initial := shop.snapshot()
	follow(shop)
	support("hardware.tower", line.active())
	var pad: Node3D = view.site.get_node("LaunchTower")
	check("hardware.axis", view.active.basis.is_equal_approx(view.site.basis), true)
	var height := pad.scale.x
	var start_y: float = view.site.position.y
	check("hardware.height", absf(height - view.active.hull.size.y) < 0.00001, true)
	var stamp: int = view.updates
	follow(shop)
	check("hardware.idle", view.updates, stamp)
	check("hardware.observe", shop.snapshot() == initial, true)
	await capture("pad_rocket")
	check("hardware.ignite", line.command("stage") and line.command("throttle", 1.0), true)
	check("hardware.depart", line.advance(1.0), true)
	follow(shop)
	check("hardware.airborne", view.site.position.y < start_y and view.site.visible, true)
	check("hardware.climb", absf(view.site.position.y + line.active().state.altitude_m) < 0.0001, true)
	check("hardware.steam", view.site.get_node("DeckVapor").visible, true)
	await capture("pad_ascent")
	check("hardware.separate", line.command("stage") and line.pieces().size() == 2, true)
	check("hardware.select", line.select(0, 1), true)
	follow(shop)
	check("hardware.gantry", pad.scale.x, height)
	var saved := shop.snapshot()
	var pose: Transform3D = view.site.transform
	var loaded := Workshop.new()
	check("hardware.reload", loaded.restore(saved), true)
	follow(loaded)
	check("hardware.resume", view.site.transform.is_equal_approx(pose) and pad.scale.x == height, true)
	check("hardware.record", loaded.snapshot() == saved, true)
	view.present(loaded.line.active(), loaded.line.pieces())
	check("hardware.no_leak", view.site.visible, false)
	follow(loaded)
	check("hardware.rebind", view.site.visible and view.site.transform.is_equal_approx(pose), true)
	check("hardware.next", loaded.select_site(loaded.sites()[1].key), true)
	follow(loaded)
	check("hardware.immutable", view.site.visible and view.site.transform.is_equal_approx(pose), true)
	var original := loaded.line.current()
	check("hardware.other_pad", loaded.place_pad(loaded.launch_site().key, SITE), true)
	check("hardware.other_launch", loaded.rollout(), true)
	follow(loaded)
	support("hardware.moon", loaded.line.active())
	view.present(loaded.line.active(), [], original)
	check("hardware.wrong_frame", view.site.visible, false)
	follow(loaded)
	check("hardware.moon_ignite", loaded.line.command("stage") and loaded.line.command("throttle", 1.0), true)
	check("hardware.moon_burn", loaded.line.advance(0.125) and loaded.line.active().state.thrust_n > 0.0, true)
	follow(loaded)
	check("hardware.vacuum", view.site.visible and not view.site.get_node("DeckVapor").visible, true)


func runway() -> void:
	var shop := Workshop.new()
	var line := shop.line
	check("strip.aircraft", shop.library.example("swift"), true)
	check("strip.pad", shop.place_pad(shop.launch_site().key, SITE), true)
	check("strip.later", line.advance_to(EPOCH), true)
	check("strip.launch", shop.rollout(), true)
	follow(shop)
	var craft: Craft = line.active()
	support("strip.start", craft)
	var flight := line.current()
	var site := Ground.from_pad(craft.state.environment, flight.pad)
	var strip: Node3D = view.site.get_node("Strip")
	check("strip.bay", strip.visible and not view.site.get_node("LaunchTower").visible, true)
	check("strip.orientation", view.active.basis.y.dot(-view.site.basis.z) > 0.99999, true)
	check("strip.side", view.active.basis.x.dot(view.site.basis.x) > 0.99999, true)
	check("strip.width", Strip.WIDTH, site.width_m)
	check("strip.length", Strip.LENGTH, site.length_m)
	check("strip.threshold", Strip.FRONT, -site.threshold_m)
	check("strip.north", Strip.numbers(0.0), Vector2i(36, 18))
	check("strip.east", Strip.numbers(PI / 2.0), Vector2i(9, 27))
	check("strip.west", Strip.numbers(-PI / 2.0), Vector2i(27, 9))
	check("strip.wrap", Strip.numbers(deg_to_rad(358.0)), Vector2i(36, 18))
	check("strip.site", Strip.numbers(SITE.azimuth_rad), Vector2i(7, 25))
	check("strip.stencils", strip.get_node("Runway").material_override.get_shader_parameter("digits"),
		Vector4i(63, 7, 91, 109))
	check("strip.calm", strip.get_node("Wind").basis.y.dot(Vector3.DOWN) > 0.99999, true)
	await capture("pad_runway")
	await markings(1)
	await markings(-1)
	view.frame_all()
	check("strip.start_engine", line.command("stage") and line.command("throttle", 1.0), true)
	check("strip.roll", line.advance(6.0), true)
	follow(shop)
	var reading := Ground.read(craft.state, site, craft.solved_epoch_s())
	var local: Vector3 = view.site.to_local(Vector3.ZERO)
	check("strip.departed", reading.along_m > 100.0, true)
	check("strip.along", absf(Strip.FRONT - local.z - reading.along_m) < 0.0001, true)
	check("strip.cross", absf(local.x - reading.cross_m) < 0.0001, true)
	check("strip.side_camera", view.cycle_camera(), "Broadside")
	check("strip.pilot_camera", view.cycle_camera(), "Pilot")
	check("strip.pilot_axis", view.camera.basis.z.dot(-view.active.basis.y) > 0.99999, true)
	await capture("pad_pilot")
	view.cycle_camera()


func markings(direction: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var z := Strip.CENTRE + direction * (0.5 * Strip.LENGTH - 35.0)
	var center: Vector3 = view.site.to_global(Vector3(0, 0, z))
	view.camera.position = center + view.site.basis.y * 45.0
	view.camera.look_at(center, -direction * view.site.basis.z)
	view._scene.render_target_update_mode = SubViewport.UPDATE_ONCE
	var label := "pad_07" if direction > 0 else "pad_25"
	await capture(label)
	# Read all 14 bars in the rendered image, including their dark gaps.
	# A mirrored stencil or a wrong UV end can still have valid uniforms.
	var frame := root.get_texture().get_image()
	var masks := Vector2i.ZERO
	for index in 2:
		for i in SEGMENTS.size():
			var segment: Vector2 = SEGMENTS[i]
			var x: float = direction * (segment.x + (index * 2 - 1) * 3.59)
			var point: Vector3 = view.site.to_global(Vector3(x, 0, z - direction * segment.y))
			var pixel: Vector2 = view.camera.unproject_position(point) - View.PAD + view.global_position
			if frame.get_pixelv(Vector2i(pixel)).get_luminance() > 0.7:
				masks[index] |= 1 << i
	check("markings." + label, masks, Vector2i(63, 7) if direction > 0 else Vector2i(91, 109))


func rotating(id: String, lat: float, lon: float, bearing: float) -> void:
	var shop := Workshop.new()
	var point := {"lat_rad":lat, "lon_rad":lon, "azimuth_rad":bearing}
	check(id + ".pad", shop.place_pad(shop.launch_site().key, point), true)
	check(id + ".site", shop.library.example("swift") and shop.line.advance_to(EPOCH) and shop.rollout(), true)
	var flight := shop.line.current()
	var env: Dictionary = shop.line.active().state.environment.duplicate(true)
	env.rotation_rps = [-1.6e-4, 7e-5, -8e-5]
	env.wind_mps = [4.0, -2.0, 8.0]
	var craft := Craft.new()
	check(id + ".pose", craft.configure_on_surface(shop.library.bench.resolved(), env,
		EPOCH, lat, lon, bearing), true)
	check(id + ".secure", craft.command("secure"), true)
	craft.advance(123.004125)
	check(id + ".partial", craft.state.partial_tick > 0, true)
	var saved := craft.snapshot()
	view.present(craft, [], flight)
	support(id, craft)
	var at: float = EPOCH + craft.state.elapsed_s
	var axes := Ground.axes(env, Ground.from_pad(env, flight.pad), at)
	check(id + ".heading", (-view.site.basis.z).dot(view._frame * F.vector(axes.forward)) > 0.99999, true)
	check(id + ".right", view.site.basis.x.dot(view._frame * F.vector(axes.right)) > 0.99999, true)
	check(id + ".plane", view.active.basis.y.dot(-view.site.basis.z) > 0.99999, true)
	var wind: Vector3 = (view._frame * F.vector(env.wind_mps)).slide(view.site.basis.y)
	var sock: Node3D = view.site.get_node("Strip/Wind")
	var downwind := sock.global_basis.y.slide(view.site.basis.y)
	check(id + ".wind", downwind.normalized().dot(wind.normalized()) > 0.99999, true)
	var radar: Node3D = view.site.get_node("Strip/Radar")
	check(id + ".clock", absf(angle_difference(radar.rotation.y, fmod(at * 0.66, TAU))) < 0.00001, true)
	check(id + ".observe", craft.snapshot() == saved, true)
	var pose: Transform3D = view.site.transform
	var twin := Craft.new()
	check(id + ".restore", twin.restore(saved), true)
	view.present(twin, [], flight)
	check(id + ".stable", view.site.transform.is_equal_approx(pose), true)


## A change in the geographic coordinate chart must not reverse the
## camera, drag the deck with the aircraft or reset threshold distance.
func crossing(id: String, point: Dictionary, axis: int) -> void:
	var shop := Workshop.new()
	var line := shop.line
	check(id + ".rollout", shop.library.example("swift") and shop.place_pad(shop.launch_site().key, point)
		and shop.rollout(), true)
	var craft: Craft = line.active()
	var site := Ground.from_pad(craft.state.environment, line.current().pad)
	follow(shop)
	var before: float = craft.state.position_m[axis]
	var facing: Vector3 = view.camera.basis.z
	var angle: Vector3 = view.site.basis.z
	check(id + ".ignite", line.command("stage") and line.command("throttle", 1.0), true)
	var continuous := true
	var along := Strip.FRONT
	for second in 4:
		check(id + ".step%d" % second, line.advance(1.0), true)
		follow(shop)
		var ground := Ground.read(craft.state, site, craft.solved_epoch_s())
		var local: Vector3 = view.site.to_local(Vector3.ZERO)
		continuous = continuous and view.site.visible and facing.dot(view.camera.basis.z) > 0.99 \
			and angle.dot(view.site.basis.z) > 0.99999 and ground.along_m > along \
			and absf(Strip.FRONT - local.z - ground.along_m) < 0.0001 and absf(local.x - ground.cross_m) < 0.0001
		along = ground.along_m
	check(id + ".crossed", before * craft.state.position_m[axis] < 0.0, true)
	check(id + ".continuous", continuous, true)


func reference() -> void:
	var shop := Workshop.new()
	check("ref.roll", shop.rollout(), true)
	follow(shop)
	var site: Transform3D = view.site.transform
	var camera: Transform3D = view.camera.transform
	check("ref.islands", view._world._islands.is_visible_in_tree(), true)
	view.present(shop.line.active())
	check("ref.legacy", view.site.transform.is_equal_approx(site), true)
	check("ref.camera", view.camera.transform.is_equal_approx(camera), true)
	check("ref.formation", shop.line.rehearse(), true)
	var ground := shop.line.flights[0].bodies[0] as Craft
	view.present(ground, [], shop.line.current())
	check("ref.orbital_article", view.site.visible, false)
	check("ref.independent", view._world._islands.is_visible_in_tree(), true)
	check("ref.remote", shop.place_pad(shop.launch_site().key, SITE) and shop.rollout(), true)
	follow(shop)
	check("ref.fixed_coast", view._world._islands.visible, false)


func _near_vertical() -> void:
	# A polar ascent can have an almost undetectable angular offset.
	# Its square may underflow in a renderer vector. Both sides of the
	# planet should still transport the local zenith onto screen up.
	for height in [-1.0, 1.0]:
		for offset in [0.0, 1.2e-22, 1.5e-25, 1.235e-18, 1.5e-5]:
			var p := [offset, height, -0.317 * offset]
			var tag := "axis.%s.%s" % [height, String.num_scientific(offset)]
			var basis := View.LaunchFrame.tangent(p, {"axes":Basis.IDENTITY})
			check(tag + ".valid", basis.is_finite() and absf(basis.determinant()-1.0) < 1e-5, true)
			var direction := Vector3(p[0], p[1], p[2]).normalized()
			check(tag + ".up", (basis * direction).distance_to(Vector3.UP) < 1e-6, true)


func run() -> void:
	_near_vertical()
	view = View.new()
	view.position = Vector2(0, 76)
	view.size = Vector2(1280, 724)
	root.add_child(view)
	await process_frame
	shared_weather()
	await departure()
	await runway()
	rotating("north", PI / 2, 1.5, 0.0)
	rotating("south", -PI / 2, -1.5, 3.17)
	rotating("west", 1e-8, -PI + 1e-8, 1.8)
	rotating("east", -1e-8, PI - 1e-8, 1.8)
	crossing("meridian", {"lat_rad":0.0, "lon_rad":PI - 8e-6, "azimuth_rad":PI / 2.0}, 2)
	crossing("pole", {"lat_rad":PI / 2 - 8e-6, "lon_rad":0.0, "azimuth_rad":0.0}, 1)
	reference()
	view.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)
