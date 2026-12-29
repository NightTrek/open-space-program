extends "res://tests/maneuver_ui.gd"
## Show both endpoints to hundredths of a second, even when the flight
## clock has moved on from the selected burn.
const TITLES := {"period": "Flight clock", "goal": "Requested Δv", "achieved": "Delivered Δv",
	"remaining": "Vector residual", "spent": "Engine Δv", "direction": "Pointing error", "cost": "Propellant used"}


func _fits(label: Label) -> bool:
	# Measure the untrimmed string. A label can report one line even when
	# the renderer has replaced the last few digits with an ellipsis.
	var px := label.get_theme_font_size("font_size")
	var ink := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	ink += label.get_theme_stylebox("normal").get_minimum_size()
	var box := label.get_global_rect()
	var visible := root.get_visible_rect().intersection(box)
	var parent := label.get_parent()
	while parent is Control:
		if parent.clip_contents:
			visible = visible.intersection(parent.get_global_rect())
		parent = parent.get_parent()
	if label == desk.ui.labels.period:
		print(label.text, " needs ", ink.x, " px at ", px, " px, visible width ", visible.size.x)
	return label.is_visible_in_tree() and visible == box and ink.x <= visible.size.x and ink.y <= visible.size.y \
		and label.visible_ratio == 1.0 and label.get_line_count() == 1 and label.get_visible_line_count() == 1


func _rows(empty: bool) -> Array:
	var ui = desk.ui
	var picker: Rect2 = ui.outcomes.get_global_rect()
	var height: float = ui.labels.assessment.global_position.y - picker.end.y
	var area := Rect2(picker.position.x, picker.end.y, picker.size.x, height)
	var labels: Array = ui.pages.Results.find_children("*", "Label", true, false)
	var occupied := []
	var issues := []
	for key in TITLES:
		var captions := labels.filter(func(n): return n.text == TITLES[key])
		if captions.size() != 1:
			issues.append(key + ".caption")
			continue
		var value: Label = ui.labels[key]
		if not _fits(captions.front()) or (key != "period" and not _fits(value)):
			issues.append(key + ".fit")
		if value.text.is_empty() or (value.text == "—") != empty:
			issues.append(key + ".value")
		for label in [captions.front(), value]:
			var box: Rect2 = label.get_global_rect()
			if not area.encloses(box) or occupied.any(func(other): return other.intersects(box)):
				issues.append(key + ".bounds")
			occupied.append(box)
	return issues


func _receipt(tag: String, count: int, index: int, caption: String, interval: String) -> void:
	await process_frame
	var menu: OptionButton = desk.ui.outcomes
	var value: Label = desk.ui.labels.period
	var id := "clock." + tag
	check(id + ".picker", [menu.is_visible_in_tree(), menu.disabled, menu.item_count, menu.selected, menu.text],
		[true, count == 0, maxi(count, 1), index, caption])
	check(id + ".interval", value.text, interval)
	check(id + ".fit", _fits(value) and value.get_theme_font_size("font_size") == 15, true)
	check(id + ".rows", _rows(count == 0), [])


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _first() -> void:
	var menu: OptionButton = desk.ui.outcomes
	var popup := menu.get_popup()
	var picks := []
	menu.item_selected.connect(func(i): picks.append(i))
	for down in [true, false]:
		mouse(menu.get_global_rect().get_center() - desk.global_position, MOUSE_BUTTON_LEFT, down)
		await process_frame
	check("clock.open", popup.visible, true)
	for i in menu.item_count:
		var index := popup.get_focused_item()
		if index == 0:
			break
		await _key(KEY_UP if index > 0 else KEY_DOWN)
	await _key(KEY_ENTER)
	check("clock.picked", [popup.visible, menu.selected, picks], [false, 0, [0]])


# Supply only presentation data to the live controls. The same queue and
# physical ship stay on the desk while the clock and receipts change.
func _result(id: String, start: float, end := -1.0) -> Dictionary:
	var delivered := 12.0 if end >= 0.0 else (0.0 if start < 0.0 else 1.0)
	var row := {"id": id, "started_s": start, "goal_mps": 12.0, "achieved_mps": delivered,
		"left_mps": 12.0 - delivered, "spent_mps": delivered, "error_rad": 0.0, "used_kg": delivered * 0.5}
	if end >= 0.0:
		row.ended_s = end
		row.outcome = "Maneuver complete"
	return row


func _show(now: float, history: Array, progress := {}) -> void:
	var reading := burns.view(ship)
	reading.now_s = now
	reading.epoch_s = now
	reading.history = history
	reading.progress = progress
	if progress:
		reading.armed = true
		reading.status = "Coasting" if progress.started_s < 0.0 else "Firing"
		reading.active_id = progress.id
		reading.nodes = [{"id": progress.id, "epoch_s": 6522759.7,
			"forward_mps": 12.0, "outward_mps": 0.0, "normal_mps": 0.0}]
	else:
		reading.status = history.back().outcome
	desk.reading = reading
	desk.ui.refresh()


func run() -> void:
	ship = vehicle("Aurora", R, 0.0)
	burns = Queue.new()
	desk = Desk.new()
	desk.position = Vector2(0, 76)
	desk.size = Vector2(1280, 724)
	root.add_child(desk)
	desk.present(ship, burns)
	await settle()
	var before := [ship.snapshot(), burns.snapshot(), desk.editing.duplicate(true)]
	desk.command_requested.connect(func(action, _args): actions.append(action))
	desk.advance.connect(func(_seconds): actions.append("advance"))
	desk.play_requested.connect(func(_enabled): actions.append("play"))
	tap("Results")
	check("clock.results", desk.ui.current == "Results" and desk.ui.pages.Results.is_visible_in_tree(), true)
	await _receipt("empty", 0, 0, "No burns flown yet", "—")
	var short := _result("node-1", 455.0, 455.5)
	_show(6522759.5, [short], _result("node-2", -1.0))
	await _receipt("waiting", 2, 1, "node-2    /    live", "Waiting  →  6522759.50 s")
	_show(6522759.8241, [short], _result("node-2", 6522759.7))
	await _receipt("live", 2, 1, "node-2    /    live", "6522759.70 s  →  6522759.82 s")
	var arrival := _result("node-3", 10907470.408333, 10907487.258333)
	_show(10911987.8241, [short, _result("node-2", 6522759.7, 6522767.67), arrival])
	await _receipt("settled", 3, 2, "node-3    /    Maneuver complete", "10907470.41 s  →  10907487.26 s")
	var reading: Dictionary = desk.reading.duplicate(true)
	await _first()
	await _receipt("short", 3, 0, "node-1    /    Maneuver complete", "455.00 s  →  455.50 s")
	check("clock.passive", actions.is_empty() and desk.reading == reading
		and [ship.snapshot(), burns.snapshot(), desk.editing] == before, true)
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)
