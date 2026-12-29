extends "res://tests/orbital_view.gd"
## Use the real expanded chart, the flight planner and the same range clock.
const ACTION := "res://client/sandbox/orbit_plan/action.gd"
const Deck = preload("res://client/flightline/deck.gd")
# The isolated host leaves the top strip free. Keep the stock forecast intact.
const AREA := Rect2(664, 9, 169, 38)
var line
var action
var planner


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://map-burn.json"
	root.add_child(app)
	line = app.session.line
	check("map_burn.delay", line.advance(137.25), true)
	check("map_burn.pair", line.rehearse() and line.berth("end"), true)
	check("map_burn.advance", line.advance(12.03125), true)
	app.show_page("Range")
	deck = app.panels.Range
	chart = deck.chart
	await process_frame
	_key(KEY_M)
	wide = load(VIEW).new()
	wide.mount(deck)
	wide.activate()
	app.nav.hide()
	for node in deck.get_children():
		if node is Control and node.visible and node != chart:
			node.hide()
	check("map_burn.optional", wide.get_node_or_null("PlanBurn") == null, true)
	if ResourceLoader.exists(ACTION):
		action = load(ACTION).new()
		action.mount(wide, deck, AREA)
		action.mount(wide, deck, AREA)
	await _refresh_help()
	check("map_burn.vessel", line.active().state.elapsed_s, 12.03125)
	check("map_burn.shared", line.clock_s, 149.28125)
	if action:
		await _before_pin()
	await _proposal()
	if action and planner:
		await _return_and_edit()
		await _scheduled()
		await _other_flights()
	check("map_burn.no_save", not FileAccess.file_exists(app.slot + ".workshop"), true)
	app.queue_free()
	await process_frame
	if ResourceLoader.exists(ACTION):
		await _transfer_fields()
		await _changed_queue()
		await _schedule_changes()
		await _proposal_after_flight()
		for mode in ["wide_visit", "detail_visit", "detail_wait", "detail_step", "wide_space",
				"detail_space", "wide_live", "wide_path_live", "detail_path_live"]:
			await _pin_clock(mode)
		await _small_pin()
	print("DONE ", count)
	quit(1 if failed else 0)


func _joy(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)


func _edge(key: Key, down: bool, modifier := "") -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = down
	if modifier:
		event.set(modifier, true)
	root.push_input(event, true)


func _blocked(tag: String) -> void:
	var before: Dictionary = app.session.snapshot()
	action.refresh()
	check("map_burn.disabled." + tag, action.disabled and not action.tooltip_text.is_empty()
		and action.accessibility_description == action.tooltip_text, true)
	# Also exercise a late signal after focus, page or authority changed.
	action.pressed.emit()
	check("map_burn.reject." + tag, deck.pages.current == null and app.session.snapshot() == before, true)


func _before_pin() -> void:
	check("map_burn.attached", action == wide.get_node("PlanBurn") and action.is_visible_in_tree(), true)
	check("map_burn.layout", action.get_rect() == AREA and not AREA.intersects(wide.plot_rect)
		and not AREA.intersects(wide.ruler_rect), true)
	_blocked("empty")
	_move(_point(chart.end_s * 0.27))
	check("map_burn.hover", not chart.probe.is_empty() and not chart.pinned, true)
	_blocked("hover")
	var start := Vector2(wide.ruler_rect.position.x, wide.ruler_rect.get_center().y)
	_tap(start)
	check("map_burn.zero", chart.pinned and chart.probe.time_s == 0.0, true)
	_blocked("zero")
	_tap(start + Vector2(86, 0))
	await _refresh_help()
	check("map_burn.ready", not action.disabled and action.text == "Plan burn"
		and action.accessibility_name == action.text and action.tooltip_text.contains("draft")
		and action.accessibility_description == action.tooltip_text, true)
	var before: Dictionary = app.session.snapshot()
	action.grab_focus()
	for modifier in ["ctrl_pressed", "alt_pressed", "meta_pressed", "shift_pressed"]:
		for down in [true, false]:
			_edge(KEY_ENTER, down, modifier)
		check("map_burn.guard." + modifier, action.has_focus() and deck.pages.current == null
			and app.session.snapshot() == before, true)
	_edge(KEY_W, true)
	check("map_burn.pitch", line.active().state.controls.pitch, 1.0)
	_blocked("steering")
	_edge(KEY_W, false, "ctrl_pressed")
	check("map_burn.release", line.active().state.controls.pitch, 0.0)
	deck.set_speed(1.0)
	_blocked("running")
	check("map_burn.rate", deck.rate, 1.0)
	deck.advance(4.0)
	_blocked("jump")
	check("map_burn.goal", deck.busy(), true)
	deck.pause()
	deck.get_node("Flights").pressed.emit()
	_blocked("report")
	_key(KEY_ESCAPE)
	check("map_burn.report_closed", not deck.get_node("Report").visible, true)
	_key(KEY_M)
	_blocked("exterior")
	_key(KEY_M)
	check("map_burn.map_back", wide.is_visible_in_tree(), true)
	# Focus changes before the chart is redrawn.
	check("map_burn.switch", line.select(1), true)
	_blocked("other")
	check("map_burn.restore", line.select(0), true)
	var coast = chart.coast
	chart.coast = null
	_blocked("missing")
	chart.coast = coast


