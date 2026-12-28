extends "res://tests/sandbox/orbit_overview.gd"
## Exercise real wheel input on the standalone flight chart, including
## the quiet scales between a parking orbit, a moon and the other worlds.
const System = preload("res://core/astrodynamics/system.gd")


func _wheel(steps: int, at := Vector2.INF, left_held := false) -> void:
	var p: Vector2 = view.plot_rect.get_center() if at == Vector2.INF else at
	for i in absi(steps):
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_DOWN if steps < 0 else MOUSE_BUTTON_WHEEL_UP
		event.position = p
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if left_held else 0
		for held in [true, false]:
			event.pressed = held
			root.push_input(event, true)
	await process_frame
	await process_frame


func _placed(layer, id: String) -> bool:
	var body := System.state(id, chart.coast.world_s, "vela")
	var at: Vector2 = (chart.project(body) - chart.PLOT.position) * view._factor
	return layer != null and layer.points.has(id) and layer.points[id] == at


func _worlds() -> void:
	var layer = view.get_node_or_null("Worlds")
	var before: Dictionary = app.session.snapshot().duplicate(true)
	check("worlds.close", not layer or not layer.is_visible_in_tree(), true)
	await click(WIDE + "Events/AP")
	var pin: float = chart.probe.time_s
	await _wheel(-12)
	check("worlds.moon", _placed(layer, "skein"), true)
	check("worlds.near", layer != null and layer.is_visible_in_tree() and layer.get_node("Scale").text == "All worlds", true)
	check("worlds.moon.pin", chart.pinned and chart.probe.time_s == pin, true)
	await capture("map_worlds_moon")
	await _wheel(-32)
	check("worlds.annual", _placed(layer, "star") and _placed(layer, "orra"), true)
	check("worlds.deep.pin", chart.pinned and chart.probe.time_s == pin, true)
	await capture("map_worlds_orra")
	await _wheel(-8)
	check("worlds.planet", layer != null and layer.get_node("Orra").is_visible_in_tree(), true)
	check("worlds.tiny", layer != null and not layer.get_node("Skein").is_visible_in_tree(), true)
	check("worlds.current", app.session.snapshot() == before and deck.pages.current == null and deck.rate == 0.0, true)
	await capture("map_worlds_system")
	await _wheel(52)
	check("worlds.return", not layer or not layer.is_visible_in_tree(), true)
	check("worlds.return.pin", chart.pinned and chart.probe.time_s == pin, true)


func _camera() -> Array:
	return [chart.zoom, chart._pan, chart._spin, chart.pinned, chart.probe.get("time_s")]


func _tab_enter(target: Button) -> void:
	# Stop at the first repeated focus owner. Never press Enter on a
	# substitute command if the requested world is missing from Tab.
	var visited := []
	while true:
		_key_now(KEY_TAB)
		var owner := root.gui_get_focus_owner()
		if not owner or owner in visited:
			return
		if owner == target and target.has_focus(true):
			await press(KEY_ENTER)
			return
		visited.append(owner)


func _orra(tag: String, link: Button, at := Vector2.INF) -> void:
	var pinned: bool = chart.pinned and chart.probe.get("time_s") == chart.markers.AP.time_s
	var camera := _camera()
	if at == Vector2.INF:
		await _tab_enter(link)
	else:
		await _point(at)
		await _mouse(at, true)
		await _mouse(at, false)
	var page = deck.pages.current
	var opened: bool = page != null and page.name == "Atlas" and page.is_visible_in_tree() \
		and page.target_id == "orra" and page.console.section == "Transfer" and page.solution.is_empty()
	if page:
		await press(KEY_ESCAPE)
	check(tag + ".open", opened, true)
	check(tag + ".return", pinned and page != null and deck.pages.current == null \
		and view.is_visible_in_tree() and _camera() == camera, true)


func _right(at: Vector2, down: bool) -> void:
	var edge := InputEventMouseButton.new()
	edge.button_index = MOUSE_BUTTON_RIGHT
	edge.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
	edge.position = at
	edge.pressed = down
	root.push_input(edge, true)


func _rotate(at: Vector2, delta := Vector2(18, 8)) -> Vector2:
	await _point(at)
	var start: Vector2 = chart._spin
	_right(at, true)
	var motion := InputEventMouseMotion.new()
	motion.position = at + delta
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion, true)
	_right(at + delta, false)
	await process_frame
	return chart._spin - start


