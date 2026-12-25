extends Control
## Release console between the common navigation bar and the window edge.
## Only the host advances time and sends commands to the physical vehicle.

signal command_requested(id: String, value: float)
signal advance(seconds: float)
signal flight()

const UI = preload("res://client/program/palette.gd")
const Flight = preload("res://client/flight_art/view.gd")
const Release = preload("res://core/separation/release.gd")
const Scope = preload("res://client/separation/scope.gd")
const BG := Color("071829f5")
const DIM := Color("18384e")
const FIELD := Color("0d263b")

var art := Flight.new()
var scope := Scope.new()
var selected_id := 0
var tracking := false
var focus := 0
var linked := false
var ship
var _items := []
var _stage := 0
var _text := {}
var _buttons := {}
var _speed := LineEdit.new()
var _was_loaded := false


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_STOP
	art.name = "Vehicle"
	add_child(art)
	art.camera_tapped.connect(_pick)
	scope.name = "Telemetry"
	scope.host = self
	scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope.size = size
	_panel(Rect2(14, 86, 275, 570))
	_panel(Rect2(954, 86, 312, 570))
	_panel(Rect2(14, 670, 1252, 116))
	_panel(Rect2(344, 88, 584, 39))
	add_child(scope)
	_label("Subject", Rect2(350, 89, 572, 36), 16, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_label("Title", Rect2(30, 95, 247, 37), 24, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT, "Separation")
	_label("Stage", Rect2(30, 137, 244, 22), 14, UI.SEA)
	_button("Prev", "‹", Rect2(28, 167, 35, 38), 23)
	_label("Selected", Rect2(64, 167, 173, 38), 16, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_button("Next", "›", Rect2(238, 167, 35, 38), 23)
	_button("Single", "Single", Rect2(29, 215, 117, 34))
	_button("Linked", "Linked", Rect2(154, 215, 119, 34))
	for i in 3:
		_label("Metric" + str(i), Rect2(30, 261 + i * 27, 128, 24), 14, UI.SUB, HORIZONTAL_ALIGNMENT_LEFT,
			["Release mass", "Fuel aboard", "Thrust after"][i])
		_label("Value" + str(i), Rect2(153, 261 + i * 27, 120, 24), 15, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_button("Release", "Release now", Rect2(29, 353, 143, 43), 16)
	_button("Queue", "+ Queue", Rect2(179, 353, 94, 43), 15)
	_label("Sequence", Rect2(30, 416, 162, 34), 18, UI.TEXT)
	_button("Clear", "Clear", Rect2(199, 416, 74, 34), 14)
	for i in 3:
		_label("Entry" + str(i), Rect2(29, 462 + i * 32, 244, 29), 15, UI.SEA if i == 0 else UI.SUB)
	_label("Guide", Rect2(29, 548, 244, 36), 13, UI.SUB)
	_button("Fire", "Fire next", Rect2(29, 592, 244, 46), 17)
	_label("Recovery", Rect2(973, 95, 188, 37), 23, UI.TEXT, HORIZONTAL_ALIGNMENT_LEFT, "Recovery")
	_label("Number", Rect2(1157, 100, 91, 29), 15, UI.SEA, HORIZONTAL_ALIGNMENT_RIGHT)
	_button("PrevFragment", "‹", Rect2(971, 142, 35, 35), 23)
	_label("Fragment", Rect2(1009, 142, 199, 35), 17, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_button("NextFragment", "›", Rect2(1214, 142, 35, 35), 23)
	_label("Body", Rect2(1127, 193, 124, 26), 15, UI.SEA)
	_label("Phase", Rect2(1127, 222, 125, 29), 17, UI.TEXT)
	_label("Altitude", Rect2(1127, 258, 124, 30), 19, UI.TEXT)
	_label("Bearing", Rect2(1127, 289, 124, 25), 14, UI.SUB)
	for i in 5:
		_label("Unit" + str(i), Rect2(973, 340 + i * 28, 138, 25), 14, UI.SUB)
		_label("Data" + str(i), Rect2(1102, 340 + i * 28, 145, 25), 15, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_button("Track", "Track part", Rect2(972, 494, 135, 42))
	_button("Canopy", "Canopy", Rect2(1115, 494, 133, 42))
	_label("Summary", Rect2(973, 554, 275, 27), 15, UI.SUB)
	_label("Recovered", Rect2(973, 584, 275, 34), 20, UI.SEA)
	_label("Note", Rect2(973, 618, 275, 23), 13, UI.SUB)
	_label("Eject", Rect2(30, 682, 188, 28), 14, UI.SUB, HORIZONTAL_ALIGNMENT_LEFT, "Eject speed   ·   m/s")
	_speed.name = "Speed"
	_speed.position = Vector2(30, 720)
	_speed.size = Vector2(94, 46)
	_speed.select_all_on_focus = true
	_speed.add_theme_font_size_override("font_size", 17)
	_speed.add_theme_color_override("font_color", UI.TEXT)
	for style in ["normal", "focus"]:
		var shape := UI.box(FIELD, 7, UI.SEA if style == "focus" else UI.EDGE)
		shape.content_margin_left = 10
		_speed.add_theme_stylebox_override(style, shape)
	_speed.text_submitted.connect(func(_value: String): _press("Set"))
	add_child(_speed)
	_button("Set", "Set", Rect2(132, 720, 65, 46))
	_label("Arm", Rect2(224, 682, 174, 28), 14, UI.SUB, HORIZONTAL_ALIGNMENT_LEFT, "Future releases")
	_button("RecoveryMode", "Auto canopy", Rect2(224, 720, 157, 46))
	_label("Clock", Rect2(412, 682, 444, 28), 14, UI.SUB)
	for i in 5:
		var step: int = [1, 5, 60, 300, 1000][i]
		_button("Advance" + str(step), "+ %d s" % step, Rect2(412 + 118 * i, 720, 109, 46), 16)
	_button("Flight", "Return to flight", Rect2(1038, 705, 207, 61), 18)
	_buttons.Release.tooltip_text = "Release this selection immediately"
	_buttons.Queue.tooltip_text = "Add the selection to the end of the sequence"
	_buttons.Fire.tooltip_text = "Release exactly one queued instruction"
	_buttons.Linked.tooltip_text = "Release every kit sharing this edit link"
	_buttons.RecoveryMode.tooltip_text = "Arm or disarm canopies on newly released hardware"
	_buttons.Track.tooltip_text = "Move the camera between the carrier and the selected recovery body"
	_buttons.Canopy.tooltip_text = "Arm or cut the selected body's canopy"
	if ship:
		present(ship)


func _panel(rect: Rect2) -> void:
	var plate := UI.panel(self, rect, BG)
	plate.mouse_filter = Control.MOUSE_FILTER_STOP


func _label(key: String, rect: Rect2, font: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, copy := "") -> void:
	_text[key] = UI.text(self, rect, copy, font, color)
	_text[key].horizontal_alignment = align


func _button(key: String, copy: String, rect: Rect2, font := 15) -> void:
	_buttons[key] = UI.button(self, key, rect, copy, _press.bind(key), false, font)


func _active(key: String, selected: bool, color := UI.SEA) -> void:
	UI.paint(_buttons[key], color if selected else DIM, UI.DARK if selected else UI.TEXT)


func _chosen() -> Dictionary:
	for item in _items:
		if item.id == selected_id:
			return item
	return {}


func _turn(offset: int) -> void:
	var choices := [0]
	for item in _items:
		choices.append(item.id)
	selected_id = choices[posmod(choices.find(selected_id) + offset, choices.size())]
	linked = false


func _press(key: String) -> void:
	if not ship:
		return
	var s: Dictionary = ship.state
	match key:
		"Flight":
			flight.emit()
			return
		"Prev", "Next": _turn(-1 if key == "Prev" else 1)
		"Single", "Linked": linked = key == "Linked"
		"Queue", "Release":
			var id := "release_group" if linked else ("release" if selected_id else "stage")
			if key == "Queue":
				id = "queue_group" if linked else ("queue_kit" if selected_id else "queue_stage")
			command_requested.emit(id, selected_id)
		"Fire": command_requested.emit("next_release", 0.0)
		"Clear": command_requested.emit("clear_releases", 0.0)
		"NextFragment", "PrevFragment":
			focus = posmod(focus + (1 if key == "NextFragment" else -1), s.fragments.size())
		"Track": tracking = not tracking
		"Canopy": command_requested.emit("fragment_chute", focus + 1)
		"RecoveryMode": command_requested.emit("recovery", 0.0 if s.recovery_armed else 1.0)
		"Set":
			_speed.release_focus()
			if _speed.text.is_valid_float() and _speed.text.to_float() >= 0.0 and is_finite(_speed.text.to_float()):
				command_requested.emit("eject_speed", _speed.text.to_float())
			_speed.text = String.num(ship.state.eject_mps, 5)
		_:
			if key.begins_with("Advance"):
				advance.emit(float(key.trim_prefix("Advance")))
	present(ship)


func present(vehicle) -> void:
	if not vehicle:
		return
	var changed: bool = ship != vehicle
	ship = vehicle
	if not is_node_ready():
		return
	var s: Dictionary = ship.state
	if changed or not _was_loaded:
		focus = 0
		linked = false
		tracking = false
		selected_id = 0
		art.set_camera(12.0, 1.0)
		_speed.text = String.num(s.eject_mps, 5)
	var cursor := Release.pending(s)
	_stage = cursor.stage
	_items = Release.targets(s, _stage, cursor.used)
	if (changed or not _was_loaded) and not _items.is_empty():
		selected_id = _items[0].id
	if _chosen().is_empty():
		selected_id = 0
		linked = false
	if s.fragments.is_empty():
		tracking = false
	focus = clampi(focus, 0, maxi(0, s.fragments.size() - 1))
	_was_loaded = true
	art.set_design(s.design)
	art.tracking = focus + 1 if tracking else 0
	art.present(s)
	_release(s)
	_recovery(s)
	_text.Clock.text = "Advance fleet time    /    " + UI.clock(ship.fragment_time())
	_buttons.RecoveryMode.text = "Auto canopy" if s.recovery_armed else "No canopy"
	_active("RecoveryMode", s.recovery_armed)
	_active("Flight", true)
	var subject: String = s.design.get("name", "Carrier")
	var phase: String = s.phase.capitalize()
	if tracking:
		subject = "Track  %02d    /    %s" % [focus + 1, s.fragments[focus].name]
		phase = _status(s.fragments[focus])
	_text.Subject.text = subject + "    •    " + phase + "    •    " + UI.clock(ship.fragment_time())
	scope.queue_redraw()


func _release(s: Dictionary) -> void:
	var has_stage: bool = _stage < s.design.stages.size()
	var future: bool = _stage != s.stage
	var selected := _chosen()
	var stage := Release.effective(s, _stage)
	# The live button always executes against the actual stack. For a later
	# stage only the queue is available, so preview its scheduled state.
	var targets := _items if future else Release.targets(s, _stage)
	if future and has_stage and not s.release_queue.is_empty():
		var used: Dictionary = Release.pending(s).used
		stage = stage.duplicate()
		for p in Release.targets(s, _stage):
			if used.has(p.id):
				stage.dry_kg -= p.dry_kg
				stage.fuel_kg -= p.fuel_kg
				stage.thrust_n -= p.thrust_n
	var thrust := 0.0
	var dry := 0.0
	var fuel := 0.0
	var amount := 0
	var group: int = selected.get("group", 0)
	if not group:
		linked = false
	if has_stage:
		var title := "QUEUE STAGE" if future else "ACTIVE STAGE"
		_text.Stage.text = "%s   %02d   /   %02d" % [title, _stage + 1, s.design.stages.size()]
		_text.Selected.text = "Whole stage" if not selected_id else "%s  #%d" % [selected.name, selected_id]
		if not selected_id:
			dry = stage.dry_kg
			fuel = stage.fuel_kg if future else s.stage_fuel_kg
			if _stage + 1 < s.design.stages.size():
				thrust = s.design.stages[_stage + 1].thrust_n
		else:
			thrust = stage.thrust_n
			for p in targets:
				if p.id == selected_id or (linked and group == p.group):
					thrust -= p.thrust_n
					dry += p.dry_kg
					fuel += p.fuel_kg
					amount += 1
	else:
		_text.Stage.text = "QUEUE COMPLETE" if not s.release_queue.is_empty() else "PAYLOAD"
		_text.Selected.text = "No more stages"
	_text.Metric0.text = "Queued mass" if future else "Release mass"
	_text.Value0.text = "%.1f kg" % (dry + fuel)
	_text.Value1.text = "%.1f kg" % fuel
	_text.Value2.text = "%.1f kN" % (thrust * 0.001)
	_buttons.Linked.text = "Linked ×%d" % amount if linked else "Linked"
	_buttons.Linked.disabled = not group
	_buttons.Single.disabled = not selected_id
	_buttons.Prev.disabled = _items.is_empty()
	_buttons.Next.disabled = _items.is_empty()
	_buttons.Release.disabled = not has_stage or future
	_buttons.Queue.disabled = not has_stage
	_buttons.Clear.disabled = s.release_queue.is_empty()
	_buttons.Fire.disabled = s.release_queue.is_empty()
	_text.Sequence.text = "Sequence  %02d" % s.release_queue.size()
	for i in 3:
		var label: Label = _text["Entry" + str(i)]
		label.text = ("%02d    %s" % [i + 1, s.release_queue[i].name]) if i < s.release_queue.size() else ""
	if s.release_queue.is_empty():
		_text.Entry0.text = "No releases queued"
		_text.Entry1.text = "Select a kit or stage above."
		_text.Entry2.text = "Use + Queue to add a step."
	_text.Guide.text = ("+%d more   /   " % (s.release_queue.size() - 3) if s.release_queue.size() > 3 else "") + "One press releases one step"
	_active("Single", not linked)
	_active("Linked", linked)
	_active("Release", true, UI.SUN)
	_active("Fire", true)


func _status(f: Dictionary) -> String:
	return {"landed": "Recovered", "crashed": "Impact", "orbit": "In orbit",
		"coast": "Coasting", "descent": "Under chute", "reentry": "Returning"}.get(f.phase, "Free")


func _recovery(s: Dictionary) -> void:
	var seen: int = s.fragments.size()
	var f: Dictionary = s.fragments[focus] if seen else {}
	var landed: bool = seen and f.phase in ["landed", "crashed"]
	_text.Number.text = "%02d / %02d" % [focus + 1 if seen else 0, seen]
	_text.Fragment.text = f.name if seen else "Carrier"
	_text.Body.text = f.primary.to_upper() if seen else "VELA"
	_text.Phase.text = _status(f) if seen else s.phase.capitalize()
	_text.Phase.add_theme_color_override("font_color", UI.RED if seen and f.phase == "crashed" else UI.TEXT)
	_text.Altitude.text = UI.distance(f.altitude_m if seen else s.altitude_m)
	_text.Bearing.text = "%.2f° east" % fposmod(rad_to_deg(f.angle_rad if seen else s.angle_rad), 360.0)
	var total := 0.0
	var recovered := 0
	var lost := 0
	for body in s.fragments:
		if body.phase == "landed":
			recovered += 1
			total += body.mass_kg
		elif body.phase == "crashed":
			lost += 1
	var stats := [["Mass", "%.1f kg" % (f.mass_kg if seen else s.mass_kg)],
		["Fuel retained", "%.1f kg" % (f.fuel_kg if seen else s.fuel_kg)],
		["Impact speed" if landed else "Vertical speed",
			"%.2f m/s" % (f.impact_mps if landed else (f.vertical_mps if seen else s.vertical_mps))],
		["Peak pressure", "%.2f kPa" % ((f.peak_pressure_pa if seen else s.peak_pressure_pa) * 0.001)],
		["Released at" if seen else "Local time", UI.clock(f.release_s if seen else s.elapsed_s)]]
	for i in stats.size():
		_text["Unit" + str(i)].text = stats[i][0]
		_text["Data" + str(i)].text = stats[i][1]
	_text.Summary.text = "%d safe    /    %d lost    /    %d flying" % [recovered, lost, seen - recovered - lost]
	_text.Recovered.text = "%.1f kg recovered" % total
	_text.Note.text = "Includes fuel at contact" if seen else "Released hardware appears here"
	_buttons.PrevFragment.disabled = seen < 2
	_buttons.NextFragment.disabled = seen < 2
	_buttons.Track.disabled = not seen
	_buttons.Track.text = "View carrier" if tracking else "Track part"
	_buttons.Canopy.disabled = not seen or landed or f.primary != "vela"
	_buttons.Canopy.text = ("Cut canopy" if f.parachute else "Disarm") if seen and f.armed else "Arm canopy"
	_active("Track", true)
	_active("Canopy", seen and f.armed, UI.SUN)


func point(id: int) -> Vector2:
	if not art.rig.kits.has(id):
		return Vector2.ZERO
	var actor: Node3D = art.rig.kits[id].node
	if not actor.is_visible_in_tree() or art.camera.is_position_behind(actor.global_position):
		return Vector2.ZERO
	return art.camera.unproject_position(actor.global_position)


func _pick(at: Vector2) -> void:
	if tracking or not ship or not is_visible_in_tree():
		return
	var nearest := 24.0
	for p in _items:
		var spot := point(p.id)
		if spot == Vector2.ZERO:
			continue
		var deviation := at.distance_to(spot)
		if deviation < nearest:
			nearest = deviation
			selected_id = p.id
			linked = false
	present(ship)
