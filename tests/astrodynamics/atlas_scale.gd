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
	await _target_ranges()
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
	await _burn_names(nodes)


# Run the chart's draw code offscreen and associate each printed word with
# its live hit. Two numbered labels can have exactly the same width.
class BurnWords:
	extends "res://client/atlas/ink.gd"
	var words := {}

	func _draw() -> void:
		words.clear()
		super._draw()

	func _text(at: Vector2, copy: String, tint: Color, px := 13) -> void:
		if tint == PLAN and px == 13:
			words[at] = copy
		super._text(at, copy, tint, px)


func _expect_burn_names(tag: String, names: Array, queued: int) -> void:
	var ink = atlas.plot._ink
	var sample := BurnWords.new()
	sample.plot = atlas.plot
	sample.size = ink.size
	sample.position = -sample.size
	sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(sample)
	await process_frame
	await process_frame
	var menu: OptionButton = atlas.get_node("Console/Events")
	var path = atlas.prediction()
	var drawn := []
	var listed := []
	var source := "Proposal" if queued == 0 else "Schedule"
	var valid: bool = path == atlas.proposed and path.burns.size() == names.size() and atlas.reading.nodes.size() == queued \
		and atlas.plot.burn_label == source and menu.item_count == atlas.marks.size() + 1 \
		and menu.get_popup().item_count == menu.item_count
	for i in atlas.marks.size():
		var m: Dictionary = atlas.marks[i]
		if m.kind != "BURN":
			continue
		var ordinal := listed.size()
		if ordinal >= names.size() or i + 1 >= menu.item_count:
			valid = false
			continue
		var custom: Variant = names[ordinal] if queued == 0 else null
		var key := [path.get_instance_id(), m.time_s, "BURN", ordinal, custom, ""]
		var entry := menu.get_item_text(i + 1)
		listed.append(entry.get_slice("   ·   ", 0))
		valid = valid and menu.get_item_metadata(i + 1) == key and menu.get_popup().get_item_text(i + 1) == entry \
			and entry == "%s   ·   +%.2f d" % [names[ordinal], m.time_s / 86400.0]
		var hits: Array = ink._hits.filter(func(h): return is_same(h.key, m))
		if hits.size() == 1:
			drawn.append(sample.words.get(hits[0].rect.position + Vector2(8, 16), ""))
	check(tag + ".events", [valid, listed], [true, names])
	check(tag + ".chart", [sample._hits == ink._hits, drawn], [true, names])
	sample.free()


# Reuse the solved Orra route. Keep the test flight's original queue intact.
func _burn_names(nodes: Array) -> void:
	var ship: Craft = atlas.ship
	var ages := nodes.map(func(n): return n.epoch_s - ship.state.elapsed_s)
	var one := floori((ages[0] + ages[1]) * 0.5)
	var two := floori((ages[1] + ages[2]) * 0.5)
	await click("System")
	await click("ViewPlane")
	await click("Now")
	await _expect_burn_names("scale.offer", ["Depart", "Correct", "Capture"], 0)
	await type_number("Span", str(two))
	await _expect_burn_names("scale.offer_short", ["Depart", "Correct"], 0)
	await type_number("Span", str(one))
	var draft := Queue.new()
	check("scale.single_order", draft.command(ship, "replace", {"nodes": [nodes.front()]}), true)
	atlas.present(ship, [], 420.0, draft, false)
	await _expect_burn_names("scale.single", ["Burn"], 1)
	var reversed := nodes.duplicate(true)
	reversed.reverse()
	check("scale.orders", draft.command(ship, "replace", {"nodes": reversed}), true)
	var before := draft.snapshot()
	atlas.present(ship, [], 420.0, draft, false)
	await _expect_burn_names("scale.first", ["Burn"], 3)
	await type_number("Span", str(two))
	await _expect_burn_names("scale.pair", ["Burn 1", "Burn 2"], 3)
	await type_number("Span", str(ceili(ages[2]) + 120))
	await _expect_burn_names("scale.all", ["Burn 1", "Burn 2", "Burn 3"], 3)
	check("scale.draft", atlas.reading.nodes == before.nodes and draft.snapshot() == before and not draft.active() \
		and atlas.clock_s == 420.0 and not atlas.running and not atlas.pinned and atlas.cursor_s == 0.0, true)