func _proposal() -> void:
	var before: Dictionary = app.session.snapshot()
	_tap(wide.ruler_rect.get_center() + Vector2(119, 0))
	await _refresh_help()
	check("map_burn.pinned", chart.pinned and chart.probe.time_s > 60.0, true)
	# A partial tick advances the displayed clock, but its position is still
	# the last solved one. Both forecasts use the last completed tick.
	var state: Dictionary = line.active().state
	var solved: float = state.tick / float(state.hz)
	check("map_burn.solved", chart.coast.epoch_s == solved and solved < state.elapsed_s, true)
	var epoch: float = solved + chart.probe.time_s
	if action:
		await capture("map_burn_pin")
		_tap(action.get_global_rect().get_center())
	else:
		# Existing independent route offers its own default epoch.
		_key(KEY_N)
	planner = deck.pages.current
	check("map_burn.planner", planner != null and planner.name == "Planner", true)
	if not planner:
		return
	print("Map pin ", String.num(chart.probe.time_s, 16), " s from solved T+", solved,
		" s. Expected ", String.num(epoch, 16), " s, offered ", String.num(planner.editing.epoch_s, 16), " s.")
	check("map_burn.epoch", planner.editing.epoch_s, epoch)
	check("map_burn.unsaved", planner.dirty, true)
	check("map_burn.field", planner.ui.number("Epoch"), epoch)
	check("map_burn.unchanged", app.session.snapshot() == before, true)
	check("map_burn.zero_delta", planner.editing == {"id":"draft", "epoch_s":epoch,
		"forward_mps":0.0, "outward_mps":0.0, "normal_mps":0.0}, true)
	check("map_burn.no_command", line.control_owner() == "manual" and line.burns().snapshot().nodes.is_empty()
		and planner.ui.buttons.Arm.disabled and deck.rate == 0.0, true)
	await _refresh_help()
	check("map_burn.visible", planner.ui.current == "Burn" and planner.ui.labels.delta.text.contains("Unapplied")
		and planner.ui.buttons.Apply.text == "Add burn", true)
	await capture("map_burn_proposal")


