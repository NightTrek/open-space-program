extends "res://tests/mount_input.gd"
## Exercise the same scene, buttons, focus and filtered catalog as a player.


func _clear_area(tag: String) -> void:
	var scene: Rect2 = app.studio.get_rect()
	var clear := Rect2(Vector2.ZERO, app.size).encloses(scene)
	for node in app.get_children():
		if node is Control and node.visible and node != app.studio and not node is Panel:
			clear = clear and not scene.intersects(node.get_rect())
	check(tag + ".clear", clear, true)
	check(tag + ".room", scene.size.y > 475 and scene.size.x >= 595, true)
	var compact: bool = app.inspector.size.y <= 144
	check(tag + ".docked", scene.end.x == (app.size.x if compact else app.inspector.position.x), true)


func _quiet(button: Button) -> bool:
	var face := button.get_theme_stylebox("normal") as StyleBoxFlat
	var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
	var ring := button.get_theme_stylebox("focus") as StyleBoxFlat
	return face.shadow_size == 0 and face.border_width_top == 0 and face.bg_color != hover.bg_color \
		and ring.border_width_left >= 2


func _cancel_hint() -> bool:
	var hint := app.get_node_or_null("Browse/CancelHint") as Label
	return hint != null and hint.is_visible_in_tree() and hint.text.contains("Esc") and \
		hint.text.contains("Cancel") and _fits(hint) and not hint.get_rect().intersects(app.shelf._name.get_rect())


func _fits(label: Label) -> bool:
	var font := label.get_theme_font("font")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x <= label.size.x


func run() -> void:
	app = Builder.new()
	app.rollout.connect(func(blueprint): line.launch(blueprint))
	root.add_child(app)
	await process_frame
	app.present(store)
	await process_frame
	var before: Dictionary = store.snapshot()
	var rollout: Color = app.get_node("Fly").get_theme_stylebox("normal").bg_color
	_clear_area("initial")
	check("layout.part_actions", not app.get_node("Browse/Details").visible and
		not app.get_node("Browse/Pin").visible and app.get_node("Browse/Sets").visible, true)
	check("layout.secondary", ["Vertical", "Horizontal", "Frame", "Focus", "Axes", "Mounts", "Spread",
		"Undo", "Redo", "Resume"].all(func(id): return _quiet(app.get_node(id))), true)
	check("layout.rows", app.shelf._rows.all(func(row): return _quiet(row)), true)
	check("layout.row_access", app.shelf._rows.all(func(row): return row.accessibility_name.contains(row.part.name)), true)
	await capture("layout_hangar")
	app.get_node("Frame").grab_focus()
	await press(KEY_ENTER)
	await click("Axes")
	check("layout.axes_off", app.studio.options.axes, false)
	await click("Axes")
	check("layout.axes_on", app.studio.options.axes, true)
	await click("Analysis")
	check("layout.estimates", app.popup.visible and app.popup.mode == "Analysis", true)
	await press(KEY_ESCAPE)
	check("layout.analysis_focus", root.gui_get_focus_owner() == app.get_node("Analysis"), true)
	await click("Browse/Sets")
	await press(KEY_ESCAPE)
	check("layout.sets_focus", root.gui_get_focus_owner() == app.get_node("Browse/Sets"), true)
	check("layout.unchanged", store.snapshot() == before, true)
	await text_in("Browse/Search", "sprit")
	var row: Button = app.get_node("Browse/Part0")
	row.grab_focus()
	await press(KEY_ENTER)
	check("layout.choose", app.shelf.picked, "sprit")
	check("layout.cancel_hint", _cancel_hint(), true)
	check("layout.rollout_secondary", app.get_node("Fly").get_theme_stylebox("normal").bg_color != rollout, true)
	await click("Inspector/Adjust")
	check("layout.editing", _cancel_hint(), false)
	await click("Inspector/Attach")
	check("layout.reattach", _cancel_hint(), true)
	check("layout.inspect", app.get_node("Browse/Details").is_visible_in_tree() and
		app.get_node("Browse/Pin").is_visible_in_tree(), true)
	_clear_area("placement")
	await capture("layout_selection")
	await click("Browse/Details")
	check("layout.specs", app.popup.visible and app.popup.mode == "Details", true)
	await click("Overlay/Close")
	check("layout.specs_focus", root.gui_get_focus_owner() == app.get_node("Browse/Details"), true)
	# Escape dismisses the ordinary placement preview, leaving the search
	# and the selected host intact. Pick a socket through the resized camera.
	app.get_node("Inspector/Attach").grab_focus()
	await press(KEY_ESCAPE)
	check("layout.cancel", app.inspector.choice.is_empty() and app.shelf.picked.is_empty()
		and app.ghosts.is_empty() and not row.chosen, true)
	check("layout.focus", root.gui_get_focus_owner() == row, true)
	check("layout.search", app.get_node("Browse/Search").text, "sprit")
	check("layout.dismissed", not _cancel_hint() and app.get_node("Fly").get_theme_stylebox("normal").bg_color == rollout, true)
	_clear_area("cancelled")
	var target: Vector2 = app.studio.project_mount(store.bench.selected, "starboard")
	check("layout.project", Rect2(Vector2.ZERO, app.studio.size).has_point(target), true)
	await _click_scene(target)
	check("layout.pick", app.inspector.port, "starboard")
	await _cancel_surface(false)
	await _cancel_surface(true)
	check("layout.preserve", store.snapshot() == before, true)
	await _cancel_mirror()
	await _cancel_branches()
	await _browse_again()
	await _matching_parts()
	await click("Horizontal")
	check("layout.aircraft", store.bench.bay, "horizontal")
	_clear_area("aircraft")
	await click("Fly")
	check("layout.launch", line.flights.size(), 1)
	await _empty_bay()
	await _library_notices()
	print("DONE ", count)
	quit(1 if failed else 0)


