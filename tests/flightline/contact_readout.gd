extends "res://tests/burn_day.gd"
## Return both sections of a Spire, inspect them on one paused tick, then
## lift the upper stage again. All flight changes come from player controls.
const F = preload("res://core/rigid/frame.gd")
const POWER := "Range/Power/"


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "CONTACT_READOUT." + id, "actual": actual, "expected": expected, "ok": ok}))


func _fits(label: Label) -> bool:
	var font := label.get_theme_font("font")
	var size := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size"))
	return label.is_visible_in_tree() and size.x <= label.size.x and size.y <= label.size.y


func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)


func _peak_help(source: Label) -> void:
	var focus := root.gui_get_focus_owner()
	var tip: PopupPanel
	if source:
		_point(source.get_global_rect().get_center())
		await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5))).timeout
		await process_frame
		await process_frame
		for child in source.get_children():
			if child is PopupPanel and child.visible and child.theme_type_variation == &"TooltipPanel":
				tip = child
	var caption := tip.get_child(0) as Label if tip and tip.get_child_count() == 1 else null
	var area := Rect2(tip.position, tip.size) if tip else Rect2()
	var surface := tip.get_theme_stylebox("panel") as StyleBoxFlat if tip else null
	check("help.shown", tip != null and tip.is_embedded() and root.gui_get_hovered_control() == source
		and caption != null and caption.text == source.accessibility_description
		and caption.get_line_count() == caption.get_visible_line_count(), true)
	check("help.opaque", surface != null and surface.bg_color.a == 1.0, true)
	check("help.clear", area.has_area() and root.get_visible_rect().encloses(area)
		and not deck.get_node("Attitude").get_global_rect().intersects(area)
		and not deck.get_node("Time").get_global_rect().intersects(area), true)
	await capture("contact_help")
	_point(Vector2(640, 380))
	await process_frame
	check("help.away", (not is_instance_valid(tip) or not tip.visible) and root.gui_get_focus_owner() == focus, true)


func _readout(tag: String, phase: String, impact := false) -> void:
	var before: Dictionary = app.session.snapshot()
	var s: Dictionary = line.active().state
	var panel = deck.get_node("Attitude")
	var peaks := []
	var source: Label
	for label in panel.get_children():
		if label is Label and label.is_visible_in_tree() and label.text.begins_with("Peak impact"):
			source = label
			var rect: Rect2 = label.get_global_rect()
			var fits: bool = _fits(label) and panel.get_global_rect().encloses(rect) \
				and not rect.intersects(panel._values[1].get_global_rect()) \
				and panel._arcs.all(func(row): return not rect.intersects(row.get_global_rect()))
			var help: bool = label.tooltip_text.contains("normal") and label.tooltip_text.contains("highest") \
				and label.tooltip_text.contains("before stage separation") \
				and label.accessibility_description == label.tooltip_text and label.mouse_filter == Control.MOUSE_FILTER_PASS
			peaks.append([label.text, fits, help])
	check(tag + ".phase", [deck._phase.text, _fits(deck._phase)], [phase, true])
	check(tag + ".peak", peaks, [["Peak impact  %.2f m/s" % s.impact_mps, true, true]] if impact else [])
	check(tag + ".speed", [panel._values[1].text, panel._units[1].text, panel._arcs[0].text],
		["%.1f" % F.norm(s.velocity_mps), "m/s", "%+.1f m/s" % s.vertical_mps])
	if tag in ["idle", "primary", "stage", "secured", "restored"]:
		await capture("contact_" + tag)
	if tag == "primary":
		await _peak_help(source)
	check(tag + ".passive", deck.sky._craft == line.active() and panel.is_visible_in_tree()
		and deck.rate == 0.0 and not deck.busy() and app.session.snapshot() == before, true)


func _flight_row(tag: String, index: int, text: String, active: bool) -> void:
	var row: Button = deck.get_node("Report/Focus%d" % index)
	var font := row.get_theme_font("font")
	var size := font.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, row.get_theme_font_size("font_size"))
	var space := row.size - row.get_theme_stylebox("normal").get_minimum_size()
	check(tag + ".label", [row.text, row.tooltip_text, row.accessibility_name], [text, text, text])
	check(tag + ".row", row.is_visible_in_tree() and not row.disabled and size.x <= space.x and size.y <= space.y
		and row.has_focus() == active and row.get_node("Selected").is_visible_in_tree() == active
		and row.accessibility_description == ("Selected" if active else ""), true)


