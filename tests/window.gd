extends SceneTree
## Fly two real routes and verify the optical view against the published ephemeris.

const Port = preload("res://client/window/view.gd")
const SkyModel = preload("res://client/window/ephemeris.gd")
const Route = preload("res://core/routes/route.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
var count := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	count += 1
	if not ok:
		failures += 1
	print("CASE ", JSON.stringify({"id": "WINDOW." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func click(p: Vector2, key: MouseButton, twice := false, down := true) -> void:
	var button := InputEventMouseButton.new()
	button.position = p
	button.button_index = key
	button.double_click = twice
	button.pressed = down
	root.push_input(button, true)


func controls(view: Control) -> void:
	var start: Transform3D = view.camera.transform
	var p := Vector2(606, 366)
	click(Vector2(640, 750), MOUSE_BUTTON_WHEEL_UP)
	check("controls.footer", view.camera.transform == start, true)
	click(p, MOUSE_BUTTON_WHEEL_UP)
	check("controls.zoom", view.camera.position.length() < start.origin.length(), true)
	click(p, MOUSE_BUTTON_LEFT)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(176, 21)
	motion.position = p + motion.relative
	root.push_input(motion, true)
	click(motion.position, MOUSE_BUTTON_LEFT, false, false)
	check("controls.orbit", not view.camera.basis.is_equal_approx(start.basis), true)
	click(p, MOUSE_BUTTON_LEFT, true)
	click(p, MOUSE_BUTTON_LEFT, false, false)
	check("controls.reset", view.camera.transform.is_equal_approx(start), true)
	view.hide()
	click(p, MOUSE_BUTTON_WHEEL_DOWN)
	view.show()
	check("controls.hidden", view.camera.transform.is_equal_approx(start), true)

	var button: Button = view.scope.buttons.skein
	var at := button.get_global_rect().get_center()
	click(at, MOUSE_BUTTON_LEFT)
	click(at, MOUSE_BUTTON_LEFT, false, false)
	check("controls.survey", view.mode == "survey" and view.focus == "skein", true)
	var foreground := button.get_theme_color("font_color")
	var background: Color = button.get_theme_stylebox("normal").bg_color
	check("controls.contrast", foreground != background, true)
	var width: float = view.scope.half_tan
	click(p, MOUSE_BUTTON_WHEEL_UP)
	check("controls.optical", view.scope.half_tan < width, true)
	view.set_camera("exterior")


func eclipse() -> void:
	var point := {"altitude_m": 200000.0, "angle_rad": 0.0}
	var transit := SkyModel.sample(point, null, 0)
	check("eclipse.cover", transit.discs.star.blocked_by, "vela")
	check("eclipse.shadow", transit.direct, 0.0)
	check("eclipse.vessel_near", SkyModel.obstructed(Vector3.LEFT * 100000, transit.discs), false)
	check("eclipse.vessel_far", SkyModel.obstructed(Vector3.LEFT * 3800000, transit.discs), true)
	check("eclipse.clear", SkyModel.obstructed(Vector3.RIGHT * 3800000, transit.discs), false)
	point.angle_rad = PI
	var noon := SkyModel.sample(point, Route.new(), 0.0)
	check("eclipse.noon", noon.direct, 1.0)
	check("eclipse.annular", SkyModel.sunlight(0.01, 0.005, 0), 0.75)
	var partial := SkyModel.sunlight(0.01, 0.01, 0.01)
	check("eclipse.partial", is_equal_approx(partial, 1.0 / 3.0 + sqrt(3.0) / (2 * PI)), true)


func capture(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + id, frame.save_png("res://reports/window-" + id + ".png"), OK)
	var bright := 0
	var dark := 0
	var colors := {}
	for y in range(165, 625, 4):
		for x in range(190, 1090, 4):
			var c := frame.get_pixel(x, y)
			if c.get_luminance() > 0.26:
				bright += 1
			if c.get_luminance() < 0.16:
				dark += 1
			colors[c.to_rgba32() >> 8] = true
	check("light." + id, bright > 100, true)
	check("shade." + id, dark > 100, true)
	check("detail." + id, colors.size() > 160, true)


func run() -> void:
	eclipse()
	var ship := Vehicle.new()
	var route := Route.new()
	check("carrier", ship.configure(Route.carrier()), true)
	check("fit", route.fit_lander(ship), true)
	ship.command("launch")
	ship.advance(1500)
	check("launch", ship.state.phase, "orbit")
	check("begin", route.begin(ship, "skein", 1500.0), true)
	var s := ship.state.duplicate(true)
	var r := route.state.duplicate(true)
	var view := Port.new()
	view.present(ship.state, route, 1500.0)
	root.add_child(view)
	await process_frame
	check("readonly", ship.state == s and route.state == r, true)
	check("view", view.mode, "exterior")
	check("vela", view.primary, "vela")
	check("fit_visible", view.lander.visible and view.carrier.visible and not view.detached, true)
	check("stages", view.carrier.stages, ship.state.design.stages.size() - ship.state.stage)
	var wing: MeshInstance3D = view.carrier.get_node("Collector1")
	var normal := wing.global_basis.z
	var shaft := wing.global_basis.x
	var energy: Vector3 = view.discs.star.direction
	check("collectors", normal.is_equal_approx(energy.slide(shaft).normalized()), true)
	var pos := route.position(1500.0, "vela")
	check("vela_size", is_equal_approx(view.discs.vela.half_rad,
		asin(Route.BODIES.vela.radius_m / pos.radius_m)), true)
	check("moon_range", view.discs.skein.range_m > 4e6 and view.discs.skein.range_m < 9e6, true)
	var first: Vector3 = view.discs.vela.direction
	controls(view)
	await capture("vela")
	check("cab", view.cycle_camera(), "cockpit")
	check("frame", view.arch.visible and not view.carrier.visible, true)
	await capture("cab")
	check("survey", view.cycle_camera(), "survey")
	check("exterior", view.cycle_camera(), "exterior")
	var plan: Dictionary = route.state.plan
	var halfway: float = plan.departure_s + plan.travel_s * 0.5
	check("away", route.advance_to(ship, halfway), true)
	view.present(ship.state, route, halfway)
	check("motion", not first.is_equal_approx(view.discs.vela.direction), true)
	await capture("crossing")
	view.focus_body("vela")
	await capture("blue")
	view.set_camera("exterior")
	check("arrival", route.advance_to(ship, plan.arrival_s), true)
	view.present(ship.state, route, plan.arrival_s)
	check("skein", view.primary, "skein")
	check("local_radius", is_equal_approx(view.discs.skein.range_m, 330000.0), true)
	await capture("skein")
	var period := TAU * sqrt(330000.0 ** 3 / Route.BODIES.skein.mu)
	var initial: float = view.discs.skein.phase
	route.advance_to(ship, plan.arrival_s + 0.5 * period)
	view.present(ship.state, route, route.state.clock_s)
	check("opposite_face", absf(initial + view.discs.skein.phase - 1.0) < 0.01, true)
	if view.discs.skein.phase < 0.45:
		route.advance_to(ship, route.state.clock_s + 0.5 * period)
		view.present(ship.state, route, route.state.clock_s)
	view.focus_body("skein")
	check("select", view.focus == "skein" and view.mode == "survey", true)
	await capture("salt")
	view.set_camera("exterior")
	check("descend", route.descend(ship), true)
	var touchdown: float = route.state.plan.arrival_s
	route.advance_to(ship, touchdown - 220)
	view.present(ship.state, route, route.state.clock_s)
	check("free", view.detached and view.lander.visible, true)
	check("powered", view.powered, true)
	var here := route.position(route.state.clock_s, "skein")
	var there := route.carrier_position(route.state.clock_s, "skein")
	var distance := sqrt((here.x_m - there.x_m) ** 2 + (here.y_m - there.y_m) ** 2)
	check("formation", is_equal_approx(view.carrier_delta.length(), distance), true)
	await capture("descent")
	var replay := Route.new()
	check("resume", replay.restore(route.snapshot(), ship, route.state.clock_s), true)
	var cam := view.camera.transform
	var pose := view.lander.transform
	view.present(ship.state, replay, route.state.clock_s)
	check("resume.pose", view.camera.transform.is_equal_approx(cam) and
		view.lander.transform.is_equal_approx(pose) and view.powered, true)
	route.advance_to(ship, touchdown)
	view.present(ship.state, route, touchdown)
	check("handoff", is_equal_approx(view.discs.skein.range_m, 300090.0), true)
	check("cutoff", view.powered, false)
	check("ascend", route.ascend(ship, 600, route.state.lander.fuel_kg - 20), true)
	var burn: Dictionary = route.state.plan.segments.front()
	route.advance_to(ship, (burn.start_s + burn.end_s) * 0.5)
	view.present(ship.state, route, route.state.clock_s)
	check("ascent.power", view.detached and view.powered, true)
	var catchup: Dictionary = route.state.plan.segments.back()
	route.advance_to(ship, (catchup.start_s + catchup.end_s) * 0.5)
	view.present(ship.state, route, route.state.clock_s)
	check("ascent.coast", view.detached and not view.powered, true)
	route.advance_to(ship, route.state.plan.arrival_s)
	view.present(ship.state, route, route.state.clock_s)
	check("rejoin", view.lander.visible and view.carrier.visible and not view.detached, true)
	await outer(view)
	print("DONE ", count)
	quit(1 if failures else 0)


func outer(view: Control) -> void:
	var ship := Vehicle.new()
	var route := Route.new()
	ship.configure(Route.carrier())
	ship.command("target", 200000.0)
	ship.command("launch")
	ship.advance(1500.007)
	check("outer.start", route.begin(ship, "orra", 2400.007), true)
	var plan: Dictionary = route.state.plan
	var t: float = plan.departure_s + plan.travel_s * 0.5
	route.advance_to(ship, t)
	view.present(ship.state, route, t)
	check("outer.primary", view.primary, "star")
	check("outer.ship", view.carrier.visible and not view.lander.visible, true)
	check("outer.range", view.discs.orra.range_m > 1e9, true)
	await capture("cruise")
	view.set_camera("cockpit")
	await capture("transit")
	view.focus_body("orra")
	check("outer.magnified", view.scope.half_tan < 0.001, true)
	await capture("approach")
	view.focus_body("star")
	check("outer.sun", view.focus, "star")
	await capture("star")
	route.advance_to(ship, plan.arrival_s)
	view.set_camera("exterior")
	view.present(ship.state, route, plan.arrival_s)
	check("outer.park", view.primary, "orra")
	check("outer.radius", absf(view.discs.orra.range_m - 750000.0) < 0.01, true)
	await capture("orra")
	if view.discs.orra.phase < 0.45:
		route.advance_to(ship, plan.arrival_s + PI * sqrt(750000.0 ** 3 / Route.BODIES.orra.mu))
		view.present(ship.state, route, route.state.clock_s)
	view.focus_body("orra")
	await capture("plateau")
