extends "res://tests/program.gd"
## Exercise the same sheet, focus chain and data as the assembly hall.
const ANALYSIS := "Workshop/Analysis"
const MENU := "Workshop/Overlay/"
const CAVEAT := "Ideal values stop at the first feed depletion in each event. Flight accounts for air, gravity and spool-up."
const Row = preload("res://client/drafting/part_row.gd")
const HEADINGS := ["Event", "Start mass", "Thrust", "First cutoff", "Deck Δv"]
var desk
var _blank_height: float


func _focused(id: String) -> bool:
	var button := desk.get_node_or_null(id) as Button
	return button and button.is_visible_in_tree() and not button.disabled and button.has_focus()


func _read(id: String) -> String:
	var label := desk.get_node_or_null(id) as Label
	return label.text if label and label.is_visible_in_tree() else ""


func _hover(item: Control) -> bool:
	var motion := InputEventMouseMotion.new()
	motion.position = item.get_global_rect().get_center()
	root.push_input(motion, true)
	return root.gui_get_hovered_control() == item


func _labels() -> Array:
	var labels := []
	for item in desk.get_children():
		if item is Label and item.is_visible_in_tree():
			labels.append(item.text)
	return labels


func _tab_to(id: String) -> bool:
	for i in desk.get_child_count():
		if _focused(id):
			return true
		await press(KEY_TAB)
		if not root.gui_get_focus_owner() or not desk.is_ancestor_of(root.gui_get_focus_owner()):
			break
	return false


