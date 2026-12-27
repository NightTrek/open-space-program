extends SceneTree
## Replay the actual chart and flight chooser on a paused, synthetic range.
const Traffic = preload("res://tools/benchmarks/chart/traffic.gd")
const Meter = preload("res://tools/benchmarks/chart/meter.gd")
const Workshop = preload("res://core/flightline/workshop.gd")
const TARGETS := [Vector2i(800, 500), Vector2i(1280, 800)]
const ACTIONS := ["idle", "zoom", "drag", "pin", "select"]
const SHIFT := Vector2(12, 6)
const ANCHOR := 4  # Near the leading group, so zooming keeps the crowd in view.
const PIXEL_ERROR := 0.02  # Same logical pixel check as tests/projection_ui.gd.

class Deck extends "res://client/flightline/deck.gd":
	func _init() -> void:
		# Deck allocates its stock chart before _ready parents the three layers.
		# Free the unattached nodes too when substituting the timed subclass.
		chart._world.free()
		chart._plot.free()
		chart._legend.free()
		chart.free()
		chart = Meter.new()


var view := SubViewport.new()
var deck := Deck.new()
var chart: Meter = deck.chart
var session := Workshop.new()
var rendered := false
var checks := 0
var failures := []
var context := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		var issue := context + "." + message
		if issue not in failures:
			failures.append(issue)
			print("FAIL ", issue)


func _frame() -> void:
	if rendered:
		await RenderingServer.frame_post_draw
	else:
		await process_frame


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		view.push_input(event, true)


func _button(at: Vector2, kind: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = kind
	event.pressed = down
	root.push_input(event, true)


func _click(at: Vector2) -> void:
	_button(at, MOUSE_BUTTON_LEFT, true)
	_button(at, MOUSE_BUTTON_LEFT, false)


func _control(path: String) -> void:
	_click(deck.get_node(path).get_global_rect().get_center())


func _drag(at: Vector2, delta: Vector2) -> void:
	_button(at, MOUSE_BUTTON_LEFT, true)
	var event := InputEventMouseMotion.new()
	event.position = at + delta
	event.relative = delta
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)
	_button(event.position, MOUSE_BUTTON_LEFT, false)


func _selected(ships: Array, piece: int) -> bool:
	var line := session.line
	return line.focus == piece and line.current().id == 1 and line.active() == ships[piece] \
		and chart._ship == line.active() and chart.coast.initial.position_m == ships[piece].state.position_m \
		and chart.traces.size() == ships.size()


func _keyboard(ships: Array) -> void:
	_key(KEY_C)
	_check(chart.tracking and _selected(ships, 0), "ground_track")
	_key(KEY_C)
	_check(not chart.tracking and _selected(ships, 0), "inertial")
	_control("Flights")
	_check(deck.get_node("Report").visible, "open_flights")
	_key(KEY_ESCAPE)
	_check(not deck.get_node("Report").visible and _selected(ships, 0), "dismiss_flights")
	_control("Flights")
	# Start at the current row. A real Tab and Enter choose its neighbour.
	var first: Button = deck.get_node("Report/Focus0")
	var next: Button = deck.get_node("Report/Focus1")
	_check(next.text.contains(ships[1].state.name), "label")
	first.grab_focus()
	_key(KEY_TAB)
	_check(view.gui_get_focus_owner() == next, "next_row")
	_key(KEY_ENTER)
	_check(_selected(ships, 1) and not deck.get_node("Report").visible, "activate")
	_control("Flights")
	_control("Report/Focus0")
	_check(_selected(ships, 0), "restore_selection")


func _act(action: String, forward: bool, at: Vector2) -> void:
	match action:
		"zoom":
			_button(at, MOUSE_BUTTON_WHEEL_UP if forward else MOUSE_BUTTON_WHEEL_DOWN, true)
		"drag":
			_drag(at, SHIFT if forward else -SHIFT)
		"pin":
			_click(at)
		"select":
			# The chart pins times on the selected trajectory. Switching
			# spacecraft is a separate operation in the real Flights list.
			_control("Flights")
			_control("Report/Focus1" if forward else "Report/Focus0")


