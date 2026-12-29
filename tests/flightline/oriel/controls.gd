extends "res://tests/drafting_ui.gd"
## Exercise the same keyboard and pointer path as a launch-day pilot.
const PILOT := "Range/Time/Pilot"
const PAGE := "Range/Oriel"


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("oriel." + id, actual, expected)


func _finish() -> void:
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _key(code: Key, down: bool, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.shift_pressed = shift
	root.push_input(event, true)
	await process_frame


func _fits_lens(pilot: Button) -> bool:
	var font := pilot.get_theme_font("font")
	var points := pilot.get_theme_font_size("font_size")
	var full := font.get_string_size(pilot.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	var words := font.get_string_size(pilot.text.lstrip(" "), HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	for state in ["normal", "hover", "pressed"]:
		var face := pilot.get_theme_stylebox(state)
		var room := pilot.size - face.get_minimum_size()
		if full.x > room.x or full.y > room.y:
			return false
		# Centre the complete caption, including the spaces beside the lens at x = 20.
		var left := face.get_margin(SIDE_LEFT) + floorf((room.x - full.x) * 0.5)
		if left + full.x - words.x <= 20.0 + 10.0:
			return false
	return pilot.alignment == HORIZONTAL_ALIGNMENT_CENTER


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://oriel-ui.json"
	root.add_child(app)
	await process_frame
	var script := "res://client/flightline/oriel/page.gd"
	check("cold", ResourceLoader.has_cached(script), false)
	await click("Workshop/Fly")
	var deck = app.panels.Range
	var launch = app.session.line
	var pilot := app.get_node_or_null(PILOT) as Button
	check("visible", pilot != null and pilot.is_visible_in_tree(), true)
	if not pilot:
		await _finish()
		return
	check("on_demand", ResourceLoader.has_cached(script), false)
	check("clear_of_advance", not pilot.get_global_rect().intersects(app.get_node("Range/Time/Jump").get_global_rect()), true)
	check("public_name", pilot.accessibility_name.contains("Oriel"), true)
	check("track_face", " ".join(pilot.text.split(" ", false)), "Oriel / Track I")
	var title := pilot.accessibility_name.to_lower()
	check("track_name", title.contains("ground track") and title.contains("bearing"), true)
	var help := pilot.tooltip_text.to_lower()
	check("track_help", help.contains("ground speed") and help.contains("direction of travel")
		and help.contains("bearing") and help.contains("launch point") and help.contains("mark"), true)
	check("track_key", pilot.tooltip_text.contains("Press I"), true)
	check("track_description", pilot.accessibility_description == pilot.tooltip_text, true)
	check("track_size", [pilot.size, pilot.get_theme_font_size("font_size")], [Vector2(196, 36), 14])
	check("track_fit", _fits_lens(pilot), true)
	var hint := app.get_node("Range/Time/Hint") as Label
	var idle := hint.text
	app.get_node("Range/Time/Interval").grab_focus()
	await press(KEY_I)
	check("typing", app.get_node_or_null(PAGE) == null, true)
	await press(KEY_ESCAPE)
	var frozen: Dictionary = app.session.snapshot().duplicate(true)
	pilot.grab_focus()
	await press(KEY_ENTER)
	var page = app.get_node_or_null(PAGE)
	check("focus_enter", page != null and page.is_visible_in_tree(), true)
	check("enter_safe", frozen == app.session.snapshot(), true)
	if not page or not page.is_visible_in_tree():
		await _finish()
		return
	check("no_background", deck.pages.current == page and not deck.sky.is_visible_in_tree(), true)
	check("back_focus", page.get_node("Back").has_focus(), true)
	check("ground_fix", page.reading.ok and page.reading.launch != {}, true)
	check("at_launch", page.reading.distance_m < 0.001, true)
	check("manual", page.get_node("ControlOwner").text, "Manual control")
	for item in [["Track", "Ground track"], ["Bearing", "True bearing"], ["Distance", "Surface distance"],
			["Along", "Along track"], ["Cross", "Cross track"], ["Epoch", "Time"],
			["Speed", "Ground speed"], ["Climb", "Climb"], ["Altitude", "Altitude"],
			["TargetFix", "Target coordinates"], ["Position", "Vehicle coordinates"]]:
		var value: Label = page.get_node(item[0])
		var spoken := "unavailable" if value.text == "—" else value.text
		check("label_" + item[0], value.accessibility_name, item[1] + ", " + spoken)
	check("initial_watch", page.watching, false)
	check("stop_disabled", page.get_node("Stop").disabled, true)
	await press(KEY_TAB)
	check("tab_wrap", page.get_node("Mark").has_focus(), true)
	await _key(KEY_TAB, true, true)
	await _key(KEY_TAB, false, true)
	check("tab_reverse", page.get_node("Back").has_focus(), true)
	await press(KEY_W)
	await press(KEY_Z)
	check("blocked_commands", frozen == app.session.snapshot(), true)
	await click(PAGE + "/Mark")
	check("marked", page.reading.source, "mark")
	check("no_north", page.reading.bearing_rad == null, true)
	check("at_mark", page.reading.distance_m, 0.0)
	check("empty_needle", page.get_node("Bearing").text, "—")
	check("no_false_heading", page.get_node("Bearing").accessibility_name, "True bearing, unavailable")
	check("idle_reusable", page.get_node("Home").disabled, false)
	await click(PAGE + "/Watch")
	check("watching", page.watching and not page.is_visible_in_tree(), true)
	check("watch_label", hint.text.begins_with("Mark ") and hint.text.contains("Track "), true)
	check("clock", deck.rate == 0.0 and not deck.busy(), true)
	check("snapshot", app.session.snapshot() == frozen, true)
	await click("Range/Map")
	check("map", deck.chart.is_visible_in_tree() and page.watching, true)
	await press(KEY_I)
	check("shortcut", deck.pages.current == page and page.is_visible_in_tree(), true)
	await click(PAGE + "/Stop")
	check("stop", not page.watching and page.reading.source == "mark", true)
	await click(PAGE + "/Home")
	check("home", page.reading.source, "launch")
	await press(KEY_ESCAPE)
	check("map_return", deck.chart.is_visible_in_tree() and not page.is_visible_in_tree(), true)
	check("hint_reset", hint.text, idle)
	await click("Range/Map")
	pilot.grab_focus()
	await press(KEY_SPACE)
	check("space_opens", page.is_visible_in_tree(), true)
	check("space_paused", deck.rate == 0.0 and frozen == app.session.snapshot(), true)
	await click(PAGE + "/Back")
	await _key(KEY_W, true)
	check("trim_pressed", launch.active().state.controls.pitch, 1.0)
	await press(KEY_I)
	check("release_held", launch.active().state.controls.pitch, 0.0)
	await _key(KEY_W, false)
	await click(PAGE + "/Mark")
	await click(PAGE + "/Watch")
	await click("Nav/Restore")
	check("failed_restore", page.watching and hint.text.begins_with("Mark "), true)
	await click("Nav/Save")
	await click("Nav/Restore")
	check("reloaded", app.session.line != launch, true)
	check("cleared", not page.watching and hint.text == idle, true)
	await click(PILOT)
	check("reset_mark", page.reading.source, "launch")
	await click(PAGE + "/Watch")
	check("on_home", page.watching and hint.text.begins_with("Home "), true)
	await click("Range/Workshop")
	await click("Nav/Range")
	check("view_lifetime", not page.watching and hint.text == idle, true)
	check("functioning", app.get_node("Range/Power/Stage").disabled, false)
	_check_tooltip(app.get_node(PILOT))
	await _finish()


func _check_tooltip(pilot: Button) -> void:
	var surface := pilot.get_theme_stylebox("panel", "TooltipPanel")
	var interval: LineEdit = app.get_node("Range/Time/Interval")
	check("tooltip.local", surface != interval.get_theme_stylebox("panel", "TooltipPanel"), true)
	# The hint sits over both the bright Pause button and the dark clock controls.
	var box := surface as StyleBoxFlat
	var fill := box.bg_color if box and box.draw_center else Color.TRANSPARENT
	var ink := pilot.get_theme_color("font_color", "TooltipLabel")
	var a := fill.blend(ink).srgb_to_linear().get_luminance()
	var b := fill.srgb_to_linear().get_luminance()
	var ratio := (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)
	check("tooltip.contrast", fill.a == 1.0 and ratio >= 4.5, true)