func _target_ranges() -> void:
	var path = atlas.prediction()
	var closest: Dictionary = atlas.nearest.duplicate(true)
	var delay: float = closest.get("time_s", -1.0)
	var nearest: Button = atlas.get_node("Console/Nearest")
	var format_range := func(m): return atlas.console._distance(m)
	for stage: String in ["now", "pin", "back"]:
		var pin := stage == "pin"
		if stage != "now":
			await click("Nearest" if pin else "Now")
		var ready: bool = atlas.console.section == "Target" and nearest.is_visible_in_tree() and not nearest.disabled \
			and atlas.selects_body("orra") and atlas.can_scan() and atlas.prediction() == path \
			and atlas.clock_s == 420.0 and not atlas.running and delay > 0.0 and atlas.nearest == closest \
			and atlas.pinned == pin and atlas.cursor_s == (delay if pin else 0.0)
		var reading := Atlas.Relative.read(atlas.prediction(), atlas.target(), atlas.cursor_s)
		var metres := [reading.get("distance_m"), Atlas.System.BODIES.orra.radius_m, atlas.nearest.get("distance_m")]
		# Check each range to the nearest kilometre before rounding it for the panel.
		var km := metres.map(func(m): return roundi(m / 1000.0) if m != null and is_finite(m) else null)
		var expected := ["17.317 Gm" if pin else "17.324 Gm", "650.00 km", "17.317 Gm"]
		check("scale.range." + stage, [ready, km, metres.map(format_range)],
			[true, [17316861 if pin else 17324369, 650, 17316861], expected])
		if DisplayServer.get_name() != "headless":
			check("scale.range." + stage + ".ink", await _range_ink(expected), true)

	const Titles = preload("res://client/projection/legend.gd")
	var samples := [-0.125, 0.0, 999990000.0, 1.0e9, 1.23456e9, 1.23457e9,
		-9999990000.0, -1.0e10, 1.0e10, -9999999000000.0, 1.0 - 1.0e13, 1.0e13]
	var printed := samples.map(format_range)
	check("scale.range.units", printed, ["-12.5 cm", "0.00 m", "999.99 Mm", "1 Gm", "1.23456 Gm", "1.23457 Gm",
		"-9.99999 Gm", "-10.000 Gm", "10.000 Gm", "-9999.999 Gm", "-10000.000 Gm", Titles.distance(1.0e13)])
	check("scale.range.missing", [null, NAN, INF, -INF].map(format_range), ["—", "—", "—", "—"])
	# The collapsed Orbit summary uses the same formatter in 150 px cells.
	var width := 0.0
	for label: String in printed:
		width = maxf(width, ThemeDB.fallback_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x)
	check("scale.range.fit", width > 0.0 and width <= 150.0, true)


# Only the reference glyphs are offscreen. Compare strokes and gaps on the live Target tab.
func _range_ink(expected: Array) -> bool:
	var labels := ["Center range", "Radius", "Closest on chart"]
	var baselines := [222, 322, 377]
	var sample := SubViewport.new()
	sample.size = Vector2i(303, 72)
	sample.transparent_bg = true
	sample.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var ink := Control.new()
	ink.size = Vector2(sample.size)
	ink.draw.connect(func():
		for i in 3:
			var y: int = i * 24 + 18
			ink.draw_string(ThemeDB.fallback_font, Vector2(0, y), labels[i], HORIZONTAL_ALIGNMENT_LEFT, 151, 14)
			ink.draw_string(ThemeDB.fallback_font, Vector2(129, y), expected[i], HORIZONTAL_ALIGNMENT_RIGHT, 174, 15))
	sample.add_child(ink)
	root.add_child(sample)
	await process_frame
	await RenderingServer.frame_post_draw
	var mask := sample.get_texture().get_image()
	var frame := root.get_texture().get_image()
	sample.free()
	for i in 3:
		var at := Vector2i(atlas.console.global_position) + Vector2i(945, baselines[i] - 18)
		if not Rect2i(Vector2i.ZERO, frame.get_size()).encloses(Rect2i(at, Vector2i(303, 24))):
			return false
		var strokes := 0
		for y in 24:
			for x in 303:
				var alpha := mask.get_pixel(x, y + i * 24).a
				var bright := frame.get_pixelv(at + Vector2i(x, y)).get_luminance() > 0.5
				if (alpha >= 0.9 and not bright) or (alpha == 0.0 and bright):
					return false
				strokes += int(x >= 151 and alpha >= 0.9)
		if strokes == 0:
			return false
	return true
