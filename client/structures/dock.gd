extends Control
## Expanded bay tools. Numeric edits and direct manipulation regenerate a
## detached preview. Only Apply sends a transaction to the active editor.

const Yard = preload("res://core/yard/yard.gd")
const Assembly = preload("res://core/structures/assembly.gd")
const Fittings = preload("res://core/structures/fittings.gd")
const UI = preload("res://client/program/palette.gd")
const BG := Color("071727f2")
const DIM := Color("163449")
const SEA := Color("70ebcf")

var host: Control
var selected_id := 0
var socket := "lower"
var symmetry := "single"
var part := "sprit"
var ghosts := []
var socket_marks := {}
var dragging := false
var cut_off := false
var _ring := "4"
var _source := {}
var _index := -1
var _current := {}
var _report := {}
var _base := 0.0
var _start := Vector2.ZERO
var _hand := 1.0
var _first_angle := 0.0
var _first_slide := 0.0
var _changes := false
var _buttons := {}
var _fields := {}
var _text := {}


func _ready() -> void:
	size = Vector2(1280, 728)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for rect in [Rect2(972, 58, 295, 656), Rect2(13, 61, 249, 653)]:
		var plate := UI.panel(self, rect, BG)
		plate.mouse_filter = Control.MOUSE_FILTER_STOP
	UI.panel(self, Rect2(13, 12, 154, 35), BG)
	_label("Mode", Rect2(30, 12, 138, 35), "OUTBOARD KITS", 15, SEA)
	_add("Undo", "Undo", Rect2(548, 12, 72, 35))
	_add("Redo", "Redo", Rect2(627, 12, 72, 35))
	_label("Title", Rect2(987, 66, 195, 33), "New fitting", 19, UI.TEXT)
	_add("New", "New", Rect2(1182, 67, 69, 32))
	var i := 0
	for key in Assembly.PARTS:
		var nameplate: String = Assembly.PARTS[key].name
		_add(key, nameplate, Rect2(986 + 136 * (i % 2), 108 + 36 * (i / 2), 129, 31))
		i += 1
	_add("Clone", "Copy as new", Rect2(1122, 216, 129, 31))
	_label("Detail", Rect2(986, 250, 266, 24), "")
	_label("Socket", Rect2(986, 277, 266, 24), "Tank socket", 14, SEA)
	_choices(["lower", "middle", "upper"], ["Lower", "Middle", "Upper"], 304)
	_label("Order", Rect2(986, 342, 266, 24), "Symmetry", 14, SEA)
	_choices(["single", "mirror", "radial"], ["Single", "Mirror", "Radial"], 367)
	_field("Count", "Count", "4", Vector2(986, 410))
	_field("Angle", "Azimuth  °", "90", Vector2(1122, 410))
	_field("Outset", "Stand-off  m", "0", Vector2(986, 474))
	_field("Slide", "Axial shift  m", "0", Vector2(1122, 474))
	_add("Apply", "Attach", Rect2(986, 545, 164, 40))
	_add("Revert", "Reset", Rect2(1157, 545, 94, 40))
	_add("Unlink", "Unlink", Rect2(986, 593, 129, 33))
	_add("Remove", "Remove", Rect2(1122, 593, 129, 33))
	_label("Notice", Rect2(986, 633, 265, 72), "", 14, UI.SUB)
	_text.Notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add("PrevStage", "‹", Rect2(24, 72, 35, 33))
	_label("Stage", Rect2(68, 72, 138, 33), "", 18, UI.TEXT)
	_text.Stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_add("NextStage", "›", Rect2(216, 72, 35, 33))
	_add("PrevKit", "‹", Rect2(24, 113, 35, 33))
	_label("Mounted", Rect2(64, 113, 146, 33), "", 14, SEA)
	_text.Mounted.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_add("NextKit", "›", Rect2(216, 113, 35, 33))
	_label("Review", Rect2(26, 160, 218, 27), "", 15, SEA)
	for j in 6:
		_label("L" + str(j), Rect2(26, 194 + j * 26, 111, 23), "")
		_label("R" + str(j), Rect2(135, 194 + j * 26, 111, 23), "", 14, UI.TEXT)
		_text["R" + str(j)].name = "ReviewValue" + str(j)
		_text["R" + str(j)].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label("Mass", Rect2(26, 358, 222, 23), "Centre of mass  ·  m", 14, SEA)
	_label("Centre", Rect2(26, 381, 225, 22), "", 14, UI.TEXT)
	_label("Inertia", Rect2(26, 414, 225, 23), "Inertia tensor  ·  kg m²", 14, SEA)
	for j in 9:
		_label("I" + str(j), Rect2(24 + (j % 3) * 75, 443 + (j / 3) * 23, 72, 22), "", 13, UI.TEXT)
		_text["I" + str(j)].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label("Info", Rect2(26, 515, 222, 23), "Axes from stage base, +Y up.", 13, UI.SUB)
	_add("Ignition", "Ignition", Rect2(25, 546, 107, 33))
	_add("CutOff", "Cut-off", Rect2(142, 546, 107, 33))
	_buttons.Ignition.tooltip_text = "Show loads as this stage begins to burn"
	_buttons.CutOff.tooltip_text = "Show loads just before the active stage runs out of fuel"
	for j in 3:
		_label("Phase" + str(j), Rect2(26, 587 + j * 24, 113, 23), ["Kit reaction", "Stage dry", "Retained"][j])
		_label("Reading" + str(j), Rect2(135, 587 + j * 24, 111, 23), "", 14, UI.TEXT)
		_text["Reading" + str(j)].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label("Release", Rect2(26, 665, 221, 34), "At empty-stage release", 14, SEA)


