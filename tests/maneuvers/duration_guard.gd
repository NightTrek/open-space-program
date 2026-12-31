extends "res://tests/burn_day.gd"
## The duration field can be unfinished while the last valid forecast
## remains on screen. Follow both through editing and a real clock step.
const DURATION := "Enter a nonnegative forecast duration in seconds."
const COMPUTING := "Computing on a separate flight copy. You can still edit, fly or stop the forecast."
const LIVE := "The vessel positions are live. Pause for a new forecast."
const STEP := "Enter a nonnegative time step in seconds."
const BURN := "Use finite components and a nonnegative burn epoch."
const CLOCK_LIMIT := "The forecast interval exceeds the flight clock."
const DRAFT := {"id":"draft", "epoch_s":480.0, "forward_mps":0.0, "outward_mps":0.0, "normal_mps":0.0}
var orders := []
var requested := []
var submissions := []
var schedule := {}
var frozen := PackedByteArray()
var prior := {}
var normal := ""


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("duration." + id, actual, expected)


func _stamp() -> PackedByteArray:
	return var_to_bytes([app.session.snapshot(), line.active().state])


func _focus_field(field: LineEdit, settle := true, x := -1) -> bool:
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		mouse.position = field.get_global_rect().get_center()
		if x >= 0:
			mouse.position.x = field.global_position.x + x
		mouse.pressed = down
		root.push_input(mouse, true)
		if settle:
			await process_frame
	return field.is_visible_in_tree() and field.editable and field.has_focus() and field.is_editing()


func _replace(tag: String, field: LineEdit, raw: String, settle := true) -> void:
	var ready := await _focus_field(field, settle)
	# Ctrl+A and a single digit can repair the same span without passing
	# through any other valid forecast duration.
	for i in range(-1, raw.length()):
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_A if i < 0 else raw.unicode_at(i)
			event.unicode = 0 if i < 0 else event.keycode
			event.ctrl_pressed = i < 0
			event.pressed = down
			root.push_input(event, true)
	if settle:
		await _wait()
	check(tag + ".input", [ready, field.has_focus(), field.text], [true, true, raw])


func _hint(tag: String, text: String, warning: String) -> void:
	var label: Label = planner.ui.labels.hint
	check(tag + ".hint", [planner.warning, label.text, label.tooltip_text, label.is_visible_in_tree()],
		[warning, text, text, true])


func _step(tag: String, start: float) -> void:
	var ui = planner.ui
	check(tag + ".ready", ui.buttons.Advance.is_visible_in_tree() and not ui.buttons.Advance.disabled \
		and ui.fields.Interval.text == "120" and _stamp() == frozen, true)
	requested.append(["advance", 120.0])
	_tap(_path("Advance"))
	check(tag + ".pending", [orders, deck.busy(), planner.running, deck._goal, line.clock_s, _stamp() == frozen],
		[requested, true, true, start + 120.0, start, true])
	_hint(tag + ".live", LIVE, "")
	if tag == "move":
		# A pending step still owns the clock. Rehearse should explain
		# the refusal without pausing or starting any work.
		_tap(_path("Preview"))
		_hint("refused", DURATION, DURATION)
		check("refused.pending", [orders, deck.busy(), planner.running, deck._goal, line.clock_s,
			_stamp() == frozen, planner.working()], [requested, true, true, start + 120.0, start, true, false])
	await _wait()
	var stop := start + 120.0
	check(tag + ".stopped", [line.clock_s, planner.reading.now_s, line.active().state.tick, line.active().state.partial_tick,
		deck.rate, deck.busy(), planner.running, orders], [stop, stop, int(stop * 120), 0.0, 0.0, false, false, requested])
	frozen = _stamp()


func _paused(tag: String, raw: String, span: float, fresh := false) -> void:
	var ui = planner.ui
	var parsed: float = ui.number("Horizon")
	var points: Array = planner.trace.get("points", [])
	check(tag + ".duration", [ui.fields.Horizon.text, is_nan(parsed) if raw == "." else parsed == span, planner.span_s],
		[raw, true, span])
	check(tag + ".plot", points.size() > 1 and points.front().epoch_s == line.clock_s \
		and points.back().epoch_s == line.clock_s + span and is_same(planner.plot.result, planner.trace) \
		and is_same(prior, planner.trace) == (not fresh) and not planner.busy(), true)
	prior = planner.trace
	check(tag + ".flight", _stamp() == frozen and not deck.busy() and not planner.running and deck.rate == 0.0 \
		and orders == requested and line.control_owner() == "manual" and line.burns().snapshot() == schedule, true)
	check(tag + ".draft", ui.fields.Epoch.text == "480.0" and ui.read_edit() == DRAFT and planner.editing == DRAFT \
		and not planner.has_burn_edit() and planner.proposed().is_empty() and ui.buttons.Arm.disabled, true)
	_hint(tag, DURATION if raw == "." else normal, DURATION if raw == "." else "")


func _priorities() -> void:
	var fields: Dictionary = planner.ui.fields
	await _replace("unfinished", fields.Horizon, ".")
	await _replace("bad_step", fields.Interval, ".")
	await _desk("Advance")
	_hint("rejected", STEP, STEP)
	await _replace("other", fields.Horizon, "2")
	_hint("other", STEP, STEP)
	check("other.local", _stamp() == frozen and orders == requested and is_same(prior, planner.trace), true)
	await _replace("interval", fields.Interval, "120")
	# After the step is repaired, Rehearse must explain why this new
	# request cannot run. It is no longer the step that is invalid.
	await _replace("retry", fields.Horizon, ".")
	var clicks := []
	var preview: Button = planner.ui.buttons.Preview
	preview.pressed.connect(func(): clicks.append("preview"), CONNECT_ONE_SHOT)
	_tap(_path("Preview"))
	check("retry.pressed", [clicks, planner.busy(), planner._workers.size()], [["preview"], false, 0])
	_paused("retry", ".", 2.0)
	var original: String = fields.Forward.text
	await _replace("component", fields.Forward, ".")
	_hint("component", BURN, BURN)
	await _replace("both", fields.Horizon, ".")
	await _desk("Preview")
	_hint("unfinished_burn", BURN, BURN)
	await _replace("burn", fields.Horizon, "2")
	_hint("burn", BURN, BURN)
	check("burn.unfinished", fields.Forward.text == "." and planner.ui.read_edit().is_empty(), true)
	await _replace("restore", fields.Forward, original)
	_paused("restored", "2", 2.0, true)


