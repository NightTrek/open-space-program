extends SceneTree
## Exercise real chart gestures and control events. No direct mutation of
## a live plan is allowed when previewing, targeting or changing map focus.
const Atlas = preload("res://client/atlas/atlas.gd")
const Chart = preload("res://client/projection/chart.gd")
const Library = preload("res://core/drafting/library.gd")
const Craft = preload("res://core/rigid/craft.gd")
const Queue = preload("res://core/maneuvers/queue.gd")
const F = Craft.F
var count := 0
var failed := 0
var atlas
var receipts := []


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "ATLAS." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func vehicle(r: float, tilt: float) -> Craft:
	var l := Library.new()
	l.example("dart")
	var actor := Craft.new()
	var speed := sqrt(2.4e13 / r)
	var initial := {"position_m": [0.0, r, 0.0], "velocity_mps": [-speed * sin(tilt), 0.0, -speed * cos(tilt)]}
	if actor.configure(l.bench.resolved(), initial):
		actor.stage()
	return actor


func button(p: Vector2, key: MouseButton, press: bool, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = key
	event.pressed = press
	event.position = p
	event.double_click = twice
	root.push_input(event, true)


func click(id: String) -> void:
	var node = atlas.get_node("Console/" + id)
	var p: Vector2 = node.get_global_rect().get_center()
	button(p, MOUSE_BUTTON_LEFT, true)
	button(p, MOUSE_BUTTON_LEFT, false)
	await process_frame


func move(p: Vector2, delta := Vector2.ZERO) -> void:
	var event := InputEventMouseMotion.new()
	event.position = p
	event.relative = delta
	root.push_input(event, true)


func drag(p: Vector2, delta: Vector2, key: MouseButton) -> void:
	button(p, key, true)
	move(p + delta, delta)
	button(p + delta, key, false)


func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	atlas.keyboard(event)


func type_number(id: String, value: String) -> void:
	await click(id)
	var field: LineEdit = atlas.get_node("Console/" + id)
	field.select_all()
	for letter in value:
		var event := InputEventKey.new()
		event.keycode = letter.unicode_at(0)
		event.unicode = event.keycode
		event.pressed = true
		root.push_input(event, true)
		event.pressed = false
		root.push_input(event, true)
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	root.push_input(enter, true)
	enter.pressed = false
	root.push_input(enter, true)
	await process_frame


func capture(tag: String) -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(atlas.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + tag, frame.save_png("res://reports/atlas_" + tag + ".png"), OK)
	var bright := 0
	var shades := {}
	for y in range(90, 530, 2):
		for x in range(24, 895, 2):
			var color := frame.get_pixel(x, y)
			bright += int(color.get_luminance() > 0.48)
			shades[color.to_rgba32()] = true
	check("visible." + tag, bright > 20 and shades.size() > 140, true)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var actor := vehicle(1750000.0, 0.0)
	var other := vehicle(2070000.0, deg_to_rad(13.0))
	var queue := Queue.new()
	var chart := Chart.new()
	root.add_child(chart)
	var signals := []
	chart.system_requested.connect(func(): signals.append("system"))
	chart.present(actor)
	await process_frame
	var p: Vector2 = chart.get_node("System").get_global_rect().get_center()
	button(p, MOUSE_BUTTON_LEFT, true)
	button(p, MOUSE_BUTTON_LEFT, false)
	check("entry", signals, ["system"])
	chart.queue_free()
	await process_frame
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.plan_requested.connect(func(epoch, peer): receipts.append(["plan", epoch, peer]))
	atlas.proposal_requested.connect(func(offer): receipts.append(["proposal", offer]))
	atlas.advance.connect(func(dt): receipts.append(["coast", dt]))
	atlas.play_requested.connect(func(enabled): receipts.append(["play", enabled]))
	atlas.back.connect(func(): receipts.append(["back"]))
	var before := [actor.snapshot(), other.snapshot(), queue.snapshot()]
	atlas.present(actor, [actor, other], 451.2, queue, false)
	await process_frame
	check("active", atlas.primary, "vela")
	check("target", atlas.target_id, "skein")
	check("frame", atlas.focus_id, "vela")
	check("peers", atlas.peers == [other], true)
	check("period", atlas.end_s, actor.state.period_s, 1e-8)
	var picker: OptionButton = atlas.get_node("Console/Destination")
	check("flight.local", picker.get_item_text(4), "Flight 01   /   Dart")
	var ids := {actor: 23, other: 42}
	atlas.present(actor, [actor, other], 451.2, queue, false, ids)
	check("flight.stable", picker.get_item_text(4), "Flight 42   /   Dart")
	await capture("local")
	var plot = atlas.plot
	var origin: Vector2 = plot.global_position
	var row = atlas.coast.at(643.5, "vela")
	var point: Vector2 = plot.project(row.position_m) + origin
	move(point)
	check("hover", atlas.cursor_s, 643.5, 0.6)
	button(point, MOUSE_BUTTON_LEFT, true)
	button(point, MOUSE_BUTTON_LEFT, false)
	check("pinned", atlas.pinned, true)
	var selected: float = atlas.cursor_s
	var factor: float = plot.scale_px
	button(point, MOUSE_BUTTON_WHEEL_UP, true)
	button(point, MOUSE_BUTTON_WHEEL_UP, false)
	check("scale", plot.scale_px > factor, true)
	check("anchor", (plot.project(row.position_m) + origin).distance_to(point), 0, 0.05)
	var delta := Vector2(16, 25)
	drag(point, delta, MOUSE_BUTTON_LEFT)
	check("pan", (plot.project(row.position_m) + origin).distance_to(point + delta), 0, 0.05)
	drag(point, Vector2(79, -40), MOUSE_BUTTON_RIGHT)
	check("rotate", (plot.project(row.position_m) + origin).distance_to(point + delta) > 5.0, true)
	await click("Plan")
	check("plan", receipts.back()[0], "plan")
	check("epoch", receipts.back()[1], actor.state.elapsed_s + selected, 1e-6)
	await click("Advance")
	check("coast", receipts.back()[0], "coast")
	check("seconds", receipts.back()[1], selected, 1e-6)
	var ruler: Control = atlas.get_node("Console/Ruler")
	var from := ruler.get_global_rect().get_center()
	drag(from, Vector2(ruler.size.x * 0.125, 0), MOUSE_BUTTON_LEFT)
	check("drag.pin", atlas.pinned, true)
	check("drag.time", atlas.cursor_s, atlas.end_s * 0.625, 1e-5)
	await type_number("Time", "371.125")
	check("edit.time", atlas.cursor_s, 371.125, 1e-9)
	check("orbit.pin", atlas.orbit_snapshot().longitude_deg, 360.0 * 371.125 / actor.state.period_s, 1e-7)
	var light: Dictionary = plot.bodies.filter(func(body): return body.id == "vela").front()
	var inertial_time := 451.2 + 371.125
	check("sun.timestamp", light.get("epoch_s"), inertial_time, 1e-10)
	check("sun.origin", light.get("frame"), "vela")
	check("sun.velocity", light.get("velocity_mps"), Atlas.F.ZERO)
	check("sun.distance", light.get("sun_distance_m"), 2.0e10, 1e-5)
	check("sun.disc", light.get("sun_radius_rad"), asin(2.4e8 / 2.0e10), 1e-13)
	var angle := sqrt(1.6e18 / (2.0e10 ** 3)) * inertial_time
	var expected := [0.0, -cos(angle), sin(angle)]
	check("sun.angle", Atlas.F.norm(Atlas.F.add(light.sun, expected, -1.0)), 0.0, 1e-13)
	var ship_to_sun := Atlas.F.add(Atlas.F.scale(expected, 2.0e10), atlas.coast.at(371.125).position_m, -1.0)
	var direction := Atlas.F.scale(ship_to_sun, 1.0 / Atlas.F.norm(ship_to_sun))
	check("sun.ship", Atlas.F.norm(Atlas.F.add(light.get("ship_sun", Atlas.F.ZERO), direction, -1.0)), 0.0, 1e-13)
	var viewed: Vector3 = plot.basis.transposed() * Atlas.F.vector(expected)
	check("sun.right", viewed.x, Atlas.F.dot(expected, plot.x_axis), 1e-6)
	check("sun.up", viewed.y, Atlas.F.dot(expected, plot.y_axis), 1e-6)
	check("sun.depth", viewed.z, Atlas.F.dot(expected, plot.depth), 1e-6)
	press(KEY_N)
	check("key.epoch", receipts.back()[1], 371.125, 1e-9)
	await type_number("Span", "4630.125")
	check("edit.span", atlas.span_s, 4630.125, 1e-9)
	check("edit.end", atlas.end_s, 4630.125, 1e-9)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.shift_pressed = true
	wheel.position = point
	root.push_input(wheel, true)
	wheel.pressed = false
	root.push_input(wheel, true)
	check("wheel.span", atlas.span_s, 4630.125 * 1.22, 1e-6)
	await click("Time")
	var prior := receipts.size()
	press(KEY_SPACE)
	check("key.guard", receipts.size(), prior)
	press(KEY_ESCAPE)
	check("key.release", root.gui_get_focus_owner() is LineEdit, false)
	check("key.noleave", receipts.size(), prior)
	await click("Moons")
	check("moon.focus", atlas.focus_id, "vela")
	check("moon.fit", plot.get_rect().size.x > 800, true)
	await capture("moons")
	var skein: Dictionary = plot.bodies.filter(func(body): return body.id == "skein").front()
	var center: Vector2 = skein.at + origin
	button(center, MOUSE_BUTTON_LEFT, true, true)
	button(center, MOUSE_BUTTON_LEFT, false, true)
	check("target.focus", atlas.focus_id, "skein")
	check("target.identity", atlas.target_id, "skein")
	check("target.scale", plot.scale_px * 300000.0 > 140.0, true)
	await click("ViewEdge")
	check("view.edge", absf(Atlas.F.dot(plot.depth, atlas.coast.legs[0].coast.normal)), 0.0, 1e-6)
	await click("ViewPlane")
	check("view.plane", absf(Atlas.F.dot(plot.depth, atlas.coast.legs[0].coast.normal)), 1.0, 1e-6)
	await click("System")
	check("system.frame", atlas.focus_id, "star")
	var world: Dictionary = plot.bodies.filter(func(body): return body.id == "vela").front()
	var expected_v := [0.0, -sqrt(1.6e18 / 2.0e10) * sin(angle), -sqrt(1.6e18 / 2.0e10) * cos(angle)]
	check("sun.invariant", Atlas.F.norm(Atlas.F.add(world.sun, expected, -1.0)), 0.0, 1e-13)
	check("sun.moving", Atlas.F.norm(Atlas.F.add(world.get("velocity_mps", Atlas.F.ZERO), expected_v, -1.0)), 0.0, 1e-8)
	check("sun.relative", Atlas.F.norm(Atlas.F.add(world.get("ship_sun", Atlas.F.ZERO), direction, -1.0)), 0.0, 1e-13)
	check("system.distance", plot.scale_px * 2.5e10 < 440, true)
	await capture("system")
	await click("Local")
	await click("Target")
	picker.select(4)
	picker.item_selected.emit(4)
	check("peer.selected", atlas.target_peer() == other, true)
	check("peer.inclination", atlas.nodes.inclination_deg, 13.0, 1e-8)
	await click("AN")
	check("peer.pin", atlas.pinned, true)
	check("peer.time", atlas.cursor_s, atlas.nodes.ascending.time_s, 1e-7)
	await click("Plan")
	check("peer.plan", receipts.back().size() == 3 and receipts.back()[2] == other, true)
	await capture("target")
	var middle := vehicle(1830000.0, deg_to_rad(3.0))
	ids[middle] = 30
	atlas.present(actor, [actor, middle, other], 451.2, queue, false, ids)
	check("flight.identified", picker.get_item_text(picker.selected), "Flight 42   /   Dart")
	check("flight.ref", atlas.target_peer() == other, true)
	atlas.present(actor, [actor, other], 451.2, queue, false, ids)
	check("flight.retired", picker.get_item_text(picker.selected), "Flight 42   /   Dart")

	atlas.choose_target("skein")
	await click("Transfer")
	await click("Find")
	check("proposal", atlas.solution.get("ok"), true)
	check("proposal.legs", atlas.proposed.legs.any(func(leg): return leg.primary == "skein"), true)
	check("proposal.nodes", atlas.proposed.burns.size(), 2)
	await capture("transfer")
	await click("Earliest")
	press(KEY_ESCAPE)
	check("proposal.focus_only", atlas.solution.get("ok"), true)
	await click("Review")
	check("proposal.review", receipts.back()[0], "proposal")
	check("proposal.copy", receipts.back()[1].nodes == atlas.solution.nodes, true)
	await click("Refine")
	check("trial.started", atlas.working(), true)
	await click("Refine")
	check("trial.cancel", atlas.working(), false)
	await type_number("Earliest", "6742.125")
	check("trial.stale", atlas.solution, {})
	await click("Find")
	check("trial.delay", atlas.solution.nodes.front().epoch_s >= 6742.125, true)
	atlas.choose_target("orra")
	await click("Find")
	check("planet.solution", atlas.solution.get("ok"), true)
	check("planet.commands", atlas.solution.nodes.size(), 3)
	check("planet.frame", atlas.focus_id, "star")
	check("planet.exit", atlas.marks.any(func(it): return it.kind == "ESCAPE"), true)
	check("planet.ingress", atlas.marks.any(func(it): return it.kind == "ENCOUNTER"), true)
	check("planet.arrival", atlas.orbit_snapshot().primary, "orra")
	check("planet.correct", atlas.proposed.burns[1].primary, "star")
	check("planet.labels", atlas.marks.filter(func(it): return it.kind == "BURN").map(
		func(it): return it.get("title")), ["Depart", "Correct", "Capture"])
	var here: Vector2 = plot.project(atlas.coast.at(0.0, "star").position_m)
	check("planet.now", Rect2(Vector2.ZERO, plot.size).grow(-10.0).has_point(here), true)
	var plotted: Array = atlas.rows.filter(func(item): return item.role == "plan")
	check("planet.start", plotted.front().points.front().time_s, 0.0, 1e-8)
	await capture("planetary")
	await click("Review")
	check("planet.review", receipts.back()[1].nodes.size(), 3)
	check("no_command", before == [actor.snapshot(), other.snapshot(), queue.snapshot()], true)
	await click("Play")
	check("play", receipts.back(), ["play", true])
	actor.advance(12.25)
	atlas.present(actor, [actor], 463.45, queue, true)
	check("live.reset", atlas.solution.is_empty(), true)
	check("live.epoch", atlas.coast.world_s, 463.45, 1e-9)
	var home := other.snapshot()
	home.environment = Atlas.System.environment("skein")
	home.position_m = [0.0, 420000.0, 0.0]
	home.velocity_mps = [0.0, 0.0, -sqrt(1.35e11 / 420000.0)]
	home.coast = {}
	check("return.state", other.restore(home), true)
	atlas.present(other, [other], 14500.0, queue, false)
	check("return.target", atlas.target_id, "vela")
	await click("Transfer")
	await click("Find")
	check("return.solution", atlas.solution.get("ok"), true)
	check("return.frame", atlas.focus_id, "vela")
	check("return.escape", atlas.marks.any(func(it): return it.kind == "ESCAPE"), true)
	check("return.arrival", atlas.orbit_snapshot().primary, "vela")
	await click("Back")
	check("close", receipts.back(), ["back"])
	atlas.hide()
	prior = receipts.size()
	press(KEY_N)
	check("hidden.key", receipts.size(), prior)
	factor = plot.scale_px
	button(point, MOUSE_BUTTON_WHEEL_UP, true)
	button(point, MOUSE_BUTTON_WHEEL_UP, false)
	check("hidden", plot.scale_px, factor)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
