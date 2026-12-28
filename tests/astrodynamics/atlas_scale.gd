extends "res://tests/astrodynamics/orbital_atlas.gd"
## Inspect the chart's real label hit boxes. The event menu and forecast
## must survive every view change, including events that share a point.


func _titles() -> Array:
	var result := []
	for hit in atlas.plot._ink._hits:
		if hit.key is Dictionary:
			result.append(hit.key.get("title", hit.key.kind))
	return result


func _box(key: String) -> Rect2:
	for hit in atlas.plot._ink._hits:
		if hit.key is Dictionary:
			if hit.key.get("title", "") == key:
				return hit.rect
		elif hit.key == key:
			return hit.rect
	return Rect2()


func _choose_badge(key: String) -> void:
	var area := _box(key)
	if area.has_area():
		var p: Vector2 = atlas.plot.global_position + area.get_center()
		button(p, MOUSE_BUTTON_LEFT, true)
		button(p, MOUSE_BUTTON_LEFT, false)
	await process_frame


func _zoom(ticks: int) -> void:
	var p: Vector2 = atlas.plot.get_global_rect().get_center()
	var wheel := MOUSE_BUTTON_WHEEL_DOWN if ticks < 0 else MOUSE_BUTTON_WHEEL_UP
	for i in absi(ticks):
		button(p, wheel, true)
		button(p, wheel, false)
	await process_frame
	await process_frame


func _uncovered() -> bool:
	var keep := []
	for mark in atlas.marks:
		if mark.kind == "BURN":
			keep.append(atlas.plot.project(mark.position_m))
	for body in atlas.plot.bodies:
		if body.inside:
			keep.append(body.at)
	for rect in atlas.plot._ink._labels.slice(3):
		for p in keep:
			if rect.grow(5).has_point(p):
				return false
	return true


func _clear_plan() -> bool:
	var captions: Array = atlas.plot._ink._labels.slice(3)
	for row in atlas.rows:
		if row.role != "plan":
			continue
		for sample in row.points:
			var point: Vector2 = atlas.plot.project(sample.position_m)
			for rect in captions:
				if rect.grow(2).has_point(point):
					return false
	return true


func _diamond_pixels(view: String) -> void:
	# Several orbital events can project into one painted pixel. Exercise
	# each integer point within the three five-pixel diamonds.
	for name in ["Depart", "Correct", "Capture"]:
		var mark: Dictionary = atlas.marks.filter(func(m): return m.get("title") == name).front()
		var center: Vector2 = atlas.plot.project(mark.position_m)
		var total := 0
		var wrong := 0
		for x in range(-5, 6):
			for y in range(-5, 6):
				var at := center.round() + Vector2(x, y)
				var offset := (at - center).abs()
				if offset.x + offset.y <= 5.0:
					total += 1
					if atlas.plot._nearest(at) != mark.time_s:
						wrong += 1
		check("scale." + view + "_" + name.to_lower(), wrong if total >= 40 else -1, 0)


func _pointer() -> void:
	var burn: Dictionary = atlas.marks.filter(func(m): return m.get("title") == "Capture").front()
	var center: Vector2 = atlas.plot.project(burn.position_m)
	var p: Vector2 = atlas.plot.global_position + center.round() + Vector2(1, 1)
	var clear: Vector2 = atlas.plot.global_position + Vector2(80, 128)
	button(clear, MOUSE_BUTTON_LEFT, true)
	button(clear, MOUSE_BUTTON_LEFT, false)
	await process_frame
	move(p)
	await process_frame
	check("scale.hover", not atlas.pinned and atlas.cursor_s == burn.time_s, true)
	button(p, MOUSE_BUTTON_LEFT, true)
	button(p, MOUSE_BUTTON_LEFT, false)
	await process_frame
	check("scale.diamond", atlas.pinned and atlas.cursor_s == burn.time_s, true)
	check("scale.picked_caption", _titles(), ["Capture"])