func _rejection() -> void:
	# This finite duration is too large for the flight clock. The chart
	# still belongs to the preceding 2 s forecast, even after a repair.
	var field: LineEdit = planner.ui.fields.Horizon
	await _replace("limit", field, "1e18")
	_hint("limit", CLOCK_LIMIT, CLOCK_LIMIT)
	check("limit.previous", planner.span_s == 1.0e18 and is_same(prior, planner.trace) \
		and planner.forecast_note() == "Previous forecast" and not planner.busy(), true)
	await _replace("negative", field, "-1e18")
	_hint("negative", CLOCK_LIMIT, CLOCK_LIMIT)
	check("negative.local", planner.span_s == 1.0e18 and is_same(prior, planner.trace) \
		and field.has_focus() and _stamp() == frozen and orders == requested, true)
	await press(KEY_HOME)
	await press(KEY_DELETE)
	await _wait()
	check("unsigned.raw", [field.text, planner.ui.number("Horizon"), planner.span_s], ["1e18", 1.0e18, 1.0e18])
	_hint("unsigned", CLOCK_LIMIT, CLOCK_LIMIT)
	check("unsigned.previous", is_same(prior, planner.trace) and planner.forecast_note() == "Previous forecast" \
		and not planner.busy() and _stamp() == frozen and orders == requested, true)
	await _replace("recover", field, "2")
	_paused("recover", "2", 2.0, true)


func _watch() -> void:
	planner.command_requested.connect(func(action, args): orders.append([action, args.duplicate(true)]))
	planner.advance.connect(func(seconds): orders.append(["advance", seconds]))
	planner.play_requested.connect(func(enabled): orders.append(["play", enabled]))
	schedule = line.burns().snapshot()
	frozen = _stamp()


func _unchanged() -> bool:
	return _stamp() == frozen and orders == requested and not deck.busy() and deck.rate == 0.0 \
		and not planner.running and line.control_owner() == "manual" and line.burns().snapshot() == schedule


func _refusal(tag: String, id: String, expected: String) -> void:
	var button: Button = planner.ui.buttons[id]
	var before: Dictionary = planner.trace
	var clicks := []
	button.pressed.connect(func(): clicks.append(id), CONNECT_ONE_SHOT)
	# Exercise an unfinished exponent even if it parses as one second.
	# Never submit an oversized positive span if the edit itself failed.
	var span: float = planner.ui.number("Horizon")
	if id != "Preview" or not is_finite(span) or span < 0.0 or span == 1.0:
		_tap(_path(id))
	check(tag + ".pressed", [clicks, planner.busy(), planner._workers.size()], [[id], false, 0])
	var hint: Label = planner.ui.labels.hint
	var immediate := [planner.warning, hint.text, hint.tooltip_text]
	await _wait()
	_hint(tag, expected, expected)
	check(tag + ".kept", immediate == [planner.warning, hint.text, hint.tooltip_text] \
		and _unchanged() and not planner.busy() \
		and is_same(before, planner.trace) and is_same(before, planner.plot.result), true)


func _retry(tag: String, raw: String, expected: String) -> void:
	var fields: Dictionary = planner.ui.fields
	await _replace(tag + ".step", fields.Interval, ".")
	await _refusal(tag + ".advance", "Advance", STEP)
	await _replace(tag + ".fixed", fields.Interval, "120")
	await _replace(tag + ".span", fields.Horizon, raw)
	var value: float = planner.ui.number("Horizon")
	check(tag + ".inputs", planner.ui.number("Interval") == 120.0 and planner.editing == DRAFT \
		and planner.ui.read_edit().is_empty() == (expected == BURN) \
		and (is_nan(value) if raw == "." else value == -1.0e18), true)
	await _refusal(tag + ".retry", "Preview", expected)


func _overwritten() -> void:
	# Advance can replace either warning. A fresh request needs to
	# explain the remaining problem after the step has been repaired.
	var fields: Dictionary = planner.ui.fields
	var original: String = fields.Forward.text
	await _replace("component_error", fields.Forward, ".")
	_hint("component_error", BURN, BURN)
	await _retry("component_error", ".", BURN)
	await _replace("component_fixed", fields.Forward, original)
	await _replace("fresh", fields.Horizon, "3")
	_paused("fresh", "3", 3.0, true)
	await _replace("clock_error", fields.Horizon, "1e18")
	_hint("clock_error", CLOCK_LIMIT, CLOCK_LIMIT)
	await _retry("clock_error", "-1e18", DURATION)
	check("clock_error.plot", is_same(prior, planner.trace) and planner.forecast_note() == "Previous forecast", true)
	# Returning to the rejected interval should restore its reason.
	var focused := await _focus_field(fields.Horizon)
	await press(KEY_HOME)
	await press(KEY_DELETE)
	await _wait()
	check("clock_error.repaired", [focused, fields.Horizon.text, planner.ui.number("Horizon"), planner.span_s],
		[true, "1e18", 1.0e18, 1.0e18])
	_hint("clock_error.restored", CLOCK_LIMIT, CLOCK_LIMIT)
	check("clock_error.same", is_same(prior, planner.trace) and planner.forecast_note() == "Previous forecast" \
		and _unchanged(), true)
	await _replace("finish", fields.Horizon, "2")
	_paused("finish", "2", 2.0, true)


# Enter is an explicit duration submission. Preserve a genuine Step
# error, but stop directing the pilot back to a step already repaired.
func _submit_after_step() -> void:
	var fields: Dictionary = planner.ui.fields
	await _replace("enter.bad_step", fields.Interval, ".")
	await _refusal("enter.advance", "Advance", STEP)
	for fixed in [false, true]:
		var tag := "enter.fixed" if fixed else "enter.invalid"
		if fixed:
			await _replace("enter.interval", fields.Interval, "120")
		await _replace(tag + ".value", fields.Horizon, ".")
		var sent := submissions.size()
		_duration_key(KEY_ENTER)
		check(tag + ".sent", submissions.slice(sent), ["."])
		var reason := DURATION if fixed else STEP
		_hint(tag + ".immediate", reason, reason)
		await _wait()
		_hint(tag, reason, reason)
		check(tag + ".kept", fields.Horizon.text == "." and planner.span_s == 2.0
			and not planner.busy() and _unchanged() and planner.editing == DRAFT
			and is_same(prior, planner.trace) and is_same(prior, planner.plot.result), true)
	await _replace("enter.restore", fields.Horizon, "2")
	_paused("enter.restored", "2", 2.0)