func _return_and_edit() -> void:
	var before: Dictionary = app.session.snapshot()
	var sample: Dictionary = chart.probe.duplicate(true)
	var pose := [chart.zoom, chart.tracking, chart._pan, chart._spin]
	var draft: Dictionary = planner.editing
	var trace: Dictionary = planner.trace
	# A second Plan burn should show its editor even if a different tab
	# was last visited. Preserve that tab's unsubmitted inputs too.
	_tap(planner.ui.buttons.Target.get_global_rect().get_center())
	var depart: LineEdit = planner.ui.fields.Depart
	depart.grab_focus()
	depart.select_all()
	await _type_number("345.250")
	_key(KEY_ESCAPE)
	check("map_burn.target", planner.ui.current == "Target" and depart.text == "345.250", true)
	_key(KEY_ESCAPE)
	await _refresh_help()
	check("map_burn.chart", chart.is_visible_in_tree() and chart.pinned and chart.probe == sample
		and pose == [chart.zoom, chart.tracking, chart._pan, chart._spin], true)
	# Releasing outside cancels the pointer press. A later keyboard request
	# must use a newly pinned sample even at exactly the same position.
	var at: Vector2 = action.get_global_rect().get_center()
	_button(at, MOUSE_BUTTON_LEFT, true)
	_move(at - Vector2(222, 0), Vector2(-222, 0), MOUSE_BUTTON_MASK_LEFT)
	_button(at - Vector2(222, 0), MOUSE_BUTTON_LEFT, false)
	check("map_burn.cancelled_press", deck.pages.current == null, true)
	_tap(wide.ruler_rect.get_center() + Vector2(119, 0))
	await _refresh_help()
	wide.get_node("Fit").grab_focus()
	_key(KEY_TAB)
	check("map_burn.tab", action.has_focus() and not action.disabled, true)
	_key(KEY_ENTER)
	check("map_burn.first_enter", deck.pages.current == planner, true)
	_key(KEY_ENTER)
	check("map_burn.enter", deck.pages.current == planner and is_same(planner.editing, draft), true)
	check("map_burn.second_enter", app.session.snapshot() == before and planner.dirty, true)
	await _refresh_help()
	check("map_burn.return_tab", planner.ui.current == "Burn" and planner.ui.fields.Epoch.is_visible_in_tree(), true)
	check("map_burn.reused", is_same(planner.trace, trace) and depart.text == "345.250", true)
	# Exercise the remaining inputs from Burn even on a broken return.
	if planner.ui.current != "Burn":
		_tap(planner.ui.buttons.Burn.get_global_rect().get_center())
	_key(KEY_ESCAPE)
	await _refresh_help()
	wide.get_node("Frame").grab_focus()
	_joy(JOY_BUTTON_DPAD_UP)
	check("map_burn.dpad", action.has_focus(), true)
	_joy(JOY_BUTTON_A)
	check("map_burn.controller", deck.pages.current == planner and is_same(planner.editing, draft)
		and app.session.snapshot() == before, true)
	_key(KEY_ESCAPE)
	await _refresh_help()
	action.grab_focus()
	_key(KEY_SPACE)
	check("map_burn.space", deck.pages.current == planner and deck.rate == 0.0
		and app.session.snapshot() == before, true)
	var forward: LineEdit = planner.ui.fields.Forward
	# Preserve an unfinished entry even when the numeric model still says zero.
	forward.grab_focus()
	forward.select_all()
	_key(KEY_BACKSPACE)
	check("map_burn.incomplete", forward.text, "")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_blocked("incomplete")
	check("map_burn.keep_text", forward.text == "" and is_same(planner.editing, draft), true)
	_key(KEY_N)
	forward.grab_focus()
	await _type_number("13.75")
	check("map_burn.edited", planner.editing.forward_mps, 13.75)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_tap(wide.ruler_rect.get_center())
	_blocked("draft")
	check("map_burn.queue.stable", action.tooltip_text.contains("review") and not action.tooltip_text.contains("discard"), true)
	check("map_burn.keep_value", planner.editing.forward_mps == 13.75 and planner.dirty
		and forward.text == "13.75" and app.session.snapshot() == before, true)
	check("map_burn.peer", line.select(1), true)
	deck.refresh()
	_tap(wide.ruler_rect.get_center())
	await _refresh_help()
	_blocked("peer_draft")
	# The original switch and pin ran in one frame. Let the action see
	# this craft's own forecast before testing the pending edit guidance.
	_tap(wide.ruler_rect.get_center())
	await _refresh_help()
	check("map_burn.peer_advice", _return_hint(), true)
	check("map_burn.peer_kept", planner.ship != line.active() and planner.editing.forward_mps == 13.75, true)
	check("map_burn.own", line.select(0), true)
	deck.refresh()
	var apply: Button = planner.ui.buttons.Apply
	var draws := []
	apply.draw.connect(func(): draws.append(true), CONNECT_ONE_SHOT)
	var frame := Engine.get_process_frames()
	_key(KEY_N)
	check("map_burn.pending", deck.pages.current == planner and planner.dirty
		and planner.ui.fields.Forward.text == "13.75" and app.session.snapshot() == before, true)
	# Reopening a typed draft must not commit it in the same input batch.
	# _scheduled repeats this click once the pilot has seen Add burn.
	var rect := apply.get_global_rect()
	var edit: Dictionary = planner.editing.duplicate(true)
	var focus := root.gui_get_focus_owner()
	var edges := []
	var down := func(): edges.append("down")
	var request := func(cmd, _args): edges.append(cmd)
	apply.button_down.connect(down)
	planner.command_requested.connect(request)
	_tap(rect.get_center())
	check("map_burn.reopen.early", Engine.get_process_frames() == frame and draws.is_empty()
		and apply.is_visible_in_tree() and not apply.disabled and apply.text == "Add burn", true)
	var retained := func():
		return edges.is_empty() and not apply.is_pressed() and app.session.snapshot() == before \
			and line.control_owner() == "manual" and deck.rate == 0.0 and planner.dirty \
			and planner.editing == edit and edit.forward_mps == 13.75 and forward.text == "13.75"
	check("map_burn.reopen.retained", retained.call() and root.gui_get_focus_owner() == focus, true)
	await _refresh_help()
	check("map_burn.reopen.drawn", draws == [true] and retained.call() and apply.is_visible_in_tree()
		and not apply.disabled and apply.get_global_rect() == rect, true)
	apply.button_down.disconnect(down)
	planner.command_requested.disconnect(request)


func _type_number(value: String) -> void:
	for token in value:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = token.unicode_at(0)
			event.unicode = event.keycode
			event.pressed = down
			root.push_input(event, true)
	await process_frame


func _return_hint() -> bool:
	var advice: String = action.tooltip_text
	return action.accessibility_description == advice and advice.contains("%02d" % line.flights[0].id) \
		and advice.contains("Plover") and advice.find("Plover") < advice.find("Burns (N)") and advice.contains("before")


func _switch_flight(index: int) -> void:
	deck.get_node("Flights").pressed.emit()
	_tap(deck.get_node("Report/Focus%d" % index).get_global_rect().get_center())
	await _refresh_help()
	_tap(Vector2(900, 721))
	await _refresh_help()


func _replace_text(field: LineEdit, value: String) -> void:
	field.grab_focus()
	field.select_all()
	await _type_number(value)
	_key(KEY_ESCAPE)


func _mount_map(workshop) -> void:
	deck = Deck.new()
	root.add_child(deck)
	deck.present(workshop)
	chart = deck.chart
	await process_frame
	_key(KEY_M)
	wide = load(VIEW).new()
	wide.mount(deck)
	wide.activate()
	for node in deck.get_children():
		if node is Control and node.visible and node != chart:
			node.hide()
	action = load(ACTION).new()
	action.mount(wide, deck, AREA)