func _stage(action: String, ships: Array, warmup: int, samples: int) -> Dictionary:
	chart.frame_all()
	var points: Array = chart.traces[0].points
	var anchor: Dictionary = points[ANCHOR]
	var origin := chart.project(anchor)
	if action in ["drag", "pin"]:
		for i in 2:
			_button(origin + chart.global_position, MOUSE_BUTTON_WHEEL_UP, true)
		_check(is_equal_approx(chart.zoom, 1.21 * 1.21), action + ".zoom")
	_check(chart.PLOT.has_point(origin), action + ".visible_anchor")
	await _frame()
	var views := []
	var metrics := {}
	var frames := []
	for i in warmup + samples:
		var forward := i % 2 == 0
		var point: Dictionary = points[ANCHOR + 3] if action == "pin" and forward else anchor
		var at := chart.project(point) + chart.global_position
		chart.reset_costs()
		var start := Time.get_ticks_usec()
		_act(action, forward, at)
		var input_us := Time.get_ticks_usec() - start
		await _frame()
		var elapsed_ms := (Time.get_ticks_usec() - start) * 0.001
		if rendered and i >= warmup:
			frames.append(elapsed_ms)
			chart.costs.input_us = input_us
			for key in chart.costs:
				if not metrics.has(key):
					metrics[key] = []
				metrics[key].append(chart.costs[key])
		var piece := 1 if action == "select" and forward else 0
		_check(_selected(ships, piece), action + ".selected_id")
		if action == "zoom":
			_check(is_equal_approx(chart.zoom, 1.21 if forward else 1.0), "wheel")
		if action != "select":
			var expected := origin + SHIFT if action == "drag" and forward else origin
			_check(chart.project(anchor).distance_to(expected) < PIXEL_ERROR, action + ".world_anchor")
		if action == "pin":
			_check(chart.pinned and not chart.probe.is_empty() and
				chart.F.norm(chart.F.add(chart.probe.position_m, point.position_m, -1.0)) < PIXEL_ERROR * chart.metres_per_pixel,
				"pin.world_position")
		if i in [warmup, warmup + 1]:
			var visible := chart.visible_counts()
			visible.merge({"zoom": chart.zoom, "flight": session.line.current().id,
				"piece": session.line.focus, "label": session.line.active().state.name})
			if visible not in views:
				views.append(visible)
	var row := {"action": action, "views": views}
	if rendered:
		row.frame_ms = frames
		row.interval_ms = Traffic.summary(frames)
		row.cpu_us = {}
		for key in metrics:
			row.cpu_us[key] = Traffic.summary(metrics[key])
		if action in ["zoom", "drag", "select"]:
			_check(metrics.projection_us.max() > 0 and metrics.routes_us.max() > 0, action + ".timers")
	return row


func _scenario(size: Vector2i, group: String, warmup: int, samples: int) -> Dictionary:
	context = "%dx%d.%s" % [size.x, size.y, group]
	print("Replaying ", context)
	var ships := Traffic.build(group)
	_check(ships.size() >= 2, "traffic")
	if ships.size() < 2:
		return {}
	# One synthetic launch with nearby pieces, the same source Deck.refresh
	# uses for chart.present. Never write these synthetic states to a checkpoint.
	session.line.current().bodies = ships
	session.line.current().bind_flight_path()
	session.line.select(0, 0)
	var snapshots := ships.map(func(ship): return ship.snapshot())
	deck.present(session)
	await _frame()
	_check(_selected(ships, 0), "initial")
	var icons: int = chart.visible_counts().icons
	_check(icons > 0 and icons < ships.size() if group == "offscreen" else icons == ships.size(), "distribution")
	_keyboard(ships)
	var rows := []
	for action in ACTIONS:
		var row := await _stage(action, ships, warmup, samples)
		_check(row.has("views") and not row.views.is_empty(), action + ".complete")
		if group == "clustered":
			_check(row.views.all(func(reading): return reading.icons == ships.size()), action + ".cluster_visible")
		rows.append(row)
	_check(session.line.clock_s == 0.0 and ships.map(func(ship): return ship.snapshot()) == snapshots, "immutable")
	return {"viewport_px": [size.x, size.y], "group": group, "craft": ships.size(), "stages": rows}


func _run() -> void:
	rendered = DisplayServer.get_name() != "headless"
	var smoke := "--smoke" in OS.get_cmdline_user_args()
	var warmup := (2 if smoke else 12) if rendered else 0
	var samples := (8 if smoke else 120) if rendered else 2
	var result := {"workload": "chart/1", "os": OS.get_name(), "engine": Engine.get_version_info().string,
		"display": DisplayServer.get_name(), "status": "checks_only", "scenarios": [],
		"warmup_frames_per_action": warmup, "frames_per_action": samples}
	if rendered:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var adapter := RenderingServer.get_video_adapter_name().to_lower()
		var software := ["llvmpipe", "softpipe", "swiftshader", "lavapipe"].any(func(name): return name in adapter)
		result.merge({"renderer": RenderingServer.get_current_rendering_method(),
			"driver": RenderingServer.get_current_rendering_driver_name(),
			"adapter_class": "software" if software else "unverified",
			"vsync": DisplayServer.window_get_vsync_mode()})
		result.status = "smoke" if smoke else "measured"
	view.size_2d_override = Vector2i(1280, 800)
	view.size_2d_override_stretch = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var surface := SubViewportContainer.new()
	root.add_child(surface)
	surface.add_child(view)
	view.add_child(deck)
	deck.sky.hide()
	chart.show()
	_check(session.rollout(), "launch")
	for size in TARGETS:
		view.size = size
		surface.size = Vector2(size)
		surface.scale = Vector2(view.size_2d_override) / surface.size
		await _frame()
		_check(view.size == size and (not rendered or view.get_texture().get_size() == Vector2(size)), "viewport_size")
		for group in Traffic.GROUPS:
			var scenario := await _scenario(size, group, warmup, samples)
			_check(scenario.has("stages") and scenario.stages.size() == ACTIONS.size(), "complete")
			result.scenarios.append(scenario)
	result.checks = checks
	result.failures = failures
	if failures:
		result.status = "failed"
	print("BENCH ", JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)
