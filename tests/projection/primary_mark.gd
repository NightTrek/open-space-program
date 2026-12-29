extends "res://tests/projection_ui.gd"
## At Fit the periapsis diamond covers the entire disk of Orra. Identify
## the primary without hiding its name behind the ship or changing the conic.
const System = preload("res://core/astrodynamics/system.gd")
const EVENT := "Periapsis"


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("primary." + id, actual, expected)


func _inbound(tag: String, periapsis: float) -> Craft:
	var ship := Craft.new()
	var design := {"parts":[{"id":1, "part_id":"pod", "parent":0, "transform":Transform3D.IDENTITY}]}
	var env := System.environment("orra")
	var radius := 71500000.0
	var eccentricity := 1.251
	# Resolve the inbound speed and angular momentum in the equatorial plane.
	var tangent := sqrt(env.mu * periapsis * (1.0 + eccentricity)) / radius
	var radial := -sqrt(env.mu * (2.0 / radius + (eccentricity - 1.0) / periapsis) - tangent * tangent)
	var frame := {"environment":env, "position_m":[0.0, 0.8 * radius, 0.6 * radius],
		"velocity_mps":[0.0, 0.8 * radial + 0.6 * tangent, 0.6 * radial - 0.8 * tangent]}
	check(tag + ".configure", ship.configure(design, frame), true)
	return ship


func _caption(tag: String, qualified: bool) -> Dictionary:
	var rows: Array = chart._plot._marker_layout()
	var label: Dictionary = rows.front() if rows else {}
	var title: String = label.get("title", Chart.Legend.NAMES.PE)
	var event: Dictionary = chart.markers.PE
	var at: Vector2 = chart.project(event)
	var detail := Chart.Legend.delay(event.time_s) + "  ·  " + Chart.Legend.distance(event.altitude_m, false)
	var original: Dictionary = Chart.Plot._place({"PE":at}, {"PE":detail})[0]
	var width := ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	check(tag + ".layout", rows.size() == 1 and label.get("key") == "PE" and label.get("at") == at \
		and label.get("detail") == detail and label.get("rect") == original.rect and label.get("right") == original.right \
		and Chart.PLOT.encloses(original.rect) and width + 17.0 <= original.rect.size.x, true)
	if qualified:
		check(tag + ".title", "Orra" in title and EVENT in title, true)
	else:
		check(tag + ".title", title, EVENT)
	return label


