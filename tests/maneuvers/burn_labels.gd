extends "res://tests/maneuver_ui.gd"
## Count cards that actually fit in the burn desk, after normal layout.
const Workshop = preload("res://core/flightline/workshop.gd")


class SeenInk extends "res://client/maneuvers/ink.gd":
	var cards := []
	var occupied := Rect2()

	func _draw() -> void:
		cards.clear()
		super()

	func _events() -> void:
		if occupied.has_area():
			_taken.append(occupied)
		super()

	func _card(p: Vector2, title: String, detail: String, hue: Color) -> void:
		var before := _taken.size()
		super(p, title, detail, hue)
		if _taken.size() > before:
			cards.append({"at": p, "title": title, "detail": detail, "rect": _taken.back()})

	func matching(prefix: String) -> Array:
		return cards.filter(func(c): return c.title.begins_with(prefix))


var ink := SeenInk.new()


func painted() -> void:
	await settle()
	await process_frame


func _picture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(desk.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("labels.png." + tag, frame.save_png("res://reports/burn_labels_" + tag + ".png"), OK)


func _boundary() -> void:
	var coast = desk.plot.coast
	var epoch: float = coast.epoch_s + coast.events.AP.time_s
	desk.new_burn(epoch)
	var prediction := burns.project(ship, [desk.editing], desk.span_s, 160, null, {}, {})
	await painted()
	var rows: Array = desk.trace.events
	check("labels.records", rows.map(func(e): return e.kind), ["AP", "AP", "PE"])
	check("labels.trace", desk.trace == prediction, true)
	check("labels.subpixel", desk.plot.project(rows[0].position_m) == desk.plot.project(rows[1].position_m), true)
	print("AP epochs ", String.num(rows[0].epoch_s, 15), " and ", String.num(rows[1].epoch_s, 15))
	var cards := ink.matching("AP ")
	check("labels.ap", cards.size(), 1)
	check("labels.title", cards[0].title if cards else "", "AP   +8m 19s")
	check("labels.altitude", cards[0].detail if cards else "", "150.01 km")
	check("labels.pe", ink.matching("PE ").size(), 1)
	check("labels.ship", ink.matching("Spire").size(), 1)
	check("labels.draft", desk.plot.marker.id, "draft")
	check("labels.handles", desk.plot.handles.size(), 6)
	for knob in desk.plot.handles:
		check("labels.clear." + knob.tag, ink.cards.any(func(c): return c.rect.grow(16).has_point(knob.at)), false)
	await _picture("ap")


func _pair(id: String, a: Dictionary, b: Dictionary, count := 2) -> void:
	# Change only the overlay's input. Each variant still gets normal card placement.
	var row: Dictionary = desk.trace.events[0]
	desk.plot.result = desk.trace.duplicate()
	desk.plot.result.events = [row.merged(a, true), row.merged(b, true)]
	for event in desk.plot.result.events:
		event.epoch_s = desk.plot.coast.epoch_s + event.time_s
	ink.queue_redraw()
	await painted()
	check("labels." + id, ink.matching("AP ").size(), count)


func _distinct() -> void:
	var coast = desk.plot.coast
	var t: float = coast.events.AP.time_s
	await _pair("pixel", {}, {"position_m": coast.at(t + 4).position_m})
	var adjacent := {"position_m": coast.at(t + 0.25).position_m}
	var p: Vector2 = desk.plot.project(desk.trace.events[0].position_m)
	var q: Vector2 = desk.plot.project(adjacent.position_m)
	check("labels.adjacent", p.y < q.y and p.floor() == q.floor(), true)
	await _pair("same_pixel", {}, adjacent, 1)
	# Leave only the lowest placement open for the second anchor. The
	# final row is 108 px lower, with 22 px half-height and 3 px clearance.
	ink.occupied = Rect2(0, 0, ink.size.x, (p.y + q.y) * 0.5 + 108 - 22 - 3)
	await _pair("placement", {}, adjacent, 1)
	var cards := ink.matching("AP ")
	check("labels.second", cards.size() == 1 and cards[0].at == q, true)
	ink.occupied = Rect2()
	await _pair("kind", {}, {"kind": "AP / second"})
	await _pair("frame", {"frame": "star"}, {"frame": "orra"})
	await _pair("primary", {}, {"primary": ""})
	await _pair("time", {"time_s": 500.0 - 1e-9}, {"time_s": 500.0 + 1e-9})
	await _pair("different_event", {}, {"time_s": t + 1e-7})
	await _pair("altitude_change", {"altitude_m": 150004.999999}, {"altitude_m": 150005.000001})
	# Compact day labels can hide entire intervening revolutions.
	var late := 20000.0 * 86400.0
	await _pair("lap", {"time_s": late}, {"time_s": late + coast.period_s})
	desk.plot.result = desk.trace
	ink.queue_redraw()
	await painted()
	check("labels.repaint", ink.matching("AP ").size(), 1)


func _finite() -> void:
	var handle: Dictionary = desk.plot.handle("forward_mps")
	var epoch: float = desk.editing.epoch_s
	drag(handle.at + desk.plot.position, handle.unit * 24.0)
	await painted()
	check("labels.drag", desk.editing.forward_mps, 24.0, 0.001)
	check("labels.epoch", desk.editing.epoch_s, epoch)
	enter("Horizon", "525")
	tap("Preview")
	await painted()
	check("labels.finite", desk.physical and desk.trace.fuel_kg > 0.0, true)
	check("labels.ignition", ink.matching("Ignition ").size(), 1)
	check("labels.cutoff", ink.matching("Cutoff ").size(), 1)
	check("labels.finite_ship", ink.matching("Spire").size(), 1)
	await _picture("finite")


func _companion() -> void:
	desk.present(vehicle("Aurora", R, 0.0), Queue.new(), [vehicle("Quay", 2400000.0, 0.57)])
	await painted()
	check("labels.near", ink.matching("Near ").size(), 1)
	check("labels.active", ink.matching("Aurora").size(), 1)
	check("labels.companion", ink.matching("Quay").size(), 1)


func run() -> void:
	var book := Workshop.new()
	var line := book.line
	check("labels.orbit", book.rollout() and line.guide(150000.0) and line.advance_to(366.0), true)
	ship = line.active()
	burns = line.burns()
	var before := line.snapshot()
	desk = Desk.new()
	desk.plot._ink.free()
	desk.plot._ink = ink
	desk.position = Vector2(0, 76)
	desk.size = Vector2(1280, 724)
	root.add_child(desk)
	desk.present(ship, burns)
	await painted()
	await _boundary()
	await _distinct()
	await _finite()
	check("labels.unmodified", line.snapshot() == before, true)
	await _companion()
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)
