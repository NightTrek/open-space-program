extends "res://tests/projection_ui.gd"
## The wide inspector enlarges only the plot. Check its own 12 px lettering
## against unclipped, independently rasterized text in the same viewport.
const Plot = preload("res://client/projection/plot.gd")
const UI = preload("res://client/program/palette.gd")
const WIDE := 1280.0 / 736.0
const PIVOT := (Chart.PLOT.position - Vector2(0,56)) / (WIDE - 1.0)


class Forecast:
	const PLOT := Chart.PLOT
	var tracking := false
	var metres_per_pixel := 0.125
	# Deliberate formatter boundaries, independent of any particular orbit.
	var markers := {
		"AP":{"point":Vector2(640,150.5),"time_s":86399.0,"altitude_m":999999.9},
		"PE":{"point":Vector2(640,235.5),"time_s":59.99,"altitude_m":-1e10},
		"CONTACT":{"point":Vector2(640,400.0),"time_s":2.7},
		"ENTRY":{"point":Vector2(665,314.1),"time_s":649.0},
		"EXIT":{"point":Vector2(557,314.1),"time_s":683.0},
	}

	func project(sample: Dictionary) -> Vector2:
		return sample.point


class Captions extends Plot:
	func _draw() -> void:
		draw_set_transform(-position)
		_marks()
		_scale_bar()


class Reference extends Control:
	var sampling := 0.0

	func _line(at: Vector2, copy: String, ink: Color) -> void:
		draw_string(ThemeDB.fallback_font,at,copy,HORIZONTAL_ALIGNMENT_LEFT,-1,12,ink,
			TextServer.JUSTIFICATION_KASHIDA | TextServer.JUSTIFICATION_WORD_BOUND,
			TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,sampling)

	func _draw() -> void:
		draw_set_transform(-position)
		draw_style_box(UI.box(Color("081927ed"),5,Color(UI.SEA,0.42)),Rect2(285,130,139,41))
		draw_style_box(UI.box(Color("081927ed"),5,Color("7edcff6b")),Rect2(859,215,136,41))
		draw_style_box(UI.box(Color("081927bb"),4),Rect2(280,421,131,19))
		_line(Vector2(294,145),"Apoapsis",UI.SEA)
		_line(Vector2(294,162),"+23h 59m  ·  1000 km",UI.TEXT)
		_line(Vector2(868,247),"+60.0 s  ·  -1.00e10 m",UI.TEXT)
		_line(Vector2(373,434),"10 m",Color("bdcfe6"))


