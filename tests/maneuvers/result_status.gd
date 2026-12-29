extends "res://tests/maneuvers/burn_clock.gd"
## Keep the selected receipt and the highlighted choice separate while the
## last row changes. Only the readings advance. Use the real Results controls.
const FIRST := "node-1    /    Maneuver complete"
const SECOND := "node-2    /    Maneuver complete"
const LIVE := [FIRST, SECOND, "node-3    /    live"]
const DONE := [FIRST, SECOND, "node-3    /    Maneuver complete"]
const DEPARTURE := ["455.00 s  →  455.50 s", "4.000 m/s", "4.000 m/s", "0.0000 m/s", "4.020 m/s", "0.000°", "2.500 kg"]
var menu: OptionButton
var popup: PopupMenu
var choices := []
var openings := []
var before := []


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	super.check("results." + id, actual, expected, tolerance)


func _state() -> Array:
	return [ship.snapshot(), burns.snapshot(), desk.editing, desk.selected_id, desk.dirty, actions].duplicate(true)


func _items(picker) -> Array:
	var rows := []
	for i in picker.item_count:
		rows.append(picker.get_item_text(i))
	return rows


func _sheet(tag: String, rows: Array, index: int, values: Array) -> void:
	var receipt := []
	for key in TITLES:
		var label: Label = desk.ui.labels[key]
		receipt.append(label.text if label.is_visible_in_tree() else "<hidden>")
	check(tag + ".items", _items(menu), rows)
	check(tag + ".selection", [menu.selected, menu.text, menu.disabled], [index, rows[index], false])
	check(tag + ".receipt", receipt, values)
	check(tag + ".passive", menu.is_visible_in_tree() and desk.ui.current == "Results" and not desk.busy() \
		and desk.ui.outcomes == menu and menu.get_popup() == popup and _state() == before, true)


func _highlight(tag: String, index: int) -> void:
	for down in [true, false]:
		mouse(menu.get_global_rect().get_center() - desk.global_position, MOUSE_BUTTON_LEFT, down)
		await process_frame
	for i in menu.item_count + 1:
		var current := popup.get_focused_item()
		if not popup.visible or current == index:
			break
		await _key(KEY_UP if current > index else KEY_DOWN)
	check(tag + ".highlight", [popup.visible, popup.is_embedded(), popup.get_focused_item()], [true, true, index])


func _close(tag: String, key: Key, index: int, picks: Array) -> void:
	var events := openings.duplicate()
	var reading: Dictionary = desk.reading.duplicate(true)
	if popup.visible:
		await _key(key)
	await process_frame
	check(tag + ".closed", [popup.visible, openings, menu.selected, choices], [false, events + ["hide"], index, picks])
	check(tag + ".focus", menu.has_focus() and root.gui_get_focus_owner() == menu and desk.reading == reading, true)


func _cutoff(tag: String, now: float, history: Array, rows: Array, index: int, highlight: int, values: Array) -> void:
	var owner := root.gui_get_focus_owner()
	var prior := [choices, openings].duplicate(true)
	_show(now, history)
	var reading: Dictionary = desk.reading.duplicate(true)
	await process_frame
	_sheet(tag, rows, index, values)
	check(tag + ".popup", _items(popup), rows)
	desk.ui.refresh()
	await process_frame
	check(tag + ".held", popup.visible and popup.get_focused_item() == highlight and root.gui_get_focus_owner() == owner \
		and menu.selected == index and [choices, openings] == prior and desk.reading == reading, true)