func _exponent() -> void:
	# An unfinished exponent can silently parse as the same one second.
	# Rehearse must leave the existing physical trial alone in that case.
	var field: LineEdit = planner.ui.fields.Horizon
	await _replace("exponent.one", field, "1")
	await _desk("Preview")
	var trial: Dictionary = planner.trace
	check("exponent.trial", planner.physical and planner.span_s == 1.0 and not trial.is_empty() \
		and is_same(trial, planner.plot.result) and _unchanged(), true)
	await _replace("exponent.unfinished", field, "1e-")
	_hint("exponent.unfinished", DURATION, DURATION)
	check("exponent.unfinished.parse", is_nan(planner.ui.number("Horizon")), true)
	check("exponent.retained", planner.physical and planner.span_s == 1.0 and is_same(trial, planner.trace) \
		and _unchanged(), true)
	await _refusal("exponent.request", "Preview", DURATION)
	check("exponent.text", [field.text, planner.span_s, planner.physical], ["1e-", 1.0, true])

	var retained: Dictionary = planner.trace
	await _replace("exponent.repair", field, "1e-0")
	_hint("exponent.repair", normal, "")
	check("exponent.repaired", planner.ui.number("Horizon") == 1.0 and planner.span_s == 1.0 \
		and planner.physical and is_same(retained, planner.trace) and _unchanged(), true)
	_tap(_path("Preview"))
	check("exponent.retry", planner.working() and planner.warning.is_empty(), true)
	await _wait()
	check("exponent.completed", planner.physical and not is_same(retained, planner.trace) \
		and is_same(planner.trace, planner.plot.result) and field.text == "1e-0" and _unchanged(), true)


func _offer(tag: String) -> void:
	# The ruler starts now. The plot starts at the last solved tick,
	# 0.00625 s earlier. Both must include the capture burn.
	var chart: Array = planner.plot.result.get("nodes", [])
	var ticks: Array = planner.ui.ruler._ticks()
	var epoch := func(row: Dictionary): return row.epoch_s
	check(tag + ".ruler", ticks.map(epoch), [75.5, 195.5])
	check(tag + ".chart", chart.map(epoch), [75.5, 195.5])


func _transfer_edit(peer: PackedByteArray) -> void:
	var ui = planner.ui
	var field: LineEdit = ui.fields.Horizon
	var expanded := 195.5 - 12.03125
	check("transfer.control", [planner.span_s, ui.number("Horizon")], [expanded, expanded])
	_offer("transfer.control")
	await _replace("transfer.short", field, "2")
	var guidance: String = ui.labels.hint.text
	check("transfer.reset", planner.solution.is_empty() and planner.span_s == 2.0 \
		and ui.buttons.UsePair.disabled and not planner.has_burn_edit() and guidance not in ["", DURATION, COMPUTING] \
		and planner.warning.is_empty() and _unchanged(), true)
	var before: Dictionary = planner.trace
	# Send the edit in the same input batch as Plot transfer, before
	# even a fast worker can post its result to the desk.
	_tap(_path("Solve"))
	await _replace("transfer.pending", field, ".", false)
	check("transfer.pending.job", planner.working() and ui.buttons.Solve.text == "Stop forecast" \
		and is_nan(ui.number("Horizon")) and planner.span_s == 2.0 and is_same(before, planner.trace), true)
	_hint("transfer.pending", COMPUTING, "")
	await _wait()
	var result: Dictionary = planner.trace
	var points: Array = result.get("points", [])
	var nodes: Array = planner.solution.get("nodes", [])
	check("transfer.expanded", planner.solution.get("ok", false) and nodes.size() == 2 \
		and nodes[0].epoch_s == 75.5 and nodes[1].epoch_s == 195.5 and not ui.buttons.UsePair.disabled \
		and planner.span_s == expanded and points.size() > 1 and points.back().epoch_s == 195.5 \
		and is_same(result, planner.plot.result) and not is_same(before, result), true)
	check("transfer.text", field.has_focus() and field.text == "." and is_nan(ui.number("Horizon")), true)
	_hint("transfer.finished", DURATION, DURATION)
	_offer("transfer.finished")
	await capture("duration_transfer")
	await press(KEY_TAB)
	await _wait()
	check("transfer.blur", not field.has_focus() and field.text == "." and is_same(result, planner.trace) \
		and not ui.buttons.UsePair.disabled and _unchanged(), true)
	_hint("transfer.blur", DURATION, DURATION)
	await _replace("transfer.repair", field, "2")
	_hint("transfer.repair", guidance, "")
	check("transfer.repaired", planner.span_s == 2.0 and ui.number("Horizon") == 2.0 \
		and planner.solution.is_empty() and ui.buttons.UsePair.disabled and _unchanged() \
		and peer == var_to_bytes(planner.target.state), true)


func _pair(tag: String, now: float) -> void:
	line = app.session.line
	check(tag + ".pair", line.rehearse() and line.berth("end") and line.advance(now), true)
	app.show_page("Range")
	deck = app.panels.Range
	await process_frame
	await press(KEY_N)
	planner = deck.get_node("Planner")
	await _wait()
	_watch()
	check(tag + ".companion", planner.target == line.flights[1].bodies[0] and _unchanged(), true)


func _point_at_ruler(event: InputEventMouse, local: Vector2, down: bool) -> void:
	event.position = planner.ui.ruler.get_global_rect().position + local
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)
	await _wait()