func _click_scene(target: Vector2) -> void:
	for down in [true, false]:
		await _mouse(app.studio.global_position + target, down)


func _cancel_surface(hit: bool) -> void:
	var tag := "surface_hit" if hit else "surface_start"
	await click("Browse/Part0")
	await click("Inspector/Surface")
	if hit:
		await _click_scene(app.studio.project(store.bench.selected))
	check(tag + ".requested", app.inspector.port == "surface" and app.inspector.pick_surface, true)
	check(tag + ".normal", app.inspector.normal != Vector3.ZERO, hit)
	await press(KEY_ESCAPE)
	check(tag + ".cancel", not app.inspector.pick_surface and app.inspector.port != "surface"
		and app.inspector.normal == Vector3.ZERO and app.inspector.point == Vector3.ZERO, true)
	await click("Browse/Part0")
	check(tag + ".next", not app.inspector.choice.is_empty() and app.inspector.port != "surface"
		and not app.inspector.pick_surface, true)
	await press(KEY_ESCAPE)


func _cancel_mirror() -> void:
	var original: Dictionary = store.bench.snapshot()
	var count: int = store.bench.resolved().parts.size()
	await click("Browse/Part0")
	await click("Inspector/Side")
	await click("Inspector/Mirror")
	check("mirror.pair", app.ghosts.size(), 2)
	await press(KEY_ESCAPE)
	check("mirror.reset", app.inspector.symmetry, "single")
	var socket: Vector2 = app.studio.project_mount(store.bench.selected, "starboard")
	await _drag("Browse/Part0", app.studio.global_position + socket, "mirror")
	check("mirror.one", store.bench.resolved().parts.size(), count + 1)
	await click("Undo")
	check("mirror.undo", store.bench.snapshot() == original, true)


