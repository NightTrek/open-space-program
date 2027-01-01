extends "res://tests/projection_ui.gd"
## Exercise the chart through the same enlarged plot and GUI input boundary
## as the standalone inspector. This projection branch has no sandbox host.
const WIDE := 1280.0 / 736.0
const TOP := Vector2(0, 56)
const Events = preload("res://client/sandbox/orbit_events/layer.gd")
var layer := Events.new()
var deck := Control.new()
var wide := Control.new()
var surface := Control.new()


func _mount() -> void:
	deck.size = Vector2(1280, 800)
	root.add_child(deck)
	chart = Chart.new()
	chart.name = "Chart"
	chart.size = deck.size
	deck.add_child(chart)
	var report := Control.new()
	report.name = "Report"
	report.hide()
	deck.add_child(report)
	wide.name = "OrbitalView"
	wide.size = deck.size
	wide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chart.add_child(wide)
	surface.name = "Plot"
	surface.position = TOP
	surface.size = Chart.PLOT.size * WIDE
	surface.gui_input.connect(_forward)
	wide.add_child(surface)
	_enlarge(true)


func _enlarge(enabled: bool) -> void:
	wide.visible = enabled
	chart.set_process_input(not enabled)
	chart._legend.visible = not enabled
	chart._world.position = TOP - Chart.PLOT.position * WIDE if enabled else Vector2.ZERO
	chart._world.scale = Vector2.ONE * WIDE if enabled else Vector2.ONE
	chart._plot.pivot_offset = (Chart.PLOT.position - TOP) / (WIDE - 1.0) if enabled else Vector2.ZERO
	chart._plot.scale = chart._world.scale


func _forward(event: InputEvent) -> void:
	if event is InputEventMouse:
		var mapped: InputEventMouse = event.duplicate()
		mapped.position = Chart.PLOT.position + event.position / WIDE
		if mapped is InputEventMouseMotion:
			mapped.relative /= WIDE
		chart._input(mapped)


func _click(point: Vector2) -> void:
	move(point)
	button(point, MOUSE_BUTTON_LEFT, true)
	button(point, MOUSE_BUTTON_LEFT, false)