# The point belongs to the offer even when adding the fitted duration
# back to the current clock reconstructs one step before the command.
func _ruler_offer() -> void:
	await _pair("ruler", 16.08)
	await _desk("Target")
	var ui = planner.ui
	await _replace("ruler.span", ui.fields.Horizon, "2")
	await _replace("ruler.depart", ui.fields.Depart, "75.5")
	await _replace("ruler.duration", ui.fields.Duration, "120.03")
	_tap(_path("Solve"))
	check("ruler.started", planner.working(), true)
	await _wait()
	var offer: Dictionary = planner.solution
	var trace: Dictionary = planner.trace
	var span := 195.53 - 16.08
	check("ruler.fitted", offer.get("ok", false) and planner.span_s == span and ui.number("Horizon") == span
		and planner.reading.now_s + span < 195.53 and _unchanged(), true)
	check("ruler.plot", trace.get("nodes", []).map(func(n): return n.epoch_s), [75.5, 195.53])
	var ruler = ui.ruler
	var edge := Vector2(813, 36)
	var inside := edge - Vector2(80, 0)
	await _point_at_ruler(InputEventMouseMotion.new(), edge, false)
	var ticks: Array = ruler._ticks()
	var hit: Dictionary = ruler._nearest(ticks, ruler._pointer)
	check("ruler.ticks", ticks.map(func(n): return n.epoch_s), [75.5, 195.53])
	check("ruler.hover", hit.get("id") == "offer-1" and hit.x == edge.x
		and "Transfer · View only" in ruler._hover(hit) and "T+195.53 s" in ruler._hover(hit), true)
	await capture("duration_ruler")
	if DisplayServer.get_name() != "headless":
		var frame := root.get_texture().get_image()
		var point := Vector2i(ruler.get_global_rect().position + edge)
		# The central nine pixels belong to the mint transfer dot.
		var ink := 0
		for y in range(point.y - 1, point.y + 2):
			for x in range(point.x - 1, point.x + 2):
				var pixel := frame.get_pixel(x, y)
				if pixel.g > 0.7 and pixel.r < 0.65 and pixel.b > 0.58 and pixel.g > pixel.b:
					ink += 1
		check("ruler.ink", ink, 9)
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	await _point_at_ruler(button, edge, true)
	check("ruler.press", not ruler._dragging and ui.current == "Target" and is_same(offer, planner.solution), true)
	var motion := InputEventMouseMotion.new()
	motion.relative = inside - edge
	await _point_at_ruler(motion, inside, true)
	check("ruler.drag", ruler._pointer == inside.x and not planner.has_burn_edit()
		and is_same(offer, planner.solution) and is_same(trace, planner.trace), true)
	button = InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	await _point_at_ruler(button, inside, false)
	check("ruler.release", ui.current == "Target" and not ui.buttons.UsePair.disabled and not planner.has_burn_edit()
		and is_same(offer, planner.solution) and is_same(trace, planner.trace) and is_same(trace, planner.plot.result), true)
	check("ruler.passive", line.clock_s == 16.08 and _unchanged() and schedule.nodes.is_empty()
		and not line.burns().active(), true)
	await _prefix_offer()


