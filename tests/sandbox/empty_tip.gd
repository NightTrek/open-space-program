extends "res://tests/program.gd"
## Hover New vehicle over the empty stand while Search keeps keyboard focus.
const COPY := "New vehicle   Ctrl + N\nKeep an empty draft: Library → Save a new copy."
const AWAY := Vector2(547, 413)
var target: Button
var search: LineEdit
var launch: Button
var actions := []


func _shortcut(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = not OS.has_feature("macos")
		event.meta_pressed = OS.has_feature("macos")
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)


func _tips() -> Array[PopupPanel]:
	var found: Array[PopupPanel] = []
	for child in target.get_children():
		if child is PopupPanel and child.visible and child.theme_type_variation == &"TooltipPanel":
			found.append(child)
	return found


func _focused() -> bool:
	return root.gui_get_focus_owner() == search and search.is_visible_in_tree() and search.text.is_empty()


func _unchanged(bench, before: Dictionary) -> bool:
	var bay = app.panels.Workshop
	return app.page == "Workshop" and not bay.popup.visible and not app.panels.has("Range") \
		and bay.studio.selected == 0 and bay.ghosts.is_empty() and bay.inspector.candidate.is_empty() \
		and launch.is_visible_in_tree() and launch.disabled and actions == ["New"] \
		and app.session.library.bench == bench and app.session.snapshot() == before


func _contrast(ink: Color, fill: Color) -> float:
	var a := fill.blend(ink).srgb_to_linear().get_luminance()
	var b := fill.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


func _fits(label: Label, size: Vector2) -> bool:
	if not label or not label.is_visible_in_tree() or label.theme_type_variation != &"TooltipLabel" \
			or not Rect2(Vector2.ZERO, size).encloses(label.get_global_rect()):
		return false
	var font := label.get_theme_font("font")
	var points := label.get_theme_font_size("font_size")
	for line in label.text.split("\n"):
		if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > label.size.x:
			return false
	return label.get_line_count() == 2 and label.get_visible_line_count() == 2 \
		and label.visible_ratio == 1.0 and label.size.y >= label.get_combined_minimum_size().y


# Sample the same images that the rendered run saves for review.
func _picture(tag: String) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check("render." + tag, frame.save_png("res://reports/" + tag + ".png"), OK)
	return frame