func _transfer_fields() -> void:
	# Fresh desk. No pending burn, submitted transfer or scheduled node can
	# account for the guard on any one of these unsubmitted fields.
	var workshop := Deck.Workshop.new()
	line = workshop.line
	check("map_burn.transfer.pair", line.advance(137.25) and line.rehearse()
		and line.berth("end") and line.advance(12.03125), true)
	await _mount_map(workshop)
	_tap(Vector2(900, 721))
	await _refresh_help()
	var original: Dictionary = workshop.snapshot()
	var target := {"Depart":["345.250", ".", "72.031250"], "Duration":["765.010", "."], "Horizon":["4321.000", "."]}
	for id in target:
		for i in target[id].size():
			var value: String = target[id][i]
			var tag: String = "map_burn.transfer." + id + [".number", ".partial", ".spelling"][i]
			_key(KEY_N)
			await _refresh_help()
			planner = deck.pages.current
			_tap(planner.ui.buttons.Target.get_global_rect().get_center())
			var field: LineEdit = planner.ui.fields[id]
			var initial := field.text
			await _replace_text(field, value)
			check(tag + ".input", field.text == value and not planner.dirty and not planner.solution, true)
			_key(KEY_ESCAPE)
			await _refresh_help()
			check(tag + ".same", not action.disabled and planner.ship == line.active(), true)
			await _switch_flight(1)
			var peer: Dictionary = workshop.snapshot()
			check(tag + ".guard", line.active().state.name == "Beacon House" and chart.pinned
				and action.disabled and _return_hint(), true)
			_tap(action.get_global_rect().get_center())
			action.pressed.emit()
			check(tag + ".blocked", deck.pages.current == null and planner.ship != line.active()
				and peer == workshop.snapshot() and deck.rate == 0.0, true)
			if deck.pages.current:
				_key(KEY_ESCAPE)
			# Follow the advice and confirm that returning first makes N safe.
			await _switch_flight(0)
			_key(KEY_N)
			await _refresh_help()
			check(tag + ".kept", field.text, value)
			check(tag + ".source", planner.ship == line.active() and line.active().state.name == "Plover"
				and original == workshop.snapshot(), true)
			_tap(planner.ui.buttons.Target.get_global_rect().get_center())
			await _replace_text(field, initial)
			_key(KEY_ESCAPE)
			await _refresh_help()
	# Step survives a desk reset. This edit alone must not lock another flight.
	_key(KEY_N)
	await _replace_text(planner.ui.fields.Interval, "12.340")
	# Time can pass with a clean planner. The old Departure default remains
	# unchanged even when it is no longer 60 seconds ahead of the clock.
	check("map_burn.transfer.tick", line.advance(0.125), true)
	deck.refresh()
	await _refresh_help()
	_key(KEY_ESCAPE)
	await _switch_flight(1)
	var flight: Dictionary = workshop.snapshot()
	var epoch: float = chart.coast.epoch_s + chart.probe.time_s
	check("map_burn.transfer.clean", not action.disabled and not planner.dirty, true)
	_tap(action.get_global_rect().get_center())
	check("map_burn.transfer.open", deck.pages.current == planner and planner.ship == line.active()
		and planner.dirty and planner.editing.epoch_s == epoch and planner.ui.fields.Interval.text == "12.340", true)
	check("map_burn.transfer.unchanged", workshop.snapshot() == flight and deck.rate == 0.0, true)
	_key(KEY_ESCAPE)
	check("map_burn.transfer.retire", line.retire(1), true)
	deck.refresh()
	await _refresh_help()
	_tap(Vector2(900, 721))
	await _refresh_help()
	check("map_burn.transfer.unavailable", action.disabled and action.tooltip_text.contains("unavailable")
		and action.tooltip_text.contains("discard") and action.tooltip_text == action.accessibility_description, true)
	deck.queue_free()
	await process_frame


func _waiting(row: Dictionary) -> void:
	var flight: Dictionary = app.session.snapshot()
	var queue = line.burns()
	var epoch: float = chart.coast.epoch_s + chart.probe.time_s
	await _refresh_help()
	check("map_burn.waiting.source", chart.pinned and chart.probe.time_s > 0.0 and epoch != row.epoch_s
		and deck.rate == 0.0 and not deck.busy() and deck._held.is_empty() and queue.snapshot().run.get("phase") == "waiting"
		and planner.ship == line.active() and planner.queue == queue and not planner.has_burn_edit(), true)
	check("map_burn.waiting.offer", action.is_visible_in_tree() and not action.disabled
		and action.tooltip_text.contains("draft") and action.accessibility_description == action.tooltip_text, true)
	_tap(action.get_global_rect().get_center())
	check("map_burn.waiting.draft", deck.pages.current == planner and planner.dirty and planner.selected_id.is_empty()
		and planner.editing.epoch_s == epoch and planner.ui.number("Epoch") == epoch and planner.proposed().has(row)
		and line.control_owner() == "burn" and app.session.snapshot() == flight, true)
	# Return to the saved tick without applying the draft or disarming.
	if deck.pages.current == planner:
		await _refresh_help()
		var ruler: Rect2 = planner.ui.ruler.get_global_rect()
		var fraction: float = (row.epoch_s - planner.reading.now_s) / planner.span_s
		_tap(ruler.position + Vector2(13.0 + (ruler.size.x - 26.0) * fraction, 36.0))
		_key(KEY_ESCAPE)
	check("map_burn.waiting.restore", not deck.pages.current and not planner.has_burn_edit()
		and planner.selected_id == row.id and planner.editing == row and planner.ui.fields.Depart.text == "345.250"
		and queue.active() and line.control_owner() == "burn" and app.session.snapshot() == flight, true)