func _duration_key(code: Key, character := "", shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.unicode = character.unicode_at(0) if down and character else 0
		event.shift_pressed = shift
		event.pressed = down
		root.push_input(event, true)


func _select_second_digit() -> void:
	_duration_key(KEY_HOME)
	_duration_key(KEY_RIGHT)
	_duration_key(KEY_RIGHT, "", true)


# Reuse the paused Target setup with departure 75.5 and flight time 120.03.
# A focused field and a live edit can both read 2.0 when the offer arrives.
# Only the live edit still needs its caret for the next keystroke.
func _prefix_offer() -> void:
	var ui = planner.ui
	var field: LineEdit = ui.fields.Horizon
	var peer := var_to_bytes(planner.target.state)
	var span: float = 195.53 - planner.reading.now_s
	var sent := []
	field.text_submitted.connect(func(value): sent.append(value))
	for edit: String in ["untouched", "active", "delete"]:
		var tag := "prefix." + edit
		var active := edit != "untouched"
		await _replace(tag, field, "2" if active else "2.0")
		var before: Dictionary = planner.trace
		check(tag + ".ready", planner.span_s == 2.0 and planner.solution.is_empty()
			and not ui.buttons.Solve.disabled and not planner.busy() and _unchanged(), true)
		# Keep the real click and keystrokes in one input batch before the
		# desk can publish even a fast worker's result.
		_tap(_path("Solve"))
		var focused := await _focus_field(field, false)
		if active:
			_duration_key(KEY_END)
			_duration_key(KEY_PERIOD, ".")
			_duration_key(KEY_0, "0")
		check(tag + ".pending", focused and field.text == "2.0" and ui.number("Horizon") == 2.0
			and planner.working() and planner.span_s == 2.0 and is_same(before, planner.trace)
			and (not active or (field.caret_column == 3 and not field.has_selection())), true)
		await _wait()
		var result: Dictionary = planner.trace
		check(tag + ".fit", planner.solution.get("ok", false) and not ui.buttons.UsePair.disabled
			and planner.span_s == span and not is_same(before, result) and is_same(result, planner.plot.result)
			and result.get("nodes", []).map(func(n): return n.epoch_s) == [75.5, 195.53]
			and sent.is_empty() and _unchanged() and peer == var_to_bytes(planner.target.state), true)
		if not active:
			check(tag + ".label", field.text == String.num(span, 12) and ui.number("Horizon") == span, true)
			continue
		check(tag + ".caret", [field.text, field.caret_column, field.has_selection(), field.has_focus(),
			field.is_editing(), ui.number("Horizon")], ["2.0", 3, false, true, true, 2.0])
		if edit == "delete":
			# Leave the field before the deferred text_changed from Delete.
			var frame := Engine.get_process_frames()
			_duration_key(KEY_LEFT)
			_duration_key(KEY_LEFT, "", true)
			var selected := field.get_selected_text()
			_duration_key(KEY_DELETE)
			var deleted := field.text
			_duration_key(KEY_TAB)
			check(tag + ".batch", [selected, deleted, Engine.get_process_frames() - frame],
				[".", "20", 0])
			await _wait()
			check(tag + ".accepted", [field.text, field.has_focus(), field.is_editing(),
				ui.number("Horizon"), planner.span_s], ["20", false, false, 20.0, 20.0])
			var points: Array = planner.trace.get("points", [])
			check(tag + ".chart", points.size() > 1 and points.back().time_s == 20.0, true)
		else:
			_duration_key(KEY_5, "5")
			await _wait()
			check(tag + ".digit", [field.text, field.caret_column, field.has_selection(), field.has_focus(),
				field.is_editing(), ui.number("Horizon"), planner.span_s], ["2.05", 4, false, true, true, 2.05, 2.05])
		check(tag + ".revised", planner.solution.is_empty() and ui.buttons.UsePair.disabled
			and not planner.trace.is_empty() and not is_same(result, planner.trace)
			and is_same(planner.trace, planner.plot.result) and not planner.busy()
			and planner.warning.is_empty() and not planner.has_burn_edit() and sent.is_empty()
			and _unchanged() and peer == var_to_bytes(planner.target.state), true)


func _drag_duration(field: LineEdit) -> void:
	# On the stock 15 px field, travel from before 2 through the decimal to past 0.
	var base := field.global_position + Vector2(0, floorf(field.size.y * 0.5))
	var x := [10, 23, 40, 40]
	for i in 4:
		var event = InputEventMouseButton.new() if i in [0, 3] else InputEventMouseMotion.new()
		if event is InputEventMouseButton:
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = i == 0
		else:
			event.relative = Vector2(x[i] - x[i - 1], 0)
			event.screen_relative = event.relative
		event.position = base + Vector2(x[i], 0)
		event.global_position = event.position
		event.button_mask = 0 if i == 3 else MOUSE_BUTTON_MASK_LEFT
		root.push_input(event, true)
		if i == 0:
			check("selected.drag.anchor", [field.caret_column, field.get_selected_text()], [0, ""])


func _selected_duration() -> void:
	var ui = planner.ui
	var field: LineEdit = ui.fields.Horizon
	var peer := var_to_bytes(planner.target.state)
	var sent := []
	field.text_submitted.connect(func(value): sent.append(value))
	for edit: String in ["decimal", "end", "drag", "click"]:
		var tag := "selected." + edit
		await _replace(tag, field, "2.0")
		var before: Dictionary = planner.trace
		check(tag + ".ready", planner.span_s == 2.0 and not planner.solution and not planner.busy()
			and not ui.buttons.Solve.disabled and _unchanged(), true)
		# No text edits or frame yield between Solve and placing the selection.
		var frame := Engine.get_process_frames()
		_tap(_path("Solve"))
		var focused := await _focus_field(field, false)
		var deleting := edit == "decimal"
		if edit == "drag":
			_drag_duration(field)
		elif edit == "click":
			# Move the caret inside 2.0 and back past the zero without a drag.
			await _focus_field(field, false, 19)
			check(tag + ".inside", [field.caret_column, field.has_selection(), planner.working()], [1, false, true])
			await _focus_field(field, false, 41)
		else:
			_duration_key(KEY_END)
			if deleting:
				_duration_key(KEY_LEFT)
				_duration_key(KEY_LEFT, "", true)
		var selection: String = {"decimal":".", "end":"", "drag":"2.0", "click":""}[edit]
		var caret := 1 if deleting else 3
		check(tag + ".pending", focused and Engine.get_process_frames() == frame and planner.working()
			and field.text == "2.0" and field.get_selected_text() == selection and field.caret_column == caret
			and planner.span_s == 2.0 and is_same(before, planner.trace) and _unchanged(), true)
		await _wait()
		var fit: Dictionary = planner.trace
		check(tag + ".fit", planner.solution.get("ok", false) and not ui.buttons.UsePair.disabled
			and planner.span_s == 195.53 - 16.11 and not is_same(before, fit) and is_same(fit, planner.plot.result)
			and fit.get("nodes", []).map(func(n): return n.epoch_s) == [75.5, 195.53] and _unchanged(), true)
		check(tag + ".selection", [field.text, field.get_selected_text(), field.caret_column, field.is_editing(),
			root.gui_get_focus_owner() == field, ui.number("Horizon")], ["2.0", selection, caret, true, true, 2.0])
		var label: String = {"decimal":"20", "end":"2.05", "drag":"5", "click":"2.05"}[edit]
		frame = Engine.get_process_frames()
		_duration_key(KEY_DELETE if deleting else KEY_5, "" if deleting else "5")
		var typed := field.text
		_duration_key(KEY_TAB)
		check(tag + ".batch", [typed, Engine.get_process_frames() - frame], [label, 0])
		await _wait()
		var span := label.to_float()
		var points: Array = planner.trace.get("points", [])
		check(tag + ".accepted", [field.text, field.has_focus(), field.is_editing(), ui.number("Horizon"),
			planner.span_s], [label, false, false, span, span])
		check(tag + ".revised", not planner.solution and ui.buttons.UsePair.disabled and not planner.busy()
			and not is_same(fit, planner.trace) and is_same(planner.trace, planner.plot.result)
			and points.size() > 1 and points.back().time_s == span and planner.warning.is_empty()
			and not planner.has_burn_edit() and sent.is_empty() and _unchanged() and line.clock_s == 16.11
			and orders.is_empty() and peer == var_to_bytes(planner.target.state), true)
	await _accept_duration()


func _accept_duration() -> void:
	# An unexpected replacement consumes IDs and changes Undo. Give each
	# gesture a new Workshop and observer, even when an earlier check fails.
	for timing: String in ["untouched", "fitted", "pending"]:
		var tag := "accept." + timing
		var observed := orders.duplicate(true)
		app.queue_free()
		await process_frame
		check(tag + ".fresh", not is_instance_valid(app) and orders == observed, true)
		orders = []
		await _open_workshop()
		await _pair(tag, 16.11)
		await _desk("Target")
		await _accept_case(tag, timing == "pending", timing != "untouched")


# The ordinary JSON report rounds both the fitted span and its shorter
# display value to 179.42. Keep exact equality and report all digits.
func _check_horizon(id: String, expected: float) -> void:
	var value: Variant = planner.ui.number("Horizon")
	var valid: bool = (value is float or value is int) and is_finite(value)
	var digits := JSON.stringify(float(value), "", true, true) if valid else "invalid"
	check(id, [valid and value == expected, digits], [true, JSON.stringify(expected, "", true, true)])


# A complete click can arrive before the deferred text_changed from Delete.
func _accept_case(tag: String, early: bool, changed: bool) -> void:
	var ui = planner.ui
	var field: LineEdit = ui.fields.Horizon
	var use: Button = ui.buttons.UsePair
	var span := 195.53 - 16.11
	var bodies := var_to_bytes([line.active().state, planner.target.state])
	var sent := []
	var edges := []
	field.text_submitted.connect(func(value): sent.append(value))
	use.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			edges.append(event.pressed))
	await _replace(tag, field, "2.0")
	await _replace(tag + ".depart", ui.fields.Depart, "75.5")
	await _replace(tag + ".flight_time", ui.fields.Duration, "120.03")
	var frame := Engine.get_process_frames()
	_tap(_path("Solve"))
	if early:
		await _focus_field(field, false)
		_duration_key(KEY_END)
		_duration_key(KEY_LEFT)
		_duration_key(KEY_LEFT, "", true)
	check(tag + ".pending", planner.working() and Engine.get_process_frames() == frame and _unchanged()
		and planner.span_s == 2.0 and field.is_editing() == early and (not early or field.get_selected_text() == "."), true)
	await _wait()
	var fit: Dictionary = planner.trace
	var nodes: Array = planner.solution.get("nodes", []).duplicate(true)
	check(tag + ".fit", nodes.map(func(n): return n.epoch_s) == [75.5, 195.53] and is_same(fit, planner.plot.result)
		and planner.span_s == span and (early or (not field.has_focus() and field.text.to_float() != span)), true)
	if not early:
		await _focus_field(field)
		if changed:
			_select_second_digit()
	var motion := InputEventMouseMotion.new()
	motion.position = use.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)
	check(tag + ".selection", field.has_focus() and field.is_editing() and field.text == ("2.0" if early else "179.42")
		and (not changed or field.get_selected_text() == ("." if early else "7"))
		and root.gui_get_hovered_control() == use and not use.disabled and use.text == "Use both burns" and _unchanged(), true)
	# Reading a generated label can lose precision even if the solution,
	# adoption and Undo are all correct. Check the parsed value separately.
	_check_horizon(tag + ".precision", 2.0 if early else span)
	edges.clear()
	frame = Engine.get_process_frames()
	if changed:
		_duration_key(KEY_DELETE)
	_tap(_path("UsePair"))
	check(tag + ".click", [edges, Engine.get_process_frames() - frame], [[true, false], 0])
	var commands := [] if changed else [["replace", {"nodes":nodes}]]
	var immediate := orders == commands and (not changed or line.burns().snapshot() == schedule)
	await process_frame
	await _wait()
	check(tag + ".orders", [immediate, orders == commands], [true, true])
	check(tag + ".flight", sent.is_empty() and line.clock_s == 16.11 and deck.rate == 0.0
		and not deck.busy() and not planner.running and not line.burns().active() and line.control_owner() == "manual"
		and bodies == var_to_bytes([line.active().state, planner.target.state]), true)
	if changed:
		var label := "20" if early else "19.42"
		var points: Array = planner.trace.get("points", [])
		check(tag + ".queue", _unchanged(), true)
		check(tag + ".revised", ui.current == "Target" and not planner.solution and use.disabled
			and field.text == label and ui.number("Horizon") == label.to_float() and planner.span_s == label.to_float()
			and not is_same(fit, planner.trace) and is_same(planner.trace, planner.plot.result)
			and points.size() > 1 and points.back().time_s == planner.span_s and planner.warning.is_empty(), true)
		return
	var draft := schedule.duplicate(true)
	draft.previous.append(schedule.nodes)
	draft.status = "Draft"
	for row in nodes:
		var node: Dictionary = row.duplicate()
		node.id = "node-" + str(draft.next)
		draft.next += 1
		draft.nodes.append(node)
	check(tag + ".draft", ui.current == "Burn" and not planner.solution and line.burns().snapshot() == draft
		and ui.buttons.Undo.is_visible_in_tree(), true)
	check(tag + ".model", planner.span_s, span)
	check(tag + ".display", field.text, "179.42")
	_check_horizon(tag + ".draft_precision", span)
	if ui.buttons.Undo.is_visible_in_tree():
		await _desk("Undo")
	var undone := schedule.duplicate(true)
	undone.next += 2
	check(tag + ".undo", orders == commands + [["undo", {}]] and line.burns().snapshot() == undone
		and planner.reading.nodes.is_empty() and not planner.solution and not planner.busy() and line.clock_s == 16.11
		and bodies == var_to_bytes([line.active().state, planner.target.state]), true)