func _retire(layer) -> void:
	var link: Button = layer.get_node("Skein")
	var pin: float = chart.markers.PE.time_s
	var calls := []
	var record := func(): calls.append(true)
	link.pressed.connect(record)
	var at := await _hold(link, "worlds.hide")
	# Keep the button down while its world disappears at the wider scale.
	await _wheel(-40, at, true)
	check("worlds.hide.cancel", not link.is_visible_in_tree() and layer.is_visible_in_tree() \
		and calls.is_empty() and deck.pages.current == null, true)
	await _mouse(at, false)
	link.pressed.disconnect(record)
	check("worlds.hide.release", calls.is_empty() and deck.pages.current == null \
		and chart.pinned and chart.probe.get("time_s") == pin, true)


func _controls() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var layer = view.get_node("Worlds")
	var scale: Button = layer.get_node("Scale")
	var orra: Button = layer.get_node("Orra")
	var ap: Button = view.get_node("Events/AP")
	var pin: float = chart.markers.AP.time_s
	await _wheel(-12)
	var moon: Vector2 = layer.global_position + layer.points.skein
	check("worlds.moon.clear", not ap.is_visible_in_tree() or not ap.get_global_rect().has_point(moon), true)
	check("worlds.moon.link", layer.get_node("Skein").is_visible_in_tree(), true)
	await _tab_enter(scale)
	await process_frame
	check("worlds.keys.scale", orra.is_visible_in_tree() and chart.pinned and chart.probe.get("time_s") == pin, true)
	# Give the destination its own independent focus and picking tests.
	if not orra.is_visible_in_tree():
		await click(WIDE + "Worlds/Scale")
		await process_frame
	await press(KEY_ESCAPE)
	await capture("map_worlds_fit")
	await _orra("worlds.keys.orra", orra)
	await _orra("worlds.label", orra, orra.get_global_rect().get_center())
	await _orra("worlds.disk", orra, layer.global_position + layer.points.orra)
	var turn := await _rotate(orra.get_global_rect().get_center())
	var free := await _rotate(view.plot_rect.get_center() + Vector2(320, 90))
	check("worlds.rotate.plot", not free.is_zero_approx() and chart._drag == MOUSE_BUTTON_NONE, true)
	check("worlds.rotate.label", turn, free)
	await capture("map_worlds_turn")
	await click(WIDE + "Fit")
	await click(WIDE + "Events/PE")
	await _wheel(-12)
	await _retire(layer)
	await click(WIDE + "Fit")
	await _wheel(-12)
	await click(WIDE + "Worlds/Scale")
	await process_frame
	check("worlds.pointer.scale", orra.is_visible_in_tree() and deck.rate == 0.0, true)
	# Start and pause in one input batch so no physics tick can intervene.
	var camera := _camera()
	_key_now(KEY_SPACE)
	check("worlds.pointer.space", [deck.rate, _camera()], [1.0, camera])
	if deck.rate > 0.0:
		_key_now(KEY_SPACE)
	check("worlds.pointer.pause", [deck.rate, deck.busy()], [0.0, false])
	check("worlds.passive", app.session.snapshot() == before and deck.pages.current == null, true)


func _scale_exit() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var scale: Button = view.get_node("Worlds/Scale")
	await click(WIDE + "Fit")
	await click(WIDE + "Events/AP")
	await _wheel(-12)
	await click(WIDE + "Worlds/Scale")
	var at := scale.get_global_rect().get_center()
	await _point(at)
	var camera := _camera()
	var calls := []
	scale.pressed.connect(func(): calls.append(true))
	_right(at, true)
	check("worlds.drag.held", scale.is_hovered() and chart._drag == MOUSE_BUTTON_RIGHT
		and chart.pinned and chart.probe.get("time_s") == chart.markers.AP.time_s, true)
	await press(KEY_M)
	check("worlds.drag.exit", not view.is_visible_in_tree() and chart._drag == MOUSE_BUTTON_NONE, true)
	await press(KEY_M)
	_right(at, false)
	await process_frame
	await process_frame
	check("worlds.drag.return", scale.is_visible_in_tree() and calls.is_empty()
		and chart._drag == MOUSE_BUTTON_NONE and _camera() == camera, true)
	# Click the same target after the real release. A hidden control would
	# leave the pointer over the chart and risk clearing the pin.
	await _mouse(at, true)
	await _mouse(at, false)
	check("worlds.drag.click", calls.size() == 1 and chart.zoom != camera[0]
		and chart.pinned and chart.probe.get("time_s") == camera[4], true)
	check("worlds.drag.passive", app.session.snapshot() == before and deck.rate == 0.0 and deck.pages.current == null, true)


