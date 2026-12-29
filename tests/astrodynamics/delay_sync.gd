extends "res://tests/astrodynamics/atlas_time_fields.gd"
## Delay can have focus while a rehearsal replaces the estimated arrival
## or a pointer moves the preview. Leaving the field must keep the exact
## selection unless the pilot typed a replacement.
var delay: LineEdit
var advance: Button
var trial: Dictionary
var changes := []
var submissions := 0
var exits := 0
var fuel: float


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("sync." + id, actual, expected)


func _leave_delay(tag: String, key: Key, seconds: float, pinned: bool) -> void:
	var before := [exits, submissions, changes.size()]
	await press(key)
	var focus := root.gui_get_focus_owner()
	check(tag + ".exit", not delay.has_focus() and exits == before[0] + 1
		and submissions == before[1] + int(key == KEY_ENTER) and changes.size() == before[2]
		and (key != KEY_TAB or (focus and focus.is_visible_in_tree())), true)
	# The displayed precision is not the precision of the pending jump.
	var stamp := "+%.2f d" % (seconds / 86400.0) if seconds >= 86400.0 else "+%.1f s" % seconds
	check(tag + ".selection", [atlas.pinned, atlas.cursor_s, atlas.delay_s(), advance.disabled,
		atlas.console.get_node("Inspection").text], [pinned, seconds, seconds, not pinned,
		("PIN    " if pinned else "PREVIEW    ") + stamp])
	check(tag + ".proposal", deck.pages.current == atlas and atlas.console.section == "Transfer"
		and atlas.target_id == "orra" and not atlas.working() and atlas.solution == trial
		and atlas.delay_error.is_empty() and atlas.warning.is_empty() and choices.is_empty(), true)
	check(tag + ".craft", atlas.ship == line.active() and line.active().state.fuel_kg == fuel
		and atlas.clock_s == 420.0 and atlas.coast.pending_s == 0.0, true)
	_passive(tag)
	await _observe(tag, delay, String.num(seconds, 4))


func _preview(tag: String, key: Key, correction: Dictionary, replacement := "") -> void:
	await click(PANEL + "Now")
	var edited := not replacement.is_empty()
	var earlier := changes.size()
	if edited:
		if not await _replace(tag, PANEL + "Time", replacement):
			return
	else:
		await type_digits(PANEL + "Time", "")
	await process_frame
	var spelling := replacement if edited else "0.0"
	check(tag + ".start", delay.has_focus() and delay.text == spelling and not atlas.pinned
		and atlas.cursor_s == 0.0 and (changes.size() > earlier) == edited, true)

	# Motion over the correction diamond changes the preview without
	# clicking the chart, which would end the edit before the change.
	var motion := InputEventMouseMotion.new()
	motion.position = atlas.plot.global_position + atlas.plot.project(correction.position_m)
	motion.global_position = motion.position
	root.push_input(motion, true)
	await process_frame
	check(tag + ".hover", root.gui_get_hovered_control() == atlas.plot and delay.has_focus()
		and delay.text == spelling and not atlas.pinned and atlas.cursor_s == correction.time_s, true)
	await _leave_delay(tag, key, replacement.to_float() if edited else correction.time_s, edited)


func _journey() -> void:
	await _parking()
	if failed:
		return
	fuel = line.active().state.fuel_kg
	await _find_orra()
	if failed:
		return
	delay = atlas.console.get_node("Time")
	advance = atlas.console.get_node("Advance")
	delay.text_changed.connect(func(text): changes.append(text))
	delay.text_submitted.connect(func(_text): submissions += 1)
	delay.focus_exited.connect(func(): exits += 1)
	var estimate: float = offer.arrival_s - atlas.coast.elapsed_s
	var original := String.num(estimate, 4)
	var refine: Button = atlas.console.get_node("Refine")
	check("estimate", delay.text == original and not delay.has_focus() and not refine.disabled
		and refine.is_visible_in_tree() and refine.text == "Fly rehearsal" and owner == "manual", true)

	# Deliver both clicks before the next Atlas process pass. Even a worker
	# that finishes immediately cannot publish until Delay has focus.
	_tap(PANEL + "Refine")
	for down in [true, false]:
		var edge := InputEventMouseButton.new()
		edge.button_index = MOUSE_BUTTON_LEFT
		edge.position = delay.get_global_rect().get_center()
		edge.pressed = down
		root.push_input(edge, true)
	check("pending", atlas.working() and atlas.solution == offer and atlas.cursor_s == estimate
		and root.gui_get_focus_owner() == delay and delay.text == original, true)
	while atlas.working():
		await process_frame
	trial = atlas.solution.duplicate(true)
	check("published", trial.get("ok", false) and trial.get("finite", false)
		and trial.destination == "orra" and trial.firings.size() == 3 and atlas.warning.is_empty(), true)
	if not trial.get("finite", false):
		return
	var measured: float = trial.arrival_s - atlas.coast.elapsed_s
	check("cutoff", atlas.proposed.events.any(func(e): return e.kind == "CUTOFF" and e.index == 2 and e.time_s == measured)
		and atlas.pinned and atlas.cursor_s == measured and String.num(measured, 4) != original
		and String.num(measured, 4).to_float() != measured, true)
	check("focused", delay.has_focus() and delay.is_editing() and delay.text == original
		and exits == 0 and submissions == 0 and changes.is_empty(), true)
	await capture("delay_sync_focused")
	await _leave_delay("tab", KEY_TAB, measured, true)
	await capture("delay_sync_tab")

	# Keep the same measured proposal for the other exit paths.
	var marks: Array = atlas.marks.filter(func(mark): return mark.get("title") == "Correct")
	check("correction", marks.size() == 1 and marks.front().time_s > 86400.0, true)
	if marks.size() != 1:
		return
	await _preview("enter", KEY_ENTER, marks.front())
	await capture("delay_sync_enter")
	await _preview("edit_tab", KEY_TAB, marks.front(), "12.03125")
	await _preview("edit_enter", KEY_ENTER, marks.front(), "19.15625")
