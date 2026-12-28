extends "res://tests/program.gd"
## Global ground track on the actual range. Keep the same chart and flight
## when switching between the full-width map and the detailed desk.
const UI = preload("res://client/program/palette.gd")
const Plot = preload("res://client/projection/plot.gd")
const Coast = preload("res://core/projection/coast.gd")
const EAST := {"lat_rad": deg_to_rad(41.6), "lon_rad": deg_to_rad(179.987), "azimuth_rad": deg_to_rad(37.0)}
const WEST := {"lat_rad": EAST.lat_rad, "lon_rad": deg_to_rad(-170.0), "azimuth_rad": EAST.azimuth_rad}
const SOUTHWEST := {"lat_rad": deg_to_rad(-89.0), "lon_rad": -EAST.lon_rad, "azimuth_rad": EAST.azimuth_rad}
const ZERO := {"lat_rad": 0.0, "lon_rad": 0.0, "azimuth_rad": EAST.azimuth_rad}
const NEXT := {"lat_rad": deg_to_rad(-22.0), "lon_rad": deg_to_rad(86.0), "azimuth_rad": deg_to_rad(70.0)}
var deck
var chart
var reference := {}


func _start(tag: String) -> void:
	check(tag + ".start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://launch-marker-%s-%d" % [tag, OS.get_process_id()]


func _place(site: Dictionary) -> bool:
	return app.session.place_pad(app.session.launch_site().key, site)


func _checkpoint(tag: String) -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var old = app.session
	for code in [KEY_S, KEY_O]:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = code
			event.ctrl_pressed = true
			event.pressed = down
			root.push_input(event, true)
		await process_frame
	check(tag + ".restore", app.session != old and app.session.snapshot() == before, true)


func _screen(point: Vector2) -> Vector2:
	return chart._plot.get_global_transform_with_canvas() * (point - chart.PLOT.position)


func _ink(frame: Image, at: Vector2, color: Color, tolerance := 0.12) -> bool:
	var pixel := frame.get_pixelv(Vector2i(at.floor()))
	return maxf(absf(pixel.r - color.r), maxf(absf(pixel.g - color.g), absf(pixel.b - color.b))) < tolerance


# Look for the four edges of the gold 8 × 8 outline, not just a warm
# pixel on the track. The centre of the launch marker is unfilled.
func _square(frame: Image, at: Vector2) -> bool:
	for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var gold := false
		for step in range(-2, 3):
			var point: Vector2 = at + axis * 4.0 + axis.orthogonal() * step
			if _ink(frame, _screen(point), UI.SUN):
				gold = true
		if not gold:
			return false
	return true


# A parked ship covers the small launch square. Sample each gold arm
# twice, away from the shared elbow, so one stroke cannot count for both.
func _corners(frame: Image, at: Vector2) -> bool:
	for x in [-1, 1]:
		for y in [-1, 1]:
			for step in [9, 10]:
				if not _ink(frame, _screen(at + Vector2(12 * x, step * y)), UI.SUN):
					return false
				if not _ink(frame, _screen(at + Vector2(step * x, 12 * y)), UI.SUN):
					return false
	return true


# The reference is another grounded Swift at the same time, scale and
# orientation. Compare around the glyph so terrain cannot stand in for it.
func _ship(tag: String, frame: Image, background: Image, at: Vector2) -> void:
	var arrow := 0
	for y in range(-4, 5):
		for x in range(-4, 5):
			var p := _screen(at + Vector2(x, y))
			if _ink(frame, p, UI.TEXT) and not _ink(background, p, UI.TEXT):
				arrow += 1
	var halo := 0
	for quadrant in 4:
		for i in 4:
			var offset := Vector2.from_angle((quadrant * 4 + i) * TAU / 16.0) * 12.0
			var point := _screen(at + offset)
			if not _ink(frame, point, background.get_pixelv(Vector2i(point.floor())), 0.025):
				halo += 1
				break
	print("LAUNCH ", tag, " arrow pixels ", arrow, ", halo quadrants ", halo)
	check(tag + ".arrow", arrow >= 20, true)
	check(tag + ".halo", halo, 4)
	check(tag + ".corners", _corners(frame, at), true)


# Inspect the captions the detailed plot places over this flight. Their
# diamonds must stay on the actual events even when the boxes move.
func _west_labels(launch: Vector2, here: Vector2) -> void:
	var labels: Array = chart._plot._marker_layout()
	var seen := {}
	var anchored: bool = not chart._plot.compact_events
	var over_launch := []
	var over_ship := []
	for label in labels:
		var box: Rect2 = label.rect
		seen[label.key] = box
		anchored = anchored and box.has_area() and chart.PLOT.encloses(box) \
			and chart.markers.has(label.key) and label.at == chart.project(chart.markers[label.key])
		# Include the stroke on the 8 px square and the 13 px ship halo.
		if box.intersects(Rect2(launch, Vector2.ZERO).grow(5.0)):
			over_launch.append(label.key)
		if here.distance_to(here.clamp(box.position, box.end)) < 13.0:
			over_ship.append(label.key)
		print("CAPTION ", label.key, " ", label.at, " ", box)
	check("west.anchors", anchored and seen.has_all(["AP", "PE"]) and seen.size() == labels.size(), true)
	check("west.launch_clear", over_launch, [])
	check("west.ship_clear", over_ship, [])


# At Vela global fit the distance bar covers 1 Mm. Its caption starts
# six pixels beyond the bar. Require the same numeral and unit strokes
# as on the unobstructed Swift frame, alongside the arrow and halo.
func _scale_text(frame: Image, clear: Image) -> bool:
	var start := Vector2(293.0 + 1e6 / chart.metres_per_pixel, 422.0)
	var area := Rect2i(Rect2(_screen(start), _screen(start + Vector2(43, 16)) - _screen(start)))
	var digits := false
	var units := false
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			var point := Vector2(x, y)
			if _ink(clear, point, chart._plot.PALE):
				if not _ink(frame, point, chart._plot.PALE):
					return false
				if x < area.get_center().x:
					digits = true
				else:
					units = true
	return digits and units


func _capture(tag: String, layout: String, launch: Vector2, here: Vector2) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var id := tag + "_" + layout
	check(id + ".png", frame.save_png("res://reports/launch_marker_" + id + ".png"), OK)
	if tag == "clear82":
		reference[layout] = [frame, here]
		return
	if tag == "west82":
		var clear: Array = reference[layout]
		_ship("clear82_" + layout, clear[0], frame, clear[1])
		_ship(id, frame, clear[0], here)
		check(id + ".scale", _scale_text(frame, clear[0]), true)
		return
	if tag == "swift":
		reference[layout] = [frame, here]
	elif tag in ["orbit", "prime", "west"]:
		check(id + ".square", _square(frame, launch), true)
		check(id + ".next", _square(frame, chart.project(NEXT)), false)
	else:
		var other: Array = reference[layout]
		if tag == "north89":
			_ship("swift_" + layout, other[0], frame, other[1])
		_ship(id, frame, other[0], here)
		if tag == "southwest":
			check(id + ".scale", _scale_text(frame, other[0]), true)
	if tag in ["swift", "orbit", "west"]:
		check(id + ".zero", _square(frame, chart.project(ZERO)), false)


func _map(tag: String, site: Dictionary, grounded: bool) -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var line = app.session.line
	var flight = line.current()
	check(tag + ".record", [flight.pad, flight.local_pad(line.active())], [site, site])
	if not chart.visible:
		await press(KEY_M)
	if not chart.tracking:
		await press(KEY_C)
	await process_frame
	check(tag + ".fit", chart.is_visible_in_tree() and chart.tracking and not chart.pinned
		and chart.zoom == 1.0 and chart._pan == Vector2.ZERO and chart._origin == [0.0, 0.0], true)
	var launch: Vector2 = chart.project(flight.pad)
	var here: Vector2 = chart.project(chart.coast.initial)
	print("LAUNCH ", tag, " pad ", launch, " ship ", here, " zero ", chart.project(ZERO))
	if grounded:
		check(tag + ".ground", [line.active().state.name, line.active().state.phase, chart.coast.kind, here],
			["Swift", "runway", "Grounded", launch])
		# Plot clips its contents. The ship's halo has a 13 chart-pixel radius.
		check(tag + ".visible", chart.PLOT.encloses(Rect2(here - Vector2(13, 13), Vector2(26, 26))), true)
	else:
		check(tag + ".separate", line.pieces().size() == 2 and here.distance_to(launch) > 26.0
			and chart.project(chart.traces[1].coast.initial).distance_to(launch) > 26.0, true)
	for layout in ["wide", "desk"]:
		var wide: bool = layout == "wide"
		var factor: float = chart.size.x / chart.PLOT.size.x if wide else 1.0
		check(tag + "." + layout, [chart._plot.scale, chart.get_node("OrbitalView").is_visible_in_tree()],
			[Vector2.ONE * factor, wide])
		if tag == "west" and not wide:
			_west_labels(launch, here)
		await _capture(tag, layout, launch, here)
		await press(KEY_F3)
	check(tag + ".passive", deck.rate == 0.0 and not deck.busy() and not chart.pinned
		and app.session.snapshot() == before, true)


# A restore message can cover the wide chart or disappear between the
# three cached draws. Wait for the normal flight readout in both layouts.
func _settle_notice(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Navigation keeps a restore message up for 4200 ms. Wait at most
	# that long, then let navigation and the compact mirror refresh.
	var until := Time.get_ticks_msec() + 4200
	while app.nav._message.visible and Time.get_ticks_msec() < until:
		await process_frame
	await process_frame
	# The mirror keeps replacement text through its first two frames.
	# Inspect this frame after its update, not at the start of processing.
	await RenderingServer.frame_post_draw
	check(tag + ".notice", not app.nav._message.visible
		and not app.get_node("FlightView/Notice").is_visible_in_tree(), true)


func _ground() -> void:
	await _start("swift")
	check("swift.bench", app.session.library.example("swift") and _place(EAST), true)
	await _checkpoint("bench")
	check("swift.launch", app.session.launch_site().pad == EAST and app.session.rollout(), true)
	app.show_page("Range")
	await process_frame
	deck = app.panels.Range
	chart = deck.chart
	check("swift.next", _place(NEXT), true)
	await _checkpoint("swift")
	check("swift.saved", app.session.launch_site().pad, NEXT)
	await _settle_notice("swift")
	await _map("swift", EAST, true)
	for lat in [89, -89, 90, -90]:
		var tag := ("north" if lat > 0 else "south") + str(absi(lat))
		var pad := {"lat_rad": deg_to_rad(lat), "lon_rad": 0.0, "azimuth_rad": EAST.azimuth_rad}
		check(tag + ".launch", _place(pad) and app.session.rollout(), true)
		app.show_page("Range")
		await process_frame
		await _map(tag, pad, true)
	var line = app.session.line
	var selected: bool = line.select(0)
	deck.refresh()
	check("swift.reselect", selected and line.current().pad == EAST and app.session.launch_site().pad != EAST
		and chart.project(chart.coast.initial) == chart.project(EAST), true)


class RouteInk extends Plot:
	var samples := PackedVector2Array()
	var marks := []
	var strokes := []

	func _chevron(at: Vector2, _dir: Vector2, _tint: Color) -> void:
		marks.append(samples.find(at))

	func _stroke(points: PackedVector2Array, _tint: Color, primary: bool) -> void:
		if primary and points.size() > 1:
			strokes.append(points.duplicate())

	func paint(view, trace: Dictionary, launch: Vector2) -> void:
		chart = view
		compact_events = true
		samples = trace.screen
		# The unchanged parent accepts only the trace and its index.
		var route := Callable(self, "_route")
		route.callv([trace, 0] if route.get_argument_count() == 2 else [trace, 0, launch])


# One circular lap, 564 chart pixels in 184 intervals. Mark 74 lands on
# the launch. Sample 79 clears the square. Mark 148 must stay in place.
func _cadence() -> void:
	var arc := Coast.new()
	var radius := 1750000.0
	var speed := sqrt(2.4e13 / radius)
	var lon := -TAU * 74.0 / 184.0
	var solved := arc.read({"elapsed_s": 0.0, "environment": {},
		"position_m": [0.0, radius * cos(lon), -radius * sin(lon)],
		"velocity_mps": [0.0, -speed * sin(lon), -speed * cos(lon)]})
	var points := arc.curve(184)
	var screen := PackedVector2Array()
	for point in points:
		screen.append(chart.project(point))
	var launch: Vector2 = chart.project(ZERO)
	check("cadence.lap", solved and arc.kind == "Circular" and chart.tracking and screen.size() == 185
		and screen[74].is_equal_approx(launch) and screen[78].distance_to(launch) < 14.0
		and screen[79].distance_to(launch) >= 14.0, true)
	var trace := {"points": points, "screen": screen}
	var clear := RouteInk.new()
	var blocked := RouteInk.new()
	clear.paint(chart, trace, Vector2.INF)
	blocked.paint(chart, trace, launch)
	check("cadence.clear", clear.marks, [74, 148])
	check("cadence.blocked", blocked.marks, [79, 148])
	check("cadence.stroke", not clear.strokes.is_empty() and blocked.strokes == clear.strokes, true)
	clear.free()
	blocked.free()


func _orbit(tag: String, site: Dictionary) -> void:
	await _start(tag)
	check(tag + ".launch", _place(site) and app.session.rollout(), true)
	app.show_page("Range")
	await process_frame
	deck = app.panels.Range
	chart = deck.chart
	var line = app.session.line
	check(tag + ".guide", line.guide(150000.0) and line.advance_to(420.0), true)
	deck.refresh()
	check(tag + ".orbit", [line.clock_s, line.active().state.phase, line.active().state.thrust_n], [420.0, "orbit", 0.0])
	check(tag + ".next", _place(NEXT), true)
	await _map(tag, site, false)


func _southwest() -> void:
	await _start("southwest")
	check("southwest.launch", app.session.library.example("swift") and _place(SOUTHWEST) and app.session.rollout(), true)
	app.show_page("Range")
	await process_frame
	deck = app.panels.Range
	chart = deck.chart
	await _map("southwest", SOUTHWEST, true)


# A missing launch is distinct from a genuine equatorial launch. Compare
# body-fixed coordinates independently of the bearing and display metadata.
func _origin(tag: String, pad := {}) -> void:
	var point: Variant = chart.get("launch")
	if pad:
		var angles := [point.get("lat_rad"), point.get("lon_rad")] if point is Dictionary else []
		check(tag + ".origin", angles, [pad.lat_rad, pad.lon_rad])
	else:
		check(tag + ".origin", point, {})


func _symbol(tag: String, point: Vector2, present: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(tag + ".png", image.save_png("res://reports/launch_marker_" + tag + ".png"), OK)
	check(tag + ".square", _square(image, point), present)


# Same approach and bearing at the same scale. At 82° S both halos fit
# inside the clip even when the western runway lies under the scale.
func _pair() -> void:
	await _start("pair")
	check("pair.swift", app.session.library.example("swift"), true)
	var clear: Vector2
	var scale: float
	for tag in ["clear82", "west82"]:
		var pad := {"lat_rad": deg_to_rad(-82.0), "lon_rad": 0.0 if tag == "clear82" else SOUTHWEST.lon_rad,
			"azimuth_rad": EAST.azimuth_rad}
		check(tag + ".launch", _place(pad) and app.session.rollout(), true)
		app.show_page("Range")
		await process_frame
		deck = app.panels.Range
		chart = deck.chart
		await _map(tag, pad, true)
		_origin(tag, pad)
		var here: Vector2 = chart.project(chart.coast.initial)
		if tag == "clear82":
			clear = here
			scale = chart.metres_per_pixel
		else:
			check("pair.aligned", clear.y == here.y and clear.x - here.x > 26.0
				and chart.metres_per_pixel == scale and app.session.line.clock_s == 0.0, true)
			var bar := Rect2(287, 427, 1e6 / scale, 4)
			check("pair.scale_clear", here.distance_to(here.clamp(bar.position, bar.end)) >= 13.0, true)


# The same forecast can be presented without a launch reference. Check
# redraws in both directions while the probe and camera are away from fit.
func _cached() -> void:
	var line = app.session.line
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var coast = chart.coast
	var launch: Vector2 = chart.project(WEST)
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_WHEEL_UP]:
		var at: Vector2 = chart.SCRUB.get_center() if button == MOUSE_BUTTON_LEFT else launch
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.position = chart.get_global_transform_with_canvas() * at
			event.button_index = button
			event.pressed = down
			root.push_input(event, true)
		await process_frame
	var pan: Vector2 = chart._pan
	var zoom: float = chart.zoom
	var pin: float = chart.end_s * 0.5
	check("cache.pivot", chart.pinned and chart.probe.get("time_s") == pin and zoom > 1.0
		and pan != Vector2.ZERO and chart.project(WEST).is_equal_approx(launch), true)
	_origin("cache.initial", WEST)
	await _symbol("cache_initial", launch, true)
	for tag in ["omitted", "resumed"]:
		if tag == "omitted":
			chart.present(line.active(), line.pieces())
		else:
			deck.refresh()
		_origin(tag, {} if tag == "omitted" else WEST)
		await _symbol(tag, launch, tag == "resumed")
		check(tag + ".retained", chart.coast == coast and chart.tracking and chart.pinned
			and chart.probe.get("time_s") == pin and chart._pan == pan and chart.zoom == zoom
			and app.session.snapshot() == before and deck.rate == 0.0, true)


func _pieces() -> void:
	# Use the two actual articles left by the west launch. Restore with
	# the spent stage selected and a different point set for next time.
	await press(KEY_F3)
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	var stage = app.session.line.active()
	check("split.stage", app.session.line.focus == 1 and chart._ship == stage and chart.tracking, true)
	_origin("split.stage", WEST)
	await _checkpoint("split")
	var line = app.session.line
	check("split.loaded", line.focus == 1 and line.active() != stage and chart._ship == line.active()
		and line.current().pad == WEST and app.session.launch_site().pad == NEXT, true)
	_origin("split.loaded", WEST)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	check("split.primary", line.focus == 0 and chart._ship == line.active() and line.clock_s == 420.0, true)
	await _settle_notice("split")
	await _cached()


func _formation() -> void:
	await _start("formation")
	check("default.launch", app.session.rollout(), true)
	app.show_page("Range")
	await process_frame
	deck = app.panels.Range
	chart = deck.chart
	var line = app.session.line
	await press(KEY_M)
	await press(KEY_C)
	check("default.site", line.current().pad == line.Placement.DEFAULT and line.current().local_pad(line.active()).is_empty()
		and chart.tracking, true)
	_origin("default", ZERO)
	# Start the practice pair well away from the equator's zero meridian.
	check("formation.start_pair", line.rehearse({}, {}, 0, 0, {"phase_rad": PI / 2.0}), true)
	deck.refresh()
	check("formation.away", chart.project(chart.coast.initial).distance_to(chart.project(ZERO)) > 26.0, true)
	_origin("formation.lead")
	await _symbol("formation", chart.project(ZERO), false)
	check("formation.other", line.select(2), true)
	deck.refresh()
	_origin("formation.receiver")
	check("formation.return", line.select(0), true)
	deck.refresh()
	_origin("default.return", ZERO)


func _crossing() -> void:
	await _start("moon")
	var moon := {"system_id": "vela", "version": 1, "body_id": "skein"}
	check("moon.launch", app.session.select_site(moon) and _place(NEXT) and app.session.rollout(), true)
	app.show_page("Range")
	await process_frame
	deck = app.panels.Range
	chart = deck.chart
	var line = app.session.line
	await press(KEY_M)
	await press(KEY_C)
	check("moon.site", chart.tracking and chart.primary_name == "Skein" and line.primary_key() == moon, true)
	_origin("moon", NEXT)
	# Burn for 100 s and coast across Skein’s gravity boundary with the
	# same craft. Its recorded pad still belongs to Skein.
	var ship = line.active()
	check("moon.depart", line.command("stage") and line.command("throttle", 1.0) and line.advance(100.0)
		and line.command("cut") and line.advance_to(600.0), true)
	var before: Dictionary = app.session.snapshot().duplicate(true)
	deck.refresh()
	check("moon.crossed", line.primary_id() == "vela" and chart.primary_name == "Vela" and chart._ship == ship
		and line.current().origin == moon and line.current().pad == NEXT and chart.tracking, true)
	_origin("moon.away")
	check("moon.passive", app.session.snapshot() == before and deck.rate == 0.0 and line.clock_s == 600.0, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	await _ground()
	await _orbit("prime", ZERO)
	_cadence()
	await _orbit("orbit", EAST)
	await _orbit("west", WEST)
	await _pieces()
	await _southwest()
	await _pair()
	await _formation()
	await _crossing()
	print("DONE ", count)
	quit(1 if failed else 0)