func _cancel_branches() -> void:
	var original: Dictionary = store.bench.snapshot()
	var row: Button = app.get_node("Browse/Part0")
	var host: Button = app.get_node("Inspector/Installed")
	await text_in("Browse/Search", "drum")
	for action in ["Copy", "Move"]:
		await click("Browse/Part0")
		check(action + ".drum", row.chosen and app.shelf.picked == "drum", true)
		await click("Inspector/Adjust")
		await click("Inspector/" + action)
		check(action + ".branch", not app.inspector.candidate.is_empty() and _cancel_hint(), true)
		check(action + ".catalog", not row.chosen and app.shelf.picked.is_empty()
			and not app.get_node("Browse/Details").visible and not app.get_node("Browse/Pin").visible, true)
		host.grab_focus()
		await press(KEY_ESCAPE)
		check(action + ".dismiss", app.inspector.candidate.is_empty() and app.ghosts.is_empty()
			and not _cancel_hint() and host.has_focus(), true)
		check(action + ".unchanged", store.bench.snapshot() == original and app.get_node("Browse/Search").text == "drum", true)


func _browse_again() -> void:
	await text_in("Browse/Search", "xxx")
	var clear: Button = app.get_node("Browse/ClearFilters")
	check("browse.empty", app.shelf.results.is_empty() and clear.is_visible_in_tree(), true)
	clear.grab_focus()
	await press(KEY_ENTER)
	check("browse.restored", not clear.visible and not app.shelf.results.is_empty(), true)
	check("browse.focus", app.get_node("Browse/Part0").has_focus(), true)
	await press(KEY_ENTER)
	check("browse.choose", app.shelf.picked, app.shelf.results[0].id)
	await press(KEY_ESCAPE)


func _matching_parts() -> void:
	await text_in("Browse/Search", "drum")
	await click("Browse/Part0")
	await click("Inspector/Surface")
	await click("Inspector/Radial")
	await click("Browse/Details")
	await click("Overlay/Matching")
	check("matching.filter", app.inspector.choice.is_empty() and not app.shelf.results.is_empty(), true)
	check("matching.reset", not app.studio.options.surface and app.inspector.port != "surface"
		and app.inspector.symmetry == "single", true)
	check("matching.focus", root.gui_get_focus_owner() == app.get_node("Browse/Search"), true)


func _empty_bay() -> void:
	store.blank("vertical")
	app.shelf.reset_filters()
	app.present(store)
	await process_frame
	var heading := app.get_node_or_null("Browse/PartsHeading") as Label
	check("blank.prompt", heading != null and heading.text.contains("first part") and _fits(heading)
		and not app.inspector.visible and app._status.text.is_empty(), true)
	check("blank.estimates", app._metrics.all(func(metric): return not metric.visible), true)
	check("blank.launch", app.get_node("Fly").disabled, true)
	await capture("layout_empty")
	await text_in("Browse/Search", "pod")
	await click("Browse/Part0")
	check("blank.proposal", _cancel_hint() and app.inspector.visible and app.get_node("Inspector/Commit").visible, true)
	await press(KEY_ESCAPE)
	check("blank.cancel", not app.inspector.visible and not _cancel_hint() and root.gui_get_focus_owner() == app.get_node("Browse/Part0"), true)
	await press(KEY_ENTER)
	await click("Inspector/Commit")
	check("blank.placed", store.bench.selected != 0 and app.inspector.visible and not _cancel_hint()
		and heading != null and heading.text == "Parts" and app._metrics.all(func(metric): return metric.visible), true)
	await click("Undo")
	check("blank.undo", not app.inspector.visible and app.get_node("Fly").disabled
		and app._metrics.all(func(metric): return not metric.visible), true)
	await click("Redo")
	await click("Inspector/Adjust")
	app.get_node("Inspector/Remove").grab_focus()
	await press(KEY_ENTER)
	check("blank.remove", store.bench.selected == 0 and not app.inspector.visible, true)
	check("blank.remove_focus", app.get_node("Browse/Search").has_focus(), true)
	# A catalog preview survives removing its host. The inspector remains
	# visible, but its focused Remove button no longer does.
	await click("Undo")
	await text_in("Browse/Search", "drum")
	await click("Browse/Part0")
	await click("Inspector/Adjust")
	await click("Inspector/Remove")
	check("blank.pending", not store.bench.selected and app.inspector.visible and
		app.inspector.choice == "drum" and _cancel_hint(), true)
	check("blank.pending_focus", app.get_node("Browse/Search").has_focus(), true)
	# Escape first ends text entry. The first-part layout can omit the
	# Attach tab, so exercise cancellation from the keyboard throughout.
	await press(KEY_ESCAPE)
	check("blank.leave_search", not app.get_node("Browse/Search").is_editing()
		and app.inspector.visible and _cancel_hint() and app.get_node("Browse/Search").text == "drum", true)
	await press(KEY_ESCAPE)
	check("blank.pending_cancel", not app.inspector.visible and app.get_node("Browse/Part0").has_focus(), true)
	await click("SaveDesign")
	check("blank.save", app._status.visible and app._status.text.contains("top bar"), true)
	var id: int = store.current
	var designs: int = store.files.size()
	await click("SaveDesign")
	check("blank.resave", store.current == id and store.files.size() == designs and
		not app._status.text.contains("added") and _fits(app._status), true)