func _focus(index: int, tag := "", phase := "") -> void:
	await click("Range/Flights")
	var target = line.pieces()[index] if tag else null
	if tag:
		_flight_row(tag + ".primary", 0, "01  ·  Primary  /  %s    •    Spire" % phase, tag != "stage")
		if tag != "idle":
			_flight_row(tag + ".stage", 1, "01  ·  Stage 1  /  secured    •    Spire", tag == "stage")
		if tag == "primary":
			check("flights.clock", line.clock_s, 43.0)
			await capture("contact_flights")
	await click("Range/Report/Focus%d" % index)
	if tag:
		check(tag + ".picked", not deck.get_node("Report").visible and line.active() == target
			and deck.sky._craft == target and line.selected == 0 and line.focus == index, true)


func _return_flight() -> void:
	await _readout("fresh", "PAD")
	await _advance("1")
	var pad: Dictionary = line.active().state
	check("idle.support", pad.contact_count > 0 and pad.impact_mps > 0.0 and line.current().events.size() == 1, true)
	await _readout("idle", "PAD")
	await _focus(0, "idle", "pad")
	await click(POWER + "Stage")
	await click(POWER + "Full")
	await _advance("12")
	await click(POWER + "Cut")
	var prior: float = line.active().state.impact_mps
	await click(POWER + "Stage")
	check("split", line.pieces().size() == 2 and line.active().state.vertical_mps > 0.0, true)
	if line.pieces().size() != 2:
		return
	check("split.inherited", [prior > 0.0, line.active().state.impact_mps, line.pieces()[1].state.impact_mps],
		[true, prior, prior])
	await _advance("30")
	var primary: Dictionary = line.active().state
	var stage: Dictionary = line.pieces()[1].state
	var events: Array = line.current().events
	check("return.primary", primary.contact_count > 0 and not primary.secured and primary.impact_mps > primary.speed_mps
		and events.any(func(e): return e.kind == "Touchdown" and e.body == 0), true)
	check("return.stage", stage.secured and stage.impact_mps > stage.speed_mps and stage.impact_mps != primary.impact_mps
		and events.any(func(e): return e.kind == "Touchdown" and e.body == 1), true)
	var snapshot: Dictionary = app.session.snapshot()
	var latest: Dictionary = events.back()
	var source := "Stage 1" if latest.body else "Primary"
	var strip := "%s    /    T+ %.2f s    /    %s" % [source, latest.time, latest.kind]
	await _readout("primary", "ON SURFACE", true)
	await _focus(1, "primary", "on surface")
	snapshot.line.focus = 1
	check("stage.selected", app.session.snapshot() == snapshot and deck.get_node("Time")._status.text == strip, true)
	await _readout("stage", "SECURED", true)
	await _focus(0, "stage", "on surface")
	snapshot.line.focus = 0
	check("primary.selected", app.session.snapshot() == snapshot and deck.get_node("Time")._status.text == strip, true)
	await _readout("back", "ON SURFACE", true)
	await click(POWER + "Secure")
	var peak: float = primary.impact_mps
	check("tie_down", primary.secured and primary.anchor.tick == primary.tick, true)
	await _readout("secured", "SECURED", true)
	await click("Nav/Save")
	var held: Dictionary = app.session.snapshot()
	await click(POWER + "Secure")
	await _readout("released", "ON SURFACE", true)
	await click(POWER + "Full")
	await _advance("3")
	check("relit", primary.contact_count == 0 and not primary.secured and primary.vertical_mps > 0.0
		and primary.impact_mps == peak and stage.secured, true)
	await _readout("air", "ASCENT")
	await click("Nav/Save")
	var airborne: Dictionary = app.session.snapshot()
	await _focus(1, "air", "ascent")
	await click("Nav/Restore")
	check("reload", app.session.line != line and app.session.snapshot() == airborne, true)
	line = app.session.line
	await _readout("restored", "ASCENT")
	await click("Nav/Backup")
	check("backup", app.session.line != line and app.session.snapshot() == held, true)
	line = app.session.line
	await _readout("held", "SECURED", true)


func _pad_split() -> void:
	# Separate a second stack before time starts. Only its top section
	# falls. The restrained booster has support impulses but no touchdown.
	await click("Range/Workshop")
	await click("AssemblyFloor/Toolbar/Fly")
	await click(POWER + "Stage")
	await click(POWER + "Stage")
	await _advance("2")
	await _focus(3)
	var events: Array = line.current().events
	check("pad_split", line.current().id == 2 and line.focus == 1 and line.active().state.secured
		and line.active().state.impact_mps > 0.0 and events.any(func(e): return e.kind == "Touchdown" and e.body == 0)
		and not events.any(func(e): return e.kind == "Touchdown" and e.body == 1), true)
	await _readout("untouched", "SECURED")


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	check("sandbox", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://contact-readout.json"
	await click("AssemblyFloor/Toolbar/Fly")
	await process_frame
	line = app.session.line
	deck = app.panels.Range
	check("compact", app.get_node("FlightView").is_visible_in_tree(), true)
	await press(KEY_F3)
	await _return_flight()
	await _pad_split()
	print("DONE ", count)
	quit(1 if failed else 0)