func _scheduled() -> void:
	# Only an explicit Add burn can change the schedule.
	var before: Dictionary = app.session.library.snapshot()
	var epoch: float = planner.editing.epoch_s
	_tap(planner.ui.buttons.Apply.get_global_rect().get_center())
	var queue = line.burns()
	var nodes: Array = queue.snapshot().nodes
	check("map_burn.apply", nodes.size() == 1 and nodes[0].epoch_s == epoch
		and nodes[0].forward_mps == 13.75 and not planner.dirty and not queue.active(), true)
	_tap(planner.ui.buttons.Arm.get_global_rect().get_center())
	_key(KEY_ESCAPE)
	check("map_burn.arm", queue.active() and line.control_owner() == "burn", true)
	_tap(wide.ruler_rect.get_center())
	await _waiting(nodes[0])
	check("map_burn.disarm", line.burn("cancel"), true)
	deck.refresh()
	# A clock update changes the coast. Chart retains the selected *delay*.
	var coast = chart.coast
	var pin: Vector2 = wide.ruler_rect.get_center() - Vector2(518, 0)
	_tap(pin)
	await _refresh_help()
	check("map_burn.old_ready", not action.disabled, true)
	check("map_burn.next_tick", line.advance(0.125), true)
	_blocked("before_refresh")
	deck.refresh()
	check("map_burn.retained", chart.pinned and chart.coast != coast, true)
	_blocked("expired")
	_tap(pin)
	await _refresh_help()
	check("map_burn.repin", not action.disabled, true)
	var flight: Dictionary = app.session.snapshot()
	var next: float = chart.coast.epoch_s + chart.probe.time_s
	action.grab_focus()
	_key(KEY_KP_ENTER)
	check("map_burn.keypad", deck.pages.current == planner and planner.dirty
		and planner.editing.epoch_s == next and planner.selected_id == "", true)
	print("Second actual pin ", String.num(next, 20), " editor ", planner.ui.fields.Epoch.text,
		" parsed ", String.num(planner.ui.number("Epoch"), 20))
	check("map_burn.precision", planner.ui.number("Epoch"), next)
	check("map_burn.proposed", planner.proposed().size() == 2 and queue.snapshot().nodes == nodes
		and not queue.active() and app.session.snapshot() == flight, true)
	# The numeric edit can equal the saved value while a person is still
	# typing. An added trailing zero belongs to that pending text.
	planner.pick_node(nodes[0].id)
	var forward: LineEdit = planner.ui.fields.Forward
	forward.grab_focus()
	_key(KEY_END)
	await _type_number("0")
	check("map_burn.literal", not planner.dirty and forward.text == "13.750", true)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_blocked("literal")
	check("map_burn.literal_kept", forward.text == "13.750" and planner.selected_id == nodes[0].id, true)
	if deck.pages.current:
		_key(KEY_ESCAPE)
	check("map_burn.library", app.session.library.snapshot() == before, true)


func _other_flights() -> void:
	check("map_burn.rollout", app.session.rollout(), true)
	deck.refresh()
	_blocked("ground")
	check("map_burn.guidance", line.guide(150000.0) and line.advance(3.0), true)
	deck.refresh()
	_tap(wide.ruler_rect.get_center())
	check("map_burn.powered", chart.pinned and line.control_owner() == "ascent", true)
	_blocked("ascent")
	# The guided Spire cannot replace the Plover editor's pending literals.
	check("map_burn.ascent.pending", _return_hint() and planner.ship == line.flights[0].bodies[0]
		and planner.queue == line.flights[0].burns and planner.ui.fields.Forward.text == "13.750"
		and planner.ui.fields.Depart.text == "345.250" and not deck.pages.current, true)
	check("map_burn.separate", line.command("manual") and line.command("stage") and line.advance(0.125), true)
	check("map_burn.detached", line.select(line.selected, 1), true)
	deck.refresh()
	_tap(wide.ruler_rect.get_center())
	check("map_burn.stage", chart.pinned and line.burns() == null, true)
	_blocked("stage")
	check("map_burn.stage.primary", line.control_owner() == "detached" and action.tooltip_text.contains("primary vehicle"), true)


