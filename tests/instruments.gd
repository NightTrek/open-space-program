extends SceneTree

const PanelScript = preload("res://client/approach/panel.gd")
const FIXTURE := "res://fixtures/approach.json"
var failures := 0
var count := 0
var requests := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "UI-01." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func layout_problem(panel: Control) -> String:
	for child in panel.get_children():
		if not child is Control:
			continue
		if not Rect2(Vector2.ZERO, panel.size).encloses(child.get_rect()):
			return child.name + " escapes panel bounds"
		if child is Label and child.get_visible_line_count() != child.get_line_count():
			return child.name + " clipped"
		for other in panel.get_children():
			if child != other and other is Control and child.get_rect().intersects(other.get_rect()):
				return child.name + " overlaps " + other.name
	return ""


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var panel = PanelScript.new()
	root.add_child(panel)
	await process_frame
	var original := state.duplicate(true)
	panel.present(state)
	check("range", panel.get_node("Range").text, "1000.00 m")
	check("positive", panel.get_node("Closure").text, "+2.00 m/s")
	check("brake", panel.get_node("Braking").text, "20.00 m")
	check("clearance", panel.get_node("Clearance").text, "Cleared")
	check("source_unchanged", state, original)

	var retreat: Button = panel.get_node("Retreat")
	panel.retreat_requested.connect(func(): requests += 1)
	await key(KEY_TAB)
	check("keyboard_focus", retreat.has_focus(), true)
	await key(KEY_ENTER)
	check("keyboard_retreat", requests, 1)
	check("intent_only", state, original)

	state.range_m = 21.0
	panel.present(state)
	check("early_warning", panel.get_node("Advisory").text.contains("BRAKE"), true)
	check("retreat_advice", panel.get_node("Advice").text.contains("Retreat"), true)
	state.closing_mps = -1.5
	panel.present(state)
	check("negative", panel.get_node("Closure").text, "-1.50 m/s")
	check("opening_brake", panel.get_node("Braking").text, "0.00 m")
	check("opening_label", panel.get_node("Advisory").text.contains("OPENING"), true)
	state.closing_mps = 1.0
	state.range_m = 50.0
	panel.present(state)
	check("entry_limit", panel.get_node("Advisory").text, "EXCESS SPEED")
	state.closing_mps = 0.5
	state.axis_error_deg = 3.01
	panel.present(state)
	check("axis", panel.get_node("Advisory").text, "ALIGN")
	state.axis_error_deg = 0.0
	state.brake_mps2 = 0.0
	panel.present(state)
	check("no_brake", panel.get_node("Braking").text, "Unavailable")
	check("brake_fault", panel.get_node("Advisory").text, "BRAKES OFFLINE")
	state.brake_mps2 = 0.1
	state.closing_mps = 0.0
	state.clearance = false
	panel.present(state)
	check("hold", panel.get_node("Clearance").text, "No clearance")
	check("hold_reason", panel.get_node("Advisory").text.contains("HOLD"), true)
	state.lateral_m = [-0.12, 0.36]
	state.clearance = true
	panel.present(state)
	check("port_right", panel.get_node("Right").text, "-0.12 m")
	check("port_up", panel.get_node("Up").text, "+0.36 m")
	state.missed = true
	panel.present(state)
	check("missed", panel.get_node("Advisory").text.contains("MISSED"), true)
	check("escape_available", retreat.disabled, false)
	await process_frame
	check("normal_layout", layout_problem(panel), "")
	var default_size: int = panel.get_node("Advisory").get_theme_font_size("font_size")
	await key(KEY_TAB)
	check("text_focus", panel.get_node("LargeText").has_focus(), true)
	await key(KEY_ENTER)
	check("large_text_enabled", panel.large_text, true)
	await process_frame
	check("large_warning", panel.get_node("Advisory").get_theme_font_size("font_size") > default_size, true)
	check("large_layout", layout_problem(panel), "")
	await key(KEY_ENTER)
	check("large_text_disabled", panel.large_text, false)
	await key(KEY_TAB)
	check("retreat_focus_restored", retreat.has_focus(), true)
	await process_frame
	check("normal_restored", layout_problem(panel), "")
	state.missed = false
	state.lateral_m = [0.0, 0.0]
	state.range_m = 0.2
	state.dwell_ticks = 239
	panel.present(state)
	check("dwell", panel.get_node("Dwell").text, "239 / 240")
	check("abort_available", retreat.disabled, false)
	state.locked = true
	state.dwell_ticks = 240
	panel.present(state)
	check("locked", panel.get_node("Advisory").text.contains("LOCKED"), true)
	check("locked_no_retreat", retreat.disabled, true)
	await key(KEY_ENTER)
	check("locked_guard", requests, 1)
	print("DONE ", count)
	quit(1 if failures else 0)
