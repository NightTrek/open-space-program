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


func _stellar_peer(p: Array) -> Craft:
	var library := Library.new()
	library.example("dart")
	var env := Atlas.System.environment("star")
	var radius := F.norm(p)
	var n := sqrt(env.mu / radius) / radius
	var peer := Craft.new()
	if not peer.configure(library.bench.resolved(), {"environment": env, "position_m": p,
			"velocity_mps": [0.0, n * p[2], -n * p[1]]}):
		return null
	peer.stage()
	return peer


# In All worlds the first numbered label would extend into Flight 42.
# Observe the unoccupied slot before introducing the other flight.
func _burn_beside_peer() -> void:
	var actor := vehicle(3000000.0, 0.0)
	var peer := _stellar_peer([0.0, 1.651e10, -1.066e10])
	check("stellar.peer", peer != null, true)
	if not peer:
		return
	var queue := Queue.new()
	var nodes := []
	for epoch in [40.0, 80.0, 120.0, 160.0, 200.0, 240.0, 280.0, 320.0, 1666.0, 4998.0]:
		nodes.push_front({"epoch_s": epoch, "forward_mps": 0.1, "outward_mps": 0.0, "normal_mps": 0.0})
	check("stellar.draft", queue.command(actor, "replace", {"nodes": nodes}) and not queue.active(), true)
	var before := [actor.snapshot(), peer.snapshot(), queue.snapshot()]
	atlas.present(actor, [], 0.0, queue, false)
	await _settle()
	await click("Orbit")
	await type_number("Span", "5400")
	await click("System")
	await click("ViewPlane")
	await click("Now")
	await _settle()
	var plot = atlas.plot
	var ink = plot._ink
	var first := func(m): return m.kind == "BURN" and m.get("burn_index") == 0
	var index: int = atlas.marks.find_custom(first)
	var solo := _caption(atlas.marks[index]) if index >= 0 else Rect2()
	var font := ThemeDB.fallback_font
	var width := font.get_string_size("Burn 1", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 17
	var bare := font.get_string_size("Burn", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 17
	check("stellar.solo", solo.size == Vector2(width, 23) and width > bare and atlas.peers.is_empty(), true)
	# Measure the overlap with the required width even on the bare-label control.
	var numbered := Rect2(solo.position, Vector2(width, 23))
	var conflict := Vector2(roundf(numbered.end.x - 1), roundf(numbered.get_center().y))
	atlas.present(actor, [peer], 0.0, queue, false, {actor: 23, peer: 42})
	await _settle()
	index = atlas.marks.find_custom(first)
	var mark: Dictionary = atlas.marks[index] if index >= 0 else {}
	var menu: OptionButton = atlas.console.get_node("Events")
	check("stellar.start", ink._overview and not ink._distant and atlas.focus_id == "star" and atlas.span_s == 5400.0 \
		and atlas.frame_mode == "system" and plot.burn_label == "Schedule" and atlas.solution.is_empty() \
		and atlas.selects_body("skein") and atlas.console.section == "Orbit" and not atlas.pinned and atlas.cursor_s == 0.0 \
		and atlas.prediction().burns.size() == nodes.size() and mark.get("time_s") == 40.0 and index >= 0 \
		and index + 1 < menu.item_count and menu.get_item_text(index + 1).begins_with("Burn 1   ·   "), true)
	var square := Rect2(plot.project(peer.state.position_m) - Vector2(8, 8), Vector2(16, 16))
	check("stellar.conflict", ink._hits.any(func(h): return is_same(h.key, 0) and h.rect.is_equal_approx(square)) \
		and square.has_point(conflict) and numbered.has_point(conflict) \
		and not Rect2(solo.position, Vector2(bare, 23)).intersects(square), true)
	var seen := []
	var usable := []
	for hit in ink._hits:
		if hit.key is Dictionary and hit.key.kind == "BURN":
			seen.append(hit.key.burn_index + 1)
			if not square.intersects(hit.rect) and _caption(hit.key) == hit.rect:
				usable.append(hit.key.burn_index + 1)
	check("stellar.visible", usable, seen)
	# Report omitted ordinals separately from a badge whose centre is blocked.
	var omitted := []
	for m in atlas.marks:
		if m.kind == "BURN" and not _caption(m).has_area():
			omitted.append(m.burn_index + 1)
	check("stellar.omitted", [seen, omitted], [range(1, nodes.size() + 1), []])
	var box := _caption(mark)
	var right: bool = not mark.is_empty() and box.get_center().x > plot.project(mark.position_m).x
	var edge := Vector2(box.end.x - 1 if right else box.position.x + 1, box.get_center().y).round()
	check("stellar.edge", box.size == Vector2(width, 23) and seen.has(1) and seen.size() >= 2 \
		and box.has_point(edge) and is_same(ink.pick(edge, false), mark), true)
	if not box.has_area():
		return
	move(plot.global_position + edge)
	await _settle()
	await _release("stellar.burn", plot.global_position + edge)
	check("stellar.pin", atlas.pinned and atlas.cursor_s == 40.0 \
		and atlas.selects_body("skein") and atlas.console.section == "Orbit", true)
	# A misrouted edge may already have selected Flight 42. Start fresh.
	atlas.choose_target("skein")
	await click("Orbit")
	await click("Now")
	await _settle()
	move(plot.global_position + conflict)
	await _settle()
	check("stellar.square", not atlas.pinned and atlas.cursor_s == 0.0 and is_same(ink.pick(conflict, false), 0) \
		and not ink._labels.any(func(rect): return rect.has_point(conflict)), true)
	await _release("stellar.flight", plot.global_position + conflict)
	check("stellar.target", atlas.target_peer() == peer and atlas.console.section == "Target" and not atlas.pinned, true)
	check("stellar.unchanged", before == [actor.snapshot(), peer.snapshot(), queue.snapshot()] and not queue.active() \
		and atlas.ship == actor and atlas.clock_s == 0.0 and not atlas.running and not atlas.working() and receipts.is_empty(), true)


# Flight 42's ordinary name clears Flight 41's square by one pixel.
# Moving that name down a row can steal a click on Flight 43.
func _peer_squares() -> void:
	var actor := vehicle(3000000.0, 0.0)
	var queue := Queue.new()
	atlas.present(actor, [], 0.0, queue, false)
	await _settle()
	for id in ["Orbit", "System", "ViewPlane", "Now"]:
		await click(id)
	var plot = atlas.plot
	var points := [Vector2(656, 163), Vector2(650, 190), Vector2(685, 217)]
	var peers := []
	var ids := {actor: 23}
	for point: Vector2 in points:
		# In Plane the screen axes are -Z and -Y. Start real circular orbits.
		var d: Vector2 = plot.project(F.ZERO) - point
		var peer := _stellar_peer([0.0, d.y / plot.scale_px, d.x / plot.scale_px])
		if not peer:
			break
		ids[peer] = 41 + peers.size()
		peers.append(peer)
	check("formation.orbits", peers.size(), 3)
	if peers.size() != 3:
		return
	var state := func(): return [actor.snapshot(), queue.snapshot(), peers.map(func(other): return other.snapshot())]
	var before: Array = state.call()
	atlas.present(actor, peers, 0.0, queue, false, ids)
	await _settle()
	var ink = plot._ink
	var at: Vector2 = points[2]
	var square := Rect2(at - Vector2(8, 8), Vector2(16, 16))
	move(plot.global_position + at)
	await _settle()
	check("formation.view", ink._overview and not ink._distant and atlas.frame_mode == "system" \
		and atlas.selects_body("skein") and atlas.console.section == "Orbit" and plot.burn_label.is_empty() \
		and peers.map(func(other): return plot.project(other.state.position_m)) == points, true)
	check("formation.names", _caption(0).has_area() and _caption(1).has_area() and _caption(2).has_area(), true)
	check("formation.clear", ink._hits.any(func(h): return is_same(h.key, 2) and h.rect == square) \
		and not ink._labels.any(func(rect): return rect.intersects(square)), true)
	check("formation.owner", ink.pick(at, false), 2)
	await _release("formation", plot.global_position + at)
	check("formation.target", atlas.target_peer() == peers[2] and atlas.console.section == "Target" \
		and atlas.console.get_node("Destination").text == "Flight 43   /   Dart", true)
	check("formation.passive", state.call() == before and atlas.ship == actor and atlas.peers == peers \
		and not queue.active() and not atlas.running and not atlas.working() and atlas.clock_s == 0.0 \
		and not atlas.pinned and atlas.cursor_s == 0.0 and receipts.is_empty(), true)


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
	await _burn_beside_peer()
	await _peer_squares()
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
