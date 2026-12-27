extends "res://tests/maneuver_ui.gd"
## Exercise N through the live flight deck. The smaller cases below use
## the same editor with real guidance and a three-burn schedule.
const Deck = preload("res://client/flightline/deck.gd")


func _key(code: Key, character := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.unicode = character
		event.pressed = down
		root.push_input(event, true)


func _switch(deck, index: int) -> void:
	deck.get_node("Flights").pressed.emit()
	var row: Button = deck.get_node("Report/Focus%d" % index)
	click(row.get_global_rect().get_center() - desk.global_position)
	await process_frame


func _picture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(desk.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("retain.png", frame.save_png("res://reports/retain_burn_return.png"), OK)


func _flight(seed: Dictionary, away: bool) -> void:
	var tag := "retain.return." if away else "retain.same."
	var book := Deck.Workshop.new()
	check(tag + "restore", book.restore(seed.duplicate(true)), true)
	var line = book.line
	var deck := Deck.new()
	root.add_child(deck)
	deck.present(book)
	await process_frame
	_key(KEY_N)
	desk = deck.pages.current
	await settle()
	enter("Epoch", "455")
	enter("Forward", "30")
	tap("Apply")
	tap("Arm")
	var craft = line.active()
	var queue: Queue = desk.queue
	check(tag + "armed", queue.active() and desk.reading.nodes.size() == 1
		and desk.editing.epoch_s == 455 and desk.editing.forward_mps == 30.0, true)
	tap("NewBurn")
	enter("Epoch", "580")
	enter("Forward", "12.750")
	await settle()
	var draft: Dictionary = desk.editing.duplicate()
	check(tag + "draft", desk.dirty and draft.epoch_s == 580 and draft.forward_mps == 12.75, true)
	_key(KEY_ESCAPE)
	await process_frame
	check(tag + "closed", deck.pages.current == null and queue.active(), true)
	if away:
		await _switch(deck, line.flights[0].bodies.size())
		check(tag + "away", line.active().state.name, "Plover")
	deck.advance(110.0)
	while deck.busy():
		await process_frame
	deck.pause()
	if away:
		await _switch(deck, 0)
	var flown := queue.snapshot()
	check(tag + "consumed", not queue.active() and flown.nodes.is_empty() and flown.history.size() == 1
		and flown.history.front().outcome == "Maneuver complete" and flown.history.front().used_kg > 0, true)
	check(tag + "owner", line.active() == craft and line.clock_s == 476.0, true)
	var saved := book.snapshot()
	_key(KEY_N)
	await settle()
	check(tag + "epoch", desk.ui.fields.Epoch.text, "580")
	check(tag + "forward", desk.ui.fields.Forward.text, "12.750")
	check(tag + "model", desk.dirty and desk.editing == draft and desk.selected_id.is_empty(), true)
	check(tag + "forecast", desk.plot.marker.get("id") == "draft" and desk.trace.fuel_kg > 0, true)
	check(tag + "untouched", deck.pages.current == desk and desk.reading.nodes.is_empty()
		and desk.ui.buttons.Arm.disabled and book.snapshot() == saved, true)
	if not away:
		await _picture()
	deck.queue_free()
	await process_frame


func _pad() -> void:
	# The flight adapter sends a launch reminder even on successful saves.
	var book := Deck.Workshop.new()
	check("pad.rollout", book.rollout(), true)
	var deck := Deck.new()
	root.add_child(deck)
	deck.present(book)
	await process_frame
	_key(KEY_N)
	desk = deck.pages.current
	await settle()
	enter("Forward", "7.000")
	await settle()
	tap("Apply")
	check("pad.add", desk.reading.nodes.size() == 1 and desk.selected_id == "node-1"
		and not desk.has_burn_edit() and desk.ui.buttons.Apply.text == "Update burn", true)
	enter("Forward", "8.250")
	await settle()
	tap("Apply")
	check("pad.update", desk.reading.nodes.size() == 1 and desk.reading.nodes.front().forward_mps == 8.25
		and not desk.has_burn_edit() and desk.selected_id == "node-1", true)
	tap("Undo")
	check("pad.undo", desk.editing.forward_mps == 7.0 and not desk.has_burn_edit() and not desk.reading.armed, true)
	deck.queue_free()
	await process_frame


func _schedule() -> void:
	ship = vehicle("Aurora", R, 0.0)
	target = vehicle("Quay", R + 8000.0, 0.002)
	burns = Queue.new()
	for t in [20.0, 60.0, 90.0]:
		burns.command(ship, "add", {"epoch_s": t, "forward_mps": 12.5, "outward_mps": 0.0, "normal_mps": 0.0})
	refresh()
	desk.pick_node("node-1")
	tap("Arm")
	await settle()


func _complete(tag: String) -> void:
	desk.hide()
	var advanced := burns.advance(ship, 30.0) and target.advance(30.0)
	var flown := burns.snapshot()
	check(tag + ".flown", advanced and flown.nodes.map(func(row): return row.id) == ["node-2", "node-3"]
		and flown.history.size() == 1 and flown.history.front().outcome == "Maneuver complete", true)
	var craft := ship.snapshot()
	actions.clear()
	desk.show()
	refresh()
	await settle()
	check(tag + ".live", desk.reading.armed and desk.reading.active_id == "node-2"
		and desk.reading.nodes == flown.nodes and desk.reading.history == flown.history, true)
	check(tag + ".unchanged", actions.is_empty() and burns.snapshot() == flown and ship.snapshot() == craft, true)


func _saved() -> void:
	await _schedule()
	desk.pick_node("node-3")
	enter("Normal", "-2.500")
	await settle()
	tap("Arm")
	check("tail.cancel", not burns.active() and desk.dirty and desk.ui.fields.Normal.text == "-2.500", true)
	tap("Arm")
	await _complete("tail")
	var saved := burns.snapshot()
	check("tail.owner", desk.selected_id == "node-3" and desk.editing.id == "node-3"
		and desk.ui.nodes.item_count == 2 and desk.ui.nodes.selected == 1, true)
	check("tail.field", desk.dirty and desk.ui.fields.Normal.text == "-2.500" and desk.editing.normal_mps == -2.5, true)
	tap("Apply")
	var changed: Array = saved.nodes.duplicate(true)
	changed.back().normal_mps = -2.5
	check("tail.edit", actions == ["edit"] and burns.snapshot().nodes == changed
		and not burns.active() and not desk.dirty, true)
	tap("Undo")
	check("tail.undo", burns.snapshot().nodes == saved.nodes and desk.selected_id == "node-3"
		and desk.editing.normal_mps == 0.0 and not desk.dirty, true)


func _detached() -> void:
	await _schedule()
	enter("Forward", "6.125")
	await settle()
	await _complete("detached")
	var saved := burns.snapshot()
	check("detached.owner", desk.dirty and desk.selected_id.is_empty() and desk.editing.id == "draft"
		and desk.editing.epoch_s == 20.0 and desk.editing.forward_mps == 6.125, true)
	check("detached.field", desk.ui.fields.Forward.text, "6.125")
	check("detached.picker", desk.ui.nodes.item_count == 3 and desk.ui.nodes.selected == 2
		and desk.ui.buttons.Remove.disabled and desk.ui.buttons.Apply.text == "Add burn", true)
	check("detached.time", desk.ui.labels.hint.text.contains("This epoch has passed"), true)
	enter("Epoch", "80")
	tap("Apply")
	var rows := burns.snapshot().nodes as Array
	check("detached.add", actions == ["add"] and rows.size() == 3 and rows[0] == saved.nodes[0]
		and rows[2] == saved.nodes[1] and rows[1].epoch_s == 80 and rows[1].forward_mps == 6.125
		and rows[1].id == "node-4" and desk.selected_id == "node-4" and not desk.dirty, true)
	tap("Undo")
	check("detached.undo", burns.snapshot().nodes == saved.nodes and burns.snapshot().history == saved.history
		and desk.selected_id == "node-2" and not desk.dirty, true)


func _literal(blank: bool) -> void:
	var tag := "partial" if blank else "spelling"
	await _schedule()
	var field: LineEdit = desk.ui.fields.Forward
	field.grab_focus()
	field.select_all()
	if blank:
		_key(KEY_BACKSPACE)
	else:
		_key(KEY_END)
		_key(KEY_0, "0".unicode_at(0))
	field.release_focus()
	await settle()
	var raw := "" if blank else "12.50"
	check(tag + ".typed", field.text == raw and not desk.dirty, true)
	check(tag + ".pending", desk.has_burn_edit(), true)
	await _complete(tag)
	check(tag + ".literal", field.text, raw)
	check(tag + ".draft", desk.dirty and desk.selected_id.is_empty() and desk.editing.id == "draft", true)
	if blank:
		var saved := burns.snapshot()
		check("partial.invalid", not desk.warning.is_empty() and desk.ui.labels.hint.text == desk.warning, true)
		check("partial.schedule", desk.proposed() == saved.nodes and desk.plot.marker.is_empty(), true)
		tap("Preview")
		check("partial.rehearse", not desk.working(), true)
		if desk.working():
			tap("Preview")
		tap("Apply")
		check("partial.reject", actions.is_empty() and saved == burns.snapshot() and field.text == "", true)
		enter("Forward", "12.5")
		await settle()
		check("partial.repaired", desk.warning.is_empty() and desk.ui.labels.hint.text.contains("has passed"), true)
	desk.pick_node("node-3")
	check(tag + ".pick", desk.selected_id == "node-3" and field.text == "12.5" and not desk.dirty, true)


func _clean() -> void:
	await _schedule()
	tap("Target")
	enter("Depart", "987.500")
	check("clean.no_edit", desk.has_burn_edit(), false)
	await _complete("clean")
	check("clean.next", not desk.dirty and desk.selected_id == "node-2" and desk.ui.fields.Epoch.text == "60.0"
		and desk.ui.nodes.selected == 0 and desk.ui.nodes.item_count == 2, true)
	check("clean.target", desk.ui.current == "Target" and desk.target == target
		and desk.ui.fields.Depart.text == "987.500", true)
	tap("Burn")
	enter("Outward", "8.00")
	await settle()
	check("clean.before_queue", desk.dirty and desk.editing.outward_mps == 8.0, true)
	burns = Queue.new()
	refresh()
	check("clean.queue", not desk.dirty and desk.selected_id.is_empty() and desk.editing.outward_mps == 0.0, true)
	tap("NewBurn")
	enter("Normal", "3.00")
	await settle()
	check("clean.before_craft", desk.dirty and desk.editing.normal_mps == 3.0, true)
	ship = vehicle("Other", R, 0.0)
	refresh()
	check("clean.craft", not desk.dirty and desk.editing.normal_mps == 0.0 and desk.editing.epoch_s == 60.0, true)
	# Use the controls' own loaded precision, including scientific notation.
	burns.command(ship, "add", {"epoch_s": 2e-13, "forward_mps": 1.0, "outward_mps": 0.0, "normal_mps": 0.0})
	refresh()
	check("clean.precise", desk.selected_id == "node-1" and desk.editing.epoch_s == 2e-13
		and not desk.has_burn_edit(), true)


func _interrupted() -> void:
	await _schedule()
	enter("Outward", "3.750")
	await settle()
	step(20.25)
	await settle()
	var live := burns.snapshot()
	check("interrupt.firing", desk.firing() and desk.reading.active_id == "node-1", true)
	tap("Apply")
	check("interrupt.rejected", actions.back() == "edit" and burns.snapshot() == live
		and desk.selected_id == "node-1" and desk.ui.fields.Outward.text == "3.750", true)
	tap("Arm")
	check("interrupt.cancel", not burns.active() and desk.reading.history.size() == 1
		and desk.reading.history.front().outcome == "Interrupted" and desk.reading.nodes == live.nodes.slice(1), true)
	check("interrupt.draft", desk.selected_id.is_empty() and desk.editing.id == "draft"
		and desk.ui.fields.Outward.text == "3.750" and desk.dirty, true)
	tap("NewBurn")
	check("interrupt.new", desk.editing.outward_mps == 0.0 and desk.editing.epoch_s == 80.25, true)


func _unfinished_epoch() -> void:
	ship = vehicle("Aurora", R, 0.0)
	burns = Queue.new()
	refresh()
	actions.clear()
	desk.new_burn(120.0)
	await settle()
	var trace: Dictionary = desk.trace
	var saved := burns.snapshot()
	enter("Epoch", ".")
	await settle()
	var handle: Dictionary = desk.plot.handle("forward_mps")
	check("unfinished.marker", not handle.is_empty() and desk.plot.marker.get("id") == "draft", true)
	if handle:
		drag(handle.at + desk.plot.position, handle.unit * 15.0)
	await settle()
	check("unfinished.field", desk.ui.fields.Epoch.text == "." and desk.editing.forward_mps > 0.0
		and not desk.plot.handle("forward_mps").is_empty(), true)
	check("unfinished.trace", is_same(trace, desk.trace) and desk.proposed().is_empty()
		and not desk.warning.is_empty() and desk.plot.tag.contains("Last valid"), true)
	tap("Apply")
	tap("Preview")
	check("unfinished.invalid", burns.snapshot() == saved and actions.is_empty() and not desk.working(), true)
	enter("Epoch", "120")
	await settle()
	check("unfinished.repaired", desk.warning.is_empty() and desk.editing.forward_mps > 0.0
		and not is_same(trace, desk.trace) and desk.trace.fuel_kg > 0.0, true)
	enter("Epoch", ".")
	await settle()
	step(1.0)
	await settle()
	check("unfinished.moved", desk.plot.marker.is_empty() and desk.ui.fields.Epoch.text == "."
		and not desk.warning.is_empty(), true)


func _mixed(time_first: bool) -> void:
	var tag := "mixed.time" if time_first else "mixed.speed"
	burns = Queue.new()
	refresh()
	actions.clear()
	desk.new_burn(120.0)
	await settle()
	var fields := ["Epoch", "Outward"] if time_first else ["Outward", "Epoch"]
	for id in fields:
		enter(id, "." if id == "Epoch" else "1.250")
		await settle()
	var handle: Dictionary = desk.plot.handle("forward_mps")
	if handle:
		drag(handle.at + desk.plot.position, handle.unit * 15.0)
	await settle()
	check(tag + ".drag", desk.editing.forward_mps > 0.0 and desk.ui.fields.Epoch.text == ".", true)
	check(tag + ".literal", desk.ui.fields.Outward.text, "1.250")
	tap("Apply")
	check(tag + ".invalid", actions.is_empty() and burns.snapshot().nodes.is_empty(), true)
	enter("Epoch", "120")
	await settle()
	tap("Apply")
	var saved := burns.snapshot()
	check(tag + ".saved", actions == ["add"] and saved.nodes.size() == 1 and not burns.active()
		and saved.nodes[0].forward_mps > 0.0 and saved.nodes[0].outward_mps == 1.25, true)


func _stale_marker(mode: String) -> void:
	var tag := "stale." + mode
	await _schedule()
	desk.pick_node("node-3")
	enter("Horizon", "800")
	if mode == "changed":
		enter("Epoch", "94.750")
	await settle()
	var prior: Dictionary = desk.trace
	if mode != "out":
		enter("Epoch", "-1" if mode == "negative" else ".")
		await settle()
	var out := "." if mode in ["out", "both"] else "1.250"
	enter("Outward", out)
	await settle()
	var fields: Dictionary = desk.ui.fields
	var epoch := "90.0" if mode == "out" else ("-1" if mode == "negative" else ".")
	if mode == "same":
		# A genuine held forecast is still editable until the craft moves.
		var held: Dictionary = desk.plot.handle("forward_mps")
		if held:
			drag(held.at + desk.plot.position, held.unit * 15.0)
		await settle()
		check(tag + ".held", is_same(prior, desk.trace) and desk.plot.tag.contains("Last valid")
			and desk.editing.forward_mps > 12.5 and fields.Epoch.text == "." and fields.Outward.text == out, true)
	var model: Dictionary = desk.editing.duplicate()
	await _complete(tag)
	var saved := burns.snapshot()
	var body := ship.snapshot()
	check(tag + ".owner", desk.selected_id == "node-3" and desk.ui.nodes.selected == 1
		and desk.editing == model and fields.Epoch.text == epoch and fields.Outward.text == out, true)
	# A new estimate of the queue is not the previous local forecast, even
	# if its saved node happens to have the same id and epoch.
	var handle: Dictionary = desk.plot.handle("forward_mps")
	check(tag + ".scheduled", desk.proposed() == saved.nodes and desk.plot.tag.contains("Scheduled burns only")
		and desk.plot.marker.is_empty() and desk.plot.handles.is_empty() and not desk.warning.is_empty(), true)
	tap("Preview")
	check(tag + ".blocked", not desk.working(), true)
	if desk.working():
		tap("Preview")
	if handle:
		drag(handle.at + desk.plot.position, handle.unit * 15.0)
	await settle()
	check(tag + ".keep", desk.editing == model and fields.Epoch.text == epoch and fields.Outward.text == out, true)
	if mode in ["out", "changed"]:
		drag(_tick(90.0), Vector2(60, 0))
		await settle()
		check(tag + ".tick", desk.editing == model and fields.Epoch.text == epoch and fields.Outward.text == out, true)
	tap("Apply")
	check(tag + ".unchanged_after_apply", actions.is_empty() and burns.snapshot() == saved and ship.snapshot() == body, true)
	if mode == "changed":
		enter("Epoch", "94.750")
		await settle()
		check(tag + ".repair", desk.plot.marker.get("epoch_s") == 94.75 and not desk.plot.handles.is_empty()
			and desk.editing.outward_mps == 1.25 and desk.warning.is_empty(), true)
		tap("Apply")
		var rows := burns.snapshot().nodes as Array
		check(tag + ".save", actions == ["edit"] and rows.size() == 2 and rows[0] == saved.nodes[0]
			and rows[1].id == "node-3" and rows[1].epoch_s == 94.75 and rows[1].outward_mps == 1.25, true)


func _late_pull() -> void:
	await _schedule()
	desk.pick_node("node-3")
	await settle()
	var handle: Dictionary = desk.plot.handle("forward_mps")
	var at: Vector2 = handle.at + desk.plot.position
	var delta: Vector2 = handle.unit * 15.0
	mouse(at, MOUSE_BUTTON_LEFT, true)
	check("stale.pull.down", not desk.plot._pull.is_empty(), true)
	enter("Outward", ".")
	await settle()
	move(at + delta, delta)
	mouse(at + delta, MOUSE_BUTTON_LEFT, false)
	await settle()
	check("stale.pull.keep", desk.ui.fields.Outward.text == "." and desk.editing.forward_mps == 12.5
		and not desk.warning.is_empty(), true)


func _tick(epoch: float) -> Vector2:
	var bar = desk.ui.ruler
	return bar.global_position - desk.global_position + Vector2(bar._pixel(epoch), 36)


func _changed_capture(mode: String) -> void:
	var tag := "capture." + mode
	await _schedule()
	enter("Horizon", "800")
	await settle()
	var handle: Dictionary = desk.plot.handle("forward_mps")
	var tick := mode == "ruler"
	var at: Vector2 = _tick(20.0) if tick else handle.at + desk.plot.position
	var delta: Vector2 = Vector2(60, 0) if tick else handle.unit * 15.0
	mouse(at, MOUSE_BUTTON_LEFT, true)
	check(tag + ".down", desk.ui.ruler._dragging if tick else not desk.plot._pull.is_empty(), true)
	var source := mode == "source"
	if source:
		var saved := burns.snapshot()
		burns = Queue.new()
		check(tag + ".replace", burns.restore(saved, ship), true)
		refresh()
	else:
		step(30.0)
	await settle()
	var current := burns.snapshot()
	actions.clear()
	move(at + delta, delta)
	mouse(at + delta, MOUSE_BUTTON_LEFT, false)
	await settle()
	check(tag + ".unchanged", desk.selected_id == ("node-1" if source else "node-2")
		and not desk.has_burn_edit() and desk.editing == current.nodes.front()
		and actions.is_empty() and burns.snapshot() == current, true)
	if tick:
		drag(_tick(90.0), Vector2(60, 0))
		await settle()
		check(tag + ".fresh", desk.selected_id == "node-3" and desk.editing.epoch_s > 90.0
			and desk.dirty and actions.is_empty() and burns.snapshot() == current, true)


func run() -> void:
	var book := Deck.Workshop.new()
	var line = book.line
	check("retain.launch", book.rollout() and line.guide(150000.0) and line.advance_to(366.0)
		and line.rehearse() and line.berth("end") and line.select(0), true)
	var seed := book.snapshot()
	await _flight(seed, false)
	await _flight(seed, true)
	await _pad()
	desk = Desk.new()
	desk.position = Vector2(0, 76)
	desk.size = Vector2(1280, 724)
	desk.command_requested.connect(command)
	root.add_child(desk)
	await _saved()
	await _detached()
	await _literal(true)
	await _literal(false)
	await _clean()
	await _interrupted()
	await _unfinished_epoch()
	await _mixed(true)
	await _mixed(false)
	for mode in ["out", "both", "changed", "negative", "same"]:
		await _stale_marker(mode)
	await _late_pull()
	for mode in ["row", "source", "ruler"]:
		await _changed_capture(mode)
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)
