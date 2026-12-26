extends Control
## Commit only intentional changes. A candidate always remains a ghost until
## Attach or a deliberate drop. Controls edit an entire link unless unlinked.
const AssemblyFit = preload("res://client/drafting/assembly_fit.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Fields = preload("res://client/controls/inputs.gd")
const UI = preload("res://client/program/palette.gd")
const Row = preload("res://client/drafting/part_row.gd")
const Placement = preload("res://core/drafting/placement.gd")
signal large_placement(work: Placement)
signal changed
signal preview_changed
signal select_part(id: int)
signal message(text: String)
var bench
var mode := "Attach"
var port := "bottom"
var mate := ""
var symmetry := "single"
var pick_surface := false
var point := Vector3.ZERO
var normal := Vector3.ZERO
var choice := ""
var candidate := {}
var preview_slots := 1
var assembly_id: int:
	get: return _fit.entry.id if _fit else 0
var _fit: AssemblyFit
var _previous := {}
var _submitted: WeakRef
var _proposal: Placement
var _visible := {}
var _tabs := {}
var _made := []
var _host_key := {}
var _copy := 0
var _moving := false
var _position := 0
var _actions := []
var _syncing := false
var _help: Label
var _label: Label
var _count: Label
var _meta: Label
var _fill_label: Label


func _ready() -> void:
	UI.panel(self, Rect2(0, 0, 325, 638))
	UI.text(self, Rect2(15, 9, 127, 29), "Assembly", 19).name = "Heading"
	_count = UI.text(self, Rect2(141, 9, 167, 28), "", 14, UI.SEA, true)
	UI.button(self, "Prev", Rect2(14, 45, 37, 39), "‹", _cycle.bind(-1), false, 21)
	Fields.picker(self, "Installed", Rect2(57, 45, 211, 39), [], _choose_host)
	UI.button(self, "Next", Rect2(274, 45, 37, 39), "›", _cycle.bind(1), false, 21)
	_meta = UI.text(self, Rect2(15, 89, 295, 27), "", 14, UI.SUB)
	_meta.name = "HostInfo"
	var i := 0
	for tab in ["Attach", "Adjust", "Stages"]:
		_tabs[tab] = UI.button(self, tab, Rect2(14 + i * 101, 125, 95, 37), tab, open_tab.bind(tab), false, 15)
		i += 1
	_visible.Attach = _attachments()
	_visible.Adjust = _adjustments()
	_visible.Stages = _stages()
	_help = UI.text(self, Rect2(16, 571, 294, 59), "", 14, UI.SUB)
	_help.name = "Help"
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _attachments() -> Array:
	var first := get_child_count()
	_label = UI.text(self, Rect2(15, 174, 295, 29), "", 16, UI.SEA)
	_label.name = "Candidate"
	Fields.picker(self, "Socket", Rect2(14, 212, 145, 36), [], _socket)
	Fields.picker(self, "Mate", Rect2(166, 212, 145, 36), [], _mate)
	for i in 3:
		var action: String = ["Below", "Side", "Surface"][i]
		UI.button(self, action, Rect2(14 + 101 * i, 255, 95, 35), action, _preset.bind(action), false, 14)
	UI.text(self, Rect2(15, 298, 168, 29), "Symmetry", 15, UI.SUB)
	for i in 3:
		var sym: String = ["Single", "Mirror", "Radial"][i]
		UI.button(self, sym, Rect2(14 + i * 76, 330, 70, 35), sym, _pattern.bind(sym), false, 14)
	_input_box("Count", Rect2(242, 330, 69, 35), "4")
	for i in 3:
		var key: String = ["StandOff", "Twist", "Ignition"][i]
		var copy: String = ["Gap · m", "Twist · °", "Stage"][i]
		var caption := UI.text(self, Rect2(15 + i * 101, 376, 93, 26), copy, 14, UI.SUB)
		if key == "Ignition":
			caption.name = "StageCaption"
		_input_box(key, Rect2(14 + i * 101, 405, 95, 36), "0")
	UI.button(self, "ResetFit", Rect2(14, 456, 297, 35), "Reset placement", reset_placement, false, 14)
	UI.button(self, "CancelAssembly", Rect2(166, 456, 145, 35), "Cancel", cancel_assembly, false, 14)
	_stage_menu()
	UI.button(self, "Commit", Rect2(14, 508, 297, 50), "Attach part", commit, true, 17)
	return get_children().slice(first)


func _stage_menu() -> void:
	var menu := MenuButton.new()
	menu.name = "AssemblyStages"
	menu.position = $Ignition.position
	menu.size = $Ignition.size
	menu.flat = false
	menu.clip_text = true
	menu.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	menu.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	menu.add_theme_font_size_override("font_size", 14)
	UI.paint(menu, UI.EDGE, UI.SEA)
	add_child(menu)
	var popup := menu.get_popup()
	popup.add_theme_font_size_override("font_size", 15)
	popup.add_theme_stylebox_override("panel", UI.box(UI.PANEL, 8, UI.EDGE))


func _input_box(key: String, rect: Rect2, initial: String, update := true) -> void:
	var field := Fields.field(self, key, rect, "", initial)
	if update:
		field.text_changed.connect(func(_copy): preview())
	field.text_submitted.connect(func(_copy): field.release_focus())


func _adjustments() -> Array:
	var first := get_child_count()
	for j in 2:
		var offset := 175 + 81 * j
		UI.text(self, Rect2(15, offset, 290, 28),
			"Local offset   X, Y, Z   /   metres" if j == 0 else "Local rotation   X, Y, Z   /   degrees", 14, UI.SUB)
		for i in 3:
			var key := ("Shift" if j == 0 else "Turn") + str(i)
			_input_box(key, Rect2(14 + i * 101, offset + 32, 95, 36), "0", false)
	_fill_label = UI.text(self, Rect2(15, 333, 180, 27), "Fuel fill   /   %", 14, UI.SUB)
	_input_box("Fill", Rect2(14, 365, 101, 35), "100", false)
	UI.button(self, "Enabled", Rect2(123, 365, 188, 35), "", _toggle, false, 14)
	UI.button(self, "Apply", Rect2(14, 410, 297, 43), "Apply changes", _edit, true, 16)
	for i in 4:
		var title: String = ["Unlink", "Remove", "Copy branch", "Move branch"][i]
		var id: String = ["Unlink", "Remove", "Copy", "Move"][i]
		UI.button(self, id, Rect2(14 + 152 * (i % 2), 464 + 46 * floori(i / 2.0), 145, 37), title, _operate.bind(id), false, 15)
	UI.paint($Remove, Color("432b2e"), UI.RED)
	return get_children().slice(first)


func _stages() -> Array:
	var first := get_child_count()
	UI.text(self, Rect2(15, 174, 295, 25), "Firing order   /   lowest first", 15, UI.SUB)
	for i in 5:
		var b := UI.button(self, "Event%d" % i, Rect2(14, 205 + i * 43, 297, 37), "", _event.bind(i), false, 14)
		b.clip_text = true
		_made.append(b)
	UI.button(self, "PrevEvent", Rect2(14, 426, 144, 32), "‹   Earlier", _scroll_events.bind(-1), false, 14)
	UI.button(self, "NextEvent", Rect2(166, 426, 145, 32), "Later   ›", _scroll_events.bind(1), false, 14)
	UI.text(self, Rect2(15, 463, 295, 27), "Stage number for selection", 14, UI.SUB)
	UI.button(self, "Earlier", Rect2(14, 495, 44, 44), "−", _nudge.bind(-1), false, 19)
	_input_box("Order", Rect2(64, 495, 88, 44), "0", false)
	UI.button(self, "Later", Rect2(158, 495, 44, 44), "+", _nudge.bind(1), false, 19)
	UI.button(self, "SetStage", Rect2(208, 495, 103, 44), "Apply", _stage, true, 15)
	return get_children().slice(first)


func _cycle(direction: int) -> void:
	var parts: Array = bench.resolved().parts
	if parts.is_empty():
		return
	var index := parts.find_custom(func(p): return p.id == bench.selected)
	request_host(parts[posmod(index + direction, parts.size())].id)


func _choose_host(index: int) -> void:
	if _host_key.has(index):
		request_host(_host_key[index])


func request_host(id: int) -> void:
	if id != bench.selected and port == "surface":
		# A local hit on the previous host is not a hit on the new one.
		point = Vector3.ZERO
		normal = Vector3.ZERO
		pick_surface = true
	select_part.emit(id)


func _socket(index: int) -> void:
	var socket: String = $Socket.get_item_metadata(index)
	if socket == "surface":
		# The dynamic row is still in the open picker after a socket
		# change. Treat it exactly like pressing the Surface button.
		_preset("Surface")
		return
	pick_surface = false
	port = socket
	preview()


func _mate(index: int) -> void:
	mate = $Mate.get_item_metadata(index)
	preview()


func _preset(action: String) -> void:
	pick_surface = action == "Surface"
	if pick_surface:
		port = "surface"
		point = Vector3.ZERO
		normal = Vector3.ZERO
	else:
		port = "bottom" if action == "Below" else "starboard"
	ports()
	preview()


func _pattern(kind: String) -> void:
	symmetry = kind.to_lower()
	preview()


## Drop the previous selection before binding a different bench. The
## host decides whether to retain or reset numeric placement settings.
func begin_design() -> void:
	cancel_assembly(false)
	choice = ""
	mode = "Attach"
	_copy = 0
	_moving = false
	pick_surface = false
	point = Vector3.ZERO
	normal = Vector3.ZERO
	port = "bottom"
	mate = ""
	symmetry = "single"
	_submitted = null
	_proposal = null
	candidate = {}


func reset_placement() -> void:
	_copy = 0
	_moving = false
	symmetry = "single"
	mate = ""
	port = "bottom"
	pick_surface = false
	$Twist.text = "0"
	if not _fit:
		$Ignition.text = "0"
	$StandOff.text = "0"
	$Count.text = "4"
	ports()
	preview()


static func _whole(value: String) -> int:
	# Godot can report a native conversion error on an overflowing integer.
	if not value.is_valid_int() or value.begins_with("-"):
		return -1
	var digits := value.trim_prefix("+").lstrip("0")
	var bound := str(Placement.LAST_ID)
	if digits.length() > bound.length() or (digits.length() == bound.length() and digits > bound):
		return -1
	return 0 if digits.is_empty() else digits.to_int()


func _options() -> Dictionary:
	var options := {"symmetry": symmetry, "mate": mate, "point_m": point, "normal": normal,
		"count": _whole($Count.text),
		"gap_m": $StandOff.text.to_float() if $StandOff.text.is_valid_float() else NAN,
		"twist_rad": deg_to_rad($Twist.text.to_float()) if $Twist.text.is_valid_float() else NAN}
	if not _fit:
		options.stage = _whole($Ignition.text)
	return options


func _candidate_part() -> String:
	if _fit:
		return _fit.entry.part_id
	return bench.item(_copy).get("part_id", choice) if _copy else choice


func ports() -> void:
	var selected: Dictionary = bench.item(bench.selected)
	var host := Catalog.get_part(selected.get("part_id", ""))
	for box in [$Socket, $Mate]:
		var origin: bool = box == $Socket
		var metadata: Dictionary = host if origin else Catalog.get_part(_candidate_part())
		var key := port if origin else mate
		box.clear()
		if not origin:
			box.add_item("Saved   ·   " + _fit.entry.mate.capitalize() if _fit and _fit.entry.mate else "Auto mate")
			box.set_item_metadata(0, "")
		var active := -1
		for node in metadata.get("mounts", []):
			box.add_item(_fit.socket_label(origin, node.id) if _fit else node.id.capitalize())
			box.set_item_metadata(box.item_count - 1, node.id)
			if key == node.id:
				active = box.item_count - 1
		if origin and port == "surface":
			box.add_item("On surface")
			box.set_item_metadata(box.item_count - 1, "surface")
			active = box.item_count - 1
		if box.item_count:
			box.select(maxi(0, active))
			if origin:
				port = box.get_item_metadata(box.selected)
			else:
				mate = box.get_item_metadata(box.selected)
		box.disabled = box.item_count == 0 or (_fit != null and not selected)
		if _fit and not selected:
			box.text = "Vehicle root" if origin else "No mate"


func set_assembly(source: AssemblyFit.Library, id: int) -> bool:
	var record := source.assembly(id)
	cancel_assembly(false)
	if record.is_empty() or source.bench != bench:
		set_candidate("")
		message.emit("Select an assembly from the current library.")
		return false
	_previous = {"gap": $StandOff.text, "twist": $Twist.text, "count": $Count.text,
		"port": port if port != "surface" else "bottom", "symmetry": symmetry}
	_fit = AssemblyFit.new(source, record)
	_fit.bind_host()
	choice = ""
	_copy = 0
	_moving = false
	pick_surface = false
	symmetry = "single"
	port = _previous.port
	mate = ""
	$StandOff.text = "0"
	$Twist.text = "0"
	$Count.text = "4"
	var menu: MenuButton = $AssemblyStages
	menu.get_popup().clear()
	menu.get_popup().add_separator("Saved events per copy")
	for event in _fit.events:
		menu.get_popup().add_item(event)
	menu.disabled = _fit.stages.is_empty()
	menu.text = "None" if menu.disabled else ", ".join(_fit.stages) + "   ▾"
	menu.tooltip_text = "Review motors and releases on each copy. Their stage numbers stay unchanged."
	open_tab("Attach")
	if not $Socket.disabled:
		$Socket.grab_focus()
	else:
		$CancelAssembly.grab_focus()
	return true


func cancel_assembly(refresh := true) -> void:
	if not _fit:
		return
	_fit = null
	$AssemblyStages.get_popup().hide()
	$AssemblyStages.get_popup().clear()
	_submitted = null
	_proposal = null
	candidate = {}
	pick_surface = false
	mate = ""
	port = _previous.port
	symmetry = _previous.symmetry
	$StandOff.text = _previous.gap
	$Twist.text = _previous.twist
	$Count.text = _previous.count
	_previous = {}
	_attachment_controls()
	if refresh:
		open_tab("Attach")
		$Attach.grab_focus()


func _attachment_controls() -> void:
	var placing := _fit != null
	$Heading.text = "Host" if placing else "Assembly"
	$CancelAssembly.visible = placing
	$AssemblyStages.visible = placing
	$Ignition.visible = not placing
	$StageCaption.text = "Stages" if placing else "Stage"
	$ResetFit.size.x = 145 if placing else 297
	$ResetFit.text = "Reset fit" if placing else "Reset placement"
	$Mate.tooltip_text = "Connector on the saved root" if placing else ""
	$Socket.tooltip_text = "Receiving port on the installed host" if placing else ""
	_meta.add_theme_color_override("font_color", UI.SUB)
	if not bench.selected:
		$Installed.text = "Empty design" if placing else ""
	var root_only: bool = placing and not bench.selected
	for field in [$StandOff, $Twist]:
		field.editable = not root_only
	for button in [$Below, $Side, $Single, $ResetFit]:
		button.disabled = root_only
	for label in [_label, _help, _meta]:
		label.mouse_filter = MOUSE_FILTER_PASS if placing else MOUSE_FILTER_IGNORE
		label.tooltip_text = ""


func set_candidate(id: String) -> void:
	cancel_assembly(false)
	choice = id
	_copy = 0
	_moving = false
	mate = ""
	open_tab("Attach")


func open_tab(tab: String) -> void:
	if tab != "Attach":
		cancel_assembly(false)
	mode = tab
	for key in _tabs:
		UI.paint(_tabs[key], Color("1f5352") if tab == key else UI.EDGE, UI.SEA if tab == key else UI.SUB)
		for child in _visible[key]:
			child.visible = key == tab
	if mode == "Attach":
		_attachment_controls()
	else:
		$Heading.text = "Assembly"
		_copy = 0
		_moving = false
		pick_surface = false
	_refresh()


func present(plan) -> void:
	if _fit and not _fit.matches(plan):
		cancel_assembly(false)
	if _fit:
		_fit.bind_host()
	bench = plan
	_syncing = true
	$Installed.clear()
	_host_key.clear()
	var i := 0
	for part in plan.resolved().parts:
		$Installed.add_item("#%d   %s" % [part.id, Catalog.get_part(part.part_id).name])
		_host_key[i] = part.id
		if part.id == plan.selected:
			$Installed.select(i)
		i += 1
	_count.text = "%d installed" % i
	for b in [$Prev, $Next, $Installed]:
		b.disabled = i == 0
	if _copy and bench.item(_copy).is_empty():
		_copy = 0
	_syncing = false
	open_tab("Attach" if not plan.selected else mode)


func _refresh() -> void:
	if not bench:
		return
	var installed: Dictionary = bench.item(bench.selected)
	var count: int = bench.linked(bench.selected).size()
	if installed:
		var spec := Catalog.get_part(installed.part_id)
		_meta.text = "%s   ·   %s" % [Row.kg(spec.dry_kg + spec.fuel_kg * installed.fill),
			"%d linked" % count if count > 1 else spec.category]
	else:
		_meta.text = "Choose a part to start a vehicle."
	$Adjust.disabled = installed.is_empty()
	$Stages.disabled = installed.is_empty()
	match mode:
		"Attach":
			ports()
		"Adjust":
			for i in 3:
				get_node("Shift%d" % i).text = "0"
				get_node("Turn%d" % i).text = "0"
			$Fill.text = String.num(installed.fill * 100.0)
			var spec := Catalog.get_part(installed.part_id)
			$Fill.editable = spec.fuel_kg > 0
			var resource: Dictionary = Catalog.PROPELLANTS.get(spec.propellant, {})
			_fill_label.text = "Oxidizer fill   /   %" if resource.get("role") == "oxidizer" else "Fuel fill   /   %"
			$Enabled.text = "Part active" if installed.enabled else "Part isolated"
			$Unlink.disabled = count < 2
			$Move.disabled = installed.parent == 0
			_help.text = "Local axes move the whole branch. Undo also restores removed parts."
			if resource.has("role"):
				_help.text = "%s   ·   %.2f / %.2f kg\nIsolating a tank keeps its mass." % [
					resource.name, installed.fill * spec.fuel_kg, spec.fuel_kg]
		"Stages":
			_events()
	preview()


func _propose() -> Placement:
	if _fit:
		return _fit.propose(port, _options())
	return bench.propose(_candidate_part(), bench.selected, port, _options(), 0 if _moving else _copy)


func preview() -> void:
	if not bench or _syncing:
		return
	candidate = {}
	_submitted = null
	_proposal = null
	if mode == "Attach":
		var id := _candidate_part()
		for key in ["single", "mirror", "radial"]:
			UI.paint(get_node(key.capitalize()), Color("215150") if symmetry == key else UI.EDGE, UI.SEA if symmetry == key else UI.SUB)
		var single: bool = _moving or (_fit != null and not bench.selected)
		$Count.editable = symmetry == "radial" and not single
		$Mirror.disabled = single
		$Radial.disabled = single
		$Surface.disabled = not bench.selected
		UI.paint($Surface, Color("215150") if pick_surface else UI.EDGE, UI.SEA if pick_surface else UI.SUB)
		if _fit:
			_preview_assembly()
			preview_changed.emit()
			return
		var count: int = bench.descendants(_copy).size() if _copy else 0
		_label.text = Catalog.get_part(id).get("name", "Select from the catalog")
		if id:
			_proposal = _propose()
			candidate = _proposal.preview(preview_slots)
		if _copy and _moving:
			$Commit.text = "Move %d parts here" % count
		elif _copy:
			$Commit.text = "Copy %d parts here" % candidate.get("count", count)
		elif not bench.selected:
			$Commit.text = "Place first part"
		else:
			var total: int = candidate.get("count", 0)
			$Commit.text = "Attach %d parts" % total if total > 1 else "Attach part"
		$Commit.disabled = not candidate.get("ok", false)
		if not id:
			_help.text = "Choose hardware from the catalog. Pick a mounting point on the vehicle."
		elif not candidate.ok:
			_help.text = candidate.reason
		elif candidate.repetitions > candidate.placements.size():
			_help.text = "Showing %d of %d copies. Attach to review the full pattern." % [
				candidate.placements.size(), candidate.repetitions]
		elif _copy:
			_help.text = "Select the new parent in the scene or list. Children stay connected."
		else:
			_help.text = "Preview only. Attach to apply. Drag to orbit, wheel to zoom, right-drag to pan."
	preview_changed.emit()


func _preview_assembly() -> void:
	var record := _fit.entry
	_label.text = "#%d   %s" % [record.id, record.name.replace("\n", " ").replace("\r", " ")]
	_label.tooltip_text = "%s\nRoot   ·   %s" % [_label.text, Catalog.get_part(record.part_id).name]
	var error := _fit.changed(bench)
	if error:
		candidate = {"ok": false, "reason": error, "placements": []}
	else:
		_proposal = _propose()
		# One complete branch per group of display slots. A large
		# assembly still shows every member of the first copy.
		var samples := ceili(float(preview_slots) / record.count)
		candidate = _proposal.preview_branch(maxi(1, samples))
	$Commit.disabled = not candidate.ok
	var action := "Attach" if bench.selected else "Start with"
	$Commit.text = action + " assembly"
	var selected := mate
	if candidate.ok and not candidate.placements.is_empty():
		selected = candidate.placements[0].mate
	_meta.text = _fit.attachment(port, selected)
	_meta.add_theme_color_override("font_color", UI.SUN if _fit.in_use(port, selected) else UI.SUB)
	_meta.tooltip_text = "Host port → saved root connector\n" + _meta.text
	if not candidate.ok:
		_help.text = candidate.reason
		_help.tooltip_text = candidate.reason
		return
	var count: int = candidate.count
	$Commit.text = "%s %d %s" % [action, count, "part" if count == 1 else "parts"]
	var copies: int = candidate.repetitions
	var previewing := "%d %s   ·   Stages unchanged" % [copies, "copy" if copies == 1 else "copies"]
	if candidate.samples < copies:
		previewing = "Showing %d of %d copies" % [candidate.samples, copies]
	_help.text = "Adds " + _fit.totals(copies) + "\n" + previewing
	_help.tooltip_text = "Added loaded mass and materials estimate\n" + _help.text


func _current_fit() -> bool:
	if not _fit:
		return true
	var error := _fit.current(bench, port, _options())
	if not error:
		return true
	cancel_assembly()
	message.emit(error)
	return false


func commit() -> void:
	if not candidate.get("ok", false) or not _current_fit():
		return
	if _copy and _moving:
		if bench.reattach(_copy, bench.selected, port, _options()):
			_applied()
		else:
			message.emit(bench.reason)
	elif _proposal.count > preview_slots:
		# The batch owns its staged members. Reserve an untouched proposal
		# for a retry without rebuilding the identical mesh preview.
		var work := _proposal
		_proposal = _propose()
		_submitted = weakref(work)
		large_placement.emit(work)
	else:
		_submitted = weakref(_proposal)
		while _proposal.prepare_one():
			pass
		accept(_proposal)


func accept(work: Placement) -> void:
	# A replacement preview invalidates the previous batch, even when
	# bench selection changed without making a new design revision.
	if not _submitted or _submitted.get_ref() != work:
		message.emit("The placement changed. Check the preview and try again.")
		return
	_submitted = null
	if not _current_fit():
		return
	if bench.apply(work):
		_applied()
	else:
		message.emit(bench.reason)
		preview()


func _applied() -> void:
	cancel_assembly(false)
	_copy = 0
	_moving = false
	pick_surface = false
	choice = ""
	symmetry = "single"
	port = "bottom"
	mate = ""
	changed.emit()


func _edit() -> void:
	var offsets := []
	for prefix in ["Shift", "Turn"]:
		var shift := Vector3.ZERO
		for i in 3:
			var raw: String = get_node(prefix + str(i)).text
			if not raw.is_valid_float():
				message.emit("Enter a number on each axis.")
				return
			shift[i] = raw.to_float()
		offsets.append(shift)
	if not $Fill.text.is_valid_float():
		message.emit("Enter the remaining percentage.")
		return
	if bench.edit(bench.selected, {"translate_m": offsets[0], "rotate_rad": offsets[1] * (PI / 180.0),
			"fill": $Fill.text.to_float() / 100.0}):
		changed.emit()
	else:
		message.emit(bench.reason)


func _toggle() -> void:
	var state: Dictionary = bench.item(bench.selected)
	if bench.edit(bench.selected, {"enabled": not state.enabled}):
		changed.emit()


func _operate(key: String) -> void:
	match key:
		"Unlink":
			bench.unlink(bench.selected)
		"Remove":
			bench.remove(bench.selected)
		"Copy", "Move":
			_copy = bench.selected
			_moving = key == "Move"
			choice = ""
			mate = ""
			symmetry = "single"
			open_tab("Attach")
			return
	changed.emit()


func _events() -> void:
	_actions = []
	for p in bench.resolved().parts:
		var part := Catalog.get_part(p.part_id)
		if not part.engine.is_empty() or part.specs.has("release_ns"):
			_actions.append(p)
	_actions.sort_custom(func(a, b): return a.stage < b.stage if a.stage != b.stage else a.id < b.id)
	_position = clampi(_position, 0, maxi(0, _actions.size() - 1))
	var installed: Dictionary = bench.item(bench.selected)
	$Order.text = str(installed.stage)
	$Earlier.disabled = installed.stage == 0
	$PrevEvent.disabled = _position == 0
	$NextEvent.disabled = _position + _made.size() >= _actions.size()
	for i in _made.size():
		var b: Button = _made[i]
		b.visible = i + _position < _actions.size()
		if not b.visible:
			continue
		var p: Dictionary = _actions[_position + i]
		var part := Catalog.get_part(p.part_id)
		var verb := "Drop" if part.specs.has("release_ns") else "Fire"
		b.text = "%02d   ·   %s   ·   %s  #%d" % [p.stage, verb if p.enabled else "Off", part.name, p.id]
		b.tooltip_text = b.text
		UI.paint(b, Color("24504d") if bench.selected == p.id else UI.EDGE, UI.SEA if bench.selected == p.id else UI.TEXT)
	_help.text = "Motors and releases with the same number fire together. Use a collar to separate a whole branch."


func _scroll_events(direction: int) -> void:
	_position += _made.size() * direction
	_events()


func _event(index: int) -> void:
	if _position + index < _actions.size():
		select_part.emit(_actions[_position + index].id)


func _stage() -> void:
	if not bench.edit(bench.selected, {"stage": _whole($Order.text)}):
		message.emit("Enter a nonnegative stage number.")
		return
	changed.emit()


func _nudge(delta: int) -> void:
	var order: int = bench.item(bench.selected).stage
	if delta > 0 and order > Placement.LAST_ID - delta:
		message.emit("The next stage number cannot be represented.")
		return
	$Order.text = str(order + delta)
	_stage()
