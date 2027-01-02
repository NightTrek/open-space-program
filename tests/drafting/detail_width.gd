extends "res://tests/program.gd"
## Read all four mount patterns through the standalone tray without choosing a part.
const PARTS := {
	"drum": ["Drum", "445 K", "top, bottom, starboard, port, dorsal, ventral"],
	"needle_125": ["Needle 125", "465 K", "bottom, starboard, port, dorsal, ventral"],
	"skeg": ["Skeg", "445 K", "root, tip, trailing, leading"],
	"buckle": ["Buckle", "790 K", "root, tip"],
}
var bay
var tray
var sheet
var slot := ""
var sent := []
var received := []
var opened := []
var changes := []
var original := {}
var selection := []


func _attach(node) -> void:
	if node.get_parent() == root and node.name == "Sandbox":
		node.slot = slot
		node_added.disconnect(_attach)


func _watch(event: InputEvent) -> void:
	if event is InputEventKey:
		received.append([event.keycode, event.pressed, event.is_command_or_control_pressed(), event.echo])


func _key(code: Key, letter := 0, shortcut := false) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.window_id = root.get_window_id()
		key.keycode = code
		key.physical_keycode = code
		key.unicode = letter if down else 0
		key.ctrl_pressed = shortcut and not OS.has_feature("macos")
		key.meta_pressed = shortcut and OS.has_feature("macos")
		key.pressed = down
		sent.append([code, down, shortcut, false])
		Input.parse_input_event(key)
		Input.flush_buffered_events()
		await process_frame


func _delivery(tag: String, pairs: int) -> void:
	check(tag + ".edges", [received.size(), received == sent, sent.all(func(e): return not Input.is_key_pressed(e[0]))],
		[2 * pairs, true, true])
	sent.clear()
	received.clear()


func _selection() -> Array:
	var plan = bay.library.bench
	return [plan.selected, bay.studio.selected, bay.inspector.port, tray.picked, bay.shelf.picked,
		bay.inspector.choice, bay.inspector.candidate.is_empty(), bay.ghosts.size(), plan.can_undo(), plan.can_redo()]


func _unchanged() -> bool:
	return app.page == "Workshop" and app.session.snapshot() == original and _selection() == selection \
		and changes.is_empty() and not root.gui_is_dragging() and app.session.line.flights.is_empty() \
		and app.slot == slot and not FileAccess.file_exists(slot + ".workshop")


# Measure untrimmed text, including the heading and pager. The controls can
# overlap in the middle of a row, but their aligned strings must stay apart.
func _rows(tag: String, rows: int) -> Dictionary:
	var occupied := []
	var titles := {}
	var values := {}
	var problems := []
	var panel: Rect2 = sheet._panel.get_global_rect()
	check(tag + ".card", panel, Rect2(345, 154, 574, 614))
	for child in sheet.get_children():
		if child is Button and child.is_visible_in_tree():
			occupied.append(child.get_global_rect())
	for child in sheet.get_children():
		var label := child as Label
		if not label or not label.is_visible_in_tree():
			continue
		var rect := label.get_global_rect()
		var style := label.get_theme_stylebox("normal")
		var room := rect.size - style.get_minimum_size()
		var px := label.get_theme_font_size("font_size")
		var font := label.get_theme_font("font")
		var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var left := rect.position.x + style.get_margin(SIDE_LEFT)
		var x := left
		if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
			x += room.x - width
		elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			x += (room.x - width) / 2.0
		var band := Rect2(x, rect.position.y, width, rect.size.y)
		if label.text.strip_edges().is_empty() or width > room.x or font.get_height(px) > room.y \
				or label.autowrap_mode != TextServer.AUTOWRAP_OFF or not panel.encloses(rect) \
				or label.mouse_filter != Control.MOUSE_FILTER_IGNORE or label.focus_mode != Control.FOCUS_NONE \
				or occupied.any(func(area): return area.intersects(band, true)):
			problems.append([label.text, width, room.x, str(rect)])
		occupied.append(band)
		if str(label.name) in ["Heading", "Subtitle"] or label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			continue
		var title := label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT
		var column := titles if title else values
		var row := rect.get_center().y
		var aligned := left == 367.0 if title else (label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
			and left + room.x == 894.0)
		if column.has(row) or px != 15 or not aligned:
			problems.append([label.text, px, str(rect)])
		column[row] = label
	check(tag + ".bounds", problems, [])
	var fields := {}
	for y in titles:
		if values.has(y):
			fields[titles[y].text] = values[y]
	check(tag + ".pairs", [titles.size(), values.size(), fields.size()], [rows, rows, rows])
	return fields


func _picture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check("render." + tag, [image.get_size(), image.save_png("res://reports/" + tag + ".png")],
		[Vector2i(1280, 800), OK])


func _controls() -> Dictionary:
	var buttons := {}
	for item in sheet.get_children():
		if item is Button and item.is_visible_in_tree():
			var id := str(item.name)
			buttons[id] = [item.text, item.get_global_rect()]
			if id not in ["NextPage", "PrevPage"]:
				buttons[id].append(item.disabled)
	return buttons