func _fits(item: Control) -> bool:
	var font := item.get_theme_font("font")
	var size := item.get_theme_font_size("font_size")
	if item is Label and item.autowrap_mode != TextServer.AUTOWRAP_OFF:
		var extent := font.get_multiline_string_size(item.text, item.horizontal_alignment, item.size.x, size)
		var lines := roundi(extent.y / font.get_height(size))
		extent.y += (lines - 1) * item.get_theme_constant("line_spacing")
		return lines <= item.get_visible_line_count() and extent.y <= item.size.y
	return font.get_string_size(item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= item.size.x


func _layout() -> Array:
	var panel: Rect2 = desk._panel.get_rect()
	var issues := []
	if not Rect2(Vector2.ZERO, desk.size).encloses(panel):
		issues.append("panel")
	var occupied := []
	for item in desk.get_children():
		if not (item is Button or item is Label) or not item.is_visible_in_tree():
			continue
		var rect: Rect2 = item.get_rect()
		if not panel.encloses(rect) or not _fits(item):
			issues.append(item.text)
		for other in occupied:
			if other.intersects(rect):
				issues.append(item.text)
		occupied.append(rect)
	return issues


func _frame() -> Array:
	var close: Button = desk.get_node("Close")
	var subtitle: Label = desk.get_node("Subtitle")
	return [desk._shade.color, desk._panel.get_rect(), desk._panel.get_theme_stylebox("panel").bg_color,
		desk._head.get_rect(), desk._head.get_theme_font_size("font_size"), subtitle.get_rect(),
		subtitle.get_theme_color("font_color"), subtitle.mouse_filter, close.get_rect(),
		close.get_theme_stylebox("normal").bg_color, close.focus_next, root.gui_get_focus_owner().name]


func _events(first: int) -> bool:
	var stages: Array = desk.record.stages
	for i in 3:
		if first + i >= stages.size():
			return _read("Event%d" % i).is_empty()
		var stage: Dictionary = stages[first + i]
		var expected := [str(stage.index), Row.kg(stage.mass_kg), "%.1f kN" % (stage.thrust_n * 0.001),
			"%.1f s" % stage.burn_s, "%.0f m/s" % stage.dv_mps]
		var actual := []
		for key in ["Event", "Start", "Thrust", "Cutoff", "Delta"]:
			actual.append(_read(key + str(i)))
		if actual != expected:
			return false
	return true


func _spire() -> void:
	var before: Dictionary = app.session.snapshot()
	await click(ANALYSIS)
	check("estimate.close", _focused("Close"), true)
	check("estimate.short", not desk.has_node("PrevPage") and not desk.has_node("NextPage"), true)
	check("estimate.disclosure", desk.has_node("Geometry"), true)
	if failed:
		return
	var figures: Dictionary = desk.record.duplicate(true)
	check("estimate.site", _read("Subtitle").contains("Vela") and _read("Subtitle").contains("101.325 kPa")
		and _read("Subtitle").contains("1.225 kg/m³") and _read("Subtitle").contains("9.375 m/s²"), true)
	check("estimate.masses", [_read("LaunchMass"), _read("Propellant"), _read("DryMass")],
		["30278.00 kg", "25700.00 kg", "4578.00 kg"])
	check("estimate.spire_events", figures.stages.size() == 2 and _events(0), true)
	check("estimate.headings", _labels().filter(func(text): return text in HEADINGS), HEADINGS)
	check("estimate.caveat", _read("Caveat"), CAVEAT)
	check("estimate.compact", [_read("Centre"), _read("Moment"), _read("Area")], ["", "", ""])
	var faces := []
	for id in ["Feeds", "Vacuum", "Loads"]:
		faces.append(desk.get_node(id).get_theme_stylebox("normal").bg_color)
	check("estimate.equal_actions", faces[0] == faces[1] and faces[1] == faces[2], true)
	check("estimate.compact_fit", _layout(), [])
	await capture("estimate_spire")
	await press(KEY_TAB)
	check("estimate.tab", _focused("Geometry"), true)
	var anchor: Rect2 = desk.get_node("Geometry").get_global_rect()
	await press(KEY_ENTER)
	check("estimate.expanded", _focused("Geometry") and desk.get_node("Geometry").button_pressed, true)
	check("estimate.anchor", desk.get_node("Geometry").get_global_rect() == anchor, true)
	var com: Vector3 = figures.com_m
	check("estimate.properties", [_read("Centre"), _read("Moment"), _read("Area")],
		["%+.2f / %+.2f / %+.2f" % [com.x, com.y, com.z], "%.2f N m" % figures.torque_nm.length(),
			"%.2f m²" % figures.wing_m2])
	check("estimate.expanded_fit", _layout(), [])
	await capture("estimate_properties")
	await press(KEY_TAB)
	await press(KEY_ENTER)
	check("estimate.feeds", desk.mode == "Feeds" and _focused("Close") and desk.has_node("FeedCard"), true)
	await click(MENU + "Back")
	check("estimate.back_feeds", _focused("Feeds") and not _read("Centre").is_empty(), true)
	await press(KEY_TAB)
	await press(KEY_ENTER)
	check("estimate.vacuum", desk.mode == "Vacuum" and _focused("Close") and desk.has_node("Budget"), true)
	await click(MENU + "Back")
	check("estimate.back_vacuum", _focused("Vacuum") and _events(0), true)
	await click(MENU + "Geometry")
	check("estimate.pointer_fold", _focused("Geometry") and _read("Centre").is_empty(), true)
	check("estimate.immutable", desk.record == figures, true)
	await click(MENU + "Loads")
	check("estimate.loads", not desk.visible and app.get_node("Workshop/LoadPaths").visible, true)
	await press(KEY_ESCAPE)
	check("estimate.read_only", before == app.session.snapshot(), true)


func _blank() -> void:
	await click("Nav/New")
	var before: Dictionary = app.session.snapshot()
	await click(ANALYSIS)
	check("estimate.empty", desk.record.stages.is_empty() and _read("Empty") == "No stage events", true)
	_blank_height = desk._panel.size.y
	check("estimate.no_headings", _labels().filter(func(text): return text in HEADINGS), [])
	check("estimate.empty_no_pager", not desk.has_node("PrevPage") and not desk.has_node("NextPage"), true)
	check("estimate.warning", _read("Warning"), "Place the first part to begin.")
	check("estimate.empty_caveat", _read("Caveat"), CAVEAT)
	check("estimate.empty_fit", _layout(), [])
	await capture("estimate_empty")
	var loads: Button = desk.get_node("Loads")
	check("estimate.blank_loads_disabled", loads.disabled, true)
	check("estimate.blank_reason", _hover(loads) and loads.get_tooltip() == "Install a part to inspect load paths."
		and loads.accessibility_description == loads.get_tooltip(), true)
	await press(KEY_LEFT)
	check("estimate.skip_unavailable", _focused("Vacuum"), true)
	await press(KEY_RIGHT)
	# Test the physical hit area. The common click helper rejects disabled controls.
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = loads.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	check("estimate.blank_stays_open", desk.visible and _focused("Close") and not app.get_node("Workshop/LoadPaths").visible, true)
	await press(KEY_ESCAPE)
	check("estimate.blank_unchanged", not desk.visible and before == app.session.snapshot(), true)
	await type_digits("Workshop/Browse/Search", "WAYFINDER")
	await click("Workshop/Browse/Part0")
	await click("Workshop/Inspector/Commit")
	await click(ANALYSIS)
	check("estimate.first_loads", desk.record.stages.is_empty() and not desk.get_node("Loads").disabled, true)
	await click(MENU + "Loads")
	check("estimate.first_inspect", not desk.visible and app.get_node("Workshop/LoadPaths").visible, true)
	await press(KEY_ESCAPE)


func _long_reading() -> void:
	var plan = app.session.library.bench
	var offset := Vector3(123456.5, -234567.25, 345678.75)
	check("estimate.offset", plan.edit(plan.selected, {"translate_m": offset}), true)
	app.get_node("Workshop").rebuilt()
	await process_frame
	await click(ANALYSIS)
	await click(MENU + "Geometry")
	var label: Label = desk.get_node("Centre")
	check("estimate.centre_axes", "Centre of mass  ·  X / Y / Z (m)" in _labels(), true)
	var value := "%+.2f / %+.2f / %+.2f" % [offset.x, offset.y, offset.z]
	check("estimate.long_tooltip", not _fits(label) and _hover(label) and label.get_tooltip() == value, true)
	check("estimate.long_accessible", label.accessibility_name.contains("Centre of mass")
		and label.accessibility_name.contains(value) and _focused("Geometry")
		and desk.get_node("Geometry").accessibility_description.contains(value), true)
	await press(KEY_ESCAPE)


func _many() -> void:
	# Separate ignition events without tanks give us real feed warnings too.
	await click("Nav/New")
	var plan = app.session.library.bench
	var ready: bool = plan.place("pod")
	for i in 7:
		ready = ready and plan.place("kite", plan.selected, "bottom", {"stage": i * 2})
	app.get_node("Workshop").rebuilt()
	await process_frame
	var before: Dictionary = app.session.snapshot()
	await click(ANALYSIS)
	ready = ready and desk.record.stages.size() == 7 and desk.record.problems.size() > 3
	check("estimate.fixture", ready, true)
	if not ready:
		await press(KEY_ESCAPE)
		return
	var figures: Dictionary = desk.record.duplicate(true)
	check("estimate.first_page", _events(0) and _read("Caveat") == CAVEAT, true)
	check("estimate.tab_page", await _tab_to("NextPage"), true)
	var anchor: Rect2 = desk.get_node("NextPage").get_global_rect()
	await press(KEY_ENTER)
	check("estimate.forward", _focused("NextPage") and _events(3), true)
	await press(KEY_SPACE)
	check("estimate.last", _focused("PrevPage") and _events(6) and desk.get_node("NextPage").disabled, true)
	check("estimate.stable_page", anchor == desk.get_node("NextPage").get_global_rect(), true)
	await press(KEY_ENTER)
	check("estimate.previous", _focused("PrevPage") and _events(3), true)
	await press(KEY_ENTER)
	check("estimate.start", _focused("NextPage") and _events(0) and desk.get_node("PrevPage").disabled, true)
	check("estimate.warning_tab", await _tab_to("NextWarning"), true)
	var viewed := []
	var described := true
	for problem in figures.problems:
		viewed.append(_read("Warning"))
		var advance: Button = desk.get_node("NextWarning")
		described = described and advance.accessibility_description.contains(problem) and advance.get_tooltip().contains(problem)
		await press(KEY_ENTER)
	check("estimate.all_warnings", viewed, figures.problems)
	check("estimate.warning_descriptions", described, true)
	check("estimate.warning_cycle", _focused("NextWarning") and _read("Warning") == viewed[0], true)
	await press(KEY_ENTER)
	check("estimate.second_warning", _read("Warning"), viewed[1])
	await click(MENU + "Geometry")
	await click(MENU + "NextPage")
	check("estimate.open_page", _events(3) and not _read("Area").is_empty(), true)
	check("estimate.full_fit", _layout(), [])
	await capture("estimate_stages")
	await click(MENU + "Feeds")
	await click(MENU + "Back")
	check("estimate.restore", _focused("Feeds") and _events(3) and not _read("Area").is_empty(), true)
	check("estimate.restore_warning", _read("Warning"), viewed[1])
	check("estimate.many_read_only", before == app.session.snapshot() and desk.record == figures, true)
	await press(KEY_ESCAPE)
	await click(ANALYSIS)
	check("estimate.fresh", _focused("Close") and _events(0) and _read("Area").is_empty(), true)
	check("estimate.fresh_warning", _read("Warning"), viewed[0])
	await press(KEY_ESCAPE)


func _swift() -> void:
	await click("Workshop/Files")
	await click(MENU + "Swift")
	var original: Dictionary = app.session.library.snapshot()
	await click(ANALYSIS)
	var sea: Dictionary = desk.record.duplicate(true)
	var caption := _read("Subtitle")
	check("estimate.swift_vela", caption.contains("Vela") and caption.contains("9.375 m/s²")
		and caption.contains("101.325 kPa") and caption.contains("1.225 kg/m³"), true)
	check("estimate.swift_power", sea.engines == 1 and _read("Thrust0") == "14.0 kN" and _events(0), true)
	await click(MENU + "Geometry")
	var area := _read("Area")
	check("estimate.swift_area", sea.wing_m2 > 0.0 and area == "%.2f m²" % sea.wing_m2, true)
	check("estimate.swift_fit", _layout(), [])
	await press(KEY_ESCAPE)
	await click("Workshop/Site")
	await click(MENU + "Site1")
	await click(ANALYSIS)
	caption = _read("Subtitle")
	var gravity := String.num(app.session.launch_site().gravity_mps2, 4)
	check("estimate.swift_skein", caption.contains("Skein") and caption.contains(gravity + " m/s²")
		and caption.contains("0 Pa") and caption.contains("0 kg/m³"), true)
	check("estimate.swift_airless", desk.record.engines == 0 and desk.record.thrust_n == 0.0
		and _read("Thrust0") == "0.0 kN" and _events(0), true)
	check("estimate.swift_warning", _read("Warning"), "Swift fan #3 cannot run here.")
	# Both sheets show a warning. Only the populated one needs a table header.
	check("estimate.empty_trimmed", _blank_height < desk._panel.size.y, true)
	await click(MENU + "Geometry")
	check("estimate.swift_same_area", _read("Area"), area)
	check("estimate.swift_airless_fit", _layout(), [])
	await press(KEY_ESCAPE)
	check("estimate.swift_unchanged", original == app.session.library.snapshot(), true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://estimate-menu.json"
	root.add_child(app)
	await process_frame
	desk = app.get_node("Workshop/Overlay")
	await click("Workshop/Files")
	var files := _frame()
	await press(KEY_ESCAPE)
	await click("Workshop/Site")
	var sites := _frame()
	await press(KEY_ESCAPE)
	await _spire()
	if not failed:
		await click("Workshop/Files")
		check("estimate.library_reset", _frame() == files and _focused("Close") and not desk.has_node("Geometry"), true)
		await press(KEY_ESCAPE)
		await click("Workshop/Site")
		check("estimate.site_reset", _frame() == sites and not desk.has_node("Geometry"), true)
		await press(KEY_ESCAPE)
		await _blank()
		await _long_reading()
		await _many()
		await _swift()
	print("DONE ", count)
	quit(1 if failed else 0)
