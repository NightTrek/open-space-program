extends "res://tests/maneuver_ui.gd"
## Keep checks on the real editor, projection handles and schedule. A decimal
## JSON diagnostic alone cannot distinguish two neighboring binary64 times.
const PIN := 4169257421529061.0 / 140737488355328.0
const NEXT := PIN + 1.0 / 281474976710656.0
const VISIBLE := "29.624355743814"
const LATE := 123456789123.0 + 809.0 / 65536.0
const TINY := 2.0e-13
const INTEGER_TIME := 9007199254740993


func _exact(id: String, value: float, expected: float) -> void:
	if value != expected:
		print(id, "   expected T+", String.num(expected, 20), "   received T+", String.num(value, 20))
	check("epoch." + id, value == expected, true)


func _start() -> void:
	burns = Queue.new()
	actions.clear()
	refresh()
	await settle()


func _handle() -> void:
	await _start()
	desk.new_burn(PIN)
	await settle()
	var original := burns.snapshot()
	var handle: Dictionary = desk.plot.handle("forward_mps")
	check("epoch.prograde", not handle.is_empty(), true)
	if handle:
		drag(handle.at + desk.plot.position, handle.unit * 15.0)
	await settle()
	check("epoch.velocity", desk.editing.forward_mps > 0.0, true)
	check("epoch.decimal", control("Epoch").text, VISIBLE)
	check("epoch.distinct", VISIBLE.to_float() != PIN, true)
	_exact("drag_model", desk.editing.epoch_s, PIN)
	_exact("drag_field", desk.ui.number("Epoch"), PIN)
	_exact("drag_preview", desk.proposed()[0].epoch_s, PIN)
	check("epoch.local", desk.dirty and burns.snapshot() == original and actions.is_empty(), true)
	await capture("epoch_draft")
	tap("Apply")
	await settle()
	var saved: Array = burns.view(ship).nodes
	check("epoch.add", actions == ["add"] and saved.size() == 1 and not burns.active(), true)
	if saved:
		_exact("drag_schedule", saved[0].epoch_s, PIN)
		print("Prograde drag   offered T+", String.num(PIN, 20), "   scheduled T+", String.num(saved[0].epoch_s, 20))
	_exact("after_add", desk.ui.number("Epoch"), PIN)


func _reload() -> void:
	await _start()
	# Same decimal, different stored times. Rebind the field on every pick.
	for t in [PIN, NEXT]:
		command("add", {"epoch_s":t, "forward_mps":1.0, "outward_mps":0.0, "normal_mps":0.0})
	var saved := burns.snapshot()
	check("epoch.neighbors", PIN != NEXT and String.num(NEXT, 12) == VISIBLE, true)
	burns = Queue.new()
	check("epoch.restore", burns.restore(saved, ship), true)
	refresh()
	await settle()
	for index in [1, 0]:
		var picker: OptionButton = desk.ui.nodes
		picker.select(index)
		picker.item_selected.emit(index)
		var tag := "pick" + str(index)
		check("epoch." + tag + ".identity", desk.selected_id, saved.nodes[index].id)
		check("epoch." + tag + ".label", control("Epoch").text, VISIBLE)
		_exact(tag + ".field", desk.ui.number("Epoch"), [PIN, NEXT][index])
	enter("Normal", "-1.25")
	await settle()
	_exact("normal_model", desk.editing.epoch_s, PIN)
	check("epoch.before_update", burns.snapshot() == saved, true)
	tap("Apply")
	await settle()
	var rows: Array = burns.view(ship).nodes
	check("epoch.order", [rows[0].id, rows[1].id], [saved.nodes[0].id, saved.nodes[1].id])
	_exact("edited_first", rows[0].epoch_s, PIN)
	_exact("other_second", rows[1].epoch_s, NEXT)
	check("epoch.component", rows[0].normal_mps, -1.25)
	tap("Undo")
	await settle()
	check("epoch.undo", burns.snapshot() == saved, true)
	_exact("undo_field", desk.ui.number("Epoch"), PIN)


func _untouched() -> void:
	await _start()
	desk.new_burn(PIN)
	await settle()
	tap("Target")
	tap("Burn")
	tap("Epoch")
	check("epoch.open", control("Epoch").has_focus(), true)
	tap("Apply")
	await settle()
	_exact("untouched", burns.view(ship).nodes[0].epoch_s, PIN)
	var saved := burns.snapshot()
	tap("Apply")
	await settle()
	check("epoch.reapply", actions == ["add", "edit"] and not desk.dirty, true)
	check("epoch.history", burns.snapshot() == saved, true)