func _moon_plan(tag: String) -> void:
	var moon := _screen(System.state("skein", chart.coast.world_s, "vela"))
	var radius: float = System.BODIES.skein.radius_m * view._factor / chart.metres_per_pixel
	var link: Button = view.get_node("Worlds/Skein")
	var plan: Button = view.get_node("PlanBurn")
	var rect := plan.get_global_rect()
	check(tag + ".clear", view.plot_rect.has_point(moon) and radius > 0.0
		and moon.distance_to(moon.clamp(rect.position, rect.end)) >= radius, true)
	await _point(moon)
	check(tag + ".disk", root.gui_get_hovered_control() == link and not link.get_global_rect().has_point(moon), true)
	await _point(link.get_global_rect().get_center())
	check(tag + ".link", root.gui_get_hovered_control() == link and link.is_visible_in_tree()
		and not link.disabled and not rect.intersects(link.get_global_rect()), true)
	await _point(rect.get_center())
	check(tag + ".plan", root.gui_get_hovered_control() == plan and plan.is_visible_in_tree() and not plan.disabled
		and chart.pinned and chart.probe == chart.markers.AP, true)


func _framed_moon() -> void:
	# The previous Scale click framed Vela with AP pinned. The floating
	# action can overlap Skein here even when its name is clear.
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await capture("map_worlds_skein")
	await _moon_plan("worlds.framed")
	var start: Vector2 = view.plot_rect.get_center() + Vector2(320, 90)
	var step := Vector2(88, 63)
	var turn := await _rotate(start, step)
	await process_frame
	check("worlds.framed.turn", not turn.is_zero_approx() and chart._drag == MOUSE_BUTTON_NONE, true)
	await _moon_plan("worlds.tilted")
	check("worlds.framed.passive", app.session.snapshot() == before and deck.rate == 0.0 and deck.pages.current == null, true)
	await _rotate(start, -step)
	await process_frame


func _pan_scale() -> void:
	# Move AP into the upper left of the framed Vela system. Its caption
	# and dot must leave the whole scale command available.
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var pin: Dictionary = chart.markers.AP
	var start := Vector2(960, 508)
	var finish := Vector2(390, 251)
	var expected := _screen(pin) + (finish - start)
	await _point(start)
	await _mouse(start, true)
	await _move(finish, finish - start)
	await _mouse(finish, false)
	await process_frame
	var dot := _screen(pin)
	var ap: Button = view.get_node("Events/AP")
	var scale: Button = view.get_node("Worlds/Scale")
	var rect := scale.get_global_rect()
	check("worlds.pan.moved", dot.distance_to(expected) < 1.0 and ap.is_visible_in_tree()
		and scale.is_visible_in_tree() and view.plot_rect.encloses(rect), true)
	check("worlds.pan.clear", not rect.intersects(ap.get_global_rect()) and not rect.has_point(dot), true)
	await _point(dot)
	check("worlds.pan.dot", root.gui_get_hovered_control() == ap, true)
	await _point(ap.get_global_rect().get_center())
	check("worlds.pan.caption", root.gui_get_hovered_control() == ap, true)
	var calls := []
	var record := func(id: String): calls.append(id)
	var event := record.bind("AP")
	var frame := record.bind("Scale")
	ap.pressed.connect(event)
	scale.pressed.connect(frame)
	var at := rect.get_center()
	var zoom: float = chart.zoom
	await _point(at)
	await _mouse(at, true)
	check("worlds.pan.held", root.gui_get_hovered_control() == scale and scale.is_pressed()
		and not ap.is_pressed() and calls.is_empty(), true)
	await _mouse(at, false)
	await process_frame
	ap.pressed.disconnect(event)
	scale.pressed.disconnect(frame)
	check("worlds.pan.release", calls, ["Scale"])
	var star := _screen(System.state("star", chart.coast.world_s, "vela"))
	check("worlds.pan.framed", chart.zoom != zoom and star.distance_to(view.plot_rect.get_center()) < 1.0, true)
	check("worlds.pan.passive", chart.pinned and chart.probe == pin and deck.rate == 0.0 and not deck.busy()
		and deck.pages.current == null and app.session.snapshot() == before, true)