func _pixels(tag: String, label: Dictionary, qualified: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check(tag + ".png", frame.save_png("res://reports/primary_mark_" + tag + ".png"), OK)
	# Compare the title row against unbounded type on the same background.
	# Keep this check independent of the layout returning the correct words.
	var title: String = label.get("title", EVENT) if qualified else EVENT
	if qualified and ("Orra" not in title or EVENT not in title):
		title = "Orra · Periapsis"
	var box: Rect2 = label.rect
	var reference := Control.new()
	reference.size = chart.size
	reference.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reference.draw.connect(func():
		var ink: Color = Chart.Legend.COLORS.PE
		reference.draw_style_box(Chart.UI.box(Color("081927ed"), 5, Color(ink, 0.42)), box)
		reference.draw_string(ThemeDB.fallback_font, box.position + Vector2(9, 15), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink))
	chart._plot.hide()
	chart.add_child(reference)
	await process_frame
	await RenderingServer.frame_post_draw
	var area := Rect2i(Rect2(chart.global_position + box.position + Vector2(6, 2), Vector2(box.size.x - 12, 18)))
	var expected := root.get_texture().get_image().get_region(area)
	var visible := false
	for x in expected.get_width():
		if expected.get_pixel(x, 9).g > 0.5:
			visible = true
			break
	check(tag + ".letters", visible and frame.get_region(area).get_data() == expected.get_data(), true)
	reference.free()
	chart._plot.show()


func _disk() -> Vector2:
	return chart.project({"position_m":[0.0, 0.0, 0.0]})


func _wheel_pin(fit: Dictionary) -> void:
	# Click a whole pixel inside PE. The chart pins the nearest sample on
	# the path, which need not be the exact solved time of periapsis.
	var tap: Vector2 = fit.at.round()
	var away := Vector2(480, 130)
	move(tap)
	var hit: Dictionary = chart.probe.duplicate(true)
	button(tap, MOUSE_BUTTON_LEFT, true)
	var held: bool = not chart.pinned and chart.probe == hit
	button(tap, MOUSE_BUTTON_LEFT, false)
	check("wheel.pin", held and chart.pinned and not hit.is_empty() and chart.probe == hit \
		and chart.project(hit).distance_to(fit.at) < 5.5, true)
	for step in [1, 2]:
		var tag := "wheel.%d" % step
		var prior: float = chart.zoom
		move(tap)
		button(tap, MOUSE_BUTTON_WHEEL_UP, true)
		button(tap, MOUSE_BUTTON_WHEEL_UP, false)
		move(away, away - tap)
		var pe: Vector2 = chart.project(chart.markers.PE)
		var delta := (pe - _disk()).abs()
		var radius: float = chart.coast.radius_m / chart.metres_per_pixel
		var pin: Vector2 = chart.project(chart.probe) if chart.probe else Vector2.ZERO
		# The disk extends beyond the diamond but is still inside the opaque pin.
		check(tag + ".covered", chart.zoom > prior and chart.pinned and chart.probe == hit \
			and Chart.PLOT.grow(-8.0).has_point(pin) and pin.distance_to(_disk()) + radius < 8.0 \
			and delta.x + delta.y + sqrt(2.0) * radius > 5.5, true)
		var label := _caption(tag, true)
		if step == 2:
			await _pixels("wheel", label, true)
	var path: PackedVector2Array = chart.traces[0].screen.duplicate()
	button(away, MOUSE_BUTTON_LEFT, true)
	button(away, MOUSE_BUTTON_LEFT, false)
	check("wheel.unpin", not chart.pinned and chart.probe.is_empty() and chart.traces[0].screen == path, true)
	button(Chart.CENTRE, MOUSE_BUTTON_LEFT, true, true)
	button(Chart.CENTRE, MOUSE_BUTTON_LEFT, false)
	check("wheel.refit", chart.zoom == 1.0 and not chart.pinned and chart._plot._marker_layout() == [fit], true)


func _crossing(fit: Dictionary) -> void:
	# Turn until the ship and periapsis are level, then slide the ship
	# across the column that holds the title. The chart still owns clicks.
	drag(Vector2(610, 180), Vector2(0, 188), MOUSE_BUTTON_RIGHT)
	drag(Vector2(755, 275), Vector2(-250, 0))
	var first: Vector2 = chart.project(chart.coast.initial)
	var clear: Dictionary = chart._plot._marker_layout()[0]
	var column: Rect2 = clear.rect
	check("pan.control", column.end.x < Chart.CENTRE.x and first.x > column.end.x + 13.0 \
		and clear.detail == fit.detail and clear.get("title") == fit.get("title"), true)
	drag(Vector2(755, 275), Vector2(-70, 0))
	var at: Vector2 = chart.project(chart.coast.initial)
	var pe: Vector2 = chart.project(chart.markers.PE)
	var radius: float = chart.coast.radius_m / chart.metres_per_pixel
	var offset := (pe - _disk()).abs()
	check("pan.crossing", column.has_point(at) and at.distance_to(first + Vector2(-70, 0)) < 0.01 \
		and offset.x + offset.y + sqrt(2.0) * radius < 5.5, true)
	var label: Dictionary = chart._plot._marker_layout()[0]
	var box: Rect2 = label.rect
	var ship := Rect2(at, Vector2.ZERO).grow(13.0)
	check("pan.clear", Chart.PLOT.encloses(box) and not box.intersects(ship) \
		and box.size == column.size and box.position.x == column.position.x, true)
	check("pan.title", label.key == "PE" and label.at == pe and label.detail == fit.detail \
		and "Orra" in label.get("title", "") and EVENT in label.title, true)
	await _pixels("pan", label, true)
	move(at)
	button(at, MOUSE_BUTTON_LEFT, true)
	button(at, MOUSE_BUTTON_LEFT, false)
	check("pan.pin", chart.pinned and not chart.probe.is_empty() and absf(chart.probe.time_s) < 1.0 \
		and chart.project(chart.probe).distance_to(at) < 0.01, true)
	check("pan.steady", chart._plot._marker_layout() == [label], true)
	button(Chart.CENTRE, MOUSE_BUTTON_LEFT, true, true)
	button(Chart.CENTRE, MOUSE_BUTTON_LEFT, false)
	check("pan.fit", not chart.pinned and chart.zoom == 1.0 and chart._plot._marker_layout() == [fit], true)


func _hover_crossing(fit: Dictionary) -> void:
	# The outbound leg crosses the usual title box while the ship stays clear.
	# One pixel of pointer travel used to flip the label above the probe.
	var original: PackedVector2Array = chart.traces[0].screen.duplicate()
	drag(Vector2(610, 180), Vector2(-145, 56), MOUSE_BUTTON_RIGHT)
	drag(Vector2(755, 275), Vector2(-360, 30))
	var pe: Vector2 = chart.project(chart.markers.PE)
	var offset := (pe - _disk()).abs()
	var radius: float = chart.coast.radius_m / chart.metres_per_pixel
	var ship := Rect2(chart.project(chart.coast.initial), Vector2.ZERO).grow(13.0)
	var usual: Rect2 = Chart.Plot._place({"PE":pe}, {"PE":fit.detail})[0].rect
	var path: PackedVector2Array = chart.traces[0].screen.duplicate()
	var rest: Dictionary = chart._plot._marker_layout()[0]
	check("hover.pose", chart.probe.is_empty() and chart.zoom == 1.0 and Chart.PLOT.encloses(ship) \
		and not usual.intersects(ship) and offset.x + offset.y + sqrt(2.0) * radius < 5.5, true)
	var steady := true
	var label := rest
	for x in [368, 369]:
		var tag := "hover." + str(x)
		var mouse := Vector2(x, 307)
		move(mouse, Vector2.RIGHT if x == 369 else Vector2.ZERO)
		await process_frame
		var at: Vector2 = chart.project(chart.probe) if chart.probe else Vector2.ZERO
		check(tag + ".hit", not chart.pinned and chart.probe.get("time_s", -1.0) > chart.markers.PE.time_s \
			and usual.has_point(at) and at.distance_to(mouse) < 0.1, true)
		label = chart._plot._marker_layout()[0]
		var box: Rect2 = label.rect
		check(tag + ".clear", Chart.PLOT.encloses(box) and not box.intersects(ship) \
			and not box.grow(12.0).has_point(pe) and not box.intersects(Rect2(at, Vector2.ZERO).grow(10.0)), true)
		steady = steady and rest == label and chart.traces[0].screen == path
	check("hover.steady", steady, true)
	check("hover.title", label.key == "PE" and label.at == pe and label.detail == fit.detail \
		and "Orra" in label.get("title", "") and EVENT in label.title, true)
	await _pixels("hover", label, true)
	var hit: Dictionary = chart.probe.duplicate(true)
	button(Vector2(369, 307), MOUSE_BUTTON_LEFT, true)
	button(Vector2(369, 307), MOUSE_BUTTON_LEFT, false)
	move(Vector2(368, 307), Vector2.LEFT)
	check("hover.pin", chart.pinned and chart.probe == hit and chart._plot._marker_layout() == [label], true)
	button(Chart.CENTRE, MOUSE_BUTTON_LEFT, true, true)
	button(Chart.CENTRE, MOUSE_BUTTON_LEFT, false)
	check("hover.fit", not chart.pinned and chart.probe.is_empty() and chart._plot._marker_layout() == [fit] \
		and chart.traces[0].screen == original, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	chart = Chart.new()
	chart.position = Vector2(0, 76)
	chart.size = Vector2(1280, 724)
	root.add_child(chart)
	var ship := _inbound("fit", 770000.0)
	var before := ship.snapshot()
	chart.present(ship)
	await process_frame
	var event: Dictionary = chart.markers.PE
	var pe: Vector2 = chart.project(event)
	var radius: float = chart.coast.radius_m / chart.metres_per_pixel
	var delta := (pe - _disk()).abs()
	check("fit.orbit", chart.primary_name == "Orra" and chart.coast.kind == "Hyperbola" \
		and chart.coast.radius_m == 650000.0 and absf(event.altitude_m - 120000.0) < 0.001, true)
	# The diamond's sides satisfy |x| + |y| = 5.5 in marker coordinates.
	check("fit.covered", delta.x + delta.y + sqrt(2.0) * radius < 5.5, true)
	var path: PackedVector2Array = chart.traces[0].screen.duplicate()
	var markers: Dictionary = chart.markers.duplicate(true)
	var fit := _caption("fit", true)
	await _pixels("fit", fit, true)
	chart._plot.compact_events = true
	_caption("compact", false)
	chart._plot.compact_events = false
	# A display name that cannot fit must leave the event intact.
	chart.primary_name = "A primary with a very long display name"
	_caption("crowded", false)
	chart.primary_name = "Orra"
	button(Chart.SCRUB.get_center(), MOUSE_BUTTON_LEFT, true)
	button(Chart.SCRUB.get_center(), MOUSE_BUTTON_LEFT, false)
	var pin: Dictionary = chart.coast.at(chart.end_s * 0.5)
	check("pin", chart.pinned and chart.probe == pin and chart._plot._marker_layout() == [fit], true)
	for i in 18:
		button(pe, MOUSE_BUTTON_WHEEL_UP, true)
		button(pe, MOUSE_BUTTON_WHEEL_UP, false)
	var point: Vector2 = chart.project(event)
	check("zoom.clear", point.distance_to(pe) < 0.01 and point.distance_to(_disk()) > 6.5 + \
		chart.coast.radius_m / chart.metres_per_pixel and chart.pinned and chart.probe == pin, true)
	await _pixels("zoom", _caption("zoom", false), false)
	button(Chart.CENTRE, MOUSE_BUTTON_LEFT, true, true)
	button(Chart.CENTRE, MOUSE_BUTTON_LEFT, false)
	check("refit", not chart.pinned and chart.zoom == 1.0 and chart._plot._marker_layout() == [fit] \
		and chart.traces[0].screen == path and chart.markers == markers, true)
	await _crossing(fit)
	await _hover_crossing(fit)
	await _wheel_pin(fit)
	check("ground", chart.cycle_camera(), "Ground track")
	_caption("ground", false)
	check("inertial", chart.cycle_camera(), "Inertial")
	check("unchanged", ship.snapshot() == before and chart.traces[0].screen == path and chart.markers == markers, true)
	# A tiny but separate world needs no extra words on the event.
	chart.present(_inbound("separate", 8000000.0))
	var other: Vector2 = chart.project(chart.markers.PE)
	var disk: float = chart.coast.radius_m / chart.metres_per_pixel
	check("separate.clear", disk < 2.0 and other.distance_to(_disk()) > disk + 6.5, true)
	_caption("separate", false)
	chart.free()
	print("DONE ", checks)
	quit(1 if failures else 0)
