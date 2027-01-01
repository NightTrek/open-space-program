extends "res://tests/drafting_ui.gd"
## The tray emits intentions. Mount it on a read-only studio with a real
## workshop vehicle and exercise the same hit owners as the assembly floor.
const TRAY := "res://client/sandbox/parts_tray/tray.gd"
const Catalog = Library.Plan.Catalog
const POINTER_DETAILS := "Right-click for details"
const POINTER_HELP := "Click to choose   ·   Drag to attach\n" + POINTER_DETAILS
const FOCUS_DETAILS := "Right-click, Menu or Shift+F10 for details"
const FOCUS_HELP := "Enter to choose   ·   Drag to attach\n" + FOCUS_DETAILS
const SPOKEN_ACTION := "Click or Enter to choose. Drag to attach"
var choices := []
var help := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("tray." + id, actual, expected)


func run() -> void:
	check("component", ResourceLoader.exists(TRAY), true)
	if not failed:
		await _exercise()
	print("DONE ", count)
	quit(1 if failed else 0)


func _watch(node: Node) -> void:
	if node.name == "Sandbox" and node.get_parent() == root:
		node_added.disconnect(_watch)
		node.ready.connect(_mount.bind(node))


func _mount(host: Control) -> void:
	# Match the floor's startup order. The tray enters under two controls
	# while hidden, then the host reveals it and supplies its selection.
	var outer := Control.new()
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.hide()
	host.add_child(outer)
	var inner := Control.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(inner)
	app = load(TRAY).new()
	app.position = Vector2(0, 46)
	app.choose.connect(func(id): choices.append(id))
	app.inspect_part.connect(func(id): help.append(id))
	inner.add_child(app)
	outer.show()
	app.set_part("")
	var bay = host.panels.Workshop
	store = host.session.library
	for node in host.get_children():
		if node is Control and node != bay and node != outer:
			node.hide()
	for node in bay.get_children():
		if node is Control and node != bay.studio:
			node.hide()
	bay.studio.position = Vector2(270, 46)
	bay.studio.size = Vector2(1010, 754)


func _exercise() -> void:
	var files := DirAccess.get_files_at("user://")
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	node_added.connect(_watch)
	check("scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	var original := store.snapshot().duplicate(true)
	var workshop: Dictionary = current_scene.session.snapshot().duplicate(true)
	await process_frame
	var first := _tiles()
	var x := {}
	var y := {}
	for tile in first:
		x[tile.position.x] = true
		y[tile.position.y] = true
	check("opening.hits", [x.size(), y.size(), first.size()], [3, 8, 24])
	if failed:
		return
	check("bounds", app.get_global_rect(), Rect2(0, 46, 270, 692))
	check("first", first[0].part.id, "pod")
	check("quiet", app.get_node("Details").visible, false)
	check("categories", _groups(), [""] + Catalog.categories())
	check("active", app.get_node("Heading").text, "All parts")
	check("hit_owners", _missed(), [])
	_move(Vector2(1090, 325))
	await _frame("first")
	_hover("Part0")
	check("hover_name", _description().contains(first[0].part.name), true)
	check("hover_mass", _description().contains("kg") and _description().contains("dry"), true)
	check("hover_capacity", _description().contains("1 seat"), true)
	check("hover_help", [first[0].has_focus(), _description().get_slice("\n\n", 1)], [false, POINTER_HELP])
	check("passive", [choices, help], [[], []])
	_tap("Part0", MOUSE_BUTTON_RIGHT)
	check("right_click", [choices, help], [[], ["pod"]])
	_tap("Part0")
	check("mouse", choices, ["pod"])
	check("chosen", first[0].chosen, true)
	app.set_part(first[1].part.id)
	check("sync", [first[0].chosen, first[1].chosen, choices], [false, true, ["pod"]])
	_move(Vector2(1040, 130))
	first[0].grab_focus()
	await press(KEY_RIGHT)
	check("keyboard_focus", first[1].has_focus(), true)
	check("focus_details", [_description().contains(first[1].part.name), _description().get_slice("\n\n", 1)],
		[true, FOCUS_HELP])
	await press(KEY_ENTER)
	check("keyboard_choose", choices, ["pod", first[1].part.id])
	await press(KEY_MENU)
	check("keyboard_specs", help, ["pod", first[1].part.id])
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_F10
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event, true)
	check("shift_specs", help, ["pod", first[1].part.id, first[1].part.id])
	await _cancel_drag()
	await _browse()
	await _search()
	await _later()
	_placement()
	await _reset_filters()
	check("no_other_commands", [choices.size(), help.size()], [3, 3])
	await _starters()
	await _held_scroll()
	check("unchanged", store.snapshot() == original, true)
	check("session", current_scene.session.snapshot() == workshop, true)
	check("no_files", files == DirAccess.get_files_at("user://"), true)