func _page_drum(tile: Button) -> void:
	# Reopen with the keyboard. Paging rebuilds the controls and returns focus to Close.
	await _key(KEY_MENU)
	var controls := _controls()
	var first := _visible_text()
	check("details.page.reopen", opened == ["drum", "drum"] and sheet.get_node("Close").has_focus()
		and controls.has_all(["NextPage", "PrevPage", "Inspect3D", "Matching"]) and _unchanged(), true)
	for id in ["NextPage", "PrevPage"]:
		var tag: String = "details.page." + id
		await _key(KEY_TAB)
		var button := sheet.get_node_or_null(id) as Button
		var ready := button != null and button.has_focus() and not button.disabled and button.is_visible_in_tree()
		check(tag + ".focus", ready, true)
		if not ready:
			break
		await _key(KEY_ENTER)
		var last: bool = id == "NextPage"
		check(tag + ".controls", [_controls() == controls, sheet.get_node("Close").has_focus(),
			sheet.get_node("NextPage").disabled, sheet.get_node("PrevPage").disabled, _unchanged()],
			[true, true, last, not last, true])
		if last:
			var fields := _rows(tag, 1)
			var estimate: Label = fields.get("Materials estimate")
			check(tag + ".estimate", estimate.text if estimate else "", "93.60 cr")
		else:
			check(tag + ".return", _visible_text(), first)
	await _key(KEY_ESCAPE)
	check("details.page.back", not sheet.visible and tile.has_focus() and opened == ["drum", "drum"] and _unchanged(), true)
	_delivery("details.page", 6)


func _visible_text() -> Array:
	var lines := []
	for item in sheet.get_children():
		if item is Label and item.is_visible_in_tree():
			lines.append(item.text)
	return lines


func _inspect(id: String) -> void:
	var tag := "details." + id
	var example: Array = PARTS[id]
	var query: String = example[0].to_lower()
	var search: LineEdit = tray.get_node("Search")
	var tile = tray.get_node("Part0")
	opened.clear()
	var previous := search.text
	await _key(KEY_F, 0, true)
	check(tag + ".search", [search.has_focus(), search.get_selected_text()], [true, previous])
	for letter in query:
		await _key(letter.to_upper().unicode_at(0), letter.unicode_at(0))
	check(tag + ".filter", [search.text, tile.part.get("id"), tile.is_visible_in_tree()], [query, id, true])
	await _key(KEY_DOWN)
	check(tag + ".down", [tile.has_focus(), tile.accessibility_name, _unchanged()], [true, example[0], true])
	await _key(KEY_MENU)
	check(tag + ".open", [opened, sheet.is_visible_in_tree(), sheet.mode, sheet.get_node("Heading").text,
		sheet.record.get("id"), sheet.get_node("Close").has_focus()], [[id], true, "Details", example[0], id, true])
	# Drum reserves its last row for Inspect in 3D and Compatible motors.
	var fields := _rows(tag, 11 if id == "drum" else 12)
	var mounts: Label = fields.get("Mounts")
	var rating: Label = fields.get("Temperature rating")
	check(tag + ".mounts", [sheet.record.get("mounts", []).map(func(m): return m.id), mounts.text if mounts else ""],
		[Array(example[2].split(", ")), example[2]])
	check(tag + ".readback", [mounts.tooltip_text, mounts.accessibility_name] if mounts else [],
		[example[2], example[2]])
	check(tag + ".temperature", rating.text if rating else "", example[1])
	check(tag + ".passive", _unchanged(), true)
	if id == "drum":
		await _picture("details_drum")
	await _key(KEY_ESCAPE)
	check(tag + ".back", [sheet.visible, tile.has_focus(), tile.is_visible_in_tree(), tile.disabled,
		tile.part.get("id"), search.text, search.editable], [false, true, true, false, id, query, true])
	check(tag + ".quiet", [opened, changes, _unchanged()], [[id], [], true])
	_delivery(tag, query.length() + 4)
	if id == "drum":
		await _picture("details_return")
		await _page_drum(tile)


func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://reports")
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	check("details.phase", Array(OS.get_cmdline_user_args()), ["detail_width"])
	slot = "user://details-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	node_added.connect(_attach)
	var result := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check("details.scene", result, OK)
	if result != OK:
		quit(1)
		return
	await scene_changed
	await process_frame
	app = current_scene
	bay = app.panels.Workshop
	tray = app.get_node("AssemblyFloor/Tools/Tray")
	sheet = bay.popup
	var plan = bay.library.bench
	original = app.session.snapshot().duplicate(true)
	selection = _selection()
	check("details.bay", [app.page, plan.title, plan.bay, plan.resolved().parts.size(), tray.is_visible_in_tree(),
		tray.get_node("Search").text, sheet.visible, _unchanged()], ["Workshop", "Spire", "vertical", 7, true, "", false, true])
	check("details.clear", [bay.inspector.choice, bay.ghosts.size(), plan.can_undo(), plan.can_redo()], ["", 0, false, false])
	tray.inspect_part.connect(func(id): opened.append(id))
	tray.choose.connect(func(id): changes.append(id))
	sheet.action.connect(func(id, _key): changes.append(id))
	root.window_input.connect(_watch)
	for id in PARTS:
		await _inspect(id)
	root.window_input.disconnect(_watch)
	check("details.total", count + 1, 73 if DisplayServer.get_name() == "headless" else 75)
	print("DONE ", count)
	quit(1 if failed else 0)