# Find a stroke of the second line over sky where white alone would be hard to read.
# The panel may open on either side of the pointer.
func _painted(clean: Image, opened: Image, area: Rect2i, ink: Color) -> bool:
	if clean.get_size() != Vector2i(1280, 800) or opened.get_size() != clean.get_size() \
			or not Rect2i(Vector2i.ZERO, clean.get_size()).encloses(area):
		return false
	var stroke := ink.to_html(false)
	for y in range(area.get_center().y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if opened.get_pixel(x, y).to_html(false) == stroke:
				var sky := clean.get_pixel(x, y)
				if sky.to_html(false) != stroke and _contrast(Color.WHITE, sky) < 4.5:
					return true
	return false


func _inspect(clean: Image, opened: Image) -> void:
	var tips := _tips()
	var tip: PopupPanel = tips[0] if tips.size() == 1 else null
	var box := Rect2(tip.position, tip.size) if tip else Rect2()
	var shown := tip != null and tip.is_embedded() and box.has_area() and root.get_visible_rect().encloses(box)
	var label := tip.get_child(0) as Label if tip and tip.get_child_count() == 1 else null
	check("empty_tip.popup", shown, true)
	check("empty_tip.copy", label.text if label else "", COPY)
	check("empty_tip.fit", _fits(label, box.size), true)
	var panel := tip.get_theme_stylebox("panel") as StyleBoxFlat if tip else null
	var fill := panel.bg_color if panel and panel.draw_center else Color.TRANSPARENT
	var ink := label.get_theme_color("font_color") if label else Color.TRANSPARENT
	if label:
		ink *= label.modulate * label.self_modulate
	var black := _contrast(ink, Color.BLACK.blend(fill))
	var white := _contrast(ink, Color.WHITE.blend(fill))
	var legible := shown and panel != null and panel.draw_center and minf(black, white) >= 4.5
	check("empty_tip.contrast", {} if legible else {"black": black, "white": white}, {})
	if DisplayServer.get_name() != "headless":
		var text := label.get_global_rect() if label else Rect2()
		text.position += box.position
		check("empty_tip.paint", shown and clean != null and opened != null \
			and _painted(clean, opened, Rect2i(text), ink), true)


func run() -> void:
	check("empty_tip.boot", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	if failed:
		quit(1)
		return
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://empty-tip-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	target = app.get_node("AssemblyFloor/Toolbar/New")
	search = app.get_node("AssemblyFloor/Tools/Tray/Search")
	launch = app.get_node("AssemblyFloor/Toolbar/Fly")
	var library = app.session.library
	var spire: Dictionary = library.bench.snapshot()
	var fleet: Dictionary = app.session.line.snapshot()
	check("empty_tip.spire", spire.name == "Spire" and spire.parts.size() == 7 and library.files.is_empty() \
		and not launch.disabled and app.session.line.flights.is_empty() and app.session.line.clock_s == 0.0, true)
	app.nav.action.connect(func(id): actions.append(id))
	app.panels.Workshop.rollout.connect(func(_plan): actions.append("rollout"))
	target.pressed.connect(func(): actions.append("button"))
	launch.pressed.connect(func(): actions.append("launch"))
	_point(AWAY)
	await _shortcut(KEY_N)
	var bench = library.bench
	check("empty_tip.shortcut", actions, ["New"])
	check("empty_tip.draft", [bench.title, bench.bay, bench.selected, bench.resolved().parts.size(), library.current,
		app.get_node("AssemblyFloor/Toolbar/Title").text], ["New launcher", "vertical", 0, 0, 0, "New launcher"])
	check("empty_tip.filed", library.files.size() == 1 and library.files.get(1) == spire and library.next == 2, true)
	check("empty_tip.disabled", launch.disabled and "part" in launch.tooltip_text \
		and launch.accessibility_description == launch.tooltip_text and app.session.line.snapshot() == fleet, true)
	check("empty_tip.accessible", [target.accessibility_name, target.accessibility_description,
		target.get_tooltip(target.size / 2)], ["New vehicle", COPY, COPY])
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await _shortcut(KEY_F)
	check("empty_tip.search", _focused() and search.accessibility_name == "Search parts", true)
	check("empty_tip.idle", _tips().is_empty() and root.gui_get_hovered_control() != target \
		and _unchanged(bench, before), true)
	var clean := await _picture("empty_tip_clean")
	var aim := target.get_global_rect().get_center().round()
	var hits := []
	var record := func(event: InputEvent):
		if event is InputEventMouseMotion:
			hits.append(target.get_global_transform_with_canvas() * event.position)
	target.gui_input.connect(record)
	_point(aim)
	target.gui_input.disconnect(record)
	check("empty_tip.motion", hits, [aim])
	# Let the configured dwell expire, then let the embedded window lay out its label.
	await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5))).timeout
	await process_frame
	await process_frame
	var opened := await _picture("empty_tip_open")
	check("empty_tip.hover", target.is_visible_in_tree() and not target.disabled \
		and root.gui_get_hovered_control() == target and _focused(), true)
	_inspect(clean, opened)
	check("empty_tip.held", _unchanged(bench, before), true)
	_point(AWAY)
	await process_frame
	check("empty_tip.dismiss", _tips().is_empty() and root.gui_get_hovered_control() != target, true)
	check("empty_tip.focus", _focused(), true)
	check("empty_tip.unchanged", _unchanged(bench, before), true)
	await _shortcut(KEY_N)
	check("empty_tip.fresh", actions == ["New", "New"] and app.session.library == library \
		and library.bench != bench and launch.disabled and app.session.snapshot() == before, true)
	var writes := []
	for suffix in ["", ".workshop", ".workshop.tmp", ".workshop.bak", ".workshop.bak.tmp"]:
		if FileAccess.file_exists(app.slot + suffix):
			writes.append(suffix)
	check("empty_tip.unsaved", writes, [])
	print("DONE ", count)
	quit(1 if failed else 0)