func _tiles() -> Array:
	return app.get_children().filter(func(n): return n is Button and "part" in n and n.visible)


func _groups() -> Array:
	var names := []
	for n in app.get_children():
		if n is Button and "category" in n and n.visible:
			names.append(n.category)
	return names


func _description() -> String:
	var card: RichTextLabel = app.get_node("Details")
	return card.get_parsed_text() if card.is_visible_in_tree() else ""


func _move(point: Vector2, delta := Vector2.ZERO) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.relative = delta
	if delta != Vector2.ZERO:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func _hover(path: String) -> void:
	_move(app.get_node(path).get_global_rect().get_center())


func _missed() -> Array:
	var misses := []
	var rects := []
	for node in app.get_children():
		if not (node is Button or node is LineEdit) or not node.visible:
			continue
		var box: Rect2 = node.get_global_rect()
		var inner := box.grow(-2)
		if not app.get_global_rect().encloses(box) or rects.any(func(r): return box.intersects(r)):
			misses.append(str(node.name) + ".bounds")
		rects.append(box)
		if not node.accessibility_name or node.focus_mode != Control.FOCUS_ALL:
			misses.append(str(node.name) + ".name")
		for point in [box.get_center(), inner.position, inner.end, Vector2(inner.position.x, inner.end.y),
				Vector2(inner.end.x, inner.position.y)]:
			_move(point)
			if root.gui_get_hovered_control() != node:
				misses.append(str(node.name) + ".pointer")
	return misses


