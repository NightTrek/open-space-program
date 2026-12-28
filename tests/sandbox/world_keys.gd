extends "res://tests/sandbox/map_worlds.gd"
## Reach Orra from a fitted map without a wheel. Each route starts with
## a fresh Spire and no focus, pin, transfer offer or outstanding command.
var _flight: Dictionary
var _queue: Dictionary
var _ap: Dictionary
var _stage: int
var _pad_route: bool


func _pad_scene(tag: String) -> void:
	check(tag + ".start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://world-keys-%s-%d" % [tag, OS.get_process_id()]
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	chart = deck.chart
	view = app.get_node(WIDE.trim_suffix("/"))


func _start(tag: String) -> void:
	await _pad_scene(tag)
	await click(OUT + "Guide")
	await click(TOP + "Pause")
	check(tag + ".coast", await _advance(420.0), true)
	var state: Dictionary = app.session.line.active().state
	check(tag + ".orbit", [state.name, state.phase, "%.2f" % (state.altitude_m / 1000.0), state.thrust_n],
		["Spire", "orbit", "150.00", 0.0])
	_stage = state.stage
	_flight = app.session.snapshot().duplicate(true)
	_queue = app.session.line.burns().snapshot().duplicate(true)
	await press(KEY_M)
	await process_frame
	check(tag + ".fitted", view.is_visible_in_tree() and chart.zoom == 1.0 and not chart.tracking
		and not chart.pinned and root.gui_get_focus_owner() == null and not view.get_node("Worlds").is_visible_in_tree()
		and chart.markers.has_all(["AP", "PE"]), true)
	_ap = chart.markers.AP.duplicate(true)


func _steady(tag: String, camera: Array) -> void:
	var fleet = app.session.line
	var state: Dictionary = fleet.active().state
	check(tag + ".pilot", [fleet.clock_s, state.tick, state.stage, deck.rate, deck.busy()], [420.0, 50400, _stage, 0.0, false])
	check(tag + ".queue", not fleet.burns().active() and fleet.burns().snapshot() == _queue, true)
	check(tag + ".session", app.session.snapshot() == _flight, true)
	check(tag + ".camera", not chart.tracking and _camera() == camera, true)
	check(tag + ".pin", chart.pinned and chart.probe == _ap, true)


func _focused(button: Button) -> bool:
	return root.gui_get_focus_owner() == button and button.has_focus(true) and button.is_visible_in_tree() and not button.disabled


func _activate(tag: String, button: Button) -> bool:
	# Never press Enter or A on a substitute control. Observe both edges.
	var ready := _focused(button)
	check(tag + ".focus", ready, true)
	if not ready:
		return false
	var calls := []
	var record := func(): calls.append(true)
	button.pressed.connect(record)
	if _pad_route:
		await _pad(JOY_BUTTON_A)
	else:
		await press(KEY_ENTER)
	await process_frame
	button.pressed.disconnect(record)
	check(tag + ".once", calls.size(), 1)
	return calls.size() == 1


func _reach(button: Button, directions: Array) -> void:
	if _pad_route:
		for code in directions:
			await _pad(code)
		return
	var visited := []
	while not _focused(button):
		await press(KEY_TAB)
		var owner := root.gui_get_focus_owner()
		if not owner or owner in visited:
			return
		visited.append(owner)


func _next(backward := false) -> void:
	if _pad_route:
		await _pad(JOY_BUTTON_DPAD_UP if backward else JOY_BUTTON_DPAD_DOWN)
	elif backward:
		_key_now(KEY_TAB, true)
		await process_frame
	else:
		await press(KEY_TAB)


func _hint_fits(label: Label) -> bool:
	# Measure the untrimmed string. One visible line alone can hide an ellipsis.
	var font := label.get_theme_font("font")
	var points := label.get_theme_font_size("font_size")
	var extent := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	return label.is_visible_in_tree() and points >= 13 and label.size.x == 672.0 \
		and extent.x <= label.size.x and extent.y <= label.size.y \
		and label.get_line_count() == 1 and label.get_visible_line_count() == 1


func _directions_once(copy: String) -> bool:
	var hint := copy.to_lower()
	return "from done" in hint and "tab or down" in hint and hint.count("all worlds") == 1


func _local_hints(tag: String, help: Button) -> void:
	var motion: Label = view.get_node("MotionHelp")
	var forecast: Label = view.get_node("ForecastHelp")
	check(tag + ".cue", _directions_once(forecast.text) and "all worlds" not in motion.text.to_lower(), true)
	check(tag + ".speech", _directions_once(help.accessibility_description), true)
	var hints := (motion.text + " " + forecast.text).to_lower().replace("/", " or ")
	var actions := ["pan", "wheel", "zoom", "right", "rotate", "shift", "forecast", "click", "path", "drag", "ruler",
		"tab", "d-pad", "focus", "enter", "select"]
	check(tag + ".inputs", actions.all(func(term): return term in hints) and "enter or a" in hints, true)
	check(tag + ".motion_fit", _hint_fits(motion), true)
	check(tag + ".forecast_fit", _hint_fits(forecast), true)


func _route(tag: String, pad: bool) -> void:
	_pad_route = pad
	await _start(tag)
	var ap: Button = view.get_node("Events/AP")
	var help: Button = view.get_node("Help")
	var atlas: Button = chart.get_node("System")
	var worlds = view.get_node("Worlds")
	var scale: Button = worlds.get_node("Scale")
	var orra: Button = worlds.get_node("Orra")
	var fitted := _camera().slice(0, 3)
	await _reach(ap, [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT])
	if not await _activate(tag + ".ap", ap):
		return
	if pad:
		await _pad(JOY_BUTTON_B)
	else:
		await press(KEY_ESCAPE)
	check(tag + ".release", view.is_visible_in_tree() and not root.gui_get_focus_owner(), true)
	fitted.append_array([true, _ap.time_s])
	_steady(tag + ".selected", fitted)
	await _reach(help, [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN,
		JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP])
	if not await _activate(tag + ".help", help):
		return
	check(tag + ".done", _focused(help) and help.text == "Done" and view.get_node("ForecastHelp").is_visible_in_tree(), true)
	_steady(tag + ".shown", fitted)
	var available := scale.is_visible_in_tree() and not scale.disabled and scale.text == "All worlds"
	check(tag + ".all_worlds_at_fit", available, true)
	if not available:
		return
	_local_hints(tag, help)
	check(tag + ".local", worlds.points.is_empty() and not chart.get_node("PlanetTracks").is_visible_in_tree()
		and not orra.is_visible_in_tree() and not worlds.get_node("Skein").is_visible_in_tree(), true)
	await _next()
	check(tag + ".scale_focus", _focused(scale), true)
	if not pad:
		await capture("world_keys_help")
	await _next()
	check(tag + ".atlas_focus", _focused(atlas), true)
	await _next(true)
	check(tag + ".atlas_back", _focused(scale), true)
	await _next(true)
	if not await _activate(tag + ".close", help):
		return
	check(tag + ".hidden", help.text == "Help" and not scale.is_visible_in_tree() and view.get_node("Clear").is_visible_in_tree(), true)
	# Done no longer diverts Tab or Down to the temporary Scale control.
	await _next()
	check(tag + ".ordinary", _focused(view.get_node("Clear") if pad else atlas), true)
	await _next(true)
	check(tag + ".ordinary_back", _focused(help), true)
	_steady(tag + ".closed", fitted)
	if not await _activate(tag + ".reopen", help):
		return
	await _next()
	_steady(tag + ".before_scale", fitted)
	if not await _activate(tag + ".scale", scale):
		return
	var system := _camera()
	var star := _screen(System.state("star", chart.coast.world_s, "vela"))
	check(tag + ".framed", chart.zoom < fitted[0] and star.distance_to(view.plot_rect.get_center()) < 1.0
		and _placed(worlds, "orra") and chart.get_node("PlanetTracks").is_visible_in_tree(), true)
	check(tag + ".retained", _focused(scale) and scale.text == "Vela system", true)
	var wide_help: String = view.get_node("MotionHelp").text + view.get_node("ForecastHelp").text
	check(tag + ".cue_retired", "all worlds" not in (wide_help + help.accessibility_description).to_lower(), true)
	await _next()
	_steady(tag + ".wide", system)
	if not pad:
		await capture("world_keys_wide")
	if not await _activate(tag + ".orra", orra):
		return
	var page = deck.pages.current
	check(tag + ".transfer", page != null and page.name == "Atlas" and page.is_visible_in_tree()
		and page.target_id == "orra" and page.console.section == "Transfer" and page.solution.is_empty(), true)
	_steady(tag + ".atlas", system)
	var back: Button = page.console.get_node("Back") if page else null
	check(tag + ".handoff", back != null and _focused(back), true)
	if pad:
		await capture("world_keys_transfer")
		await _pad(JOY_BUTTON_B)
	else:
		await press(KEY_ESCAPE)
	await process_frame
	check(tag + ".back", deck.pages.current == null and view.is_visible_in_tree() and orra.is_visible_in_tree(), true)
	_steady(tag + ".return", system)
	if not pad:
		await capture("world_keys_return")
		await _revisit(orra, system)
		await _enter_handoff(orra, system)
	else:
		await _via_study(orra, system)


# Gravity study hides the Console but keeps the same Atlas visit. Its
# own Back button and the one on the underlying page are distinct.
func _via_study(orra: Button, system: Array) -> void:
	const TAG := "world_keys.study"
	_pad_route = false
	await _reach(orra, [])
	if not await _activate(TAG + ".orra", orra):
		return
	var page = deck.pages.current
	var back: Button = page.console.get_node("Back") if page else null
	var ready: bool = back != null and _focused(back) and page.target_id == "orra" and page.console.section == "Transfer"
	check(TAG + ".visit", ready, true)
	if not ready:
		return
	var calls := []
	var record := func(): calls.append(true)
	page.back.connect(record)
	await click("Range/Atlas/Console/Gravity")
	await process_frame
	var inner := page.get_node_or_null("Gravity/Back") as Button
	var nested := inner != null and _focused(inner) and not back.is_visible_in_tree()
	check(TAG + ".inner", nested, true)
	if nested:
		await _pad(JOY_BUTTON_B)
	check(TAG + ".local", deck.pages.current == page and calls.is_empty() and not back.is_visible_in_tree(), true)
	if deck.pages.current == page and not back.is_visible_in_tree():
		await press(KEY_ESCAPE)
		await process_frame
	check(TAG + ".restored", deck.pages.current == page and _focused(page.console.get_node("Gravity")), true)
	await _reach(back, [])
	check(TAG + ".focus", _focused(back), true)
	if _focused(back):
		await _pad(JOY_BUTTON_B)
		await process_frame
	page.back.disconnect(record)
	check(TAG + ".once", calls.size(), 1)
	check(TAG + ".back", deck.pages.current == null and view.is_visible_in_tree() and orra.is_visible_in_tree(), true)
	_steady(TAG + ".return", system)


# The same Atlas is reused. Check its ordinary A action on the next
# visit, without pressing a substitute if the visible focus is missing.
func _revisit(orra: Button, system: Array) -> void:
	const TAG := "world_keys.accept"
	await _reach(orra, [])
	if not await _activate(TAG + ".orra", orra):
		return
	var page = deck.pages.current
	var back: Button = page.console.get_node("Back") if page else null
	var ready: bool = back != null and _focused(back) and page.target_id == "orra" and page.console.section == "Transfer"
	check(TAG + ".focus", ready, true)
	var calls := []
	if ready:
		var record := func(): calls.append(true)
		page.back.connect(record)
		await _pad(JOY_BUTTON_A)
		await process_frame
		page.back.disconnect(record)
	check(TAG + ".once", calls.size(), 1)
	check(TAG + ".back", deck.pages.current == null and view.is_visible_in_tree() and orra.is_visible_in_tree(), true)
	_steady(TAG + ".return", system)


# On a delayed frame, a second ordinary down can reach the button
# that just gained focus. Only a fresh tap may activate that button.
func _key_edge(code: Key, down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = down
	root.push_input(key, true)


func _enter_handoff(orra: Button, system: Array) -> void:
	const TAG := "world_keys.enter"
	await _reach(orra, [])
	var origin := _focused(orra)
	check(TAG + ".origin", origin, true)
	if not origin:
		return
	var frame := Engine.get_process_frames()
	_key_edge(KEY_ENTER, true)
	var page = deck.pages.current
	var back: Button = page.console.get_node("Back") if page else null
	var ready: bool = back != null and _focused(back) and page.target_id == "orra" and page.console.section == "Transfer"
	check(TAG + ".opened", ready, true)
	if not ready:
		_key_edge(KEY_ENTER, false)
		return
	var calls := []
	var record := func(): calls.append(true)
	page.back.connect(record)
	_key_edge(KEY_ENTER, true)
	check(TAG + ".held", _focused(back) and calls.is_empty(), true)
	_key_edge(KEY_ENTER, false)
	var stayed: bool = deck.pages.current == page and _focused(back) and calls.is_empty()
	check(TAG + ".released", stayed, true)
	if stayed:
		_key_edge(KEY_ENTER, true)
		_key_edge(KEY_ENTER, false)
	check(TAG + ".frame", Engine.get_process_frames(), frame)
	await process_frame
	page.back.disconnect(record)
	check(TAG + ".once", calls.size(), 1)
	check(TAG + ".back", deck.pages.current == null and view.is_visible_in_tree() and orra.is_visible_in_tree(), true)
	_steady(TAG + ".return", system)


func _wheel_return() -> void:
	const TAG := "world_keys.wheel"
	await _start(TAG)
	var ap: Button = view.get_node("Events/AP")
	var pe: Button = view.get_node("Events/PE")
	await click(WIDE + "Events/AP")
	check(TAG + ".selected", chart.pinned and chart.probe == _ap, true)
	var steps := 0
	var orra: Dictionary = System.state("orra", chart.coast.world_s, "vela")
	# Stop on the first visible Orra. A missed link must also terminate
	# if the world shrinks to the centre pixel or zoom stops changing.
	while not view.get_node("Worlds/Orra").is_visible_in_tree() and _screen(orra).distance_to(view.plot_rect.get_center()) > 1.0:
		var zoom: float = chart.zoom
		await _wheel(-1)
		if chart.zoom >= zoom:
			break
		steps += 1
	check(TAG + ".wide", view.get_node("Worlds/Orra").is_visible_in_tree() and not ap.is_visible_in_tree()
		and not pe.is_visible_in_tree() and chart.pinned and chart.probe == _ap, true)
	# A normal wheel gesture keeps the selected event. Fit would clear it.
	await _wheel(steps)
	check(TAG + ".direct", not view.get_node("Worlds").is_visible_in_tree() and ap.is_visible_in_tree()
		and pe.is_visible_in_tree() and not ap.disabled and not pe.disabled, true)
	var local := _camera()
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check(TAG + ".pe", _focused(pe), true)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	check(TAG + ".ap", _focused(ap), true)
	_steady(TAG + ".back", local)


func _ground_handoff() -> void:
	# The wheel route left AP pinned at local scale. Open Help again,
	# then change frame and navigate before the next idle refresh.
	_pad_route = false
	await press(KEY_ESCAPE)
	var help: Button = view.get_node("Help")
	var scale: Button = view.get_node("Worlds/Scale")
	var atlas: Button = chart.get_node("System")
	await _reach(help, [])
	if not await _activate("world_keys.ground.help", help):
		return
	var ready: bool = _focused(help) and help.text == "Done" and scale.is_visible_in_tree() and chart.pinned and chart.probe == _ap
	check("world_keys.ground.ready", ready, true)
	if not ready:
		return
	_key_now(KEY_C)
	_key_now(KEY_TAB)
	var focus := root.gui_get_focus_owner()
	var owner := String(focus.name) if focus else ""
	var shown := scale.is_visible_in_tree()
	# A stale focus owner must never receive a substitute Enter.
	if chart.tracking and not deck.pages.current and _focused(atlas):
		_key_now(KEY_ENTER)
	var page = deck.pages.current
	var opened: bool = page != null and page.name == "Atlas" and page.is_visible_in_tree()
	check("world_keys.ground.handoff", [chart.tracking, chart.pinned, owner, shown, opened], [true, false, "System", false, true])
	if page:
		await press(KEY_ESCAPE)
	await process_frame
	check("world_keys.ground.return", not deck.pages.current and view.is_visible_in_tree()
		and chart.tracking and not chart.pinned and not scale.is_visible_in_tree(), true)
	check("world_keys.ground.passive", app.session.snapshot() == _flight and app.session.line.burns().snapshot() == _queue
		and deck.rate == 0.0 and not deck.busy(), true)


# On a fresh pad a misrouted Enter fires a stage. On changing the camera
# while All worlds has keyboard focus, Done must take back the next press.
func _retire_scale(tag: String, key: Key, wait: bool, overlap := false) -> void:
	_pad_route = false
	await _pad_scene(tag)
	await press(KEY_M)
	var help: Button = view.get_node("Help")
	var scale: Button = view.get_node("Worlds/Scale")
	await _reach(help, [])
	if not await _activate(tag + ".help", help):
		return
	await press(KEY_TAB)
	var line = app.session.line
	var ready: bool = _focused(scale) and help.text == "Done" and not chart.tracking and not deck.pages.current \
		and line.clock_s == 0.0 and line.active().state.stage == 0 and deck.rate == 0.0
	check(tag + ".ready", ready, true)
	if not ready:
		return
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var start := Engine.get_process_frames()
	if overlap:
		# The next action can arrive before C is released. FlightView
		# dispatches it directly, before ordinary GUI focus traversal.
		var calls := []
		help.pressed.connect(func(): calls.append("Help"))
		scale.pressed.connect(func(): calls.append("Scale"))
		_key_edge(KEY_C, true)
		_key_edge(key, true)
		_key_edge(KEY_C, false)
		_key_edge(key, false)
		check(tag + ".target", calls, ["Help"])
	else:
		_key_now(KEY_C)
		if wait:
			await process_frame
	check(tag + ".gap", Engine.get_process_frames() - start, int(wait))
	check(tag + ".focus", [chart.tracking, scale.is_visible_in_tree(), _focused(help)], [true, false, true])
	if not overlap:
		_key_now(key)
	check(tag + ".passive", [deck.rate, line.active().state.stage, line.clock_s, app.session.snapshot() == before],
		[0.0, 0, 0.0, true])
	check(tag + ".done", help.text, "Help")


# Both outside columns can be occupied after zooming around a point
# off the orbit centre. Readers still need the path under the old button.
func _path_clearance() -> void:
	const TAG := "world_keys.path"
	await _start(TAG)
	await _wheel(4, Vector2(640, 397))
	var zoom: float = chart.zoom
	var scale: Button = view.get_node("Worlds/Scale")
	await click(WIDE + "Help")
	await process_frame
	var rect := scale.get_global_rect()
	check(TAG + ".shown", zoom > 2.0 and chart.zoom == zoom and not chart.pinned and scale.is_visible_in_tree()
		and scale.text == "All worlds" and not scale.disabled and view.plot_rect.encloses(rect), true)
	check(TAG + ".clear", _outside_path(rect), true)
	var point := Vector2(136, 96)
	await _point(point)
	await _mouse(point, true)
	await _mouse(point, false)
	await process_frame
	check(TAG + ".pin", chart.zoom == zoom and chart.pinned and not chart.probe.is_empty() and chart.probe.time_s > 0.0, true)
	check(TAG + ".passive", deck.rate == 0.0 and not deck.busy() and app.session.snapshot() == _flight
		and app.session.line.burns().snapshot() == _queue, true)


func _reading_frame() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# Require new letter strokes in all three spans, away from the panel outline.
func _reading_ink(rect: Rect2, text: String, words: Array, idle: Image, hover: Image, focus: Image) -> bool:
	var font := ThemeDB.fallback_font
	for word in words:
		var prefix := text.left(text.find(word))
		var left := int(rect.position.x + 16 + font.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
		var right := left + int(font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
		var seen := false
		for y in range(int(rect.position.y) + 4, int(rect.end.y) - 4):
			for x in range(left, right):
				if idle.get_pixel(x, y).get_luminance() < 0.5 and hover.get_pixel(x, y).get_luminance() > 0.5 \
						and focus.get_pixel(x, y).get_luminance() > 0.5:
					seen = true
					break
			if seen:
				break
		if not seen:
			return false
	return true


# Reuse the unpinned Atlas return. Pan across the right-side reading slots,
# then inspect the AP label by pointer and keyboard with Help still open.
func _reading_clearance() -> void:
	const TAG := "world_keys.reading"
	const Legend = preload("res://client/projection/legend.gd")
	await press(KEY_C)
	await process_frame
	var events = view.get_node("Events")
	var ap: Button = events.get_node("AP")
	var scale: Button = view.get_node("Worlds/Scale")
	check(TAG + ".fit", view.is_visible_in_tree() and not chart.tracking and not chart.pinned
		and chart.zoom == 1.0 and chart._pan == Vector2.ZERO and chart._spin == Vector2.ZERO
		and chart.markers.get("AP") == _ap and view.get_node("Help").text == "Help", true)
	await click(WIDE + "Help")
	var start := Vector2(400, 200)
	var delta := Vector2(355, 0)
	await _point(start)
	await _mouse(start, true)
	await _move(start + delta, delta)
	await _mouse(start + delta, false)
	await _point(Vector2(354, 141))
	var camera := scale.get_global_rect()
	var pan: Vector2 = chart._pan
	check(TAG + ".drag", (pan * view._factor).distance_to(delta) < 1.0 and chart._drag == MOUSE_BUTTON_NONE
		and view.get_node("Help").text == "Done" and scale.is_visible_in_tree() and not scale.disabled
		and scale.text == "All worlds" and camera.has_area() and view.plot_rect.encloses(camera)
		and not ap.is_hovered() and not ap.has_focus(), true)
	var idle := await _reading_frame()
	await _point(ap.get_global_rect().get_center())
	check(TAG + ".hover", root.gui_get_hovered_control() == ap and ap.is_hovered()
		and ap.is_visible_in_tree() and not ap.disabled and not chart.pinned, true)
	var words := ["Apoapsis", Legend.delay(_ap.time_s), Legend.distance(_ap.altitude_m)]
	var text: String = "%s    %s    ·    %s" % words
	var width := ceilf(ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) + 32
	var box: Rect2 = events._reading_rect(width)
	box.position += events.global_position
	var fits: bool = box.size.x >= width and box.size.y == 38 and events.get_global_rect().encloses(box)
	check(TAG + ".room", fits, true)
	check(TAG + ".clear", scale.is_visible_in_tree() and scale.get_global_rect() == camera
		and not camera.grow(6).intersects(box), true)
	var hover := await _reading_frame()
	await _point(Vector2(354, 141))
	await _reach(ap, [])
	check(TAG + ".focus", _focused(ap) and not ap.is_hovered() and not chart.pinned
		and scale.is_visible_in_tree() and scale.get_global_rect() == camera, true)
	var focus := await _reading_frame()
	if _focused(ap):
		await press(KEY_ESCAPE)
	await process_frame
	check(TAG + ".released", view.is_visible_in_tree() and not deck.pages.current and not root.gui_get_focus_owner()
		and not ap.is_hovered() and scale.is_visible_in_tree() and scale.get_global_rect() == camera
		and chart._drag == MOUSE_BUTTON_NONE and not chart.tracking and not chart.pinned
		and chart.zoom == 1.0 and chart._pan == pan and chart._spin == Vector2.ZERO
		and chart.markers.get("AP") == _ap, true)
	if DisplayServer.get_name() != "headless":
		var after := await _reading_frame()
		check(TAG + ".ink", fits and _reading_ink(box, text, words, idle, hover, focus)
			and idle.get_region(Rect2i(box)).get_data() == after.get_region(Rect2i(box)).get_data(), true)
		var clear: bool = camera.has_area() and view.plot_rect.encloses(camera)
		for frame in [hover, focus, after]:
			clear = clear and idle.get_region(Rect2i(camera)).get_data() == frame.get_region(Rect2i(camera)).get_data()
		check(TAG + ".button", clear, true)
	var fleet = app.session.line
	check(TAG + ".passive", fleet.clock_s == 420.0 and fleet.active().state.tick == 50400
		and fleet.active().state.stage == _stage
		and deck.rate == 0.0 and not deck.busy() and not fleet.burns().active()
		and fleet.burns().snapshot() == _queue and app.session.snapshot() == _flight, true)


func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://reports")
	await _route("world_keys.keyboard", false)
	await _route("world_keys.pad", true)
	await _wheel_return()
	await _ground_handoff()
	await _reading_clearance()
	await _path_clearance()
	await _retire_scale("world_keys.scale_enter", KEY_ENTER, false)
	await _retire_scale("world_keys.scale_space", KEY_SPACE, true)
	await _retire_scale("world_keys.held_enter", KEY_ENTER, false, true)
	await _retire_scale("world_keys.held_space", KEY_SPACE, false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
