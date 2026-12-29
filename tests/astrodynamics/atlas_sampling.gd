extends "res://tests/astrodynamics/orbital_atlas.gd"
## Count actual samples inside each plot gesture, independent of machine speed.
const Reference = preload("res://core/astrodynamics/reference.gd")
const CLOCK := 420.0
const PIN := 420.125
const BURN := 180.0
const SPAN := 6400.125
const ORRA := ["target", "orra", "orra", -1, BURN]
const SYSTEM := ["system", "star", "orra", -1, BURN]
const PEER := ["target", "vela", "peer-0", 0, PIN]
var actor: Craft
var guest: Craft
var queue: Queue
var source := []
var edges := []


class ObservedAtlas:
	extends "res://client/atlas/atlas.gd"
	var samples := []

	func view() -> Array:
		return [frame_mode, focus_id, target_id, target_index, cursor_s]

	func forecasts() -> Array:
		return [coast, prediction()] + peer_paths

	func _sample() -> void:
		super._sample()
		samples.append(view())


func _settle() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		await process_frame
	else:
		await RenderingServer.frame_post_draw


func _snapshot() -> Array:
	return [actor.snapshot(), queue.snapshot(), guest.snapshot() if guest else {}]


func _present(tag: String, frame: String) -> void:
	queue = Queue.new()
	actor.reference = Reference.new(CLOCK)
	var burn := {"epoch_s": BURN, "forward_mps": 12.0, "outward_mps": 0.0, "normal_mps": 0.0}
	check(tag + ".draft", queue.command(actor, "add", burn) and not queue.active(), true)
	source = _snapshot()
	atlas.present(actor, [guest] if guest else [], CLOCK, queue, false, {actor: 3, guest: 7} if guest else {})
	await process_frame
	await type_number("Span", String.num(SPAN, 3))
	await type_number("Time", String.num(PIN, 3))
	await click(frame)
	await _settle()


func _chart() -> Array:
	var plot = atlas.plot
	return [plot.basis, plot.scale_px, plot._center, plot.bodies, atlas.rows, atlas.marks, atlas.nearest].duplicate(true)


func _tracks() -> Array:
	var paths := []
	for row in atlas.rows:
		var points: Array = row.points
		var valid := points.all(func(p): return p.frame == atlas.focus_id and p.epoch_s == CLOCK + p.time_s)
		paths.append([row.role, row.get("index", -1), row.primary, valid, points.size(),
			points.front().time_s if points else null, points.back().time_s if points else null])
	return paths


func _result(tag: String, expected: Array) -> void:
	var full: bool = expected == SYSTEM
	var primary := "vela" if guest else "orra"
	var pin := PIN if guest else BURN
	check(tag + ".view", atlas.view(), expected)
	check(tag + ".pin", [atlas.pinned, atlas.delay_s(), atlas.get_node("Console/Time").text,
		atlas.span_s, atlas.end_s], [true, pin, String.num(pin, 4), SPAN, SPAN])
	var key: Variant = atlas.get_node("Console/Destination").get_selected_metadata()
	if guest:
		check(tag + ".peer_target", key is int and key == 0 and atlas.target_peer() == guest
			and atlas.target() == atlas.peer_paths[0] and not atlas.selects_body("peer-0") and atlas.flight_number(0) == 7, true)
	else:
		check(tag + ".body_target", key is String and key == "orra" and atlas.selects_body(key) and atlas.target_peer() == null, true)
	var coast_end: float = SPAN if full else atlas.coast.legs[0].coast.period_s
	var plan_end: float = SPAN if full else BURN + atlas.proposed.legs[1].coast.period_s
	var paths := [["coast", -1, primary, true, 217, 0.0, coast_end],
		["plan", -1, primary, true, 217, 0.0, BURN], ["plan", -1, primary, true, 217, BURN, plan_end]]
	if guest:
		paths.push_front(["peer", 0, primary, true, 91, 0.0, atlas.peer_paths[0].legs[0].coast.period_s])
	check(tag + ".tracks", _tracks(), paths)
	check(tag + ".marks", atlas.marks.any(func(m): return (m.kind == "BURN" and m.primary == primary
		and m.frame == expected[1] and m.time_s == BURN and m.epoch_s == CLOCK + BURN)), true)
	var near: Dictionary = atlas.nearest
	check(tag + ".nearest", [near.get("primary"), near.get("time_s"), near.get("epoch_s")], [primary, 0.0, CLOCK])
	check(tag + ".distance", near.get("distance_m"), 950000.0 if guest else 770000.0, 0.001)
	var plot = atlas.plot
	check(tag + ".camera", plot._ink._overview == full and plot.bodies.size() == 4
		and plot.bodies.all(func(b): return b.frame == expected[1] and b.epoch_s == CLOCK + pin)
		and plot.bodies.any(func(b): return (b.id == expected[1] and b.at == plot.project(F.ZERO)
			and b.inside and (full or b.radius > 100.0))), true)
	check(tag + ".clock", [atlas.clock_s, atlas.coast.world_s, atlas.proposed.world_s, actor.solved_epoch_s(),
		actor.state.tick, atlas.running], [CLOCK, CLOCK, CLOCK, CLOCK, 0, false])
	check(tag + ".flight", source == _snapshot() and atlas.ship == actor and not queue.active()
		and atlas.reading.nodes == source[1].nodes and atlas.prediction() == atlas.proposed
		and atlas.proposed.burns.size() == 1 and atlas.can_scan() and not atlas.working(), true)
	check(tag + ".commands", receipts, [])