func _typed() -> void:
	await _start()
	desk.new_burn(PIN)
	control("Epoch").grab_focus()
	control("Epoch").release_focus()
	_exact("focus", desk.ui.number("Epoch"), PIN)
	# An unfinished second component temporarily prevents reading the form.
	# A real time edit must still invalidate the pristine numeric value.
	enter("Outward", "-")
	enter("Epoch", VISIBLE)
	await settle()
	check("epoch.same_text", control("Epoch").text, VISIBLE)
	check("epoch.invalid_component", desk.ui.read_edit().is_empty(), true)
	enter("Outward", "1.25")
	await settle()
	_exact("retyped", desk.editing.epoch_s, VISIBLE.to_float())
	tap("Apply")
	_exact("retyped_saved", burns.view(ship).nodes[0].epoch_s, VISIBLE.to_float())
	var near := "29.62435574381399"
	check("epoch.nearby", near.to_float() != PIN and near.to_float() != VISIBLE.to_float(), true)
	enter("Epoch", near)
	enter("Forward", "2.5")
	await settle()
	_exact("near_model", desk.editing.epoch_s, near.to_float())
	desk.ui.load_edit()
	_exact("near_reload", desk.ui.number("Epoch"), near.to_float())
	tap("Apply")
	_exact("near_saved", burns.view(ship).nodes[0].epoch_s, near.to_float())
	# Direct text assignment does not emit LineEdit.text_changed.
	control("Epoch").text = "42.125"
	_exact("external", desk.ui.read_edit().epoch_s, 42.125)
	enter("Epoch", "1.25e+2")
	await settle()
	_exact("typed_scientific", desk.editing.epoch_s, 125.0)


func _invalid() -> void:
	await _start()
	var invalid := {"sign":"-", "point":".", "exponent":"1e", "plus":"1E+", "minus":"1e-",
		"overflow":"1e309", "nan":"nan", "negative":"-0.25"}
	for id in invalid:
		var original := [burns.snapshot(), actions.duplicate()]
		desk.new_burn(PIN)
		enter("Epoch", invalid[id])
		enter("Forward", "2")
		await settle()
		tap("Apply")
		check("epoch.invalid." + id, not desk.warning.is_empty() and [burns.snapshot(), actions] == original, true)
	desk.new_burn(PIN)
	control("Epoch").text = ""
	check("epoch.empty", desk.ui.read_edit().is_empty(), true)


func _immediate() -> void:
	# Godot can deliver text_changed after a same-frame Add and reload.
	# The original request and the newly selected row must agree.
	var typed := {"same":VISIBLE, "near":"29.62435574381399"}
	for key in typed:
		await _start()
		desk.new_burn(PIN)
		await settle()
		var literal: String = typed[key]
		enter("Epoch", literal)
		tap("Apply")
		_exact(key + ".submitted", burns.view(ship).nodes[0].epoch_s, literal.to_float())
		await settle()
		check("epoch." + key + ".clean", not desk.dirty and actions == ["add"], true)
		_exact(key + ".settled", desk.ui.number("Epoch"), literal.to_float())


