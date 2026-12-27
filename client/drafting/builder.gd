extends Control
## Free assembly in either hall. The same blueprint drives rendering,
## engineering estimates, storage and physical roll-out.
const Fields = preload("res://client/controls/inputs.gd")
const UI = preload("res://client/program/palette.gd")
const Style = preload("res://client/drafting/workshop_style.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Sites = preload("res://client/drafting/sites.gd")
const Studio = preload("res://client/studios/view.gd")
const Shelf = preload("res://client/drafting/shelf.gd")
const AssemblyShelf = preload("res://client/drafting/assembly_shelf.gd")
const Inspector = preload("res://client/drafting/inspector.gd")
const Overlay = preload("res://client/drafting/overlay.gd")
const Batch = preload("res://client/drafting/batch.gd")
const LoadPanel = preload("res://client/load_paths/panel.gd")
const Loads = preload("res://core/load_paths/loads.gd")
const DESK_STUDIO := Rect2(312, 138, 643, 518)
signal rollout(blueprint: Dictionary)
signal site_requested(key: Dictionary)
signal pad_requested(key: Dictionary, pad: Dictionary)
signal resume_range
signal backup
signal message(text: String)
var library
var shelf := Shelf.new()
var studio := Studio.new()
var inspector := Inspector.new()
var popup := Overlay.new()
var batch := Batch.new()
var _assemblies: AssemblyShelf
var stats := {}
var _view: LoadPanel
var ghosts := []
var _metrics := []
var _metric_titles: Array[Label] = []
var _desk_controls: Array[Control] = []
var _desk_visible := true
var _placing := false
var _status: Label
var _spread := false
var _axes := true
var _mounts := true
var _pending := false
var _pointer := Vector2.INF
var _sites := []
var _site := {}
var _original := {}


func _ready() -> void:
	size = Vector2(1280, 800)
	Style.surface(self, Rect2(0, 72, 1280, 66))
	Style.surface(self, Rect2(312, 656, 968, 144))
	UI.button(self, "Vertical", Rect2(23, 91, 126, 39), "Vertical bay", change_bay.bind("vertical"), false, 15)
	UI.button(self, "Horizontal", Rect2(156, 91, 136, 39), "Aircraft bay", change_bay.bind("horizontal"), false, 15)
	var title := Fields.field(self, "Title", Rect2(305, 91, 241, 39), "Vehicle name", "", 16)
	title.text_submitted.connect(func(_value): title.release_focus())
	title.focus_exited.connect(_rename)
	UI.button(self, "Undo", Rect2(554, 91, 66, 39), "Undo", history.bind(false), false, 15)
	UI.button(self, "Redo", Rect2(627, 91, 66, 39), "Redo", history.bind(true), false, 15)
	UI.button(self, "Files", Rect2(700, 91, 88, 39), "Library", _show_files, false, 15)
	UI.button(self, "SaveDesign", Rect2(795, 91, 128, 39), "Save design", _save, false, 15)
	UI.button(self, "Resume", Rect2(930, 91, 129, 39), "Test flights", resume_range.emit, false, 15)
	var site := UI.button(self, "Site", Rect2(948, 91, 162, 39), "", _choose_site, false, 15)
	site.clip_text = true
	site.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for button in [$Undo, $Redo, $SaveDesign, $Resume, site]:
		Style.action(button)
	UI.button(self, "Fly", Rect2(1068, 91, 187, 39), "Roll out    →", _fly, true, 17)
	shelf.name = "Browse"
	shelf.position = Vector2(0, 138)
	shelf.size = Vector2(312, 662)
	add_child(shelf)
	shelf.choose.connect(_choose)
	shelf.engine_sets.connect(func(): popup.present("Sets", library))
	shelf.inspect_part.connect(func(id): popup.present("Details", library, Catalog.get_part(id)))
	studio.name = "Scene"
	studio.position = DESK_STUDIO.position
	studio.size = DESK_STUDIO.size
	add_child(studio)
	studio.selected_part.connect(inspector.request_host)
	studio.selected_mount.connect(_mount)
	studio.selected_surface.connect(_surface)
	studio.set_drag_forwarding(Callable(), _can_drop, _drop)
	for row in [["Frame", 328, 80, "Fit"], ["Focus", 412, 100, "Focus"], ["Axes", 516, 100, "Axes"],
			["Mounts", 620, 160, "Connectors"], ["Spread", 784, 150, "Explode"]]:
		var button := UI.button(self, row[0], Rect2(row[1], 663, row[2], 36), row[3], _tool.bind(row[0]), false, 15)
		Style.action(button)
	Style.surface(self, Rect2(331, 705, 605, 1), UI.EDGE)
	for i in 3:
		_metric_titles.append(UI.text(self, Rect2(340 + i * 144, 711, 140, 22),
			["Loaded mass", "Thrust / weight", "Vacuum Δv"][i], 13, UI.SUB))
		_metrics.append(UI.text(self, Rect2(340 + i * 144, 733, 140, 29), "", 19, UI.TEXT))
	_status = UI.text(self, Rect2(340, 765, 590, 25), "", 14, UI.SUB)
	Style.action(UI.button(self, "Analysis", Rect2(775, 718, 160, 42), "Flight estimates  ›", _analysis, false, 15),
		false, UI.FOCUS)
	# Sheets stay available in both layouts. The inspector docks separately.
	for item in get_children():
		if item is Control and item != studio:
			_desk_controls.append(item)
	inspector.name = "Inspector"
	inspector.position = Vector2(955, 147)
	inspector.size = Vector2(325, 638)
	add_child(inspector)
	inspector.resized.connect(_dock_inspector)
	_dock_inspector()
	inspector.changed.connect(_change)
	inspector.preview_changed.connect(_refresh)
	inspector.select_part.connect(_select)
	inspector.message.connect(_say)
	popup.name = "Overlay"
	popup.hardware = studio.rig.library
	add_child(popup)
	popup.action.connect(_action)
	popup.hidden.connect(_overlay_closed)
	batch.name = "Pattern"
	add_child(batch)
	batch.prepared.connect(inspector.accept)
	inspector.large_placement.connect(func(work): batch.present(work, inspector.candidate.placements.size()))
	# Sample the viewport by connector label width. Each displayed
	# assembly stays whole. The installation still uses every angle.
	inspector.preview_slots = maxi(1, floori(studio.size.x / (2.0 * Studio.Guides.PAD)))
	_site_bar()


## Workshop selection is independent of the design, undo stack, and every
## existing flight. Only an authoritative reply changes the estimates.
func set_sites(options: Array, selected: Dictionary) -> void:
	_sites = options.duplicate(true)
	_site = selected.duplicate(true)
	if not is_node_ready():
		return
	_site_bar()
	if library:
		_estimates()
	if popup.visible:
		popup.hide()


func _has_site() -> bool:
	return not _sites.is_empty() and not _site.is_empty()


func _site_bar() -> void:
	var enabled := _has_site()
	$Site.visible = _desk_visible and enabled
	var compact := {"Title": [305, 178], "Undo": [490, 57], "Redo": [554, 57], "Files": [618, 78],
		"SaveDesign": [703, 118], "Resume": [828, 113], "Fly": [1117, 138]}
	for key in compact:
		var control := get_node(key) as Control
		if not _original.has(key):
			_original[key] = [control.position.x, control.size.x]
		var bounds: Array = compact[key] if enabled else _original[key]
		control.position.x = bounds[0]
		control.size.x = bounds[1]
	shelf.set_site(_site)
	popup.site = _site
	if enabled:
		$Site.text = "Site    %s    ▾" % _site.label
		$Site.tooltip_text = "Choose a launch site\n" + Sites.description(_site)
		$Site.accessibility_name = "Launch site, %s. Change site" % _site.label
	$Fly.tooltip_text = "Roll out at %s" % _site.label if enabled else ""


func _choose_site() -> void:
	popup.present("Sites", library, {"options": _sites})


func _overlay_closed() -> void:
	var opener: Control
	match popup.mode:
		"Sites", "Pad": opener = $Site
		"Files": opener = $Files
		"Analysis", "Vacuum", "Feeds": opener = $Analysis
		"Details", "Model": opener = $Browse/Details
		"Sets": opener = $Browse/Sets
	if opener and opener.is_visible_in_tree():
		opener.grab_focus()


func present(store) -> void:
	if _assemblies:
		_assemblies.hide()
	inspector.begin_design()
	if _view:
		_view.hide()
	batch.cancel()
	popup.hide()
	library = store
	_pending = true
	shelf.picked = ""
	shelf.present(store)
	rebuilt()
	studio.frame_all()


## An alternate surface shares the camera and draft. Return to the current
## desk layout when it closes, even if the inspector changed while hidden.
func set_work_surface(area := Rect2()) -> void:
	_desk_visible = not area.has_area()
	for item in _desk_controls:
		item.visible = _desk_visible
	$Site.visible = _desk_visible and _has_site()
	_show_metrics()
	var rect := DESK_STUDIO if _desk_visible else area
	studio.position = rect.position
	studio.size = rect.size
	_dock_inspector()


## With the short inspector, dock all tools below the hangar. A full
## inspector gets its own column so it never covers a projected connector.
func _dock_inspector() -> void:
	if not _desk_visible:
		inspector.hide()
		return
	if library:
		inspector.visible = library.bench.selected != 0 or _placing or inspector.assembly_id != 0
	var compact := inspector.size.y <= size.y - studio.get_rect().end.y
	inspector.position.y = studio.get_rect().end.y if compact else 147.0
	studio.size.x = (size.x if compact or not inspector.visible else inspector.position.x) - studio.position.x


func rebuilt() -> void:
	var bench = library.bench
	$Title.text = bench.title
	Style.action($Vertical, bench.bay == "vertical")
	Style.action($Horizontal, bench.bay == "horizontal")
	$Undo.disabled = not bench.can_undo()
	$Redo.disabled = not bench.can_redo()
	$Fly.disabled = bench.selected == 0
	_estimates()
	_pending = false
	inspector.present(bench)


func _show_metrics() -> void:
	for i in _metrics.size():
		_metric_titles[i].visible = _desk_visible and library != null and library.bench.selected != 0
		_metrics[i].visible = _metric_titles[i].visible


func _estimates() -> void:
	stats = Sites.estimate(library.bench.resolved(), _site)
	_show_metrics()
	_metrics[0].text = Shelf.Row.kg(stats.mass_kg)
	_metrics[1].text = Sites.ratio(stats)
	_metrics[2].text = "%.0f m/s" % stats.vacuum.dv_mps
	_set_note()


func _set_note() -> void:
	if not library.bench.selected:
		_status.text = ""
		_status.tooltip_text = ""
		return
	var first: String = stats.problems[0] if not stats.problems.is_empty() else ""
	_status.add_theme_color_override("font_color", UI.SUB if first.is_empty() else UI.SUN)
	var events := "stage event" if stats.stages.size() == 1 else "stage events"
	_status.text = first if first else "%s propellant   /   %.1f kN at deck   /   %d %s" % [
		Shelf.Row.kg(stats.fuel_kg), stats.thrust_n * 0.001, stats.stages.size(), events]
	_status.tooltip_text = _status.text


func _say(copy: String) -> void:
	_status.text = copy
	_status.tooltip_text = copy
	_status.add_theme_color_override("font_color", UI.SUN)
	message.emit(copy)


## The footer stays visible after a disk save. The top bar reports the write result.
func _library_notice(result: String) -> void:
	_status.text = result + ". The top bar saves the workshop to disk."
	_status.tooltip_text = _status.text
	_status.add_theme_color_override("font_color", UI.SUB)
	message.emit(result)


func _refresh() -> void:
	if not library or _pending:
		return
	var plan = library.bench
	# A copied or moved branch has a proposal, but no catalog part. A
	# saved assembly has its own cancellation and staging controls.
	var placing := inspector.mode == "Attach" and not inspector.assembly_id and not inspector.candidate.is_empty()
	if placing and inspector.choice.is_empty() and not shelf.picked.is_empty():
		shelf.set_part("")
	shelf.placement_hint(not plan.selected and not placing and not inspector.assembly_id, placing)
	if _placing != placing:
		_placing = placing
		if placing:
			Style.action($Fly)
		else:
			UI.paint($Fly, UI.SEA, UI.DARK)
	_dock_inspector()
	ghosts = inspector.candidate.get("placements", [])
	var options := {"surface": inspector.pick_surface, "mounts": _mounts and inspector.mode == "Attach",
		"axes": _axes, "linked": plan.linked(plan.selected), "exploded": 0.75 if _spread else 0.0, "labels": true}
	studio.present(plan.resolved(), plan.selected, ghosts, options)
	for pair in [[$Mounts, _mounts], [$Spread, _spread], [$Axes, _axes]]:
		Style.action(pair[0], pair[1])


func _change() -> void:
	if inspector.choice.is_empty():
		shelf.set_part("")
	rebuilt()
	if not library.bench.selected:
		$Browse/Search.grab_focus()


func _tool(key: String) -> void:
	match key:
		"Frame": studio.frame_all()
		"Focus":
			if library.bench.selected:
				studio.focus_part(library.bench.selected)
		"Axes": _axes = not _axes
		"Spread": _spread = not _spread
		"Mounts": _mounts = not _mounts
	_refresh()


func _choose(id: String) -> void:
	inspector.set_candidate(id)


## A surface hit or symmetry pattern belongs to the dismissed preview. Keep
## the selected host, socket and numeric preferences for the next part.
func _clear_preview() -> void:
	inspector.cancel_assembly(false)
	inspector.pick_surface = false
	if inspector.port == "surface":
		inspector.port = "bottom"
	inspector.point = Vector3.ZERO
	inspector.normal = Vector3.ZERO
	inspector.symmetry = "single"
	inspector.set_candidate("")


func _select(id: int) -> void:
	if library.bench.select(id):
		inspector.present(library.bench)
		_set_note()


func _mount(id: int, key: String) -> void:
	inspector.port = key
	inspector.pick_surface = false
	inspector.mode = "Attach"
	_select(id)


func _surface(id: int, point: Vector3, normal: Vector3) -> void:
	inspector.point = point
	inspector.normal = normal
	inspector.port = "surface"
	inspector.pick_surface = true
	inspector.mode = "Attach"
	_select(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN or what == NOTIFICATION_DRAG_END:
		_pointer = Vector2.INF


func _input(event: InputEvent) -> void:
	if _assemblies and _assemblies.visible:
		return
	# Godot's drag forwarding can use a sampled OS cursor rather than the
	# event that reached this viewport. Retain the current gesture only.
	if is_visible_in_tree() and event is InputEventMouse and get_viewport().gui_is_dragging():
		_pointer = studio.get_global_transform_with_canvas().affine_inverse() * event.position


func _can_drop(at_position: Vector2, data: Variant) -> bool:
	if not data is Dictionary or data.get("source") != "hardware" or not Catalog.all().has(data.get("part_id")):
		return false
	var point := _pointer if _pointer.is_finite() else at_position
	return not library.bench.selected or not studio.guides.mount_at(point).is_empty() or not studio.hit_test(point).is_empty()


func _drop(at_position: Vector2, data: Variant) -> void:
	if not _can_drop(at_position, data):
		return
	if _pointer.is_finite():
		at_position = _pointer
	var marker: Dictionary = studio.guides.mount_at(at_position)
	var hit := studio.hit_test(at_position)
	shelf.set_part(data.part_id)
	_choose(data.part_id)
	if not marker.is_empty():
		_mount(library.bench.selected, marker.id)
	elif not hit.is_empty():
		_surface(hit.id, hit.point, hit.normal)
	inspector.commit()


func _rename() -> void:
	if library and library.bench.title != $Title.text:
		library.bench.rename_design($Title.text)
		rebuilt()


func change_bay(bay: String) -> void:
	if bay != library.bench.bay:
		inspector.cancel_assembly(false)
		library.bench.switch_bay()
		rebuilt()


func history(forward: bool) -> void:
	if library.bench.redo() if forward else library.bench.undo():
		inspector.cancel_assembly(false)
		rebuilt()


func _show_files() -> void:
	inspector.cancel_assembly()
	popup.present("Files", library)


func _open_assemblies() -> void:
	if not _assemblies:
		_assemblies = AssemblyShelf.new()
		_assemblies.name = "Assemblies"
		_assemblies.position = Vector2(0, 76)
		add_child(_assemblies)
		_assemblies.placement_requested.connect(_preview_assembly)
		_assemblies.changed.connect(_library_notice.bind("Assembly collection updated"))
		_assemblies.hidden.connect(func():
			if $Files.is_visible_in_tree():
				$Files.grab_focus())
	_assemblies.present(library)


func _preview_assembly(id: int) -> void:
	shelf.set_part("")
	if inspector.set_assembly(library, id):
		_set_note()


func _save() -> void:
	_rename()
	var id: int = library.file()
	if not id:
		_say(library.reason)
		return
	_library_notice("Design %02d in Library" % id)


func _fly() -> void:
	_rename()
	rollout.emit(library.bench.snapshot())


func _analysis() -> void:
	popup.present("Analysis", library, stats)


func _inspect() -> void:
	var reading := Loads.design(library.bench.resolved())
	if not reading.ok:
		_say(reading.reason)
		return
	if not _view:
		_view = LoadPanel.new()
		_view.name = "LoadPaths"
		_view.position = Vector2(0, 76)
		_view.size = Vector2(1280, 724)
		add_child(_view)
		_view.back.connect(_view.hide)
	_view.show()
	_view.show_sample(reading, library.bench.title, library.bench.bay == "horizontal", library.bench.selected, true)


func _action(id: String, key: Variant) -> void:
	match id:
		"pad":
			pad_requested.emit(key.key.duplicate(true), key.pad.duplicate(true))
			return
		"site":
			site_requested.emit(key.duplicate(true))
			return
		"assemblies":
			_open_assemblies()
			return
		"loads":
			_inspect()
			return
		"set", "motors":
			if id == "motors":
				shelf.show_motors(key)
			else:
				shelf.show_set(key)
			_clear_preview()
			$Browse/Search.grab_focus()
			return
		"backup":
			backup.emit()
			return
		"blank", "example", "recall":
			if library.bench.selected and library.dirty() and not library.file(true):
				_say(library.reason)
				return
			if not library.call(id, key):
				_say(library.reason)
				return
		"copy":
			if not library.file(true):
				_say(library.reason)
				return
	present(library)


func _unhandled_key_input(event: InputEvent) -> void:
	if _assemblies and _assemblies.visible:
		return
	if not is_visible_in_tree() or batch.visible or not library or not event is InputEventKey or not event.pressed or event.echo:
		return
	if _view and _view.visible:
		if event.keycode == KEY_ESCAPE:
			_view.hide()
			get_viewport().set_input_as_handled()
		return
	if popup.visible:
		if event.keycode == KEY_ESCAPE:
			popup.hide()
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and inspector.assembly_id:
		inspector.cancel_assembly()
		if not library.bench.selected:
			shelf.get_node("Search").grab_focus()
	elif event.keycode == KEY_ESCAPE and _placing:
		var branch := inspector.choice.is_empty()
		_clear_preview()
		if branch:
			$Inspector/Installed.grab_focus()
		else:
			shelf.dismiss_preview()
	elif event.ctrl_pressed or event.meta_pressed:
		if event.keycode == KEY_Z:
			history(event.shift_pressed)
		elif event.keycode == KEY_Y:
			history(true)
		else:
			return
	elif event.keycode == KEY_F:
		_tool("Frame")
	else:
		return
	get_viewport().set_input_as_handled()
