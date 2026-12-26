extends "res://tests/burn_day.gd"
## Long, precise jumps should remain legible on the real flight deck.
## Invalid drafts cannot change the running mission or round to a jump.


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://range-edits.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	_tap("Range/Time/Speed0")
	await process_frame
	var strip: Control = app.get_node("Range/Time")
	var field: LineEdit = strip.get_node("Interval")
	var jumps := []
	var warnings := []
	strip.jump.connect(func(seconds): jumps.append(seconds))
	strip.message.connect(func(hint): warnings.append(hint))
	var initial := line.snapshot()
	var drafts := ["0.25e-", "4e+", "1e-500", "-1", "1.2.3"]
	for i in drafts.size():
		await _advance(drafts[i])
		check("range.interval.warn." + str(i), warnings.size(), i + 1)
		check("range.interval.hold." + str(i), line.snapshot() == initial, true)
	check("range.interval.no_command", jumps, [])
	var raw := "0.26794926943195"
	var t: float = line.clock_s
	await _advance(raw)
	check("range.interval.kept", field.text, raw)
	check("range.interval.delta", absf(line.clock_s - t - raw.to_float()) < 1e-12, true)
	check("range.interval.exact", jumps.back(), raw.to_float())
	check("range.interval.accessible", field.tooltip_text.contains(raw), true)
	check("range.interval.beginning", field.get_scroll_offset(), 0.0)
	var font := field.get_theme_font("font")
	var width := font.get_string_size(raw, HORIZONTAL_ALIGNMENT_LEFT, -1, field.get_theme_font_size("font_size")).x
	var available := field.size.x - field.get_theme_stylebox("normal").get_minimum_size().x
	check("range.interval.width", width < available, true)
	var last := 0.0
	for key in ["Speed0", "Speed1", "Speed5", "Speed25", "Interval", "Jump"]:
		var rect: Rect2 = strip.get_node(key).get_rect()
		check("range.interval.separate." + key, rect.position.x >= last and rect.end.x <= strip.size.x, true)
		last = rect.end.x
	t = line.clock_s
	await _advance(".125e+1")
	check("range.interval.exponent", absf(line.clock_s - t - 1.25) < 1e-12, true)
	check("range.interval.count", jumps.size(), 2)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