func _focus_world() -> void:
	var body: Dictionary = atlas.plot.bodies.filter(func(b): return b.id == "orra").front()
	var p: Vector2 = atlas.plot.global_position + body.at.round()
	button(p, MOUSE_BUTTON_LEFT, true, true)
	button(p, MOUSE_BUTTON_LEFT, false)
	await process_frame
	check("scale.double_focus", atlas.focus_id, "orra")


func _run() -> void:
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	var before := [actor.snapshot(), queue.snapshot()]
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.present(actor, [], 420.0, queue, false)
	await process_frame
	await click("Moons")
	check("scale.moon", _box("skein").has_area() and _box("vela").has_area(), true)
	await click("System")
	check("scale.worlds", _box("vela").has_area() and _box("orra").has_area(), true)
	check("scale.target_moon", _box("skein").has_area(), true)
	check("scale.pass", _titles().has("CLOSEST"), false)
	await _choose_badge("orra")
	check("scale.pick_planet", atlas.target_id, "orra")
	check("scale.merged_moon", _box("skein").has_area(), false)
	await capture("scale_worlds")
	await click("Transfer")
	await click("Find")
	check("scale.solution", atlas.solution.get("ok") and atlas.solution.nodes.size() == 3, true)
	if atlas.solution:
		await _route()
	check("scale.unchanged", [actor.snapshot(), queue.snapshot()] == before, true)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _route() -> void:
	var list: OptionButton = atlas.get_node("Console/Events")
	var names := ["Depart", "Correct", "Capture"]
	var events: Array = atlas.marks.map(func(m): return [m.kind, m.time_s])
	var nodes: Array = atlas.solution.nodes.duplicate(true)
	var pin: float = atlas.cursor_s
	check("scale.fitted", _titles(), names)
	check("scale.destination", _box("orra").has_area(), true)
	check("scale.covered", _uncovered(), true)
	check("scale.full_list", list.item_count == events.size() + 1 and events.size() > names.size(), true)
	check("scale.line_transfer", _clear_plan(), true)
	_diamond_pixels("transfer")
	await capture("scale_transfer")
	await click("System")
	await click("ViewPlane")
	await _zoom(-3)
	check("scale.wide", _titles(), names)
	check("scale.wide_badges", _uncovered() and _box("orra").has_area(), true)
	check("scale.epochs", events == atlas.marks.map(func(m): return [m.kind, m.time_s]), true)
	check("scale.pin", atlas.pinned and pin == atlas.cursor_s, true)
	check("scale.line_wide", _clear_plan(), true)
	_diamond_pixels("wide")
	await capture("scale_wide")
	await _zoom(-4)
	check("scale.far", _titles(), ["Capture"])
	check("scale.far_badges", _uncovered() and _box("orra").has_area(), true)
	check("scale.far_pin", atlas.pinned and pin == atlas.cursor_s and list.item_count == events.size() + 1, true)
	check("scale.line_far", _clear_plan(), true)
	_diamond_pixels("far")
	await capture("scale_far")
	await _pointer()
	await _zoom(7)
	check("scale.back", _titles(), names)
	await _choose_badge("Correct")
	var correction: Dictionary = atlas.marks.filter(func(m): return m.get("title") == "Correct").front()
	check("scale.burn", atlas.pinned and atlas.cursor_s == correction.time_s, true)
	for i in events.size():
		if events[i][0] == "ESCAPE":
			list.select(i + 1)
			list.item_selected.emit(i + 1)
			break
	await process_frame
	var escape: Dictionary = atlas.marks.filter(func(m): return m.kind == "ESCAPE").front()
	check("scale.inspect", atlas.pinned and atlas.cursor_s == escape.time_s, true)
	check("scale.reveal", _titles().has("ESCAPE"), true)
	check("scale.origin", nodes == atlas.solution.nodes, true)
	await _focus_world()
	await click("Moons")
	check("scale.reopen_moon", _box("skein").has_area(), true)
	await click("Local")
	check("scale.local", atlas.focus_id, "vela")
