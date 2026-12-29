extends "res://tests/astrodynamics/atlas_selection.gd"
## Delay edits must never send an earlier pin to the shared flight clock.
const INVALID := "Enter a nonnegative inspection time."
var delay_field: LineEdit
var advance: Button
var jumps := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("delay." + id, actual, expected)


func _pin(tag: String, text: String, seconds: float) -> void:
	if not await _replace(tag, PANEL + "Time", text):
		return
	await press(KEY_ENTER)
	check(tag + ".pin", [atlas.pinned, atlas.cursor_s, atlas.delay_s(), advance.disabled, delay_field.has_focus()],
		[true, seconds, seconds, false, false])


func _unfinished(tag: String) -> void:
	if not await _replace(tag, PANEL + "Time", "1"):
		return
	# The E key contributes a lowercase e in the focused field.
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_E
		key.unicode = "e".unicode_at(0) if down else 0
		key.pressed = down
		root.push_input(key, true)
	_type(KEY_MINUS)
	await process_frame
	check(tag + ".unfinished", [delay_field.has_focus(), delay_field.text], [true, "1e-"])


func _edge(at: Vector2, down: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	mouse.position = at
	mouse.global_position = at
	mouse.pressed = down
	root.push_input(mouse, true)


func _attempt(tag: String, submit: bool, correct := false) -> void:
	# Keep each observation local so a faulty previous jump cannot hide the next one.
	var before := var_to_bytes(app.session.snapshot())
	var start := line.clock_s
	var ship = line.active()
	var tick: int = ship.state.tick
	var fuel: float = ship.state.fuel_kg
	var offset := jumps.size()
	await _pin(tag + ".start", "12", 12.0)
	await _unfinished(tag + ".edit")
	if submit:
		await press(KEY_ENTER)
		check(tag + ".submitted", [delay_field.has_focus(), atlas.warning, advance.disabled], [false, INVALID, true])
	if correct:
		await _pin(tag + ".fix", "5", 5.0)
		check(tag + ".message", atlas.warning, "")

	# click() refuses disabled controls. Send both real edges even if focus loss
	# disables Advance during the very press that moves focus out of Delay.
	var at := advance.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move, true)
	await process_frame
	check(tag + ".aim", advance.is_visible_in_tree() and root.gui_get_hovered_control() == advance
		and delay_field.has_focus() == (not submit), true)
	_edge(at, true)
	await process_frame
	var disabled := advance.disabled
	if not correct:
		var label: Label = atlas.console.get_node("Inspection")
		check(tag + ".warning", atlas.warning, INVALID)
		check(tag + ".retained", atlas.pinned and atlas.cursor_s == 12.0
			and label.is_visible_in_tree() and label.text.strip_edges().begins_with("PIN")
			and label.text.contains("+12.0 s"), true)
	check(tag + ".held", jumps.size() == offset and not deck.busy() and deck.rate == 0.0
		and var_to_bytes(app.session.snapshot()) == before, true)
	_edge(at, false)
	var expected := [5.0] if correct else []
	check(tag + ".signal", jumps.slice(offset), expected)
	check(tag + ".disabled", disabled, not correct)
	check(tag + ".goal", [deck.busy(), deck._goal, line.clock_s], [correct, start + 5.0 if correct else -1.0, start])
	await _wait()
	await physics_frame
	await process_frame
	check(tag + ".clock", [line.clock_s, ship.state.tick, deck.rate, deck.busy()],
		[start + 5.0 if correct else start, tick + 600 if correct else tick, 0.0, false])
	check(tag + ".once", jumps.slice(offset), expected)
	if not correct:
		check(tag + ".blocked", [advance.disabled, atlas.pinned, atlas.cursor_s], [true, true, 12.0])
	check(tag + ".schedule", deck.pages.current == atlas and line.active() == ship and line.control_owner() == owner
		and ship.state.fuel_kg == fuel and not line.burns().active() and line.burns().snapshot() == schedule, true)
	check(tag + ".workshop", var_to_bytes(app.session.snapshot()) == before, not correct)


func _ruler_center() -> void:
	var ruler: Control = atlas.console.get_node("Ruler")
	for down in [true, false]:
		_edge(ruler.get_global_rect().get_center(), down)
		await process_frame