func _choices(keys: Array, names: Array, y: float) -> void:
	for i in keys.size():
		_add(keys[i], names[i], Rect2(986 + i * 90, y, 85, 32))


func _label(key: String, rect: Rect2, copy: String, height := 14, tint := UI.SUB) -> void:
	_text[key] = UI.text(self, rect, copy, height, tint)


func _add(key: String, title: String, rect: Rect2) -> void:
	var b := UI.button(self, key, rect, title, _press.bind(key), false, 14)
	_buttons[key] = b


func _field(key: String, title: String, initial: String, start: Vector2) -> void:
	_label("Label" + key, Rect2(start, Vector2(128, 22)), title)
	var box := LineEdit.new()
	box.name = key
	box.position = start + Vector2(0, 23)
	box.size = Vector2(129, 33)
	box.select_all_on_focus = true
	box.text = initial
	box.add_theme_font_size_override("font_size", 15)
	box.add_theme_color_override("font_color", UI.TEXT)
	for state in ["normal", "read_only", "focus"]:
		var style := UI.box(Color("092035"), 6, SEA if state == "focus" else UI.EDGE)
		style.content_margin_left = 9
		style.content_margin_right = 9
		box.add_theme_stylebox_override(state, style)
	box.text_submitted.connect(func(_value: String): box.release_focus())
	box.text_changed.connect(func(_value: String): _changed())
	add_child(box)
	_fields[key] = box


func sync(draft: Dictionary, stage: int, id: int) -> void:
	_source = draft
	_index = stage
	dragging = false
	_current = {}
	if stage >= 0:
		_base = host.layout.parts[stage * 2 + 1].y - Assembly.engine_height(draft.stages[stage])
		for p in _members():
			if p.id == id:
				_current = p
				break
	_reset()


func _members() -> Array:
	return _source.stages[_index].get("attachments", []) if _index >= 0 else []


func _reset() -> void:
	selected_id = int(_current.get("id", 0))
	part = _current.get("part_id", "sprit")
	socket = _current.get("socket", "lower")
	symmetry = "single"
	var count := 0
	if _current.get("link", 0):
		for p in _members():
			if p.link == _current.link:
				count += 1
				if p.mirror:
					symmetry = "mirror"
		if symmetry != "mirror":
			symmetry = "radial"
	_ring = str(count) if symmetry == "radial" else "4"
	_fields.Count.text = _ring if symmetry == "radial" else ("2" if symmetry == "mirror" else "1")
	_fields.Angle.text = String.num(rad_to_deg(_current.get("angle_rad", PI * 0.5)), 10)
	_fields.Outset.text = String.num(_current.get("stand_off_m", 0), 10)
	_fields.Slide.text = String.num(_current.get("axial_offset_m", 0), 10)
	_changes = selected_id == 0
	_refresh()