func _complete(history: Array) -> void:
	var earlier := history.slice(0, 2)
	_show(6522759.5, earlier, _result("node-3", -1.0))
	await process_frame
	check("waiting.latest", [menu.selected, menu.text, desk.ui.labels.period.text],
		[2, LIVE[2], "Waiting  →  6522759.50 s"])
	await _highlight("departure", 0)
	await _close("departure", KEY_ENTER, 0, [0])
	_sheet("waiting", LIVE, 0, DEPARTURE)
	_show(6522759.8241, earlier, _result("node-3", 6522759.7))
	await process_frame
	_sheet("firing", LIVE, 0, DEPARTURE)
	await _highlight("complete", 2)
	await capture("firing_popup")
	# Two receipts and one live burn become three receipts. Inspect the
	# open menu before Enter can trigger another refresh of the final row.
	await _cutoff("complete", 6522768.0, history, DONE, 0, 2, DEPARTURE)
	await capture("complete_popup")
	await _close("accept", KEY_ENTER, 2, [0, 2])
	_sheet("accepted", DONE, 2, ["6522759.70 s  →  6522767.67 s", "12.000 m/s", "12.000 m/s",
		"0.0000 m/s", "12.000 m/s", "0.000°", "6.000 kg"])


func _replace_waiting(history: Array) -> void:
	# Another order can take the first slot while a pilot edits on Burn.
	# Results sees the new live ID without seeing an intermediate disarm.
	_show(6522768.0, history, _result("node-4", -1.0))
	await process_frame
	check("growth.latest", [menu.selected, menu.text], [3, "node-4    /    live"])
	tap("Burn")
	await process_frame
	check("hidden", [desk.ui.current, menu.is_visible_in_tree(), popup.visible], ["Burn", false, false])
	_show(6522768.0, history, _result("node-5", -1.0))
	tap("Results")
	await process_frame
	var moved := DONE + ["node-5    /    live"]
	_sheet("replacement", moved, 3, ["Waiting  →  6522768.00 s", "12.000 m/s", "0.000 m/s",
		"12.0000 m/s", "0.000 m/s", "0.000°", "0.000 kg"])
	var active := _result("node-5", 6522768.0)
	_show(6522768.25, history, active)
	await process_frame
	_sheet("active", moved, 3, ["6522768.00 s  →  6522768.25 s", "12.000 m/s", "1.000 m/s",
		"11.0000 m/s", "1.000 m/s", "0.000°", "0.500 kg"])
	await _highlight("interrupted", 1)
	check("replacement.popup", _items(popup), moved)
	# Interrupt the selected burn while a different row has keyboard focus.
	var stopped := active.duplicate()
	stopped.ended_s = 6522768.5
	stopped.outcome = "Interrupted"
	var ended := DONE + ["node-5    /    Interrupted"]
	var values := ["6522768.00 s  →  6522768.50 s", "12.000 m/s", "1.000 m/s", "11.0000 m/s",
		"1.000 m/s", "0.000°", "0.500 kg"]
	await _cutoff("interrupted", 6522769.0, history + [stopped], ended, 3, 1, values)
	await _close("escape", KEY_ESCAPE, 3, [0, 2])
	_sheet("escaped", ended, 3, values)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	ship = vehicle("Aurora", R, 0.0)
	burns = Queue.new()
	desk = Desk.new()
	desk.position = Vector2(0, 76)
	desk.size = Vector2(1280, 724)
	root.add_child(desk)
	desk.present(ship, burns)
	await settle()
	desk.command_requested.connect(func(action, _args): actions.append(action))
	desk.advance.connect(func(_seconds): actions.append("advance"))
	desk.play_requested.connect(func(_enabled): actions.append("play"))
	desk.back.connect(func(): actions.append("back"))
	before = _state()
	tap("Results")
	menu = desk.ui.outcomes
	popup = menu.get_popup()
	menu.item_selected.connect(func(i): choices.append(i))
	popup.about_to_popup.connect(func(): openings.append("show"))
	popup.popup_hide.connect(func(): openings.append("hide"))
	check("empty", [menu.disabled, menu.text], [true, "No burns flown yet"])
	var first := _result("node-1", 455.0, 455.5)
	first.merge({"goal_mps": 4.0, "achieved_mps": 4.0, "spent_mps": 4.02, "used_kg": 2.5}, true)
	var history := [first, _result("node-2", 510.0, 510.5), _result("node-3", 6522759.7, 6522767.67)]
	await _complete(history)
	await _replace_waiting(history)
	check("inputs", [choices, openings, actions], [[0, 2], ["show", "hide", "show", "hide", "show", "hide"], []])
	check("untouched", desk.ship == ship and desk.queue == burns and _state() == before, true)
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)
