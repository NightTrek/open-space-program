extends "res://tests/orbital_view.gd"
## Check the detailed map on real flights. The production legend stays in
## place for the pixel checks. An offscreen copy records its draw arguments.
const SOLID := "Solid burns on · plot omits thrust and drag"
const LIQUID := "Cutoff now   ·   no further thrust or drag"
const COAST := "Gravity only   ·   atmospheric drag excluded"
var readout := Readout.new()


class Readout:
	extends "res://client/projection/legend.gd"
	var model := ""
	var width := 0.0
	var end_x := 0.0
	var fits := false
	var forecast_x := 0.0

	func _text(at: Vector2, value: String, px: int, _color: Color, span := -1.0, right := false) -> void:
		if at.y != 89:
			return
		if right:
			forecast_x = at.x
		else:
			model = value
			width = ThemeDB.fallback_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			end_x = at.x + width
			fits = width <= span


func _caption() -> String:
	readout.model = ""
	readout.queue_redraw()
	await process_frame
	await process_frame
	return readout.model


func _fly(tag: String, seconds: float) -> void:
	var line = app.session.line
	var s: Dictionary = line.active().state
	var tick := int(s.tick + seconds * s.hz)
	check("legend.ticks." + tag, line.advance(seconds) and s.tick == tick, true)
	deck.refresh()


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
	check("legend.rollout", built and app.session.rollout(), true)
	if failed:
		quit(1)
		return
	app.show_page("Range")
	deck = app.panels.Range
	chart = deck.chart
	readout.chart = chart
	readout.position.y = 1000
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(readout)
	await process_frame
	await _arch()
	await _mixed()
	print("DONE ", count)
	quit(1 if failed else 0)


func _arch() -> void:
	var line = app.session.line
	var s: Dictionary = line.active().state
	_key(KEY_Z)
	_key(KEY_ENTER)
	_fly("ascent", 2.0)
	_key(KEY_X)
	_key(KEY_M)
	var grain: float = s.parts[2].fuel_kg
	var engine: Dictionary = line.active().propellants().engines[s.parts[2].id]
	check("legend.cut", [s.tick, deck.rate, s.controls.throttle], [240, 0.0, 0.0])
	check("legend.firing", engine.profile == "solid" and engine.thrust_n > 0.0 and s.flow_kg_s > 0.0 \
		and chart.powered and chart.end_s > 0.0 and chart._legend.is_visible_in_tree(), true)
	check("legend.after_cut", await _caption(), SOLID)
	print("Arch after X, tick ", s.tick, ", thrust N ", s.thrust_n, ", model width px ", readout.width)
	check("legend.fit", readout.fits and readout.end_x < readout.forecast_x, true)
	await capture("legend_solid")
	if DisplayServer.get_name() != "headless":
		var frame := root.get_texture().get_image()
		check("legend.native", frame.get_size(), Vector2i(1280, 800))
		var start := Vector2i(chart._legend.global_position) + Vector2i(286, 89)
		check("legend.ink", _ink(frame, start) and _ink(frame, start + Vector2i(int(readout.width) - 16, 0)), true)
	var vehicle: Dictionary = line.snapshot()
	_key(KEY_C)
	check("legend.track", [chart.tracking, await _caption()], [true, SOLID])
	check("legend.observer", line.snapshot() == vehicle, true)
	_fly("grain", 0.25)
	check("legend.burning", s.controls.throttle == 0.0 and s.parts[2].fuel_kg < grain and s.thrust_n > 0.0, true)
	_key(KEY_ENTER)
	check("legend.separate", line.pieces().size() == 2 and not chart.powered and chart.traces.size() == 2, true)
	check("legend.primary", await _caption(), COAST)
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	check("legend.booster", line.focus == 1 and chart._ship == line.active() and chart.powered, true)
	check("legend.detached", await _caption(), SOLID)
	await capture("legend_detached")
	# An unsolvable sample must not leave a powered caption behind.
	var invalid = line.active().get_script().new()
	check("legend.copy", invalid.restore(line.active().snapshot()), true)
	invalid.state.position_m = [0.0, 0.0, 0.0]
	chart.present(invalid)
	check("legend.unavailable", [chart.coast == null, await _caption()], [true, ""])
	deck.refresh()
	check("legend.return", await _caption(), SOLID)


func _ink(image: Image, baseline: Vector2i) -> bool:
	for y in range(baseline.y - 10, baseline.y + 4):
		for x in range(baseline.x, baseline.x + 16):
			if image.get_pixel(x, y).get_luminance() > 0.5:
				return true
	return false


func _mixed() -> void:
	# Leave the previous flight as a player would. Closing the Flights
	# report restores keyboard focus to its button, which owns Enter.
	app.show_page("Workshop")
	# The Ketch keeps producing thrust before and after the short solid burn.
	var bench = app.session.library.bench
	var built: bool = bench.new_design("vertical", "Mixed") and bench.place("pod") \
		and bench.place("ketch", bench.selected) \
		and bench.place("arch", bench.selected, "bottom", {"enabled": false}) \
		and bench.place("arch", bench.selected, "bottom", {"fill": 0.0}) \
		and bench.place("arch", bench.selected, "bottom", {"stage": 1, "fill": 0.03})
	var launched: bool = built and app.session.rollout()
	check("legend.mixed", launched, true)
	if not launched:
		return
	app.show_page("Range")
	check("legend.ground", await _caption(), "Ground support   ·   no free coast yet")
	var s: Dictionary = app.session.line.active().state
	_key(KEY_Z)
	_key(KEY_ENTER)
	_fly("liquid", 1.0)
	check("legend.inactive", chart.powered and not s.parts[2].enabled and s.parts[3].lit \
		and s.parts[3].fuel_kg == 0.0 and not s.parts[4].lit and s.parts[4].fuel_kg > 0.0, true)
	check("legend.controllable", await _caption(), LIQUID)
	_key(KEY_ENTER)
	_fly("both", 0.25)
	check("legend.ignition", s.parts[4].lit and s.parts[4].fuel_kg > 0.0 and s.controls.throttle == 1.0, true)
	check("legend.both", await _caption(), SOLID)
	var burning: Dictionary = app.session.snapshot()
	_fly("exhaust", 2.0)
	check("legend.spent", s.parts[4].fuel_kg == 0.0 and chart.powered and s.thrust_n > 0.0, true)
	check("legend.liquid_again", await _caption(), LIQUID)
	_key(KEY_X)
	check("legend.cut_liquid", [chart.powered, await _caption()], [false, COAST])
	check("legend.restore", app.session.restore(burning), true)
	deck.present(app.session)
	check("legend.restored", await _caption(), SOLID)
