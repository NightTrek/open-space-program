extends "res://tests/drafting_ui.gd"
## Walk the assembly controls inside the sandbox. Never write the player's slot.
const UI = preload("res://client/program/palette.gd")
const PATH := "Workshop/Assemblies/"
const LAST := Library.Plan.Placement.LAST_ID
var sheet
var design: Dictionary


func _button(id: String) -> void:
	await click(PATH + id)


func _quiet(button: Button) -> bool:
	var face := button.get_theme_stylebox("normal") as StyleBoxFlat
	var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
	var ring := button.get_theme_stylebox("focus") as StyleBoxFlat
	return face != null and face.bg_color.a == 0.0 and face.border_width_top == 0 and face.shadow_size == 0 \
		and hover != null and hover.bg_color.a > 0.0 and ring != null and ring.border_width_left >= 2


func _marked(button: Button) -> bool:
	var line := button.get_node_or_null("Selected") as ColorRect
	return line != null and line.is_visible_in_tree() and line.mouse_filter == Control.MOUSE_FILTER_IGNORE \
		and Rect2(Vector2.ZERO, button.size).encloses(line.get_rect()) and button.accessibility_description.contains("Selected")


func _fits(label: Label) -> bool:
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x <= label.size.x


func _open() -> void:
	await click("Workshop/Files")
	await click("Workshop/Overlay/Assemblies")
	sheet = app.get_node("Workshop/Assemblies")


func _writes() -> void:
	var path: String = app.slot + ".workshop"
	await text_in(PATH + "Name", "Tidal stage")
	await _button("Capture")
	var result: Label = sheet.get_node("Status")
	check("collection.capture", sheet.selected_id == 1 and store.assembly(1).name == "Tidal stage"
		and not FileAccess.file_exists(path), true)
	await click("Nav/Save")
	check("collection.disk", app.nav._message.text == "Workshop saved" and FileAccess.file_exists(path)
		and sheet.is_visible_in_tree(), true)
	check("collection.notice", result.text, "Assembly #1 in collection. The top bar saves to disk.")
	check("collection.detail", result.tooltip_text == result.text and result.accessibility_name == result.text
		and result.get_theme_color("font_color") == UI.SUB and _fits(result), true)
	var bytes := FileAccess.get_file_as_bytes(path)
	check("collection.record", not bytes.is_empty(), true)
	# Deny just this save's staging write, before any backup rotation.
	var conflict := path + ".tmp"
	var created := DirAccess.make_dir_absolute(conflict)
	check("collection.fixture", created, OK)
	if created == OK:
		await click("Nav/Save")
		check("collection.refused", app.nav._message.text.begins_with("Save failed") and sheet.visible
			and FileAccess.get_file_as_bytes(path) == bytes and not FileAccess.file_exists(path + ".bak"), true)
		check("collection.refused_notice", result.text, "Assembly #1 in collection. The top bar saves to disk.")
		check("collection.unstage", DirAccess.remove_absolute(conflict), OK)
	check("collection.cleanup", DirAccess.remove_absolute(path), OK)
	check("collection.active", _marked(sheet.collection.current()) and not _marked(sheet.branch)
		and not sheet.get_node("Capture").visible and sheet.get_node("Place").is_visible_in_tree(), true)
	check("collection.design", store.bench.snapshot() == design, true)


func _ports() -> void:
	await _button("Ports")
	check("ports.tab", _marked(sheet.get_node("Ports")) and not _marked(sheet.get_node("Parts")), true)
	var next: Button = sheet.get_node("Members/Next")
	check("ports.next", _quiet(next) and next.accessibility_name.to_lower().contains("next")
		and next.accessibility_name.to_lower().contains("ports"), true)
	await _button("Members/Next")
	await _button("Members/Row1")
	var index: int = sheet.members.index
	var socket: Dictionary = sheet.preview.socket.duplicate(true)
	var detail: String = sheet.get_node("Detail").text
	check("ports.identity", socket.get("member") == 7 and socket.get("id") == "starboard"
		and sheet.members.first == sheet.members.buttons.size(), true)
	var pixel: Vector2 = sheet.preview.socket_pixel()
	check("ports.starboard", socket.get("member") == 7 and socket.get("id") == "starboard"
		and index == sheet.members.buttons.size() + 1 and _marked(sheet.members.current()), true)
	await _button("Ports")
	check("ports.reselect", sheet.members.index == index and sheet.preview.socket == socket
		and sheet.get_node("Detail").text == detail, true)
	check("ports.marker", sheet.preview.socket_pixel() == pixel and sheet.members.first == sheet.members.buttons.size(), true)
	sheet.get_node("Ports").grab_focus()
	await press(KEY_ENTER)
	check("ports.keyboard", sheet.preview.socket == socket and sheet.members.index == index, true)
	await _button("Explode")
	check("ports.spread", sheet._spread and _marked(sheet.get_node("Explode")) and sheet.preview.socket == socket, true)
	await capture("assembly_menu_ports")
	await _button("Explode")
	check("ports.compact", not sheet._spread and not _marked(sheet.get_node("Explode")), true)
	await _button("Parts")
	check("ports.towline", sheet.preview.selected == 7 and sheet.preview.socket.is_empty()
		and _marked(sheet.get_node("Parts")) and not _marked(sheet.get_node("Ports")), true)
	check("ports.design", store.bench.snapshot() == design and store.assembly(1).count == 2, true)


