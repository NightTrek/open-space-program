extends "res://tests/parts_tray.gd"
## Use the same hidden-at-start tray and live Sandbox studio as parts_tray.
## Keep the pointer parked over the studio during the keyboard sequence.


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("clarity." + id, actual, expected)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	node_added.connect(_watch)
	check("scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	var original: Dictionary = current_scene.session.snapshot().duplicate(true)
	_move(Vector2(1040, 130))
	_styles()
	await _pointer()
	await _categories()
	await _selection()
	await _resume_keyboard()
	await _starters_button()
	await _capsule_hints()
	check("session", current_scene.session.snapshot() == original, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _styles() -> void:
	var raised := []
	var unclear := []
	for button in app.get_children():
		if not (button is Button or button is LineEdit):
			continue
		var normal: StyleBoxFlat = button.get_theme_stylebox("normal")
		if "part" in button or "category" in button:
			if normal.shadow_size or normal.border_width_left or normal.border_width_top \
					or normal.border_width_right or normal.border_width_bottom:
				raised.append(button.name)
		var focus: StyleBoxFlat = button.get_theme_stylebox("focus")
		if focus.border_color.b <= focus.border_color.r or focus.border_width_top < 2:
			unclear.append(button.name)
	check("raised", raised, [])
	check("focus_style", unclear, [])


func _pointer() -> void:
	var rest := await _shot("rest")
	if rest:
		check("pixels.rest", _raised_edges(rest), [])
		check("pixels.gear", _dark_gear(rest), true)
	_hover("Part0")
	var pod = app.get_node("Part0")
	check("hover", [root.gui_get_hovered_control() == pod, pod.is_hovered(), pod.has_focus(),
		pod.chosen, _description().contains("Wayfinder"), choices], [true, true, false, false, true, []])
	var hover := await _shot("hover")
	if hover:
		check("pixels.hover", _backing(hover, pod).get_luminance() > _backing(rest, pod).get_luminance()
			and not _ring(hover, pod) and not _flag(hover, pod), true)
	_move(Vector2(1040, 130))
	check("pointer.leave", _description(), "")


func _categories() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_F
		event.ctrl_pressed = true
		event.pressed = down
		root.push_input(event, true)
	var search: LineEdit = app.get_node("Search")
	var all = app.get_node("GroupAll")
	var engines = app.get_node("GroupEngines")
	check("shortcut", search.has_focus(), true)
	var field := await _shot("search")
	if field:
		check("pixels.search", _ring(field, search), true)
	await press(KEY_TAB)
	check("active", [all.has_focus(), all.active, _description()], [true, true, "All parts"])
	var active := await _shot("active")
	if active:
		check("pixels.active", _ring(active, all) and _stripe(active, all), true)
	await press(KEY_TAB)
	check("inactive", [engines.has_focus(), engines.active, all.active], [true, false, true])
	var inactive := await _shot("inactive")
	if inactive:
		check("pixels.inactive", _ring(inactive, engines) and not _ring(inactive, all)
			and _stripe(inactive, all) and not _stripe(inactive, engines), true)
	await press(KEY_ENTER)
	check("filter", [engines.has_focus(), engines.active, all.active, app.results == Catalog.search("", "Engines")],
		[true, true, false, true])
	app.reset_filters()


func _selection() -> void:
	var pod = app.get_node("Part0")
	var next = app.get_node("Part1")
	app.focus_search()
	await press(KEY_DOWN)
	check("before", [pod.part.id, pod.has_focus(), pod.chosen, choices], ["pod", true, false, []])
	var before := await _shot("before")
	if before:
		check("pixels.before", _ring(before, pod) and not _flag(before, pod), true)
	await press(KEY_ENTER)
	check("together", [pod.has_focus(), pod.chosen, pod.accessibility_name, choices],
		[true, true, "Wayfinder (selected)", ["pod"]])
	var together := await _shot("together")
	if together:
		check("pixels.together", _ring(together, pod) and _flag(together, pod), true)
	await press(KEY_RIGHT)
	check("apart", [pod.chosen, next.has_focus(), next.chosen, _description().contains("Swift canopy")],
		[true, true, false, true])
	var apart := await _shot("apart")
	if apart:
		check("pixels.apart", not _ring(apart, pod) and _flag(apart, pod)
			and _ring(apart, next) and not _flag(apart, next), true)
	await press(KEY_MENU)
	_hover("Part0")
	check("mixed", [pod.is_hovered(), pod.chosen, next.has_focus(), _description().contains("Wayfinder"),
		_description().get_slice("\n\n", 1)], [true, true, true, true, POINTER_HELP])
	var mixed := await _shot("mixed")
	if mixed:
		check("pixels.mixed", _flag(mixed, pod) and _ring(mixed, next)
			and _backing(mixed, pod).get_luminance() > _backing(apart, pod).get_luminance(), true)
	_tap("Part0", MOUSE_BUTTON_RIGHT)
	check("inspection", help, ["swift_cockpit", "pod"])
	await _begin_drag(pod)
	check("drag", root.gui_get_drag_data(), {"source": "hardware", "part_id": "pod"})
	check("drag.hidden", _description(), "")
	await press(KEY_ESCAPE)
	_mouse(Vector2(1040, 130), MOUSE_BUTTON_LEFT, false)
	check("unchanged", [root.gui_is_dragging(), pod.chosen, choices], [false, true, ["pod"]])


func _resume_keyboard() -> void:
	app.focus_search()
	await press(KEY_DOWN)
	await press(KEY_RIGHT)
	var swift = app.get_node("Part1")
	_hover("Part0")
	check("resume.hover", [swift.has_focus(), _description().contains("Wayfinder")], [true, true])
	_move(Vector2(1040, 130))
	check("resume.leave", [swift.has_focus(), _description().contains("Swift canopy"),
		_description().get_slice("\n\n", 1)], [true, true, FOCUS_HELP])
	await press(KEY_ENTER)
	var hint := "Tab then Enter to place  ·  Esc to cancel"
	app.set_part(app.picked, hint)
	check("resume.choose", [swift.chosen, choices, _description().contains(hint)],
		[true, ["pod", "swift_cockpit"], true])
	app.focus_search()
	check("resume.search", _description(), "")
	_hover("Part0")
	_tap("Part0")
	_move(Vector2(1040, 130))
	check("pointer.clicked_leave", [app.picked, _description()], ["pod", ""])


func _starters_button() -> void:
	app.set_part("")
	app.reset_filters("vertical")
	app.focus_search()
	await press(KEY_DOWN)
	await press(KEY_END)
	await press(KEY_TAB)
	var browse: Button = app.get_node("BrowseAll")
	check("browse", [_tiles().size(), browse.has_focus()], [8, true])
	var frame := await _shot("browse")
	if frame:
		check("pixels.browse", _ring(frame, browse), true)
	await press(KEY_ENTER)
	check("all_parts", [app.results.size(), _tiles().size(), app.get_node("Part0").has_focus()], [504, 24, true])
	app.reset_filters("horizontal")
	check("aircraft", [_tiles().size(), app.get_node("Part0").part.id], [7, "swift_cockpit"])


func _capsule_hints() -> void:
	app.reset_filters("vertical")
	app.focus_search()
	await press(KEY_DOWN)
	await press(KEY_RIGHT)
	await press(KEY_RIGHT)
	var berth = app.get_node("Part2")
	var cuddy = app.get_node("Part3")
	var focused := _description()
	check("capsules.focus", [berth.has_focus(), focused.begins_with("Berth\n"), focused.get_slice("\n\n", 1)],
		[true, true, FOCUS_HELP])
	var before := choices.size()
	_hover("Part3")
	var hovered := _description()
	check("capsules.hover", [berth.has_focus(), cuddy.is_hovered(), hovered.begins_with("Cuddy\n"),
		hovered.get_slice("\n\n", 1)], [true, true, true, POINTER_HELP])
	await press(KEY_ENTER)
	check("capsules.enter", [choices.slice(before), berth.has_focus(), berth.chosen, berth.accessibility_name,
		cuddy.chosen, cuddy.accessibility_name, _description() == hovered],
		[["berth"], true, true, "Berth (selected)", false, "Cuddy", true])
	_move(Vector2(1040, 130))
	check("capsules.leave", _description(), focused)


func _shot(tag: String) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	# Save native-size samples from the rendered window, with full context for
	# the opening frame and combined selection. Sample pixels on the full image.
	var area := Rect2i(0, 46, 270, 222)
	if tag in ["hover", "mixed"]:
		area.size = Vector2i(600, 272)
	if tag == "browse":
		area.size.y = 352
	if tag == "together":
		check("png.full", frame.save_png("res://reports/clarity_full.png"), OK)
	var sample := frame if tag == "rest" else frame.get_region(area)
	check("png." + tag, [frame.get_size(), sample.save_png("res://reports/clarity_%s.png" % tag)],
		[Vector2i(1280, 800), OK])
	return frame


func _backing(frame: Image, button: Control) -> Color:
	var rect := Rect2i(button.get_global_rect())
	return frame.get_pixel(rect.get_center().x, rect.position.y + 3)


func _raised_edges(frame: Image) -> Array:
	var raised := []
	for button in app.get_children():
		if not ("part" in button or "category" in button):
			continue
		var rect := Rect2i(button.get_global_rect())
		var inside := _backing(frame, button).get_luminance()
		for y in [rect.position.y, rect.end.y - 1]:
			if absf(frame.get_pixel(rect.get_center().x, y).get_luminance() - inside) > 0.02:
				raised.append(button.name)
				break
	return raised


func _dark_gear(frame: Image) -> bool:
	# The same inset, area and luminance delta used for the inherited model
	# checks, specifically looking for the dark landing gear against its field.
	var gear = app.get_node("Part8")
	var rect := Rect2i(gear.get_global_rect()).grow(-8)
	var bg := _backing(frame, gear).get_luminance()
	var dark := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			dark += int(bg - frame.get_pixel(x, y).get_luminance() >= 0.16)
	return gear.part.id == "swift_gear" and dark >= 100


func _contrast(a: Color, b: Color) -> float:
	var x := a.srgb_to_linear().get_luminance()
	var y := b.srgb_to_linear().get_luminance()
	return (maxf(x, y) + 0.05) / (minf(x, y) + 0.05)


func _ring(frame: Image, button: Control) -> bool:
	var rect := Rect2i(button.get_global_rect())
	var mid := rect.get_center()
	for point in [Vector2i(mid.x, rect.position.y + 1), Vector2i(mid.x, rect.end.y - 2),
			Vector2i(rect.position.x + 1, mid.y), Vector2i(rect.end.x - 2, mid.y)]:
		var ink := frame.get_pixelv(point)
		var inside := frame.get_pixelv(point + (mid - point).sign() * 2)
		if ink.b <= ink.r or _contrast(ink, inside) < 3.0:
			return false
	return true


func _stripe(frame: Image, button: Control) -> bool:
	var rect := Rect2i(button.get_global_rect())
	var ink := frame.get_pixel(rect.position.x + 4, rect.get_center().y)
	return ink.r > ink.b and _contrast(ink, _backing(frame, button)) >= 3.0


func _flag(frame: Image, button: Control) -> bool:
	var origin := Vector2i(button.global_position)
	var bg := _backing(frame, button)
	# Probe three points inside the folded corner and one outside its diagonal.
	for offset in [Vector2i(6, 6), Vector2i(6, 12), Vector2i(12, 6), Vector2i(12, 12)]:
		var ink := frame.get_pixelv(origin + offset)
		var gold := ink.r > ink.b and _contrast(ink, bg) >= 3.0
		if gold != (offset != Vector2i(12, 12)):
			return false
	return true