func _spec() -> Dictionary:
	for key in ["Angle", "Outset", "Slide"]:
		if not _fields[key].text.is_valid_float():
			return {}
	var spec := {"part_id": part, "socket": socket, "angle_rad": deg_to_rad(_fields.Angle.text.to_float()),
		"stand_off_m": _fields.Outset.text.to_float(), "axial_offset_m": _fields.Slide.text.to_float()}
	if selected_id:
		# Rounded display values do not change untouched binary64 coordinates.
		if _fields.Angle.text == String.num(rad_to_deg(_current.angle_rad), 10):
			spec.angle_rad = _current.angle_rad
		if _fields.Outset.text == String.num(_current.stand_off_m, 10):
			spec.stand_off_m = _current.stand_off_m
		if _fields.Slide.text == String.num(_current.axial_offset_m, 10):
			spec.axial_offset_m = _current.axial_offset_m
	else:
		if symmetry == "radial" and not _fields.Count.text.is_valid_int():
			return {}
		spec.symmetry = symmetry
		spec.count = _fields.Count.text.to_int()
	return spec


func _unchanged(spec: Dictionary) -> bool:
	if not selected_id:
		return false
	for key in spec:
		if spec[key] != _current[key]:
			return false
	return true


func _press(key: String) -> void:
	if key in Assembly.PARTS:
		part = key
	elif key in Assembly.SOCKETS:
		socket = key
	elif key in ["single", "mirror", "radial"]:
		if symmetry == "radial":
			_ring = _fields.Count.text
		symmetry = key
		_fields.Count.text = _ring if key == "radial" else ("2" if key == "mirror" else "1")
	else:
		match key:
			"Ignition", "CutOff":
				cut_off = key == "CutOff"
				_metrics()
				queue_redraw()
			"PrevStage", "NextStage":
				host.stage_selected.emit(_index + (-1 if key == "PrevStage" else 1))
			"PrevKit", "NextKit":
				var members := _members()
				var current := members.find(_current)
				var choice := posmod(current + (-1 if key == "PrevKit" else 1), members.size())
				host.mount_requested.emit("pick", members[choice].id, {})
			"Undo", "Redo":
				host.edit_requested.emit(key)
			"New":
				_current = {}
				_reset()
			"Clone":
				_current = {}
				selected_id = 0
				symmetry = "single"
				_fields.Count.text = "1"
				_fields.Angle.text = str(_fields.Angle.text.to_float() + 45.0)
				_changed()
			"Revert":
				_reset()
			"Unlink", "Remove":
				host.mount_requested.emit(key.to_lower(), selected_id, {})
			"Apply":
				host.mount_requested.emit("edit" if selected_id else "attach", selected_id, _spec())
		return
	_changed()


func _changed() -> void:
	_changes = true
	_refresh()


func _refresh() -> void:
	ghosts = []
	var message := ""
	var display := _source
	var ready := false
	var grouped: bool = _current.get("link", 0) > 0
	if _index < 0:
		message = "Add a stage in the editor to provide a socket."
	elif _changes:
		var spec := _spec()
		if spec.is_empty():
			message = "Enter numeric offsets and a whole number of copies."
		elif not _unchanged(spec):
			var proposal := Fittings.mount(_source, _index, spec) if not selected_id else \
				Fittings.modify(_source, selected_id, "edit", spec)
			if not proposal.ok:
				message = proposal.reason
			elif not Yard.valid(proposal.draft):
				message = "These coordinates cannot be represented."
			else:
				ready = true
				display = proposal.draft
				for p in Assembly.parts(display.stages[_index]):
					if p.id in proposal.affected:
						p.y_m += _base
						if p.id == selected_id:
							ghosts.push_front(p)
						else:
							ghosts.append(p)
	_report = Assembly.review(display)
	if message.is_empty() and not _report.warnings.is_empty():
		message = _report.warnings[0] + ". Check clearance."
	if message.is_empty():
		if ready:
			message = "Preview only. Drag a ghost to turn or slide it. Confirm to fit the group."
		elif grouped:
			message = "Edits and removal affect all linked copies. Unlink to change this one."
		else:
			message = "Choose a socket or drag the installed fitting to preview a move."
	_text.Notice.text = message
	_text.Notice.add_theme_color_override("font_color", UI.SUN if not _report.warnings.is_empty() else UI.SUB)
	_text.Title.text = "Kit %02d" % selected_id if selected_id else "New fitting"
	_text.Order.text = "Linked symmetry" if grouped else ("Independent" if selected_id else "Symmetry")
	_text.Stage.text = "Stage %02d" % (_index + 1) if _index >= 0 else "Bare pod"
	_text.Mounted.text = "%d installed" % _members().size()
	var kit: Dictionary = Assembly.PARTS[part]
	_text.Detail.text = "%d kg    /    %d kg fuel    /    %.0f kN" % [
		kit.dry_kg, kit.fuel_kg, kit.thrust_n * 0.001]
	_fields.Count.editable = selected_id == 0 and symmetry == "radial"
	for id in ["single", "mirror", "radial"]:
		_buttons[id].disabled = selected_id > 0 and symmetry != id
	_buttons.PrevStage.disabled = _index <= 0
	_buttons.NextStage.disabled = _index < 0 or _index + 1 >= _source.stages.size()
	_buttons.PrevKit.disabled = _members().is_empty()
	_buttons.NextKit.disabled = _members().is_empty()
	_buttons.Clone.disabled = selected_id == 0
	_buttons.Unlink.disabled = not grouped
	_buttons.Remove.disabled = selected_id == 0
	_buttons.Remove.text = "Remove group" if grouped else "Remove"
	_buttons.Apply.text = "Attach" if not selected_id else ("Apply to group" if grouped else "Apply")
	_buttons.Apply.disabled = not ready
	for id in _buttons:
		var active: bool = id in [socket, part, symmetry, "Apply"]
		UI.paint(_buttons[id], SEA if active else DIM, UI.DARK if active else UI.TEXT)
	_metrics()
	host.preview_ghosts(ghosts)
	queue_redraw()


