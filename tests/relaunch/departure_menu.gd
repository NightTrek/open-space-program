extends "res://tests/relaunch/day.gd"
## The selected direction, next action and actual control authority must agree.
const UI = preload("res://client/program/palette.gd")
const ROSE := ["North", "East", "South", "West"]
const STRIP := ["Play", "Advance", "Next", "Cut", "Full", "Stage", "Gear", "Anchor"]


func _at(id: String) -> Control:
	return departure.get_node(id)


func _fits(label: Label) -> bool:
	var font := label.get_theme_font("font")
	var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	return label.is_visible_in_tree() and width <= label.size.x and Rect2(0, 0, 1280, 800).encloses(label.get_global_rect())


func _contrast(ink: Color, face: Color) -> float:
	var a := face.blend(ink).srgb_to_linear().get_luminance()
	var b := face.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


func _readable(button: Button) -> bool:
	var ring: StyleBoxFlat = button.get_theme_stylebox("focus")
	var normal: StyleBoxFlat = button.get_theme_stylebox("normal")
	var base := UI.PANEL.blend(normal.bg_color)
	if ring.get_border_width_min() < 2 or _contrast(ring.border_color, base) < 3.0:
		return false
	for state in ["normal", "hover", "pressed", "disabled"]:
		var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
		var face: StyleBoxFlat = button.get_theme_stylebox(state)
		if _contrast(button.get_theme_color(key), UI.PANEL.blend(face.bg_color)) < 4.5:
			return false
	return button.get_theme_stylebox("hover").bg_color != normal.bg_color


func _primary() -> Array:
	var primary := []
	for id in ["Guide", "Manual"] + STRIP:
		var control: Button = _at(id)
		var face: StyleBoxFlat = control.get_theme_stylebox("normal")
		if not control.disabled and face.bg_color == UI.PRIMARY:
			primary.append(id)
	return primary


func _selected(tag: String, expected: String) -> void:
	var visible := []
	var announced := []
	for id in ROSE:
		var button: Button = _at(id)
		var mark_node: ColorRect = button.get_node_or_null("Selected")
		if mark_node and mark_node.is_visible_in_tree() and mark_node.size.y >= 2.0 \
				and mark_node.mouse_filter == Control.MOUSE_FILTER_IGNORE \
				and button.get_global_rect().encloses(mark_node.get_global_rect()):
			visible.append(id)
		if button.accessibility_description.contains("Selected"):
			announced.append(id)
	var chosen := [expected] if expected else []
	check("menu." + tag + ".marker", visible, chosen)
	check("menu." + tag + ".spoken", announced, chosen)


func _ready_panel() -> void:
	check("menu.east_hit", _at("East").get_global_rect(), Rect2(1023, 247, 71, 31))
	check("menu.guide_hit", _at("Guide").get_global_rect(), Rect2(945, 289, 147, 38))
	check("menu.back_hit", _at("Back").get_global_rect(), Rect2(1120, 88, 134, 34))
	var spans := [[28, 116], [249, 104], [365, 145], [530, 88], [624, 132], [762, 85], [853, 135], [995, 255]]
	for i in STRIP.size():
		var b: Button = _at(STRIP[i])
		check("menu.hit." + STRIP[i], b.get_global_rect(), Rect2(spans[i][0], 696, spans[i][1], 35))
		check("menu.quiet." + STRIP[i], b.get_theme_stylebox("normal").bg_color.a, 0.0)
		check("menu.contrast." + STRIP[i], _readable(b), true)
	check("menu.solid", _at("Cut").tooltip_text.contains("solid motors keep burning"), true)
	var shortcuts := false
	for node in departure.get_children():
		if node is Label and node.text.contains("Space") and node.text.contains("Esc return"):
			shortcuts = _fits(node)
	check("menu.shortcuts_fit", shortcuts, true)
	check("menu.units", [_at("Height").accessibility_name.contains("kilometres"),
		_at("Bearing").accessibility_name.contains("degrees"), _at("Interval").accessibility_name.contains("seconds")],
		[true, true, true])
	check("menu.directions", ROSE.all(func(id): return _at(id).accessibility_name.contains(id) \
		and _at(id).accessibility_name.contains("degrees") and _readable(_at(id))), true)
	check("menu.ready", _primary(), ["Guide"])
	_selected("default", "East")
	await capture("departure_menu_ready")


