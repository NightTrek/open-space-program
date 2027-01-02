extends Control
## The full-size player view and the detailed desk share the same Studio,
## inspector, history, shelf and flight session. Embedded desks keep their
## existing geometry and controls.
const PartTile = preload("res://client/sandbox/parts_tray/tile.gd")
const Pattern = preload("res://client/sandbox/assembly_floor/pattern.gd")
const Keycap = preload("res://client/sandbox/assembly_floor/key.gd")
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const WORK_SURFACE := Rect2(270, 46, 1010, 754)

var host
var bay
var toolbar: Control
var deck: Control
var title: LineEdit
var tray
var stages
var back: Button
var apply: Button
var cancel: Button
var note: Label
var _hint: Label
var _expanded := false
var _previous: Control
var _return_to: Control
var _design
var _design_bay := ""
var _edge: ColorRect
var _foot: ColorRect
var reason: Label
var pattern: Pattern


func _ready() -> void:
	host = get_parent()
	# Only the standalone scene mounts the floor, once the workshop is ready.
	hide()
	process_mode = PROCESS_MODE_DISABLED


func _mount() -> void:
	if get_tree().current_scene != host:
		return
	process_mode = PROCESS_MODE_INHERIT
	bay = host.panels.Workshop
	_toolbar()
	_controls()
	_catalogue()
	# Use the existing Assembly tab's footprint on the detailed desk.
	back = UI.button(host.nav, "Floor", host.nav.get_node("Workshop").get_rect(),
		"Floor   F2", _toggle, true, 15)
	back.accessibility_name = "Return to the assembly floor"
	back.tooltip_text = "Return to the assembly floor   F2"
	back.hide()
	bay.inspector.preview_changed.connect(_sync)
	bay.visibility_changed.connect(_layout)
	bay.popup.visibility_changed.connect(_modal)
	bay.popup.action.connect(_after_action)
	bay.child_entered_tree.connect(_watch_sheet)
	bay.batch.visibility_changed.connect(_modal)
	_layout()


func _key(parent: Control, id: String, rect: Rect2, label: String, tip: String,
		action: Callable, tint := Keycap.STEEL, caption := "") -> Button:
	var button := Keycap.new()
	button.setup(id, rect, label, tip, tint, caption)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _toolbar() -> void:
	toolbar = Control.new()
	toolbar.name = "Toolbar"
	toolbar.size = Vector2(1280, 46)
	add_child(toolbar)
	var cool := Color("304e5c")
	for row in [["Vertical", 7, "Vertical bay", "vertical"], ["Horizontal", 53, "Aircraft bay", "horizontal"]]:
		var item := _key(toolbar, row[0], Rect2(row[1], 4, 44, 38), row[2], row[2],
			_bay.bind(row[3]), cool)
		item.toggle_mode = true
	_hint = UI.text(toolbar, Rect2(108, 3, 166, 40), "", 16, Color.WHITE)
	_key(toolbar, "Undo", Rect2(281, 4, 42, 38), "Undo", "Undo   Ctrl + Z", bay.history.bind(false))
	_key(toolbar, "Redo", Rect2(325, 4, 42, 38), "Redo", "Redo   Ctrl + Y", bay.history.bind(true))
	_key(toolbar, "Engineering", Rect2(377, 4, 136, 38), "Engineering",
		"Engineering   F2\nEdit attachments, stages and vehicle details", _toggle, cool, "Engineering")
	title = Fields.field(toolbar, "Title", Rect2(524, 4, 258, 37), "Vehicle name", "", 18)
	title.alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.accessibility_name = "Vehicle name"
	title.tooltip_text = "Rename the vehicle"
	title.add_theme_color_override("font_color", Keycap.GOLD)
	for state in ["normal", "focus"]:
		var style := UI.box(Color("282d36"), 5, Color("202631") if state == "normal" else Keycap.GOLD)
		style.content_margin_left = 8
		style.content_margin_right = 8
		title.add_theme_stylebox_override(state, style)
	title.text_submitted.connect(func(_text): title.release_focus())
	title.focus_exited.connect(_rename)
	var destination := _key(toolbar, "Site", Rect2(793, 4, 151, 38), "Launch site",
		"Choose a launch site", _panel.bind("Sites"), Keycap.STEEL, "Site")
	destination.clip_text = true
	destination.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var new_vehicle := _key(toolbar, "New", Rect2(955, 4, 43, 38), "New vehicle",
		"New vehicle   Ctrl + N\nKeep an empty draft: Library → Save a new copy.",
		host._action.bind("New"), cool)
	# Keep the draft instructions legible over the hangar and bright sky.
	var hints := Theme.new()
	var surface := UI.box(UI.PANEL, 5, UI.RIM)
	var original := new_vehicle.get_theme_stylebox("panel", "TooltipPanel")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		surface.set_content_margin(side, original.get_margin(side))
	hints.set_stylebox("panel", "TooltipPanel", surface)
	hints.set_color("font_color", "TooltipLabel", UI.TEXT)
	new_vehicle.theme = hints
	_key(toolbar, "Files", Rect2(1000, 4, 43, 38), "Library", "Open the design library",
		_panel.bind("Files"), Color("edbd58"))
	var save := _key(toolbar, "Save", Rect2(1045, 4, 43, 38), "Save workshop",
		"Save both bays and all flights   Ctrl + S\nRestore the last save   Ctrl + O", host._action.bind("Save"))
	save.focus_entered.connect(_update_hint)
	save.focus_exited.connect(_update_hint)
	_key(toolbar, "Fly", Rect2(1100, 4, 117, 38), "Roll out", "", bay._fly,
		Color("a4d378"), "Roll out")
	_key(toolbar, "Centre", Rect2(1226, 4, 47, 38), "Flight centre", "Flight centre   F1",
		host._action.bind("Centre"), Color("f0ab70"))