func _observe(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		edges.append([event.pressed, event.double_click, event.position])


func _edge(point: Vector2, down: bool, twice := false) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position = atlas.plot.global_position + point
	mouse.global_position = mouse.position
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	mouse.pressed = down
	mouse.double_click = twice
	root.push_input(mouse, true)


func _gesture(tag: String, before: Array, target: Array, change: bool) -> void:
	var plot = atlas.plot
	var point := Vector2(581, 114)
	if guest:
		point = plot.project(atlas.peer_paths[0].at(0.0, "vela").position_m).round()
	var original: Array = atlas.forecasts()
	atlas.samples.clear()
	edges.clear()
	move(plot.global_position + point)
	await _settle()
	check(tag + ".motion", root.gui_get_hovered_control() == plot and atlas.view() == before
		and atlas.pinned and atlas.samples.is_empty() and atlas.forecasts() == original, true)
	var expected_edges := []
	if guest:
		# A normal release would already select the peer. Exercise the
		# flagged press independently while the target is still Skein.
		var key: Variant = plot._ink.pick(point, false)
		check(tag + ".square", key is int and key == 0 and atlas.plots_peer(0), true)
	else:
		# The burn diamond shares a pixel with Orra in All worlds.
		# Release pins the burn. Only the second press should focus Orra.
		check(tag + ".aim", plot._ink.pick(point, false) == null and plot._ink.pick(point) == "orra"
			and plot._ink.diamond_time(point) == BURN and plot._nearest(point) == BURN, true)
		_edge(point, true)
		check(tag + ".down", atlas.view() == before and plot._pressed == MOUSE_BUTTON_LEFT and atlas.samples.is_empty(), true)
		_edge(point, false)
		await _settle()
		expected_edges = [[true, false, point], [false, false, point]]
		check(tag + ".pin_burn", atlas.view() == ["system", "star", before[2], -1, BURN] and atlas.pinned
			and plot._ink.pick(point) == "orra" and plot._nearest(point) == BURN
			and atlas.samples.is_empty() and atlas.forecasts() == original, true)
	_edge(point, true, true)
	check(tag + ".samples", atlas.samples, [target])
	var rebuilt: Array = atlas.forecasts()
	var changed := []
	for i in rebuilt.size():
		changed.append(rebuilt[i] != original[i] if i < original.size() else null)
	check(tag + ".forecasts", changed, [change, change, change] if guest else [change, change])
	check(tag + ".press", atlas.view() == target and plot._pressed == MOUSE_BUTTON_NONE, true)
	atlas.samples.clear()
	_edge(point, false)
	await _settle()
	check(tag + ".edges", edges, expected_edges + [[true, true, point], [false, false, point]])
	check(tag + ".release", atlas.samples.is_empty() and atlas.forecasts() == rebuilt and atlas.console.section == "Orbit", true)
	_result(tag, target)


func _control(tag: String, id: String, expected: Array) -> void:
	var original: Array = atlas.forecasts()
	atlas.samples.clear()
	await click(id)
	await _settle()
	check(tag + ".samples", atlas.samples, [expected])
	check(tag + ".reuse", atlas.forecasts() == original, true)
	_result(tag, expected)


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	atlas = ObservedAtlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.plot.gui_input.connect(_observe)
	atlas.plan_requested.connect(func(_t, _p): receipts.append("plan"))
	atlas.proposal_requested.connect(func(_o): receipts.append("review"))
	atlas.advance.connect(func(_t): receipts.append("advance"))
	atlas.play_requested.connect(func(_p): receipts.append("play"))
	atlas.back.connect(func(): receipts.append("back"))

	var library := Library.new()
	library.example("dart")
	actor = Craft.new()
	var pose := {"environment": Reference.System.environment("orra"), "position_m": [0.0, 770000.0, 0.0],
		"velocity_mps": [0.0, 0.0, -sqrt(7.0e11 / 770000.0)]}
	check("sampling.craft", actor.configure(library.bench.resolved(), pose), true)
	actor.stage()
	await _present("sampling.body", "System")
	await _gesture("sampling.changed", ["system", "star", "vela", -1, PIN], ORRA, true)
	var focused := _chart()
	await _control("sampling.system", "System", SYSTEM)
	await _control("sampling.focus", "Focus", ORRA)
	check("sampling.focus.match", _chart() == focused, true)
	await click("System")
	await type_number("Time", String.num(PIN, 3))
	await _settle()
	await _gesture("sampling.repeat", ["system", "star", "orra", -1, PIN], ORRA, false)
	check("sampling.repeat.match", _chart() == focused, true)

	actor = vehicle(1750000.0, 0.0)
	guest = vehicle(2700000.0, deg_to_rad(9.0))
	guest.reference = Reference.new(CLOCK)
	await _present("sampling.peer", "Moons")
	await _gesture("sampling.peer", ["moons", "vela", "skein", -1, PIN], PEER, true)
	focused = _chart()
	await _control("sampling.companion", "Focus", PEER)
	check("sampling.companion.match", _chart() == focused, true)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