func _bearings() -> void:
	var before := line.snapshot()
	var centre := _at("Compass").get_global_rect().get_center()
	await mark(centre + Vector2(90, -90), MOUSE_BUTTON_LEFT)
	check("menu.diagonal", departure.reading.plan.heading_deg, 45.0)
	_selected("diagonal", "")
	for pair in [["-90", "West"], ["360", "North"], ["450", "East"], ["89.999999", ""]]:
		await text_in(PATH+"Bearing", pair[0])
		_selected("typed." + pair[0], pair[1])
	check("menu.precise", departure.reading.plan.heading_deg, 89.999999)
	await text_in(PATH+"Bearing", "invalid")
	await click(PATH+"Guide")
	_selected("invalid", "")
	check("menu.issue", _at("Notice").text.contains("finite compass bearing"), true)
	check("menu.rejected", _primary(), [])
	_at("South").grab_focus()
	await press(KEY_ENTER)
	_selected("enter", "South")
	check("menu.focus", root.gui_get_focus_owner() == _at("South"), true)
	await mark(Vector2(1058, 262), MOUSE_BUTTON_LEFT)
	_selected("pointer", "East")
	check("menu.preview_only", line.snapshot() == before, true)


func _handoff() -> void:
	await press(KEY_H)
	await press(KEY_T)
	await click("Range/Pointing/Engage")
	await press(KEY_T)
	var held := line.snapshot()
	if not await _open_departure("menu.handoff"):
		return
	check("menu.held", line.control_owner() == "attitude" and line.snapshot() == held, true)
	check("menu.replace", _at("Notice").text.contains("replace") and not _at("Manual").disabled
		and not _at("Guide").disabled and _primary().is_empty(), true)
	check("menu.hold_cue", _at("Cue").text.contains("Full and Cut") and _at("Cue").text.contains("hold"), true)
	check("menu.hold_fit", _fits(_at("Cue")), true)
	for id in ["Full", "Cut"]:
		var tip: String = _at(id).tooltip_text
		check("menu.hold_hint." + id, tip == _at(id).accessibility_description and tip.contains("throttle")
			and not tip.contains("interrupt guidance") and not tip.contains("manual control"), true)
	await press(KEY_Z)
	check("menu.hold_full", [line.control_owner(), line.active().state.controls.throttle], ["attitude", 1.0])
	await press(KEY_X)
	check("menu.hold_cut", [line.control_owner(), line.active().state.controls.throttle], ["attitude", 0.0])
	await click(PATH+"Manual")
	check("menu.released", line.control_owner() == "manual" and _primary() == ["Guide"], true)
	check("menu.no_hold_cue", not _at("Cue").text.contains("hold"), true)


