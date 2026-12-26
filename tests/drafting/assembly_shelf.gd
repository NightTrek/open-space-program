extends "res://tests/program.gd"
## Real selection, pointer and keyboard events on the assembly shelf.
const Library = preload("res://core/drafting/library.gd")
const UI = preload("res://client/program/palette.gd")
const BUSES := 257
const VIEW := "res://client/drafting/assembly_shelf.gd"
var book := Library.new()
var requested := []
var changes := 0
var aircraft := 0
var booster := 0
var design := {}
var duplicates := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "ASSEMBLY_UI." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	var available: bool = ResourceLoader.exists(VIEW) and load(VIEW).can_instantiate()
	check("entry", available, true)
	if available:
		_seed()
		app = load(VIEW).new()
		app.position = Vector2(0, 76)
		app.placement_requested.connect(func(id): requested.append(id))
		app.changed.connect(func(): changes += 1)
		root.add_child(app)
		await process_frame
		app.present(book)
		await process_frame
		check("size", app.size, Vector2(1280, 720))
		check("selection", app.selected_id, 0)
		check("selection_name", app.get_node("Name").text, "Cask")
		check("can_save", not app.get_node("Capture").disabled, true)
		await _capture_branch()
		await _choose()
		await _navigation()
		await _remove()
		await _stale()
		await _names()
		await _empty()
		app.queue_free()
		await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _seed() -> void:
	check("library.aircraft", book.example("swift"), true)
	aircraft = book.capture_assembly("Coastal survey", 1)
	check("library.full", book.assembly(aircraft).count, book.bench.resolved().parts.size())
	check("library.rocket", book.example("spire"), true)
	var captured := 0
	for i in BUSES:
		if book.capture_assembly("Station bus %03d" % (i+1), 3):
			captured += 1
	check("library.stations", captured, BUSES)
	duplicates.append(book.capture_assembly("Transfer pair", 6))
	duplicates.append(book.capture_assembly("Transfer pair", 3))
	book.capture_assembly("Vehicle recovery", 2)
	book.capture_assembly("Upper stage", 3)
	book.capture_assembly("Launch stack", 1)
	book.capture_assembly("Propulsion package", 7)
	book.capture_assembly("Heavy booster", 6)
	design = book.bench.snapshot()


