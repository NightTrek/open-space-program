extends "res://tests/mount_input.gd"
## Use the published startup scene and real flight command routes. A display
## change is an observation, even with the solver paused halfway through a turn.
const TOP := "FlightView/Top/"
const OUT := "FlightView/Exterior/"
var deck
var hud


func _key(code: Key, down: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.echo = echo
	root.push_input(event, true)
	await process_frame


func _check_altitude_hover(tag: String) -> void:
	# The Range label sits beneath the compact altitude readout.
	# Themes with a tooltip make this a live pointer target in Panel.
	var label: Label = app.nav._focus
	var point := Vector2(550, 30)
	await _hover_map(point)
	check("view.hover." + tag, [label.get_global_rect().has_point(point),
		label.mouse_filter, root.gui_get_hovered_control() == label], [true, Control.MOUSE_FILTER_IGNORE, false])


# Hover without a pressed mouse button. The drag helper always carries
# MOUSE_BUTTON_MASK_LEFT so it cannot prove that a gesture really ended.
func _hover_map(point: Vector2, delta := Vector2.ZERO) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.relative = delta
	root.push_input(motion, true)
	await process_frame


func _map_gestures() -> void:
	var chart = deck.chart
	var plot: Control = chart.get_node("OrbitalView/Plot")
	var before: Dictionary = app.session.snapshot()
	await _hover_map(Vector2(550, 56))
	check("view.map.first_row", root.gui_get_hovered_control() == plot, true)
	check("view.map.live_path", chart.visible and chart.end_s > 0.0, true)
	var ruler_point := Vector2(420, 719)
	await _hover_map(ruler_point)
	check("view.map.hover", [chart.pinned, not chart.probe.is_empty()], [false, true])
	await _mouse(ruler_point, true)
	await _mouse(ruler_point, false)
	var pinned: Dictionary = chart.probe.duplicate(true)
	var tracking: bool = chart.tracking
	check("view.map.pin", chart.pinned and not pinned.is_empty(), true)
	await _chord(KEY_C, &"ctrl_pressed")
	check("view.map.copy", [chart.tracking, chart.pinned, chart.probe == pinned], [tracking, true, true])
	if chart.tracking != tracking:
		await press(KEY_C)
	# A pause at Flight centre must not clear an inspected sample.
	await click(TOP + "Centre")
	check("view.map.centre", app.page, "Centre")
	await press(KEY_F1)
	check("view.map.resume", [app.page, hud.visible, chart.visible, chart.pinned, chart.probe == pinned],
		["Range", true, true, true, true])
	# At T+2 both the plot and the ruler have data. Start in one
	# layout and release outside either hit surface in the other.
	for compact in [false, true]:
		for ruler in [false, true]:
			var tag := "view.drag." + ("compact" if compact else "panel") + (".ruler" if ruler else ".plot")
			await click("Range/Chart/OrbitalView/Fit")
			if not compact:
				await press(KEY_F3)
			var area: Rect2 = chart.SCRUB if ruler else chart.PLOT
			var start: Vector2 = chart.global_position + area.get_center()
			if compact:
				start = chart.get_node("OrbitalView/Ruler").get_global_rect().get_center() if ruler else plot.get_global_rect().get_center()
			await _mouse(start, true)
			var step := Vector2(44, 0)
			await _move(start + step, step)
			check(tag + ".start", [hud.visible, chart._drag, chart._scrubbing], [compact, MOUSE_BUTTON_LEFT, ruler])
			var pan: Vector2 = chart._pan
			var sample: Dictionary = chart.probe.duplicate(true)
			check(tag + ".moved", chart.pinned and not sample.is_empty() if ruler else pan != Vector2.ZERO, true)
			if ruler:
				var span := 1232.0 if compact else 712.0
				var expected: float = chart.end_s * (0.5 + step.x / span)
				check(tag + ".scaled", is_equal_approx(sample.get("time_s", -1.0), expected), true)
			else:
				var shift := step * (736.0 / 1280.0) if compact else step
				check(tag + ".scaled", pan.is_equal_approx(shift), true)
			await press(KEY_F3)
			check(tag + ".switched", [hud.visible, chart._drag, chart._scrubbing], [not compact, MOUSE_BUTTON_NONE, false])
			var outside := Vector2(420, 675)
			await _mouse(outside, false)
			check(tag + ".release", [chart._pan == pan, chart.pinned, not ruler or chart.probe == sample], [true, ruler, true])
			var at := Vector2(560, 340)
			await _hover_map(at, at - outside)
			check(tag + ".still", [chart._pan == pan, chart.pinned, not ruler or chart.probe == sample], [true, ruler, true])
			if compact:
				await press(KEY_F3)
	await click("Range/Chart/OrbitalView/Fit")
	check("view.drag.reset", [chart._pan, chart.pinned, chart._drag], [Vector2.ZERO, false, MOUSE_BUTTON_NONE])
	check("view.drag.safe", [app.session.snapshot() == before, deck.rate, deck.busy()], [true, 0.0, false])


func _pad_inputs() -> void:
	var craft = app.session.line.active()
	check("view.spoken.stage", "Towline" in app.get_node(OUT + "Stage").accessibility_description, true)
	check("view.spoken.flight", "Spire" in app.get_node(TOP + "Fleet").accessibility_name, true)
	await _key(KEY_W, true)
	check("view.held", craft.state.controls.pitch, 1.0)
	await press(KEY_F3)
	check("view.held.panel", craft.state.controls.pitch, 1.0)
	await press(KEY_F3)
	await press(KEY_M)
	check("view.held.map", craft.state.controls.pitch, 1.0)
	await _key(KEY_W, false)
	check("view.held.release", craft.state.controls.pitch, 0.0)
	await press(KEY_M)
	var initial: Dictionary = app.session.snapshot()
	var fleet: Button = app.get_node(TOP + "Fleet")
	var corner := fleet.get_global_rect().get_center()
	corner.y = fleet.get_global_rect().end.y - 2
	await _mouse(corner, true)
	await _mouse(corner, false)
	var report: Control = deck.get_node("Report")
	check("view.report.edge", report.is_visible_in_tree(), true)
	if not report.visible:
		await click(TOP + "Fleet")
	check("view.report.visible", report.visible and not hud.is_visible_in_tree(), true)
	var focus := root.gui_get_focus_owner()
	check("view.report.focus", focus != null and report.is_ancestor_of(focus), true)
	await press(KEY_F3)
	check("view.report.modal", report.visible and not hud.is_visible_in_tree(), true)
	await press(KEY_ESCAPE)
	check("view.report.return", not report.visible and hud.is_visible_in_tree(), true)
	check("view.report.same", initial == app.session.snapshot(), true)
	await press(KEY_H)
	check("view.heading", deck.pages.current == deck.get_node_or_null("Departure") and not hud.visible, true)
	await capture("flight_view_departure")
	await click("Range/Departure/Back")
	check("view.heading.return", hud.visible and deck.sky.is_visible_in_tree(), true)
	check("view.heading.paused", [deck.rate, craft.state.stage], [0.0, 0])
	await _target_sources()
	await _target_repair()
	await press(KEY_I)
	await click("Range/Oriel/Mark")
	await click("Range/Oriel/Watch")
	var watch: Label = hud.get_node_or_null("Watch")
	check("view.watch", watch != null and watch.is_visible_in_tree() and "Mark" in watch.text, true)
	await press(KEY_M)
	check("view.watch.map", watch != null and watch.is_visible_in_tree() and "Track" in watch.text, true)
	await press(KEY_M)
	await press(KEY_I)
	await click("Range/Oriel/Stop")
	await click("Range/Oriel/Back")
	check("view.watch.off", watch != null and not watch.is_visible_in_tree(), true)
	await press(KEY_F1)
	check("view.centre", app.page == "Centre" and not hud.visible and not app.get_node("Nav/Flight").visible, true)
	await press(KEY_F1)
	check("view.centre.return", app.page == "Range" and hud.is_visible_in_tree(), true)
	check("view.centre.same", initial == app.session.snapshot(), true)
	await _check_altitude_hover("return")
	await _history(KEY_S)
	check("view.save", FileAccess.file_exists(app.slot + ".workshop"), true)
	check("view.save.message", hud.get_node("Notice").visible, true)
	await _notice_lifetime()


# The navigation toast uses wall time. Model a graphics stall long
# enough for its deadline to pass before the next compact redraw.
func _expire_toast() -> void:
	app.nav._expires = Time.get_ticks_msec()
	app.nav._process(0.0)


func _notice_lifetime() -> void:
	var notice: Label = hud.get_node("Notice")
	var source: Label = app.nav._message
	var before: Dictionary = app.session.snapshot()
	_expire_toast()
	for i in 3:
		await process_frame
	check("view.notice.clear", notice.visible, false)
	var event := InputEventKey.new()
	event.keycode = KEY_S
	event.ctrl_pressed = true
	event.pressed = true
	root.push_input(event, true)
	check("view.notice.source", [source.visible, source.text], [true, "Workshop saved"])
	_expire_toast()
	check("view.notice.expired", source.visible, false)
	await process_frame
	event.pressed = false
	root.push_input(event, true)
	await process_frame
	check("view.notice.save", [notice.is_visible_in_tree(), notice.text], [true, "Workshop saved"])
	app.nav.notify("Save failed. Previous file kept.")
	_expire_toast()
	await process_frame
	check("view.notice.replaced", [notice.is_visible_in_tree(), notice.text], [true, "Save failed. Previous file kept."])
	for i in 3:
		await process_frame
	check("view.notice.dismiss", notice.visible, false)
	check("view.notice.paused", [deck.rate, app.session.snapshot() == before], [0.0, true])
	# A second notify changes the label without a second show signal.
	# Neither message reaches the ordinary polling path before expiry.
	var stage: Button = app.get_node(OUT + "Stage")
	stage.grab_focus()
	app.nav.notify("Workshop saved")
	var failure := "Save failed. Previous file kept."
	app.nav.notify(failure)
	check("view.notice.pending", [source.visible, source.text], [true, failure])
	_expire_toast()
	for i in 2:
		await process_frame
	check("view.notice.latest", [notice.is_visible_in_tree(), notice.text, notice.tooltip_text], [true, failure, failure])
	check("view.notice.focus", root.gui_get_focus_owner() == stage, true)
	await process_frame
	check("view.notice.dismiss_latest", notice.visible, false)
	await press(KEY_ESCAPE)
	app.nav.notify("Workshop saved")
	await press(KEY_F3)
	check("view.notice.details", not hud.visible and not notice.visible and deck.get_node("Power").is_visible_in_tree(), true)
	_expire_toast()
	await press(KEY_F3)
	check("view.notice.hidden", [hud.visible, notice.visible], [true, false])
	check("view.notice.same", [deck.rate, app.session.snapshot() == before], [0.0, true])


func _edit_target(path: String, value: String) -> void:
	var field: LineEdit = app.get_node(path)
	field.clear()
	await type_digits(path, value)
	await press(KEY_ENTER)


func _rate_ring(id: String) -> bool:
	return _button_ring(app.get_node(TOP + id))


func _button_ring(button: Button) -> bool:
	var ring := button.get_theme_stylebox("focus") as StyleBoxFlat
	if not ring:
		return false
	for side in [SIDE_TOP, SIDE_LEFT, SIDE_RIGHT, SIDE_BOTTOM]:
		if ring.get_border_width(side) < 2:
			return false
	var faces := ["pressed", "hover_pressed"] if button.button_pressed else ["normal", "hover"]
	var edge := ring.border_color.srgb_to_linear().get_luminance()
	for face in faces:
		var style := button.get_theme_stylebox(face) as StyleBoxFlat
		if not style:
			return false
		var fill := style.bg_color.srgb_to_linear().get_luminance()
		if (maxf(edge, fill) + 0.05) / (minf(edge, fill) + 0.05) < 3.0:
			return false
	return true


func _target_repair() -> void:
	var quick: Button = app.get_node(OUT + "Guide")
	await press(KEY_F3)
	await _edit_target("Range/Power/Target", "0")
	await press(KEY_F3)
	check("view.repair.zero", quick.text, "Check target in F3")
	check("view.repair.detail", "positive" in quick.accessibility_description, true)
	await press(KEY_F3)
	await _edit_target("Range/Power/Target", "")
	await press(KEY_F3)
	check("view.repair.empty", quick.text, "Check target in F3")
	check("view.repair.paused", [app.session.line.control_owner(), deck.rate], ["manual", 0.0])
	await press(KEY_F3)
	await _edit_target("Range/Power/Target", "150")
	await press(KEY_F3)
	check("view.repair.restored", quick.text, "Guide to 150 km   1×")


func _target_sources() -> void:
	var initial: Dictionary = app.session.snapshot()
	var quick: Button = app.get_node(OUT + "Guide")
	var plan: Button = app.get_node(OUT + "Departure")
	await press(KEY_F3)
	await _edit_target("Range/Power/Target", "220")
	await press(KEY_F3)
	check("view.target.quick", "220 km" in quick.text and "1×" in quick.text, true)
	check("view.target.quick_source", "220 km" in quick.accessibility_description and "F3" in quick.tooltip_text, true)
	check("view.target.separate", not "220" in plan.text and not "220" in plan.tooltip_text, true)
	await click(OUT + "Departure")
	check("view.target.first", deck.get_node("Departure/Height").text, "150")
	await _edit_target("Range/Departure/Height", "185")
	await click("Range/Departure/Back")
	check("view.target.return", "220 km" in quick.text and "185" not in quick.text, true)
	await press(KEY_H)
	check("view.target.planned", deck.get_node("Departure/Height").text, "185")
	await _edit_target("Range/Departure/Height", "150")
	await click("Range/Departure/Back")
	await press(KEY_F3)
	check("view.target.unchanged", deck.get_node("Power/Target").text, "220")
	await _edit_target("Range/Power/Target", "150")
	await press(KEY_F3)
	check("view.target.default", "150 km" in quick.text and "1×" in quick.text, true)
	check("view.target.passive", app.session.snapshot() == initial and deck.rate == 0.0, true)
	check("view.cut.solid", "solid" in app.get_node(OUT + "Cut").accessibility_description, true)
	check("view.cut.shared", app.get_node(TOP + "Cut").tooltip_text, app.get_node(OUT + "Cut").tooltip_text)


func _restore_pad() -> void:
	await _history(KEY_O)
	await process_frame


# Staging and throttle remain live under the map, including at zero
# simulation rate. Show what Enter would do before and after ignition.
func _header_fits() -> bool:
	if not app.get_node(TOP + "Details").is_visible_in_tree() or not app.get_node(TOP + "Map").is_visible_in_tree() \
			or not app.get_node("Nav/Workshop").is_visible_in_tree():
		return false
	if app.get_node(TOP + "Camera").is_visible_in_tree() != deck.sky.visible \
			or app.get_node(TOP + "Cut").is_visible_in_tree() != deck.chart.visible:
		return false
	var previous := 818.0
	for control in [app.get_node(TOP + "Cut"), app.get_node(TOP + "Map"), app.get_node(TOP + "Camera"),
			app.get_node(TOP + "Details"), app.get_node_or_null(TOP + "Centre"), app.get_node("Nav/Workshop")]:
		if not control or (control.name == "Centre" and not control.is_visible_in_tree()):
			return false
		if not control.is_visible_in_tree():
			continue
		var button := control as Button
		var box := button.get_global_rect()
		var face := button.get_theme_font("font")
		var points := button.get_theme_font_size("font_size")
		var width := face.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
		if box.position.x < previous + 4 or box.end.x > 1280 or box.end.y > 38 or width > box.size.x - 4:
			return false
		previous = box.end.x
	return true


func _map_header(camera_rect: Rect2) -> void:
	var cut: Button = app.get_node(TOP + "Cut")
	var centre := app.get_node_or_null(TOP + "Centre") as Button
	var before: Dictionary = app.session.snapshot()
	var point := camera_rect.get_center()
	check("view.header.map", _header_fits(), true)
	check("view.header.flight", "Flight" in app.get_node(TOP + "Map").text, true)
	check("view.header.separate", camera_rect.intersects(cut.get_global_rect()), false)
	await _mouse(point, true)
	await _mouse(point, false)
	check("view.header.safe", [app.session.snapshot() == before, deck.chart.visible, deck.rate], [true, true, 0.0])
	check("view.header.centre", centre and centre.is_visible_in_tree() and "F1" in centre.text, true)
	if centre:
		await click(TOP + "Centre")
	check("view.header.open", app.page, "Centre")
	if app.page == "Centre":
		await press(KEY_F1)
	# Using the centre from a paused, throttled map must preserve both.
	check("view.header.return", [app.page, deck.chart.visible, hud.is_visible_in_tree(), deck.rate], ["Range", true, true, 0.0])
	check("view.header.power", app.session.line.active().state.controls.throttle, 1.0)
	check("view.header.snapshot", app.session.snapshot() == before, true)
	app.get_node(TOP + "Details").grab_focus()
	await _gamepad(JOY_BUTTON_DPAD_RIGHT)
	check("view.header.right", centre != null and root.gui_get_focus_owner() == centre, true)
	await _gamepad(JOY_BUTTON_A)
	check("view.header.accept", app.page, "Centre")
	await _gamepad(JOY_BUTTON_B)
	check("view.header.cancel", [app.page, deck.chart.visible, hud.visible, deck.rate], ["Range", true, true, 0.0])
	await _gamepad(JOY_BUTTON_DPAD_LEFT)
	check("view.header.reset", root.gui_get_focus_owner() == app.get_node(TOP + "Pause"), true)
	await _gamepad(JOY_BUTTON_B)
	check("view.header.no_command", app.session.snapshot() == before, true)
	if app.session.line.active().state.controls.throttle != 1.0:
		await press(KEY_Z)


func _map_commands() -> void:
	var line = app.session.line
	var camera_rect: Rect2 = app.get_node(TOP + "Camera").get_global_rect()
	await press(KEY_M)
	var cue: Label = app.get_node_or_null(TOP + "Propulsion")
	check("view.chart.cue", cue != null and cue.is_visible_in_tree(), true)
	check("view.chart.pad", cue.text if cue else "", "Throttle 0%   ·   Next 00   Ignite")
	await press(KEY_Z)
	check("view.chart.request", line.active().state.controls.throttle, 1.0)
	check("view.chart.full", cue.text if cue else "", "Throttle 100%   ·   Next 00   Ignite")
	await press(KEY_ENTER)
	check("view.chart.ignition", [line.active().state.stage, line.current().bodies.size()], [1, 1])
	check("view.chart.next", cue.text if cue else "", "Throttle 100%   ·   Next 01   Ignite + release")
	check("view.chart.readout", cue != null and cue.accessibility_name == cue.text, true)
	check("view.chart.fit", cue != null and _cue_fits(cue), true)
	await _map_header(camera_rect)
	await click(TOP + "Cut")
	check("view.chart.zero", line.active().state.controls.throttle, 0.0)
	check("view.chart.cut", cue.text if cue else "", "Throttle 0%   ·   Next 01   Ignite + release")
	await press(KEY_ENTER)
	check("view.chart.release", [line.active().state.stage, line.current().bodies.size()], [-1, 2])
	check("view.chart.done", cue.text if cue else "", "Throttle 0%   ·   Stages complete")
	check("view.chart.paused", [deck.chart.visible, deck.rate, line.clock_s], [true, 0.0, 0.0])
	await press(KEY_M)
	check("view.chart.hidden", cue != null and not cue.is_visible_in_tree(), true)
	check("view.chart.return", app.get_node(OUT + "Stage").disabled, true)
	await _restore_pad()


func _cue_fits(cue: Label) -> bool:
	var font := cue.get_theme_font("font")
	var points := cue.get_theme_font_size("font_size")
	var text_size := font.get_string_size(cue.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	var rect := cue.get_global_rect()
	return text_size.x <= rect.size.x and text_size.y <= rect.size.y \
		and rect.end.y <= deck.chart.get_node("OrbitalView").plot_rect.position.y \
		and not rect.intersects(app.get_node(TOP + "Cut").get_global_rect())


func _ownership() -> void:
	var spent: Dictionary = app.session.snapshot()
	var message: String = app.nav._message.text
	await press(KEY_ENTER)
	check("view.spent.same", spent == app.session.snapshot(), true)
	check("view.spent.ignored", app.nav._message.text, message)
	await _restore_pad()
	check("view.restore.pad", app.session.line.active().state.stage, 0)
	check("view.restore.clock", [app.session.line.clock_s, deck.rate], [0.0, 0.0])
	check("view.restore.paused", hud.visible and app.get_node(TOP + "Pause").button_pressed, true)
	check("view.restore.rail", "Towline" in app.get_node(OUT + "Stage").tooltip_text, true)
	await press(KEY_F3)
	var camera: Button = deck.get_node("Camera")
	camera.grab_focus()
	await _key(KEY_ENTER, true)
	await _key(KEY_ENTER, true, true)
	await _key(KEY_ENTER, false)
	check("view.panel.camera", deck.sky.camera_name(), "Broadside")
	check("view.panel.unstaged", app.session.line.active().state.stage, 0)
	await press(KEY_SPACE)
	check("view.panel.pilot", deck.sky.camera_name(), "Pilot")
	check("view.panel.paused", deck.rate, 0.0)
	await press(KEY_KP_ENTER)
	check("view.panel.chase", deck.sky.camera_name(), "Chase")
	await press(KEY_F3)
	await _restore_pad()
	var target: LineEdit = deck.get_node("Power/Target")
	var height := target.text
	target.text = "invalid"
	await _key(KEY_W, true)
	await click(OUT + "Guide")
	check("view.guide.message", hud.get_node("Notice").visible and "altitude" in hud.get_node("Notice").text, true)
	check("view.guide.invalid", [app.session.line.control_owner(), deck.rate], ["manual", 0.0])
	check("view.guide.held", app.session.line.active().state.controls.pitch, 1.0)
	await _key(KEY_W, false)
	check("view.guide.cancelled", app.session.line.active().state.controls.pitch, 0.0)
	target.text = height
	await _key(KEY_W, true)
	await click(OUT + "Guide")
	check("view.guide.active", app.session.line.control_owner(), "ascent")
	check("view.guide.rate", deck.rate, 1.0)
	await _key(KEY_W, false)
	check("view.guide.released", app.session.line.control_owner(), "ascent")
	await click(TOP + "Pause")
	check("view.guide.freeze", [deck.rate, app.session.line.control_owner()], [0.0, "ascent"])
	check("view.guide.manual", app.get_node(OUT + "Guide").text, "Take manual control")
	await _key(KEY_W, true)
	check("view.guide.new_press", app.session.line.control_owner(), "manual")
	await _key(KEY_W, false)
	check("view.guide.neutral", app.session.line.active().state.controls.pitch, 0.0)
	await _restore_pad()
	await click(TOP + "Five")
	check("view.clock.five", deck.rate, 5.0)
	check("view.focus.warp_ring", _rate_ring("Five"), true)
	check("view.focus.idle_ring", _rate_ring("Pause"), true)
	await press(KEY_SPACE)
	check("view.clock.bare_space", deck.rate, 0.0)
	await _restore_pad()


func _pointer_shortcuts() -> void:
	# Explicit keyboard selection still activates the focused button. A
	# click must leave the advertised pilot shortcuts available instead.
	await press(KEY_F3)
	await click("Range/Time/Speed25")
	check("view.pointer.warp", deck.rate, 25.0)
	await press(KEY_SPACE)
	check("view.pointer.pause", deck.rate, 0.0)
	await _restore_pad()
	await click("Range/Power/Guide")
	check("view.pointer.pilot", app.session.line.control_owner(), "ascent")
	await press(KEY_SPACE)
	check("view.pointer.guided", [app.session.line.control_owner(), deck.rate], ["ascent", 0.0])
	await _restore_pad()
	await press(KEY_F3)
	await press(KEY_M)
	await click("Range/Chart/OrbitalView/Frame")
	check("view.pointer.track", deck.chart.camera_name(), "Ground track")
	await press(KEY_SPACE)
	check("view.pointer.chart", [deck.chart.camera_name(), deck.rate], ["Ground track", 1.0])
	await click("Range/Chart/OrbitalView/Fit")
	await press(KEY_SPACE)
	check("view.pointer.fit", [deck.chart.camera_name(), deck.rate], ["Ground track", 0.0])
	await press(KEY_C)
	await press(KEY_M)
	await _restore_pad()


# Returning to the sky is a view change. Starting the clock is separate.
func _map_resume() -> void:
	var toggle: Button = app.get_node(TOP + "Map")
	var play: Button = app.get_node(TOP + "Play")
	var frame: Button = deck.chart.get_node("OrbitalView/Frame")
	var before: Dictionary = app.session.snapshot()
	check("view.resume.play_help", "1×" in play.accessibility_description and "Space" in play.accessibility_description
		and "Esc" in play.accessibility_description, true)
	check("view.resume.map_help", "map" in toggle.accessibility_description and
		"clock" in toggle.accessibility_description, true)
	await press(KEY_M)
	check("view.resume.flight_help", "flight" in toggle.accessibility_description and
		"clock" in toggle.accessibility_description and toggle.tooltip_text == toggle.accessibility_description, true)
	check("view.resume.ground_help", "Ground track" in frame.accessibility_description and
		"pin" in frame.accessibility_description and "zoom" in frame.accessibility_description, true)
	await press(KEY_C)
	check("view.resume.inertial_help", deck.chart.tracking and "Inertial" in frame.accessibility_description, true)
	await press(KEY_M)
	check("view.resume.keys", [deck.sky.is_visible_in_tree(), deck.rate, app.session.snapshot() == before], [true, 0.0, true])
	play.grab_focus()
	await press(KEY_ENTER)
	check("view.resume.clock", [deck.rate, app.session.line.active().state.stage], [1.0, 0])
	await press(KEY_ESCAPE)
	await press(KEY_SPACE)
	check("view.resume.space", [deck.rate, root.gui_get_focus_owner() == null], [0.0, true])
	before = app.session.snapshot()
	await click(TOP + "Map")
	check("view.resume.keep_track", frame.is_visible_in_tree() and deck.chart.tracking, true)
	await click("Range/Chart/OrbitalView/Frame")
	await click(TOP + "Map")
	check("view.resume.pointer", [deck.sky.is_visible_in_tree(), deck.chart.tracking, deck.rate,
		app.session.snapshot() == before], [true, false, 0.0, true])
	await click(TOP + "Play")
	check("view.resume.play", [deck.rate, app.session.line.active().state.stage], [1.0, 0])
	await click(TOP + "Pause")
	await _restore_pad()


func _gamepad(index: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = index
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _focus_exit() -> void:
	var camera: Button = app.get_node(TOP + "Camera")
	var label: Label = app.get_node(OUT + "Status")
	await _gamepad(JOY_BUTTON_DPAD_DOWN)
	check("view.focus.pad_entry", root.gui_get_focus_owner() == app.get_node(TOP + "Pause"), true)
	check("view.focus.active_ring", _rate_ring("Pause"), true)
	check("view.focus.inactive_ring", _rate_ring("Five"), true)
	await _gamepad(JOY_BUTTON_B)
	await press(KEY_F3)
	await _gamepad(JOY_BUTTON_DPAD_RIGHT)
	check("view.focus.desk_entry", root.gui_get_focus_owner() == deck.get_node("Time/Speed0"), true)
	await _gamepad(JOY_BUTTON_B)
	await press(KEY_F3)
	check("view.focus.entry_held", [app.session.line.active().state.stage, deck.rate], [0, 0.0])
	camera.grab_focus()
	await _gamepad(JOY_BUTTON_A)
	check("view.focus.gamepad", [deck.sky.camera_name(), deck.rate], ["Broadside", 0.0])
	await _gamepad(JOY_BUTTON_B)
	check("view.focus.gamepad_back", root.gui_get_focus_owner() == null, true)
	await press(KEY_C)
	await press(KEY_C)
	app.get_node(OUT + "Guide").grab_focus()
	await process_frame
	check("view.focus.escape_hint", "Esc" in label.text and not "Enter" in label.text, true)
	await press(KEY_Z)
	check("view.focus.full", app.session.line.active().state.controls.throttle, 1.0)
	await press(KEY_ESCAPE)
	check("view.focus.bare", root.gui_get_focus_owner() == null, true)
	check("view.focus.ready", "Enter" in label.text and not "Z" in label.text, true)
	await press(KEY_ENTER)
	check("view.focus.stage", app.session.line.active().state.stage, 1)
	check("view.focus.manual", [app.session.line.control_owner(), deck.rate], ["manual", 0.0])
	await _restore_pad()


# A keyboard adjustment ends on the slider. Only a subsequent free
# Enter can command a stage. Space remains the time control.
func _sliders() -> void:
	await press(KEY_F3)
	var throttle: HSlider = deck.get_node("Power/Throttle")
	deck.get_node("Power/Guide").grab_focus()
	await press(KEY_TAB)
	check("view.slider.tab", root.gui_get_focus_owner() == throttle, true)
	await press(KEY_RIGHT)
	check("view.slider.power", [throttle.value, app.session.line.active().state.controls.throttle], [0.001, throttle.value])
	var before: Dictionary = app.session.snapshot()
	await press(KEY_ENTER)
	check("view.slider.enter", [app.session.snapshot() == before, deck.rate, app.session.line.active().state.stage], [true, 0.0, 0])
	check("view.slider.done", root.gui_get_focus_owner() == null, true)
	await _restore_pad()
	for axis in ["Pitch", "Roll", "Yaw"]:
		var slider: HSlider = deck.get_node("Time/" + axis)
		var tag: String = "view.slider." + axis.to_lower()
		slider.grab_focus()
		await press(KEY_LEFT)
		check(tag + ".trim", [slider.value < 0.0, app.session.line.active().state.controls[axis.to_lower()]], [true, slider.value])
		before = app.session.snapshot()
		await press(KEY_ENTER)
		check(tag + ".enter", [app.session.snapshot() == before, deck.rate, app.session.line.active().state.stage], [true, 0.0, 0])
		check(tag + ".done", root.gui_get_focus_owner() == null, true)
		await _restore_pad()
	var point := throttle.get_global_rect().get_center()
	await _mouse(point, true)
	await _move(point + Vector2(24, 0), Vector2(24, 0))
	await _mouse(point + Vector2(24, 0), false)
	check("view.slider.drag", app.session.line.active().state.controls.throttle > 0.5, true)
	check("view.slider.pointer", root.gui_get_focus_owner() == throttle, true)
	await press(KEY_ESCAPE)
	check("view.slider.escape", root.gui_get_focus_owner() == null, true)
	throttle.grab_focus()
	await _gamepad(JOY_BUTTON_B)
	check("view.slider.back", root.gui_get_focus_owner() == null, true)
	throttle.grab_focus()
	await press(KEY_KP_ENTER)
	check("view.slider.keypad", [root.gui_get_focus_owner() == null, app.session.line.active().state.stage], [true, 0])
	throttle.grab_focus()
	await _gamepad(JOY_BUTTON_A)
	check("view.slider.pad", [root.gui_get_focus_owner() == null, app.session.line.active().state.stage], [true, 0])
	await press(KEY_ENTER)
	check("view.slider.bare", [app.session.line.active().state.stage, deck.rate], [1, 0.0])
	await _restore_pad()
	throttle.grab_focus()
	await press(KEY_SPACE)
	check("view.slider.clock", deck.rate, 1.0)
	await press(KEY_SPACE)
	check("view.slider.pause", deck.rate, 0.0)
	await _restore_pad()
	await press(KEY_F3)


func _chord(code: Key, modifier: StringName, down := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.set(modifier, true)
	if down:
		event.pressed = true
		root.push_input(event, true)
		await process_frame
	event.pressed = false
	root.push_input(event, true)
	await process_frame


func _chords() -> void:
	# A chord delivered by the window manager must not also command a
	# stage, throttle or time change. Existing axis releases must pass.
	var before: Dictionary = app.session.snapshot()
	await _chord(KEY_ENTER, &"ctrl_pressed")
	check("view.chord.stage", [app.session.snapshot() == before, deck.rate, app.session.line.active().state.stage], [true, 0.0, 0])
	await _restore_pad()
	await _chord(KEY_Z, &"ctrl_pressed")
	check("view.chord.full", app.session.line.active().state.controls.throttle, 0.0)
	await press(KEY_Z)
	await _chord(KEY_X, &"alt_pressed")
	check("view.chord.cut", app.session.line.active().state.controls.throttle, 1.0)
	await press(KEY_X)
	await _key(KEY_W, true)
	check("view.chord.held", app.session.line.active().state.controls.pitch, 1.0)
	await _chord(KEY_W, &"ctrl_pressed", false)
	check("view.chord.released", app.session.line.active().state.controls.pitch, 0.0)
	app.get_node(OUT + "Stage").grab_focus()
	await _chord(KEY_SPACE, &"meta_pressed")
	check("view.chord.focus", [app.session.line.active().state.stage, deck.rate], [0, 0.0])
	await press(KEY_ESCAPE)
	await _restore_pad()
	await press(KEY_F3)
	await _chord(KEY_ENTER, &"shift_pressed")
	check("view.chord.desk", [app.session.line.active().state.stage, deck.rate], [0, 0.0])
	await _restore_pad()
	deck.get_node("Time/Speed5").grab_focus()
	await _chord(KEY_KP_ENTER, &"alt_pressed")
	check("view.chord.speed", deck.rate, 0.0)
	await press(KEY_ESCAPE)
	await _restore_pad()
	await press(KEY_F3)


func _takeover_hint(path: String, owner := "") -> bool:
	var button: Button = app.get_node(path)
	if not button.is_visible_in_tree() or button.disabled:
		return false
	var stage := path == OUT + "Stage"
	var required := ["throttle", "X", "Lit solid motors keep burning"]
	if stage:
		required = ["Enter", "Light Kite", "#4", "Release Fallow 160", "#5"]
		if "Space" not in button.accessibility_description or "Esc" not in button.accessibility_description:
			return false
	elif path == OUT + "Full":
		required = ["throttle", "Z", "full"]
	if not owner.is_empty():
		required.append("If accepted")
		required.append("cancels ascent guidance" if owner == "ascent" else "stops the scheduled maneuver")
		if stage:
			required.append("Lit solid motors keep burning")
	for detail in [button.get_tooltip(), button.accessibility_description]:
		var words: String = detail.to_lower()
		if ("cuts throttle" in words) != (stage and not owner.is_empty()):
			return false
		if owner != "ascent" and "ascent guidance" in words:
			return false
		if owner != "burn" and ("maneuver" in words or "schedule" in words):
			return false
		for term in required:
			if term.to_lower() not in words:
				return false
	return true


func _takeover_label(source: Button) -> Label:
	var tip: PopupPanel
	for child in source.get_children():
		if child is PopupPanel and child.visible and child.theme_type_variation == &"TooltipPanel":
			if tip:
				return null
			tip = child
	return tip.get_child(0) as Label if tip and tip.get_child_count() == 1 else null


func _show_takeover_tip(source: Button) -> void:
	await _hover_map(source.get_global_rect().get_center())
	await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5))).timeout
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# Measure the popup Godot opens for the player. Its label lives in a
# separate viewport. Stage also has a keyboard suffix only in speech.
func _takeover_box(path: String, copy: String) -> Array:
	var source: Button = app.get_node(path)
	var caption := _takeover_label(source)
	var tip := caption.get_parent() as PopupPanel if caption else null
	var shown := tip != null and tip.is_embedded() and root.gui_get_hovered_control() == source
	var box := Rect2(tip.position, tip.size) if tip else Rect2()
	var readable := caption != null and caption.is_visible_in_tree() and caption.text == copy \
		and caption.get_line_count() > 0 and caption.get_line_count() == caption.get_visible_line_count() \
		and caption.lines_skipped == 0 and caption.visible_ratio == 1.0 and caption.size.x >= caption.get_combined_minimum_size().x \
		and Rect2(Vector2.ZERO, box.size).encloses(caption.get_global_rect())
	var face := tip.get_theme_stylebox("panel") as StyleBoxFlat if tip else null
	var opaque := face != null and face.draw_center and face.bg_color.a == 1.0
	var inside := box.has_area() and root.get_visible_rect().encloses(box) and not box.intersects(source.get_global_rect())
	var clear: bool
	if path == OUT + "Stage":
		var rail: Control = app.get_node(OUT + "Rail")
		var dial: Control = app.get_node(OUT + "Dial")
		clear = rail.is_visible_in_tree() and dial.is_visible_in_tree() \
			and box.position.x >= rail.get_global_rect().end.x and box.end.x <= dial.get_global_rect().position.x
	else:
		var cue: Label = app.get_node(TOP + "Propulsion")
		clear = cue.is_visible_in_tree() and box.position.y >= cue.get_global_rect().end.y
	return [shown, readable, opaque, inside, clear]


func _takeover_popup(path: String, already_open := false) -> Array:
	var source: Button = app.get_node(path)
	var copy := source.get_tooltip(source.size / 2)
	var focus := root.gui_get_focus_owner()
	if not already_open:
		await _show_takeover_tip(source)
	var geometry := _takeover_box(path, copy)
	var caption := _takeover_label(source)
	var tip := caption.get_parent() as PopupPanel if caption else null
	await _hover_map(Vector2(455, 20))
	var kept_focus := root.gui_get_focus_owner() == focus
	# Godot queues the old tip for deletion. With no intervening physics
	# tick, process_frame can resume before the idle deletion flush.
	if is_instance_valid(tip) and tip.visible and tip.is_queued_for_deletion():
		await RenderingServer.frame_pre_draw
		kept_focus = kept_focus and root.gui_get_focus_owner() == focus
	var dismissed := not is_instance_valid(tip) or not tip.visible
	return geometry + [dismissed, kept_focus]


func _crowded_stage() -> void:
	const SUMMARY := "Stage 00   ·   Light 103 motors   ·   Enter"
	const WARNING := "\nIf accepted, this cancels ascent guidance and cuts throttle.\nLit solid motors keep burning."
	const KEYS := " When focused, Space also stages. Esc clears focus."
	var library = app.session.library
	var empty: bool = library.blank("vertical")
	var plan = library.bench
	# Two radial rings around different tanks, plus one main engine.
	var built: bool = empty and plan.place("pod") and plan.place("harbor_short", 1) \
		and plan.place("anchorage_short", 2) and plan.place("consort", 3) \
		and plan.place("spur", 2, "starboard", {"mate":"port", "symmetry":"radial", "count":60, "stage":0}) \
		and plan.place("spur", 3, "starboard", {"mate":"port", "symmetry":"radial", "count":42, "stage":0})
	var flight = app.session.line
	var previous = flight.active()
	if built:
		app._launch(plan.snapshot())
	await process_frame
	await process_frame
	var ship = flight.active()
	var stage: Button = app.get_node(OUT + "Stage")
	var rail: Control = app.get_node(OUT + "Rail")
	check("view.group_tip.launch", built and ship != previous and ship != null and ship.state.parts.size() == 106
		and stage.is_visible_in_tree() and not stage.disabled and flight.control_owner() == "manual", true)
	if not ship or ship == previous:
		return
	var parts := PackedStringArray(["Light Consort  #4"])
	for id in range(5, 107):
		parts.append("Light Spur  #%d" % id)
	var actions := "Stage 00   ·   " + ", ".join(parts)
	var full := actions + "   ·   Enter"
	var before := var_to_bytes([app.session.snapshot(), ship.state])
	var initial: Label
	stage.grab_focus()
	if DisplayServer.get_name() != "headless":
		await _show_takeover_tip(stage)
		initial = _takeover_label(stage)
		check("view.group_tip.manual_popup", _takeover_box(OUT + "Stage", SUMMARY), [true, true, true, true, true])
	check("view.group_tip.manual", [stage.get_tooltip() == full, stage.accessibility_description == full + "." + KEYS,
		before == var_to_bytes([app.session.snapshot(), ship.state])], [true, true, true])
	# Engage at tick zero without moving the pointer or starting the clock.
	var guided: bool = flight.guide(150000.0)
	deck.refresh()
	before = var_to_bytes([app.session.snapshot(), ship.state])
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check("view.group_tip.warning_popup", [is_instance_valid(initial) and is_same(initial, _takeover_label(stage)),
			_takeover_box(OUT + "Stage", SUMMARY + WARNING)], [true, [true, true, true, true, true]])
	check("view.group_tip.details", [rail.get_tooltip() == actions, rail.accessibility_description == actions,
		stage.get_tooltip() == full + WARNING, stage.accessibility_description == full + WARNING + KEYS],
		[true, true, true, true])
	check("view.group_tip.paused", [guided, flight.control_owner(), deck.rate, flight.clock_s, ship.state.tick,
		ship.state.stage, stage.has_focus(), before == var_to_bytes([app.session.snapshot(), ship.state])],
		[true, "ascent", 0.0, 0.0, 0, 0, true, true])
	var events: int = flight.current().events.size()
	if stage.has_focus() and not stage.disabled:
		await press(KEY_ENTER)
	var lit: Array = ship.state.parts.filter(func(p): return p.lit).map(func(p): return p.id)
	lit.sort()
	check("view.group_tip.enter", [flight.current().events.slice(events).map(func(e): return e.kind),
		flight.active() == ship, flight.control_owner(), ship.state.stage, lit == range(4, 107), flight.clock_s, deck.rate],
		[["Manual control", "Stage 0"], true, "manual", -1, true, 0.0, 0.0])


# Return control without moving the pointer. The warning and its
# wrapping should go away in the open Full tooltip.
func _manual_hint(line) -> void:
	var full: Button = app.get_node(OUT + "Full")
	var reached := await _flight_epoch(1.0)
	var focus := root.gui_get_focus_owner()
	await _show_takeover_tip(full)
	var guided := _takeover_label(full)
	var warned := guided != null and guided.text == full.get_tooltip() and _takeover_hint(OUT + "Full", "ascent")
	var accepted: bool = deck.command("manual", 0.0)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var held := _takeover_label(full)
	var same := held != null and is_same(held, guided) and held.text == full.get_tooltip() and _takeover_hint(OUT + "Full")
	var original := held.get_instance_id() if held else 0
	var size: Vector2i = held.get_parent().size if held else Vector2i.ZERO
	check("view.takeover.shorten", [reached, warned, accepted, same, root.gui_get_hovered_control() == full,
		line.control_owner(), deck.rate, line.clock_s, line.active().state.tick], [true, true, true, true, true, "manual", 0.0, 1.0, 120])
	await _hover_map(Vector2(455, 20))
	await _show_takeover_tip(full)
	var fresh := _takeover_label(full)
	check("view.takeover.natural", fresh != null and fresh.get_instance_id() != original and fresh.text == full.get_tooltip()
		and size.x > 0 and size == fresh.get_parent().size and root.gui_get_focus_owner() == focus, true)
	await _hover_map(Vector2(455, 20))


func _full_takeover(line) -> void:
	# The command is deliberate even though the pilot is already at full power.
	# The Guide and Pause clicks can straddle a different number of frames.
	# Compare both control handoffs at the same simulation tick.
	var reached := await _flight_epoch(1.0)
	var ship = line.active()
	var s: Dictionary = ship.state
	check("view.takeover.ready", [reached, line.clock_s, s.tick, line.control_owner(), deck.rate,
		s.stage, s.controls.throttle, s.thrust_n > 0.0], [true, 1.0, 120, "ascent", 0.0, 1, 1.0, true])
	var before := [line.clock_s, s.tick, s.stage, s.fuel_kg, line.pieces().size()]
	check("view.takeover.stage", _takeover_hint(OUT + "Stage", "ascent"), true)
	if DisplayServer.get_name() != "headless":
		check("view.takeover.geometry", await _takeover_popup(OUT + "Stage"),
			[true, true, true, true, true, true, true])
	check("view.takeover.cut", _takeover_hint(OUT + "Cut", "ascent"), true)
	var full: Button = app.get_node(OUT + "Full")
	full.grab_focus()
	check("view.takeover.full", _takeover_hint(OUT + "Full", "ascent"), true)
	var commands := []
	var observe := func(key, value): commands.append([key, value])
	deck.get_node("Power").request.connect(observe)
	# A bare Enter would stage if focus failed.
	if full.has_focus() and not full.disabled:
		await press(KEY_ENTER)
	deck.get_node("Power").request.disconnect(observe)
	s = ship.state
	check("view.takeover.enter", [commands, line.control_owner(), line.active() == ship, deck.rate, s.controls.throttle,
		[line.clock_s, s.tick, s.stage, s.fuel_kg, line.pieces().size()]], [[["throttle", 1.0]], "manual", true, 0.0, 1.0, before])
	check("view.takeover.reset", [_takeover_hint(OUT + "Stage"), _takeover_hint(OUT + "Full"),
		_takeover_hint(OUT + "Cut")], [true, true, true])
	await press(KEY_ESCAPE)


func _paused_ascent():
	await _restore_pad()
	await click(OUT + "Guide")
	await click(TOP + "Pause")
	return app.session.line


# Test each shortcut on its own flight. A takeover on one axis
# must not change the initial pilot of the next case.
func _guided_chords() -> void:
	var line = await _paused_ascent()
	var before: Dictionary = app.session.snapshot()
	check("view.chord.start", [line.control_owner(), deck.rate], ["ascent", 0.0])
	await _chord(KEY_W, &"ctrl_pressed")
	check("view.chord.pitch", [line.control_owner(), deck._held.is_empty()], ["ascent", true])
	check("view.chord.pitch_same", [app.session.snapshot() == before, deck.rate], [true, 0.0])
	await _full_takeover(line)

	line = await _paused_ascent()
	before = app.session.snapshot()
	check("view.chord.start_roll", [line.control_owner(), deck.rate], ["ascent", 0.0])
	await press(KEY_M)
	await _chord(KEY_A, &"alt_pressed")
	check("view.chord.roll", [line.control_owner(), deck.chart.visible], ["ascent", true])
	await press(KEY_M)
	check("view.chord.roll_same", [app.session.snapshot() == before, deck.rate], [true, 0.0])

	line = await _paused_ascent()
	before = app.session.snapshot()
	check("view.chord.start_yaw", [line.control_owner(), deck.rate], ["ascent", 0.0])
	await press(KEY_F3)
	await _chord(KEY_E, &"meta_pressed")
	check("view.chord.yaw", [line.control_owner(), hud.visible], ["ascent", false])
	await press(KEY_F3)
	check("view.chord.observe", [app.session.snapshot() == before, deck.rate], [true, 0.0])
	if DisplayServer.get_name() != "headless":
		await _manual_hint(line)

	line = await _paused_ascent()
	check("view.chord.start_manual", [line.control_owner(), deck.rate], ["ascent", 0.0])
	await _key(KEY_W, true)
	check("view.chord.manual", [line.control_owner(), line.active().state.controls.pitch], ["manual", 1.0])
	await press(KEY_F3)
	var target: LineEdit = deck.get_node("Power/Target")
	for down in [true, false]:
		await _mouse(target.get_global_rect().get_center(), down)
	check("view.chord.editing", target.has_focus() and target.editable and not target.text.is_empty(), true)
	await _chord(KEY_W, &"alt_pressed", false)
	check("view.chord.neutral", [line.active().state.controls.pitch, deck._held.is_empty()], [0.0, true])
	target.deselect()
	await _chord(KEY_A, &"ctrl_pressed")
	check("view.chord.select", [target.has_focus(), target.get_selected_text()], [true, target.text])
	check("view.chord.field", [line.active().state.controls.roll, deck._held.is_empty()], [0.0, true])
	await press(KEY_ESCAPE)
	await press(KEY_F3)
	await _restore_pad()
	check("view.chord.return", hud.visible and deck.sky.is_visible_in_tree() and not deck.chart.visible and not target.has_focus(), true)


func _power_shortcut(id: String, code: Key, modifier: StringName, panel: bool, overhead: bool) -> void:
	var line = await _paused_ascent()
	if panel:
		await press(KEY_F3)
	if overhead:
		await press(KEY_M)
	var before: Dictionary = app.session.snapshot()
	var controls: Dictionary = line.active().state.controls.duplicate(true)
	check(id + ".ready", [line.control_owner(), hud.visible, deck.chart.visible, deck.rate], ["ascent", not panel, overhead, 0.0])
	await _chord(code, modifier)
	check(id + ".same", [line.control_owner(), app.session.snapshot() == before, deck.rate], ["ascent", true, 0.0])
	check(id + ".controls", line.active().state.controls == controls, true)
	# The corresponding bare key remains live even with the map open.
	# A transfer of ownership can change thrust and trim on its own.
	var field: String = {KEY_G: "gear", KEY_F: "flap", KEY_B: "brake", KEY_P: "parachute"}[code]
	var previous = line.active().state.controls[field]
	var expected = not previous if code == KEY_P else (0.0 if previous else 1.0)
	await press(code)
	check(id + ".switch", line.active().state.controls[field], expected)
	check(id + ".bare", [line.control_owner(), line.active().state.controls != controls, deck.rate], ["manual", true, 0.0])
	if overhead:
		await press(KEY_M)
	if panel:
		await press(KEY_F3)


func _vehicle_chords() -> void:
	await _power_shortcut("view.shortcut.chute", KEY_P, &"ctrl_pressed", false, true)
	await _power_shortcut("view.shortcut.gear", KEY_G, &"alt_pressed", true, true)
	await _power_shortcut("view.shortcut.flap", KEY_F, &"meta_pressed", true, false)
	await _power_shortcut("view.shortcut.brake", KEY_B, &"ctrl_pressed", false, false)
	await _restore_pad()
	await press(KEY_P)
	var line = app.session.line
	check("view.shortcut.deployed", line.active().state.controls.parachute, true)
	var before: Dictionary = app.session.snapshot()
	await _chord(KEY_P, &"ctrl_pressed")
	check("view.shortcut.keep", app.session.snapshot() == before, true)
	await _restore_pad()
	line = app.session.line
	await press(KEY_P)
	check("view.shortcut.ready_cut", line.active().state.controls.parachute, true)
	await press(KEY_P)
	check("view.shortcut.cut", line.active().state.controls.parachute, false)
	await _restore_pad()
	await _chord(KEY_F3, &"meta_pressed")
	check("view.shortcut.layout", hud.visible, true)
	if not hud.visible:
		await press(KEY_F3)
	await _chord(KEY_M, &"alt_pressed")
	check("view.shortcut.camera", deck.sky.is_visible_in_tree(), true)
	if deck.chart.visible:
		await press(KEY_M)
	# Dispatch both edges before physics can advance. Opening a page
	# cancels the active interval and releases any held steering.
	var pages := {KEY_N: "Planner", KEY_L: "Descent", KEY_R: "Aircraft",
		KEY_H: "Departure", KEY_T: "Pointing", KEY_I: "Oriel"}
	for key in pages:
		await _key(KEY_W, true)
		deck.advance(2.0)
		var goal: float = deck._goal
		var event := InputEventKey.new()
		event.keycode = key
		event.ctrl_pressed = true
		event.pressed = true
		root.push_input(event, true)
		event.pressed = false
		root.push_input(event, true)
		check("view.shortcut.page." + OS.get_keycode_string(key), [deck.pages.current == null, deck.busy(),
			deck._goal == goal, app.session.line.active().state.controls.pitch], [true, true, true, 1.0])
		deck.set_speed(0.0)
		if deck.pages.current:
			await press(KEY_ESCAPE)
		await _key(KEY_W, false)
		if key == KEY_I:
			await _chord(KEY_I, &"meta_pressed")
			check("view.shortcut.meta_survey", deck.pages.current == null, true)
			if deck.pages.current:
				await press(KEY_ESCAPE)
		await press(key)
		check("view.shortcut.open." + pages[key], deck.pages.current != null and deck.pages.current.name == pages[key], true)
		await press(KEY_ESCAPE)
		check("view.shortcut.close." + pages[key], deck.pages.current == null and hud.visible, true)
	await _restore_pad()


func _panel_stage_keys() -> void:
	await press(KEY_F3)
	var stage: Button = deck.get_node("Power/Stage")
	var normal := stage.get_theme_stylebox("normal")
	var initial: Dictionary = app.session.snapshot()
	var plain := stage.text
	var tip := stage.tooltip_text
	var spoken := stage.accessibility_description
	var points := stage.get_theme_font_size("font_size")
	var rect := stage.get_global_rect()
	deck.get_node("Power/Cut").grab_focus()
	await press(KEY_TAB)
	check("view.stage_panel.tab", root.gui_get_focus_owner() == stage, true)
	check("view.stage_panel.ring", _button_ring(stage), true)
	await _stage_edge(stage, "pad")
	check("view.stage_panel.hint", stage.text, "Stage 0   ·   Enter or Space")
	check("view.stage_panel.describe", "Space" in stage.accessibility_description and "Esc" in stage.accessibility_description, true)
	var face := stage.get_theme_font("font")
	var px := stage.get_theme_font_size("font_size")
	var bounds := face.get_string_size(stage.text, HORIZONTAL_ALIGNMENT_CENTER, -1, px)
	check("view.stage_panel.fit", stage.get_global_rect() == rect and bounds.x <= rect.size.x - 8 and bounds.y <= rect.size.y - 4, true)
	check("view.stage_panel.peek", [stage.tooltip_text, app.session.snapshot() == initial], [tip, true])
	await capture("flight_view_panel")
	await press(KEY_F3)
	check("view.stage_panel.leave", [stage.text, stage.accessibility_description, stage.get_theme_font_size("font_size")], [plain, spoken, points])
	check("view.stage_panel.face", stage.get_theme_stylebox("normal") == normal, true)
	await press(KEY_F3)
	stage.grab_focus()
	await process_frame
	await press(KEY_Z)
	check("view.stage_panel.refresh", stage.text, "Stage 0   ·   Enter or Space")
	await press(KEY_SPACE)
	var line = app.session.line
	check("view.stage_panel.once", [line.active().state.stage, line.clock_s, deck.rate], [1, 0.0, 0.0])
	check("view.stage_panel.next", stage.text, "Stage 1   ·   Enter or Space")
	await _gamepad(JOY_BUTTON_B)
	check("view.stage_panel.clear", [root.gui_get_focus_owner() == null, stage.text], [true, "Stage 1     ↵"])
	check("view.stage_panel.restored", [stage.tooltip_text, stage.accessibility_description, stage.get_theme_font_size("font_size")], [tip, spoken, points])
	stage.grab_focus()
	await process_frame
	check("view.stage_panel.rearm", [stage.has_focus(), stage.text], [true, "Stage 1   ·   Enter or Space"])
	await press(KEY_ENTER)
	check("view.stage_panel.spent", [stage.disabled, stage.text, line.active().state.stage, line.clock_s], [true, "Staging complete", -1, 0.0])
	check("view.stage_panel.end", [stage.get_global_rect(), stage.accessibility_description, stage.get_theme_font_size("font_size")], [rect, spoken, points])
	await press(KEY_F3)
	await _restore_pad()


# A stage number is a player setting. Keep the command, the group
# and the forecast cue readable when it no longer fits in the gutter.
func _long_stage() -> void:
	const ORDER := 123456789012
	var bench = app.session.library.bench
	check("view.long.engine", bench.edit(4, {"stage": ORDER}), true)
	check("view.long.collar", bench.edit(5, {"stage": ORDER}), true)
	app._launch(bench.snapshot())
	await process_frame
	await process_frame
	var line = app.session.line
	var stage: Button = app.get_node(OUT + "Stage")
	var rail = app.get_node(OUT + "Rail")
	check("view.long.regular", [stage.text, line.active().state.stage], ["Stage 00", 0])
	await press(KEY_Z)
	await press(KEY_ENTER)
	check("view.long.group", [line.active().state.stage, line.current().bodies.size()], [ORDER, 1])
	var before: Dictionary = app.session.snapshot()
	check("view.long.visible", rail.is_visible_in_tree(), true)
	check("view.long.strip", str(ORDER) in rail.tooltip_text and "Kite" in rail.tooltip_text and "Fallow" in rail.tooltip_text, true)
	check("view.long.row", rail.size.y >= 16 + 2 * 25 + 20 and rail.get_rect().end.y < stage.position.y, true)
	check("view.long.command", str(ORDER) in stage.text and _stage_keys_fit(stage), true)
	stage.grab_focus()
	await process_frame
	check("view.long.keys", str(ORDER) in stage.text and "Space" in stage.text and _stage_keys_fit(stage), true)
	await capture("flight_view_group")
	await press(KEY_ESCAPE)
	await press(KEY_M)
	var cue: Label = app.get_node(TOP + "Propulsion")
	check("view.long.active", cue.is_visible_in_tree(), true)
	check("view.long.cue", cue.text, "Throttle 100%%   ·   Next %d   Ignite + release" % ORDER)
	check("view.long.map", _cue_fits(cue) and cue.get_global_rect().end.x <= 1280 and cue.get_global_rect().position.x >= 818, true)
	await press(KEY_M)
	await press(KEY_F3)
	var detail: Button = deck.get_node("Power/Stage")
	detail.grab_focus()
	await process_frame
	check("view.long.selected", detail.has_focus() and str(ORDER) in detail.text and "Space" in detail.text, true)
	check("view.long.panel", _detail_stage_fits(detail), true)
	await press(KEY_ESCAPE)
	check("view.long.blur", str(ORDER) in detail.text and not "Space" in detail.text and _detail_stage_fits(detail), true)
	check("view.long.paused", [app.session.snapshot() == before, deck.rate, line.clock_s], [true, 0.0, 0.0])
	await press(KEY_ENTER)
	check("view.long.fire", [line.active().state.stage, line.current().bodies.size(), line.clock_s], [-1, 2, 0.0])
	await press(KEY_F3)
	await _restore_pad()


func _detail_stage_fits(stage: Button) -> bool:
	var face := stage.get_theme_font("font")
	var px := stage.get_theme_font_size("font_size")
	var bounds := face.get_multiline_string_size(stage.text, HORIZONTAL_ALIGNMENT_CENTER, -1, px)
	return stage.get_rect() == Rect2(14, 300, 209, 43) and bounds.x <= 201 and bounds.y <= 39


func _stage_keys_fit(stage: Button) -> bool:
	var face := stage.get_theme_font("font")
	var size_px := stage.get_theme_font_size("font_size")
	var bounds := face.get_multiline_string_size(stage.text, HORIZONTAL_ALIGNMENT_CENTER, -1, size_px)
	return stage.get_rect() == Rect2(10, 692, 166, 48) and bounds.x <= 158 and bounds.y <= 44


func _stage_keys() -> void:
	var stage: Button = app.get_node(OUT + "Stage")
	var line = app.session.line
	var initial: Dictionary = app.session.snapshot()
	stage.grab_focus()
	await process_frame
	check("view.stage_keys.ring", _button_ring(stage), true)
	check("view.stage_keys.flight", _button_ring(app.get_node(TOP + "Camera")), true)
	check("view.stage_keys.guide", _button_ring(app.get_node(OUT + "Guide")), true)
	check("view.stage_keys.title", stage.text, "Stage 00\nEnter or Space")
	check("view.stage_keys.fit", _stage_keys_fit(stage), true)
	check("view.stage_keys.access", "Space" in stage.accessibility_description and "Towline" in stage.accessibility_description, true)
	await capture("flight_view_keys")
	await press(KEY_ESCAPE)
	check("view.stage_keys.clear", stage.text, "Stage 00")
	check("view.stage_keys.observe", app.session.snapshot() == initial, true)
	await press(KEY_Z)
	stage.grab_focus()
	await process_frame
	await press(KEY_SPACE)
	check("view.stage_keys.fire", [line.active().state.stage, line.clock_s, deck.rate], [1, 0.0, 0.0])
	check("view.stage_keys.next", stage.text, "Stage 01\nEnter or Space")
	check("view.stage_keys.follow", _stage_keys_fit(stage), true)
	await _gamepad(JOY_BUTTON_B)
	check("view.stage_keys.exit", [root.gui_get_focus_owner() == null, stage.text], [true, "Stage 01"])
	await _restore_pad()


func _detached() -> void:
	var bench = app.session.library.bench
	check("view.delay", bench.edit(7, {"stage": 9}), true)
	app._launch(bench.snapshot())
	await process_frame
	var line = app.session.line
	check("view.two", line.flights.size(), 2)
	check("view.delay.no_hint", "Enter" in app.get_node(OUT + "Status").text, false)
	check("view.delay.next", app.get_node(OUT + "Stage").text, "Stage 01")
	await click(OUT + "Stage")
	check("view.cut", line.pieces().size(), 2)
	await click(TOP + "Fleet")
	await click("Range/Report/Focus2")
	check("view.detached", [line.focus, line.control_owner()], [1, "detached"])
	check("view.detached.stage", app.get_node(OUT + "Stage").text, "Stage 09")
	check("view.detached.manual", not app.get_node(OUT + "Stage").disabled and not app.get_node(OUT + "Full").disabled, true)
	check("view.detached.pilot", app.get_node(OUT + "Guide").disabled, true)
	if not app.get_node(OUT + "Stage").disabled:
		await click(OUT + "Full")
		await click(OUT + "Stage")
	check("view.detached.throttle", line.active().state.controls.throttle, 1.0)
	check("view.detached.spent", line.active().state.stage, -1)
	check("view.detached.primary", line.pieces()[0].state.controls.throttle, 0.0)
	await _restore_pad()


func _flight_epoch(epoch: float) -> bool:
	var reached: bool = app.session.line.advance_to(epoch)
	deck.refresh()
	await process_frame
	await process_frame
	return reached


func _journey_orbit() -> void:
	var line = app.session.line
	await click(OUT + "Guide")
	check("view.journey.flying", [line.control_owner(), deck.rate], ["ascent", 1.0])
	await click(TOP + "Pause")
	check("view.journey.banked", await _flight_epoch(55.0), true)
	check("view.journey.climbing", line.active().state.vertical_mps > 0.0, true)
	check("view.journey.first", [line.pieces().size(), line.active().state.stage], [1, 1])
	await capture("flight_view_flight")
	check("view.journey.separation", await _flight_epoch(142.0), true)
	check("view.journey.bodies", line.pieces().size(), 2)
	check("view.journey.upper", line.active().state.altitude_m > 60000.0, true)
	check("view.journey.rail", not app.get_node(OUT + "Rail").visible, true)
	check("view.journey.insert", await _flight_epoch(366.0), true)
	var s: Dictionary = line.active().state
	check("view.journey.complete", line.computer().status, "Orbit established")
	check("view.journey.phase", s.phase, "orbit")
	check("view.journey.periapsis", absf(s.periapsis_m - 150000.0) < 100.0, true)
	check("view.journey.apoapsis", absf(s.apoapsis_m - 150000.0) < 100.0, true)
	check("view.journey.cutoff", s.thrust_n, 0.0)
	var before: Dictionary = app.session.snapshot()
	await press(KEY_M)
	await process_frame
	check("view.orbit.live", deck.chart.get_node("OrbitalView").is_visible_in_tree(), true)
	check("view.orbit.inertial", deck.chart.camera_name(), "Inertial")
	check("view.orbit.marker", not deck.chart.markers.is_empty(), true)
	check("view.orbit.unpinned", deck.chart.probe.is_empty(), true)
	check("view.orbit.pilot", app.get_node(TOP + "Phase").text, "Orbit established")
	await capture("flight_view_orbit")
	await press(KEY_C)
	check("view.orbit.track", deck.chart.camera_name(), "Ground track")
	await capture("flight_view_track")
	await press(KEY_C)
	await click("Range/Chart/System")
	check("view.orbit.atlas", not hud.visible and deck.get_node("Atlas").is_visible_in_tree(), true)
	await click("Range/Atlas/Console/Back")
	check("view.orbit.back", hud.visible and deck.chart.is_visible_in_tree(), true)
	await press(KEY_F3)
	check("view.orbit.panel", not hud.visible and deck.get_node("Power").is_visible_in_tree(), true)
	await press(KEY_F3)
	check("view.orbit.resume", hud.visible and deck.chart.camera_name() == "Inertial", true)
	await press(KEY_M)
	check("view.orbit.sky", deck.sky.is_visible_in_tree(), true)
	check("view.orbit.unchanged", before == app.session.snapshot(), true)
	check("view.orbit.paused", deck.rate, 0.0)


func _orders() -> void:
	var line = app.session.line
	var node := {"epoch_s": line.clock_s + 120.0, "forward_mps": 5.0, "outward_mps": 0.0, "normal_mps": 0.0}
	check("view.orders.add", line.burn("add", node), true)
	var draft: Dictionary = line.burns().snapshot()
	check("view.orders.arm", line.burn("arm"), true)
	deck.refresh()
	await process_frame
	await process_frame
	check("view.orders.owner", line.control_owner(), "burn")
	check("view.orders.armed", "Armed" in app.get_node(OUT + "Status").text, true)
	check("view.orders.takeover", app.get_node(OUT + "Guide").text, "Take manual control")
	check("view.orders.exterior_hint", [_takeover_hint(OUT + "Full", "burn"),
		_takeover_hint(OUT + "Cut", "burn")], [true, true])
	var queued: Dictionary = app.session.snapshot()
	await press(KEY_M)
	check("view.orders.map", "Armed" in app.get_node(TOP + "Phase").text, true)
	check("view.orders.map_hint", _takeover_hint(TOP + "Cut", "burn"), true)
	await press(KEY_F3)
	check("view.orders.full", "Armed" in deck.get_node("Burns").text, true)
	await press(KEY_F3)
	await press(KEY_M)
	check("view.orders.unchanged", app.session.snapshot() == queued, true)
	await click(OUT + "Guide")
	check("view.orders.manual", [line.control_owner(), line.burns().active(), deck.rate], ["manual", false, 0.0])
	check("view.orders.exterior_reset", [_takeover_hint(OUT + "Full"), _takeover_hint(OUT + "Cut"),
		line.burns().snapshot() == draft], [true, true, true])
	await press(KEY_M)
	check("view.orders.map_idle", _takeover_hint(TOP + "Cut"), true)
	# Change owner twice without leaving the map or changing throttle.
	var ship = line.active()
	var before := [line.clock_s, ship.state.tick, ship.state.fuel_kg]
	var focus := root.gui_get_focus_owner()
	var cut: Button = app.get_node(TOP + "Cut")
	var initial: Label
	var idle_copy := cut.get_tooltip()
	var idle_visible := false
	if DisplayServer.get_name() != "headless":
		await _show_takeover_tip(cut)
		initial = _takeover_label(cut)
		idle_visible = initial != null and initial.is_visible_in_tree() and initial.text == idle_copy
	var armed: bool = line.burn("arm")
	deck.refresh()
	await process_frame
	await process_frame
	check("view.orders.map_rearm", [armed, line.control_owner(), deck.rate, ship.state.controls.throttle,
		_takeover_hint(TOP + "Cut", "burn")], [true, "burn", 0.0, 0.0, true])
	if DisplayServer.get_name() != "headless":
		# Check the existing popup before any new pointer movement.
		await RenderingServer.frame_post_draw
		var current := _takeover_label(cut)
		check("view.orders.map_refresh", [idle_visible, root.gui_get_hovered_control() == cut,
			current != null and is_same(current, initial) and current.is_visible_in_tree(),
			current != null and current.text != idle_copy and current.text == cut.get_tooltip(),
			root.gui_get_focus_owner() == focus, [line.clock_s, ship.state.tick, ship.state.fuel_kg]],
			[true, true, true, true, true, before])
		check("view.orders.map_geometry", await _takeover_popup(TOP + "Cut", true),
			[true, true, true, true, true, true, true])
	var commands := []
	var observe := func(key, value): commands.append([key, value])
	deck.get_node("Power").request.connect(observe)
	await click(TOP + "Cut")
	deck.get_node("Power").request.disconnect(observe)
	check("view.orders.map_cut", [commands, line.control_owner(), deck.rate, line.active() == ship,
		ship.state.controls.throttle,
		line.burns().snapshot() == draft, [line.clock_s, ship.state.tick, ship.state.fuel_kg]],
		[[["cut", 0.0]], "manual", 0.0, true, 0.0, true, before])
	check("view.orders.map_reset", _takeover_hint(TOP + "Cut"), true)
	await press(KEY_M)


# The standalone header also runs with the transparent navigation theme.
# Read the sky behind the actual tab, away from the letter strokes.
func _assembly_contrast(tab: Button) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var area := tab.get_global_rect()
	var ink := tab.get_theme_color("font_color").srgb_to_linear().get_luminance()
	var minimum := INF
	for y in [area.position.y + 8, area.end.y - 8]:
		for x in range(int(area.position.x + 9), int(area.end.x - 9), 6):
			var bg := frame.get_pixel(x, int(y)).srgb_to_linear().get_luminance()
			minimum = minf(minimum, (maxf(ink, bg) + 0.05) / (minf(ink, bg) + 0.05))
	check("view.runway.tab_pixels", minimum >= 4.5, true)


func _emphasis(button: Button) -> float:
	var face := button.get_theme_stylebox("normal") as StyleBoxFlat
	return face.bg_color.srgb_to_linear().get_luminance()


func _stage_edge(stage: Button, bay: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var area := stage.get_global_rect()
	var minimum := INF
	for x in range(int(area.position.x + 12), int(area.end.x - 12), 9):
		for y in [int(area.position.y), int(area.end.y) - 2]:
			var edge := frame.get_pixel(x, y).srgb_to_linear().get_luminance()
			var face := frame.get_pixel(x, y + (4 if y < area.get_center().y else -4)).srgb_to_linear().get_luminance()
			minimum = minf(minimum, (maxf(edge, face) + 0.05) / (minf(edge, face) + 0.05))
	check("view.stage_panel.edge." + bay, minimum >= 3.0, true)


func _runway() -> void:
	await click("Nav/Workshop")
	check("view.runway.build", app.page, "Workshop")
	await click("AssemblyFloor/Toolbar/Horizontal")
	await click("AssemblyFloor/Toolbar/Fly")
	check("view.runway.launch", app.session.line.active().state.bay, "horizontal")
	check("view.runway.live", app.get_node(OUT + "Runway").is_visible_in_tree(), true)
	check("view.runway.departure", app.get_node(OUT + "Departure").is_visible_in_tree(), false)
	check("view.runway.no_hint", "Enter" in app.get_node(OUT + "Status").text, false)
	check("view.runway.paused", deck.rate, 0.0)
	var shortcut: Button = app.get_node(OUT + "Guide")
	var runway: Button = app.get_node(OUT + "Runway")
	var tab: Button = app.get_node("Nav/Workshop")
	var before: Dictionary = app.session.snapshot()
	check("view.runway.primary", _emphasis(runway) > _emphasis(shortcut), true)
	check("view.runway.orbit", not shortcut.disabled and "1×" in shortcut.text, true)
	check("view.runway.rings", _button_ring(runway) and _button_ring(shortcut), true)
	await _hover_map(Vector2(600, 410))
	await _assembly_contrast(tab)
	await capture("flight_view_runway")
	await _hover_map(tab.get_global_rect().get_center())
	check("view.runway.target", root.gui_get_hovered_control() == tab, true)
	await press(KEY_F3)
	check("view.runway.layout", tab.get_rect() == hud._tab_rect, true)
	var stage: Button = deck.get_node("Power/Stage")
	deck.get_node("Power/Cut").grab_focus()
	await press(KEY_TAB)
	check("view.runway.stage_ring", stage.has_focus() and _button_ring(stage), true)
	await _stage_edge(stage, "runway")
	await press(KEY_ESCAPE)
	check("view.runway.stage_leave", [stage.has_focus(), app.session.snapshot() == before], [false, true])
	await press(KEY_F3)
	check("view.runway.unchanged", app.session.snapshot() == before, true)
	await _restore_pad()
	check("view.runway.rocket", app.session.line.active().state.name, "Spire")
	check("view.runway.guide", _emphasis(shortcut) > _emphasis(runway) and _button_ring(shortcut), true)
	check("view.runway.commands", [deck.rate, app.session.line.active().state.stage], [0.0, 0])
	await press(KEY_F3)
	stage.grab_focus()
	await process_frame
	check("view.runway.pad_ring", stage.has_focus() and _button_ring(stage), true)
	await press(KEY_ESCAPE)
	await press(KEY_F3)


# Keep these edges in the same input batch. A frame between them masks
# any overlap between the old pilot commands and the new desk.
func _instant_key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _instant_pointer(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)


func _instant_click(point: Vector2) -> void:
	_instant_pointer(point, true)
	_instant_pointer(point, false)


func _compact_report() -> void:
	var fleet: Button = app.get_node(TOP + "Fleet")
	var stage: Button = app.get_node(OUT + "Stage")
	var report: Control = deck.get_node("Report")
	var start: Dictionary = app.session.snapshot()
	for i in 12:
		await _gamepad(JOY_BUTTON_DPAD_RIGHT)
		if fleet.has_focus(true):
			break
	check("view.fleet.pad", fleet.has_focus(true), true)
	await _gamepad(JOY_BUTTON_A)
	check("view.fleet.open", report.visible and not hud.visible, true)
	await _gamepad(JOY_BUTTON_A)
	check("view.fleet.chosen", not report.visible and fleet.has_focus(true), true)
	if fleet.has_focus():
		await press(KEY_ESCAPE)
	await click(TOP + "Fleet")
	await press(KEY_ESCAPE)
	check("view.fleet.pointer", not report.visible and root.gui_get_focus_owner() == null, true)
	await press(KEY_M)
	for i in 16:
		await press(KEY_TAB)
		if fleet.has_focus(true):
			break
	check("view.fleet.tab", fleet.has_focus(true) and deck.chart.visible, true)
	await press(KEY_ENTER)
	await click("Range/Report/Close")
	check("view.fleet.clicked", fleet.has_focus(true) and not report.visible, true)
	await press(KEY_M)
	await process_frame
	var target := stage.get_global_rect().get_center()
	fleet.grab_focus()
	_instant_key(KEY_ENTER)
	check("view.fleet.shield", report.visible and not stage.is_visible_in_tree(), true)
	_instant_click(target)
	check("view.fleet.front", report.visible and app.session.snapshot() == start, true)
	_instant_key(KEY_ESCAPE)
	check("view.fleet.back", fleet.has_focus(true) and not report.visible, true)
	_instant_key(KEY_SPACE)
	check("view.fleet.again", report.visible and deck.rate == 0.0, true)
	if report.visible:
		await press(KEY_ESCAPE)
	else:
		deck.pause()
	if fleet.has_focus():
		await press(KEY_ESCAPE)
	check("view.fleet.same", [app.session.snapshot() == start, deck.rate], [true, 0.0])


func _covered_stage() -> void:
	for key in [KEY_H, KEY_N, KEY_T, KEY_M, KEY_F1, KEY_F3]:
		var tag := "view.covered." + OS.get_keycode_string(key)
		var before: Dictionary = app.session.snapshot()
		var stage: Button = app.get_node(OUT + "Stage")
		var point := stage.get_global_rect().get_center()
		check(tag + ".start", stage.is_visible_in_tree() and not stage.disabled, true)
		_instant_key(key)
		_instant_click(point)
		check(tag + ".hidden", not stage.is_visible_in_tree(), true)
		check(tag + ".same", [app.session.snapshot() == before, deck.rate], [true, 0.0])
		await process_frame
		await press(key if key in [KEY_M, KEY_F1, KEY_F3] else KEY_ESCAPE)
		await process_frame
		if app.session.snapshot() != before:
			await _restore_pad()


func _uncovered_stage() -> void:
	# The map ruler overlaps Stage. Both edges can arrive before the next
	# redraw, including after a key release or Esc that dismisses focus.
	var stage: Button = app.get_node(OUT + "Stage")
	var point := stage.get_global_rect().get_center()
	var ruler: Control = deck.get_node("Chart/OrbitalView/Ruler")
	check("view.uncovered.target", ruler.get_global_rect().has_point(point), true)
	for key in [KEY_M, KEY_H, KEY_N, KEY_T, KEY_F1, KEY_F3, KEY_ESCAPE]:
		var tag := "view.uncovered." + OS.get_keycode_string(key)
		if key == KEY_ESCAPE:
			await click(TOP + "Fleet")
		else:
			await press(key)
		await process_frame
		check(tag + ".covered", not stage.is_visible_in_tree(), true)
		var before: Dictionary = app.session.snapshot()
		var frame := Engine.get_process_frames()
		_instant_key(key if key in [KEY_M, KEY_F1, KEY_F3] else KEY_ESCAPE)
		if key == KEY_M:
			_instant_key(KEY_ESCAPE)
		_instant_click(point)
		check(tag + ".back", Engine.get_process_frames() == frame and stage.is_visible_in_tree(), true)
		check(tag + ".safe", [app.session.snapshot() == before, deck.rate], [true, 0.0])
		await process_frame
		await process_frame
		if app.session.snapshot() != before:
			await _restore_pad()
	await press(KEY_M)
	_instant_key(KEY_M)
	_instant_click(point)
	check("view.uncovered.direct", app.session.line.active().state.stage, 0)
	await process_frame
	await process_frame
	if app.session.line.active().state.stage != 0:
		await _restore_pad()
	await click(OUT + "Stage")
	check("view.uncovered.deliberate", app.session.line.active().state.stage, 1)
	await _restore_pad()


func _changed_commands() -> void:
	# A report can leave the detailed controls visible but covered. A
	# transition is safe only if it works for edits and clock changes too.
	for path in [OUT + "Guide", OUT + "Full", OUT + "Cut", TOP + "Cut",
			"Power/Stage", "Power/Guide", "Power/Throttle", "Power/Gear",
			"Time/Speed25", "Time/Jump", "Time/Pitch"]:
		var tag: String = "view.surface." + path.replace("/", ".")
		var panel: bool = not path.begins_with("FlightView/")
		var report: bool = path in ["Power/Stage", "Time/Jump"]
		var target: Control = deck.get_node(path) if panel else app.get_node(path)
		if path.ends_with("Cut"):
			await press(KEY_Z)
		if report:
			await press(KEY_F3)
			await click("Range/Flights")
		elif path != TOP + "Cut":
			await press(KEY_M)
		await process_frame
		var before: Dictionary = app.session.snapshot()
		var point := target.get_global_rect().get_center()
		if target is Slider:
			point.x += 56
		check(tag + ".old", deck.get_node("Report").visible if report else not target.is_visible_in_tree(), true)
		_instant_key(KEY_ESCAPE if report else (KEY_F3 if panel else KEY_M))
		_instant_click(point)
		check(tag + ".new", target.is_visible_in_tree() and not deck.get_node("Report").visible, true)
		check(tag + ".safe", [app.session.snapshot() == before, deck.rate, deck.busy()], [true, 0.0, false])
		deck.pause()
		while deck.busy():
			await process_frame
		if panel:
			await press(KEY_F3)
		if deck.chart.visible:
			await press(KEY_M)
		await _restore_pad()
	# Pause lives at the same location on both sides of M.
	await click(TOP + "Play")
	_instant_key(KEY_M)
	_instant_click(app.get_node(TOP + "Pause").get_global_rect().get_center())
	check("view.surface.pause", deck.chart.visible and deck.rate == 0.0, true)
	await press(KEY_M)
	await _restore_pad()


func _panel_release() -> void:
	await press(KEY_F3)
	for key in [KEY_H, KEY_F3]:
		for path in ["Power/Stage", "Power/Guide", "Power/Full", "Power/Cut", "Time/Speed25"]:
			var tag: String = "view.panel_hold." + OS.get_keycode_string(key) + "." + path.replace("/", ".")
			var button: Button = deck.get_node(path)
			if path.ends_with("Cut"):
				await press(KEY_Z)
			var point := button.get_global_rect().get_center()
			var before: Dictionary = app.session.snapshot()
			await _mouse(point, true)
			check(tag + ".held", button.is_visible_in_tree() and button.is_pressed(), true)
			_instant_key(key)
			check(tag + ".hidden", not button.is_visible_in_tree(), true)
			check(tag + ".switch", [app.session.snapshot() == before, deck.rate], [true, 0.0])
			await _mouse(point, false)
			check(tag + ".released", [app.session.snapshot() == before, deck.rate], [true, 0.0])
			deck.pause()
			await press(KEY_ESCAPE if key == KEY_H else KEY_F3)
			await _restore_pad()
	# Crossing the edge of a button is different from hiding the whole
	# instrument. Dragging back and releasing over the same target works.
	var stage: Button = deck.get_node("Power/Stage")
	var at := stage.get_global_rect().get_center()
	var away := Vector2(-195, 0)
	await _mouse(at, true)
	await _move(at + away, away)
	await _mouse(at + away, false)
	check("view.panel_hold.cancel", app.session.line.active().state.stage, 0)
	await _mouse(at, true)
	await _move(at + away, away)
	await _move(at, -away)
	await press(KEY_C)
	await _mouse(at, false)
	check("view.panel_hold.intent", app.session.line.active().state.stage, 1)
	await _restore_pad()
	await press(KEY_F3)


func _inflight_release() -> void:
	await press(KEY_Z)
	await press(KEY_ENTER)
	deck.advance(2.0)
	while deck.busy():
		await process_frame
	await press(KEY_M)
	var ruler: Control = deck.get_node("Chart/OrbitalView/Ruler")
	var point: Vector2 = app.get_node(OUT + "Stage").get_global_rect().get_center()
	await _hover_map(point)
	check("view.inflight.ruler", root.gui_get_hovered_control() == ruler and deck.chart.end_s > 0.0, true)
	var before: Dictionary = app.session.snapshot()
	_instant_key(KEY_M)
	_instant_key(KEY_ESCAPE)
	_instant_click(point)
	check("view.inflight.frame", not deck.chart.visible and hud.visible, true)
	check("view.inflight.same", [app.session.snapshot() == before, app.session.line.active().state.stage, deck.rate],
		[true, 1, 0.0])
	await _restore_pad()


func _stage_release() -> void:
	var stage: Button = app.get_node(OUT + "Stage")
	for mode in ["held", "keyboard"]:
		for key in [KEY_H, KEY_N, KEY_T, KEY_M]:
			var tag: String = "view.batch." + mode + "." + OS.get_keycode_string(key)
			var at := stage.get_global_rect().get_center()
			if mode == "held":
				_instant_pointer(at, true)
				await process_frame
			else:
				stage.grab_focus()
			check(tag + ".ready", stage.is_visible_in_tree() and (stage.has_focus() or mode == "held"), true)
			_instant_key(key)
			if mode == "held":
				_instant_pointer(at, false)
			else:
				_instant_key(KEY_SPACE if key == KEY_M else KEY_ENTER)
			check(tag + ".stage", app.session.line.active().state.stage, 0)
			deck.pause()
			await process_frame
			if deck.chart.visible:
				await press(KEY_M)
			elif deck.pages.current:
				await press(KEY_ESCAPE)
			await process_frame
			if deck.pages.current:
				await press(KEY_ESCAPE)
			if app.session.line.active().state.stage != 0:
				await _restore_pad()


func _report_return() -> void:
	await press(KEY_F3)
	var report: Control = deck.get_node("Report")
	for id in ["Flights", "Measure"]:
		var button: Button = deck.get_node(id)
		var tag: String = "view.return." + id
		var before: Dictionary = app.session.snapshot()
		for i in 16:
			if button.has_focus():
				break
			await press(KEY_TAB)
		check(tag + ".arrive", button.has_focus(), true)
		await press(KEY_ENTER)
		check(tag + ".open", report.is_visible_in_tree(), true)
		await press(KEY_TAB)
		var focus := root.gui_get_focus_owner()
		check(tag + ".inside", focus != null and report.is_ancestor_of(focus), true)
		await press(KEY_ESCAPE)
		check(tag + ".return", not report.visible and button.has_focus(), true)
		# Without the opener the same input ignites a stage or starts time.
		await press(KEY_ENTER if id == "Flights" else KEY_SPACE)
		check(tag + ".reopen", report.visible, true)
		check(tag + ".paused", deck.rate, 0.0)
		check(tag + ".same", app.session.snapshot() == before, true)
		if report.visible:
			await click("Range/Report/Close")
		else:
			deck.pause()
		check(tag + ".click", not report.visible and button.has_focus(), true)
		check(tag + ".tab_stop", button.focus_mode, Control.FOCUS_ALL)
	await press(KEY_ESCAPE)
	await press(KEY_F3)


func _centre_press(stage: Button, pad: Dictionary, route: String) -> void:
	var tag := "view.centre_hold." + route
	var at := stage.get_global_rect().get_center()
	await _mouse(at, true)
	check(tag + ".held", stage.is_visible_in_tree() and stage.is_pressed() and app.session.snapshot() == pad, true)
	await _key(KEY_F1, true)
	check(tag + ".down", [app.page, app.session.snapshot() == pad, deck.rate], ["Centre", true, 0.0])
	await _key(KEY_F1, false)
	await _mouse(at, false)
	check(tag + ".up", app.get_node("Centre/Resume").has_focus(true) and app.session.snapshot() == pad, true)
	if route == "F1":
		await press(KEY_F1)
	else:
		await _gamepad(JOY_BUTTON_A if route == "resume" else JOY_BUTTON_B)
	check(tag + ".back", app.page == "Range" and stage.is_visible_in_tree() and app.session.snapshot() == pad
		and root.gui_get_focus_owner() == null and deck.rate == 0.0, true)
	if app.session.snapshot() != pad:
		await _restore_pad()


func _restore_press(button: Button, backup: bool, pad: Dictionary, outside := false) -> void:
	var tag := "view.restore_hold." + ("compact." if hud.visible else "panel.") + button.name
	tag += ".away" if outside else (".backup" if backup else ".current")
	var at := button.get_global_rect().get_center()
	var away := Vector2(0, -80)
	var old = app.session
	# Play is a toggle. Its selection does not tell us that the pointer
	# actually went down on it. Observe both signals through release.
	var edges := []
	var start := func(): edges.append("down")
	var fire := func(): edges.append("pressed")
	button.button_down.connect(start)
	button.pressed.connect(fire)
	await _hover_map(at)
	await _mouse(at, true)
	check(tag + ".held", edges == ["down"] and button.is_hovered(), true)
	if outside:
		await _move(at + away, away)
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_O
		event.ctrl_pressed = true
		event.shift_pressed = backup
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	check(tag + ".load", app.session != old and deck.session == app.session and app.session.snapshot() == pad
		and deck.rate == 0.0 and not deck.busy(), true)
	if outside:
		await _move(at, -away)
	await _mouse(at, false)
	check(tag + ".release", [edges, app.session.snapshot() == pad, deck.rate, deck.busy()], [["down"], true, 0.0, false])
	button.button_down.disconnect(start)
	button.pressed.disconnect(fire)
	if app.session.snapshot() != pad or deck.rate != 0.0 or deck.busy():
		await _restore_pad()


func _held_navigation(scene: String) -> void:
	# A fresh application matters here. The first visit to Centre must
	# mount that page while the detailed instruments own the screen.
	check("view.centre_hold.boot", change_scene_to_file(scene), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://flight-nav-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	hud = app.get_node("FlightView")
	await press(KEY_F3)
	var stage: Button = deck.get_node("Power/Stage")
	check("view.centre_hold.first", stage.is_visible_in_tree() and not app.panels.has("Centre"), true)
	await press(KEY_F1)
	await press(KEY_F1)
	check("view.centre_hold.return", app.page == "Range" and stage.is_visible_in_tree() and app.panels.has("Centre"), true)
	# Give the two real checkpoint files distinguishable flight controls.
	await press(KEY_Z)
	await _history(KEY_S)
	var backup: Dictionary = app.session.snapshot()
	await press(KEY_X)
	await _history(KEY_S)
	var current: Dictionary = app.session.snapshot()
	check("view.restore_hold.slots", backup != current and FileAccess.file_exists(app.slot + ".workshop.bak"), true)
	for route in ["F1", "resume", "back"]:
		await _centre_press(stage, current, route)
	var at := stage.get_global_rect().get_center()
	await _mouse(at, true)
	await _chord(KEY_F1, &"alt_pressed")
	check("view.centre_hold.alt", stage.is_pressed() and app.page == "Range" and app.session.snapshot() == current, true)
	await _mouse(at, false)
	check("view.centre_hold.intent", [app.session.line.active().state.stage, deck.rate], [1, 0.0])
	await _restore_pad()
	for compact in [false, true]:
		if compact:
			await press(KEY_F3)
		var paths := [OUT + "Stage", TOP + "Play", OUT + "Guide"] if compact else [
			"Range/Power/Stage", "Range/Time/Speed1", "Range/Power/Guide"]
		for path in paths:
			var button: Button = app.get_node(path)
			await _restore_press(button, false, current)
			await _restore_press(button, true, backup)
		await _restore_press(app.get_node(paths[0]), false, current, true)
		var pause: Button = app.get_node(TOP + "Pause" if compact else "Range/Time/Speed0")
		var tag := "view.restore_focus." + ("compact" if compact else "panel")
		await _gamepad(JOY_BUTTON_DPAD_DOWN)
		check(tag + ".before", pause.has_focus(true), true)
		await _restore_pad()
		check(tag + ".after", pause.has_focus(true), true)
		await press(KEY_ENTER)
		check(tag + ".enter", deck.rate == 0.0 and app.session.snapshot() == current, true)
		await _gamepad(JOY_BUTTON_B)


func run() -> void:
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	check("view.boot", change_scene_to_file(scene), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://flight-view-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute("res://reports")
	var floor_ui := app.get_node_or_null("AssemblyFloor") as Control
	check("view.floor.ready", floor_ui != null and floor_ui.is_visible_in_tree(), true)
	if failed:
		quit(1)
		return
	var label: Label = app.nav._focus
	var normal_filter := label.mouse_filter
	await click("AssemblyFloor/Toolbar/Fly")
	check("view.rollout", app.page, "Range")
	deck = app.panels.Range
	var state: Dictionary = app.session.line.active().state
	check("view.start", [state.name, state.stage, state.tick, deck.rate], ["Spire", 0, 0, 0.0])
	hud = app.get_node_or_null("FlightView")
	check("view.pad.area", deck.sky.get_global_rect() == Rect2(0, 0, 1280, 800), true)
	check("view.pad.clear", deck.get_node("Power").is_visible_in_tree() or deck.get_node("Attitude").is_visible_in_tree(), false)
	check("view.pad.compact", hud != null and hud.is_visible_in_tree(), true)
	if not hud or not app.has_node(TOP + "Vehicle"):
		print("DONE ", count)
		quit(1)
		return
	check("view.pad.name", "Spire" in app.get_node(TOP + "Vehicle").text, true)
	check("view.pad.altitude", app.get_node(TOP + "Height").text, "6.0 m")
	check("view.pad.rate", app.get_node(TOP + "Pause").button_pressed, true)
	check("view.pad.dial", app.get_node(OUT + "Dial").get_global_rect() == Rect2(520, 614, 240, 180), true)
	check("view.pad.stage", app.get_node(OUT + "Stage").text, "Stage 00")
	check("view.pad.motor", "Towline" in app.get_node(OUT + "Stage").tooltip_text, true)
	check("view.pad.starts_clock", "1×" in app.get_node(OUT + "Guide").text, true)
	check("view.pad.next_visible", app.get_node(OUT + "Rail").is_visible_in_tree(), true)
	check("view.pad.keys", "Z" in app.get_node(OUT + "Status").text and "Enter" in app.get_node(OUT + "Status").text, true)
	var centre := app.get_node_or_null(TOP + "Centre") as Button
	check("view.header.pad", centre and centre.is_visible_in_tree() and centre.accessibility_name == "Flight centre", true)
	await capture("flight_view_pad")
	await _check_altitude_hover("pad")
	var initial: Dictionary = app.session.snapshot()
	await press(KEY_F3)
	check("view.full", not hud.visible and deck.get_node("Power").is_visible_in_tree(), true)
	check("view.original", deck.sky.get_global_rect() == Rect2(0, 76, 1280, 724), true)
	await _hover_map(Vector2(550, 30))
	check("view.hover.desk", [label.mouse_filter, root.gui_get_hovered_control() == label],
		[normal_filter, normal_filter != Control.MOUSE_FILTER_IGNORE])
	await click("Nav/Flight")
	check("view.back", hud.visible and not deck.get_node("Time").visible, true)
	check("view.unchanged", initial == app.session.snapshot(), true)
	var camera: Button = app.get_node(TOP + "Camera")
	camera.grab_focus()
	await press(KEY_ENTER)
	check("view.focus.action", deck.sky.camera_name(), "Broadside")
	check("view.header.broadside", _header_fits(), true)
	check("view.focus.unstaged", app.session.line.active().state.stage, 0)
	await press(KEY_SPACE)
	check("view.focus.next", deck.sky.camera_name(), "Pilot")
	check("view.focus.paused", deck.rate, 0.0)
	await press(KEY_KP_ENTER)
	check("view.focus.chase", deck.sky.camera_name(), "Chase")
	check("view.focus.same", app.session.snapshot() == initial, true)
	await click(TOP + "Map")
	check("view.map.caption", app.get_node(TOP + "Phase").text, "Manual control")
	check("view.map.live", deck.chart.visible and not deck.sky.visible, true)
	await capture("flight_view_overhead")
	await _check_altitude_hover("map")
	check("view.map.stowed", app.get_node(OUT + "Rail").is_visible_in_tree(), false)
	check("view.map.room", deck.chart.get_node("OrbitalView").plot_rect.get_area() > 1280 * 800 * 0.70, true)
	await press(KEY_M)
	check("view.map.returned", not deck.chart.visible and deck.sky.visible, true)
	check("view.map.safe", app.session.snapshot() == initial, true)
	await _pad_inputs()
	await click(OUT + "Full")
	check("view.full_throttle", state.controls.throttle, 1.0)
	await click(OUT + "Stage")
	check("view.primary", app.session.line.active().state.stage, 1)
	check("view.ignition", app.get_node(OUT + "Stage").text, "Stage 01")
	check("view.group.ignition", "Kite" in app.get_node(OUT + "Stage").tooltip_text, true)
	check("view.group.joint", "Fallow" in app.get_node(OUT + "Stage").tooltip_text, true)
	check("view.not_running", app.session.line.clock_s, 0.0)
	deck.advance(2.0)
	while deck.busy():
		await process_frame
	await process_frame
	check("view.ascent", app.session.line.active().state.phase, "ascent")
	check("view.time", app.session.line.clock_s, 2.0)
	await capture("flight_view_ascent")
	var ascent: Dictionary = app.session.snapshot()
	await press(KEY_M)
	check("view.coast.caveat", "If cut now" in deck.chart.get_node("OrbitalView/Model").text, true)
	await capture("flight_view_coast")
	await _map_gestures()
	await press(KEY_M)
	await press(KEY_C)
	await capture("flight_view_side")
	await press(KEY_C)
	await capture("flight_view_pilot")
	await press(KEY_C)
	check("view.coast.unchanged", ascent == app.session.snapshot(), true)
	await click(OUT + "Stage")
	check("view.separation", app.session.line.current().bodies.size(), 2)
	check("view.complete", app.get_node(OUT + "Stage").disabled, true)
	check("view.exhausted", app.session.line.active().state.stage, -1)
	await _ownership()
	await _map_commands()
	await press(KEY_F3)
	await _edit_target("Range/Power/Target", "220")
	await press(KEY_F3)
	await click(OUT + "Guide")
	check("view.target.command", app.session.line.computer().state.get("target_m"), 220000.0)
	check("view.target.rate", [deck.rate, app.session.line.control_owner()], [1.0, "ascent"])
	await click(TOP + "Pause")
	await _restore_pad()
	await press(KEY_F3)
	await _edit_target("Range/Power/Target", "150")
	await press(KEY_F3)
	await _pointer_shortcuts()
	await _map_resume()
	await _focus_exit()
	await _sliders()
	await _chords()
	await _guided_chords()
	await _vehicle_chords()
	await _stage_keys()
	await _panel_stage_keys()
	await _long_stage()
	await _detached()
	await _journey_orbit()
	await _orders()
	await _runway()
	await _report_return()
	await _covered_stage()
	await _stage_release()
	await _compact_report()
	await _uncovered_stage()
	await _changed_commands()
	await _inflight_release()
	await _panel_release()
	await _held_navigation(scene)
	await _crowded_stage()
	print("DONE ", count)
	quit(1 if failed else 0)
