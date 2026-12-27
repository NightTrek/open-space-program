extends "res://tests/flightline/power_panel.gd"
## The flight deck also starts time. Departure leaves that choice to the player.
const GUIDE := "Range/Power/Guide"
var deck
var action: Button


func _visible_rate() -> Label:
	for child in action.get_children():
		if child is Label and child.is_visible_in_tree() and child.text.contains("1×"):
			return child
	return null


func _readability() -> String:
	var rate := _visible_rate()
	if not rate:
		return "No visible 1× cue"
	if rate.mouse_filter != Control.MOUSE_FILTER_IGNORE or rate.focus_mode != Control.FOCUS_NONE:
		return "Cue intercepts input"
	var font := action.get_theme_font("font")
	var width := font.get_string_size(action.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		action.get_theme_font_size("font_size")).x
	var text := rate.get_theme_font("font").get_string_size(rate.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		rate.get_theme_font_size("font_size"))
	if text.x > rate.size.x or text.y > rate.size.y \
			or not Rect2(Vector2.ZERO, action.size).encloses(rate.get_rect()):
		return "Cue clips"
	for state in ["normal", "hover", "pressed"]:
		var face := action.get_theme_stylebox(state)
		var left := face.get_content_margin(SIDE_LEFT)
		var right := face.get_content_margin(SIDE_RIGHT)
		var label_end := (action.size.x + left - right + width) * 0.5
		if rate.position.x - label_end < 10.0 or rate.get_rect().end.x > action.size.x - 10.0:
			return "Cue crowds the action on " + state
		var fill := UI.PANEL.blend(face.bg_color)
		if _contrast(rate.get_theme_color("font_color"), fill) < 4.5:
			return "Low contrast on " + state
	return ""


func _offer(tag: String) -> void:
	check(tag + ".button", [action.is_visible_in_tree(), action.disabled, action.get_rect(),
		action.text, action.accessibility_name], [true, false, RECTS.Guide, "Guide to orbit", "Guide to orbit"])
	check(tag + ".visible", _readability(), "")
	var hint := _cue("Guide")
	check(tag + ".description", hint.contains("If accepted") and hint.contains("clock") and hint.contains("1×"), true)
	var right := action.get_global_rect().get_center() + Vector2(76, 0)
	check(tag + ".hit", _hover(right) == action, true)


func _takeover() -> bool:
	return action.is_visible_in_tree() and not action.disabled and action.text == "Take manual control" \
		and not _visible_rate() and _cue("Guide").contains("cuts throttle") and not _cue("Guide").contains("1×")


func _deck_guide() -> void:
	var before := line.snapshot()
	_offer("clock.pad")
	check("clock.paused", deck.rate == 0.0 and line.clock_s == 0.0 and line.snapshot() == before, true)
	await capture("guide_clock")
	# Record both choices before the error banner from the rejection exercise.
	await press(KEY_H)
	await capture("guide_departure")
	await press(KEY_H)
	check("clock.preview", not deck.busy() and line.snapshot() == before and deck.rate == 0.0, true)
	await text_in("Range/Power/Target", "0")
	await click(GUIDE)
	check("clock.rejection", line.reason.contains("positive orbital altitude"), true)
	check("clock.unchanged", line.snapshot() == before and deck.rate == 0.0 and not deck.busy(), true)
	check("clock.retry", _visible_rate() != null and not action.disabled, true)
	await text_in("Range/Power/Target", "165")
	# Read both the accepted speed and the manual handoff before the next physics tick.
	_tap(GUIDE)
	check("clock.start", [line.control_owner(), line.computer().state.get("target_m"), deck.rate, line.clock_s],
		["ascent", 165000.0, 1.0, 0.0])
	check("clock.takeover", _takeover(), true)
	_tap(GUIDE)
	check("clock.manual", [line.control_owner(), deck.rate, line.clock_s], ["manual", 1.0, 0.0])
	_tap("Range/Time/Speed0")
	check("clock.return", _visible_rate() != null and action.text == "Guide to orbit" and deck.rate == 0.0, true)


func _departure_guide() -> void:
	await press(KEY_H)
	var page: Control = deck.get_node("Departure")
	check("clock.departure", not action.is_visible_in_tree() and page.get_node("Guide").text == "Guide to orbit"
		and page.get_node("Cue").text.contains("Play starts flight"), true)
	await click("Range/Departure/Guide")
	check("clock.armed", [line.control_owner(), deck.rate, line.clock_s, line.active().state.stage],
		["ascent", 0.0, 0.0, 0])
	await press(KEY_H)
	check("clock.back", _takeover() and deck.rate == 0.0 and line.clock_s == 0.0, true)
	await click(GUIDE)
	check("clock.release", line.control_owner() == "manual" and deck.rate == 0.0 and _visible_rate() != null, true)


func _restore_guide() -> void:
	var path: String = app.slot + ".workshop"
	var saved := line.snapshot()
	await click("Nav/Save")
	check("clock.write", FileAccess.file_exists(path), true)
	await click("Range/Power/Full")
	check("clock.changed", line.snapshot() != saved and deck.rate == 0.0, true)
	await click("Nav/Restore")
	var prior := line
	line = app.session.line
	check("clock.loaded", line != prior and line.snapshot() == saved and deck.rate == 0.0, true)
	_offer("clock.restored")
	_tap(GUIDE)
	check("clock.resume", line.control_owner() == "ascent" and deck.rate == 1.0 and _takeover(), true)
	_tap("Range/Time/Speed0")
	_tap(GUIDE)
	check("clock.cleanup", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)


func _disabled(owner: String, reason: String) -> void:
	check("clock." + owner, line.control_owner() == owner and action.disabled and not _visible_rate()
		and _cue("Guide").contains(reason) and not _cue("Guide").contains("1×"), true)
	var before := line.snapshot()
	_tap(GUIDE)
	check("clock." + owner + ".inert", line.snapshot() == before and deck.rate == 0.0, true)


func _other_vehicles() -> void:
	await click("Range/Power/Stage")
	await click("Range/Power/Stage")
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	_disabled("detached", "Detached stage")
	await click("Range/Workshop")
	await click("Workshop/Files")
	await click("Workshop/Overlay/Swift")
	await click("Workshop/Fly")
	check("clock.aircraft", line.active().state.bay, "horizontal")
	_offer("clock.swift")
	# Close the two practice collars with the aligned power_panel fixture.
	var approach := {"pitch_deg": 0.0, "yaw_deg": 0.0, "roll_deg": 0.0, "right_m": 0.0,
		"up_m": 0.0, "right_mps": 0.0, "up_mps": 0.0, "closure_mps": 0.07, "gap_m": 0.002, "activate": false}
	check("clock.docking", line.rehearse({}, {}, 2, 2, approach) and line.advance(0.125), true)
	deck.refresh()
	_disabled("locked", "Release the joint")


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://guide-clock-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	panel = deck.get_node("Power")
	action = app.get_node(GUIDE)
	await _deck_guide()
	await _departure_guide()
	await _restore_guide()
	await _other_vehicles()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
