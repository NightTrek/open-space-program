extends "res://tests/mount_input.gd"
## Enter through the configured scene with a fresh workshop. Exercise the
## same draft, picks, history, file and flight paths in both layouts.
const FLOOR := "AssemblyFloor/"
const BAR := FLOOR + "Toolbar/"
var bay
var floor_ui
var first_tray: Control
var first_visible := false


# An early Sandbox.ready listener can replace the visible controls. It
# must see the finished floor so a later mount cannot cover its own tray.
func _observe_sandbox(node: Node) -> void:
	if node.name == "Sandbox" and node.get_parent() == root:
		node_added.disconnect(_observe_sandbox)
		node.ready.connect(_observe_floor.bind(node))


func _observe_floor(node: Node) -> void:
	first_tray = node.get_node_or_null(FLOOR + "Tools/Tray")
	first_visible = first_tray != null and first_tray.is_visible_in_tree()


# An embedded Workshop can receive its surface before its first draft.
func _unbound_workshop() -> void:
	var workshop = preload("res://client/drafting/builder.gd").new()
	root.add_child(workshop)
	workshop.set_work_surface(Rect2(270, 46, 1010, 754))
	workshop.set_work_surface()
	check("floor.unbound.metrics", workshop._metrics.any(func(item): return item.visible), false)
	workshop.free()