func _submit_after_transfer() -> void:
	# The previous solve did not start. Horizon submission needs the
	# current values, even when there has never been a transfer worker.
	await _pair("submit", 12.03125)
	await _desk("Target")
	var ui = planner.ui
	var field: LineEdit = ui.fields.Horizon
	var values := {"Depart":"75.5", "Duration":"120"}
	var transfer := "Check the departure epoch and flight duration."
	var peer := var_to_bytes(planner.target.state)
	field.text_submitted.connect(func(raw): submissions.append(raw))
	await _replace("submit.span", field, "2")
	for id: String in values:
		await _replace("submit." + id, ui.fields[id], values[id])
	var chart: Dictionary = planner.trace
	for id: String in values:
		var prefix := "submit." + id
		await _replace(prefix + ".bad", ui.fields[id], ".")
		await _refusal(prefix + ".rejected", "Solve", transfer)
		for fixed in [false, true]:
			var tag := prefix + (".fixed" if fixed else ".invalid")
			if fixed:
				await _replace(tag + ".repair", ui.fields[id], values[id])
			await _replace(tag + ".span", field, ".")
			if not fixed:
				_hint(tag + ".passive", transfer, transfer)
			var sent := submissions.size()
			_duration_key(KEY_ENTER)
			check(tag + ".sent", submissions.slice(sent), ["."])
			var reason := DURATION if fixed else transfer
			_hint(tag + ".immediate", reason, reason)
			await _wait()
			_hint(tag, reason, reason)
			check(tag + ".kept", field.text == "." and planner.span_s == 2.0 and _unchanged()
				and ui.fields[id].text == (values[id] if fixed else ".")
				and not planner.busy() and planner._workers.is_empty() and planner.solution.is_empty()
				and is_same(chart, planner.trace) and is_same(chart, planner.plot.result)
				and peer == var_to_bytes(planner.target.state), true)
		await _replace(prefix + ".restore", field, "2")
		check(prefix + ".ready", ui.number("Depart") == 75.5 and ui.number("Duration") == 120.0
			and ui.number("Horizon") == 2.0 and planner.warning.is_empty() and _unchanged(), true)
	await _submit_unchanged("Duration", "Solve", transfer)
	await _desk("Burn")
	await _submit_unchanged("Interval", "Advance", STEP)
	await _restore_impulse()