func _focus_and_review() -> void:
	sheet.collection.current().grab_focus()
	await press(KEY_TAB)
	var preview: Control = sheet.preview
	var outline := preview.get_node_or_null("FocusRing") as Panel
	check("preview.focus", preview.has_focus(), true)
	check("preview.mark", outline != null and outline.is_visible_in_tree() and outline.size == preview.size
		and outline.mouse_filter == Control.MOUSE_FILTER_IGNORE and outline.get_theme_stylebox("panel").border_width_top >= 2, true)
	check("preview.keys", preview.accessibility_description.contains("Home") and preview.accessibility_description.contains("arrow"), true)
	check("preview.hint", sheet.get_node("Gesture").text.contains("Home"), true)
	var eye: Vector3 = preview.camera.position
	await press(KEY_RIGHT)
	check("preview.pan", preview.has_focus() and not preview.camera.position.is_equal_approx(eye), true)
	await press(KEY_HOME)
	check("preview.home", preview.has_focus() and preview.camera.position.is_equal_approx(eye), true)
	await capture("assembly_menu_saved")
	await press(KEY_TAB)
	check("preview.leave", sheet.get_node("Fit").has_focus() and outline != null and not outline.visible, true)
	check("preview.pointer", sheet.get_node("Gesture").text.contains("Drag"), true)
	for down in [true, false]:
		var back := InputEventKey.new()
		back.keycode = KEY_TAB
		back.shift_pressed = true
		back.pressed = down
		root.push_input(back, true)
		await process_frame
	check("preview.back", preview.has_focus() and outline != null and outline.visible, true)
	await _button("Remove")
	var before := store.snapshot()
	var keep: Button = sheet.get_node("Cancel")
	var remove: Button = sheet.get_node("Confirm")
	check("review.focus", keep.has_focus() and sheet.get_node("Shade").visible, true)
	check("review.identity", [keep, remove].all(func(button):
		var cue: String = button.accessibility_description
		return cue.contains("#1") and cue.contains("Tidal stage") and cue.contains("collection")), true)
	await press(KEY_TAB)
	check("review.tab", remove.has_focus(), true)
	await press(KEY_ESCAPE)
	check("review.cancel", not sheet.get_node("Shade").visible and sheet.get_node("Remove").has_focus()
		and store.snapshot() == before and store.bench.snapshot() == design, true)


func _long_ids() -> void:
	await _button("Back")
	var page: int = sheet.collection.buttons.size()
	for i in page:
		store.capture_assembly("Test %d" % i)
	var payload := store.snapshot()
	payload.assemblies.serial = LAST - 1
	check("row.fixture", store.restore(payload), true)
	await _open()
	var long_name := "Orbital platform • Δ ".repeat(9) + "radio"
	await text_in(PATH + "Name", long_name)
	await _button("Capture")
	var first: Button = sheet.get_node("Collection/Row0")
	var title: Label = first.get_node("Title")
	var badge: Label = first.get_node("Badge")
	check("row.identity", sheet.selected_id == LAST - 1 and first.accessibility_name.contains(long_name)
		and first.tooltip_text.contains(long_name) and badge.text == "#%d" % (LAST - 1), true)
	check("row.number", _fits(badge) and badge.get_rect().end.x <= first.size.x
		and title.size.x > 0 and title.get_rect().end.x <= badge.position.x, true)
	check("row.notice", _fits(sheet.get_node("Status")) and sheet.get_node("Status").text.contains(badge.text), true)
	var room := title.size.x
	var next: Button = sheet.get_node("Collection/Next")
	check("row.next", _quiet(next) and next.accessibility_name.to_lower().contains("assemblies"), true)
	await _button("Collection/Next")
	check("row.reuse", sheet.collection.current() == first and _marked(first) and _fits(badge)
		and title.size.x > room and not first.accessibility_name.contains(long_name), true)
	await _button("Collection/Previous")
	check("row.return", sheet.selected_id == LAST - 1 and title.size.x == room and _fits(badge), true)
	await _button("Remove")
	check("row.review", sheet.get_node("Confirm").accessibility_description.contains(long_name)
		and sheet.get_node("Confirm").accessibility_description.contains(badge.text), true)
	await _button("Cancel")
	await _button("Branch")
	await _button("Capture")
	var warning: Label = sheet.get_node("Status")
	check("row.refusal", not store.reason.is_empty() and warning.text == store.reason
		and warning.get_theme_color("font_color") == UI.SUN and store.assembly_index().size() == page + 2, true)
	check("row.design", store.bench.snapshot() == design, true)


func run() -> void:
	app = preload("res://client/sandbox/main.tscn").instantiate()
	app.slot = "user://assembly-menu-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	store = app.session.library
	design = store.bench.snapshot()
	await _open()
	check("assembly.branch", sheet.is_visible_in_tree() and sheet.get_node("Name").has_focus()
		and sheet.get_node("Name").text == "Cask", true)
	check("assembly.primary", sheet.get_node("Capture").get_theme_stylebox("normal").bg_color == UI.PRIMARY
		and not sheet.get_node("Place").is_visible_in_tree(), true)
	check("assembly.caption", sheet.get_node("Purpose").text != sheet.get_node("Capture").text
		and not sheet.get_node("Purpose").text.is_empty(), true)
	await capture("assembly_menu_branch")
	await _writes()
	check("assembly.quiet", ["Back", "Fit", "Focus", "Explode", "Parts", "Ports"].all(
		func(id): return _quiet(sheet.get_node(id))), true)
	check("assembly.row", _quiet(sheet.branch) and _quiet(sheet.get_node("Members/Row1")), true)
	check("assembly.parts", _marked(sheet.get_node("Parts")) and not _marked(sheet.get_node("Ports")), true)
	await _ports()
	await _focus_and_review()
	await _long_ids()
	print("DONE ", count)
	quit(1 if failed else 0)