func _key(code: Key, ctrl := false, shift := false, unicode := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		event.unicode = unicode
		root.push_input(event, true)


func _enter(node: String, text: String) -> void:
	var field: LineEdit = app.get_node(node)
	field.grab_focus()
	field.select_all()
	for ch in text:
		_key(ch.to_upper().unicode_at(0), false, false, ch.unicode_at(0))
	await process_frame
	await process_frame


func _screen(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image().get_region(Rect2i(app.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png."+tag, image.save_png("res://reports/assembly_"+tag+".png"), OK)
	var colors := {}
	for x in range(350, 918, 3):
		for y in range(128, 528, 3):
			colors[image.get_pixel(x,y).to_rgba32()] = true
	check("colour."+tag, colors.size() > 200, true)
	match tag:
		"branch", "aircraft":
			# Check the hardware itself, independent of the detailed background.
			var root_id: int = app.members.rows[0].id
			var sample := Vector2i(app.preview.position + app.preview.project(root_id))
			var foreground := image.get_pixelv(sample)
			app.preview.rig.visible = false
			app.preview._scene.render_target_update_mode = SubViewport.UPDATE_ONCE
			await process_frame
			await RenderingServer.frame_post_draw
			var scene := root.get_texture().get_image().get_region(Rect2i(app.get_global_rect()))
			check("hardware."+tag, scene.get_pixelv(sample) != foreground, true)
			app.preview.rig.visible = true
			app.preview._scene.render_target_update_mode = SubViewport.UPDATE_ONCE
		"port":
			var socket := Vector2i(app.preview.position + app.preview.socket_pixel())
			var tint := UI.SEA if app.preview.socket.kind == "radial" else UI.SUN
			check("marker", image.get_pixelv(socket).to_rgba32(), tint.to_rgba32())
		"review":
			var confirm: Button = app.get_node("Confirm")
			var fill := Vector2i(confirm.position + Vector2(17, confirm.size.y/2.0))
			check("confirm", image.get_pixelv(fill).to_rgba32(), UI.RED.to_rgba32())


func _capture_branch() -> void:
	check("branch.first_focus", app.get_node("Name").has_focus(), true)
	check("branch.size", app.get_node("Size").text, "2")
	check("branch.quantity", app.get_node("Open").text, str(book.assembly_preview().ports.size()))
	check("branch.model", app.preview.rig.actors.size(), 2)
	check("branch.member", app.preview.selected, 6)
	check("branch.ids", app.preview.rig.items.has(6) and app.preview.rig.items.has(7), true)
	check("branch.paged", app.collection.buttons.size() < book.assemblies().size(), true)
	var archive := book.assemblies()
	await _enter("Name", "orbital lift pair")
	check("branch.draft", book.assemblies() == archive, true)
	await _screen("branch")
	await press(KEY_ENTER)
	booster = app.selected_id
	check("branch.saved", booster > 0, true)
	check("branch.caption", book.assembly(booster).get("name"), "orbital lift pair")
	check("branch.changed", changes, 1)
	check("branch.focus", app.get_node("Place").has_focus(), true)
	check("branch.host", app.get_node("Host").text.contains("Cask"), true)
	check("branch.mate", app.get_node("Mate").text.contains("Top"), true)
	check("branch.detached", book.bench.snapshot() == design, true)


func _choose() -> void:
	await click("Members/Row1")
	check("member.engine", app.preview.selected, 7)
	check("member.detail", app.get_node("Detail").text, "Engines   ·   1.20 t")
	await click("Focus")
	check("member.focused", app.preview._focus, 7)
	await click("Fit")
	check("member.fit", app.preview._focus, 0)
	await click("Ports")
	var socket: Dictionary = app.preview.socket
	check("ports.count", app.members.rows.size(), book.assembly(booster).ports.size())
	check("ports.open", socket in book.assembly(booster).ports, true)
	check("ports.marker", Rect2(Vector2.ZERO, app.preview.size).has_point(app.preview.socket_pixel()), true)
	await click("Explode")
	check("ports.spread", app.preview.options.exploded > 0.0, true)
	var actor: MeshInstance3D = app.preview.rig.actors[socket.member]
	var mount := Library.Plan.Joints.socket(socket.part_id, socket.id)
	var projected: Vector2 = app.preview.camera.unproject_position(actor.to_global(mount.position))
	check("ports.projected", app.preview.socket_pixel().is_equal_approx(projected), true)
	await _screen("port")
	await click("Explode")
	await click("Parts")
	check("ports.cleared", app.preview.socket.is_empty(), true)
	var selected: Vector2 = app.preview.project(7)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = app.preview.global_position+selected
		event.pressed = down
		root.push_input(event, true)
	check("member.click", app.preview.selected, 7)
	check("member.unchanged", book.bench.snapshot() == design, true)
	await click("Place")
	check("place.request", requested, [booster])
	check("place.close", app.visible, false)
	check("place.no_attach", book.bench.snapshot() == design, true)


func _navigation() -> void:
	app.present(book, booster)
	check("find.resume", app.selected_id, booster)
	_key(KEY_F, true)
	check("find.shortcut", app.get_node("Search").has_focus(), true)
	await _enter("Search", "STATion bus")
	check("find.match", app.collection.rows.size(), BUSES)
	var page: int = app.collection.buttons.size()
	var rows: Array = app.collection.get_children().filter(func(node): return node.name.begins_with("Row"))
	check("find.pooled", rows.size(), page)
	check("find.first", app.collection.index, 0)
	await press(KEY_PAGEDOWN)
	check("find.page", app.collection.first, app.collection.buttons.size())
	check("find.active", app.get_node("Search").has_focus(), true)
	await press(KEY_ENTER)
	check("find.focus", app.collection.current().has_focus(), true)
	await press(KEY_END)
	check("find.last", app.collection.index, BUSES-1)
	check("find.visible", app.collection.current().is_visible_in_tree(), true)
	await press(KEY_UP)
	check("find.up", app.collection.index, BUSES-2)
	var prior: int = app.collection.first
	await click("Collection/Previous")
	check("find.previous", app.collection.first, prior - page)
	await press(KEY_HOME)
	check("find.home", app.collection.index, 0)
	for down in [true, false]:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.position = app.collection.current().get_global_rect().get_center()
		wheel.pressed = down
		root.push_input(wheel, true)
	check("find.wheel", app.collection.first, page)
	await _enter("Search", "missing")
	check("find.empty", app.collection.rows.is_empty(), true)
	check("find.no_preview", not app.preview.visible and not app.get_node("Place").visible, true)
	check("find.no_delete", not app.get_node("Remove").visible, true)
	await _enter("Search", "aircraft")
	check("find.bay", app.selected_id, aircraft)
	check("find.actors", app.preview.rig.actors.size(), book.assembly(aircraft).count)
	await click("Members/Next")
	check("find.members", app.members.first, app.members.buttons.size())
	await _screen("aircraft")
	await _enter("Search", "transfer")
	check("find.duplicate", app.collection.rows.size(), 2)
	await click("Collection/Row1")
	check("find.identity", app.selected_id, duplicates[0])
	check("find.material", app.preview.selected, 6)
	await click("Branch")
	check("find.again", app.get_node("Name").has_focus() and app.selected_id == 0, true)
	check("find.cleared", app.get_node("Search").text, "")
	await press(KEY_ESCAPE)
	check("find.close", app.visible, false)


func _remove() -> void:
	app.present(book, duplicates[0])
	var before := book.assemblies()
	await click("Remove")
	check("review.focus", app.get_node("Cancel").has_focus(), true)
	check("review.identity", app.get_node("ReviewName").text.contains("#%d" % duplicates[0]), true)
	check("review.unchanged", book.assemblies() == before, true)
	await press(KEY_TAB)
	check("review.next", app.get_node("Confirm").has_focus(), true)
	await press(KEY_TAB)
	check("review.wrap", app.get_node("Cancel").has_focus(), true)
	await _screen("review")
	await click("Back")
	check("review.blocked", app.visible and app.get_node("Shade").visible, true)
	await press(KEY_ESCAPE)
	check("review.dismiss", app.visible and not app.get_node("Shade").visible, true)
	check("review.focus_back", app.get_node("Remove").has_focus(), true)
	await click("Remove")
	await click("Cancel")
	check("review.keep", book.assemblies() == before and changes == 1, true)
	await click("Remove")
	await click("Confirm")
	check("review.removed", book.assembly(duplicates[0]).is_empty(), true)
	check("review.other", not book.assembly(duplicates[1]).is_empty(), true)
	check("review.signal", changes, 2)
	check("review.design", book.bench.snapshot() == design, true)
	app.present(book, booster)
	await click("Remove")
	book.remove_assembly(booster)
	await click("Confirm")
	check("stale.safe", requested == [booster] and changes == 2, true)
	check("stale.issue", app.get_node("Status").text.contains("changed"), true)


func _stale() -> void:
	app.present(book)
	await _enter("Name", "new booster")
	var before := book.assemblies()
	check("stale.select", book.bench.select(1), true)
	await click("Capture")
	check("stale.save", book.assemblies() == before and changes == 2, true)
	check("stale.review", app.get_node("Status").text.contains("selection changed"), true)
	check("stale.fresh", app.get_node("Name").text, book.assembly_preview().name)
	app.present(book, aircraft)
	book.bench.select(6)
	await click("Place")
	check("stale.host", requested == [booster] and app.visible, true)
	check("stale.host_review", app.get_node("Status").text.contains("host changed"), true)
	check("stale.host_entry", app.selected_id, aircraft)
	app.present(book, duplicates[1])
	book.remove_assembly(duplicates[1])
	await click("Place")
	check("stale.place", requested == [booster] and app.visible, true)
	check("stale.place_issue", app.get_node("Status").text.contains("collection changed"), true)


func _names() -> void:
	var title := "Long orbital platform • Δ ".repeat(12) + "radio"
	var id := book.capture_assembly(title)
	app.present(book, id)
	check("names.full", app.get_node("AssemblyTitle").text, title)
	check("names.hover", app.get_node("AssemblyTitle").mouse_filter, Control.MOUSE_FILTER_PASS)
	check("names.bounds", app.get_node("AssemblyTitle").get_rect().end.x <= app.get_node("Bay").position.x, true)
	check("names.tooltip", app.collection.current().tooltip_text.contains(title), true)
	await _enter("Search", "radio cask")
	check("names.multi", app.collection.rows.size(), 1)
	check("names.identity", app.selected_id, id)
	await click("Remove")
	check("names.review", app.get_node("ReviewName").tooltip_text.contains(title), true)
	_key(KEY_TAB, false, true)
	check("names.reverse", app.get_node("Confirm").has_focus(), true)
	await click("Cancel")
	await click("Branch")
	check("names.capture", app.get_node("Name").has_focus(), true)
	app.get_node("Name").clear()
	await click("Capture")
	check("names.blank", book.assembly(app.selected_id).name, book.assembly_preview().name)
	check("names.signal", changes, 3)


func _empty() -> void:
	var fresh := Library.new()
	fresh.bench.new_design("vertical", "Blank")
	app.present(fresh)
	check("empty.rows", app.collection.rows, [])
	check("empty.save", not app.get_node("Capture").visible, true)
	check("empty.cannot_place", not app.get_node("Place").visible, true)
	check("empty.search", app.get_node("Search").has_focus(), true)
	await click("Back")
	check("empty.exit", app.visible, false)
	book.bench.new_design("vertical", "New design")
	app.present(book, aircraft)
	check("empty.host", app.get_node("Host").text.contains("Empty"), true)
	check("empty.root", app.get_node("Mate").text.contains("root"), true)
	await click("Place")
	check("empty.request", requested, [booster, aircraft])
	check("empty.intact", book.bench.selected, 0)