func _controls() -> void:
	deck = Control.new()
	deck.name = "Tools"
	deck.size = size
	deck.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(deck)
	for row in [["Frame", "Fit the whole vehicle   F"], ["Focus", "Focus on selected part"],
			["Axes", "Show axes"], ["Mounts", "Show connectors"], ["Spread", "Exploded view"],
			["Analysis", "Flight estimates"]]:
		var id: String = row[0]
		var x := 5 + deck.get_child_count() * 44
		var action: Callable = _panel.bind("Analysis") if id == "Analysis" else bay._tool.bind(id)
		var item := _key(deck, id, Rect2(x, 749, 41, 42), row[1], row[1], action)
		item.toggle_mode = id in ["Axes", "Mounts", "Spread"]
	apply = _key(deck, "Commit", Rect2(645, 743, 230, 44), "Attach part", "",
		_commit, Color("a4d378"))
	apply.clip_text = true
	apply.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cancel = _key(deck, "Cancel", Rect2(879, 743, 44, 44), "Cancel placement",
		"Cancel placement   Esc", _cancel)
	pattern = Pattern.new()
	pattern.setup(bay.inspector)
	deck.add_child(pattern)
	reason = UI.text(deck, Rect2(283, 676, 343, 60), "", 15, Color("ffe5b1"))
	reason.name = "Reason"
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var warning := UI.box(Color("271c14f5"), 7)
	warning.content_margin_left = 8
	warning.content_margin_right = 8
	reason.add_theme_stylebox_override("normal", warning)
	reason.hide()
	# Dialogs reserve the height of the older navigation strip. Cover
	# the narrow gap above a sheet so a drag cannot move the camera.
	_edge = ColorRect.new()
	_edge.name = "SheetEdge"
	_edge.color = Color("242c35")
	_edge.position = Vector2(0, 46)
	_edge.mouse_filter = MOUSE_FILTER_STOP
	_edge.hide()
	add_child(_edge)
	# The assembly collection is shorter than the live studio. Give any
	# uncovered rows the sheet colour and stop input above the camera.
	_foot = ColorRect.new()
	_foot.name = "SheetFoot"
	_foot.color = UI.DARK
	_foot.mouse_filter = MOUSE_FILTER_STOP
	_foot.hide()
	add_child(_foot)
	note = UI.text(self, Rect2(473, 58, 574, 50), "", 16, Color.WHITE)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_stylebox_override("normal", UI.box(Color("161e2eef"), 7))
	note.hide()


func _draw() -> void:
	# Satin finish with a hairline highlight. The work area remains live
	# all the way to the bottom and right edges.
	for y in 46:
		var tint := Color("818a99").lerp(Color("444e5b"), y / 45.0)
		draw_line(Vector2(0, y), Vector2(1280, y), tint)
	draw_line(Vector2(0, 1), Vector2(1280, 1), Color("b8c0ca"))
	draw_line(Vector2(0, 45), Vector2(1280, 45), Color("1c232e"), 2.0)
	if deck.visible:
		draw_rect(Rect2(0, 46, 270, 692), Color("39404c"))
		draw_rect(Rect2(0, 738, 270, 62), Color("242c35"))
		draw_line(Vector2(1, 739), Vector2(269, 739), Color("8793a1"))