func _width(event: Dictionary) -> float:
	var copy := Chart.Legend.delay(event.time_s)+"  ·  "+Chart.Legend.distance(event.altitude_m,false)
	return ThemeDB.fallback_font.get_string_size(copy,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x


func _layout(plot: Plot) -> void:
	var events: Dictionary = plot.chart.markers
	check("caption.limit",_width(events.PE),119.0)
	check("caption.overflow",_width(events.AP),122.0)
	var boxes := {}
	for item in plot._marker_layout():
		boxes[item.key] = item.rect
	check("caption.fit",boxes.PE,Rect2(859,215,136,41))
	check("caption.expand",boxes.AP,Rect2(285,130,139,41))
	# A 136 px box clears this marker by 13 px. A 139 px box must move.
	events.AP.point.x = 434
	var first: Dictionary = plot._marker_layout()[0]
	check("caption.reflow",first.rect.position != boxes.AP.position and
		not first.rect.grow(12.0).has_point(events.AP.point),true)
	events.AP.time_s = 864000000.0
	events.AP.altitude_m = 9999999999.0
	events.PE.time_s = 864000000.0
	events.PE.altitude_m = -9999999999.0
	var seen := {}
	var clear := true
	var full := true
	for item in plot._marker_layout():
		var rect: Rect2 = item.rect
		clear = clear and Plot.LABEL_AREA.encloses(rect) and events[item.key].point == item.at
		for event in events.values():
			clear = clear and not rect.grow(12.0).has_point(event.point)
		for prior in seen.values():
			clear = clear and not rect.grow(6.0).intersects(prior)
		if item.key in ["AP","PE"]:
			full = full and rect.size.x >= 17 + _width(events[item.key])
		seen[item.key] = rect
	check("caption.coverage",clear and seen.size() == 5,true)
	check("caption.full",full,true)


func _resize(layer: Control, wide: bool) -> void:
	layer.pivot_offset = PIVOT if wide else Vector2.ZERO
	layer.scale = Vector2.ONE * WIDE if wide else Vector2.ONE


func _frame(name: String = "") -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if name != "":
		DirAccess.make_dir_recursive_absolute("res://reports")
		check("caption.png."+name,image.save_png("res://reports/plot_captions_"+name+".png"),OK)
	return image


func _letters(plot: Plot) -> void:
	var sample := Reference.new()
	for layer in [plot,sample]:
		layer.position = Chart.PLOT.position
		layer.size = Chart.PLOT.size
		layer.clip_contents = true
		root.add_child(layer)
	var rows := {"title":Rect2(290,133,125,16),"expanded":Rect2(290,150,130,18),
		"limit":Rect2(865,235,126,18),"scale":Rect2(371,423,34,15)}
	for wide in [false,true]:
		var tag := "wide" if wide else "normal"
		_resize(plot,wide)
		_resize(sample,wide)
		sample.sampling = WIDE if wide else 0.0
		plot.show()
		sample.hide()
		var actual := await _frame(tag)
		plot.hide()
		sample.show()
		var wanted := await _frame()
		for key in rows:
			var area: Rect2 = rows[key]
			area.position -= Chart.PLOT.position
			var rect := Rect2i(plot.get_global_transform() * area)
			var expected := wanted.get_region(rect)
			var visible := false
			for x in expected.get_width():
				if expected.get_pixel(x,expected.get_height()/2).g > 0.5:
					visible = true
					break
			check("caption."+tag+"."+key,visible and
				actual.get_region(rect).get_data() == expected.get_data(),true)
	sample.free()


func _flight_chart() -> void:
	chart = Chart.new()
	chart.size = Vector2(1280,800)
	root.add_child(chart)
	var ship := vehicle(12.72,[0.0,8.2,0.0])
	var state := ship.snapshot()
	chart.present(ship)
	await process_frame
	check("caption.events",chart.markers.has_all(["AP","CONTACT"]),true)
	var point: Vector2 = chart.project(chart.markers.CONTACT)
	button(point,MOUSE_BUTTON_LEFT,true)
	button(point,MOUSE_BUTTON_LEFT,false)
	check("caption.pin",chart.pinned,true)
	check("caption.contact",chart.probe.get("time_s"),chart.markers.CONTACT.time_s)
	var markers: Dictionary = chart.markers.duplicate(true)
	var probe: Dictionary = chart.probe.duplicate(true)
	var positions: Array = chart._plot._marker_layout()
	var normal: Image
	for tag in ["native","flight","restored"]:
		var wide: bool = tag == "flight"
		chart._legend.visible = not wide
		chart._world.position = Vector2(0,56)-Chart.PLOT.position*WIDE if wide else Vector2.ZERO
		chart._world.scale = Vector2.ONE * WIDE if wide else Vector2.ONE
		_resize(chart._plot,wide)
		if DisplayServer.get_name() != "headless":
			var frame := await _frame(tag)
			if tag == "native":
				normal = frame
			if tag == "restored":
				check("caption.same_pixels",normal.get_data() == frame.get_data(),true)
		check("caption."+tag+".markers",chart._plot._marker_layout() == positions and
			chart.markers == markers and positions.size() == markers.size(),true)
		check("caption."+tag+".state",ship.snapshot() == state and chart.pinned and
			chart.probe == probe and chart.zoom == 1.0 and chart._drag == MOUSE_BUTTON_NONE,true)
	chart.free()


func run() -> void:
	var plot := Captions.new()
	plot.chart = Forecast.new()
	_layout(plot)
	plot.chart = Forecast.new()
	if DisplayServer.get_name() != "headless":
		await _letters(plot)
	plot.free()
	await _flight_chart()
	print("DONE ",checks)
	quit(1 if failures else 0)