func _flight() -> void:
	var craft: Dictionary = line.active().snapshot()
	await mark(Vector2(1018, 308), MOUSE_BUTTON_LEFT)
	check("menu.armed", line.control_owner(), "ascent")
	check("menu.no_ignition", line.active().snapshot() == craft, true)
	check("menu.tangent", _at("Ray").text, "Plane tangent   90.00°")
	_selected("armed", "East")
	check("menu.play", _primary(), ["Play"])
	check("menu.armed_notice", _at("Notice").text.contains("Play") and _at("Notice").text.contains("Space"), true)
	for id in ["Height", "Bearing"]:
		var field: LineEdit = _at(id)
		var color := field.get_theme_color("font_uneditable_color")
		check("menu.locked." + id, not field.editable and _contrast(color,
			field.get_theme_stylebox("read_only").bg_color) >= 4.5, true)
	check("menu.lock", ROSE.all(func(id): return _at(id).disabled) and _at("Guide").disabled
		and not _at("Manual").disabled and _at("Next").disabled, true)
	check("menu.play_contrast", _readable(_at("Play")), true)
	await capture("departure_menu_armed")
	await press(KEY_SPACE)
	check("menu.running", [deck.rate, _at("Play").text, _primary()], [1.0, "Pause", ["Play"]])
	check("menu.flying_notice", _at("Notice").text.contains("interrupt") and not _at("Notice").text.contains("Play"), true)
	await capture("departure_menu_flying")
	await click(PATH+"Play")
	check("menu.paused", deck.rate == 0.0 and _at("Notice").text.contains("Play"), true)
	# Header buttons can own Space. Direct Play must still work without saving.
	var save: Button = app.get_node("Nav/Save")
	save.grab_focus()
	var note: Label = _at("Notice")
	check("menu.header_focus", save.has_focus() and note.text.contains("Space")
		and note.text.contains("fields") and note.text.contains("header"), true)
	_tap(PATH+"Play")
	check("menu.header_play", deck.rate == 1.0 and not FileAccess.file_exists(app.slot + ".workshop"), true)
	_tap(PATH+"Play")
	await _step("1")
	check("menu.powered", line.active().state.thrust_n > 0.0 and line.computer().active(), true)
	await press(KEY_X)
	check("menu.interrupt", [line.control_owner(), line.active().state.controls.throttle], ["manual", 0.0])
	check("menu.resume", _primary(), ["Guide"])
	await click(PATH+"Stage")
	await mark(Vector2(1187, 105), MOUSE_BUTTON_LEFT)
	check("menu.flight", not departure.visible and deck.sky.visible, true)
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	if await _open_departure("menu.detached"):
		check("menu.non_primary", line.control_owner(), "detached")
		check("menu.restricted", _at("Guide").disabled and _at("Manual").disabled
			and _at("Cue").text.contains("primary") and _primary().is_empty(), true)
		await press(KEY_H)


func _airless() -> void:
	await click("Nav/Workshop")
	await click("Workshop/Site")
	await click("Workshop/Overlay/Site1")
	await click("Workshop/Fly")
	if not await _open_departure("menu.skein"):
		return
	check("menu.vacuum", departure.reading.airless and _at("Notice").text.contains("stage"), true)
	check("menu.stage", _primary(), ["Stage"])
	await capture("departure_menu_airless")
	await click(PATH+"Stage")
	check("menu.after_stage", _primary(), ["Guide"])
	await click(PATH+"Guide")
	check("menu.skein_armed", line.computer().active() and _primary() == ["Play"], true)
	await click(PATH+"Manual")
	check("menu.skein_cancel", line.control_owner(), "manual")
	await click(PATH+"Anchor")
	await click(PATH+"Guide")
	var notice: Label = _at("Notice")
	check("menu.restraint_fit", line.active().state.secured and line.computer().active() and deck.rate == 0.0
		and notice.text.contains("Space") and notice.text.contains("restraint") and _fits(notice), true)
	await click(PATH+"Manual")


func _solid() -> void:
	await click("Nav/Workshop")
	await click("Nav/New")
	for title in ["Wayfinder", "Arch"]:
		await text_in("Workshop/Browse/Search", title)
		await click("Workshop/Browse/Part0")
		if title == "Arch":
			await click("Workshop/Inspector/Below")
		await click("Workshop/Inspector/Commit")
	await click("Workshop/Fly")
	if not await _open_departure("menu.arch"):
		return
	check("menu.arch_build", line.active().state.parts.map(func(p): return p.part_id), ["pod", "arch"])
	check("menu.arch_site", line.primary_id(), "skein")
	check("menu.arch_unlit", _primary().is_empty() and not _at("Stage").disabled
		and _at("Notice").text.contains("solid"), true)
	await click(PATH+"Stage")
	check("menu.arch_lit", departure.reading.drive.solid and departure.reading.drive.thrust_n > 0.0, true)
	check("menu.arch_restart", _primary().is_empty() and not _at("Guide").disabled
		and _at("Notice").text.contains("restart"), true)
	var before := line.snapshot()
	await click(PATH+"Guide")
	check("menu.arch_reason", _at("Notice").text.contains("restart") and _primary().is_empty(), true)
	check("menu.arch_unchanged", line.control_owner() == "manual" and line.snapshot() == before, true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://departure-menu.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	if await _open_departure("menu.vela"):
		await _ready_panel()
		await _bearings()
		await _handoff()
		await _flight()
		await _airless()
		await _solid()
	print("DONE ", count)
	quit(1 if failed else 0)