func _key(code: Key, character: int, modifier: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = code
	key.unicode = character
	key.ctrl_pressed = modifier == KEY_CTRL
	key.alt_pressed = modifier == KEY_ALT
	key.meta_pressed = modifier == KEY_META
	key.shift_pressed = modifier == KEY_SHIFT
	key.pressed = true
	return key


func _stroke(code: Key, character := 0, modifier := KEY_NONE) -> void:
	for down in [true, false]:
		var key := _key(code, character, modifier)
		key.pressed = down
		root.push_input(key, true)


func _select_digit() -> void:
	_stroke(KEY_END)
	_stroke(KEY_LEFT, 0, KEY_SHIFT)


func _one_digit() -> void:
	# A single keystroke can replace a selection without ever exposing
	# intermediate text. Compare an immediate submit to the next frame.
	for source in ["enter", "keypad", "settled"]:
		await _start()
		desk.new_burn(PIN)
		await settle()
		var field: LineEdit = control("Epoch")
		field.grab_focus()
		_select_digit()
		var tag := "epoch.digit." + str(source)
		check(tag + ".selection", field.has_focus() and field.get_selected_text() == "4", true)
		_stroke(KEY_KP_4 if source == "keypad" else KEY_4, "4".unicode_at(0))
		check(tag + ".replaced", not field.has_selection() and field.text == VISIBLE, true)
		if source == "settled":
			await settle()
		check(tag + ".read", desk.ui.read_edit().epoch_s == VISIBLE.to_float(), true)
		if source == "enter":
			_stroke(KEY_ENTER)
		else:
			tap("Apply")
		var rows: Array = burns.snapshot().nodes
		check(tag + ".stored", rows.size() == 1 and rows[0].epoch_s == VISIBLE.to_float(), true)
		await settle()
		check(tag + ".settled", actions == ["add"] and not desk.dirty
			and desk.ui.number("Epoch") == VISIBLE.to_float(), true)
		field.release_focus()


func _navigation() -> void:
	await _start()
	command("add", {"epoch_s":PIN, "forward_mps":1.0, "outward_mps":0.0, "normal_mps":0.0})
	await settle()
	var field: LineEdit = control("Epoch")
	field.grab_focus()
	_select_digit()
	_exact("selection_only", desk.ui.number("Epoch"), PIN)
	_stroke(KEY_LEFT)
	_stroke(KEY_END)
	_exact("navigation", desk.ui.number("Epoch"), PIN)
	var modifiers := {"ctrl":KEY_CTRL, "alt":KEY_ALT, "meta":KEY_META}
	for name in modifiers:
		_select_digit()
		# A shortcut carrying printable Unicode must not be counted by the
		# observer. An actual insertion still has its own text_changed signal.
		field.gui_input.emit(_key(KEY_4, "4".unicode_at(0), modifiers[name]))
		_stroke(KEY_4, 0, modifiers[name])
		_exact("modified." + name, desk.ui.number("Epoch"), PIN)
	await settle()
	check("epoch.navigation.clean", not desk.dirty and actions == ["add"] and field.text == VISIBLE, true)
	field.release_focus()


func _integer() -> void:
	# The queue also accepts exact integers beyond the binary64 range of
	# consecutive integers. A float comparison cannot catch this lost unit.
	await _start()
	command("add", {"epoch_s":INTEGER_TIME, "forward_mps":1.0, "outward_mps":0.0, "normal_mps":0.0})
	await settle()
	var saved := burns.snapshot()
	check("epoch.integer.accepted", is_same(saved.nodes[0].epoch_s, INTEGER_TIME), true)
	check("epoch.integer.display", control("Epoch").text, str(INTEGER_TIME))
	check("epoch.integer.field", is_same(desk.ui.number("Epoch"), INTEGER_TIME), true)
	enter("Normal", "-1.25")
	await settle()
	check("epoch.integer.model", is_same(desk.editing.epoch_s, INTEGER_TIME), true)
	check("epoch.integer.preview", is_same(desk.proposed()[0].epoch_s, INTEGER_TIME), true)
	tap("Apply")
	await settle()
	var row: Dictionary = burns.snapshot().nodes[0]
	check("epoch.integer.updated", row.id == saved.nodes[0].id and row.normal_mps == -1.25, true)
	check("epoch.integer.stored", is_same(row.epoch_s, INTEGER_TIME), true)
	check("epoch.integer.reloaded", is_same(desk.ui.read_edit().epoch_s, INTEGER_TIME), true)
	tap("Undo")
	await settle()
	check("epoch.integer.undo", is_same(burns.snapshot().nodes[0].epoch_s, INTEGER_TIME), true)
	desk.set_epoch(float(INTEGER_TIME))
	check("epoch.integer.ruler", is_same(desk.ui.number("Epoch"), float(INTEGER_TIME)), true)
	enter("Epoch", "45.625")
	tap("Apply")
	await settle()
	_exact("integer.changed", burns.snapshot().nodes[0].epoch_s, 45.625)


func _integer_input() -> void:
	await _start()
	# The last case is just below the queue's tick boundary at 120 Hz.
	var edits := {
		"plain":["9007199254740993", INTEGER_TIME],
		"plus":["+009007199254740995", INTEGER_TIME + 2],
		"late":["76861433640456449", 76861433640456449],
	}
	for id in edits:
		var tag := "epoch.whole." + str(id)
		enter("Epoch", edits[id][0])
		check(tag + ".read", is_same(desk.ui.number("Epoch"), edits[id][1]), true)
		tap("Apply")
		await settle()
		var rows: Array = burns.snapshot().nodes
		check(tag + ".stored", rows.size() == 1 and is_same(rows[0].epoch_s, edits[id][1]), true)

	# Reading exact digits must not override the queue's schedule rules.
	var saved := burns.snapshot()
	var edges := {"max":9223372036854775807, "negative":-9223372036854775807}
	for id in edges:
		var tag := "epoch.whole." + str(id)
		enter("Epoch", str(edges[id]))
		check(tag + ".read", is_same(desk.ui.number("Epoch"), edges[id]), true)
		tap("Apply")
		await settle()
		check(tag + ".rejected", not desk.warning.is_empty() and burns.snapshot() == saved, true)

	# Outside signed integer range, keep the accepted number syntax and
	# parser. Compare bytes to distinguish a negative zero from zero.
	var other := {"positive_overflow":"9223372036854775808", "negative_overflow":"-9223372036854775809",
		"exponent":"+9.007199254740993e15", "decimal":"9007199254740993.0", "minus_zero":"-0"}
	for id in other:
		enter("Epoch", other[id])
		var value: Variant = desk.ui.number("Epoch")
		check("epoch.whole." + str(id), var_to_bytes(value), var_to_bytes(other[id].to_float()))
	await settle()


func _timeline() -> void:
	await _start()
	enter("Horizon", "1234.567891234567")
	desk.new_burn(PIN)
	enter("Epoch", "300")
	await settle()
	var bar: Control = desk.ui.ruler
	var left: Vector2 = bar.global_position - desk.global_position + Vector2(13, 36)
	var start := roundf(300.0 / desk.span_s * 800.0)
	drag(left + Vector2(start, 0), Vector2(320.0 - start, 0))
	var expected: float = desk.reading.now_s + (320.0 / 800.0) * desk.span_s
	check("epoch.scale", bar.size.x, 826.0)
	check("epoch.ruler_fraction", String.num(expected, 12).to_float() != expected, true)
	_exact("ruler_model", desk.editing.epoch_s, expected)
	_exact("ruler_read", desk.ui.number("Epoch"), expected)
	enter("Forward", "3")
	tap("Apply")
	_exact("ruler_saved", burns.view(ship).nodes[0].epoch_s, expected)


func _history_key(redo: bool) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_Z
		event.ctrl_pressed = true
		event.shift_pressed = redo
		event.pressed = down
		root.push_input(event, true)
	await settle()


func _literal() -> void:
	await _start()
	command("add", {"epoch_s":PIN, "forward_mps":1.0, "outward_mps":0.0, "normal_mps":0.0})
	await settle()
	var saved := burns.snapshot()
	var field: LineEdit = control("Epoch")
	field.grab_focus()
	field.select_all()
	await settle()
	check("epoch.pristine", not desk.dirty and field.has_focus(), true)
	_exact("selected_text", desk.ui.number("Epoch"), PIN)
	# Model the single notification from pasting the same text over the
	# selection without reading or replacing a player's clipboard.
	field.text_changed.emit(field.text)
	_exact("replacement", desk.editing.epoch_s, VISIBLE.to_float())
	check("epoch.explicit", desk.dirty, true)
	desk.pick_node(saved.nodes[0].id)
	await settle()
	# Selecting the same burn again creates two identical entries in the
	# LineEdit's own history. Undo and redo should leave that burn clean.
	desk.pick_node(saved.nodes[0].id)
	await settle()
	field.grab_focus()
	for action in ["undo", "redo", "menu_undo", "menu_redo"]:
		if action.begins_with("menu"):
			field.menu_option(LineEdit.MENU_UNDO if action == "menu_undo" else LineEdit.MENU_REDO)
			await settle()
		else:
			await _history_key(action == "redo")
		var tag := "pristine_" + str(action)
		check("epoch." + tag + ".clean", field.text == VISIBLE and not desk.dirty, true)
		_exact(tag + ".model", desk.editing.epoch_s, PIN)
		_exact(tag + ".value", desk.ui.number("Epoch"), PIN)
	enter("Epoch", "3.125")
	await settle()
	field.grab_focus()
	await _history_key(false)
	check("epoch.text_undo", field.text, VISIBLE)
	_exact("undo_literal", desk.editing.epoch_s, VISIBLE.to_float())
	await _history_key(true)
	_exact("redo_literal", desk.editing.epoch_s, 3.125)
	check("epoch.text_local", saved == burns.snapshot(), true)
	field.release_focus()


func _caption_fit(menu: OptionButton, guide: Label) -> bool:
	var available := menu.size.x - menu.get_theme_icon("arrow").get_width() \
		- menu.get_theme_constant("h_separation") - menu.get_theme_stylebox("normal").get_minimum_size().x
	var width := menu.get_theme_font("font").get_string_size(menu.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, menu.get_theme_font_size("font_size")).x
	var size := guide.get_theme_font("font").get_multiline_string_size(guide.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, guide.get_theme_font_size("font_size"))
	return width <= available and size.x <= guide.size.x and size.y <= guide.size.y


func _integer_captions() -> void:
	for seconds in [INTEGER_TIME, 76861433640456449, 60]:
		await _start()
		command("add", {"epoch_s":seconds, "forward_mps":120.123, "outward_mps":0.0, "normal_mps":0.0})
		await settle()
		var tag := "epoch.caption." + str(seconds)
		var menu: OptionButton = desk.ui.nodes
		var guide: Label = desk.ui.labels.guidance
		var when := "T+60.00 s" if seconds == 60 else "T+%s s" % str(seconds)
		var full := "Burn 01    ·    " + when
		check(tag + ".menu", menu.text.contains(when), true)
		check(tag + ".first", guide.text.get_slice("\n", 0).contains("First scheduled") and guide.text.contains(when), true)
		check(tag + ".detail", menu.get_popup().get_item_tooltip(0), "" if seconds == 60 else full)
		check(tag + ".access", desk.ui.buttons.Arm.accessibility_description.contains(when), true)
		check(tag + ".fit", _caption_fit(menu, guide), true)
		if seconds == 60:
			check(tag + ".ordinary", [menu.text, control("Epoch").text], [full, String.num(60.0, 12)])


func _small_captions() -> void:
	var below := 0.005 - pow(2.0, -60.0)
	for t in [below, 0.005]:
		await _start()
		desk.new_burn(t)
		enter("Forward", "30")
		await settle()
		tap("Apply")
		await settle()
		var tag := "below" if t == below else "edge"
		var menu: OptionButton = desk.ui.nodes
		var guide: Label = desk.ui.labels.guidance
		var line := guide.text.get_slice("\n", 0)
		var hint := "0 < T < 0.005 s" if t == below else "T+0.01 s"
		check("epoch." + tag + ".menu", menu.text.contains(hint), true)
		check("epoch." + tag + ".guide", line.contains(hint), true)
		check("epoch." + tag + ".value", control("Epoch").text, String.num_scientific(t))
		var detail := "T+%s s" % String.num_scientific(t) if t == below else ""
		check("epoch." + tag + ".tooltip", menu.get_popup().get_item_tooltip(0), detail)
		_exact(tag + ".scheduled", burns.view(ship).nodes[0].epoch_s, t)
		check("epoch." + tag + ".fit", _caption_fit(menu, guide), true)


func _unfinished() -> void:
	# Dragging the P handle is another way to edit only the velocity. It
	# must not silently turn an unfinished time back into the last good one.
	await _start()
	desk.new_burn(PIN)
	await settle()
	enter("Epoch", ".")
	await settle()
	var handle: Dictionary = desk.plot.handle("forward_mps")
	if handle:
		drag(handle.at + desk.plot.position, handle.unit * 15.0)
	check("epoch.unfinished.drag", desk.editing.forward_mps > 0.0, true)
	check("epoch.unfinished.text", control("Epoch").text, ".")
	tap("Apply")
	check("epoch.unfinished.rejected", actions.is_empty() and burns.view(ship).nodes.is_empty(), true)
	desk.new_burn(NEXT)
	_exact("unfinished.new", desk.ui.number("Epoch"), NEXT)


func _extremes() -> void:
	for t in [TINY, LATE]:
		await _start()
		var tag := "tiny" if t == TINY else "late"
		desk.new_burn(t)
		var literal: String = control("Epoch").text
		check("epoch." + tag + ".visible", literal.is_valid_float() and literal.to_float() > 0.0, true)
		_exact(tag + ".field", desk.ui.number("Epoch"), t)
		enter("Outward", "1.25")
		await settle()
		_exact(tag + ".model", desk.editing.epoch_s, t)
		tap("Apply")
		await settle()
		_exact(tag + ".stored", burns.view(ship).nodes[0].epoch_s, t)
		_exact(tag + ".reloaded", desk.ui.number("Epoch"), t)
		if t == TINY:
			await capture("epoch_tiny")
			enter("Epoch", "0.0")
			tap("Apply")
			_exact("explicit_zero", burns.view(ship).nodes[0].epoch_s, 0.0)


func run() -> void:
	desk = Desk.new()
	desk.position = Vector2(0, 76)
	desk.size = Vector2(1280, 724)
	desk.command_requested.connect(command)
	ship = vehicle("Aurora", R, 0.0)
	target = vehicle("Quay", R + 8000.0, 0.002)
	root.add_child(desk)
	var original := [ship.snapshot(), target.snapshot()]
	await _handle()
	await _reload()
	await _untouched()
	await _typed()
	await _invalid()
	await _immediate()
	await _one_digit()
	await _navigation()
	await _integer()
	await _integer_input()
	await _timeline()
	await _literal()
	await _integer_captions()
	await _small_captions()
	await _unfinished()
	await _extremes()
	check("epoch.no_flight", [ship.snapshot(), target.snapshot()] == original and not burns.active(), true)
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)
