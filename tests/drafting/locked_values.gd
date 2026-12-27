extends "res://tests/drafting/selected_text.gd"
## Locked numbers still matter when adjusting the neighbouring controls.
const RUNWAY := "Range/Aircraft/"
const INSPECT := "Workshop/Inspector/"


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("locked." + id, actual, expected)


func _readings(tag: String, fields: Array[LineEdit]) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(tag + ".png", frame.save_png("res://reports/locked_" + tag + ".png"), OK)
	for field in fields:
		# These short numbers sit on the left. Capture before focus to
		# exclude the selection and caret, then inset past all four edges.
		var area := Rect2i(field.get_global_rect()).grow(-6)
		var paper := frame.get_pixel(area.end.x - 1, area.get_center().y)
		var ink := paper
		var cores := 0
		for x in range(area.position.x, area.end.x):
			for y in range(area.position.y, area.end.y):
				var color := frame.get_pixel(x, y)
				if _contrast(color, paper) >= 4.5:
					cores += 1
				if _contrast(color, paper) > _contrast(ink, paper):
					ink = color
		print("LOCKED ", field.name, " ", ink.to_html(), " on ", paper.to_html(),
			"  ratio ", _contrast(ink, paper))
		check(tag + "." + String(field.name) + ".pixels", cores >= 4 and
			_contrast(ink, paper) < _contrast(field.get_theme_color("font_color"), paper), true)


func _locked(tag: String, field: LineEdit, value: String) -> void:
	check(tag + ".value", [field.is_visible_in_tree(), field.editable, field.has_focus(),
		field.text, field.get_selected_text()], [true, false, false, value, ""])
	var face := field.get_theme_stylebox("read_only") as StyleBoxFlat
	var ring := field.get_theme_stylebox("focus") as StyleBoxFlat
	var focused := face.bg_color.blend(ring.bg_color)
	var ink := field.get_theme_color("font_uneditable_color")
	var ratio := minf(_contrast(ink, face.bg_color), _contrast(ink, focused))
	check(tag + ".contrast", [] if ratio >= 4.5 else [ratio], [])
	check(tag + ".muted", _contrast(ink, face.bg_color) <
		_contrast(field.get_theme_color("font_color"), face.bg_color), true)
	await _click_field(field)
	check(tag + ".focus", field.has_focus() and ring.border_color == UI.FOCUS and
		ring.border_width_top >= 2 and _contrast(ring.border_color, focused) >= 3.0, true)
	await _key(KEY_A, true)
	await _type("7")
	check(tag + ".protected", not field.editable and field.text == value, true)


func _first_assembly() -> void:
	await click("Workshop/Files")
	await click("Workshop/Overlay/Assemblies")
	await click(SHELF + "Capture")
	await click(SHELF + "Back")
	await click("Nav/New")
	await click("Workshop/Files")
	await click("Workshop/Overlay/Assemblies")
	await click(SHELF + "Place")
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var inspector = app.get_node("Workshop/Inspector")
	check("assembly.preview", inspector.assembly_id > 0 and not app.session.library.bench.selected, true)
	var gap: LineEdit = app.get_node(INSPECT + "StandOff")
	var twist: LineEdit = app.get_node(INSPECT + "Twist")
	await _readings("assembly", [gap, twist])
	await _locked("gap", gap, "0")
	await _locked("twist", twist, "0")
	check("assembly.unchanged", app.session.snapshot() == before and inspector.assembly_id > 0, true)
	await click(INSPECT + "CancelAssembly")


func _course() -> void:
	await click("Workshop/Files")
	await click("Workshop/Overlay/Swift")
	await click("Workshop/Fly")
	await press(KEY_R)
	await click(RUNWAY + "Circuit")
	var heading: LineEdit = app.get_node(RUNWAY + "Heading")
	var before: Dictionary = app.session.snapshot().duplicate(true)
	check("course.swift", app.session.line.active().state.name, "Swift")
	await _readings("circuit", [heading])
	await _locked("course", heading, "90")
	await click(RUNWAY + "Cruise")
	await _click_field(heading)
	await _key(KEY_A, true)
	await _selection("cruise", heading, "90")
	check("cruise.palette", [heading.get_theme_color("font_color"), heading.get_theme_color("selection_color"),
		heading.get_theme_color("font_selected_color")], [UI.TEXT, UI.PRIMARY, UI.DARK])
	await _type("135")
	check("cruise.edit", heading.text, "135")
	await click(RUNWAY + "Circuit")
	await _locked("relocked", heading, "135")
	await click(RUNWAY + "Cruise")
	check("cruise.retained", heading.editable and heading.text == "135", true)
	check("course.paused", app.session.snapshot() == before and app.session.line.clock_s == 0.0
		and app.panels.Range.rate == 0.0 and not app.panels.Range.busy(), true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://locked-values.json"
	root.add_child(app)
	await process_frame
	await _first_assembly()
	await _course()
	check("no_save", not FileAccess.file_exists(app.slot + ".workshop"), true)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