func _tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _pad(key: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = key
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _point(row: Dictionary) -> Vector2:
	return TOP + (chart.project(row) - Chart.PLOT.position) * WIDE


func _image(rect: Rect2) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(Rect2i(rect))


func _shot(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var frame := await _image(surface.get_global_rect())
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("events.png." + id, frame.save_png("res://reports/map_events_" + id + ".png"), OK)


func _orbit() -> Craft:
	var speed := sqrt(MU * (2.0 / INNER - 1.0 / 2100000.0))
	var orbiter := vehicle(200000.0, [0, 0, -speed], 0.00014)
	orbiter.advance(325.0)
	return orbiter


func _layout(id: String, keys: Array) -> void:
	var seen := []
	var clear := true
	var spoken := true
	for key in keys:
		var item: Button = layer.get_node(key)
		var row: Dictionary = chart.markers[key]
		var box := item.get_global_rect()
		clear = clear and item.is_visible_in_tree() and surface.get_global_rect().encloses(box)
		clear = clear and box.size.x >= 44 and box.size.y >= 32
		clear = clear and not seen.any(func(other): return box.grow(4).intersects(other))
		clear = clear and not box.grow(18).has_point(_point(chart.coast.initial))
		var text := item.accessibility_description
		spoken = spoken and item.accessibility_name == Chart.Legend.NAMES[key] and Chart.Legend.delay(row.time_s) in text
		spoken = spoken and "altitude" in text and Chart.Legend.distance(row.altitude_m) in text
		spoken = spoken and item.focus_mode == Control.FOCUS_ALL
		seen.append(box)
	check("events." + id + ".layout", clear, true)
	check("events." + id + ".spoken", spoken, true)


func _caption() -> void:
	var ship := vehicle(12.72, [0.0, 8.2, 0.0])
	chart.present(ship)
	await process_frame
	var mark: Dictionary = chart.markers.AP
	var labels: Array = chart._plot._marker_layout().filter(func(row): return row.key == "AP")
	var caption: Vector2 = TOP + (labels[0].rect.get_center() - Chart.PLOT.position) * WIDE
	_click(_point(chart.markers.CONTACT))
	check("events.had_pin", chart.pinned, true)
	_click(caption)
	check("events.legacy_miss", chart.pinned, false)
	chart.present(_orbit())
	await _shot("before")
	chart.present(ship)
	layer.mount(deck)
	await process_frame
	_click(layer.get_node("AP").get_global_rect().get_center())
	check("events.exact_caption", chart.probe.get("time_s"), mark.time_s)
	check("events.selected", layer.event_at_pin(), "AP")
	check("events.pointer_focus", root.gui_get_focus_owner() == null, true)
	_click(_point(chart.markers.CONTACT) + Vector2(0, -7))
	check("events.exact_dot", chart.probe == chart.markers.CONTACT, true)
	_click(Vector2(1130, 470))
	check("events.clear", not chart.pinned and layer.event_at_pin().is_empty(), true)


func _focus_bands(idle: Image, focused: Image) -> Array:
	# Count columns with two consecutive pixels at 3:1 against the same
	# pixels before focus. Either light or dark ink can carry the outline.
	var counts := [0, 0]
	var centre := int(idle.get_width() * 0.5)
	for edge in 2:
		for x in range(centre - 8, centre + 8):
			var previous := false
			for i in 6:
				var y := i if edge == 0 else idle.get_height() - 1 - i
				var a := idle.get_pixel(x, y).srgb_to_linear().get_luminance() + 0.05
				var b := focused.get_pixel(x, y).srgb_to_linear().get_luminance() + 0.05
				var strong := maxf(a, b) >= 3.0 * minf(a, b)
				if previous and strong:
					counts[edge] += 1
					break
				previous = strong
	return counts


func _pinned_focus() -> void:
	var ap: Button = layer.get_node("AP")
	for view in ["ascent", "ground"]:
		var box := ap.get_global_rect()
		var sample: Dictionary = chart.markers.AP.duplicate(true)
		var camera := [chart.zoom, chart._spin, chart._pan, view == "ground"]
		var matched := func():
			return ap.get_global_rect() == box and not ap.is_hovered() and layer.event_at_pin() == "AP" \
				and chart.probe == sample and [chart.zoom, chart._spin, chart._pan, chart.tracking] == camera
		_click(box.get_center())
		move(Vector2(1130, 470))
		var idle := await _image(box.grow(6))
		var ready: bool = root.gui_get_focus_owner() == null and matched.call()
		await _tap(KEY_TAB)
		if layer.get_node("CONTACT").has_focus():
			await _tap(KEY_TAB)
		var focused := await _image(box.grow(6))
		check("events.focus." + view + ".matched", ready and ap.has_focus(true) and matched.call(), true)
		check("events.focus." + view + ".bands", _focus_bands(idle, focused), [16, 16])
		await _pad(JOY_BUTTON_B)
		chart.cycle_camera()
		await process_frame
		await process_frame


func _navigation() -> void:
	var orbiter := _orbit()
	var snapshot := orbiter.snapshot()
	chart.present(orbiter)
	await process_frame
	await process_frame
	var ap: Button = layer.get_node("AP")
	var pe: Button = layer.get_node("PE")
	_layout("ellipse", ["AP", "PE"])
	check("events.identity", [ap.text, pe.text], ["AP", "PE"])
	await _shot("orbit")
	await _tap(KEY_TAB)
	check("events.tab", ap.has_focus() and not chart.pinned, true)
	var ring := ap.get_theme_stylebox("focus") as StyleBoxFlat
	check("events.focus_ring", ring.border_width_top >= 2 and ring.expand_margin_top >= 3, true)
	await _tap(KEY_ENTER)
	check("events.enter", chart.pinned and chart.probe == chart.markers.AP, true)
	check("events.announced", "Pinned" in ap.accessibility_description, true)
	await _shot("selected")
	var delta := pe.position - ap.position
	var right := JOY_BUTTON_DPAD_RIGHT if delta.x > 0 else JOY_BUTTON_DPAD_LEFT
	var down := JOY_BUTTON_DPAD_DOWN if delta.y > 0 else JOY_BUTTON_DPAD_UP
	await _pad(right if absf(delta.x) > absf(delta.y) else down)
	check("events.pad_focus", pe.has_focus() and layer.event_at_pin() == "AP", true)
	await _pad(JOY_BUTTON_A)
	check("events.pad_select", chart.pinned and chart.probe == chart.markers.PE, true)
	await _pad(JOY_BUTTON_B)
	check("events.pad_clear", not pe.has_focus() and chart.pinned, true)
	var point := pe.get_global_rect().get_center()
	button(point, MOUSE_BUTTON_WHEEL_DOWN, true)
	button(point, MOUSE_BUTTON_WHEEL_DOWN, false)
	await process_frame
	check("events.wheel", chart.zoom < 1.0, true)
	drag(Vector2(380, 312), Vector2(54, -36), MOUSE_BUTTON_RIGHT)
	drag(Vector2(300, 200), Vector2(38, 10))
	await process_frame
	await process_frame
	var camera: Array = [chart.zoom, chart._spin, chart._pan, chart.tracking]
	check("events.moved", chart._spin != Vector2.ZERO and chart._pan != Vector2.ZERO, true)
	check("events.camera_point", layer.get_node("AP").point.is_equal_approx(_point(chart.markers.AP) - TOP), true)
	_click(ap.get_global_rect().get_center())
	check("events.oriented", layer.event_at_pin(), "AP")
	check("events.camera", camera == [chart.zoom, chart._spin, chart._pan, chart.tracking], true)
	check("events.immutable", orbiter.snapshot() == snapshot, true)
	chart.frame_all()
	await process_frame
	check("events.fit", not chart.pinned and layer.event_at_pin().is_empty(), true)


func _later() -> void:
	chart.cycle_camera()
	var screen: PackedVector2Array = chart.traces[0].screen
	var split := false
	for i in range(1, screen.size()):
		split = split or chart.seam(screen[i - 1], screen[i])
	check("events.track_seam", split, true)
	for i in 7:
		button(Vector2(850, 440), MOUSE_BUTTON_WHEEL_UP, true, false, true)
		button(Vector2(850, 440), MOUSE_BUTTON_WHEEL_UP, false, false, true)
	var period: float = chart.coast.period_s
	var ruler := Chart.SCRUB.position + Vector2(Chart.SCRUB.size.x * 2.15 * period / chart.end_s, 10)
	chart._sample_cursor(ruler)
	chart.pinned = true
	await process_frame
	await process_frame
	check("events.pass", chart.pass_index, 2.0)
	check("events.pass_point", layer.get_node("AP").point.is_equal_approx(_point(chart.markers.AP) - TOP), true)
	var first: float = chart.coast.events.AP.time_s
	var expect: float = first + 2.0 * period
	_click(layer.get_node("AP").get_global_rect().get_center())
	check("events.later", chart.probe.get("time_s"), expect)
	check("events.keep_pass", chart.pass_index, 2.0)
	_enlarge(false)
	await process_frame
	check("events.details", not chart._plot.compact_events and chart._legend.visible, true)
	var old: Image
	if DisplayServer.get_name() != "headless":
		old = await _image(Chart.PLOT)
	for i in 3:
		_enlarge(true)
		await process_frame
		layer.get_node("AP").grab_focus()
		_enlarge(false)
		await process_frame
	check("events.restore_focus", root.gui_get_focus_owner() == null, true)
	check("events.restore_pin", chart.pinned and chart.probe.time_s == expect, true)
	check("events.restore_labels", chart._plot._marker_layout().size(), 2)
	if old:
		var restored := await _image(Chart.PLOT)
		check("events.restored_pixels", old.get_data() == restored.get_data(), true)
	_enlarge(true)
	chart.cycle_camera()


func _crowded() -> void:
	var ship := vehicle(120, [0.0, 1750.0, 0.0])
	chart.present(ship)
	chart.cycle_camera()
	await process_frame
	await process_frame
	var keys := ["CONTACT", "ENTRY", "EXIT", "AP"]
	check("events.coincide", _point(chart.markers.CONTACT), _point(chart.markers.ENTRY))
	_layout("crowd", keys)
	for key in keys:
		var mark: Button = layer.get_node(key)
		_click(mark.get_global_rect().get_center())
		check("events.pick." + key, chart.pinned and chart.probe == chart.markers[key] and layer.event_at_pin() == key, true)
	if DisplayServer.get_name() != "headless":
		var centre := _point(chart.coast.initial)
		var pin := await _image(Rect2(centre - Vector2(4, 4), Vector2(8, 8)))
		var bright := 0
		for y in 8:
			for x in 8:
				bright += int(pin.get_pixel(x, y).r > 0.8 and pin.get_pixel(x, y).b > 0.8)
		check("events.ship_arrow", bright > 24, true)
	await _shot("crowd")
	chart.cycle_camera()
	move(Vector2(150, 248))
	await process_frame
	await process_frame
	_layout("ascent", keys)
	var line := _point(chart.coast.initial).x
	var open := true
	for key in ["CONTACT", "ENTRY", "EXIT"]:
		var rect: Rect2 = layer.get_node(key).get_global_rect()
		open = open and (rect.position.x > line + 10 or rect.end.x < line - 10)
	check("events.clear_vertical", open, true)
	await _shot("warnings")
	drag(Vector2(140, 290), Vector2(880, 0))
	await process_frame
	await process_frame
	_layout("outside", ["CONTACT", "ENTRY"])
	check("events.offscreen", not layer.get_node("AP").visible and layer.get_node("ENTRY").outside, true)
	chart.frame_all()


func _tangent() -> void:
	# At the atmospheric boundary, the actual periapsis can be the same
	# instant as entry. Time alone must not decide which one was selected.
	var h := Chart.Coast.ATMOSPHERE_M
	chart.present(vehicle(h, [0.0, 0.0, -sqrt(1.25 * MU / (R + h))]))
	await process_frame
	await process_frame
	check("events.tangent_time", [chart.markers.ENTRY.time_s, chart.markers.PE.time_s], [0.0, 0.0])
	_layout("tangent", ["ENTRY", "PE"])
	for key in ["PE", "ENTRY"]:
		_click(layer.get_node(key).get_global_rect().get_center())
		check("events.tangent." + key, layer.event_at_pin(), key)


func _clamped_fit() -> void:
	# Turn without a refit, then request more time than the impact permits.
	# The same horizon can now lead to a different fit on the rotated axes.
	var limit: float = chart.end_s
	var events: Dictionary = chart.markers.duplicate(true)
	drag(Vector2(225, 201), Vector2(110, -58), MOUSE_BUTTON_RIGHT)
	await process_frame
	await process_frame
	var before := _point(events.AP)
	for down in [true, false]:
		button(Vector2(850, 440), MOUSE_BUTTON_WHEEL_UP, down, false, true)
	await process_frame
	await process_frame
	var expected := _point(events.AP)
	check("events.clamped.window", chart.end_s == limit and chart.markers == events, true)
	check("events.clamped.refit", chart._spin != Vector2.ZERO and not before.is_equal_approx(expected), true)
	var ap := layer.get_node("AP") as Events.Mark
	check("events.clamped.target", ap.visible and ap.point.is_equal_approx(expected - TOP), true)


func _horizon() -> void:
	# Both shorter windows contain just AP. The chart refits the path even
	# though the event and its exact time stay unchanged. Check before a click.
	var ap := layer.get_node("AP") as Events.Mark
	var event: Dictionary = chart.markers.AP
	var limit: float = chart.end_s
	for step in [1, 2]:
		for down in [true, false]:
			button(Vector2(850, 440), MOUSE_BUTTON_WHEEL_DOWN, down, false, true)
		await process_frame
		await process_frame
		check("events.horizon.%d.window" % step, chart.end_s < limit and chart.markers == {"AP": event}, true)
		var expected := _point(event) - TOP
		check("events.horizon.%d.offset_px" % step, ap.point.distance_to(expected), 0.0)
		check("events.horizon.%d.target" % step, layer.nearest(expected) == ap and not chart.pinned, true)
		limit = chart.end_s
	var rect := ap.get_global_rect()
	_click(rect.get_center())
	check("events.horizon.pin", chart.pinned and chart.probe == event and ap.get_global_rect() == rect, true)
	chart.frame_all()
	await process_frame
	await process_frame
	check("events.horizon.fit", not chart.pinned and ap.point.is_equal_approx(_point(event) - TOP), true)


func _west() -> Craft:
	var west := vehicle(36.0, [0.0, 360.0, 520.0])
	west.state.position_m = [0.0, -(R + 36.0), -100.0]
	west.state.velocity_mps = [0.0, -360.0, 520.0]
	return west


func _marker_input(west: Craft) -> void:
	var ap: Button = layer.get_node("AP")
	# The button can leave the map while the pointer is still inside it.
	# A drag that starts on open space must keep its own capture.
	for tag in ["label", "plot"]:
		var from := ap.get_global_rect().get_center()
		if tag == "plot":
			from.x = 180
		button(from, MOUSE_BUTTON_RIGHT, true)
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(0, -300)
		motion.position = from + motion.relative
		motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
		root.push_input(motion, true)
		await process_frame
		await process_frame
		check("events.drag." + tag + ".left", not ap.visible and chart._pan.y < 0, true)
		if tag == "plot":
			check("events.drag.owner", chart._drag, MOUSE_BUTTON_RIGHT)
		button(motion.position, MOUSE_BUTTON_RIGHT, false)
		var shift: Vector2 = chart._pan
		move(Vector2(160, 175), Vector2(-50, -30))
		check("events.drag." + tag + ".released", chart._drag, MOUSE_BUTTON_NONE)
		check("events.drag." + tag + ".still", chart._pan, shift)
		chart.frame_all()
		await process_frame
		await process_frame
	for down in [true, false]:
		button(Vector2(850, 440), MOUSE_BUTTON_WHEEL_UP, down)
	check("events.drag.zoom", chart.zoom > 1, true)
	chart.frame_all()
	var point := ap.get_global_rect().get_center()
	button(point, MOUSE_BUTTON_LEFT, true)
	var next := _west()
	next.state.velocity_mps[1] = -365.0
	chart.present(next)
	await process_frame
	await process_frame
	check("events.changed.target", ap.is_visible_in_tree() and ap.get_global_rect().has_point(point), true)
	button(point, MOUSE_BUTTON_LEFT, false)
	check("events.changed.release", chart.pinned, false)
	_click(point)
	check("events.changed.current", chart.pinned and chart.probe == chart.markers.AP, true)
	chart.present(west)
	await process_frame
	await process_frame


func _wrap() -> void:
	var west := _west()
	var state := west.snapshot()
	chart.present(west)
	await process_frame
	await process_frame
	await _clamped_fit()
	chart.cycle_camera()
	await process_frame
	await process_frame
	var tip: Dictionary = chart.markers.CONTACT
	check("events.wrap", tip.lon_rad * chart.coast.initial.lon_rad < 0.0, true)
	await _horizon()
	await _marker_input(west)
	_layout("date", ["AP", "CONTACT"])
	_click(layer.get_node("AP").get_global_rect().get_center())
	check("events.date_ap", chart.probe == chart.markers.AP, true)
	_click(layer.get_node("CONTACT").get_global_rect().get_center())
	check("events.date_exact", chart.probe == tip and chart.tracking, true)
	check("events.date_ship", west.snapshot() == state, true)
	await _shot("track")
	# Put the ground label in the normal reading area without hitting the
	# bottom edge, which would move the label to the other side.
	drag(Vector2(180, 240), Vector2(0, 220))
	await process_frame
	await process_frame
	var target: Rect2 = layer.get_node("CONTACT").get_rect()
	var corner := Rect2(816, layer.size.y - 52, 450, 38)
	check("events.corner", target.intersects(corner), true)
	check("events.reading", not layer._reading_rect(450).intersects(target), true)
	var ap: Button = layer.get_node("AP")
	ap.grab_focus()
	var report := deck.get_node("Report")
	report.show()
	await process_frame
	ap.pressed.emit()
	check("events.report", not ap.is_visible_in_tree() and not ap.has_focus() and chart.probe == tip, true)
	report.hide()
	await process_frame
	check("events.reopen", ap.is_visible_in_tree() and layer.event_at_pin() == "CONTACT", true)
	ap.grab_focus()
	west.state.hz = 0
	chart.present(west)
	await process_frame
	await process_frame
	check("events.invalid", chart.coast == null and not ap.visible and root.gui_get_focus_owner() == null, true)
	ap.pressed.emit()
	check("events.obsolete", layer.event_at_pin().is_empty() and chart.probe == tip, true)
	var parked := vehicle(2.0, [0.0, 0.0, 0.0])
	parked.advance(0.75)
	chart.present(parked)
	await process_frame
	await process_frame
	check("events.parked", chart.end_s == 0.0 and not layer.get_children().any(func(node): return node.visible), true)


func run() -> void:
	_mount()
	await _caption()
	if DisplayServer.get_name() != "headless":
		await _pinned_focus()
	await _navigation()
	await _later()
	await _crowded()
	await _tangent()
	await _wrap()
	deck.free()
	print("DONE ", checks)
	quit(1 if failures else 0)