func _layout() -> void:
	var here: bool = bay.is_visible_in_tree()
	var on_floor := here and not _expanded
	host.nav.visible = not on_floor
	back.visible = here and _expanded
	host.nav.get_node("Workshop").visible = not back.visible
	if not here:
		hide()
		return
	host.move_child(self, -1)
	visible = on_floor
	bay.set_work_surface(WORK_SURFACE if on_floor else Rect2())
	if on_floor:
		_modal()
		_sync()
		if is_instance_valid(_return_to) and _return_to.is_visible_in_tree():
			_return_to.grab_focus()
		_return_to = null


func _toggle() -> void:
	if _has_panel():
		return
	if title.has_focus():
		title.release_focus()
	_expanded = not _expanded
	_layout()
	if _expanded:
		back.grab_focus()
	else:
		if bay.inspector.mode != "Attach":
			bay.inspector.open_tab("Attach")
		toolbar.get_node("Engineering").grab_focus()


func _has_panel() -> bool:
	return _sheet() != null


func _sheet() -> Control:
	for id in ["Overlay", "Pattern", "Assemblies", "LoadPaths"]:
		var control: Control = bay.get_node_or_null(id)
		if control and control.visible:
			return control
	return null


func _watch_sheet(child: Node) -> void:
	if child.name in ["Assemblies", "LoadPaths"]:
		child.visibility_changed.connect(_modal)


# The desk selects a site, opens another sheet or switches the shelf after
# dismissing the previous one. Wait for that action before updating our view.
func _after_action(id: String, _value: Variant) -> void:
	if not visible:
		return
	_modal()
	if id in ["set", "motors"]:
		_toggle()
	else:
		_sync()


func _modal() -> void:
	if not visible:
		return
	var sheet := _sheet()
	var blocking := sheet != null
	if blocking and not _edge.visible:
		# The library and estimates close before opening a second sheet.
		# Their original floor commands still own the return journey.
		match sheet.name:
			"Assemblies": _previous = toolbar.get_node("Files")
			"LoadPaths": _previous = deck.get_node("Analysis")
			_: _previous = get_viewport().gui_get_focus_owner()
	# Small dialogs dim the whole editor. Keep the shelf in view behind
	# the shade, without letting focus, shortcuts or drags reach it.
	var overlay: bool = sheet == bay.popup
	deck.visible = not blocking or overlay
	deck.process_mode = PROCESS_MODE_DISABLED if blocking else PROCESS_MODE_INHERIT
	deck.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED if blocking else MOUSE_BEHAVIOR_INHERITED
	deck.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if blocking else FOCUS_BEHAVIOR_INHERITED
	bay.popup.z_index = 20 if overlay else 0
	_edge.color = Color("242c35")
	_edge.visible = blocking
	_foot.hide()
	if blocking:
		var bottom := sheet.get_rect().end.y
		if bottom < size.y:
			_foot.position = Vector2(0, bottom)
			_foot.size = Vector2(size.x, size.y - bottom)
			_foot.show()
		_edge.size = Vector2(1280, maxf(0, sheet.position.y - toolbar.size.y))
		note.position = _edge.position
		note.size = _edge.size
	else:
		note.position = Vector2(473, 58)
		note.size = Vector2(574, 50)
	for item in toolbar.get_children():
		if item is Button or item is LineEdit:
			var active := not blocking or item.name == "Save"
			item.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED if active else FOCUS_BEHAVIOR_DISABLED
			item.mouse_filter = MOUSE_FILTER_STOP if active else MOUSE_FILTER_IGNORE
			item.modulate.a = 1.0 if active else 0.48
	if not blocking and is_instance_valid(_previous) and _previous.is_visible_in_tree():
		_previous.grab_focus()
		_previous = null
	queue_redraw()


# The host can disable all background focus as soon as the sheet
# appears. Keep the opener across that synchronous visibility signal.
func _remember_opener(opener: Control) -> void:
	if _has_panel() and is_instance_valid(opener) and is_ancestor_of(opener):
		_previous = opener