func _changed_queue() -> void:
	var workshop := Deck.Workshop.new()
	line = workshop.line
	check("map_burn.queue.orbit", workshop.rollout() and line.guide(150000.0) and line.advance_to(366.0), true)
	var burn := {"epoch_s":455.0, "forward_mps":30.0, "outward_mps":0.0, "normal_mps":0.0}
	check("map_burn.queue.arm", line.burn("add", burn) and line.burn("arm"), true)
	await _mount_map(workshop)
	_key(KEY_N)
	await _refresh_help()
	planner = deck.pages.current
	_tap(planner.ui.buttons.NewBurn.get_global_rect().get_center())
	await _replace_text(planner.ui.fields.Epoch, "580")
	await _replace_text(planner.ui.fields.Forward, "12.750")
	_key(KEY_ESCAPE)
	check("map_burn.queue.draft", planner.dirty and planner.editing.epoch_s == 580.0
		and planner.editing.forward_mps == 12.75 and planner.reading.nodes.size() == 1, true)
	check("map_burn.queue.flown", line.advance_to(476.0) and line.control_owner() == "manual"
		and line.burns().snapshot().nodes.is_empty(), true)
	deck.refresh()
	await _refresh_help()
	_tap(wide.ruler_rect.get_center())
	await _refresh_help()
	var before := workshop.snapshot()
	action.pressed.emit()
	check("map_burn.queue.guard", action.disabled and deck.pages.current == null
		and planner.ui.fields.Forward.text == "12.750" and workshop.snapshot() == before, true)
	var hint: String = action.tooltip_text
	check("map_burn.queue.warning", hint.contains("queue changed") and hint.contains("review") and not hint.contains("discard")
		and action.accessibility_description == hint, true)
	# Exercise the exact shortcut the hint describes on this disposable draft.
	_key(KEY_N)
	check("map_burn.queue.reload", [deck.pages.current == planner, planner.dirty, planner.ui.number("Forward"),
		planner.ui.number("Epoch"), workshop.snapshot() == before], [true, true, 12.75, 580.0, true])
	check("map_burn.queue.literal", [planner.ui.fields.Forward.text, planner.ui.fields.Epoch.text], ["12.750", "580"])
	check("map_burn.queue.consumed", planner.selected_id.is_empty() and line.burns().snapshot().nodes.is_empty(), true)
	deck.queue_free()
	await process_frame


func _burn_button(id: String) -> void:
	_tap(planner.ui.buttons[id].get_global_rect().get_center())
	await _refresh_help()


func _schedule_changes() -> void:
	# Arm a real maneuver. After completion the closed desk still shows
	# the old schedule until the player goes back to it.
	var seed := Deck.Workshop.new()
	var range_line = seed.line
	check("map_burn.changed.orbit", seed.rollout() and range_line.guide(150000.0)
		and range_line.advance_to(366.0) and range_line.rehearse()
		and range_line.berth("end") and range_line.select(0), true)
	var saved: Dictionary = seed.snapshot()
	for mode in ["draft", "blank", "spelling", "target", "clean", "cancel"]:
		var tag: String = "map_burn.changed." + mode
		var workshop := Deck.Workshop.new()
		check(tag + ".seed", workshop.restore(saved.duplicate(true)), true)
		line = workshop.line
		await _mount_map(workshop)
		_tap(wide.ruler_rect.get_center())
		await _refresh_help()
		_key(KEY_N)
		await _refresh_help()
		planner = deck.pages.current
		await _replace_text(planner.ui.fields.Epoch, "455")
		await _replace_text(planner.ui.fields.Forward, "30.0")
		await _burn_button("Apply")
		await _burn_button("Arm")
		var queue = planner.queue
		var fields: Dictionary = planner.ui.fields
		check(tag + ".armed", queue.active() and planner.reading.nodes.size() == 1, true)
		match mode:
			"draft", "cancel":
				await _burn_button("NewBurn")
				await _replace_text(fields.Epoch, "580")
				await _replace_text(fields.Forward, "12.750")
			"blank":
				fields.Forward.grab_focus()
				fields.Forward.select_all()
				_key(KEY_BACKSPACE)
				_key(KEY_ESCAPE)
			"spelling":
				fields.Forward.grab_focus()
				_key(KEY_END)
				await _type_number("0")
				_key(KEY_ESCAPE)
			"target":
				await _burn_button("Target")
				await _replace_text(fields.Depart, "987.500")
		_key(KEY_ESCAPE)
		await _refresh_help()
		var literals := [fields.Epoch.text, fields.Forward.text, fields.Depart.text]
		if mode == "cancel":
			check(tag + ".cancel", line.burn("cancel"), true)
			deck.refresh()
		await _switch_flight(line.flights[0].bodies.size())
		deck.advance(1.0 if mode == "cancel" else 110.0)
		while deck.busy():
			await process_frame
		deck.pause()
		await _refresh_help()
		_tap(Vector2(900, 721))
		await _refresh_help()
		var state: Dictionary = queue.snapshot()
		check(tag + ".node", state.nodes.is_empty() and state.history.size() == 1
			and state.history[0].outcome == "Maneuver complete", mode != "cancel")
		var peer: String = action.tooltip_text
		check(tag + ".peer", action.disabled == (mode != "clean") and chart.pinned
			and peer == action.accessibility_description, true)
		if mode != "clean":
			check(tag + ".owner", peer.contains("Spire") and peer.contains("Burns (N)"), true)
		await _switch_flight(0)
		var before: Dictionary = workshop.snapshot()
		var hint: String = action.tooltip_text
		check(tag + ".home", action.disabled == (mode not in ["target", "clean"]) and chart.pinned
			and hint == action.accessibility_description, true)
		if action.disabled:
			action.pressed.emit()
		check(tag + ".intact", not deck.pages.current and workshop.snapshot() == before
			and [fields.Epoch.text, fields.Forward.text, fields.Depart.text] == literals, true)
		# Compare both messages to what opening the original desk actually
		# does. A clean selection can change without losing an edit.
		_key(KEY_N)
		await _refresh_help()
		var lost: bool = mode in ["draft", "blank", "spelling", "cancel"] and \
			[fields.Epoch.text, fields.Forward.text] != literals.slice(0, 2)
		check(tag + ".reopen", deck.pages.current == planner and workshop.snapshot() == before, true)
		check(tag + ".peer_warning", peer.contains("discard"), lost)
		check(tag + ".home_warning", hint.contains("discard"), lost)
		if mode == "target":
			check(tag + ".retained", fields.Depart.text, "987.500")
		if mode in ["draft", "blank", "spelling", "cancel"]:
			check(tag + ".retained", [fields.Epoch.text, fields.Forward.text], literals.slice(0, 2))
		if mode == "clean":
			check(tag + ".reset", [planner.dirty, planner.ui.number("Forward"), planner.ui.number("Epoch")], [false, 0.0, 536.0])
		deck.queue_free()
		await process_frame


