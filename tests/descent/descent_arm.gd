extends "res://tests/descent/controls.gd"
## Rehearse one physical Skein approach. Replay the same saved draft so the
## only difference between exits is which input follows a successful Arm.
const Local = preload("res://client/storage/local_record.gd")
const Record = preload("res://core/maneuvers/record.gd")
var draft: Dictionary
var nodes: Array
var fuel_kg: float


func _save(tag: String, snapshot: Dictionary) -> bool:
	await click("Nav/Save")
	var exact: bool = Local.read(app.slot + ".workshop") == snapshot and app.session.snapshot() == snapshot
	check(tag + ".saved", exact, true)
	return exact


func _load_saved(tag: String, snapshot: Dictionary) -> bool:
	var previous = app.session
	await click("Nav/Restore")
	line = app.session.line
	var exact: bool = app.page == "Range" and app.session != previous and app.session.snapshot() == snapshot
	check(tag + ".loaded", exact, true)
	return exact


func _approach() -> bool:
	await press(KEY_F2)
	await click("Workshop/Site")
	await click("Workshop/Overlay/Site1")
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await press(KEY_F3)
	await click("Range/Power/Stage")
	await click("Range/Power/Full")
	await _advance("0.75")
	await click("Range/Power/Cut")
	await _advance("9")
	if not await open_page("arm.hop"):
		return false
	check("arm.hop.approach", [panel.reading.primary, panel.reading.status, line.clock_s,
		line.active().state.tick, deck.rate], ["skein", "approach", 9.75, 1170, 0.0])
	var before := line.snapshot()
	fuel_kg = line.active().state.fuel_kg
	await click(ROOT + "Simulate")
	while panel.working():
		await process_frame
	check("arm.hop.rehearsed", panel.proposal.get("ok", false) and line.snapshot() == before, true)
	if not panel.proposal.get("ok", false):
		return false
	await click(ROOT + "Use")
	var queue := line.burns().snapshot()
	nodes = queue.nodes
	check("arm.hop.draft", [panel.accepted, nodes.size(), queue.status, queue.run], [true, 1, "Draft", {}])
	draft = app.session.snapshot()
	return await _save("arm.hop", draft)


func _arm(tag: String, held: bool) -> Dictionary:
	if held:
		key(KEY_W, true)
	var pitch := 1.0 if held else 0.0
	var s: Dictionary = line.active().state
	check(tag + ".ready", [line.control_owner(), s.controls.pitch, panel.get_node("Arm").disabled],
		["manual", pitch, false])
	var stamp := Record.stamp(s)
	await click(ROOT + "Arm")
	var queue := line.burns().snapshot()
	check(tag + ".armed", [line.control_owner(), queue.status, queue.run.get("tick"),
		line.active().state.controls.pitch], ["burn", "Armed", 1170, pitch])
	check(tag + ".stamp", queue.run.get("stamp") == stamp and stamp.controls.pitch == pitch, true)
	check(tag + ".draft", queue.nodes == nodes and queue.history.is_empty(), true)
	return app.session.snapshot()


func _rejected() -> void:
	key(KEY_W, true)
	key(KEY_S, true)
	var button: Button = panel.get_node("Arm")
	check("arm.reject.opposed", [line.active().state.controls.pitch, button.disabled], [0.0, false])
	# An empty queue normally disables Arm. Retire the draft between press
	# and release to exercise a real refusal from the pending button click.
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = true
	root.push_input(event, true)
	var pending := button.is_pressed()
	var cleared := line.burn("clear")
	check("arm.reject.clear", pending and cleared, true)
	var held := line.snapshot()
	event.pressed = false
	root.push_input(event, true)
	check("arm.reject.reason", [line.reason, panel.issue == line.reason], ["Schedule a maneuver before arming.", true])
	check("arm.reject.unchanged", line.control_owner() == "manual" and line.snapshot() == held, true)
	key(KEY_W, false)
	check("arm.reject.remaining", line.active().state.controls.pitch, -1.0)
	key(KEY_S, false)
	check("arm.reject.neutral", line.active().state.controls.pitch, 0.0)