# A rejected Advance can mask an unfinished component. Once it is
# restored, duration Enter must never relabel an old coast as a burn.
func _restore_impulse() -> void:
	var fields: Dictionary = planner.ui.fields
	await _replace("restore.span", fields.Horizon, "120")
	var coast: Dictionary = planner.trace
	await _replace("restore.impulse", fields.Forward, "2")
	var burn: Dictionary = planner.trace
	var hint: String = planner.ui.labels.hint.text
	var plot = planner.plot
	check("restore.reference", coast.nodes.is_empty() and burn.nodes.size() == 1
		and burn.fuel_kg > 0.0 and plot.marker.get("forward_mps") == 2.0
		and not plot.handles.is_empty() and planner.warning.is_empty() and _unchanged(), true)
	for order: String in ["step_first", "still_invalid", "same_frame"]:
		var tag := "restore." + order
		await _replace(tag + ".partial", fields.Forward, ".")
		check(tag + ".coast", planner.trace == coast and plot.marker.is_empty()
			and plot.handles.is_empty() and planner.warning == BURN, true)
		await _replace(tag + ".bad_step", fields.Interval, ".")
		await _refusal(tag + ".refused", "Advance", STEP)
		if order == "step_first":
			await _replace(tag + ".repair", fields.Interval, "120")
		var settle := order != "same_frame"
		var frame := Engine.get_process_frames()
		await _replace(tag + ".restore", fields.Forward, "2", settle)
		if not settle:
			await _replace(tag + ".repair", fields.Interval, "120", false)
		var sent := submissions.size()
		var ready := await _focus_field(fields.Horizon, settle)
		if ready:
			_duration_key(KEY_ENTER)
		if not settle:
			check(tag + ".same_frame", Engine.get_process_frames() == frame, true)
		check(tag + ".submitted", submissions.slice(sent), ["120"])
		await _wait()
		if order == "step_first":
			await capture("duration_draft")
		var invalid := order == "still_invalid"
		_hint(tag, STEP if invalid else hint, STEP if invalid else "")
		check(tag + ".plot", planner.trace == burn and is_same(plot.result, planner.trace)
			and plot.marker == burn.nodes[0] and not plot.handles.is_empty(), true)
		check(tag + ".unchanged", _unchanged() and planner.dirty and planner.span_s == 120.0
			and planner.editing.forward_mps == 2.0 and planner.ui.read_edit() == planner.editing
			and planner._workers.is_empty() and not planner.busy(), true)


# Unlike a change of span, Enter on the same value keeps the chart.
# An unresolved action still needs its message after this submission.
func _submit_unchanged(id: String, action: String, error: String) -> void:
	var ui = planner.ui
	var prefix := "submit.same." + id
	var field: LineEdit = ui.fields.Horizon
	await _replace(prefix + ".reset", field, "3")
	await _replace(prefix + ".span", field, "2")
	var chart: Dictionary = planner.trace
	var advice: String = ui.labels.hint.text
	check(prefix + ".base", not chart.is_empty() and planner.warning.is_empty()
		and advice not in ["", error, DURATION, COMPUTING] and _unchanged(), true)
	await _replace(prefix + ".bad", ui.fields[id], ".")
	await _refusal(prefix + ".reject", action, error)
	for fixed in [false, true]:
		var tag := prefix + (".fixed" if fixed else ".invalid")
		if fixed:
			await _replace(tag + ".repair", ui.fields[id], "120")
		var sent := submissions.size()
		var ready := await _focus_field(field)
		check(tag + ".focus", ready and field.text == "2" and ui.number("Horizon") == 2.0, true)
		if ready:
			_duration_key(KEY_ENTER)
		check(tag + ".sent", submissions.slice(sent), ["2"])
		_hint(tag + ".immediate", advice if fixed else error, "" if fixed else error)
		await _wait()
		_hint(tag, advice if fixed else error, "" if fixed else error)
		check(tag + ".kept", field.text == "2" and planner.span_s == 2.0 and _unchanged()
			and ui.fields[id].text == ("120" if fixed else ".") and submissions.size() == sent + 1
			and planner._workers.is_empty() and not planner.busy() and planner.solution.is_empty()
			and is_same(chart, planner.trace) and is_same(chart, planner.plot.result), true)


func _target() -> void:
	# Reuse the two independent ships and transfer times from map_burn.
	await _pair("target", 12.03125)
	var ui = planner.ui
	var peer := var_to_bytes(line.flights[1].bodies[0].state)

	# Plot transfer uses the companion and flight times. A malformed burn
	# on the other tab must not hide the reason the transfer cannot start.
	var original: String = ui.fields.Forward.text
	await _replace("target.burn", ui.fields.Forward, ".")
	_hint("target.burn", BURN, BURN)
	await _desk("Target")
	await _replace("target.span", ui.fields.Horizon, "2")
	await _replace("target.depart", ui.fields.Depart, "75.5")
	await _replace("target.invalid", ui.fields.Duration, ".")
	await _refusal("target.invalid", "Solve", "Check the departure epoch and flight duration.")
	await _replace("target.fix", ui.fields.Duration, "120")
	await _replace("target.bad_span", ui.fields.Horizon, ".")
	check("target.inputs", [ui.number("Depart"), ui.number("Duration"), is_nan(ui.number("Horizon"))],
		[75.5, 120.0, true])
	await _refusal("target.retry", "Solve", DURATION)

	# Start and stop in one input batch so the worker cannot post a
	# completion between presses. Cancellation must last through a passive edit.
	await _replace("target.valid", ui.fields.Horizon, "2")
	var solve: Button = ui.buttons.Solve
	_tap(_path("Solve"))
	check("target.started", [planner.working(), solve.text, _unchanged()], [true, "Stop forecast", true])
	_tap(_path("Solve"))
	check("target.stopped", [planner.working(), solve.text], [false, "Plot transfer"])
	while not planner._workers.is_empty():
		await process_frame
	_hint("target.stop", "Forecast cancelled.", "Forecast cancelled.")
	check("target.no_offer", planner.solution.is_empty() and _unchanged(), true)
	await _replace("target.after_stop", ui.fields.Horizon, ".")
	_hint("target.passive", "Forecast cancelled.", "Forecast cancelled.")
	await _refusal("target.restart", "Solve", DURATION)

	await _replace("target.repair", ui.fields.Horizon, "2")
	check("target.ready", [ui.fields.Forward.text, ui.number("Depart"), ui.number("Duration"),
		ui.number("Horizon"), planner.has_burn_edit()], [".", 75.5, 120.0, 2.0, true])
	_tap(_path("Solve"))
	check("target.restarted", planner.working() and planner.warning.is_empty(), true)
	await _wait()
	var nodes: Array = planner.solution.get("nodes", [])
	check("target.solved", planner.solution.get("ok", false) and nodes.size() == 2 \
		and nodes[0].epoch_s == 75.5 and nodes[1].epoch_s == 195.5 and not ui.buttons.UsePair.disabled, true)
	check("target.unchanged", _unchanged() and peer == var_to_bytes(planner.target.state) \
		and ui.fields.Forward.text == "." and schedule.nodes.is_empty() and not line.burns().active(), true)
	await _desk("Burn")
	await _replace("target.clean", ui.fields.Forward, original)
	await _desk("Target")
	await _transfer_edit(peer)
	await _stop_after_delete(peer)


