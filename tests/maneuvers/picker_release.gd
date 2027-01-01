extends "res://tests/maneuver_ui.gd"
## Releasing the press that opened a picker must leave its choice and editor alone.
## Use the flight deck so a stray Escape or play request also fails the test.
const Deck = preload("res://client/flightline/deck.gd")
const CLOCK_S := 23.75
const PAIR_S := 12.03125
const HOLD_US := 500000
var transfer := false
var proposal := {}
var deck
var picker: OptionButton
var popup: PopupMenu
var flight := {}
var orders := {}
var reading := {}
var edges := []
var choices := []
var indices := []
var openings := []
var anchor := Vector2.ZERO


func _key(code: Key, ctrl := false, character := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.unicode = character if down else 0
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _edge(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.window_id = root.get_window_id()
	event.position = anchor
	event.global_position = anchor
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


func _observe(event: InputEvent, source: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# Compare in the same coordinates even when the popup moves.
		var origin := Vector2(popup.position) if source == "popup" else picker.global_position
		edges.append([source, event.pressed, origin + event.position, event.global_position, event.button_mask])
	elif event is InputEventMouseMotion and edges.size() == 1 and event.global_position != anchor:
		edges.append(["drift", event.global_position])


func _paused() -> bool:
	var companion: bool = picker == desk.ui.peers
	var clock := PAIR_S if transfer else (0.0 if companion else CLOCK_S)
	return deck.pages.current == desk and not desk.running and not deck.busy() and deck.rate == 0.0 \
		and desk.ship == ship and desk.queue == burns and desk.reading == reading and burns.active() == (not companion) \
		and deck.session.line.clock_s == clock and ship.state.elapsed_s == clock and burns.snapshot() == orders \
		and deck.session.snapshot() == flight and actions.is_empty()


func _selection() -> Array:
	var ui = desk.ui
	if picker == ui.peers:
		var target_id := -1
		for record in deck.session.line.flights:
			if record.bodies[0] == desk.target:
				target_id = record.id
		var choice := [picker.selected, picker.text, desk.peers.find(desk.target), target_id]
		if transfer:
			choice.append_array([desk.solution.duplicate(true), ui.buttons.UsePair.disabled])
		return choice
	if picker == ui.outcomes:
		return [picker.selected, picker.text, ui.labels.period.text, ui.labels.goal.text, ui.labels.remaining.text]
	return [picker.selected, picker.text, ui.fields.Forward.text, desk.dirty, desk.has_burn_edit(),
		desk.selected_id, desk.editing.duplicate(), ui.read_edit()]


func _expected(index: int, dirty := false) -> Array:
	if picker == desk.ui.peers:
		# Plover is first in the transfer fleet. The other fleets put the active flight last.
		var record = deck.session.line.flights[index + int(transfer)]
		var choice := [index, "%02d    /    %s" % [record.id, record.blueprint.name], index, record.id]
		if transfer:
			choice.append_array([proposal if index == 0 else {}, index != 0])
		return choice
	if picker == desk.ui.outcomes:
		var live: bool = index == reading.history.size()
		var status := "live" if live else "Maneuver complete"
		var period := "Waiting  →  %.2f s" % (CLOCK_S if live else index * 0.25)
		return [index, "node-%d    /    %s" % [index + 1, status], period,
			"1.000 m/s" if live else "0.000 m/s", "1.0000 m/s" if live else "0.0000 m/s"]
	var row: Dictionary = reading.nodes[index].duplicate()
	if dirty:
		row.forward_mps = 7.0
	return [index, "Burn %02d    ·    T+%.2f s" % [index + 1, row.epoch_s], "7" if dirty else String.num(0.0, 12),
		dirty, dirty, "node-%d" % (index + 1), row, row]


func _hold(tag: String, tall: bool) -> void:
	var face := picker.get_global_rect()
	# With 22 burns only the lower strip of the button is at risk.
	anchor = face.get_center()
	if picker == desk.ui.nodes:
		anchor.y += 10
	elif picker == desk.ui.peers:
		# Headless uses a narrower popup than the rendered game.
		anchor.x -= 120
	var motion := InputEventMouseMotion.new()
	motion.window_id = root.get_window_id()
	motion.position = anchor
	motion.global_position = anchor
	motion.relative = anchor - root.get_mouse_position()
	motion.screen_relative = motion.relative
	root.push_input(motion, true)
	check(tag + ".aim", face.has_point(anchor) and root.gui_get_hovered_control() == picker
		and not popup.visible and openings.is_empty() and edges.is_empty(), true)
	var original := _selection()
	_edge(true)
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	var box := Rect2(popup.position, popup.size)
	var start := Time.get_ticks_usec()
	var held := popup.visible and popup.is_embedded() and popup.has_focus()
	while Time.get_ticks_usec() - start < HOLD_US:
		await process_frame
		held = held and popup.visible and Rect2(popup.position, popup.size) == box and picker.selected == original[0]
	if tall and DisplayServer.get_name() != "headless":
		# The top of a scrolling menu can extend above the planner.
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		DirAccess.make_dir_recursive_absolute("res://reports")
		check(tag + ".png", image.save_png("res://reports/" + tag + ".png"), OK)
	check(tag + ".held", held and Time.get_ticks_usec() - start >= HOLD_US and popup.visible
		and Rect2(popup.position, popup.size) == box and openings == ["open"] and choices.is_empty()
		and indices.is_empty() and _selection() == original and _paused(), true)
	check(tag + ".placement", box.has_area() and root.get_visible_rect().encloses(box)
		and not box.intersects(face) and (tall or box.position.y >= face.end.y), true)
	_edge(false)
	var immediate := popup.visible and _selection() == original
	await process_frame
	await process_frame
	check(tag + ".delivery", edges, [["picker", true, anchor, anchor, MOUSE_BUTTON_MASK_LEFT],
		["popup", false, anchor, anchor, 0]])
	check(tag + ".release", [immediate, popup.visible, openings, choices, indices], [true, true, ["open"], [], []])
	check(tag + ".preserved", _selection(), original)
	check(tag + ".paused", _paused(), true)


func _keyboard(tag: String) -> void:
	# If a faulty release already dismissed the popup, reopen it for the
	# Escape control. Sending Escape straight to the planner would leave it.
	var prior := _selection()
	var picked := choices.duplicate()
	var pressed := indices.duplicate()
	if not popup.visible and picker.has_focus():
		await _key(KEY_ENTER)
	var shown := openings.duplicate()
	var ready := popup.visible and popup.has_focus()
	if ready:
		await _key(KEY_ESCAPE)
		await process_frame
	check(tag + ".escape", ready and not popup.visible and picker.has_focus() and root.gui_get_focus_owner() == picker
		and openings == shown + ["hide"] and _selection() == prior and choices == picked
		and indices == pressed and _paused(), true)
	# Reopen from the keyboard. A highlight alone must not commit the row.
	var index := 0 if picker == desk.ui.outcomes else 2
	if transfer:
		index = picker.item_count - 1
	if not popup.visible and picker.has_focus():
		await _key(KEY_ENTER)
	for i in picker.item_count + 1:
		var current := popup.get_focused_item()
		if not popup.visible or current == index:
			break
		# Down wraps to the first receipt. Up wraps to the last companion.
		var wrap := index == 0 and current == picker.item_count - 1
		await _key(KEY_UP if transfer or (current > index and not wrap) else KEY_DOWN)
	check(tag + ".highlight", popup.visible and popup.get_focused_item() == index and index != prior[0]
		and _selection() == prior and choices == picked and indices == pressed, true)
	if popup.visible and popup.get_focused_item() == index:
		await _key(KEY_ENTER)
		await settle()
	check(tag + ".enter", not popup.visible and openings == shown + ["hide", "open", "hide"]
		and choices == picked + [index] and indices == pressed + [index], true)
	check(tag + ".choice", _selection(), _expected(index))
	check(tag + ".focus", root.gui_get_focus_owner() == picker and picker.has_focus() and _paused(), true)


func _fill(id: String, codes: Array) -> void:
	tap(id)
	await process_frame
	await _key(KEY_A, true)
	for code in codes:
		await _key(code, false, code)


func _plot_transfer(tag: String) -> void:
	await _fill("Horizon", [KEY_2])
	await _fill("Depart", [KEY_7, KEY_5, KEY_PERIOD, KEY_5])
	await _fill("Duration", [KEY_1, KEY_2, KEY_0])
	await settle()
	check(tag + ".inputs", desk.span_s == 2.0 and desk.ui.number("Depart") == 75.5
		and desk.ui.number("Duration") == 120.0 and desk.solution.is_empty(), true)
	tap("Solve")
	check(tag + ".started", desk.working(), true)
	await settle()
	proposal = desk.solution.duplicate(true)
	var epoch := func(row: Dictionary): return row.epoch_s
	check(tag + ".plotted", proposal.get("ok", false) and not proposal.has("destination")
		and proposal.get("nodes", []).map(epoch) == [75.5, 195.5]
		and desk.plot.result.get("nodes", []).map(epoch) == [75.5, 195.5], true)


func _exercise(kind: String, rows: int, tall := false) -> void:
	var tag := "picker_%s_%d" % [kind.to_lower(), rows]
	var results := kind == "Results"
	transfer = kind == "Transfer"
	var companion := kind == "Companion" or transfer
	for events in [edges, choices, indices, openings, actions]:
		events.clear()
	var book := Deck.Workshop.new()
	var line = book.line
	if companion:
		# For the transfer, Plover and Beacon House are already in orbit.
		if transfer:
			var pair: bool = line.rehearse() and line.berth("end") and line.advance(PAIR_S)
			check(tag + ".pair", pair, true)
			if not pair:
				return
		# The active flight itself is excluded from Companion.
		for i in range(line.flights.size(), rows + 1):
			if transfer and i == rows:
				# An unselected name can make the list too wide for either side.
				book.library.bench.rename_design("W".repeat(72))
			if not book.rollout():
				break
		if transfer:
			var ready: bool = line.flights.size() == rows + 1 and line.select(0)
			check(tag + ".flights", ready, true)
			if not ready:
				return
		else:
			check(tag + ".flights", line.flights.size() == rows + 1 and line.current().id == rows + 1, true)
	else:
		# Zero-impulse orders earn actual receipts on the pad. Leave the last
		# one waiting. For Schedule, all orders are still in the future.
		var nodes := []
		for i in rows:
			var completed: bool = results and i < rows - 1
			nodes.append({"epoch_s": i * 0.25 if completed else 120.0 + 60.0 * i, "forward_mps": 0.0,
				"outward_mps": 0.0 if completed else 1.0, "normal_mps": 0.0})
		check(tag + ".arm", book.rollout() and line.burn("replace", {"nodes": nodes}) and line.burn("arm")
			and line.advance_to(CLOCK_S), true)
	ship = line.active()
	burns = line.burns()
	deck = Deck.new()
	root.add_child(deck)
	deck.present(book)
	await process_frame
	flight = book.snapshot().duplicate(true)
	orders = burns.snapshot().duplicate(true)
	await _key(KEY_N)
	desk = deck.pages.current
	await settle()
	reading = desk.reading.duplicate(true)
	desk.command_requested.connect(func(action, _args): actions.append(action))
	desk.advance.connect(func(_seconds): actions.append("advance"))
	desk.play_requested.connect(func(_enabled): actions.append("play"))
	desk.back.connect(func(): actions.append("back"))
	picker = desk.ui.peers if companion else (desk.ui.outcomes if results else desk.ui.nodes)
	popup = picker.get_popup()
	picker.item_selected.connect(func(i): choices.append(i))
	popup.index_pressed.connect(func(i): indices.append(i))
	popup.about_to_popup.connect(func(): openings.append("open"))
	popup.popup_hide.connect(func(): openings.append("hide"))
	picker.gui_input.connect(_observe.bind("picker"))
	popup.window_input.connect(_observe.bind("popup"))
	if companion:
		tap("Target")
	elif results:
		tap("Results")
	else:
		# Select Burn 02 on the ruler without opening Schedule.
		var bar = desk.ui.ruler
		click(bar.global_position - desk.global_position + Vector2(bar._pixel(180.0), 36))
		await settle()
		tap("Forward")
		await process_frame
		await _key(KEY_A, true)
		await _key(KEY_7, false, "7".unicode_at(0))
	await settle()
	if transfer:
		check(tag + ".names", picker.item_count == rows and picker.get_item_text(0) == "02    /    Beacon House"
			and picker.get_item_text(rows - 1) == "27    /    " + "W".repeat(72), true)
		await _plot_transfer(tag)
	check(tag + ".rows", picker.is_visible_in_tree() and not picker.disabled and picker.item_count == rows
		and popup.item_count == rows and reading.history.size() == (rows - 1 if results else 0) and _paused(), true)
	check(tag + ".initial", _selection(), _expected(0 if companion else (rows - 1 if results else 1), picker == desk.ui.nodes))
	await _hold(tag, tall)
	if transfer:
		check(tag + ".available", desk.solution == proposal and desk.ui.buttons.UsePair.is_visible_in_tree()
			and not desk.ui.buttons.UsePair.disabled, true)
	await _keyboard(tag)
	if transfer:
		check(tag + ".retired", desk.solution.is_empty() and desk.ui.buttons.UsePair.disabled
			and choices == [rows - 1] and indices == choices, true)
	deck.queue_free()
	await process_frame


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	check("picker.canvas", root.get_visible_rect(), Rect2(0, 0, 1280, 800))
	await _exercise("Results", 3)
	await _exercise("Results", 96, true)
	await _exercise("Schedule", 21)
	await _exercise("Schedule", 22, true)
	await _exercise("Companion", 3)
	await _exercise("Companion", 26, true)
	await _exercise("Transfer", 26, true)
	print("DONE ", checks)
	quit(1 if failures else 0)