func _proposal_after_flight() -> void:
	# Coast past a scheduled maneuver with a transfer open instead of an
	# edited burn. The estimate expires, while its inputs survive the trip.
	var workshop := Deck.Workshop.new()
	line = workshop.line
	check("map_burn.offer.pair", line.rehearse() and line.berth("end") and line.advance(12.03125), true)
	var burn := {"epoch_s":45.0, "forward_mps":2.0, "outward_mps":0.0, "normal_mps":0.0}
	check("map_burn.offer.arm", line.burn("add", burn) and line.burn("arm"), true)
	await _mount_map(workshop)
	await _refresh_help()
	_key(KEY_N)
	await _refresh_help()
	planner = deck.pages.current
	await _burn_button("Target")
	await _replace_text(planner.ui.fields.Depart, "75.500")
	await _replace_text(planner.ui.fields.Duration, "120.000")
	await _burn_button("Solve")
	while planner.busy():
		await process_frame
	check("map_burn.offer.solved", planner.solution.get("ok", false) and not planner.has_burn_edit(), true)
	_key(KEY_ESCAPE)
	await _refresh_help()
	check("map_burn.offer.flown", line.advance_to(70.0) and line.control_owner() == "manual"
		and line.burns().snapshot().nodes.is_empty(), true)
	deck.refresh()
	await _refresh_help()
	_tap(wide.ruler_rect.get_center())
	await _refresh_help()
	var hint: String = action.tooltip_text
	check("map_burn.offer.hint", action.disabled and hint == action.accessibility_description
		and hint.contains("queue changed") and hint.contains("Burns (N)") and hint.contains("entries")
		and not hint.contains("retained draft"), true)
	var before: Dictionary = workshop.snapshot()
	_key(KEY_N)
	await _refresh_help()
	while planner.busy():
		await process_frame
	check("map_burn.offer.expired", planner.solution.is_empty() and not planner.has_burn_edit()
		and planner.ui.number("Epoch") == 130.0, true)
	check("map_burn.offer.inputs", [planner.ui.fields.Depart.text, planner.ui.fields.Duration.text], ["75.500", "120.000"])
	check("map_burn.offer.same", workshop.snapshot() == before and not line.burns().active(), true)
	deck.queue_free()
	await process_frame