func _notice(tag: String, result: String, messages: Array[String]) -> void:
	var footer: Label = app._status
	check(tag + ".footer", footer.text, result + ". The top bar saves the workshop to disk.")
	check(tag + ".detail", footer.is_visible_in_tree() and footer.tooltip_text == footer.text
		and _fits(footer) and footer.get_theme_color("font_color") == Builder.UI.SUB, true)
	check(tag + ".toast", messages, [result])
	messages.clear()


func _library_notices() -> void:
	var messages: Array[String] = []
	app.message.connect(func(copy: String): messages.append(copy))
	var book := Library.new()
	app.present(book)
	var original := book.bench.snapshot()
	await click("SaveDesign")
	check("design.filed", book.current == 1 and book.files.get(1) == original and book.bench.snapshot() == original, true)
	_notice("design", "Design 01 in Library", messages)
	await text_in("Title", "Caldera")
	app.get_node("SaveDesign").grab_focus()
	await press(KEY_ENTER)
	var renamed := book.bench.snapshot()
	check("update.same_entry", renamed.name == "Caldera" and book.current == 1
		and book.files.size() == 1 and book.files.get(1) == renamed, true)
	_notice("update", "Design 01 in Library", messages)

	await click("Files")
	await click("Overlay/Assemblies")
	await click("Assemblies/Capture")
	await click("Assemblies/Back")
	check("capture.collection", book.assembly_index().size() == 1 and book.bench.snapshot() == renamed, true)
	_notice("capture", "Assembly collection updated", messages)
	await click("Files")
	await click("Overlay/Assemblies")
	await click("Assemblies/Collection/Row0")
	await click("Assemblies/Remove")
	await click("Assemblies/Confirm")
	await click("Assemblies/Back")
	check("remove.collection", book.assembly_index().is_empty() and book.bench.snapshot() == renamed, true)
	_notice("remove", "Assembly collection updated", messages)

	# Check the widest design number and a real filing refusal on the next design.
	var last := Library.new()
	last.next = Library.Plan.Placement.LAST_ID - 1
	app.present(last)
	await click("SaveDesign")
	_notice("large_id", "Design 9223372036854775806 in Library", messages)
	last.blank("vertical")
	app.present(last)
	var before := last.snapshot()
	await click("SaveDesign")
	check("refusal.unchanged", last.snapshot() == before and not last.reason.is_empty(), true)
	check("refusal.warning", app._status.text == last.reason and app._status.tooltip_text == last.reason
		and app._status.get_theme_color("font_color") == Builder.UI.SUN and messages == [last.reason], true)