# Round once at display precision to avoid negative zero at balanced mounts.
func _one(value: float) -> String:
	return "%.1f" % (round(value * 10.0) / 10.0 + 0.0)


func _metrics() -> void:
	var row: Dictionary = _report.stages[_index] if _index >= 0 else {}
	var cutoff := cut_off and not row.is_empty()
	var target: Dictionary = row.burnout if cutoff else row.get("wet", _report.wet)
	var loads: Dictionary = row.cut_off if cutoff else row
	var force: float = row.get("force_n", 0)
	var label := "Preview" if not ghosts.is_empty() else "As built"
	_text.Review.text = label + (" at cut-off" if cutoff else " at ignition")
	var data := [["Final mass" if cutoff else "Wet mass", "%.1f kg" % target.kg],
		["Axial thrust", "%.2f kN" % (force * 0.001)],
		["Deck TWR", "%.3f" % (force / (target.kg * Yard.GRAVITY))],
		["Torque X", _one(loads.get("torque_x_nm", 0)) + " N m"],
		["Torque Z", _one(loads.get("torque_z_nm", 0)) + " N m"],
		["Top load", "%.2f kN" % (loads.get("interface_n", 0) * 0.001)]]
	for i in data.size():
		_text["L" + str(i)].text = data[i][0]
		_text["R" + str(i)].text = data[i][1]
	_text.Centre.text = "X %.2f   Y %.2f   Z %.2f" % [
		snappedf(target.x_m, 0.01) + 0.0, target.y_m - row.get("base_m", 0), snappedf(target.z_m, 0.01) + 0.0]
	for i in 9:
		var key := "i" + "xyz"[mini(i / 3, i % 3)] + "xyz"[maxi(i / 3, i % 3)] + "_kgm2"
		_text["I" + str(i)].text = _one(target[key])
	for key in ["Ignition", "CutOff"]:
		var active: bool = (key == "CutOff") == cutoff
		_buttons[key].disabled = row.is_empty()
		UI.paint(_buttons[key], SEA if active else DIM, UI.DARK if active else UI.TEXT)
	_text.Reading0.text = "—"
	_text.Reading1.text = "—"
	_text.Reading2.text = "—"
	if not row.is_empty():
		var id: int = selected_id if ghosts.is_empty() else ghosts[0].id
		for mount in loads.mounts:
			if mount.id == id:
				_text.Reading0.text = "%.2f kN" % (mount.force_n * 0.001)
		_text.Reading1.text = "%.1f kg" % (row.burnout.kg - row.retained_kg)
		_text.Reading2.text = "%.1f kg" % row.retained_kg