# Both Stop buttons share their location with an action that starts work.
# Blurring a changed duration must not turn a Stop into another request.
func _stop_after_delete(peer: PackedByteArray) -> void:
	var ui = planner.ui
	var field: LineEdit = ui.fields.Horizon
	for id: String in ["Preview", "Solve"]:
		var tag := "stop." + id.to_lower()
		var button: Button = ui.buttons[id]
		await _replace(tag, field, "2")
		_tap(_path("Solve"))
		await _wait()
		var offer: Dictionary = planner.solution
		var fit: Dictionary = planner.trace
		check(tag + ".fit", offer.get("nodes", []).map(func(n): return n.epoch_s) == [75.5, 195.5]
			and field.text == "183.46875" and planner.span_s == 183.46875 and _unchanged(), true)

		# Solve again with the first offer intact. Delete the 8 and activate
		# Stop before either text_changed or the second result can arrive.
		var frame := Engine.get_process_frames()
		_tap(_path("Solve"))
		var jobs: Array = planner._workers.duplicate()
		var focused := await _focus_field(field, false)
		_select_second_digit()
		var selected := field.get_selected_text()
		_duration_key(KEY_DELETE)
		check(tag + ".pending", focused and selected == "8" and field.text == "13.46875"
			and planner.span_s == 183.46875 and is_same(offer, planner.solution) and planner.working()
			and jobs.size() == 1 and button.is_visible_in_tree() and not button.disabled
			and button.text == "Stop forecast", true)
		var pressed := []
		button.pressed.connect(
			func(): pressed.append(Engine.get_process_frames() - frame), CONNECT_ONE_SHOT)
		if id == "Preview":
			_duration_key(KEY_TAB)
			_duration_key(KEY_ENTER)
		else:
			_tap(_path(id))
		check(tag + ".pressed", [pressed, Engine.get_process_frames() - frame], [[0], 0])
		check(tag + ".stopped", planner._workers == jobs and not planner.working()
			and planner.warning == "Forecast cancelled.", true)
		await _wait()
		while not planner._workers.is_empty():
			await process_frame
		check(tag + ".duration", [field.text, ui.number("Horizon"), planner.span_s],
			["13.46875", 13.46875, 13.46875])
		check(tag + ".result", not planner.busy() and not planner.physical and planner.solution.is_empty()
			and ui.buttons.UsePair.disabled and not is_same(fit, planner.trace) and is_same(planner.trace, planner.plot.result)
			and _unchanged() and peer == var_to_bytes(planner.target.state), true)


func _exercise() -> void:
	var ui = planner.ui
	var field: LineEdit = ui.fields.Horizon
	_watch()
	field.text_submitted.connect(func(value): submissions.append(value))
	check("open", planner.is_visible_in_tree() and planner.editing == DRAFT and not planner.has_burn_edit() \
		and schedule.nodes.is_empty() and schedule.history.is_empty() and schedule.run.is_empty(), true)
	await _replace("step", ui.fields.Interval, "120")
	await _step("coast", 420.0)
	# The default T+480 draft has now expired. Use this build's guidance
	# for that untouched draft as the reference for each repair.
	normal = ui.labels.hint.text
	check("guidance", normal not in ["", LIVE, DURATION] and planner.warning.is_empty() \
		and ui.labels.hint.tooltip_text == normal and planner.editing == DRAFT and not planner.has_burn_edit(), true)
	prior = planner.trace
	await _replace("one", field, "1")
	_paused("one", "1", 1.0, true)
	await _replace("invalid", field, ".")
	_paused("invalid", ".", 1.0)
	await capture("duration_invalid")
	var changed := []
	field.text_changed.connect(func(value):
		if value == "1":
			changed.append([planner.warning, ui.labels.hint.text, planner.busy(), submissions.size()]))
	await _replace("same", field, "1")
	check("same.immediate", changed, [["", normal, false, 0]])
	_paused("same", "1", 1.0)
	await press(KEY_ENTER)
	await _wait()
	_paused("submit", "1", 1.0)
	await capture("duration_same")
	await _replace("again", field, ".")
	_paused("again", ".", 1.0)
	await _step("move", 540.0)
	_paused("advanced", ".", 1.0, true)
	await capture("duration_advanced")
	await _replace("changed", field, "2")
	_paused("changed", "2", 2.0, true)
	await capture("duration_changed")
	await _priorities()
	await _rejection()
	check("submissions", submissions, ["1"])
	await _overwritten()
	await _submit_after_step()
	await _exponent()


func _courier() -> void:
	await click("Workshop/Files")
	await click("Workshop/Overlay/Courier")
	await click("Workshop/SaveDesign")
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("parking", [line.active().state.name, line.computer().status, line.clock_s, line.active().state.tick],
		["Courier", "Orbit established", 420.0, 50400])
	await press(KEY_N)
	planner = deck.get_node("Planner")
	await _wait()
	await _exercise()


func _open_workshop() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://duration-guard.json"
	root.add_child(app)
	await process_frame


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	await _open_workshop()
	if OS.get_cmdline_user_args().has("duration_target"):
		await _target()
	elif OS.get_cmdline_user_args().has("duration_submit"):
		await _submit_after_transfer()
	elif OS.get_cmdline_user_args().has("duration_ruler"):
		await _ruler_offer()
	elif OS.get_cmdline_user_args().has("duration_selected"):
		await _pair("selected", 16.11)
		await _desk("Target")
		await _replace("selected.depart", planner.ui.fields.Depart, "75.5")
		await _replace("selected.flight", planner.ui.fields.Duration, "120.03")
		await _selected_duration()
	else:
		await _courier()
	print("DONE ", count)
	quit(1 if failed else 0)