func _panel(id: String) -> void:
	var opener := get_viewport().gui_get_focus_owner()
	match id:
		"Files": bay._show_files()
		"Sites": bay._choose_site()
		"Analysis": bay._analysis()
	_remember_opener(opener)


func _inspect(id: String) -> void:
	var opener := get_viewport().gui_get_focus_owner()
	bay.popup.present("Details", bay.library, Catalog.get_part(id))
	_remember_opener(opener)


func _choose(id: String) -> void:
	bay.shelf.set_part(id)
	bay.inspector.set_candidate(id)


func _stage(id: int) -> void:
	if not bay.inspector.candidate.is_empty() or bay.inspector.pick_surface:
		_cancel()
	bay.inspector.request_host(id)
	_toggle()
	bay.inspector.open_tab("Stages")
	bay.inspector.get_node("Order").grab_focus()


func _rename() -> void:
	if not bay or not bay.library:
		return
	bay.get_node("Title").text = title.text
	bay._rename()
	title.text = bay.library.bench.title


func _sync() -> void:
	if not visible or not bay.library:
		return
	var plan = bay.library.bench
	var editor = bay.inspector
	# Recalling a filed design can change bay on the existing plan.
	if _design != plan or _design_bay != plan.bay:
		# Restore can leave the same tile under a press from another design.
		tray.cancel_presses()
		_design = plan
		_design_bay = plan.bay
		_return_to = null
		tray.reset_filters(plan.bay if not plan.selected else "")
	if plan.selected:
		# Leave an explicit search or category intact after installation.
		tray.finish_start()
	if not title.has_focus():
		title.text = plan.title
	for id in ["Undo", "Redo", "Fly"]:
		toolbar.get_node(id).disabled = bay.get_node(id).disabled
	var site: Button = bay.get_node("Site")
	toolbar.get_node("Site").text = host.session.launch_site().label
	toolbar.get_node("Site").tooltip_text = site.tooltip_text
	toolbar.get_node("Site").accessibility_description = site.tooltip_text
	toolbar.get_node("Site").accessibility_name = site.accessibility_name
	var launch: Button = toolbar.get_node("Fly")
	launch.tooltip_text = bay.get_node("Fly").tooltip_text
	if not plan.selected:
		launch.tooltip_text = "Place a first part before roll-out."
	elif not editor.candidate.is_empty():
		launch.tooltip_text += "\nOnly installed parts fly. Attach the preview to include it."
	launch.accessibility_description = launch.tooltip_text
	_update_hint()
	for id in ["Vertical", "Horizontal"]:
		toolbar.get_node(id).set_pressed_no_signal(plan.bay == id.to_lower())
	deck.get_node("Focus").disabled = not plan.selected
	deck.get_node("Axes").set_pressed_no_signal(bay._axes)
	deck.get_node("Mounts").set_pressed_no_signal(bay._mounts)
	deck.get_node("Spread").set_pressed_no_signal(bay._spread)
	stages.present(plan)
	_placement(editor, plan)


func _process(_delta: float) -> void:
	if not visible:
		return
	if _edge.visible and bay.popup.visible:
		# The overlay resolves its shade after the visibility signal.
		_edge.color = bay.popup._shade.color
	var feedback: Label = host.nav._message
	note.visible = feedback.visible
	if note.visible:
		note.text = feedback.text


func _input(event: InputEvent) -> void:
	if not bay or not bay.is_visible_in_tree() or not event is InputEventKey:
		return
	if not event.pressed or event.echo or event.is_command_or_control_pressed() or event.alt_pressed:
		return
	if event.keycode == KEY_TAB and visible:
		_placement_tab(event.shift_pressed)
	if event.keycode == KEY_F1 and visible:
		var focus := get_viewport().gui_get_focus_owner()
		_return_to = focus if focus and is_ancestor_of(focus) else null
	if event.keycode == KEY_F2 and not _has_panel() and not get_viewport().gui_is_dragging():
		_toggle()
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and not _has_panel() and cancel.visible and event.is_action_pressed("ui_cancel"):
		_cancel()
		get_viewport().set_input_as_handled()