func _locations() -> Array:
	if not ghosts.is_empty():
		return ghosts
	for p in host.layout.hardware:
		if p.id == selected_id:
			return [p]
	return []


func ghost_point() -> Vector2:
	var locations := _locations()
	if locations.is_empty():
		return Vector2.ZERO
	return _point(locations[0])


func _point(p: Dictionary) -> Vector2:
	return host.camera.unproject_position(Vector3(p.x_m, p.y_m, p.z_m))


func begin(at: Vector2) -> bool:
	for key in socket_marks:
		if socket_marks[key].distance_to(at) <= 16.0:
			socket = key
			_changed()
			return true
	var positions := _locations()
	for p in positions:
		if host.camera.is_position_behind(Vector3(p.x_m, p.y_m, p.z_m)) or _point(p).distance_to(at) > 23.0:
			continue
		_hand = -1.0 if p.mirror != positions[0].mirror else 1.0
		_start = at
		_first_angle = _fields.Angle.text.to_float()
		_first_slide = _fields.Slide.text.to_float()
		dragging = true
		return true
	return false


func move(at: Vector2, metres_per_pixel: float) -> void:
	var delta := at - _start
	_fields.Angle.text = String.num(_first_angle + _hand * delta.x * 0.6, 3)
	_fields.Slide.text = String.num(_first_slide - delta.y * metres_per_pixel, 4)
	_changed()


func _tag(at: Vector2, title: String, color: Color) -> void:
	var width := ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_style_box(UI.box(Color("051929ed"), 5), Rect2(at - Vector2(6, 17), Vector2(width + 12, 24)))
	draw_string(ThemeDB.fallback_font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)


func _draw() -> void:
	socket_marks.clear()
	if _index < 0 or _report.is_empty() or not host.camera:
		return
	var stage: Dictionary = _source.stages[_index]
	var angle := deg_to_rad(_fields.Angle.text.to_float())
	if not is_finite(angle):
		return
	# Offset the pick heads away from the hull. Each line terminates at the
	# actual socket, including any camera pan and exploded tank displacement.
	var axis := Vector3(sin(angle), 0, cos(angle))
	for key in Assembly.SOCKETS:
		var y := _base + Assembly.socket_height(stage, key)
		var pin := axis * Assembly.core_radius(stage) + Vector3.UP * y
		if host.camera.is_position_behind(pin):
			continue
		var point: Vector2 = host.camera.unproject_position(pin)
		var head := Vector2(point.x - 156, point.y)
		if head.x < 343 or head.y < 67 or head.y > 698:
			continue
		socket_marks[key] = head
		var c := SEA if socket == key else UI.SUB
		draw_line(point, head, c, 1.3, true)
		draw_circle(point, 3.2, c)
		draw_circle(head, 11, BG)
		draw_arc(head, 10, 0, TAU, 28, c, 1.6, true)
		if key == socket:
			draw_circle(head, 5, c)
		_tag(head - Vector2(68, -5), key.capitalize(), c)
	var index := 0
	for p in _locations():
		if host.camera.is_position_behind(Vector3(p.x_m, p.y_m, p.z_m)):
			continue
		var point := _point(p)
		if not Rect2(304, 62, 592, 625).has_point(point):
			continue
		draw_arc(point, 13, 0, TAU, 32, SEA, 1.7, true)
		if index == 0:
			draw_line(point + Vector2(14, 0), point + Vector2(43, 0), SEA, 1.4, true)
			_tag(point + Vector2(46, 5), "Drag", SEA)
		index += 1
	var row: Dictionary = _report.stages[_index]
	var target: Dictionary = row.burnout if cut_off else row.wet
	var centre := Vector3(target.x_m, host.display_height(target.y_m), target.z_m)
	if not host.camera.is_position_behind(centre):
		var origin: Vector2 = host.camera.unproject_position(centre)
		if Rect2(278, 63, 559, 641).has_point(origin):
			draw_circle(origin, 6, UI.SUN)
			var offset := -47 if origin.y > 119 else 47
			draw_line(origin, origin + Vector2(134, offset), UI.SUN, 1.3, true)
			_tag(origin + Vector2(135, offset + 5), "Mass centre", UI.SUN)
	var at := Vector2(329, 694)
	_tag(at, "Drag a fitting to turn and slide    /    Click a socket to relocate    /    Wheel to zoom", UI.TEXT)