func _scale_ink() -> void:
	# Planet paths must not cross the ship arrow or the lower-left scale.
	var tracks := chart.get_node_or_null("PlanetTracks") as Control
	var plot = chart._plot
	check("worlds.scale.order", tracks != null and tracks.is_visible_in_tree()
		and chart._world.get_index() < tracks.get_index() and tracks.get_index() < plot.get_index()
		and tracks.mouse_filter == Control.MOUSE_FILTER_IGNORE, true)
	check("worlds.scale.moon", plot._scale_label(2.0e6), "2.0 Mm")
	check("worlds.scale.annual", [plot._scale_label(1.0e9), plot._scale_label(1.0e10)], ["1 Gm", "10 Gm"])
	await press(KEY_F3)
	check("worlds.scale.desk", tracks != null and not tracks.is_visible_in_tree(), true)
	await press(KEY_F3)
	await process_frame
	check("worlds.scale.back", tracks != null and tracks.is_visible_in_tree(), true)
	await press(KEY_C)
	check("worlds.scale.surface", chart.tracking and tracks != null and not tracks.is_visible_in_tree()
		and plot._scale_label(1.0e9) == "1000.0 Mm", true)


func _screen(sample: Dictionary) -> Vector2:
	return view.plot_rect.position + (chart.project(sample) - chart.PLOT.position) * view._factor


func _foreground(tag: String, at: Vector2) -> void:
	await _point(at)
	var plot: bool = root.gui_get_hovered_control() == view.get_node("Plot")
	await _mouse(at, true)
	await _mouse(at, false)
	# The path may select the same time again. Only the chart owns this click.
	check(tag, plot and deck.pages.current == null and chart._drag == MOUSE_BUTTON_NONE, true)
	if deck.pages.current:
		await press(KEY_ESCAPE)


func _overlap() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await press(KEY_C)
	await click(WIDE + "Events/AP")
	await _wheel(-52)
	await click(WIDE + "Worlds/Scale")
	await click(WIDE + "Worlds/Scale")
	# At T+420 this right drag puts Orra behind the ship and the pinned AP.
	await _rotate(Vector2(568, 365), Vector2(-341, -24))
	await process_frame
	var link: Button = view.get_node("Worlds/Orra")
	var point := _screen(chart.markers.AP).round()
	var planet := _screen(System.state("orra", chart.coast.world_s, "vela"))
	check("worlds.overlap.aligned", chart.pinned and chart.probe == chart.markers.AP
		and point.distance_to(_screen(chart.coast.initial)) < 1.0 and point.distance_to(planet) < 1.0
		and link.is_visible_in_tree() and not link.get_global_rect().has_point(point), true)
	await _foreground("worlds.overlap.ship", point)
	var camera := _camera()
	await click(WIDE + "Worlds/Orra")
	var atlas = deck.pages.current
	var opened: bool = atlas and atlas.name == "Atlas" and atlas.target_id == "orra" and atlas.console.section == "Transfer"
	check("worlds.overlap.label", opened, true)
	var offer := {}
	if opened:
		await click("Range/Atlas/Console/Find")
		offer = atlas.solution.duplicate(true)
	if deck.pages.current:
		await press(KEY_ESCAPE)
	check("worlds.overlap.offer", offer.get("ok", false) and offer.destination == "orra" and _camera() == camera, true)
	await _foreground("worlds.overlap.passive", point + Vector2(8, 0))
	check("worlds.overlap.unchanged", opened and offer == atlas.solution and app.session.snapshot() == before
		and deck.rate == 0.0 and not deck.busy(), true)


