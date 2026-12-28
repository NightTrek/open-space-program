extends "res://tests/mount_input.gd"
## A button can lose its pointer grab before receiving mouse-up. Inspect
## the live range at the shortcut itself and after the physical release.
var deck
var atlas


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)


func _flight(tag: String) -> void:
	# Start clean so an unintended burn or advance cannot affect the next case.
	check(tag + ".start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://atlas-exit-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	await press(KEY_Z)
	await press(KEY_ENTER)
	deck.advance(2.0)
	while deck.busy():
		await process_frame
	await press(KEY_X)
	await press(KEY_M)
	await click("Range/Chart/System")
	atlas = deck.pages.current
	check(tag + ".open", atlas != null and atlas.name == "Atlas" and atlas.is_visible_in_tree(), true)
	if not atlas:
		return
	var at: Vector2 = atlas.get_node("Console/Ruler").get_global_rect().get_center()
	await _mouse(at, true)
	await _mouse(at, false)
	var state: Dictionary = app.session.line.active().state
	check(tag + ".pin", [state.stage, state.elapsed_s, deck.rate, atlas.pinned and atlas.delay_s() > 0.0],
		[1, 2.0, 0.0, true])


func _clear() -> bool:
	var planner = deck.get_node_or_null("Planner")
	return deck.pages.current == null and not atlas.is_visible_in_tree() \
		and not (planner and planner.visible)


func _leave(id: String, code: Key, tag: String) -> void:
	await _flight(tag)
	if not atlas:
		return
	var saved: Dictionary = app.session.snapshot().duplicate(true)
	var button: Button = atlas.get_node("Console/" + id)
	var at := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	var presses := []
	var record := func(): presses.append(true)
	button.pressed.connect(record)
	await _mouse(at, true)
	check(tag + ".held", button.is_hovered() and button.is_pressed() and presses.is_empty(), true)
	_key(code, true)
	check(tag + ".before_release", [presses.size(), deck.rate, deck.busy(), _clear()], [0, 0.0, false, true])
	check(tag + ".destination", app.page, "Centre" if code == KEY_F1 else "Range")
	_key(code, false)
	await _mouse(at, false)
	await physics_frame
	await process_frame
	if code == KEY_F1:
		await press(KEY_F1)
	button.pressed.disconnect(record)
	check(tag + ".released", [presses.size(), deck.rate, deck.busy(), _clear(), deck.chart.is_visible_in_tree()],
		[0, 0.0, false, true, true])
	check(tag + ".same", app.session.snapshot() == saved, true)


func _intent() -> void:
	await _flight("atlas_exit.intent")
	if not atlas:
		return
	var button: Button = atlas.get_node("Console/Play")
	var at := button.get_global_rect().get_center()
	var away := Vector2(-165, 0)
	await _mouse(at, true)
	await _move(at + away, away)
	await _mouse(at + away, false)
	check("atlas_exit.intent.outside", deck.rate, 0.0)
	await _mouse(at, true)
	await _move(at + away, away)
	await _move(at, -away)
	await _mouse(at, false)
	check("atlas_exit.intent.play", deck.rate, 1.0)
	await click("Range/Atlas/Console/Play")
	check("atlas_exit.intent.stop", deck.rate, 0.0)
	await click("Range/Atlas/Console/Plan")
	check("atlas_exit.intent.planner", deck.pages.current != null and deck.pages.current.name == "Planner"
		and deck.pages.current.is_visible_in_tree() and not atlas.visible, true)
	check("atlas_exit.intent.unarmed", app.session.line.burns().snapshot().nodes.is_empty(), true)


func run() -> void:
	await _leave("Play", KEY_ESCAPE, "atlas_exit.play")
	await _leave("Advance", KEY_M, "atlas_exit.advance")
	await _leave("Plan", KEY_ESCAPE, "atlas_exit.plan")
	await _leave("Play", KEY_F1, "atlas_exit.centre")
	await _leave("Advance", KEY_F1, "atlas_exit.centre_advance")
	await _intent()
	print("DONE ", count)
	quit(1 if failed else 0)