func _exercise(action: String) -> void:
	var tag := "arm." + action
	if action != "release":
		if not await _load_saved(tag, draft) or not await open_page(tag):
			return
	if action == "reject":
		_rejected()
		return
	var armed := await _arm(tag, action != "control")
	match action:
		"release":
			key(KEY_W, false)
			check(tag + ".page", panel.is_visible_in_tree(), true)
		"back", "control":
			await click(ROOT + "Back")
			check(tag + ".flight", not panel.is_visible_in_tree() and deck.sky.is_visible_in_tree(), true)
		"hide":
			await press(KEY_F1)
			check(tag + ".centre", app.page == "Centre" and not panel.is_visible_in_tree(), true)
		"fresh":
			# Only the new key belongs to manual steering now.
			key(KEY_S, true)
			check(tag + ".takeover", [line.control_owner(), line.active().state.controls.pitch], ["manual", -1.0])
			var manual := line.snapshot()
			key(KEY_W, false)
			check(tag + ".late", line.snapshot() == manual, true)
			key(KEY_S, false)
			check(tag + ".neutral", line.active().state.controls.pitch, 0.0)
			return
		"restore":
			app.slot += "-armed"
			if not await _save(tag, armed) or not await _load_saved(tag + ".checkpoint", armed):
				return
			key(KEY_W, false)
	var queue := line.burns().snapshot()
	var pitch := 0.0 if action == "control" else 1.0
	check(tag + ".kept", [line.control_owner(), queue.status, line.burns().active(),
		line.active().state.controls.pitch, queue.run.get("stamp", {}).get("controls", {}).get("pitch"),
		app.session.snapshot() == armed], ["burn", "Armed", true, pitch, pitch, true])
	check(tag + ".flight_state", [line.clock_s, line.active().state.tick, deck.rate,
		line.active().state.fuel_kg == fuel_kg, queue.nodes == nodes, queue.history.is_empty()],
		[9.75, 1170, 0.0, true, true, true])
	if action in ["back", "hide"]:
		var settled: Dictionary = app.session.snapshot()
		key(KEY_W, false)
		check(tag + ".late", app.session.snapshot() == settled, true)


func _held_cancel() -> void:
	if not await _load_saved("arm.cancel", draft) or not await open_page("arm.cancel"):
		return
	var pending := line.burns().snapshot()
	await _arm("arm.cancel", false)
	# Steering interrupts the waiting burn. The old Cancel press must not
	# arm the draft when the pointer is released over the same button.
	var button: Button = panel.get_node("Arm")
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	check("arm.cancel.down", button.is_pressed() and button.text == "Cancel burns", true)
	key(KEY_W, true)
	await process_frame
	var manual: Dictionary = app.session.snapshot()
	check("arm.cancel.takeover", [line.control_owner(), line.active().state.controls.pitch,
		line.burns().snapshot() == pending, button.text], ["manual", 1.0, true, "Arm"])
	event.button_mask = 0
	event.pressed = false
	root.push_input(event, true)
	await process_frame
	check("arm.cancel.release", [line.control_owner(), line.active().state.controls.pitch,
		line.burns().snapshot() == pending, app.session.snapshot() == manual], ["manual", 1.0, true, true])
	key(KEY_W, false)
	await process_frame
	check("arm.cancel.neutral", [line.control_owner(), line.active().state.controls.pitch,
		line.burns().snapshot() == pending], ["manual", 0.0, true])
	var stamp := Record.stamp(line.active().state)
	await click(ROOT + "Arm")
	check("arm.cancel.rearm", line.control_owner() == "burn" and line.burns().snapshot().run.get("stamp") == stamp, true)
	await click(ROOT + "Arm")
	check("arm.cancel.manual", [line.control_owner(), line.burns().snapshot() == pending, line.clock_s,
		line.active().state.tick, deck.rate, line.active().state.fuel_kg == fuel_kg], ["manual", true, 9.75, 1170, 0.0, true])


func run() -> void:
	check("arm.boot", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	app = current_scene
	app.slot = "user://descent-arm-%d" % OS.get_process_id()
	await process_frame
	if await _approach():
		var draft_slot: String = app.slot
		for action in ["release", "back", "hide", "control", "fresh", "reject", "restore"]:
			await _exercise(action)
		app.slot = draft_slot
		await _held_cancel()
	print("DONE ", count)
	quit(1 if failed else 0)