func _limb(tag: String, primary: String, at: Vector2, centre_inside: bool) -> Vector2:
	var centre := _screen(System.state("vela", chart.coast.world_s, primary))
	var radius: float = System.BODIES.vela.radius_m * view._factor / chart.metres_per_pixel
	check(tag + ".geometry", centre.is_finite() and is_finite(radius) and centre.distance_to(at) < radius
		and view.plot_rect.has_point(centre) == centre_inside, true)
	await _point(at)
	var layer = view.get_node("Worlds")
	var tracks := chart.get_node("PlanetTracks") as Control
	# A clipped name can retire. The visible part of Vela stays above bare space.
	check(tag + ".disk", tracks.is_visible_in_tree() and tracks.clip_contents
		and tracks.get_global_rect().is_equal_approx(view.plot_rect)
		and root.gui_get_hovered_control() in [layer, layer.get_node("Vela")], true)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		# Sample the interior, away from the white highlight and the rim.
		var image := root.get_texture().get_image()
		var blue := 0
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var pixel := image.get_pixelv(Vector2i(at) + Vector2i(dx, dy))
				blue += int(pixel.b > 0.65 and pixel.b > pixel.r)
		check(tag + ".ink", blue >= 20, true)
	return centre


func _edge(tag: String, primary: String) -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var at: Vector2 = (view.plot_rect.get_center() + Vector2(0, 40)).round()
	await _wheel(10, at)
	var start := await _limb(tag + ".near", primary, at, true)
	var zoom: float = chart.zoom
	await _wheel(1, at)
	await _limb(tag + ".edge", primary, at, true)
	await _wheel(1, at)
	await _limb(tag + ".outside", primary, at, false)
	var free := at + Vector2(-490, 140)
	await _point(free)
	await _mouse(free, true)
	check(tag + ".space", root.gui_get_hovered_control() == view.get_node("Plot") and chart._drag == MOUSE_BUTTON_LEFT, true)
	await _mouse(free, false)
	await _wheel(-1, at)
	await _wheel(-1, at)
	var back := await _limb(tag + ".back", primary, at, true)
	check(tag + ".reverse", back.distance_to(start) < 1.0 and is_equal_approx(chart.zoom, zoom), true)
	# A lost pivot can look correct until the next camera rotation.
	var delta := Vector2(12, 0)
	var turn := await _rotate(free, delta)
	await process_frame
	var body := System.state("vela", chart.coast.world_s, primary)
	check(tag + ".reverse.turn", turn.x != 0.0 and back.distance_to(_screen(body)) < 1.0, true)
	await _rotate(free, -delta)
	await process_frame
	# The remote disk now extends well beyond every edge of the viewport.
	await _wheel(16, at)
	await _limb(tag + ".large", primary, at, false)
	await click(WIDE + "Fit")
	check(tag + ".recover", chart.zoom == 1.0 and chart._pan == Vector2.ZERO and app.session.snapshot() == before
		and deck.rate == 0.0 and deck.pages.current == null, true)


func _focus_vela(primary: String) -> void:
	if primary == "orra":
		await _wheel(-12)
		await click(WIDE + "Worlds/Scale")
	await click(WIDE + "Worlds/Scale")
	await process_frame


func _scale_hit(tag: String, primary: String) -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var body := System.state("vela", chart.coast.world_s, primary)
	var layer := view.get_node("Worlds") as Control
	var link := layer.get_node("Vela") as Button
	var scale := layer.get_node("Scale") as Button
	await _focus_vela(primary)
	# Zoom just outside Vela until even the lower edge leaves the plot.
	var at := Vector2(640, 440)
	var spot := Vector2(640, 96)
	await _wheel(13, at)
	await _wheel(1, at)
	await _point(spot)
	var radius: float = System.BODIES.vela.radius_m * view._factor / chart.metres_per_pixel
	check(tag + ".away", _screen(body).y + radius < view.plot_rect.position.y
		and root.gui_get_hovered_control() == view.get_node("Plot") and not link.is_visible_in_tree(), true)
	await _wheel(-2, at)
	await _point(spot)
	radius = System.BODIES.vela.radius_m * view._factor / chart.metres_per_pixel
	check(tag + ".reenter", _screen(body).distance_to(spot) < radius
		and root.gui_get_hovered_control() in [layer, link], true)
	await _wheel(-12, at)
	await _point(view.plot_rect.get_center())
	check(tag + ".revisit", _screen(body).distance_to(view.plot_rect.get_center()) < 1.0
		and link.is_visible_in_tree() and root.gui_get_hovered_control() == link, true)

	# Place Vela under All worlds with its own separate name still visible.
	await click(WIDE + "Fit")
	await _focus_vela(primary)
	await _wheel(10, Vector2(680, 372))
	at = scale.get_global_rect().get_center()
	await _point(at)
	radius = System.BODIES.vela.radius_m * view._factor / chart.metres_per_pixel
	check(tag + ".scale.covered", _screen(body).distance_to(at) < radius and scale.is_visible_in_tree()
		and scale.text == "All worlds" and link.is_visible_in_tree() and not link.get_global_rect().has_point(at), true)
	var hovered: bool = root.gui_get_hovered_control() == scale
	await _mouse(at, true)
	await _mouse(at, false)
	await process_frame
	check(tag + ".scale.hit", hovered and deck.pages.current == null and scale.text == "Vela system"
		and _screen(System.state("star", chart.coast.world_s, primary)).distance_to(view.plot_rect.get_center()) < 1.0, true)
	if deck.pages.current:
		await press(KEY_ESCAPE)
	check(tag + ".scale.passive", not deck.busy() and deck.rate == 0.0 and app.session.snapshot() == before, true)