func _catalogue() -> void:
	tray = preload("res://client/sandbox/parts_tray/tray.gd").new()
	tray.name = "Tray"
	tray.position = Vector2(0, 46)
	tray.size = Vector2(270, 692)
	tray.choose.connect(_choose)
	tray.inspect_part.connect(_inspect)
	deck.add_child(tray)
	stages = preload("res://client/sandbox/stage_strip/strip.gd").new()
	stages.name = "StageStrip"
	stages.position = Vector2(1208, 197)
	stages.size = Vector2(66, 476)
	stages.selected.connect(_stage)
	deck.add_child(stages)


func _bay(kind: String) -> void:
	if kind == bay.library.bench.bay:
		toolbar.get_node(kind.capitalize()).set_pressed_no_signal(true)
	else:
		bay.change_bay(kind)


func _chosen_tile() -> Control:
	for model in tray.get_children():
		if model is PartTile and model.chosen and model.is_visible_in_tree():
			return model
	return null


# Keep the native focus order except for moving the Commit and Cancel
# pair just after the chosen model. Join both ends so Tab can still
# reach the rest of the tray, even when the last model was chosen.
func _placement_links() -> Array:
	if not apply.is_visible_in_tree() or apply.disabled or _has_panel() or get_viewport().gui_is_dragging():
		return []
	var tile := _chosen_tile()
	if not tile:
		return []
	return [
		[apply.find_prev_valid_focus(), cancel.find_next_valid_focus()],
		[tile, apply],
		[cancel, tile.find_next_valid_focus()],
	]


func _placement_tab(reverse: bool) -> void:
	var owner := get_viewport().gui_get_focus_owner()
	if not owner:
		return
	for link in _placement_links():
		var dest: Control = link[0 if reverse else 1]
		if owner == link[1 if reverse else 0] and dest:
			dest.grab_focus()
			get_viewport().set_input_as_handled()
			return


func _return_to_tray() -> void:
	var owner := get_viewport().gui_get_focus_owner()
	if not owner or not owner.has_focus(true):
		return
	if owner != apply and owner != cancel and not pattern.is_ancestor_of(owner):
		return
	var tile := _chosen_tile()
	if tile:
		tile.grab_focus()
	else:
		tray.focus_search()


func _commit() -> void:
	# On the first placement, the tray remaps the focused tile by ID
	# when it switches from suggested parts to the ordinary catalogue.
	_return_to_tray()
	var opener := get_viewport().gui_get_focus_owner()
	bay.inspector.commit()
	_remember_opener(opener)


func _cancel() -> void:
	_return_to_tray()
	var editor = bay.inspector
	# A local point belongs to its host. Leaving a preview must also
	# release surface picking, even if no hardware was installed.
	editor.pick_surface = false
	editor.normal = Vector3.ZERO
	editor.point = Vector3.ZERO
	if editor.port == "surface":
		editor.port = "bottom"
	editor.symmetry = "single"
	_choose("")


func _placement(editor, plan) -> void:
	apply.visible = editor.mode == "Attach" and not editor.candidate.is_empty()
	cancel.visible = apply.visible
	pattern.visible = apply.visible and plan.selected != 0
	reason.hide()
	apply.accessibility_description = ""
	var hint := ""
	if apply.visible:
		var command: Button = editor.get_node("Commit")
		var action: String = command.text
		if editor.choice:
			action += "  ·  " + Catalog.get_part(editor.choice).name
		apply.disabled = command.disabled
		apply.text = "Check placement" if command.disabled else action
		apply.accessibility_name = apply.text
		apply.tooltip_text = editor.get_node("Help").text if command.disabled else action
		if command.disabled:
			apply.accessibility_description = apply.tooltip_text
			reason.text = apply.tooltip_text
			reason.show()
		if pattern.visible:
			pattern.present()
		apply.position.x = 786 if pattern.visible else 645
		cancel.position.x = apply.position.x + 234
		hint = "Check placement" if command.disabled else "Tab then Enter to place"
		hint += "  ·  Esc to cancel"
	tray.details_bottom = reason.position.y - tray.position.y if reason.visible else INF
	tray.set_part(editor.choice, hint)


func _update_hint() -> void:
	if not visible or not bay.library:
		return
	var plan = bay.library.bench
	if toolbar.get_node("Save").has_focus():
		_hint.text = "Save workshop"
	elif bay.inspector.mode == "Attach" and not bay.inspector.candidate.is_empty():
		_hint.text = "Preview only"
	elif not plan.selected and bay.inspector.choice.is_empty():
		_hint.text = "Choose first part"
	else:
		_hint.text = "Vertical bay" if plan.bay == "vertical" else "Aircraft bay"
