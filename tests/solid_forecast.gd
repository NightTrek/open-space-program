extends "res://tests/orbital_view.gd"
## A solid can still be driving the vehicle after an accepted throttle cut.
## Share just the input and display helpers with the original map journey.
const SOLID := "Solid burns on · plot omits thrust and drag"


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(app)
	var bench = app.session.library.bench
	var built: bool = bench.new_design("vertical", "Arch") and bench.place("pod") \
		and bench.place("split_160", bench.selected, "bottom", {"stage": 1}) \
		and bench.place("arch", bench.selected)
	check("solid.rollout", built and app.session.rollout(), true)
	if failed:
		quit(1)
		return
	app.show_page("Range")
	deck = app.panels.Range
	chart = deck.chart
	await process_frame
	_key(KEY_M)
	app.nav.hide()
	for node in deck.get_children():
		if node is Control and node.visible and node != chart:
			node.hide()
	wide = load(VIEW).new()
	wide.mount(deck)
	wide.activate()
	await _refresh_help()
	check("solid.grounded", "Ground support" in _caption() and not wide.get_node("Ruler").visible, true)
	await _launch_arch()
	await _mixed()
	print("DONE ", count)
	quit(1 if failed else 0)


func _caption() -> String:
	return wide.get_node("Model").text


func _fly(tag: String, seconds: float) -> void:
	var line = app.session.line
	var s: Dictionary = line.active().state
	var expected := int(s.tick + seconds * s.hz)
	check("solid.ticks." + tag, line.advance(seconds) and s.tick == expected, true)
	deck.refresh()
	await _refresh_help()


func _launch_arch() -> void:
	var s: Dictionary = app.session.line.active().state
	_key(KEY_Z)
	_key(KEY_ENTER)
	check("solid.ignition", [s.controls.throttle, s.parts[2].lit, s.tick, deck.rate], [1.0, true, 0, 0.0])
	await _fly("climb", 2.0)
	check("solid.climbing", s.vertical_mps > 0.0 and s.thrust_n > 0.0 and chart.powered and chart.end_s > 0.0, true)
	check("solid.before", _caption(), SOLID)
	var tick: int = s.tick
	var fuel: float = s.parts[2].fuel_kg
	_key(KEY_X)
	await _refresh_help()
	check("solid.cut", [s.controls.throttle, s.tick, deck.rate], [0.0, tick, 0.0])
	check("solid.firing", s.thrust_n > 0.0 and s.flow_kg_s > 0.0 and chart.powered, true)
	check("solid.after", _caption(), SOLID)
	var model: Label = wide.get_node("Model")
	var font := model.get_theme_font("font")
	var width := font.get_string_size(model.text, HORIZONTAL_ALIGNMENT_LEFT, -1, model.get_theme_font_size("font_size")).x
	check("solid.fit", model.is_visible_in_tree() and model.get_line_count() == 1 and width <= model.size.x \
		and model.get_global_rect().end.x <= 595.0, true)
	await capture("solid_forecast")
	if DisplayServer.get_name() != "headless":
		var frame := root.get_texture().get_image()
		check("solid.native", frame.get_size(), Vector2i(1280, 800))
	var snapshot: Dictionary = app.session.snapshot()
	_key(KEY_C)
	await _refresh_help()
	check("solid.track", chart.tracking and _caption() == SOLID, true)
	_key(KEY_M)
	check("solid.exterior", deck.sky.visible and not chart.visible, true)
	_key(KEY_M)
	await _refresh_help()
	check("solid.return", wide.is_visible_in_tree() and _caption() == SOLID and app.session.snapshot() == snapshot, true)
	await _fly("resume", 0.25)
	print("Arch after X, tick ", s.tick, ", throttle ", s.controls.throttle, ", thrust N ", s.thrust_n,
		", fuel kg ", fuel, " -> ", s.parts[2].fuel_kg, ", model width px ", width)
	check("solid.sustained", s.controls.throttle == 0.0 and s.thrust_n > 0.0 and s.parts[2].fuel_kg < fuel, true)
	check("solid.resumed", _caption(), SOLID)
	_key(KEY_ENTER)
	await _refresh_help()
	var line = app.session.line
	check("solid.release", line.pieces().size() == 2 and line.active().state.thrust_n == 0.0 \
		and _caption().begins_with("Gravity only"), true)
	check("solid.select", line.select(line.selected, 1), true)
	deck.present(app.session)
	await _refresh_help()
	check("solid.detached", line.active().state.thrust_n > 0.0 and _caption() == SOLID, true)


func _mixed() -> void:
	# A liquid assist motor keeps the chart powered before ignition and
	# through burnout. Other installed solids cannot justify a warning.
	var bench = app.session.library.bench
	var built: bool = bench.new_design("vertical", "Mixed") and bench.place("pod") \
		and bench.place("ketch", bench.selected) \
		and bench.place("arch", bench.selected, "bottom", {"enabled": false}) \
		and bench.place("arch", bench.selected, "bottom", {"fill": 0.0}) \
		and bench.place("arch", bench.selected, "bottom", {"stage": 1, "fill": 0.03})
	var launched: bool = built and app.session.rollout()
	check("solid.mixed.rollout", launched, true)
	if not launched:
		return
	deck.present(app.session)
	var s: Dictionary = app.session.line.active().state
	_key(KEY_Z)
	_key(KEY_ENTER)
	await _fly("liquid", 1.0)
	check("solid.mixed.inactive", not s.parts[2].enabled and s.parts[3].lit and s.parts[3].fuel_kg == 0.0 \
		and not s.parts[4].lit and s.parts[4].fuel_kg > 0.0, true)
	check("solid.liquid", chart.powered and _caption().begins_with("If cut now") and "no thrust or drag" in _caption(), true)
	_key(KEY_ENTER)
	await _fly("both", 0.25)
	check("solid.mixed.lit", s.parts[4].lit and s.parts[4].fuel_kg > 0.0 and s.controls.throttle == 1.0, true)
	check("solid.mixed.model", _caption(), SOLID)
	var burning: Dictionary = app.session.snapshot()
	await _fly("burnout", 2.0)
	check("solid.mixed.spent", s.parts[4].fuel_kg == 0.0 and s.thrust_n > 0.0 and chart.powered, true)
	check("solid.liquid.again", _caption().begins_with("If cut now") and "no thrust or drag" in _caption(), true)
	_key(KEY_X)
	await _refresh_help()
	check("solid.coast", s.thrust_n == 0.0 and not chart.powered and _caption().begins_with("Gravity only") \
		and "drag excluded" in _caption() and wide.get_node("Ruler").visible, true)
	check("solid.restore", app.session.restore(burning), true)
	deck.present(app.session)
	await _refresh_help()
	var parts: Array = app.session.line.active().state.parts
	check("solid.replaced", not is_same(parts, s.parts) and parts[4].id == s.parts[4].id and parts[4].fuel_kg > 0.0, true)
	check("solid.restored.model", _caption(), SOLID)
