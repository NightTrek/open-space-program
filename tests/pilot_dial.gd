extends SceneTree
## One dial follows a real rollout, then known poses of the same workshop hardware.
const DIAL := "res://client/sandbox/pilot_dial/dial.gd"
const Workshop = preload("res://core/flightline/workshop.gd")
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const X := [1.0, 0.0, 0.0]
const Y := [0.0, 1.0, 0.0]
const ORIGIN := Vector2(520, 614)
var workshop := Workshop.new()
var deck
var dial
var checks := 0
var failures := 0
var clicks := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	failures += int(not ok)
	checks += 1
	print("CASE ", JSON.stringify({"id": "DIAL." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	check("entry", ResourceLoader.exists(DIAL), true)
	if not failures:
		await _flight()
	print("DONE ", checks)
	quit(1 if failures else 0)


func _flight() -> void:
	check("rollout", workshop.rollout(), true)
	deck = load("res://client/flightline/deck.gd").new()
	root.add_child(deck)
	deck.present(workshop)
	# Isolate the component on the Range exterior, without the legacy panels.
	for item in deck.get_children():
		if item is CanvasItem and item != deck.sky:
			item.hide()
	deck.sky.position = Vector2.ZERO
	deck.sky.size = Vector2(1280, 800)
	var button := Button.new()
	button.position = ORIGIN
	button.size = Vector2(240, 180)
	button.pressed.connect(func(): clicks += 1)
	deck.add_child(button)
	dial = load(DIAL).new()
	dial.position = ORIGIN
	deck.add_child(dial)
	var line = workshop.line
	var before: Dictionary = line.snapshot()
	dial.present(line.active())
	await process_frame
	check("size", dial.size, Vector2(240, 180))
	check("through", _transparent(dial), true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = ORIGIN + Vector2(120, 90)
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)
	check("click", clicks, 1)
	button.free()
	check("untouched", line.snapshot() == before, true)
	check("pad.speed", dial.get_node("Speed").text, "0.0 m/s")
	check("pad.frame", dial.get_node("Reference").text, "SURFACE")
	check("pad.pitch", dial.get_node("Pitch").text, "+90°")
	check("pad.heading", dial.get_node("Heading").text, "—")
	check("pad.motion", dial.motion, "still")
	check("pad.throttle", dial.get_node("Throttle").text, "0%")
	await _capture("pad")
	check("full", line.command("throttle", 1.0), true)
	dial.present(line.active())
	check("unlit.request", dial.get_node("Throttle").text, "100%")
	check("unlit.output", dial.get_node("Thrust").text, "0.0")
	check("unlit.unit", dial.get_node("ForceUnit").text, "kN")
	check("fire", line.command("stage"), true)
	check("climb", line.advance(2.0), true)
	deck.refresh()
	dial.present(line.active())
	var state: Dictionary = line.active().state
	check("climb.thrust", state.thrust_n > 430000.0, true)
	check("climb.output", dial.get_node("Thrust").text, "%.1f" % (state.thrust_n / 1000.0))
	check("climb.speed", dial.get_node("Speed").text, "%.1f m/s" % state.vertical_mps)
	check("climb.motion", dial.motion, "forward")
	await _capture("climb")
	await _poses()


func _transparent(node: Node) -> bool:
	if node is Control and (node.mouse_filter != Control.MOUSE_FILTER_IGNORE or node.focus_mode != Control.FOCUS_NONE):
		return false
	for child in node.get_children():
		if not _transparent(child):
			return false
	return true


func _poses() -> void:
	var rocket: Dictionary = workshop.library.bench.resolved()
	check("swift", workshop.library.example("swift"), true)
	var swift: Dictionary = workshop.library.bench.resolved()
	var body := Craft.new()
	var banked := F.spin(F.spin(F.IDENTITY, X, deg_to_rad(-78.0)), Y, deg_to_rad(-31.0))
	var initial := {"position_m": [0.0, 1601500.0, 0.0], "attitude_q": banked,
		"velocity_mps": F.rotate(banked, [30.0, 120.0, 40.0])}
	check("bank.pose", body.configure(swift, initial), true)
	deck.sky.present(body)
	dial.present(body)
	check("bank.speed", dial.get_node("Speed").text, "130.0 m/s")
	check("bank.heading", dial.get_node("Heading").text, "090°")
	check("bank.pitch", dial.get_node("Pitch").text, "+12°")
	check("bank.roll", dial.reading.bank_deg, 31.0, 0.001)
	check("bank.path", dial.motion, "forward")
	check("bank.right", dial.marker.x > 120, true)
	check("bank.above", dial.marker.y < 90, true)
	await _capture("bank")
	var radius := 1750000.0
	var speed := sqrt(2.4e13 / radius)
	check("orbit.pose", body.configure(rocket, {"position_m": [0.0, radius, 0.0],
		"velocity_mps": [0.0, 0.0, -speed], "attitude_q": F.spin(F.IDENTITY, X, PI * 0.5)}), true)
	deck.sky.present(body)
	dial.present(body)
	check("orbit.phase", body.state.phase, "orbit")
	check("orbit.speed", dial.get_node("Speed").text, "%.1f m/s" % speed)
	check("orbit.heading", dial.get_node("Heading").text, "270°")
	check("orbit.motion", dial.motion, "rear")
	check("orbit.aim", dial.marker.distance_to(Vector2(120, 90)), 0.0, 0.001)
	# Drag the exterior camera so the dial is backed by space.
	var camera: Basis = deck.sky.camera.basis
	var down := InputEventMouseButton.new()
	down.position = Vector2(640, 360)
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	root.push_input(down, true)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(-38, 73)
	drag.position = down.position + drag.relative
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	down.position = drag.position
	down.pressed = false
	root.push_input(down, true)
	check("orbit.camera", deck.sky.camera.basis != camera, true)
	await _capture("orbit")
	_rotating(body, swift)


func _rotating(body: Craft, design: Dictionary) -> void:
	# At +Y, this spin contributes +170 m/s on Z. Wind is a separate reference.
	var pose := {"position_m": [0.0, 1700000.0, 0.0], "velocity_mps": [0.0, 0.0, 170.0],
		"environment": {"rotation_rps": [0.0001, 0.0, 0.0], "wind_mps": [0.0, 0.0, -70.0]}}
	check("spin.pose", body.configure(design, pose), true)
	dial.present(body)
	check("spin.inertial", body.state.speed_mps, 170.0)
	check("spin.air", body.state.airspeed_mps, 70.0)
	check("spin.surface", dial.get_node("Speed").text, "0.0 m/s")
	check("spin.motion", dial.motion, "still")
	pose.velocity_mps[2] = 145.0
	check("spin.relative", body.configure(design, pose), true)
	dial.present(body)
	check("spin.speed", dial.get_node("Speed").text, "25.0 m/s")
	check("spin.forward", dial.motion, "forward")
	check("pole.pose", body.configure(design, {"position_m": [1700000.0, 0.0, 0.0]}), true)
	dial.present(body)
	check("pole.heading", dial.get_node("Heading").text, "—")
	check("pole.stationary", dial.motion, "still")
	check("north.pose", body.configure_on_surface(design, {}, 0.0, 0.0, 0.0, deg_to_rad(359.9)), true)
	dial.present(body)
	check("north.wrap", dial.get_node("Heading").text, "000°")
	check("fast.pose", body.configure(design, {"position_m": [0.0, 1700000.0, 0.0],
		"velocity_mps": [0.0, 0.0, -9999.99]}), true)
	dial.present(body)
	check("fast.round", dial.get_node("Speed").text, "10.0 km/s")


func _capture(tag: String) -> void:
	await process_frame
	var fits := true
	for child in dial.get_children():
		if child is Label:
			var font: Font = child.get_theme_font("font")
			var points: int = child.get_theme_font_size("font_size")
			var width := font.get_string_size(child.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
			fits = fits and width <= child.size.x and dial.get_global_rect().encloses(child.get_global_rect())
	check("labels." + tag, fits, true)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + tag, frame.save_png("res://reports/pilot_dial_" + tag + ".png"), OK)
	var sky := 0
	var earth := 0
	for x in range(-52, 53, 2):
		for y in range(-52, 53, 2):
			if x*x + y*y > 52*52:
				continue
			var c := frame.get_pixel(640 + x, 704 + y)
			sky += int(c.b - c.r > 0.18)
			earth += int(c.r - c.b > 0.18)
	check("horizon." + tag, sky > 500 and (earth < 100 if tag in ["pad", "climb"] else earth > 300), true)
	if tag == "bank":
		var left := frame.get_pixel(605, 721)
		var right := frame.get_pixel(675, 721)
		check("bank.orientation", left.r > left.b and right.b > right.r, true)
	if tag == "orbit":
		var space := 0
		for x in [506, 774]:
			for y in range(620, 740, 4):
				space += int(frame.get_pixel(x, y).get_luminance() < 0.22)
		check("orbit.dark", space > 48, true)
