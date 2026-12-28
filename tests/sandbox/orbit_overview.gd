extends "res://tests/mount_input.gd"
## Fly from the real assembly floor. Map actions must never substitute a
## nearest raster sample for a solved event or issue a flight command.
const WIDE := "Range/Chart/OrbitalView/"
const TOP := "FlightView/Top/"
const OUT := "FlightView/Exterior/"
var deck
var chart
var view


func _advance(epoch: float) -> bool:
	var reached: bool = app.session.line.advance_to(epoch)
	deck.refresh()
	await process_frame
	await process_frame
	return reached


func _orbit() -> void:
	await click(OUT + "Guide")
	await click(TOP + "Pause")
	check("overview.coast", await _advance(366.0), true)
	var ship = app.session.line.active()
	check("overview.orbit", [ship.state.phase, ship.state.thrust_n, deck.rate], ["orbit", 0.0, 0.0])
	await press(KEY_M)
	await process_frame
	check("overview.events", chart.markers.has_all(["AP","PE"]), true)
	check("overview.expanded", view.is_visible_in_tree() and view.plot_rect.get_area() > 716800.0, true)
	await capture("orbit_overview_orbit")


func _point(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	root.push_input(event, true)
	await process_frame
	await process_frame


func _touches(rect: Rect2, a: Vector2, b: Vector2) -> bool:
	if rect.has_point(a) or rect.has_point(b):
		return true
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in corners.size():
		if Geometry2D.segment_intersects_segment(a, b, corners[i - 1], corners[i]) != null:
			return true
	return false


func _outside_path(rect: Rect2) -> bool:
	# All active-craft segments are selectable within 15 chart pixels.
	# Test in chart space independently of the placement code.
	var margin := Rect2(chart.PLOT.position + (rect.position - view.plot_rect.position) / view._factor,
		rect.size / view._factor).grow(15)
	var path: PackedVector2Array = chart.traces[0].screen
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		if chart.seam(a, b):
			var shift: Vector2 = Vector2.RIGHT * signf(a.x - b.x) * TAU * chart._scale * chart.zoom
			if _touches(margin, a, b + shift) or _touches(margin, a - shift, b):
				return false
		elif _touches(margin, a, b):
			return false
	return true


func _selection() -> void:
	var plan: Button = view.get_node("PlanBurn")
	var ap: Button = view.get_node("Events/AP")
	var pe: Button = view.get_node("Events/PE")
	var before: Dictionary = app.session.snapshot()
	check("overview.quiet.action", not plan.is_visible_in_tree(), true)
	for i in 22:
		await press(KEY_TAB)
		if ap.has_focus(true):
			break
	check("overview.keys.ap", ap.has_focus(true), true)
	await press(KEY_ENTER)
	await process_frame
	check("overview.keys.selected", chart.pinned and chart.probe.get("time_s") == chart.markers.AP.time_s, true)
	check("overview.keys.spoken", "apoapsis" in plan.accessibility_name.to_lower(), true)
	var rect := plan.get_rect()
	check("overview.keys.near", view.plot_rect.encloses(rect) and rect.get_center().distance_to(ap.get_global_rect().get_center()) < 150, true)
	check("overview.keys.clear", _outside_path(rect) and not rect.intersects(ap.get_global_rect()), true)
	await press(KEY_TAB)
	check("overview.keys.next", plan.has_focus(true), true)
	await press(KEY_ESCAPE)
	await _point(pe.get_global_rect().get_center())
	check("overview.hover", pe.is_hovered() and chart.probe.get("time_s") == chart.markers.AP.time_s, true)
	check("overview.hover.still", rect == plan.get_rect() and "apoapsis" in plan.accessibility_name.to_lower(), true)
	await _point(Vector2(510, 229))
	await click(WIDE + "Clear")
	check("overview.keys.clear_pin", not plan.is_visible_in_tree() and not chart.pinned, true)
	check("overview.keys.same", app.session.snapshot() == before and deck.rate == 0.0, true)


func _displaced() -> void:
	var before: Dictionary = app.session.snapshot()
	var plan: Button = view.get_node("PlanBurn")
	var ap: Button = view.get_node("Events/AP")
	var original := plan.get_rect()
	var start := Vector2(590, 260)
	var step := Vector2(330, 10)
	await _mouse(start, true)
	await _move(start + step, step)
	await _mouse(start + step, false)
	await process_frame
	check("overview.move.pin", chart.pinned and chart.probe.get("time_s") == chart.markers.AP.time_s, true)
	check("overview.move.clear", _outside_path(plan.get_rect()) and not plan.get_global_rect().intersects(ap.get_global_rect()), true)
	check("overview.move.follows", plan.get_rect() != original, true)
	await capture("orbit_overview_pan")
	await _mouse(start, true)
	await _move(start + step, step)
	await _mouse(start + step, false)
	await process_frame
	check("overview.offscreen", not ap.is_visible_in_tree() and chart.pinned, true)
	check("overview.offscreen.action", plan.is_visible_in_tree() and not plan.disabled and not plan.get_rect().intersects(view.plot_rect), true)
	check("overview.offscreen.time", chart.probe.get("time_s") == chart.markers.AP.time_s, true)
	await click(WIDE + "Fit")
	check("overview.offscreen.clear", not chart.pinned and not plan.is_visible_in_tree(), true)
	await click(WIDE + "Events/AP")
	check("overview.move.resumed", plan.get_rect() == original and not plan.disabled, true)
	check("overview.move.same", app.session.snapshot() == before and deck.rate == 0.0, true)


func _map_to_burn() -> void:
	var before: Dictionary = app.session.snapshot()
	var event: Dictionary = chart.markers.AP
	var stamp: float = chart.coast.epoch_s + event.time_s
	var point := view.get_node_or_null("Events/AP") as Button
	var plan := view.get_node_or_null("PlanBurn") as Button
	check("overview.ap.visible", point != null and point.is_visible_in_tree(), true)
	if point and point.is_visible_in_tree():
		await click(WIDE + "Events/AP")
	else:
		# On the original desk the label is an illustration. Try its
		# actual centre, exactly where the player reads the event.
		for label in chart._plot._marker_layout():
			if label.key == "AP":
				var p: Vector2 = view.plot_rect.position + (label.rect.get_center() - chart.PLOT.position) * view._factor
				await _mouse(p, true)
				await _mouse(p, false)
	check("overview.ap.selected", chart.pinned and chart.probe.get("time_s") == event.time_s, true)
	check("overview.ap.same", app.session.snapshot() == before, true)
	await capture("orbit_overview_pin")
	check("overview.plan.visible", plan != null and plan.is_visible_in_tree() and not plan.disabled, true)
	if plan and plan.is_visible_in_tree() and not plan.disabled:
		await click(WIDE + "PlanBurn")
	else:
		await press(KEY_N)
	await process_frame
	var planner = deck.pages.current
	check("overview.plan.open", planner != null and planner.name == "Planner", true)
	check("overview.plan.epoch", planner.editing.epoch_s if planner else null, stamp)
	check("overview.plan.draft", planner != null and planner.dirty and planner.selected_id.is_empty(), true)
	check("overview.plan.unarmed", not app.session.line.burns().active() and deck.rate == 0.0, true)
	check("overview.plan.same", app.session.snapshot() == before, true)
	await capture("orbit_overview_draft")
	await press(KEY_N)
	await process_frame
	check("overview.back", view.is_visible_in_tree() and deck.pages.current == null, true)
	check("overview.pin.restored", chart.pinned and chart.probe.get("time_s") == event.time_s, true)
	check("overview.back.same", app.session.snapshot() == before, true)


func _controller_route() -> void:
	var before: Dictionary = app.session.snapshot()
	var pe: Button = view.get_node("Events/PE")
	var ap: Button = view.get_node("Events/AP")
	var plan: Button = view.get_node("PlanBurn")
	await click(WIDE + "Fit")
	await _point(Vector2(704, 278))
	check("overview.pad.fresh", root.gui_get_focus_owner() == null and not chart.pinned, true)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check("overview.pad.pause", app.get_node(TOP + "Pause").has_focus(true), true)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check("overview.pad.low", pe.has_focus(true), true)
	await _pad(JOY_BUTTON_A)
	check("overview.pad.selected", chart.pinned and chart.probe.get("time_s") == chart.markers.PE.time_s, true)
	await _pad(JOY_BUTTON_DPAD_UP)
	check("overview.pad.top", app.get_node(TOP + "Pause").has_focus(true), true)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check("overview.pad.again", pe.has_focus(true), true)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	check("overview.pad.across", ap.has_focus(true), true)
	await _pad(JOY_BUTTON_DPAD_LEFT)
	check("overview.pad.reverse", pe.has_focus(true), true)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	# Continue testing the safety of draft re-entry independently of the
	# directional assertions above, even on the previous map.
	for i in 22:
		if ap.has_focus(true):
			break
		await press(KEY_TAB)
	await _pad(JOY_BUTTON_A)
	var epoch: float = chart.coast.epoch_s + chart.markers.AP.time_s
	check("overview.pad.high", chart.pinned and chart.probe.get("time_s") == chart.markers.AP.time_s, true)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check("overview.pad.plan", plan.has_focus(true) and not plan.disabled, true)
	await _pad(JOY_BUTTON_A)
	var planner = deck.pages.current
	check("overview.pad.desk", planner and planner.name == "Planner" and planner.dirty and planner.editing.epoch_s == epoch, true)
	if not planner:
		return
	var draft: Dictionary = planner.editing.duplicate(true)
	await _pad(JOY_BUTTON_A)
	check("overview.pad.repeat", deck.pages.current == planner and planner.editing == draft, true)
	await _pad(JOY_BUTTON_B)
	check("overview.pad.back", view.is_visible_in_tree() and not deck.pages.current and plan.has_focus(true), true)
	check("overview.pad.pin", chart.pinned and chart.probe.get("time_s") == chart.markers.AP.time_s, true)
	await _pad(JOY_BUTTON_A)
	check("overview.pad.reopen", deck.pages.current == planner and planner.editing == draft, true)
	await _pad(JOY_BUTTON_B)
	await _pad(JOY_BUTTON_B)
	check("overview.pad.clear_focus", root.gui_get_focus_owner() == null and view.is_visible_in_tree(), true)
	await press(KEY_N)
	await _pad(JOY_BUTTON_B)
	check("overview.pad.ordinary", deck.pages.current == planner, true)
	await press(KEY_N)
	await process_frame
	check("overview.pad.safe", [before == app.session.snapshot(), deck.rate, app.session.line.burns().active()], [true, 0.0, false])


func _immediate_pause() -> void:
	# At launch a single pixel of the ruler can be a valid future time.
	var delay: Callable = view.get_node("Events").delay_text
	check("overview.delay.positive", [delay.call(0.0), delay.call(0.002), delay.call(0.099), delay.call(0.1)],
		["+0.0 s", "<0.1 s", "<0.1 s", "+0.1 s"])
	var action: Button = view.get_node("PlanBurn")
	var state: Dictionary = app.session.snapshot()
	await click(WIDE + "Events/AP")
	check("overview.immediate.ready", chart.pinned and action.visible and not action.disabled, true)
	var epoch: float = chart.probe.time_s
	# The host and button have separate idle callbacks. Inspect the host's
	# first refresh after a rate change, before the button gets its turn.
	deck.set_speed(1.0)
	view._update()
	check("overview.immediate.playing", action.disabled and action.text == "Pause to plan", true)
	deck.pause()
	view._update()
	check("overview.immediate.paused", not action.disabled and action.text.begins_with("Plan burn"), true)
	check("overview.immediate.same", chart.pinned and chart.probe.time_s == epoch and app.session.snapshot() == state, true)


func _key_now(code: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.shift_pressed = shift
		event.pressed = down
		root.push_input(event, true)


func _hold(button: Button, tag: String) -> Vector2:
	var at := button.get_global_rect().get_center()
	await _point(at)
	await _mouse(at, true)
	check(tag + ".down", button.is_hovered() and button.is_pressed(), true)
	return at


func _command_while_held(button: Button, target: Button, tag: String) -> Vector2:
	var at := await _hold(button, tag)
	# Tab forward crosses the held button, cancelling it on focus loss.
	# Approach the keyboard command from the opposite end of the tab order.
	for i in 22:
		_key_now(KEY_TAB, true)
		if target.has_focus(true):
			break
	check(tag + ".focus", target.has_focus(true) and button.is_pressed() and chart.pinned, true)
	_key_now(KEY_ENTER)
	return at


func _covered_press(id: String) -> void:
	var tag := "overview.fleet." + id
	var fleet: Button = app.get_node(TOP + "Fleet")
	var report: Control = deck.get_node("Report")
	var pin: Dictionary = chart.probe.duplicate(true)
	var pan: Vector2 = chart._pan
	var at := await _command_while_held(view.get_node(id), fleet, tag)
	check(tag + ".covered", report.is_visible_in_tree(), true)
	# A full idle refresh would disable Plan. Open and dismiss the report
	# in one input batch so cancellation cannot depend on a redraw.
	if id != "PlanBurn":
		await process_frame
	_key_now(KEY_ESCAPE)
	if id != "PlanBurn":
		await process_frame
	check(tag + ".back", not report.visible and fleet.has_focus(true), true)
	await _mouse(at, false)
	check(tag + ".release", [deck.pages.current == null, chart.pinned and chart.probe == pin,
		chart._pan == pan, view.get_node("MotionHelp").visible], [true, true, true, false])
	if deck.pages.current:
		await press(KEY_ESCAPE)


func _selection_press(command: String, id: String) -> void:
	await click(WIDE + "Fit")
	await click(WIDE + "Events/AP")
	var tag := "overview.selection." + command + "." + id
	var button: Button = view.get_node("Events/PE" if id == "PE" else "PlanBurn")
	var pin: Dictionary = chart.probe.duplicate(true)
	var at := await _command_while_held(button, view.get_node(command), tag)
	if command == "Ship":
		await process_frame
		await process_frame
		check(tag + ".centred", chart.project(chart.coast.initial).is_equal_approx(chart.CENTRE)
			and chart.pinned and chart.probe == pin, true)
		var inside := button.get_global_rect().has_point(at)
		if id == "PE":
			inside = button._has_point(at - button.global_position)
		check(tag + ".moved", button.is_visible_in_tree() and not inside, true)
	else:
		# Clear and the release share an input batch. PE is still under the pointer.
		check(tag + ".cleared", not chart.pinned and chart.probe.is_empty()
			and button._has_point(at - button.global_position), true)
	await _mouse(at, false)
	var expected := pin if command == "Ship" else {}
	check(tag + ".release", [deck.pages.current == null, chart.pinned, chart.probe == expected],
		[true, command == "Ship", true])
	if deck.pages.current:
		await press(KEY_ESCAPE)


func _frame_press(id: String, immediate: bool) -> void:
	var tag := "overview.frame." + id
	var button: Button = view.get_node("Events/" + id)
	var tracking: bool = chart.tracking
	var at := await _hold(button, tag)
	_key_now(KEY_C)
	check(tag + ".switch", chart.tracking != tracking and not chart.pinned, true)
	if not immediate:
		await process_frame
		await process_frame
	await _mouse(at, false)
	await process_frame
	# Test the label and the associated dot, which can also select the event.
	check(tag + ".moved", button.is_visible_in_tree() and not button._has_point(at - button.global_position), true)
	check(tag + ".release", [chart.pinned, view.get_node("PlanBurn").visible], [false, false])
	await click(WIDE + "Events/" + id)
	check(tag + ".fresh", chart.pinned and chart.probe.get("time_s") == chart.markers[id].time_s, true)


func _wheel_press() -> void:
	var ap: Button = view.get_node("Events/AP")
	var pin: Dictionary = chart.probe.duplicate(true)
	var zoom: float = chart.zoom
	# Hold near the outer edge so one notch moves the label off the pointer.
	var at := ap.get_global_rect().get_center() + Vector2.RIGHT * ap.size.x * 0.4
	await _point(at)
	await _mouse(at, true)
	check("overview.wheel.down", ap.is_hovered() and ap.is_pressed() and chart.pinned
		and pin.get("time_s") == chart.markers.PE.time_s, true)
	await _wheel_at(at, true)
	check("overview.wheel.zoom", chart.zoom > zoom, true)
	check("overview.wheel.moved", ap.is_visible_in_tree() and not ap._has_point(at - ap.global_position), true)
	await _mouse(at, false)
	check("overview.wheel.release", chart.pinned and chart.probe == pin, true)
	await click(WIDE + "Events/AP")
	check("overview.wheel.fresh", chart.pinned and chart.probe.get("time_s") == chart.markers.AP.time_s, true)


func _interrupted() -> void:
	var before: Dictionary = app.session.snapshot()
	await _frame_press("AP", true)
	# At the default zoom the two PE labels partially overlap.
	await _wheel_at(view.plot_rect.get_center())
	await _frame_press("PE", false)
	await _wheel_press()
	await _selection_press("Ship", "PE")
	await _selection_press("Ship", "PlanBurn")
	await _selection_press("Clear", "PE")
	for id in ["PlanBurn", "Clear", "Ship", "Help"]:
		await click(WIDE + "Fit")
		await click(WIDE + "Events/AP")
		await _covered_press(id)
	check("overview.interrupted.safe", [before == app.session.snapshot(), deck.rate, deck.busy()], [true, 0.0, false])


func _unfinished() -> void:
	var plan: Button = view.get_node("PlanBurn")
	var before: Dictionary = app.session.snapshot()
	await click(WIDE + "Fit")
	await click(WIDE + "Events/AP")
	await click(WIDE + "PlanBurn")
	await process_frame
	var planner = deck.pages.current
	check("overview.held.open", planner != null and planner.name == "Planner", true)
	if not planner:
		return
	var field: LineEdit = planner.ui.fields.Epoch
	await text_in(String(app.get_path_to(field)), ".")
	await _pad(JOY_BUTTON_B)
	check("overview.held.typing", deck.pages.current == planner and field.has_focus() and field.text == ".", true)
	await press(KEY_ESCAPE)
	await _pad(JOY_BUTTON_B)
	await process_frame
	check("overview.held.back", deck.pages.current == null and plan.has_focus(true) and plan.disabled, true)
	var ring := plan.get_theme_stylebox("focus") as StyleBoxFlat
	var face := plan.get_theme_stylebox("disabled") as StyleBoxFlat
	check("overview.held.contrast", ring != null and face != null and (ring.border_color.srgb_to_linear().get_luminance() + 0.05) /
		(face.bg_color.srgb_to_linear().get_luminance() + 0.05) >= 3.0, true)
	check("overview.held.explain", view.get_node("MotionHelp").is_visible_in_tree() and
		view.get_node("MotionHelp").text == plan.accessibility_description, true)
	await capture("orbit_overview_pending")
	await _pad(JOY_BUTTON_A)
	check("overview.held.ignore", deck.pages.current == null and field.text == ".", true)
	await _pad(JOY_BUTTON_B)
	await click(WIDE + "Events/PE")
	check("overview.held.repin", plan.disabled and chart.probe.time_s == chart.markers.PE.time_s, true)
	await press(KEY_N)
	await process_frame
	check("overview.held.pending", deck.pages.current == planner and field.text == "." and planner.ui.read_edit().is_empty(), true)
	check("overview.held.safe", before == app.session.snapshot() and deck.rate == 0.0, true)


func _wheel_at(at: Vector2, held := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_UP
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	event.position = at
	for down in [true, false]:
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _pad(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _navigation() -> void:
	var before: Dictionary = app.session.snapshot()
	var event: Dictionary = chart.markers.AP
	var focus: Button = view.get_node("Help")
	check("overview.quiet", not view.get_node("MotionHelp").visible and not view.get_node("ForecastHelp").visible, true)
	focus.grab_focus()
	await press(KEY_ENTER)
	check("overview.help", view.get_node("MotionHelp").is_visible_in_tree() and view.get_node("ForecastHelp").is_visible_in_tree(), true)
	check("overview.help.inputs", "D-pad" in view.get_node("ForecastHelp").text and "Tab" in view.get_node("ForecastHelp").text, true)
	check("overview.help.focus", "moves focus" in focus.accessibility_description and "B returns" not in focus.accessibility_description, true)
	check("overview.help.clear", not view.get_node("Clear").visible and focus.text == "Done", true)
	await capture("orbit_overview_help")
	await _pad(JOY_BUTTON_A)
	check("overview.help.hide", not view.get_node("MotionHelp").visible and focus.text == "Help", true)
	await press(KEY_ESCAPE)
	check("overview.help.release", focus.has_focus(), false)
	var point: Vector2 = view.plot_rect.get_center()
	await _mouse(point, true)
	await _move(point + Vector2(-85, 46), Vector2(-85, 46))
	await _mouse(point + Vector2(-85, 46), false)
	check("overview.pan", not chart._pan.is_zero_approx(), true)
	await _wheel_at(point)
	var magnification: float = chart.zoom
	check("overview.zoom", magnification > 1.0 and chart.pinned, true)
	await click(WIDE + "Ship")
	check("overview.ship", chart.project(chart.coast.initial).is_equal_approx(chart.CENTRE), true)
	check("overview.zoom.same", chart.zoom, magnification)
	check("overview.ship.pin", chart.pinned and chart.probe.time_s == event.time_s, true)
	var offset: Vector2 = chart._pan
	var clear: Button = view.get_node("Clear")
	clear.grab_focus()
	await press(KEY_KP_ENTER)
	check("overview.clear", not chart.pinned and chart.probe.is_empty(), true)
	check("overview.clear.camera", chart._pan == offset and chart.zoom == magnification, true)
	check("overview.clear.focus", view.get_node("Ship").has_focus() and not clear.visible, true)
	check("overview.clear.plan", view.get_node("PlanBurn").disabled, true)
	await click(WIDE + "Fit")
	check("overview.fit", chart._pan == Vector2.ZERO and chart.zoom == 1.0, true)
	var low: Button = view.get_node("Events/PE")
	low.grab_focus()
	await _pad(JOY_BUTTON_A)
	check("overview.pe", chart.pinned and chart.probe.time_s == chart.markers.PE.time_s, true)
	await _pad(JOY_BUTTON_B)
	check("overview.pe.release", low.has_focus(), false)
	await press(KEY_C)
	await process_frame
	check("overview.track", chart.tracking and not chart.pinned, true)
	check("overview.track.ap", view.get_node("Events/AP").is_visible_in_tree(), true)
	await click(WIDE + "Events/AP")
	check("overview.track.pin", chart.pinned and chart.probe.time_s == event.time_s, true)
	await capture("orbit_overview_track")
	await click(WIDE + "Ship")
	check("overview.track.ship", chart.project(chart.coast.initial).is_equal_approx(chart.CENTRE), true)
	check("overview.track.time", chart.pinned and chart.probe.time_s == event.time_s, true)
	await press(KEY_C)
	await process_frame
	check("overview.track.exit", not chart.tracking and not chart.pinned, true)
	check("overview.navigation.same", app.session.snapshot() == before, true)


func _restore() -> void:
	var before: Dictionary = app.session.snapshot()
	var atlas: Button = chart.get_node("System")
	var original: Rect2 = view._button_rect
	var style: StyleBox = view._atlas_style.normal
	var height: float = view.plot_rect.size.y
	await click(WIDE + "Help")
	await press(KEY_F3)
	await process_frame
	check("overview.panel", not view.active and chart._legend.is_visible_in_tree() and not chart._plot.compact_events, true)
	check("overview.panel.rect", atlas.get_rect(), original)
	check("overview.panel.theme", is_same(atlas.get_theme_stylebox("normal"), style), true)
	await press(KEY_F3)
	await process_frame
	check("overview.return", view.active and view.is_visible_in_tree() and chart._plot.compact_events, true)
	check("overview.return.height", view.plot_rect.size.y, height)
	check("overview.return.quiet", not view.get_node("MotionHelp").visible, true)
	check("overview.atlas.rect", atlas.get_rect(), Rect2(1072, 662, 114, 38))
	var ap: Button = view.get_node("Events/AP")
	ap.grab_focus()
	await press(KEY_SPACE)
	check("overview.return.pin", chart.pinned and chart.probe.time_s == chart.markers.AP.time_s, true)
	check("overview.return.paused", deck.rate, 0.0)
	await press(KEY_M)
	await process_frame
	check("overview.flight", not view.is_visible_in_tree() and not chart._plot.compact_events, true)
	await press(KEY_M)
	await process_frame
	check("overview.map", view.is_visible_in_tree() and chart._plot.compact_events, true)
	check("overview.return.same", app.session.snapshot() == before, true)


func run() -> void:
	check("overview.start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://map-overview-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute("res://reports")
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	chart = deck.chart
	view = app.get_node("Range/Chart/OrbitalView")
	await _orbit()
	await _selection()
	await _map_to_burn()
	await _displaced()
	await _controller_route()
	await _navigation()
	await _restore()
	await _immediate_pause()
	await _interrupted()
	await _unfinished()
	print("DONE ", count)
	quit(1 if failed else 0)
