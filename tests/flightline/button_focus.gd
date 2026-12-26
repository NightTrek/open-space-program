extends "res://tests/program.gd"
## A keyboard-selected cockpit button owns activation. Clicking one must
## leave flight shortcuts available, even if it retains mouse focus.
const FIELD := "Range/Time/Interval"
var deck
var baseline: Dictionary
var requests := []


func _checkpoint(vehicle: String) -> void:
	var state: Dictionary = app.session.line.active().state
	check(vehicle + ".rollout", [state.name, state.stage, deck.rate], [vehicle, 0, 0.0])
	baseline = app.session.snapshot().duplicate(true)
	await click("Nav/Save")


func _restore(tag: String) -> void:
	# Isolate every key, including after an unexpected stage or clock start.
	if deck.get_node("Report").visible:
		await press(KEY_ESCAPE)
	if deck.chart.visible:
		await click("Range/Map")
	await click("Nav/Restore")
	await type_digits(FIELD, "")
	await press(KEY_ESCAPE)
	check(tag + ".ready", [root.gui_get_focus_owner() == null, deck.rate,
		app.session.snapshot() == baseline], [true, 0.0, true])
	requests.clear()


func _tab_to(button: Button, tag: String) -> bool:
	var visited := []
	var owner := root.gui_get_focus_owner()
	while owner != button and owner not in visited:
		visited.append(owner)
		await press(KEY_TAB)
		owner = root.gui_get_focus_owner()
	var ready := button.has_focus(true) and button.is_visible_in_tree() and not button.disabled
	check(tag + ".focus", ready, true)
	return ready


func _keyboard(path: String, key: Key) -> void:
	var button: Button = deck.get_node(path)
	var tag := "%s.%s.%s" % [app.session.line.active().state.name, button.name, OS.get_keycode_string(key)]
	await _restore(tag)
	if not await _tab_to(button, tag):
		return
	var before := button.text
	var presses := []
	var observe := func(): presses.append(true)
	button.pressed.connect(observe)
	await press(key)
	button.pressed.disconnect(observe)
	await physics_frame
	await process_frame
	check(tag + ".pressed", presses.size(), 1)
	var line = app.session.line
	var state: Dictionary = line.active().state
	var command := []
	match path:
		"Camera": check(tag + ".cycle", button.text != before, true)
		"Map": check(tag + ".map", deck.chart.visible, true)
		"Flights": check(tag + ".report", deck.get_node("Report").visible, true)
		"Power/Full":
			command = [["throttle", 1.0]]
			check(tag + ".throttle", state.controls.throttle, 1.0)
		"Power/Gear":
			command = [["gear", 0.0]]
			check(tag + ".gear", state.controls.gear, 0.0)
		"Power/Stage":
			command = [["stage", 0.0]]
			check(tag + ".stage", state.stage, 1)
		"Time/Speed5":
			check(tag + ".speed", [deck.rate, line.clock_s > 0.0], [5.0, true])
			check(tag + ".power", [state.stage, requests], [0, []])
			return
	if command.is_empty():
		check(tag + ".flight", [state.stage, deck.rate, app.session.snapshot() == baseline], [0, 0.0, true])
	else:
		check(tag + ".flight", [state.stage, deck.rate, line.clock_s, requests],
			[1 if path == "Power/Stage" else 0, 0.0, 0.0, command])


func _shortcut(pointer: bool, key: Key) -> void:
	var tag := ("pointer." if pointer else "unfocused.") + OS.get_keycode_string(key)
	await _restore(tag)
	var camera: Button = deck.get_node("Camera")
	var initial := camera.text
	if pointer:
		await click("Range/Camera")
		check(tag + ".click", camera.text != initial and app.session.snapshot() == baseline, true)
	var view := camera.text
	var line = app.session.line
	await press(key)
	if key == KEY_ENTER:
		check(tag + ".stage", [line.active().state.stage, requests, deck.rate, camera.text],
			[1, [["stage", 0.0]], 0.0, view])
	else:
		await physics_frame
		await process_frame
		check(tag + ".play", [deck.rate, line.clock_s > 0.0, line.active().state.stage, camera.text],
			[1.0, true, 0, view])
		await press(KEY_SPACE)
		check(tag + ".pause", [deck.rate, camera.text], [0.0, view])


func _pitch(down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = down
	root.push_input(event, true)
	await process_frame


func _editing() -> void:
	await _restore("editing")
	if not await _tab_to(deck.get_node("Camera"), "editing"):
		return
	var line = app.session.line
	await _pitch(true)
	check("editing.steer", line.active().state.controls.pitch, 1.0)
	await type_digits(FIELD, "8")
	await _pitch(false)
	check("editing.release", [app.get_node(FIELD).has_focus(), line.active().state.controls.pitch], [true, 0.0])
	var before := app.session.snapshot().duplicate(true) as Dictionary
	await press(KEY_SPACE)
	check("editing.space", [deck.rate, app.get_node(FIELD).has_focus()], [0.0, true])
	await press(KEY_ENTER)
	check("editing.enter", [root.gui_get_focus_owner() == null, app.session.snapshot() == before], [true, true])
	await _pitch(true)
	await press(KEY_F1)
	await _pitch(false)
	await press(KEY_F1)
	check("editing.resume", [app.page, line.active().state.controls.pitch], ["Range", 0.0])


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://button-focus.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	deck.get_node("Power").request.connect(func(id, value): requests.append([id, value]))
	await _checkpoint("Spire")
	for key in [KEY_ENTER, KEY_SPACE]:
		for path in ["Camera", "Map", "Flights", "Power/Full", "Power/Stage"]:
			await _keyboard(path, key)
		await _shortcut(false, key)
		await _shortcut(true, key)
	await _keyboard("Camera", KEY_KP_ENTER)
	await _keyboard("Time/Speed5", KEY_SPACE)
	await _editing()
	await click("Nav/Workshop")
	await click("Workshop/Horizontal")
	await click("Workshop/Fly")
	await _checkpoint("Swift")
	for key in [KEY_ENTER, KEY_SPACE]:
		await _keyboard("Power/Gear", key)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
