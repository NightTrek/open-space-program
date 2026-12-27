extends "res://tests/orbital_view.gd"
## Use the real expanded chart, the flight planner and the same range clock.
const ACTION := "res://client/sandbox/orbit_plan/action.gd"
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
	check("map_burn.keep_value", planner.editing.forward_mps == 13.75 and planner.dirty
		and forward.text == "13.75" and app.session.snapshot() == before, true)
	check("map_burn.peer", line.select(1), true)
	deck.refresh()
	_tap(wide.ruler_rect.get_center())
	await _refresh_help()
	_blocked("peer_draft")
	check("map_burn.peer_kept", planner.ship != line.active() and planner.editing.forward_mps == 13.75, true)
	check("map_burn.own", line.select(0), true)
	deck.refresh()
	_key(KEY_N)
	check("map_burn.pending", deck.pages.current == planner and planner.dirty
		and planner.ui.fields.Forward.text == "13.75" and app.session.snapshot() == before, true)


func _type_number(value: String) -> void:
	for token in value:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = token.unicode_at(0)
			event.unicode = event.keycode
			event.pressed = down
			root.push_input(event, true)
	await process_frame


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
	_blocked("armed")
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
	check("map_burn.separate", line.command("manual") and line.command("stage") and line.advance(0.125), true)
	check("map_burn.detached", line.select(line.selected, 1), true)
	deck.refresh()
	_tap(wide.ruler_rect.get_center())
	check("map_burn.stage", chart.pinned and line.burns() == null, true)
	_blocked("stage")
