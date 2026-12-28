extends "res://tests/program.gd"
## A map pin can create a draft without adding a row. Only a deliberate
## discard may make a different pin available again on this empty schedule.
const MAP := "Range/Chart/OrbitalView/"
var deck
var line
var chart
var planner
var plan: Button
var discard: Button
var baseline := {}
var requests := []
var midpoint := {}


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("discard." + id, actual, expected)


func _settle() -> void:
	await process_frame
	await process_frame
	while planner and deck.pages.current == planner and planner.busy():
		await process_frame
	await physics_frame
	await process_frame


func _tap(item: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = item.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)


func _replace(field: LineEdit, text: String) -> void:
	var path := str(app.get_path_to(field))
	await type_digits(path, "")
	await press(KEY_END)
	for i in field.text.length():
		await press(KEY_BACKSPACE)
	if text:
		await type_digits(path, text)
	# The first Escape belongs to the field.
	await press(KEY_ESCAPE)
	await _settle()


func _orbit() -> void:
	check("start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	if failed:
		return
	await scene_changed
	await process_frame
	app = current_scene
	await click("AssemblyFloor/Toolbar/Fly")
	await process_frame
	deck = app.panels.Range
	line = app.session.line
	chart = deck.chart
	# Request and pause guidance in one batch, then use the live clock.
	_tap(app.get_node("FlightView/Exterior/Guide"))
	_tap(app.get_node("FlightView/Top/Pause"))
	check("guide", [line.control_owner(), deck.rate, line.clock_s], ["ascent", 0.0, 0.0])
	await press(KEY_F3)
	await _replace(deck.get_node("Time/Interval"), "366")
	await click("Range/Time/Jump")
	while deck.busy():
		await process_frame
	await press(KEY_F3)
	await press(KEY_M)
	await _settle()
	var s: Dictionary = line.active().state
	check("orbit", [s.name, s.phase, s.tick, s.thrust_n, line.control_owner()], ["Spire", "orbit", 43920, 0.0, "manual"])
	check("map", chart.is_visible_in_tree() and chart.markers.has("AP") and chart.coast.epoch_s == 366.0, true)
	baseline = app.session.snapshot().duplicate(true)
	plan = app.get_node(MAP + "PlanBurn")


func _unchanged(tag: String) -> void:
	var q: Dictionary = line.burns().snapshot()
	check(tag + ".flight", app.session.snapshot() == baseline and line.clock_s == 366.0 and deck.rate == 0.0
		and not deck.busy() and line.control_owner() == "manual" and line.active() == planner.ship, true)
	check(tag + ".queue", line.burns() == planner.queue and q == baseline.line.flights[0].burns and q.next == 1
		and q.nodes.is_empty() and q.history.is_empty() and q.previous.is_empty() and q.run.is_empty(), true)
	check(tag + ".requests", requests, [])


func _fields() -> Array:
	var f: Dictionary = planner.ui.fields
	return [f.Epoch.text, f.Forward.text, f.Outward.text, f.Normal.text]


func _visible() -> bool:
	return discard != null and discard.is_visible_in_tree() and not discard.disabled


func _clean(tag: String) -> void:
	var ui = planner.ui
	check(tag + ".editor", deck.pages.current == planner and ui.current == "Burn" and planner.selected_id.is_empty()
		and not planner.has_burn_edit() and not planner.dirty and planner.warning.is_empty() and planner.proposed().is_empty(), true)
	check(tag + ".raw", _fields(), ["426.0", "0.0", "0.0", "0.0"])
	check(tag + ".values", planner.editing == ui.read_edit() and planner.editing.epoch_s == 426.0
		and planner.editing.forward_mps == 0.0 and planner.editing.outward_mps == 0.0 and planner.editing.normal_mps == 0.0, true)
	check(tag + ".forecast", planner.trace.get("ok", false) and planner.trace.nodes.is_empty() and planner.trace.fuel_kg == 0.0
		and planner.plot.result == planner.trace and planner.plot.marker.is_empty() and planner.plot.handles.is_empty(), true)
	check(tag + ".controls", (not discard or not discard.is_visible_in_tree()) and ui.buttons.Remove.is_visible_in_tree()
		and ui.buttons.Remove.disabled and ui.buttons.Arm.disabled and ui.buttons.Apply.text == "Add burn", true)
	_unchanged(tag)


func _pin_draft(tag: String, epoch: float) -> void:
	check(tag + ".open", deck.pages.current == planner and planner.is_visible_in_tree() and planner.dirty
		and planner.has_burn_edit() and planner.ui.current == "Burn" and planner.selected_id.is_empty(), true)
	check(tag + ".exact", [planner.editing.epoch_s, planner.ui.number("Epoch")], [epoch, epoch])
	check(tag + ".marker", planner.plot.marker.get("id") == "draft" and planner.plot.marker.get("epoch_s") == epoch
		and planner.trace.nodes.size() == 1, true)


func _retain(tag: String, ruler: Control = null) -> void:
	var raw := _fields()
	var draft: Dictionary = planner.editing.duplicate()
	await press(KEY_ESCAPE)
	await _settle()
	if ruler:
		_tap(ruler)
		await _settle()
	check(tag + ".blocked", not deck.pages.current and not planner.is_visible_in_tree()
		and chart.pinned and chart.probe == midpoint and plan.is_visible_in_tree()
		and plan.disabled and plan.tooltip_text.contains("Burns (N)") and plan.accessibility_description == plan.tooltip_text, true)
	_tap(plan)
	await _settle()
	check(tag + ".protected", not deck.pages.current and planner.editing == draft and _fields() == raw, true)
	await press(KEY_N)
	await _settle()
	check(tag + ".retained", deck.pages.current == planner and planner.has_burn_edit() and planner.editing == draft
		and _fields() == raw and chart.probe == midpoint, true)
	_unchanged(tag)


func _map_route() -> void:
	var ruler: Control = app.get_node(MAP + "Ruler")
	_tap(ruler)
	await _settle()
	midpoint = chart.probe.duplicate(true)
	var epoch: float = chart.coast.epoch_s + chart.end_s * 0.5
	check("midpoint.initial", chart.pinned and midpoint.get("time_s") == chart.end_s * 0.5
		and plan.is_visible_in_tree() and not plan.disabled, true)
	await click(MAP + "Events/AP")
	await _settle()
	var high: float = chart.coast.epoch_s + chart.markers.AP.time_s
	check("ap.distinct", chart.pinned and chart.probe == chart.markers.AP and not plan.disabled and high != epoch, true)
	await press(KEY_N)
	await _settle()
	planner = deck.pages.current
	check("ordinary.open", planner != null and planner.name == "Planner", true)
	if failed:
		return
	planner.command_requested.connect(func(id, args): requests.append([id, args.duplicate(true)]))
	planner.advance.connect(func(seconds): requests.append(["advance", seconds]))
	planner.play_requested.connect(func(enabled): requests.append(["play", enabled]))
	discard = planner.ui.buttons.get("Discard")
	_clean("ordinary")
	await press(KEY_ESCAPE)
	await _settle()
	await click(MAP + "PlanBurn")
	await _settle()
	_pin_draft("ap", high)
	await _retain("ap", ruler)
	await capture("discard_pending")
	discard = planner.ui.buttons.get("Discard")
	check("ap.discard_visible", _visible(), true)
	if failed:
		return
	var remove: Button = planner.ui.buttons.Remove
	check("ap.owner", discard != remove and discard.name == "Discard" and discard.text.contains("Discard")
		and not remove.is_visible_in_tree() and discard.get_global_rect() == remove.get_global_rect(), true)
	await click(str(app.get_path_to(discard)))
	await _settle()
	_clean("cleared")
	await capture("discard_cleared")
	await press(KEY_ESCAPE)
	await _settle()
	check("midpoint.offered", not deck.pages.current and chart.pinned and chart.probe == midpoint
		and plan.is_visible_in_tree() and not plan.disabled and plan.text.begins_with("Plan burn"), true)
	if failed:
		return
	await click(MAP + "PlanBurn")
	await _settle()
	_pin_draft("midpoint", epoch)
	_unchanged("midpoint")


func _field_routes() -> void:
	var forward: LineEdit = planner.ui.fields.Forward
	await _replace(forward, "1.250")
	check("typed.input", deck.pages.current == planner and not forward.has_focus() and forward.text == "1.250"
		and planner.editing.forward_mps == 1.25 and planner.trace.fuel_kg > 0.0, true)
	await _retain("typed")
	# Walk the actual tab cycle, never confirm a different control.
	var seen := []
	while root.gui_get_focus_owner() not in seen:
		seen.append(root.gui_get_focus_owner())
		await press(KEY_TAB)
		if discard.has_focus(true):
			break
	check("typed.focus", _visible() and discard.has_focus(true) and root.gui_get_focus_owner() == discard, true)
	if failed:
		return
	await press(KEY_ENTER)
	await _settle()
	_clean("keyboard")
	if failed:
		return
	# The numeric draft is still pristine. The empty literal alone is pending.
	await _replace(forward, "")
	check("blank.input", deck.pages.current == planner and not forward.has_focus() and forward.text.is_empty()
		and planner.has_burn_edit() and planner.ui.read_edit().is_empty() and not planner.warning.is_empty(), true)
	await _retain("blank")
	check("blank.visible", _visible(), true)
	if failed:
		return
	await click(str(app.get_path_to(discard)))
	await _settle()
	_clean("blank_reset")


func _scheduled() -> void:
	# Only these deliberate actions should consume an ID and edit the queue.
	var ui = planner.ui
	await _replace(ui.fields.Forward, "1.250")
	await click(str(app.get_path_to(ui.buttons.Apply)))
	await _settle()
	var expected := baseline.duplicate(true)
	var q: Dictionary = expected.line.flights[0].burns
	q.nodes = [{"id":"node-1", "epoch_s":426.0, "forward_mps":1.25, "outward_mps":0.0, "normal_mps":0.0}]
	q.next = 2
	q.previous = [[]]
	q.status = "Draft"
	check("saved.row", app.session.snapshot() == expected and planner.selected_id == "node-1"
		and ui.buttons.Apply.text == "Update burn" and not planner.has_burn_edit(), true)
	check("saved.remove", ui.buttons.Remove.is_visible_in_tree() and not ui.buttons.Remove.disabled
		and not discard.is_visible_in_tree(), true)
	await _replace(ui.fields.Forward, "2")
	check("saved.edit", planner.has_burn_edit() and ui.buttons.Remove.is_visible_in_tree()
		and not discard.is_visible_in_tree() and app.session.snapshot() == expected, true)
	await click(str(app.get_path_to(ui.buttons.Undo)))
	await _settle()
	var undone := baseline.duplicate(true)
	undone.line.flights[0].burns.next = 2
	check("saved.undo", app.session.snapshot() == undone and not planner.has_burn_edit() and ui.buttons.Remove.disabled
		and not discard.is_visible_in_tree() and line.control_owner() == "manual" and deck.rate == 0.0, true)
	check("saved.commands", requests.map(func(item): return item[0]), ["add", "undo"])


func _playing() -> void:
	# Frozen forecasts normally stay visible during Play. A discarded
	# marker would let its old handle steer the replacement draft.
	var ui = planner.ui
	_tap(ui.ruler)
	await _settle()
	var epoch: float = planner.editing.epoch_s
	var queue: Dictionary = line.burns().snapshot()
	await click(str(app.get_path_to(ui.buttons.Play)))
	await _settle()
	check("play.ready", planner.running and deck.rate == 1.0 and line.clock_s > 366.0 and _visible()
		and planner.plot.marker.get("epoch_s") == epoch and not planner.plot.handles.is_empty(), true)
	if failed:
		return
	var instant: Dictionary = app.session.snapshot()
	var now: float = planner.reading.now_s
	_tap(discard)
	check("play.instant", app.session.snapshot() == instant and deck.rate == 1.0
		and not planner.has_burn_edit() and planner.editing.epoch_s == now + 60.0, true)
	check("play.controls", planner.plot.marker.is_empty() and planner.plot.handles.is_empty(), true)
	await _settle()
	check("play.frozen", planner.trace.is_empty() and planner.plot.result.is_empty()
		and line.burns().snapshot() == queue and not _visible(), true)
	await click(str(app.get_path_to(ui.buttons.Play)))
	await _settle()
	check("play.pause", not planner.running and deck.rate == 0.0 and not planner.has_burn_edit()
		and planner.trace.get("ok", false) and planner.trace.nodes.is_empty() and planner.plot.handles.is_empty()
		and line.burns().snapshot() == queue and line.control_owner() == "manual", true)
	check("play.commands", requests.slice(2), [["play", true], ["play", false]])


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	await _orbit()
	if not failed:
		await _map_route()
	if not failed:
		await _field_routes()
	if not failed:
		await _scheduled()
	if not failed:
		await _playing()
	print("DONE ", count)
	quit(1 if failed else 0)