func _pin_clock(mode: String) -> void:
	var tag := "map_burn.clock." + mode
	var workshop := Deck.Workshop.new()
	line = workshop.line
	check(tag + ".flight", line.rehearse() and line.berth("end") and line.advance(12.03125), true)
	await _mount_map(workshop)
	await _refresh_help()
	var detailed := mode.begins_with("detail")
	var visit := mode.ends_with("visit")
	var live := mode.ends_with("live")
	var path := mode.contains("path")
	var jump := mode in ["detail_step", "detail_wait"]
	var at: Vector2 = wide.ruler_rect.get_center()
	if detailed:
		wide.deactivate()
		deck.get_node("Time").visible = jump
		await _refresh_help()
		at = chart.get_global_transform_with_canvas() * chart.SCRUB.get_center()
		if jump:
			await _replace_text(deck.get_node("Time/Interval"), "0.125")
	if live:
		_key(KEY_SPACE)
		await _refresh_help()
	# Inject the click just before the deck's next physics callback. No
	# idle redraw can see the new pin before the same batch advances.
	await physics_frame
	if path:
		at = _point(chart.end_s * 0.27)
		_move(at)
	_tap(at)
	var epoch: float = chart.coast.epoch_s
	var delay: float = chart.probe.get("time_s", 0.0)
	var original: Dictionary = chart.probe
	check(tag + ".pin", chart.pinned and delay > 0.0 and (deck.rate > 0) == live
		and (path or delay == chart.end_s * 0.5), true)
	if visit:
		_key(KEY_N)
		await _refresh_help()
		planner = deck.pages.current
		await _replace_text(planner.ui.fields.Interval, "0.125")
		await _burn_button("Advance")
	else:
		if jump:
			if mode == "detail_wait":
				await _refresh_help()
				await physics_frame
			_tap(deck.get_node("Time/Jump").get_global_rect().get_center())
		elif not live:
			_key(KEY_SPACE)
		check(tag + ".started", deck.rate > 0 or deck.busy(), true)
		await physics_frame
		if deck.rate > 0.0:
			_key(KEY_SPACE)
	while deck.busy():
		await physics_frame
	if visit:
		_key(KEY_ESCAPE)
	await _refresh_help()
	if detailed:
		deck.get_node("Time").hide()
		wide.activate()
		await _refresh_help()
	var saved := workshop.snapshot()
	var stale: Dictionary = chart.probe
	check(tag + ".carried", deck.rate == 0 and chart.pinned and not is_same(stale, original)
		and stale.time_s == delay and chart.coast.epoch_s > epoch
		and (not (visit or jump) or chart.coast.epoch_s == epoch + 0.125), true)
	check(tag + ".expired", action.disabled and action.tooltip_text.contains("fresh")
		and action.tooltip_text == action.accessibility_description, true)
	if visit or mode == "detail_wait":
		_move(_point(chart.end_s * 0.62))
		_move(wide.ruler_rect.get_center() + Vector2(98, 0))
		await _refresh_help()
		check(tag + ".hover", action.disabled and is_same(stale, chart.probe), true)
		_key(KEY_N)
		await _refresh_help()
		_key(KEY_ESCAPE)
		await _refresh_help()
		check(tag + ".return", action.disabled and is_same(stale, chart.probe) and action.tooltip_text.contains("fresh"), true)
		action.pressed.emit()
	else:
		_tap(action.get_global_rect().get_center())
	await _refresh_help()
	check(tag + ".reject", deck.pages.current == null and workshop.snapshot() == saved, true)
	if deck.pages.current:
		_key(KEY_ESCAPE)
		await _refresh_help()
	# A fresh click at the same pixel selects the centre of the new span.
	# Even one step can change the computed orbital period.
	if detailed:
		wide.deactivate()
		await _refresh_help()
	var midpoint: float = chart.end_s * 0.5
	_tap(at)
	if detailed:
		wide.activate()
	await _refresh_help()
	var chosen: float = chart.coast.epoch_s + chart.probe.get("time_s", 0.0)
	check(tag + ".fresh", chart.pinned and not is_same(stale, chart.probe) and not action.disabled
		and (path or chart.probe.time_s == midpoint), true)
	_tap(action.get_global_rect().get_center())
	await _refresh_help()
	planner = deck.pages.current
	check(tag + ".opened", planner != null and planner.dirty and planner.editing.epoch_s == chosen
		and workshop.snapshot() == saved, true)
	if mode == "wide_visit" and planner:
		await _clock_edit(workshop, saved)
	deck.queue_free()
	await process_frame


func _clock_edit(workshop, saved: Dictionary) -> void:
	await _replace_text(planner.ui.fields.Forward, "1.250")
	await _replace_text(planner.ui.fields.Epoch, ".")
	var draft: Dictionary = planner.editing.duplicate()
	var pin: Dictionary = chart.probe
	for p in planner.plot.future:
		_move(planner.plot.get_global_transform_with_canvas() * p)
		if planner.plot.probe:
			break
	check("map_burn.clock.hover_planner", not planner.plot.probe.is_empty() and is_same(pin, chart.probe), true)
	_key(KEY_ESCAPE)
	await _refresh_help()
	_tap(wide.ruler_rect.get_center() + Vector2(98, 0))
	await _refresh_help()
	_tap(action.get_global_rect().get_center())
	check("map_burn.clock.pending", action.disabled and deck.pages.current == null and not is_same(pin, chart.probe), true)
	_key(KEY_N)
	await _refresh_help()
	check("map_burn.clock.kept", deck.pages.current == planner and planner.editing == draft
		and planner.ui.fields.Epoch.text == "." and planner.ui.fields.Forward.text == "1.250"
		and workshop.snapshot() == saved, true)


func _small_pin() -> void:
	var workshop := Deck.Workshop.new()
	line = workshop.line
	check("map_burn.small.flight", line.rehearse() and line.berth("end"), true)
	await _mount_map(workshop)
	await _refresh_help()
	# A short horizon puts the first whole ruler pixel below a millisecond.
	for i in 50:
		for down in [true, false]:
			_button(Vector2(300, 150), MOUSE_BUTTON_WHEEL_DOWN, down, false, true)
	_tap(Vector2(wide.ruler_rect.position.x + 1, wide.ruler_rect.get_center().y))
	await _refresh_help()
	var t: float = chart.coast.epoch_s + chart.probe.time_s
	check("map_burn.small.pin", chart.pinned and t > 0.0 and t < 0.0005 and not action.disabled, true)
	var spoken: String = action.tooltip_text.get_slice("T+", 1).get_slice(" s", 0)
	check("map_burn.small.spoken", action.accessibility_description == action.tooltip_text
		and spoken == String.num_scientific(t) and spoken.to_float() > 0.0, true)
	var saved := workshop.snapshot()
	_tap(action.get_global_rect().get_center())
	await _refresh_help()
	planner = deck.pages.current
	check("map_burn.small.open", planner != null and planner.dirty and planner.editing.epoch_s == t
		and planner.ui.fields.Epoch.text == String.num_scientific(t)
		and planner.ui.number("Epoch") > 0.0 and workshop.snapshot() == saved, true)
	deck.queue_free()
	await process_frame
