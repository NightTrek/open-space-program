extends "res://tests/program.gd"
## F3 describes hardware on the focused piece; the marker still shows the command.
const UI = preload("res://client/program/palette.gd")
const CHUTE := "Range/Power/Chute"


func _fly() -> void:
	await click("AssemblyFloor/Toolbar/Fly")
	if not app.get_node(CHUTE).is_visible_in_tree():
		await press(KEY_F3)


func _expect(tag: String, title: String, on := false) -> void:
	var button: Button = app.get_node(CHUTE)
	var mark: ColorRect = button.get_node("Active")
	var hint := button.get_tooltip()
	var status := "command on." if on else "command off."
	var prefix := "Parachute " + status
	if title == "No chute":
		prefix = "No parachute fitted to this piece."
	elif title == "Chute off":
		prefix = "All parachutes disabled on this piece."
	check(tag + ".button", [button.is_visible_in_tree(), button.disabled, button.text, button.accessibility_name],
		[true, false, title + "   P", title])
	check(tag + ".hint", hint.begins_with(prefix) and status in hint.to_lower() and "Shortcut P" in hint
		and hint == button.accessibility_description, true)
	check(tag + ".command", [app.session.line.active().state.controls.parachute, mark.is_visible_in_tree(), mark.color],
		[on, on, UI.LIME])


func run() -> void:
	var result := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check("chute_hint.scene", result, OK)
	if result != OK:
		quit(1)
		return
	await scene_changed
	await process_frame
	app = current_scene
	await _fly()
	_expect("spire", "Chute")
	await press(KEY_P)
	_expect("spire.key", "Cut chute", true)
	await click(CHUTE)
	_expect("spire.click", "Chute")

	# Same stage, bay, owner and command settings, but the second Spire has its Veil disabled.
	await press(KEY_F1)
	await click("Centre/Vertical")
	var bench = app.session.library.bench
	check("spire.disable", bench.item(2).part_id == "veil_400" and bench.edit(2, {"enabled": false}), true)
	await _fly()
	_expect("spire.disabled", "Chute off")
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	_expect("spire.return", "Chute")
	await click("Range/Power/Stage")
	await click("Range/Power/Stage")
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	check("spire.detached", app.session.line.focus, 1)
	_expect("booster", "No chute")

	await press(KEY_F1)
	await click("Centre/Horizontal")
	await _fly()
	check("swift.rollout", app.session.line.active().state.name, "Swift")
	_expect("swift", "No chute")
	await press(KEY_R)
	await click("Range/Aircraft/Circuit")
	await click("Range/Aircraft/Stage")
	await click("Range/Aircraft/Engage")
	await press(KEY_R)
	_expect("swift.pilot", "No chute")
	check("swift.warning", "releases the aircraft pilot" in app.get_node(CHUTE).get_tooltip(), true)
	await press(KEY_P)
	_expect("swift.key", "No chute", true)
	check("swift.takeover", app.session.line.control_owner(), "manual")
	await click(CHUTE)
	_expect("swift.click", "No chute")
	print("DONE ", count)
	quit(1 if failed else 0)
