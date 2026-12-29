extends "res://tests/astrodynamics/orbital_atlas.gd"
## Click the shared Skein diamond, then repeat a hover and click with a
## companion near a scheduled burn. Check the selected time and flight.


func _settle() -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		await process_frame
	else:
		await RenderingServer.frame_post_draw


func _caption(key: Variant) -> Rect2:
	var ink = atlas.plot._ink
	for hit in ink._hits:
		if is_same(hit.key, key) and hit.rect in ink._labels \
				and is_same(ink.pick(hit.rect.get_center().round(), false), key):
			return hit.rect
	return Rect2()


func _clear(point: Vector2, diamond := false) -> bool:
	for box: Rect2 in atlas.plot._ink._labels:
		var gap := (point - point.clamp(box.position, box.end)).abs()
		if (gap.x + gap.y <= 5.0 if diamond else gap.length() <= 9.0):
			return false
	return true


func _release(tag: String, aim: Vector2) -> void:
	var prior: float = atlas.cursor_s
	button(aim, MOUSE_BUTTON_LEFT, true)
	await _settle()
	check(tag + ".held", root.gui_get_hovered_control() == atlas.plot and atlas.plot._pressed == MOUSE_BUTTON_LEFT \
		and atlas.selects_body("skein") and atlas.cursor_s == prior, true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	await _settle()
	check(tag + ".released", atlas.plot._pressed, MOUSE_BUTTON_NONE)


func _pin(tag: String, delay: float) -> void:
	check(tag + ".pin", [atlas.pinned, atlas.target_id, atlas.cursor_s, atlas.console.get_node("Time").text],
		[true, "skein", delay, String.num(delay, 4)])
	var cursor: Vector2 = atlas.plot.project(atlas.prediction().at(atlas.cursor_s, "vela").position_m)
	check(tag + ".cursor", _clear(cursor), true)


func _flyby() -> void:
	# Draft only the departure. Periapsis is then inside the flyby leg and
	# shares its diamond with Closest, just beyond the Encounter caption.
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	var offer := Atlas.WindowSolver.solve(actor.state, 0.0, "skein", 120000.0)
	var ready: bool = offer.ok and queue.command(actor, "add", offer.nodes.front())
	check("flyby.departure", ready, true)
	if not ready:
		return
	var before := [actor.snapshot(), queue.snapshot()]
	atlas.present(actor, [], 0.0, queue, false)
	await process_frame
	await type_number("Span", "9500")
	await click("Moons")
	await click("ViewPlane")
	await type_number("Time", "9200")
	await _settle()
	var pair: Array = atlas.marks.filter(func(m): return m.primary == "skein" and m.kind in ["PE", "CLOSEST"])
	var shared: bool = pair.size() == 2 and pair[0].kind != pair[1].kind and pair[0].time_s == pair[1].time_s \
		and pair[0].position_m == pair[1].position_m and absf(pair[0].time_s - offer.arrival_s) < 0.01
	check("flyby.shared", shared, true)
	if not shared:
		return
	var point: Vector2 = atlas.plot.project(pair[0].position_m)
	var aim: Vector2 = atlas.plot.global_position + point.round()
	move(aim)
	await _settle()
	check("flyby.start", atlas.frame_mode == "moons" and atlas.focus_id == "vela" and atlas.pinned \
		and atlas.cursor_s == 9200.0 and atlas.plot._nearest(point.round()) == pair[0].time_s \
		and atlas.marks.any(func(m): return m.kind == "ENCOUNTER" and m.destination == "skein" \
			and m.time_s < pair[0].time_s and _caption(m).has_area()), true)
	check("flyby.names", _caption(pair[0]).has_area() and _caption(pair[1]).has_area() \
		and not _caption(pair[0]).intersects(_caption(pair[1])), true)
	check("flyby.diamond", _clear(point, true) and atlas.plot._ink.pick(point.round(), false) == null, true)
	await capture("occlusion_flyby")
	await _release("flyby", aim)
	_pin("flyby", pair[0].time_s)
	await capture("occlusion_pin")
	check("flyby.unchanged", before == [actor.snapshot(), queue.snapshot()] and not queue.active(), true)


func _corner(origin: Vector2, point: Vector2, peer: Craft) -> void:
	# Beside the compass, one zoom step leaves both names room on the
	# left if the non-interactive NOW caption gives way to the flight.
	var corner := Vector2(888, 110)
	drag(origin + Vector2(320, 180), corner - point, MOUSE_BUTTON_LEFT)
	await _settle()
	var scale_before: float = atlas.plot.scale_px
	var ink = atlas.plot._ink
	check("corner.pan", _caption(0).has_area() and ink.pick(corner, false) == 0, true)
	move(origin + corner)
	button(origin + corner, MOUSE_BUTTON_WHEEL_UP, true)
	button(origin + corner, MOUSE_BUTTON_WHEEL_UP, false)
	await _settle()
	var box := _caption(0)
	# The three fixed HUD regions precede the chart captions.
	var now: Array = ink._labels.slice(3).filter(func(b): return ink.pick(b.get_center(), false) == null)
	check("corner.now", now.size() == 1 and now[0].has_area() and not now[0].intersects(box), true)
	check("corner.name", atlas.plot.scale_px > scale_before and ink.pick(corner, false) == 0 and box.has_area(), true)
	if box.has_area():
		var aim := origin + box.get_center().round()
		move(aim)
		await _settle()
		button(aim, MOUSE_BUTTON_LEFT, true)
		button(aim, MOUSE_BUTTON_LEFT, false)
		await _settle()
	check("corner.flight", atlas.target_peer() == peer and not atlas.pinned \
		and atlas.console.get_node("Destination").text == "Flight 42   /   Dart", true)


func _companion(tag: String) -> void:
	var draft := tag == "draft"
	var actor := vehicle(1750000.0, 0.0)
	var peer := vehicle(2000000.0, 0.0)
	var queue := Queue.new()
	if draft:
		var burn := {"epoch_s": 90.0, "forward_mps": 12.0, "outward_mps": 1.0, "normal_mps": 0.0}
		check("draft.add", queue.command(actor, "add", burn), true)
	var before := [actor.snapshot(), peer.snapshot(), queue.snapshot()]
	atlas.present(actor, [peer], 0.0, queue, false, {actor: 23, peer: 42})
	await process_frame
	# A hit on the companion opens Target. Start both comparisons on
	# Orbit so that the earlier pick cannot change the next screenshot.
	await click("Orbit")
	await click("ViewPlane")
	await type_number("Span", "120")
	var origin: Vector2 = atlas.plot.global_position
	var point: Vector2 = atlas.plot.project(atlas.peer_paths[0].at(0.0, "vela").position_m)
	if tag == "corner":
		await _corner(origin, point, peer)
		check("corner.unchanged", before == [actor.snapshot(), peer.snapshot(), queue.snapshot()] and not queue.active(), true)
		return
	var corner := Vector2(470, 12)
	drag(origin + Vector2(320, 180), corner - point, MOUSE_BUTTON_LEFT)
	await _settle()
	# The same coast point is under the flight name until a draft burn
	# needs the space. Both gestures must survive hover and redraw.
	var coast: Vector2 = atlas.plot.project(atlas.coast.at(90.0, "vela").position_m)
	var name_box := _caption(0)
	check(tag + ".pan", atlas.console.section == "Orbit" and name_box.has_area() and atlas.plot._ink.pick(corner, false) == 0 \
		and atlas.marks.size() == int(draft) and (not draft or atlas.marks[0].kind == "BURN"), true)
	var aim := origin + coast.round()
	move(aim)
	await _settle()
	check(tag + ".preview", not atlas.pinned and absf(atlas.cursor_s - 90.0) < 0.5, true)
	check(tag + ".stable", _caption(0) == name_box and name_box.has_point(coast.round()) == (not draft) \
		and (not draft or _clear(coast, true)), true)
	await capture("occlusion_" + tag)
	await _release(tag, aim)
	if draft:
		_pin(tag, 90.0)
	else:
		check("hover.flight", atlas.target_peer() == peer and not atlas.pinned \
			and atlas.console.get_node("Destination").text == "Flight 42   /   Dart", true)
	check(tag + ".unchanged", before == [actor.snapshot(), peer.snapshot(), queue.snapshot()] and not queue.active(), true)


func _preview(delay: float) -> bool:
	return not atlas.pinned and atlas.cursor_s == delay and atlas.marks.is_empty() \
		and atlas.console.get_node("Time").text == String.num(delay, 4) and atlas.console.get_node("Advance").disabled \
		and atlas.console.get_node("Inspection").text.begins_with("PREVIEW")


func _moon_name(peer: Craft) -> void:
	# Previewing the coast under Flight 42's name brings Skein beside it.
	# A click at the same point must still select the flight.
	var point := Vector2(520, 96)
	var aim: Vector2 = atlas.plot.global_position + point
	var box := _caption(0)
	var delay: float = atlas.plot._nearest(point)
	check("moon.start", atlas.console.section == "Orbit" and atlas.selects_body("skein") and not atlas.pinned \
		and atlas.cursor_s == 0.0 and delay > 1200.0 and delay < 1300.0 and box.has_point(point) \
		and is_same(atlas.plot._ink.pick(point, false), 0), true)
	move(aim)
	await _settle()
	check("moon.preview", _preview(delay) and atlas.plot.bodies.any(
		func(b): return b.id == "skein" and b.at.distance_to(point) < 25.0), true)
	check("moon.name", _caption(0) == box and is_same(atlas.plot._ink.pick(point, false), 0), true)
	await capture("occlusion_moon")
	await _release("moon", aim)
	check("moon.flight", [atlas.target_peer() == peer, atlas.console.section, atlas.console.get_node("Destination").text],
		[true, "Target", "Flight 42   /   Dart"])
	check("moon.timeline", _preview(delay), true)


func _globe() -> void:
	# Turn the view so Skein passes the flight name while the pointer
	# is on the end of the coast, clear of both the moon and the name.
	var start: Vector2 = atlas.plot.global_position + Vector2(300, 350)
	drag(start, Vector2(170, 82), MOUSE_BUTTON_RIGHT)
	await _settle()
	var point := Vector2(488, 197)
	var aim: Vector2 = atlas.plot.global_position + point
	check("globe.start", not atlas.pinned and atlas.cursor_s == 0.0 and _caption(0).has_area() \
		and atlas.plot._nearest(point) == 2000.0 and atlas.plot._ink.pick(point, false) == null, true)
	move(aim)
	await _settle()
	var box := _caption(0)
	var moon: Dictionary = {}
	for body in atlas.plot.bodies:
		if body.id == "skein":
			moon = body
	check("globe.preview", _preview(2000.0) and moon and moon.inside and moon.epoch_s == atlas.clock_s + 2000.0 \
		and moon.radius > 0.0 and moon.at.distance_to(Vector2(486, 166)) < 1.0 and not box.has_point(point), true)
	check("globe.clear", moon and box.has_area() \
		and moon.at.distance_to(moon.at.clamp(box.position, box.end)) >= moon.radius, true)
	await capture("occlusion_globe")
	move(start)
	await _settle()
	check("globe.now", not atlas.pinned and atlas.cursor_s == 0.0, true)
	move(aim)
	await _settle()
	check("globe.return", _preview(2000.0) and _caption(0) == box and moon \
		and atlas.plot.bodies.any(func(b): return b.id == "skein" and b.at == moon.at), true)
	await _release("globe", aim)
	_pin("globe", 2000.0)


func _moving_moon(tag: String) -> void:
	var actor := vehicle(5900000.0, 0.0)
	var peer := vehicle(4750000.0, 0.0)
	var queue := Queue.new()
	var before := [actor.snapshot(), peer.snapshot(), queue.snapshot()]
	atlas.present(actor, [peer], 17300.0, queue, false, {actor: 23, peer: 42})
	await process_frame
	await click("Orbit")
	await type_number("Span", "2000")
	await click("Moons")
	await click("ViewPlane")
	move(atlas.plot.global_position + Vector2(300, 350))
	await _settle()
	if tag == "moon":
		await _moon_name(peer)
	else:
		await _globe()
	check(tag + ".unchanged", atlas.clock_s == 17300.0 and not atlas.running and receipts.is_empty() \
		and atlas.ship == actor and atlas.peers == [peer] and not queue.active() \
		and before == [actor.snapshot(), peer.snapshot(), queue.snapshot()], true)


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.plan_requested.connect(func(_t, _p): receipts.append("plan"))
	atlas.proposal_requested.connect(func(_o): receipts.append("review"))
	atlas.advance.connect(func(_t): receipts.append("advance"))
	atlas.play_requested.connect(func(_p): receipts.append("play"))
	atlas.back.connect(func(): receipts.append("back"))
	await _flyby()
	await _companion("draft")
	await _companion("hover")
	await _companion("corner")
	check("occlusion.clock", atlas.clock_s == 0.0 and not atlas.running, true)
	check("occlusion.commands", receipts, [])
	await _moving_moon("moon")
	await _moving_moon("globe")
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
