extends "res://tests/maneuver_ui.gd"
## Keep checks on the real editor, projection handles and schedule. A decimal
## JSON diagnostic alone cannot distinguish two neighboring binary64 times.
const PIN := 4169257421529061.0 / 140737488355328.0
const NEXT := PIN + 1.0 / 281474976710656.0
const VISIBLE := "29.624355743814"
const LATE := 123456789123.0 + 809.0 / 65536.0
const TINY := 2.0e-13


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
		var available := menu.size.x - menu.get_theme_icon("arrow").get_width() \
			- menu.get_theme_constant("h_separation") - menu.get_theme_stylebox("normal").get_minimum_size().x
		var width := menu.get_theme_font("font").get_string_size(menu.text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, menu.get_theme_font_size("font_size")).x
		var size := guide.get_theme_font("font").get_multiline_string_size(guide.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, guide.get_theme_font_size("font_size"))
		check("epoch." + tag + ".fit", width <= available and size.x <= guide.size.x and size.y <= guide.size.y, true)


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
	await _timeline()
	await _literal()
	await _small_captions()
	await _unfinished()
	await _extremes()
	check("epoch.no_flight", [ship.snapshot(), target.snapshot()] == original and not burns.active(), true)
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)