func _editing() -> void:
	var before := var_to_bytes(app.session.snapshot())
	var offset := jumps.size()
	# The field presents only four decimals. Looking at the value or cancelling
	# an unfinished replacement must leave the precise original pin intact.
	await _pin("fraction", "12.03125", 12.03125)
	await type_digits(PANEL + "Time", "")
	check("fraction.focus", delay_field.has_focus(), true)
	await press(KEY_ENTER)
	check("fraction.untouched", [delay_field.has_focus(), atlas.cursor_s], [false, 12.03125])
	await _unfinished("cancel")
	await press(KEY_ESCAPE)
	check("cancel.restored", deck.pages.current == atlas and not delay_field.has_focus() and atlas.pinned
		and atlas.cursor_s == 12.03125 and not advance.disabled and atlas.warning.is_empty(), true)

	await _replace("span", PANEL + "Span", "0")
	await press(KEY_ENTER)
	var notice: String = atlas.warning
	check("span.invalid", notice, "Enter a positive forecast duration in seconds.")
	await _unfinished("span.delay")
	await press(KEY_ENTER)
	check("span.both", [atlas.warning, delay_field.accessibility_description, advance.disabled],
		[notice, INVALID, true])
	await _pin("other", "12", 12.0)
	check("span.preserved", atlas.warning, notice)
	await _replace("span.fix", PANEL + "Span", "120")
	await press(KEY_ENTER)
	check("span.ready", [atlas.span_s, atlas.warning], [120.0, ""])

	# Re-enter the same displayed value, including its fractional digits.
	var original := delay_field.text
	await _unfinished("same")
	await press(KEY_ENTER)
	check("same.error", [atlas.warning, advance.disabled], [INVALID, true])
	await _pin("same.again", original, 12.0)
	check("same.cleared", atlas.warning, "")

	await _unfinished("ruler")
	await press(KEY_ENTER)
	check("ruler.error", [atlas.warning, advance.disabled], [INVALID, true])
	await type_digits(PANEL + "Time", "")
	check("ruler.refocus", [delay_field.has_focus(), delay_field.text], [true, "1e-"])
	await _ruler_center()
	check("ruler.repin", [atlas.pinned, atlas.cursor_s, advance.disabled, atlas.warning],
		[true, atlas.end_s * 0.5, false, ""])
	check("ruler.restored", [delay_field.has_focus(), delay_field.text, delay_field.accessibility_description],
		[false, "60.0", ""])
	await _unfinished("now")
	await press(KEY_ENTER)
	check("now.error", [atlas.warning, advance.disabled], [INVALID, true])
	await click(PANEL + "Now")
	check("now.reset", [atlas.pinned, atlas.cursor_s, advance.disabled, atlas.warning], [false, 0.0, true, ""])
	check("editing.passive", jumps.size() == offset and not deck.busy() and deck.rate == 0.0
		and before == var_to_bytes(app.session.snapshot()), true)


func _ruler_advance() -> void:
	# The latest choice is the middle of the 120-second ruler. Losing focus
	# on Advance must not replace it with the earlier unfinished edit.
	var start := line.clock_s
	var offset := jumps.size()
	var ship = line.active()
	var tick: int = ship.state.tick
	var fuel: float = ship.state.fuel_kg
	await _pin("fresh", "12", 12.0)
	await _replace("draft", PANEL + "Time", "5")
	await _ruler_center()
	check("draft.selection", [delay_field.has_focus(), delay_field.text, atlas.cursor_s, advance.disabled],
		[false, "60.0", 60.0, false])
	var at := advance.get_global_rect().get_center()
	_edge(at, true)
	_edge(at, false)
	check("draft.signal", jumps.slice(offset), [60.0])
	check("draft.goal", [deck.busy(), deck._goal, line.clock_s], [true, start + 60.0, start])
	await _wait()
	await physics_frame
	await process_frame
	check("draft.clock", [line.clock_s, ship.state.tick, jumps.slice(offset)], [start + 60.0, tick + 7200, [60.0]])
	check("draft.flight", deck.pages.current == atlas and line.active() == ship and line.control_owner() == owner
		and ship.state.fuel_kg == fuel and line.burns().snapshot() == schedule and not deck.busy(), true)


func _journey() -> void:
	await _parking()
	if failed or not await _chart("local"):
		return
	delay_field = app.get_node(PANEL + "Time")
	advance = app.get_node(PANEL + "Advance")
	check("ready", owner == "manual" and atlas.console.section == "Orbit" and atlas.coast.pending_s == 0.0
		and delay_field.is_visible_in_tree() and delay_field.editable and advance.is_visible_in_tree() and advance.disabled
		and atlas.advance.is_connected(Callable(deck, "advance")), true)
	if failed:
		return
	atlas.advance.connect(func(seconds): jumps.append(seconds))
	atlas.play_requested.connect(func(_on): commands.append("play"))
	atlas.plan_requested.connect(func(_epoch, _peer): commands.append("plan"))
	atlas.proposal_requested.connect(func(_proposal): commands.append("review"))
	await _attempt("direct", false)
	await click(PANEL + "Now")
	await _attempt("enter", true)
	await click(PANEL + "Now")
	await _attempt("correct", true, true)
	await _editing()
	await _ruler_advance()
	check("total", [line.clock_s, line.active().state.tick, jumps], [485.0, 58200, [5.0, 60.0]])
	check("other_commands", commands, [])
