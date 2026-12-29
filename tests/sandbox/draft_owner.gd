extends "res://tests/orbital_view.gd"
## Compare N with Plan burn at the same solved AP. Opening and editing a
## proposal must leave the pilot flying or the original burn waiting.
const MAP := "Range/Chart/OrbitalView/"
const SAVED := {"id":"node-1", "epoch_s":455.0, "forward_mps":30.0, "outward_mps":0.0, "normal_mps":0.0}
var route: String
var line
var planner
var plan: Button
var requests := []
var before: PackedByteArray
var pin: Dictionary
var epoch: float


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("draft_owner." + route + "." + id, actual, expected)


func _settle() -> void:
	await _refresh_help()
	while planner and deck.pages.current == planner and planner.busy():
		await process_frame
	await physics_frame
	await process_frame


func _type(field: LineEdit, literal: String) -> void:
	var path := str(app.get_path_to(field))
	await type_digits(path, "")
	await press(KEY_END)
	for i in field.text.length():
		await press(KEY_BACKSPACE)
	await type_digits(path, literal)


func _watch(node: Node) -> void:
	if node.name == "Planner":
		planner = node
		planner.command_requested.connect(func(cmd, args): requests.append([cmd, args.duplicate(true)]))
		planner.advance.connect(func(seconds): requests.append(["advance", seconds]))
		planner.play_requested.connect(func(enabled): requests.append(["play", enabled]))


# Workshop snapshots omit some derived body data and inactive controllers.
# Freeze both the persisted state and the live objects, including all debris.
func _state() -> PackedByteArray:
	var flight = line.current()
	var bodies := []
	for body in flight.bodies:
		bodies.append([body.get_instance_id(), body.state, body.reason])
	var controls := []
	for pilot in [flight.pilot, flight.attitude, flight.aircraft, flight.burns]:
		controls.append([pilot.get_instance_id(), pilot.snapshot(), pilot.active(), pilot.status, pilot.reason])
	return var_to_bytes([app.session.get_instance_id(), app.session.snapshot(), app.session.reason,
		line.get_instance_id(), line.selected, line.focus, line.clock_s, line.control_owner(), line.reason,
		flight.get_instance_id(), flight.reason, bodies, controls, flight.attitude.released_s, flight.aircraft.released_s,
		deck.rate, deck._goal, deck.busy(), deck._held, requests])


func _safe() -> bool:
	return line == app.session.line and line.flights.size() == 1 and line.selected == 0 and line.focus == 0 \
		and deck.rate == 0.0 and not deck.busy() and deck._held.is_empty() and _state() == before