func _mouse(point: Vector2, code: MouseButton, down: bool, left_held := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = code
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if left_held or (down and code == MOUSE_BUTTON_LEFT) else 0
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func _tap(path: String, code := MOUSE_BUTTON_LEFT) -> void:
	var at: Vector2 = app.get_node(path).get_global_rect().get_center()
	_mouse(at, code, true)
	_mouse(at, code, false)


func _begin_drag(tile: Button) -> void:
	var at: Vector2 = tile.get_global_rect().get_center()
	_move(at)
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	await process_frame
	_move(at + Vector2.RIGHT * 26, Vector2.RIGHT * 26)
	await process_frame


func _press_and_scroll(at: Vector2, direction: MouseButton) -> void:
	_move(at)
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	for down in [true, false]:
		_mouse(at, direction, down, true)
	await process_frame


func _held_scroll() -> void:
	app.reset_filters()
	var tile = app.get_node("Part0")
	var at: Vector2 = tile.get_global_rect().get_center()
	var before := choices.size()
	var picked: String = app.picked
	# The same button now represents a different part. Neither its release
	# nor the viewport's drag request should act on the replacement.
	await _press_and_scroll(at, MOUSE_BUTTON_WHEEL_DOWN)
	check("held.scroll", [app.start, tile.part.id], [3, "kite"])
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	check("held.release", [choices.size(), app.picked], [before, picked])
	before = choices.size()
	_tap("Part0")
	check("held.fresh_click", choices.slice(before), ["kite"])
	await _press_and_scroll(at, MOUSE_BUTTON_WHEEL_UP)
	_move(at + Vector2.RIGHT * 26, Vector2.RIGHT * 26)
	await process_frame
	check("held.drag", root.gui_is_dragging(), false)
	if root.gui_is_dragging():
		await press(KEY_ESCAPE)
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	check("held.selection", app.picked, "kite")
	await _begin_drag(tile)
	check("held.fresh_drag", root.gui_get_drag_data(), {"source": "hardware", "part_id": "pod"})
	await press(KEY_ESCAPE)
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	# At the top edge, a wheel event rebinds the same part.
	await _press_and_scroll(at, MOUSE_BUTTON_WHEEL_UP)
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	check("held.edge", [app.start, choices.back()], [0, "pod"])


func _cancel_drag(prefix := "", before := 2) -> void:
	var tile = app.get_node("Part2")
	await _begin_drag(tile)
	check(prefix + "dragging", root.gui_is_dragging(), true)
	check(prefix + "payload", root.gui_get_drag_data(), {"source": "hardware", "part_id": tile.part.id})
	await press(KEY_ESCAPE)
	check(prefix + "cancelled", root.gui_is_dragging(), false)
	_mouse(Vector2(1020, 114), MOUSE_BUTTON_LEFT, false)
	check(prefix + "no_drag_choice", choices.size(), before)


func _browse() -> void:
	var ids := []
	var omissions := []
	for page in ceili(Catalog.all().size() / 24.0):
		if page:
			_tap("Next")
		for button in _tiles():
			var item: Dictionary = button.part
			var detail: String = button.accessibility_description
			if not button.accessibility_name.contains(item.name) or not detail.contains(item.id) \
					or not detail.contains(item.category) or not detail.contains("dry") \
					or not detail.ends_with(SPOKEN_ACTION + ". " + FOCUS_DETAILS + "."):
				omissions.append(item.id)
			ids.append(item.id)
	var expected := Catalog.all().keys()
	ids.sort()
	expected.sort()
	check("entire_catalog", ids == expected, true)
	check("descriptions", omissions, [])
	check("end", app.get_node("Next").disabled, true)
	_tap("Prev")
	check("back", app.get_node("Next").disabled, false)
	_tap("GroupAll")
	var initial := _tiles()
	var after: String = initial[3].part.id
	_tap("Part2", MOUSE_BUTTON_WHEEL_DOWN)
	check("wheel_row", _tiles()[0].part.id, after)
	_tap("Part2", MOUSE_BUTTON_WHEEL_UP)
	check("wheel_back", _tiles()[0].part.id, "pod")
	var first: Button = app.get_node("Part0")
	first.grab_focus()
	await press(KEY_PAGEDOWN)
	check("page_key", root.gui_get_focus_owner().part.id, app.results[24].id)
	await press(KEY_END)
	var last: Dictionary = Catalog.all().values().back()
	check("last", root.gui_get_focus_owner().part.id, last.id)
	await press(KEY_ENTER)
	check("last_choice", choices.back(), last.id)
	await press(KEY_HOME)
	check("home", root.gui_get_focus_owner().part.id, "pod")
	var wrong := []
	for category in Catalog.categories():
		_tap("Group" + category)
		if app.results != Catalog.search("", category) or app.get_node("Heading").text != category:
			wrong.append(category)
	check("all_categories", wrong, [])
	_tap("GroupAll")


func _search() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_F
		event.ctrl_pressed = true
		event.pressed = down
		root.push_input(event, true)
	check("search_focus", app.get_node("Search").has_focus(), true)
	await text_in("Search", "swift")
	check("matches", app.results == Catalog.search("swift"), true)
	check("filtered_count", _tiles().size(), app.results.size())
	await press(KEY_DOWN)
	check("search_keyboard", app.get_node("Part0").has_focus(), true)
	check("search_help", _description().contains("Swift canopy"), true)
	await _frame("search")
	await text_in("Search", "zznomatch")
	check("empty", [_tiles().size(), app.get_node("Clear").visible, app.get_node("Empty").visible], [0, true, true])
	check("empty_hits", _missed(), [])
	_tap("Clear")
	check("recovery", [app.get_node("Search").text, app.results.size()], ["", Catalog.all().size()])
	check("clear_focus", app.get_node("Search").has_focus(), true)


func _later() -> void:
	_tap("GroupPower")
	check("later", app.results == Catalog.search("", "Power"), true)
	check("later_hits", _missed(), [])
	var i: int = app.results.find_custom(func(p): return p.id == "daybreak")
	_hover("Part%d" % i)
	check("solar_rating", _description().contains("Daybreak") and _description().contains("W"), true)
	await _frame("power")


func _placement() -> void:
	var first := "Place first part   ·   Esc to cancel"
	var attach := "Choose a connector   ·   Esc to cancel"
	_tap("GroupAll")
	_hover("Part0")
	var pod: Button = app.get_node("Part0")
	var summary := _description().get_slice("\n\n", 0)
	var browse := summary + "\n\n" + FOCUS_HELP
	var spoken := pod.accessibility_description
	var card: RichTextLabel = app.get_node("Details")
	app.set_part("pod", first)
	check("hint.hover", [card.size, _description()],
		[Vector2(322, 187), summary + "\nWhen this tile has focus\n" + first + "\n" + POINTER_DETAILS])
	check("hint.spoken", [spoken.contains(SPOKEN_ACTION), pod.accessibility_description],
		[true, spoken.replace(SPOKEN_ACTION, first)])
	_hover("Part1")
	check("hint.other", [_description().get_slice("\n\n", 1), _description().contains(first)], [POINTER_HELP, false])
	_move(Vector2(1040, 130))
	pod.grab_focus()
	app.set_part("pod", attach)
	check("hint.focus", _description(), summary + "\n\n" + attach + "\n" + FOCUS_DETAILS)
	var room := card.size - card.get_theme_stylebox("normal").get_minimum_size()
	check("hint.fit", [card.size, card.get_content_width() <= room.x and card.get_content_height() <= room.y],
		[Vector2(322, 187), true])
	var literal := "[b]Place[/b]   ·   Esc to cancel"
	app.set_part("pod", literal)
	check("hint.plain", _description(), summary + "\n\n" + literal + "\n" + FOCUS_DETAILS)
	app.set_part("pod")
	check("hint.restore", [_description(), pod.accessibility_description], [browse, spoken])
	app.set_part("pod", first)
	app.set_part("drum", attach)
	check("hint.switch", [_description(), pod.accessibility_description], [browse, spoken])
	app.set_part("pod", first)
	app.set_part("")
	check("hint.clear", [_description(), pod.accessibility_description], [browse, spoken])


func _reset_filters() -> void:
	_tap("GroupEngines")
	await text_in("Search", "engine")
	_tap("Next")
	check("reset.setup", app.start > 0 and app.get_node("Heading").text == "Engines", true)
	var owner: Button = app.get_node("GroupEngines")
	owner.grab_focus()
	app.set_part("pod", "Place first part")
	app.reset_filters()
	check("reset.all", [app.get_node("Search").text, app.get_node("Heading").text, app.results.size(), app.start],
		["", "All parts", Catalog.all().size(), 0])
	check("reset.focus", root.gui_get_focus_owner() == owner, true)
	_hover("Part0")
	check("reset.selection", [_tiles()[0].chosen, _description().contains("Place first part")], [true, true])


func _starters() -> void:
	var full: Array = app.results.duplicate()
	app.set_part("")
	await _starter_page("vertical", "capsule", "pod", full)
	await _starter_page("horizontal", "cockpit", "swift_cockpit", full)
	app.reset_filters("horizontal")
	await _cancel_drag("starter.", 3)
	var disabled: Button = app.get_node("Part2")
	disabled.disabled = true
	_tap("Part2", MOUSE_BUTTON_RIGHT)
	await _begin_drag(disabled)
	check("starter.disabled_drag", root.gui_is_dragging(), false)
	if root.gui_is_dragging():
		await press(KEY_ESCAPE)
	_mouse(Vector2(1020, 114), MOUSE_BUTTON_LEFT, false)
	disabled.disabled = false
	_tap("Part23")
	_tap("Part23", MOUSE_BUTTON_RIGHT)
	check("starter.no_hidden_actions", [choices.size(), help.size(), app.picked], [3, 3, ""])
	app.focus_search()
	await press(KEY_DOWN)
	await press(KEY_ENTER)
	check("starter.preview", [choices.back(), choices.size(), app.get_node("BrowseAll").visible],
		["swift_cockpit", 4, true])
	app.finish_start()
	check("starter.install", [app.results == full, _tiles().size(), app.get_node("Part1").chosen], [true, 24, true])
	check("starter.focus_id", app.get_node("Part1").has_focus(), true)
	app.reset_filters("vertical")
	_tap("GroupAll")
	check("starter.all", [app.results == full, _tiles().size(), app.get_node("GroupAll").active], [true, 24, true])
	_tap("Next")
	app.finish_start()
	check("starter.keep_page", app.start, 24)
	app.reset_filters("horizontal")
	_tap("GroupEngines")
	_tap("Next")
	app.finish_start()
	check("starter.keep_category", [app.results == Catalog.search("", "Engines"), app.start], [true, 24])
	app.reset_filters("vertical")
	await text_in("Search", "swift")
	app.finish_start()
	check("starter.keep_query", [app.results == Catalog.search("swift"), app.get_node("Search").text,
		app.get_node("BrowseAll").visible], [true, "swift", false])
	app.focus_search()
	await press(KEY_BACKSPACE)
	check("starter.clear_query", [app.results == full, _tiles().size()], [true, 24])
	app.reset_filters("horizontal")
	await text_in("Search", "zznomatch")
	await press(KEY_DOWN)
	check("starter.empty", app.get_node("Clear").has_focus(), true)
	await press(KEY_ENTER)
	check("starter.clear", [app.results == full, app.get_node("Search").has_focus()], [true, true])


func _starter_page(bay: String, shape: String, lead: String, full: Array) -> void:
	# Only change the studio's presentation. The session must still contain Spire.
	current_scene.panels.Workshop.studio.present({"name": "", "bay": bay, "parts": []}, 0)
	var tag := shape + "s"
	var expected := Catalog.all().values().filter(func(p): return p.shape == shape)
	_move(Vector2(820, 120))
	app.get_node("Part23").grab_focus()
	app.reset_filters(bay)
	var tiles := _tiles()
	check(tag + ".opening", [app.get_node("Heading").text, tiles.size(), tiles[0].part.id],
		[tag.capitalize(), expected.size(), lead])
	check(tag + ".shown", tiles.map(func(tile): return tile.part) == expected, true)
	check(tag + ".prefix", app.results.slice(0, expected.size()) == expected, true)
	var ids: Array = app.results.map(func(p): return p.id)
	var known := Catalog.all().keys()
	ids.sort()
	known.sort()
	check(tag + ".unique", ids == known, true)
	check(tag + ".fallback", tiles[0].has_focus(), true)
	check(tag + ".paging", [app.get_node("Prev").disabled, app.get_node("Next").disabled,
		app.get_node("Page").visible, app.get_node("GroupAll").active], [true, true, false, false])
	check(tag + ".hits", _missed(), [])
	_hover("Part0")
	check(tag + ".hover", _description().contains(Catalog.get_part(lead).name), true)
	await _frame(tag)
	var actors: Array = app._models._actors
	check(tag + ".actors", actors.filter(func(a): return a.visible or a.mesh != null).size(), expected.size())
	_tap("Part0", MOUSE_BUTTON_WHEEL_DOWN)
	check(tag + ".wheel", [app.start, tiles[0].part.id], [0, lead])
	_tap("Part0", MOUSE_BUTTON_WHEEL_UP)
	app.focus_search()
	await press(KEY_DOWN)
	await press(KEY_END)
	check(tag + ".direct_end", tiles.back().has_focus(), true)
	await press(KEY_PAGEDOWN)
	check(tag + ".end", [app.start, tiles.back().has_focus()], [0, true])
	var browse: Button = app.get_node("BrowseAll")
	check(tag + ".action", [browse.visible, browse.text], [true, "Browse all %d parts" % full.size()])
	await press(KEY_TAB)
	check(tag + ".tab", browse.has_focus(), true)
	if bay == "vertical":
		await press(KEY_ENTER)
	else:
		_tap("BrowseAll")
	check(tag + ".expand", [app.results == full, browse.visible, _tiles().size(), tiles[0].has_focus()],
		[true, false, 24, true])


func _projection(tag: String) -> void:
	var models = app._models
	var camera: Camera3D = models._sheet.get_camera_3d()
	var misplaced := []
	var tiles := _tiles()
	for i in tiles.size():
		var tile: Button = tiles[i]
		var actor: MeshInstance3D = models._actors[i]
		var bounds := actor.global_transform * actor.get_aabb()
		var center := camera.unproject_position(bounds.get_center())
		var point: Vector2 = models.position + center * models.size / Vector2(models._sheet.size)
		var extent := Vector2(bounds.size.x, bounds.size.y)
		if not actor.visible or not tile.get_rect().encloses(Rect2(point - extent / 2.0, extent)) \
				or point.distance_to(tile.get_rect().get_center()) > 0.5:
			misplaced.append(tile.part.id)
	check("projection." + tag, misplaced, [])


func _frame(tag: String) -> void:
	await process_frame
	_projection(tag)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var blank := []
	var tiny := []
	for tile in _tiles():
		var box: Rect2i = Rect2i(tile.get_global_rect()).grow(-8)
		var dark := 1.0
		var light := 0.0
		var background := frame.get_pixelv(box.position)
		var ink := 0
		for x in range(box.position.x, box.end.x):
			for y in range(box.position.y, box.end.y):
				var c := frame.get_pixel(x, y)
				var v := c.get_luminance()
				dark = minf(dark, v)
				light = maxf(light, v)
				var diff := Vector3(c.r - background.r, c.g - background.g, c.b - background.b).abs()
				ink += int(diff[diff.max_axis_index()] > 24.0 / 255.0)
		if light - dark < 0.16:
			blank.append(tile.part.id)
		if ink < 100:
			tiny.append(tile.part.id)
	check("models." + tag, blank, [])
	check("coverage." + tag, tiny, [])
	check("png." + tag, [frame.get_size(), frame.save_png("res://reports/tray_" + tag + ".png")],
		[Vector2i(1280, 800), OK])