func _distant(primary: String) -> void:
	var tag := "worlds." + primary
	check(tag + ".start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://map-worlds-%s-%d" % [primary, OS.get_process_id()]
	var fleet = app.session.line
	var ready: bool = fleet.advance_to(420.0)
	if primary == "orra":
		ready = ready and app.session.select_site({"system_id": "vela", "version": 1, "body_id": "orra"})
	check(tag + ".launch", ready and app.session.rollout(), true)
	# Start in circular orbit at Orra or fly through Vela's gravity boundary.
	var ship = fleet.active()
	var seed: Dictionary = ship.snapshot()
	if primary == "orra":
		seed.position_m = [0.0, 800000.0, 0.0]
		seed.velocity_mps = [0.0, 0.0, -sqrt(System.BODIES.orra.mu / 800000.0)]
	else:
		seed.position_m = [0.0, System.sphere("vela") - 10000.0, 0.0]
		seed.velocity_mps = [0.0, 600.0, -530.0]
	check(tag + ".primary", ship.restore(seed) and (primary == "orra" or fleet.advance(30.0))
		and fleet.primary_id() == primary, true)
	app.show_page("Range")
	await process_frame
	deck = app.panels.Range
	chart = deck.chart
	view = app.get_node(WIDE.trim_suffix("/"))
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await press(KEY_M)
	var layer = view.get_node("Worlds")
	var scale: Button = layer.get_node("Scale")
	if primary == "orra":
		await _wheel(-12)
		await click(WIDE + "Worlds/Scale")
	check(tag + ".wide", scale.is_visible_in_tree() and scale.text == "Vela system", true)
	await click(WIDE + "Worlds/Scale")
	await process_frame
	var centre: Vector2 = layer.size * 0.5
	check(tag + ".centre", [scale.is_visible_in_tree(), layer.points.get("vela")], [true, centre])
	var start: Vector2 = view.plot_rect.get_center() + Vector2(-190, 50)
	var turn := await _rotate(start, Vector2(12, 0))
	await process_frame
	var body := System.state("vela", chart.coast.world_s, primary)
	check(tag + ".turn", turn.x != 0.0 and chart._drag == MOUSE_BUTTON_NONE, true)
	check(tag + ".pivot", [layer.points.get("vela"), chart.project(body)], [centre, chart.CENTRE])
	check(tag + ".passive", app.session.snapshot() == before and deck.rate == 0.0 and deck.pages.current == null, true)
	await _rotate(start, Vector2(-12, 0))
	await process_frame
	await _edge(tag, primary)
	await _scale_hit(tag, primary)


func run() -> void:
	check("worlds.start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://map-worlds-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute("res://reports")
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	chart = deck.chart
	view = app.get_node(WIDE.trim_suffix("/"))
	await click(OUT + "Guide")
	await click(TOP + "Pause")
	check("worlds.coast", await _advance(420.0), true)
	var state: Dictionary = app.session.line.active().state
	check("worlds.orbit", [state.phase, state.thrust_n, deck.rate], ["orbit", 0.0, 0.0])
	await press(KEY_M)
	await process_frame
	check("worlds.events", chart.markers.has_all(["AP", "PE"]), true)
	check("worlds.expanded", view.is_visible_in_tree(), true)
	await _worlds()
	await _controls()
	await _scale_exit()
	await _framed_moon()
	await _pan_scale()
	await _scale_ink()
	await _overlap()
	await _distant("orra")
	await _distant("star")
	print("DONE ", count)
	quit(1 if failed else 0)