func _launch() -> void:
	check("start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	if failed:
		return
	await scene_changed
	await process_frame
	app = current_scene
	await click("AssemblyFloor/Toolbar/Fly")
	await process_frame
	line = app.session.line
	deck = app.panels.Range
	chart = deck.chart
	wide = app.get_node(MAP.trim_suffix("/"))
	plan = wide.get_node("PlanBurn")
	deck.child_entered_tree.connect(_watch)
	# Guide and Pause in one input batch, before the first physical tick.
	for path in ["FlightView/Exterior/Guide", "FlightView/Top/Pause"]:
		_tap(app.get_node(path).get_global_rect().get_center())
	check("guide", [line.control_owner(), deck.rate, line.clock_s], ["ascent", 0.0, 0.0])
	var seconds := 60 if route == "ascent" else 366
	await press(KEY_F3)
	await _type(deck.get_node("Time/Interval"), str(seconds))
	await click("Range/Time/Jump")
	while deck.busy():
		await process_frame
	await press(KEY_F3)
	await _settle()
	var s: Dictionary = line.active().state
	check("primary", [s.name, s.tick, s.hz, s.elapsed_s, line.clock_s, deck.rate],
		["Spire", 120 * seconds, 120, float(seconds), float(seconds), 0.0])
	check("clean", line.burns().snapshot().nodes.is_empty() and not line.burns().active()
		and not deck.pages.current and not chart.visible and not planner and requests.is_empty(), true)
	if route == "ascent":
		check("powered", line.control_owner() == "ascent" and line.computer().active()
			and line.computer().status == "Gravity turn" and s.thrust_n > 0.0, true)
	else:
		check("orbit", line.control_owner() == "manual" and s.phase == "orbit" and s.thrust_n == 0.0, true)


func _arm() -> void:
	await press(KEY_N)
	await _settle()
	check("setup.blank", planner != null and deck.pages.current == planner and not planner.has_burn_edit(), true)
	if failed:
		return
	var ui = planner.ui
	await _type(ui.fields.Epoch, "455")
	await press(KEY_ESCAPE)
	await _type(ui.fields.Forward, "30")
	await press(KEY_ESCAPE)
	await _settle()
	await click(str(app.get_path_to(ui.buttons.Apply)))
	await _settle()
	check("setup.add", [line.burns().snapshot().nodes, planner.selected_id, line.control_owner()],
		[[SAVED], SAVED.id, "manual"])
	await click(str(app.get_path_to(ui.buttons.Arm)))
	await _settle()
	var q: Dictionary = line.burns().snapshot()
	check("setup.waiting", q.nodes == [SAVED] and q.run.get("phase") == "waiting" and q.run.id == SAVED.id
		and q.previous == [[]] and q.next == 2 and q.history.is_empty() and line.control_owner() == "burn"
		and line.clock_s == 366.0 and line.active().state.tick == 43920, true)
	check("setup.commands", requests.map(func(item): return item[0]), ["add", "arm"])
	await press(KEY_ESCAPE)
	await _settle()


func _map() -> bool:
	return not deck.pages.current and chart.is_visible_in_tree() and plan.is_visible_in_tree() \
		and chart.pinned and chart.probe == pin and wide.get_node("Events").event_at_pin() == "AP"


func _clean() -> bool:
	var saved := route == "waiting"
	return planner and deck.pages.current == planner and planner.is_visible_in_tree() \
		and planner.ui.current == "Burn" and planner.ship == line.active() and planner.queue == line.burns() \
		and not planner.has_burn_edit() and planner.ui.read_edit() == planner.editing \
		and planner.reading.armed == saved and planner.selected_id == (SAVED.id if saved else "") \
		and (planner.editing == SAVED if saved else planner.editing.epoch_s == line.clock_s + 60.0)


func _compare() -> void:
	before = _state()
	await press(KEY_M)
	await _settle()
	var model: Label = wide.get_node("Model")
	check("forecast", chart.coast != null and chart.markers.has("AP") and chart._ship == line.active()
		and chart.coast.epoch_s == line.clock_s and model.is_visible_in_tree()
		and model.text.begins_with("If cut now" if route == "ascent" else "Gravity only"), true)
	if failed:
		return
	pin = chart.markers.AP.duplicate(true)
	epoch = chart.coast.epoch_s + pin.time_s
	await click(MAP + "Events/AP")
	await _settle()
	check("pin", _map() and _safe() and pin.time_s > 0.0 and pin.time_s <= chart.end_s, true)
	await press(KEY_N)
	await _settle()
	check("ordinary", _clean() and _safe() and planner.editing.epoch_s != epoch, true)
	if failed:
		return
	await press(KEY_ESCAPE)
	await _settle()
	check("back", _map() and _safe() and not planner.is_visible_in_tree(), true)
	if failed:
		return
	# The disabled button lives in a different part of the map. Exercise
	# its actual rectangle on either build without bypassing the GUI.
	var at := plan.get_global_rect().get_center()
	_move(at)
	await _settle()
	var offered := not plan.disabled and plan.text.begins_with("Plan burn") \
		and plan.accessibility_description == plan.tooltip_text and plan.tooltip_text.contains("draft")
	_button(at, MOUSE_BUTTON_LEFT, true)
	check("down", _map() and _safe() and root.gui_get_hovered_control() == plan
		and plan.is_pressed() == (not plan.disabled), true)
	_button(at, MOUSE_BUTTON_LEFT, false)
	check("open", [offered, deck.pages.current == planner, _safe()], [true, true, true])
	if failed:
		return
	await _inspect()


func _inspect() -> void:
	var ui = planner.ui
	var draft := {"id":"draft", "epoch_s":epoch, "forward_mps":0.0, "outward_mps":0.0, "normal_mps":0.0}
	check("draft", planner.dirty and planner.selected_id.is_empty() and ui.current == "Burn"
		and planner.editing == draft and ui.read_edit() == draft, true)
	# Hold a second press through the first paint. It must never own Add.
	var apply: Button = ui.buttons.Apply
	var painted := []
	apply.draw.connect(func(): painted.append(true), CONNECT_ONE_SHOT)
	var at := apply.get_global_rect().get_center()
	_button(at, MOUSE_BUTTON_LEFT, true)
	check("early", painted.is_empty() and apply.is_visible_in_tree() and not apply.disabled
		and apply.text == "Add burn" and not apply.is_pressed() and _safe(), true)
	await _settle()
	_button(at, MOUSE_BUTTON_LEFT, false)
	check("release", painted == [true] and apply.get_global_rect().has_point(at) and not apply.is_pressed()
		and planner.editing == draft and _safe(), true)
	check("preview", planner.proposed().has(draft) and planner.proposed().size() == 1 + planner.reading.nodes.size()
		and planner.trace.get("ok", false) and planner.plot.marker.get("epoch_s") == epoch, true)
	if route == "waiting":
		check("warning", planner.proposed().has(SAVED) and planner.reading.active_id == SAVED.id
			and ui.labels.guidance.text.contains("T+455.00 s") and ui.labels.guidance.text.contains("apply and disarm"), true)
	if failed:
		return
	var field: LineEdit = ui.fields.Normal
	await _type(field, "1.250")
	draft.normal_mps = 1.25
	check("typed", field.has_focus() and field.text == "1.250" and planner.editing == draft and _safe(), true)
	await press(KEY_ESCAPE)
	await _settle()
	check("blur", not field.has_focus() and deck.pages.current == planner and ui.read_edit() == draft and _safe(), true)
	await press(KEY_ESCAPE)
	await _settle()
	check("pending", _map() and plan.disabled and plan.tooltip_text.contains("Burns (N)")
		and plan.accessibility_description == plan.tooltip_text and _safe(), true)
	_tap(plan.get_global_rect().get_center())
	await _settle()
	check("protected", _map() and planner.editing == draft and field.text == "1.250" and _safe(), true)
	if failed:
		return
	await press(KEY_N)
	await _settle()
	check("retained", deck.pages.current == planner and planner.has_burn_edit() and planner.editing == draft
		and field.text == "1.250" and _safe(), true)
	if not failed:
		await _cancel()


func _cancel() -> void:
	var ui = planner.ui
	if route == "waiting":
		# The saved tick on the time ruler abandons only the local draft.
		var rect: Rect2 = ui.ruler.get_global_rect()
		var scale_x: float = (rect.size.x - 26.0) / planner.span_s
		var x: float = 13.0 + (SAVED.epoch_s - line.clock_s) * scale_x
		var point := rect.position + Vector2(roundf(x), 36.0)
		check("marker", ui.ruler.is_visible_in_tree() and rect.has_point(point)
			and absf(SAVED.epoch_s - epoch) * scale_x > 20.0 and not ui.buttons.Discard.is_visible_in_tree(), true)
		if failed:
			return
		_tap(point)
	else:
		await click(str(app.get_path_to(ui.buttons.Discard)))
	await _settle()
	check("cancel", _clean() and _safe(), true)
	await press(KEY_ESCAPE)
	await _settle()
	check("restored", _map() and not plan.disabled and _safe(), true)
	if failed:
		return
	# A later release on the same coordinates must not survive a trip
	# through the ordinary planner, even if it returns to the same AP.
	var at := plan.get_global_rect().get_center()
	_button(at, MOUSE_BUTTON_LEFT, true)
	check("held", plan.is_pressed() and _map() and _safe(), true)
	await press(KEY_N)
	await _settle()
	check("interrupt", _clean() and _safe(), true)
	await press(KEY_ESCAPE)
	await _settle()
	_button(at, MOUSE_BUTTON_LEFT, false)
	await _settle()
	check("stale", _map() and not plan.disabled and plan.get_global_rect().has_point(at)
		and not planner.has_burn_edit() and not plan.is_pressed() and _safe(), true)


func run() -> void:
	var phase := OS.get_cmdline_user_args()
	if phase.size() != 1 or phase[0] not in ["draft_owner_ascent", "draft_owner_waiting"]:
		quit(2)
		return
	route = phase[0].trim_prefix("draft_owner_")
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	await _launch()
	if not failed and route == "waiting":
		await _arm()
	if not failed:
		await _compare()
	print("DONE ", count)
	quit(1 if failed else 0)