func run() -> void:
	_unbound_workshop()
	node_added.connect(_observe_sandbox)
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	check("floor.start", change_scene_to_file(scene), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://floor-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	bay = app.panels.Workshop
	floor_ui = app.get_node_or_null("AssemblyFloor")
	check("floor.open", floor_ui != null and floor_ui.is_visible_in_tree(), true)
	check("floor.view", bay.studio.get_global_rect() == Rect2(270, 46, 1010, 754), true)
	check("floor.single_row", app.nav.visible or bay.get_node("Fly").visible, false)
	check("floor.desk_is_closed", bay.shelf.visible or bay.inspector.visible, false)
	check("floor.present", bay.library.bench.resolved().parts.size(), 7)
	if floor_ui == null:
		quit(1)
		return
	check("floor.ready.visible", first_visible, true)
	check("floor.ready.single", first_tray == app.get_node(FLOOR + "Tools/Tray"), true)
	_embedded_lifetime()
	DirAccess.make_dir_recursive_absolute("res://reports")
	var initial: Dictionary = app.session.snapshot()
	var plan = app.session.library.bench
	var studio = bay.studio
	check("floor.live_studio", studio.selected, plan.selected)
	check("floor.ready_name", app.get_node(BAR + "Title").text, "Spire")
	var tray: Control = app.get_node(FLOOR + "Tools/Tray")
	var rim: Rect2 = tray.get_global_rect()
	check("floor.panes.separate", rim.intersects(studio.get_global_rect()), false)
	check("floor.panes.adjacent", rim.end.x, studio.global_position.x)
	check("floor.panes.full", studio.get_global_rect().end, Vector2(1280, 800))
	var hitboxes: Array[Rect2] = []
	for item in app.get_node(FLOOR + "Toolbar").get_children():
		if item is Button or item is LineEdit:
			var area: Rect2 = item.get_global_rect()
			var tag := "floor.bar." + str(item.name)
			check(tag + ".inside", Rect2(0, 0, 1280, 46).encloses(area), true)
			check(tag + ".clear", hitboxes.all(func(other): return not area.intersects(other)), true)
			check(tag + ".named", not item.accessibility_name.is_empty(), true)
			hitboxes.append(area)
	await process_frame
	await _opening_frame(tray)
	var site_button: Button = app.get_node(BAR + "Site")
	check("floor.site.named", site_button.text, app.session.launch_site().label)
	await click(BAR + "Vertical")
	check("floor.bay.still_on", app.get_node(BAR + "Vertical").button_pressed, true)
	await click(FLOOR + "Tools/Axes")
	_check_surface("axes")
	await click(FLOOR + "Tools/Axes")
	await click(BAR + "Engineering")
	check("floor.desk.shown", bay.inspector.is_visible_in_tree() and app.nav.visible, true)
	check("floor.desk.geometry", studio.get_global_rect(), Rect2(312, 138, 968, 518))
	check("floor.desk.draft", app.session.snapshot() == initial, true)
	check("floor.desk.return", app.get_node("Nav/Floor").is_visible_in_tree(), true)
	await capture("assembly_desk")
	await click("Nav/Floor")
	check("floor.back.shown", floor_ui.visible, true)
	check("floor.back.camera", bay.studio == studio, true)
	check("floor.back.draft", app.session.snapshot() == initial, true)
	await text_in(BAR + "Title", "Sunrise")
	await press(KEY_ENTER)
	check("floor.title", plan.title, "Sunrise")
	await click(BAR + "Undo")
	check("floor.undo", plan.title, "Spire")
	await click(BAR + "Redo")
	check("floor.redo", plan.title, "Sunrise")
	await press(KEY_F2)
	check("floor.desk.new_title", app.get_node("Workshop/Title").text, "Sunrise")
	await click("Workshop/Undo")
	await press(KEY_F2)
	check("floor.cross_undo", app.get_node(BAR + "Title").text, "Spire")
	await click(BAR + "Redo")
	check("floor.cross_redo", plan.title, "Sunrise")
	await click(BAR + "Files")
	check("floor.library", bay.popup.is_visible_in_tree() and bay.popup.mode == "Files", true)
	# A translucent dialog should dim the existing shelf and camera together.
	var edge: ColorRect = app.get_node(FLOOR + "SheetEdge")
	var first: Button = tray.get_node("Part0")
	var field: LineEdit = tray.get_node("Search")
	check("floor.library.context", first.is_visible_in_tree(), true)
	check("floor.library.scrim", edge.color == bay.popup._shade.color, true)
	check("floor.library.seam", edge.get_global_rect().end.y, bay.popup.global_position.y)
	check("floor.library.passive", first.get_mouse_filter_with_override(), Control.MOUSE_FILTER_IGNORE)
	check("floor.library.inert", field.get_focus_mode_with_override(), Control.FOCUS_NONE)
	await capture("assembly_library")
	var centre := first.get_global_rect().get_center()
	await _move(centre, Vector2.ZERO)
	check("floor.library.tray_shield", root.gui_get_hovered_control() == bay.popup, true)
	await _mouse(centre, true)
	await _mouse(centre, false)
	await _history(KEY_F)
	check("floor.library.no_pick", bay.inspector.choice, "")
	check("floor.library.no_search", field.has_focus(), false)
	check("floor.library.still_open", bay.popup.visible, true)
	await _move(Vector2(753, 61), Vector2.ZERO)
	check("floor.library.shield", root.gui_get_hovered_control() == studio, false)
	await click("Workshop/Overlay/Close")
	check("floor.library.tray_pointer", first.get_mouse_filter_with_override(), Control.MOUSE_FILTER_STOP)
	check("floor.library.tray_tab", field.get_focus_mode_with_override(), Control.FOCUS_ALL)
	check("floor.library.focus", app.get_node(BAR + "Files").has_focus(), true)
	check("floor.library_closed", not bay.popup.visible and app.get_node(FLOOR + "Tools").is_visible_in_tree(), true)
	await click(BAR + "Site")
	check("floor.site", bay.popup.is_visible_in_tree() and bay.popup.mode == "Sites", true)
	await capture("assembly_site")
	await click("Workshop/Overlay/Site0")
	check("floor.site.focus", site_button.has_focus(), true)
	check("floor.site.matches", site_button.text, app.session.launch_site().label)
	check("floor.site_enabled", app.get_node(BAR + "Site").is_visible_in_tree(), true)
	check("floor.site_closed", not app.get_node("Workshop/Site").is_visible_in_tree(), true)
	await _sheet_keys()
	await click(BAR + "Files")
	await click("Workshop/Overlay/Assemblies")
	check("floor.assemblies", app.get_node("Workshop/Assemblies").is_visible_in_tree(), true)
	check("floor.assemblies.clear", not app.get_node(FLOOR + "Tools").visible, true)
	await text_in("Workshop/Assemblies/Name", "Lower stage")
	await click("Workshop/Assemblies/Capture")
	check("floor.assemblies.stored", bay.library.assembly_index().size(), 1)
	await click(BAR + "Save")
	check("floor.assemblies.file", FileAccess.file_exists(app.slot + ".workshop"), true)
	check("floor.assemblies.saved", app.get_node("Workshop/Assemblies").is_visible_in_tree(), true)
	check("floor.assemblies.notice", floor_ui.note.is_visible_in_tree() and floor_ui.note.text == "Workshop saved", true)
	await capture("assembly_collection")
	await _sheet_foot()
	await click("Workshop/Assemblies/Back")
	check("floor.assemblies.back", app.get_node(FLOOR + "Tools").visible, true)
	check("floor.assemblies.opener", app.get_node(BAR + "Files").has_focus(), true)
	await _move(Vector2(1000, 798), Vector2.ZERO)
	check("floor.assemblies.released", root.gui_get_hovered_control() == studio, true)
	await click(FLOOR + "Tools/Analysis")
	await capture("assembly_estimates")
	await click("Workshop/Overlay/Loads")
	check("floor.loads", app.get_node("Workshop/LoadPaths").is_visible_in_tree(), true)
	check("floor.loads.clear", not app.get_node(FLOOR + "Tools").visible, true)
	await capture("assembly_loads")
	await click("Workshop/LoadPaths/Back")
	check("floor.loads.back", app.get_node(FLOOR + "Tools").visible, true)
	check("floor.loads.opener", app.get_node(FLOOR + "Tools/Analysis").has_focus(), true)
	var search := FLOOR + "Tools/Tray/Search"
	await text_in(search, "drum")
	await press(KEY_F1)
	check("floor.lookup.out", app.page, "Centre")
	await press(KEY_F1)
	check("floor.lookup.focus", app.get_node(search).has_focus(), true)
	check("floor.lookup.keep", app.get_node(search).text, "drum")
	await click(BAR + "Horizontal")
	check("floor.lookup.new_bay", app.get_node(search).text, "")
	check("floor.aircraft", bay.library.bench.bay, "horizontal")
	await capture("assembly_plane")
	await click(BAR + "Vertical")
	check("floor.rocket", bay.library.bench.bay, "vertical")
	check("floor.resumed_name", bay.library.bench.title, "Sunrise")
	await click(BAR + "Centre")
	check("floor.centre", app.page, "Centre")
	check("floor.centre.clear", not floor_ui.visible and app.nav.visible, true)
	await click("Nav/Centre")
	check("floor.centre.back", floor_ui.visible and not app.nav.visible, true)
	check("floor.centre.preserves", bay.library.bench.title, "Sunrise")
	await click(BAR + "Save")
	var saved: Dictionary = app.session.snapshot()
	check("floor.saved", FileAccess.file_exists(app.slot + ".workshop"), true)
	check("floor.save.feedback", app.nav._message.text, "Workshop saved")
	await text_in(search, "sprit")
	await click(BAR + "New")
	check("floor.lookup.new_design", app.get_node(search).text, "")
	check("floor.blank", bay.library.bench.selected, 0)
	check("floor.no_rollout", app.get_node(BAR + "Fly").disabled, true)
	check("floor.empty_help", floor_ui._hint.text, "Choose first part")
	check("floor.wait_to_fly", "part" in app.get_node(BAR + "Fly").tooltip_text, true)
	var new_button: Button = app.get_node(BAR + "New")
	check("floor.empty_save_hint", "Library" in new_button.tooltip_text and
		"Save a new copy" in new_button.tooltip_text and
		"Engineering" not in new_button.tooltip_text and new_button.accessibility_description == new_button.tooltip_text, true)
	await press(KEY_F2)
	check("floor.empty_desk", not bay.inspector.visible and bay._metrics.all(func(item): return not item.visible), true)
	check("floor.empty_studio", studio.get_global_rect(), Rect2(312, 138, 968, 518))
	await press(KEY_F2)
	await capture("assembly_empty")
	_rollout("empty", true)
	var rack = app.get_node(FLOOR + "Tools/Tray")
	var tiles := FLOOR + "Tools/Tray/"
	var bench = bay.library.bench
	check("floor.catalogue.count", rack.results.size(), Library.Plan.Catalog.all().size())
	check("floor.catalogue.hot", rack.get_node("Part0").part.id, "pod")
	check("floor.catalogue.row", rack.get_node("Part0").position.y == rack.get_node("Part2").position.y, true)
	check("floor.catalogue.col", rack.get_node("Part0").position.x == rack.get_node("Part3").position.x, true)
	var group: String = Library.Plan.Catalog.categories()[0]
	await click(tiles + "Group" + group)
	check("floor.catalogue.filter", rack.results == Library.Plan.Catalog.search("", group), true)
	await click(tiles + "GroupAll")
	await click(tiles + "Part0")
	check("floor.preview", bay.inspector.choice, "pod")
	check("floor.preview.blank", bench.selected, 0)
	check("floor.preview.active", app.get_node(FLOOR + "Tools/Commit").is_visible_in_tree(), true)
	_check_surface("preview")
	await press(KEY_ESCAPE)
	check("floor.preview.cancel", bay.inspector.choice, "")
	await click(tiles + "Part0")
	check("floor.preview.new_hint", "Esc" in rack.get_node("Details").text and "Enter to choose" not in rack.get_node("Details").text, true)
	await capture("assembly_place")
	_rollout("preview", true)
	await click(FLOOR + "Tools/Commit")
	check("floor.pod", bench.selected, 1)
	check("floor.commit", bench.item(1).get("part_id"), "pod")
	check("floor.commit.clear", app.get_node(FLOOR + "Tools/Commit").visible, false)
	_check_surface("installed")
	await _history(KEY_F)
	check("floor.catalogue.find", rack.get_node("Search").has_focus(), true)
	await text_in(tiles + "Search", "drum")
	check("floor.catalogue.tank", rack.get_node("Part0").part.id, "drum")
	rack.get_node("Part0").grab_focus()
	await process_frame
	check("floor.catalogue.hover", rack.get_node("Details").is_visible_in_tree(), true)
	await capture("assembly_focus")
	_rollout("installed", false)
	await press(KEY_MENU)
	check("floor.details", bay.popup.visible and bay.popup.mode == "Details", true)
	await capture("assembly_details")
	await click("Workshop/Overlay/Close")
	check("floor.details.opener", rack.get_node("Part0").has_focus(), true)
	var at: Vector2 = studio.global_position + studio.project_mount(1, "bottom")
	check("floor.port.onscreen", studio.get_global_rect().has_point(at), true)
	await _mouse(at, true)
	await _mouse(at, false)
	check("floor.port.pick", bay.inspector.port, "bottom")
	await _drag(tiles + "Part0", at, "floor.tank")
	check("floor.tank.new", bench.resolved().parts.size(), 2)
	check("floor.tank.slot", bench.item(bench.selected).get("port"), "bottom")
	check("floor.tank.parent", bench.item(bench.selected).get("parent"), 1)
	check("floor.tank.id", bench.item(bench.selected).get("part_id"), "drum")
	await click(BAR + "Undo")
	check("floor.tank.undo", bench.resolved().parts.size(), 1)
	await click(BAR + "Redo")
	check("floor.tank.redo", bench.resolved().parts.size(), 2)
	await _history(KEY_O)
	check("floor.restore", app.session.snapshot() == saved, true)
	check("floor.restore.view", floor_ui.visible and not app.nav.visible, true)
	check("floor.lookup.restore", rack.get_node("Search").text, "")
	await _patterns()
	var motor := FLOOR + "Tools/StageStrip/Scroll/Rows/Part7"
	app.get_node(motor).grab_focus()
	await process_frame
	await capture("assembly_stages")
	# The surface normal is local to its original tank. A different
	# selected host must never inherit that location from the first.
	bay.inspector.set_candidate("sprit")
	bay._surface(6, Vector3.RIGHT, Vector3.RIGHT)
	check("floor.target.arm", bay.inspector.pick_surface and bay.library.bench.selected == 6, true)
	await click(motor)
	check("floor.stage.mode", bay.inspector.mode, "Stages")
	check("floor.stage.target", bay.library.bench.selected, 7)
	check("floor.stage.focus", app.get_node("Workshop/Inspector/Order").has_focus(), true)
	await capture("assembly_sequence")
	await press(KEY_F2)
	check("floor.stage.back", bay.inspector.mode, "Attach")
	check("floor.stage.clear", app.get_node(motor).is_visible_in_tree(), true)
	check("floor.target.fresh", bay.inspector.normal == Vector3.ZERO, true)
	check("floor.target.no_ghost", bay.ghosts.is_empty(), true)
	check("floor.target.not_armed", bay.inspector.pick_surface, false)

	var order := FLOOR + "Tools/StageStrip/Scroll/Rows/"
	check("floor.order.initial", app.get_node(order + "Stage0/First").text, "First")
	check("floor.order.initial_focus", "First" in app.get_node(motor).accessibility_name, true)
	var prior: Dictionary = bay.library.bench.snapshot()
	await click(motor)
	await text_in("Workshop/Inspector/Order", "2")
	await click("Workshop/Inspector/SetStage")
	await press(KEY_F2)
	check("floor.order.changed", bay.library.bench.item(7).stage, 2)
	check("floor.order.selected", bay.library.bench.selected, 7)
	check("floor.order.first", app.get_node(order + "Stage1/First").text, "First")
	check("floor.order.group", "2 together" in app.get_node(order + "Part4").accessibility_name, true)
	check("floor.order.later", "After 01" in app.get_node(motor).accessibility_name, true)
	await click(BAR + "Undo")
	check("floor.order.undo", bay.library.bench.snapshot() == prior, true)
	check("floor.order.recovered", app.get_node(order + "Stage0/First").text, "First")
	await click(BAR + "Fly")
	check("floor.rollout", app.page, "Range")
	check("floor.flight_visible", not floor_ui.visible and app.nav.visible, true)
	check("floor.flight", app.session.line.flights.size(), 1)
	await click("Nav/Workshop")
	check("floor.resume", app.page, "Workshop")
	check("floor.resume.back", floor_ui.visible and not app.nav.visible, true)
	check("floor.resume.title", app.get_node(BAR + "Title").text, "Sunrise")
	check("floor.resume.no_overlap", not app.get_node("Workshop/Site").is_visible_in_tree(), true)

	await _starters()
	await _preview_flight()
	await click("Nav/Workshop")
	await _keyboard_start("vertical", "pod", 0)
	await click(BAR + "Horizontal")
	await _keyboard_start("horizontal", "swift_cockpit", 1)
	await _revisit_bays()
	await _save_in_library()
	await _empty_file()

	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		var path: String = app.slot + ".workshop" + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("DONE ", count)
	quit(1 if failed else 0)


# Other workshop hosts retain the detailed desk. Their unused floor must
# not allocate an orphan placement control when it leaves the tree.
func _embedded_lifetime() -> void:
	check("floor.pattern.parent", floor_ui.pattern.get_parent() == floor_ui.deck, true)
	var embedded := Control.new()
	var view = floor_ui.get_script().new()
	embedded.add_child(view)
	root.add_child(embedded)
	check("floor.embedded.inactive", view.process_mode == Node.PROCESS_MODE_DISABLED, true)
	check("floor.embedded.empty", view.get_child_count(), 0)
	check("floor.embedded.hidden", view.is_visible_in_tree(), false)
	var unused: Node = view.pattern
	check("floor.embedded.unallocated", is_instance_valid(unused), false)
	embedded.free()
	check("floor.embedded.released", is_instance_valid(unused), false)


# A tile may take clicks even when its viewport captured every mesh at the
# origin. Inspect the interior of each actual tile on the game's first page.
func _opening_frame(tray: Control) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var missing := []
	for i in 24:
		var tile: Button = tray.get_node("Part%d" % i)
		var block := Rect2i(tile.get_global_rect()).grow(-7)
		var bg := frame.get_pixelv(block.position)
		var ink := 0
		var low := 1.0
		var high := 0.0
		for y in range(block.position.y, block.end.y):
			for x in range(block.position.x, block.end.x):
				var color := frame.get_pixel(x, y)
				low = minf(low, color.get_luminance())
				high = maxf(high, color.get_luminance())
				var difference := maxf(absf(color.r - bg.r), maxf(absf(color.g - bg.g), absf(color.b - bg.b)))
				ink += int(difference > 24.0 / 255.0)
		if high - low < 0.16 or ink < 100:
			missing.append(i)
	check("render.assembly_open", [frame.get_size(), missing, frame.save_png("res://reports/assembly_open.png")],
		[Vector2i(1280, 800), [], OK])


# Inspect the same frame as the preceding capture. Exclude the bevel and
# focus ring, and keep the left-aligned icon separate from the caption.
func _rollout(tag: String, disabled: bool) -> void:
	var fly: Button = app.get_node(BAR + "Fly")
	var id := "floor.rollout." + tag
	check(id + ".state", [fly.is_visible_in_tree(), fly.disabled, fly.icon != null, fly.text, fly.accessibility_name],
		[true, disabled, true, "Roll out", "Roll out"])
	if DisplayServer.get_name() == "headless":
		return
	var frame := root.get_texture().get_image()
	var inside := Rect2i(fly.get_global_rect()).grow(-6)
	var fill := frame.get_pixelv(inside.position).srgb_to_linear().get_luminance()
	var rocket := inside
	rocket.size.x = fly.get_theme_constant("icon_max_width")
	var caption := inside.grow_side(SIDE_LEFT, -rocket.size.x - fly.get_theme_constant("h_separation"))
	check(id + ".rocket", _stroke_contrast(frame, rocket, fill) >= 3.0, true)
	check(id + ".caption", _stroke_contrast(frame, caption, fill) >= 4.5, true)


# Require a clear stroke in each half without depending on the exact
# raster position of a glyph or the coverage of antialiased edges.
func _stroke_contrast(frame: Image, area: Rect2i, fill: float) -> float:
	var peaks := Vector2.ONE
	for x in range(area.position.x, area.end.x):
		var side := int(x >= area.get_center().x)
		for y in range(area.position.y, area.end.y):
			var ink := frame.get_pixel(x, y).srgb_to_linear().get_luminance()
			var ratio := (maxf(ink, fill) + 0.05) / (minf(ink, fill) + 0.05)
			peaks[side] = maxf(peaks[side], ratio)
	return minf(peaks.x, peaks.y)


# The 720-pixel collection sits below the detailed desk's header. Dragging
# or scrolling at the bottom edge must not reach the live camera behind it.
func _sheet_foot() -> void:
	var bottom := Vector2(1000, 798)
	var camera: Transform3D = bay.studio.camera.transform
	var before: Dictionary = app.session.snapshot()
	var uncovered := []
	for point in [Vector2(270, 796), bottom, Vector2(1279, 799)]:
		await _move(point, Vector2.ZERO)
		var owner := root.gui_get_hovered_control()
		if not owner or owner == bay.studio:
			uncovered.append(point)
	check("floor.assemblies.foot", uncovered, [])
	await _move(bottom, Vector2.ZERO)
	await _scroll_edge(bottom, MOUSE_BUTTON_WHEEL_UP)
	check("floor.assemblies.wheel", bay.studio.camera.transform == camera, true)
	await _scroll_edge(bottom, MOUSE_BUTTON_WHEEL_DOWN)
	var motion := Vector2(36, -21)
	await _mouse(bottom, true)
	await _move(bottom + motion, motion)
	await _mouse(bottom + motion, false)
	check("floor.assemblies.drag", bay.studio.camera.transform == camera, true)
	await _move(bottom, -motion)
	check("floor.assemblies.draft", app.session.snapshot() == before, true)
	check("floor.assemblies.open", app.get_node("Workshop/Assemblies").is_visible_in_tree(), true)


func _scroll_edge(point: Vector2, direction: MouseButton) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = direction
		event.position = point
		event.global_position = point
		event.factor = 1.0
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _check_surface(tag: String) -> void:
	check("floor.surface." + tag + ".bounds", bay.studio.get_global_rect(), Rect2(270, 46, 1010, 754))
	var visible := []
	for item in bay.get_children():
		if item is Control and item != bay.studio and item.is_visible_in_tree():
			visible.append(item.name)
	check("floor.surface." + tag + ".desk", visible, [])


func _patterns() -> void:
	var tools := FLOOR + "Tools/"
	var search := tools + "Tray/Search"
	var bench = bay.library.bench
	var before: Dictionary = bench.snapshot()
	await text_in(search, "sprit")
	await click(tools + "Tray/Part0")
	var side: Vector2 = bay.studio.global_position + bay.studio.project_mount(bench.selected, "starboard")
	await _mouse(side, true)
	await _mouse(side, false)
	check("floor.pattern.mount", bay.inspector.port, "starboard")
	var strip: Control = app.get_node_or_null(tools + "Pattern")
	check("floor.pattern.available", strip != null and strip.is_visible_in_tree(), true)
	if strip == null:
		return
	await click(tools + "Pattern/Mirror")
	check("floor.pattern.mirror", bay.inspector.symmetry, "mirror")
	check("floor.pattern.mirror.preview", bay.ghosts.size(), 2)
	check("floor.pattern.mirror.clean", bench.snapshot() == before, true)
	var launch: Button = app.get_node(BAR + "Fly")
	check("floor.preview.rollout_help", "installed parts" in launch.tooltip_text, true)
	check("floor.preview.rollout_read", launch.accessibility_description, launch.tooltip_text)
	check("floor.pattern.hint", floor_ui._hint.text, "Preview only")
	await capture("assembly_mirror")
	app.get_node(tools + "Analysis").grab_focus()
	await press(KEY_TAB)
	check("floor.pattern.visit_single", strip.get_node("Single").has_focus(true), true)
	await _reverse_tab()
	check("floor.pattern.back_tools", app.get_node(tools + "Analysis").has_focus(true), true)
	await click(tools + "Pattern/Radial")
	await text_in(tools + "Pattern/Count", "2")
	check("floor.pattern.two", bay.inspector.get_node("Count").text, "2")
	check("floor.pattern.pair", bay.ghosts.size(), 2)
	await press(KEY_F2)
	check("floor.pattern.desk", bay.inspector.symmetry, "radial")
	check("floor.pattern.column", bay.studio.get_global_rect(), Rect2(312, 138, 643, 518))
	check("floor.pattern.inspector", bay.inspector.is_visible_in_tree() and
		not bay.studio.get_global_rect().intersects(bay.inspector.get_global_rect()), true)
	await text_in("Workshop/Inspector/Count", "3")
	await press(KEY_F2)
	_check_surface("radial")
	check("floor.pattern.back", app.get_node(tools + "Pattern/Count").text, "3")
	check("floor.pattern.trio", bay.ghosts.size(), 3)
	await text_in(tools + "Pattern/Count", "0")
	check("floor.pattern.invalid", app.get_node(tools + "Commit").disabled, true)
	check("floor.pattern.description", floor_ui.apply.accessibility_description, "Enter a positive number of copies.")
	check("floor.pattern.explained", floor_ui.reason.is_visible_in_tree() and floor_ui.reason.text == bay.inspector.get_node("Help").text, true)
	check("floor.pattern.rollout_help", "installed parts" in launch.tooltip_text, true)
	var warning: Rect2 = floor_ui.reason.get_global_rect()
	var viewport: Rect2 = bay.studio.get_global_rect()
	check("floor.pattern.warning_in_scene", viewport.encloses(warning), true)
	check("floor.pattern.clear_engine", warning.end.x < viewport.get_center().x - 100, true)
	check("floor.pattern.clear_actions", warning.end.y < strip.global_position.y, true)
	check("floor.pattern.full_text", floor_ui.reason.get_visible_line_count(), floor_ui.reason.get_line_count())
	check("floor.pattern.warning_hint", floor_ui._hint.text, "Preview only")
	await capture("assembly_count")
	await _warning_cards()
	app.get_node(tools + "Tray/Part0").grab_focus()
	await press(KEY_TAB)
	check("floor.pattern.disabled_tab", app.get_node(tools + "Commit").has_focus(), false)
	await text_in(tools + "Pattern/Count", str(bay.inspector.preview_slots + 1))
	app.get_node(tools + "Tray/Part0").grab_focus()
	await press(KEY_TAB)
	check("floor.pattern.large_submit", floor_ui.apply.has_focus(true), true)
	await press(KEY_ENTER)
	check("floor.pattern.large_review", bay.batch.is_visible_in_tree() and bay.batch.get_node("Cancel").has_focus(), true)
	await press(KEY_ESCAPE)
	check("floor.pattern.large_return", app.get_node(tools + "Tray/Part0").has_focus(true), true)
	check("floor.pattern.large_cancel", not bay.batch.visible and floor_ui.apply.visible and bench.snapshot() == before, true)
	await text_in(tools + "Pattern/Count", "2")
	check("floor.pattern.description_clear", floor_ui.apply.accessibility_description, "")
	await click(tools + "Commit")
	check("floor.pattern.committed", bench.linked(bench.selected).size(), 2)
	check("floor.pattern.rollout_reset", launch.tooltip_text, bay.get_node("Fly").tooltip_text)
	check("floor.pattern.hidden", strip.visible, false)
	check("floor.pattern.description_hidden", floor_ui.apply.accessibility_description, "")
	check("floor.pattern.committed_hint", floor_ui._hint.text, "Vertical bay")
	await click(BAR + "Undo")
	check("floor.pattern.undo", bench.snapshot() == before, true)
	check("floor.pattern.search", app.get_node(search).text, "sprit")
	await click(tools + "Tray/Part0")
	bay._surface(bench.selected, Vector3.RIGHT, Vector3.RIGHT)
	await click(tools + "Cancel")
	check("floor.pattern.cancel", bay.inspector.choice.is_empty() and not bay.inspector.pick_surface, true)
	check("floor.pattern.clean", bench.snapshot() == before, true)
	await click(tools + "Tray/Part0")
	strip.get_node("Mirror").grab_focus()
	await press(KEY_ESCAPE)
	check("floor.pattern.cancel_focus", app.get_node(tools + "Tray/Part0").has_focus(true), true)
	check("floor.pattern.cancel_undo", not strip.visible and bench.snapshot() == before, true)
	await _history(KEY_O)
	check("floor.pattern.restored", bay.library.bench.snapshot() == before, true)


func _warning_cards() -> void:
	var tools := FLOOR + "Tools/"
	var rack = app.get_node(tools + "Tray")
	rack.focus_search()
	await press(KEY_BACKSPACE)
	var last: Button = rack.get_node("Part23")
	var card: Control = rack.get_node("Details")
	var warning: Label = floor_ui.reason
	check("floor.warning.last_tile", last.is_visible_in_tree(), true)
	var motion := InputEventMouseMotion.new()
	motion.position = last.get_global_rect().get_center()
	root.push_input(motion, true)
	await process_frame
	check("floor.warning.hover", card.is_visible_in_tree() and warning.is_visible_in_tree()
		and not card.get_global_rect().intersects(warning.get_global_rect()), true)
	await capture("assembly_warning_card")
	# Keep the pointer still while the warning disappears and comes back.
	await text_in(tools + "Pattern/Count", "2")
	check("floor.warning.room", card.is_visible_in_tree() and not warning.visible
		and card.get_rect().end.y == rack.size.y, true)
	await text_in(tools + "Pattern/Count", "0")
	check("floor.warning.return", card.is_visible_in_tree() and warning.is_visible_in_tree()
		and not card.get_global_rect().intersects(warning.get_global_rect()), true)
	motion = InputEventMouseMotion.new()
	motion.position = bay.studio.get_global_rect().get_center()
	root.push_input(motion, true)
	await process_frame
	rack.get_node("Part22").grab_focus()
	await press(KEY_RIGHT)
	check("floor.warning.focus", last.has_focus(true) and card.is_visible_in_tree() and warning.is_visible_in_tree()
		and not card.get_global_rect().intersects(warning.get_global_rect()), true)
	await text_in(tools + "Tray/Search", "sprit")


# A new design opens on a few suitable command parts. The full tray
# remains available, including while a part is being previewed.
func _starters() -> void:
	var tray = floor_ui.tray
	var tools := FLOOR + "Tools/"
	var tiles := tools + "Tray/"
	var first: Button = tray.get_node("Part0")
	await click(BAR + "New")
	var before: Dictionary = bay.library.bench.snapshot()
	check("floor.starts.capsules", tray.get_node("Heading").text, "Capsules")
	check("floor.starts.vertical", _shown_parts(tray, "capsule"), 8)
	check("floor.starts.first", first.part.id, "pod")
	check("floor.starts.browse", _can_browse(tray), true)
	await click(tiles + "Part0")
	check("floor.starts.ghost", bay.inspector.choice, "pod")
	check("floor.starts.wait", _shown_parts(tray, "capsule"), 8)
	check("floor.starts.clean", bay.library.bench.snapshot() == before, true)
	check("floor.starts.hint", floor_ui._hint.text, "Preview only")
	await capture("assembly_capsule")
	await press(KEY_ESCAPE)
	check("floor.starts.cancel", bay.inspector.choice.is_empty() and _can_browse(tray), true)
	check("floor.starts.hint_reset", floor_ui._hint.text, "Choose first part")
	await click(tiles + "Part0")
	await click(tools + "Commit")
	check("floor.starts.installed", bay.library.bench.resolved().parts.size(), 1)
	check("floor.starts.after", _shown_parts(tray), 24)
	check("floor.starts.browse_closed", _can_browse(tray), false)
	check("floor.starts.order", tray.get_node("Part3").part.id, "kite")
	await click(BAR + "Horizontal")
	await click(BAR + "New")
	check("floor.starts.cockpits", tray.get_node("Heading").text, "Cockpits")
	check("floor.starts.horizontal", _shown_parts(tray, "cockpit"), 7)
	check("floor.starts.swift", first.part.id, "swift_cockpit")
	check("floor.starts.show_all", _can_browse(tray), true)
	await capture("assembly_cockpits")
	_rollout("aircraft", true)
	if _can_browse(tray):
		await click(tiles + "BrowseAll")
	check("floor.starts.all", _shown_parts(tray), 24)
	check("floor.starts.available", tray.results.size(), Library.Plan.Catalog.all().size())
	check("floor.starts.unedited", bay.library.bench.selected, 0)
	await text_in(tiles + "Search", "swift")
	await click(tiles + "Part0")
	var filtered: Array = tray.results.duplicate()
	await click(tools + "Commit")
	check("floor.starts.fitted", bay.library.bench.resolved().parts.size(), 1)
	check("floor.starts.aircraft_hint", floor_ui._hint.text, "Aircraft bay")
	check("floor.starts.filter", tray.get_node("Search").text, "swift")
	check("floor.starts.keep", tray.results == filtered, true)
	check("floor.starts.flight", app.session.line.flights.size(), 1)


func _can_browse(tray: Control) -> bool:
	var more: Button = tray.get_node_or_null("BrowseAll")
	return more != null and more.is_visible_in_tree() and not more.disabled


func _shown_parts(tray: Control, shape := "") -> int:
	var shown := 0
	for i in 24:
		var slot = tray.get_node("Part%d" % i)
		if slot.is_visible_in_tree():
			if shape and slot.part.shape != shape:
				return -1
			shown += 1
	return shown


# A placement can be visible without being part of the blueprint. Fly
# while two ghosts are on screen and inspect the actual range vehicle.
func _preview_flight() -> void:
	await _history(KEY_O)
	var bench = bay.library.bench
	var installed: Dictionary = bench.snapshot()
	check("floor.installed.blank_range", app.session.line.flights.is_empty(), true)
	check("floor.installed.size", installed.parts.size(), 7)
	var tools := FLOOR + "Tools/"
	await text_in(tools + "Tray/Search", "sprit")
	await click(tools + "Tray/Part0")
	var side: Vector2 = bay.studio.global_position + bay.studio.project_mount(bench.selected, "starboard")
	await _mouse(side, true)
	await _mouse(side, false)
	await click(tools + "Pattern/Mirror")
	check("floor.installed.pair", bay.ghosts.size(), 2)
	check("floor.installed.hint", floor_ui._hint.text, "Preview only")
	check("floor.installed.ready", app.get_node(BAR + "Fly").disabled, false)
	check("floor.installed.unedited", bench.snapshot() == installed, true)
	await click(BAR + "Fly")
	check("floor.installed.page", app.page, "Range")
	check("floor.installed.single_flight", app.session.line.flights.size(), 1)
	var flight = app.session.line.current()
	check("floor.installed.blueprint", flight != null and flight.blueprint == installed, true)
	check("floor.installed.draft", bench.snapshot() == installed, true)


func _reverse_tab() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _keyboard_start(kind: String, lead: String, slot: int) -> void:
	var prefix := "floor.keys." + kind + "."
	await _history(KEY_N)
	var tray = floor_ui.tray
	var first: Button = tray.get_node("Part0")
	var action: Button = floor_ui.apply
	var plan = bay.library.bench
	check(prefix + "bay", plan.bay, kind)
	check(prefix + "stand", plan.selected, 0)
	await _history(KEY_F)
	await press(KEY_DOWN)
	check(prefix + "focus", first.has_focus(true), true)
	await press(KEY_ENTER)
	check(prefix + "preview", bay.inspector.choice, lead)
	check(prefix + "hint", "Tab" in first.accessibility_description and "Tab" in tray.get_node("Details").text, true)
	# Other slots retain their own browsing order.
	await press(KEY_RIGHT)
	await press(KEY_TAB)
	check(prefix + "unrelated", action.has_focus(), false)
	await _history(KEY_F)
	await press(KEY_DOWN)
	await press(KEY_TAB)
	check(prefix + "forward", action.has_focus(true), true)
	await _reverse_tab()
	check(prefix + "back", first.has_focus(true), true)
	# Tab enters the two placement actions once, then resumes browsing.
	await press(KEY_TAB)
	await press(KEY_TAB)
	check(prefix + "cancel_target", floor_ui.cancel.has_focus(true), true)
	await press(KEY_TAB)
	check(prefix + "continue", tray.get_node("Part1").has_focus(true), true)
	await _reverse_tab()
	check(prefix + "reverse_cancel", floor_ui.cancel.has_focus(true), true)
	await _reverse_tab()
	check(prefix + "reverse_action", action.has_focus(true), true)
	app.get_node(FLOOR + "Tools/Analysis").grab_focus()
	await press(KEY_TAB)
	check(prefix + "past_tools", tray.get_node("Search").has_focus(true), true)
	await _reverse_tab()
	check(prefix + "back_to_tools", app.get_node(FLOOR + "Tools/Analysis").has_focus(true), true)
	await _history(KEY_F)
	await press(KEY_DOWN)
	await press(KEY_TAB)
	await press(KEY_ESCAPE)
	check(prefix + "cancel", first.has_focus(true) and not action.visible and plan.selected == 0, true)
	# On the last suggestion the successor is Browse all, not a hidden model.
	await _history(KEY_F)
	await press(KEY_DOWN)
	await press(KEY_END)
	await press(KEY_ENTER)
	await press(KEY_TAB)
	check(prefix + "last_choice", action.has_focus(true), true)
	await press(KEY_TAB)
	await press(KEY_TAB)
	check(prefix + "last_browse", tray.get_node("BrowseAll").has_focus(true), true)
	await _reverse_tab()
	check(prefix + "last_reverse", floor_ui.cancel.has_focus(true), true)
	await press(KEY_ESCAPE)
	check(prefix + "last_clean", not action.visible and plan.selected == 0, true)
	await _history(KEY_F)
	await press(KEY_DOWN)
	await press(KEY_ENTER)
	await press(KEY_TAB)
	check(prefix + "ready", action.has_focus(true) and plan.selected == 0, true)
	await press(KEY_ENTER)
	check(prefix + "installed", plan.selected != 0 and plan.item(plan.selected).part_id == lead, true)
	check(prefix + "one", plan.resolved().parts.size(), 1)
	check(prefix + "full", tray.get_node("Heading").text, "All parts")
	var tile: Button = tray.get_node("Part%d" % slot)
	check(prefix + "same_part", tile.has_focus(true) and tile.part.id == lead, true)
	check(prefix + "no_ghost", not action.visible and bay.inspector.choice.is_empty(), true)
	# The final starter is outside the first page of the ordinary catalogue.
	await _history(KEY_N)
	await _history(KEY_F)
	await press(KEY_DOWN)
	await press(KEY_END)
	var last: String = root.gui_get_focus_owner().part.id
	await press(KEY_ENTER)
	await press(KEY_TAB)
	await press(KEY_ENTER)
	plan = bay.library.bench
	check(prefix + "last_installed", plan.selected != 0 and plan.item(plan.selected).part_id == last, true)
	check(prefix + "last_fallback", first.has_focus(true) and first.part.id == "pod" and
		tray.get_node("Heading").text == "All parts" and tray.results.find_custom(func(p): return p.id == last) >= 24, true)


# A filed bay restores into the current plan object. The matching first
# parts and filters must still change, in both directions.
func _revisit_bays() -> void:
	var tray = floor_ui.tray
	var query: LineEdit = tray.get_node("Search")
	if bay.library.bench.bay != "vertical":
		await click(BAR + "Vertical")
	await click(BAR + "New")
	var rocket: Dictionary = bay.library.bench.snapshot()
	check("floor.recall.first_capsules", tray.get_node("Heading").text, "Capsules")
	await click(BAR + "Horizontal")
	await click(BAR + "New")
	var plane: Dictionary = bay.library.bench.snapshot()
	check("floor.recall.first_cockpits", tray.get_node("Heading").text, "Cockpits")
	await click(BAR + "Vertical")
	check("floor.recall.rocket", bay.library.bench.snapshot() == rocket, true)
	check("floor.recall.capsules", tray.get_node("Heading").text, "Capsules")
	check("floor.recall.first_pod", tray.get_node("Part0").part.id, "pod")
	check("floor.recall.pods", _shown_parts(tray, "capsule"), 8)
	check("floor.recall.rocket_browse", _can_browse(tray), true)
	await text_in(FLOOR + "Tools/Tray/Search", "drum")
	check("floor.recall.filtered", query.text, "drum")
	await click(BAR + "Horizontal")
	check("floor.recall.aircraft", bay.library.bench.snapshot() == plane, true)
	check("floor.recall.cleared", query.text, "")
	check("floor.recall.cockpits", tray.get_node("Heading").text, "Cockpits")
	check("floor.recall.first_cockpit", tray.get_node("Part0").part.id, "swift_cockpit")
	check("floor.recall.canopies", _shown_parts(tray, "cockpit"), 7)
	check("floor.recall.plane_browse", _can_browse(tray), true)
	await click(BAR + "Vertical")
	check("floor.recall.repeat", _shown_parts(tray, "capsule"), 8)
	check("floor.recall.draft", bay.library.bench.snapshot() == rocket, true)


func _sheet_keys() -> void:
	var before: Dictionary = app.session.snapshot()
	for id in ["Files", "Site"]:
		var tag := "floor.return." + str(id)
		var opener: Button = app.get_node(BAR + id)
		opener.grab_focus()
		await press(KEY_ENTER)
		var child := root.gui_get_focus_owner()
		check(tag + ".inside", bay.popup.is_visible_in_tree() and child != null and bay.popup.is_ancestor_of(child), true)
		await press(KEY_F2)
		check(tag + ".locked", floor_ui.visible and bay.popup.is_visible_in_tree() and child == root.gui_get_focus_owner(), true)
		await press(KEY_F1)
		check(tag + ".centre", app.page, "Centre")
		await press(KEY_F1)
		check(tag + ".back", app.page == "Workshop" and bay.popup.is_visible_in_tree() and child == root.gui_get_focus_owner(), true)
		await press(KEY_TAB)
		var next := root.gui_get_focus_owner()
		check(tag + ".cycle", next != null and next != child and bay.popup.is_ancestor_of(next), true)
		await press(KEY_ESCAPE)
		check(tag + ".dismiss", not bay.popup.visible and opener.has_focus(), true)
		check(tag + ".same", app.session.snapshot() == before, true)


# Pointer Save remains available while the sheet owns keyboard input.
# A second write would rotate the first valid record into a backup.
func _save_in_library() -> void:
	var previous: String = app.slot
	app.slot = previous + "-library"
	var path: String = app.slot + ".workshop"
	var before: Dictionary = app.session.snapshot()
	var files: Button = app.get_node(BAR + "Files")
	var save: Button = app.get_node(BAR + "Save")
	files.grab_focus()
	await press(KEY_ENTER)
	var close: Button = bay.popup.get_node("Close")
	check("floor.save_modal.start", bay.popup.is_visible_in_tree() and close.has_focus(), true)
	check("floor.save_modal.pointer", save.get_mouse_filter_with_override(), Control.MOUSE_FILTER_STOP)
	check("floor.save_modal.cycle", save.get_focus_mode_with_override(), Control.FOCUS_NONE)
	await click(BAR + "Save")
	check("floor.save_modal.written", FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"), true)
	check("floor.save_modal.owner", bay.popup.visible and close.has_focus(), true)
	await press(KEY_ENTER)
	check("floor.save_modal.return", not bay.popup.visible and files.has_focus(), true)
	check("floor.save_modal.once", FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"), true)
	check("floor.save_modal.restored", save.get_focus_mode_with_override(), Control.FOCUS_ALL)
	check("floor.save_modal.same", app.session.snapshot() == before, true)
	app.slot = previous
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)

# Preserve a named empty draft without leaving the compact floor. The
# earlier flights and existing filed designs belong to the same workshop.
func _empty_file() -> void:
	var flight_before: Dictionary = app.session.line.snapshot()
	await click(BAR + "New")
	await text_in(BAR + "Title", "Empty template")
	await press(KEY_ENTER)
	var library = bay.library
	var before: Dictionary = library.bench.snapshot()
	var filed: int = library.next
	var n: int = library.files.size()
	check("floor.empty_file.blank", before.name == "Empty template" and before.parts.is_empty()
		and library.current == 0 and app.get_node(BAR + "Fly").disabled, true)
	await click(BAR + "Files")
	var copy: Button = bay.popup.get_node("Duplicate")
	check("floor.empty_file.copy", copy.is_visible_in_tree() and not copy.disabled
		and copy.text == "Save a new copy", true)
	await click("Workshop/Overlay/Duplicate")
	check("floor.empty_file.filed", library.current == filed and library.files.size() == n + 1
		and library.files.get(filed, {}) == before and not bay.popup.visible, true)
	await click(BAR + "Save")
	var saved: Dictionary = app.session.snapshot()
	await click(BAR + "New")
	check("floor.empty_file.new", library.current == 0 and library.files.get(filed, {}) == before, true)
	await click(BAR + "Files")
	var row: Button
	while true:
		for node in bay.popup.get_children():
			if node is Button and node.accessibility_name.begins_with("Open Empty template, %02d" % filed):
				row = node
				break
		var next: Button = bay.popup.get_node_or_null("NextPage")
		if row or not next or next.disabled:
			break
		await click("Workshop/Overlay/NextPage")
	check("floor.empty_file.listed", row != null and row.is_visible_in_tree() and "0 parts" in row.accessibility_name, true)
	if row:
		await click("Workshop/Overlay/" + str(row.name))
	check("floor.empty_file.recalled", library.current == filed and library.bench.snapshot() == before
		and floor_ui.visible and app.get_node(BAR + "Fly").disabled, true)
	check("floor.empty_file.live", app.session.line.snapshot() == flight_before, true)
	await _history(KEY_O)
	check("floor.empty_file.restored", app.session.snapshot() == saved and app.session.line.snapshot() == flight_before, true)
