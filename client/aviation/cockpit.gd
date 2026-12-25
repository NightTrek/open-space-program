extends Control
## The host owns the fleet, world clock, saves and financial transactions.
## While visible this page alone flies the selected airframe.
const UI = preload("res://client/program/palette.gd")
const AirArt = preload("res://client/air_art/view.gd")
const Aircraft = preload("res://core/aviation/aircraft.gd")
const Instruments = preload("res://client/aviation/instruments.gd")
const Lever = preload("res://client/aviation/lever.gd")

signal advanced(seconds: float)
signal changed()
signal request(action: String)

const BUTTON_KEYS := {KEY_L: "Guide", KEY_H: "Easy", KEY_M: "Manual", KEY_V: "Divert",
	KEY_B: "Brake", KEY_G: "Gear", KEY_F: "Flaps", KEY_C: "Camera", KEY_SPACE: "Play",
	KEY_BRACKETLEFT: "TrimDown", KEY_BRACKETRIGHT: "TrimUp", KEY_Z: "Full",
	KEY_X: "Cut", KEY_MINUS: "Less", KEY_EQUAL: "More", KEY_PLUS: "More"}
const STICK := {
	"elevator": [KEY_W, KEY_S], "aileron": [KEY_A, KEY_D], "rudder": [KEY_Q, KEY_E]}
const TABS := ["Controls", "Targets", "Drills"]
# Work per physics callback. A jump can span any number of callbacks.
const CHUNK_SECONDS := 3.0
const CYAN := Color("183e49")

var aircraft: Aircraft
var art := AirArt.new()
var paused := true
var speed_scale := 1.0
var pending_seconds := 0.0
# Optional host predicate. The selected plane cannot certify the rest of the world.
var can_skip := Callable()
var _panel := Instruments.new()
var _buttons := {}
var _labels := {}
var _entries := {}
var _levers := {}
var _tabs := {}
var _tab := "Controls"
var _held := {}
var _trim := {}
var _notice := ""
var _event := ""
var _fleet_index := 0
var _fleet_size := 1


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	_instruments()
	_controls()
	_timeline()
	_select_tab(_tab)
	visibility_changed.connect(_visibility)
	_sync_fields()
	refresh()


func bind_aircraft(model: Aircraft) -> void:
	_release_stick()
	aircraft = model
	paused = true
	pending_seconds = 0.0
	_notice = ""
	_event = ""
	if is_node_ready():
		_sync_fields()
		refresh()


func set_fleet(index: int, count: int) -> void:
	_fleet_index = index
	_fleet_size = count
	if is_node_ready():
		_labels.Fleet.text = "Petrel   %02d / %02d" % [index + 1, count]


func set_paused(value: bool) -> void:
	paused = value
	pending_seconds = 0.0
	refresh()


func set_notice(copy: String) -> void:
	_notice = copy
	refresh()


func _button(id: String, x: int, y: int, width: int, copy: String, height := 36, font := 15) -> Button:
	var b := UI.button(self, id, Rect2(x, y, width, height), copy, _act.bind(id), false, font)
	_buttons[id] = b
	return b


func _label(id: String, x: int, y: int, w: int, h: int, font := 15, ink := UI.TEXT, right := false) -> Label:
	var label := UI.text(self, Rect2(x, y, w, h), "", font, ink, right)
	label.name = id
	_labels[id] = label
	return label


func _field(id: String, rect: Rect2, initial: String, submit: String) -> void:
	var box := LineEdit.new()
	box.name = id
	box.position = rect.position
	box.size = rect.size
	box.text = initial
	box.select_all_on_focus = true
	box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_theme_font_size_override("font_size", 16)
	box.add_theme_color_override("font_color", UI.TEXT)
	box.add_theme_stylebox_override("normal", UI.box(UI.DARK, 6, UI.EDGE))
	box.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, 6, UI.SEA))
	box.text_submitted.connect(func(_value: String): _act(submit))
	box.focus_entered.connect(_release_stick)
	add_child(box)
	_entries[id] = box


func _instruments() -> void:
	UI.panel(self, Rect2(18, 88, 270, 566))
	_button("Prev", 32, 100, 34, "‹", 34, 24).tooltip_text = "Previous aircraft"
	_button("Next", 240, 100, 34, "›", 34, 24).tooltip_text = "Next aircraft"
	_label("Fleet", 69, 100, 168, 34, 19).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.position = Vector2(34, 145)
	_panel.size = Vector2(238, 372)
	add_child(_panel)
	for i in 4:
		var y := 148 + 26 * i
		UI.text(self, Rect2(148, y, 56, 23), ["HDG", "Pitch", "Bank", "Load"][i], 14, UI.SUB)
		_label(["HeadingValue", "Pitch", "Bank", "Load"][i], 198, y, 75, 23, 15, UI.TEXT, true)
	UI.text(self, Rect2(34, 260, 113, 20), "AIR  /  m/s", 13, UI.SUB)
	UI.text(self, Rect2(153, 260, 119, 20), "ALTITUDE  /  m", 13, UI.SUB, true)
	_label("Air", 33, 278, 115, 36, 27)
	_label("Altitude", 148, 278, 125, 36, 27, UI.TEXT, true)
	_label("Ground", 34, 316, 122, 23, 14, UI.SUB)
	_label("Climb", 151, 316, 121, 23, 14, UI.SUB, true)
	_label("StallSpeed", 34, 341, 124, 23, 14, UI.SUN)
	_label("Alpha", 151, 341, 121, 23, 14, UI.SUN, true)
	_label("Destination", 34, 375, 131, 28, 17, UI.SEA)
	_label("Bearing", 150, 375, 122, 28, 14, UI.TEXT, true)
	for i in 3:
		var y := 522 + 26 * i
		UI.text(self, Rect2(34, y, 90, 23), ["Fuel", "Supplies", "Lab module"][i], 14, UI.SUB)
		_label(["Fuel", "Cargo", "Lab"][i], 114, y, 158, 23, 15, UI.TEXT, true)
	_button("Desk", 32, 608, 109, "Desk", 34)
	_button("New", 149, 608, 125, "New flight", 34)


func _controls() -> void:
	UI.panel(self, Rect2(950, 88, 312, 566))
	_label("Title", 968, 100, 144, 36, 20).text = "Flight deck"
	_button("Camera", 1113, 100, 131, "Chase   C", 34, 14).tooltip_text = "Change camera · C\nDrag to look, scroll to zoom, double-click to reset"
	for i in 3:
		var x := 968 + 94 * i
		var mode: String = ["Guide", "Easy", "Manual"][i]
		_button(mode, x, 146, 88, mode, 38).tooltip_text = [
			"Fly to the selected deck · L", "Hold altitude, heading and airspeed · H", "Take direct control · M"][i]
		var route: String = ["Divert", "Return", "Deliver"][i]
		_button(route, x, 192, 88, route).tooltip_text = [
			"Divert to the alternate deck · V", "Fly back to the home deck", "Hand over supplies at the current deck"][i]
		_button(TABS[i], x, 245, 88, TABS[i], 36, 14)
	var start := get_child_count()
	_manual_panel()
	_tabs.Controls = get_children().slice(start)
	start = get_child_count()
	_target_panel()
	_tabs.Targets = get_children().slice(start)
	start = get_child_count()
	_drill_panel()
	_tabs.Drills = get_children().slice(start)


func _manual_panel() -> void:
	for item in [["Throttle", 292, "Throttle", "− / +"], ["Elevator", 402, "Pitch", "W / S"],
		["Aileron", 455, "Roll", "A / D"], ["Rudder", 508, "Yaw", "Q / E"]]:
		var lever := Lever.new()
		lever.name = item[0]
		lever.position = Vector2(968, item[1])
		lever.size = Vector2(276, 49)
		lever.caption = item[2]
		lever.shortcut = item[3]
		lever.centered = item[0] != "Throttle"
		lever.tooltip_text = "Drag to hold a setting. Double-click to zero. Arrow keys for fine control."
		var axis: String = item[0].to_lower()
		lever.moved.connect(_set_axis.bind(axis))
		_levers[axis] = lever
		add_child(lever)
	for i in 3:
		var x := 968 + 94 * i
		var actuator: String = ["Brake", "Gear", "Flaps"][i]
		_button(actuator, x, 349, 88, actuator, 39, 13).tooltip_text = [
			"Wheel brakes · B", "Landing gear · G", "Approach flaps · F"][i]
		_button(["TrimDown", "Center", "TrimUp"][i], x, 568, 88, ["Trim −", "Center", "Trim +"][i], 36, 14).tooltip_text = [
			"Nose down trim · [", "Center pitch, roll and yaw", "Nose up trim · ]"][i]
	UI.text(self, Rect2(968, 613, 276, 26), "Z  full     X  cut     [  ]  pitch trim", 14, UI.SUB)


func _target_panel() -> void:
	_button("DeckPrev", 968, 298, 36, "‹", 34, 24)
	_button("DeckNext", 1208, 298, 36, "›", 34, 24)
	_label("DeckName", 1007, 298, 198, 34, 17, UI.SEA).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label("Course", 968, 340, 276, 24, 14, UI.SUB)
	for row in 2:
		var y := 382 + row * 137
		var labels := ["Alt · m", "Track · °", "Air · m/s"] if row == 0 else ["Wind X", "Wind Y", "Wind Z"]
		var fields := ["Height", "Heading", "Speed"] if row == 0 else ["WindX", "WindY", "WindZ"]
		var action := "SetHold" if row == 0 else "SetWind"
		for i in 3:
			var x := 968 + 94 * i
			UI.text(self, Rect2(x, y, 88, 22), labels[i], 14, UI.SUB)
			_field(fields[i], Rect2(x, y + 26, 88, 38), "", action)
		_button(action, 968, y + 73, 276, "Hold targets" if row == 0 else "Set wind in m/s", 38)


func _drill_panel() -> void:
	for i in 6:
		var x := 968 + (i % 2) * 142
		var y := 298 + floori(i / 2.0) * 47
		_button(["Stall", "Power", "Glide", "Water", "Jettison", "Recover"][i],
			x, y, 134, ["Stall drill", "Engine off", "Glide", "Land on sea", "Drop lab", "Rescue cargo"][i], 39, 14)
	_buttons.Jettison.tooltip_text = "Jettison the research module permanently. Supplies stay aboard."
	_buttons.Recover.tooltip_text = "Transfer supplies to sea rescue when floating"
	UI.paint(_buttons.Jettison, Color("492a26"), UI.RED)
	_button("Secure", 968, 441, 98, "Secure", 36, 14).tooltip_text = "Tie down on a deck or moor on water. Applies the restraint immediately."
	_button("AutoSecure", 1074, 441, 170, "Secure at stop", 36, 14).tooltip_text = "Have the guide secure the aircraft after landing"
	for i in 5:
		var y := 487 + i * 30
		UI.text(self, Rect2(968, y, 133, 24), ["Propellers", "Total mass", "Stall count", "Last contact", "Peak load"][i], 15, UI.SUB)
		_label(["Rpm", "Mass", "Stalls", "Contact", "Peak"][i], 1091, y, 153, 24, 16, UI.TEXT, true)


func _timeline() -> void:
	UI.panel(self, Rect2(18, 666, 1244, 117))
	_label("Clock", 34, 678, 259, 44, 18)
	_button("Play", 302, 679, 95, "Play", 42, 17).tooltip_text = "Play or pause · Space"
	for i in 3:
		var rate: int = [1, 4, 12][i]
		_button("Rate%d" % rate, 409 + 62 * i, 680, 56, "%d×" % rate, 40)
	_field("Rate", Rect2(600, 680, 72, 40), "1", "Rate")
	_entries.Rate.tooltip_text = "Custom playback rate · Enter to apply"
	UI.text(self, Rect2(678, 680, 25, 40), "×", 16, UI.SUB)
	_button("Step", 709, 680, 75, "+ 1 s", 40)
	_button("Skip", 792, 680, 82, "+ 10 s", 40)
	_field("Seconds", Rect2(892, 680, 104, 40), "170", "Jump")
	UI.text(self, Rect2(1003, 680, 55, 40), "sec", 15, UI.SUB)
	_button("Jump", 1046, 679, 198, "Advance time", 42, 16)
	_label("Phase", 34, 733, 258, 32, 16, UI.SEA)
	_label("Notice", 302, 733, 638, 32, 15)
	_label("Event", 938, 733, 306, 32, 15, UI.SUN, true)


func _bound() -> bool:
	return aircraft != null and not aircraft.state.is_empty()


func _sync_fields() -> void:
	if not _bound():
		return
	var s := aircraft.state
	var height: float = s.hold_height_m
	if s.mode != "easy" and s.surface != "air":
		height = s.altitude_m + s.design.cruise_m
	for pair in [["Height", height], ["Speed", s.hold_speed_mps], ["Heading", s.hold_heading_deg],
		["WindX", s.wind_mps[0]], ["WindY", s.wind_mps[1]], ["WindZ", s.wind_mps[2]]]:
		_entries[pair[0]].text = str(snappedf(pair[1], 0.01))


func _select_tab(tab: String) -> void:
	_tab = tab
	for id in TABS:
		for control in _tabs[id]:
			control.visible = id == _tab
		UI.paint(_buttons[id], CYAN if id == _tab else UI.DARK, UI.SEA if id == _tab else UI.SUB)


func _number(id: String) -> float:
	var raw: String = _entries[id].text.strip_edges()
	return raw.to_float() if raw.is_valid_float() else NAN


func _apply_fields(weather: bool) -> void:
	var fields := ["WindX", "WindY", "WindZ"] if weather else ["Height", "Heading", "Speed"]
	var commands := ["wind_x", "wind_y", "wind_z"] if weather else ["height", "heading", "speed"]
	# Stage the set together. A bad third value must not commit the first two.
	var candidate := Aircraft.new()
	candidate.state = aircraft.snapshot()
	for i in 3:
		if not candidate.command(commands[i], _number(fields[i])):
			set_notice(candidate.reason)
			return
	_release_stick()
	for i in 3:
		aircraft.command(commands[i], _number(fields[i]))
	if not weather:
		_entries.Heading.text = str(aircraft.state.hold_heading_deg)
	changed.emit()
	set_notice("Wind updated in local axes." if weather else "Easy flight is holding the selected targets.")


func _act(id: String) -> void:
	if not is_visible_in_tree():
		return
	if not _bound():
		if id in ["Desk", "New", "Next", "Prev"]:
			request.emit(id.to_lower())
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit and is_ancestor_of(focus):
		focus.release_focus()
	var s := aircraft.state
	_notice = ""
	match id:
		"Prev", "Next", "New", "Desk", "Deliver", "Recover", "Jettison":
			_release_stick()
			if id in ["Prev", "Next", "New", "Desk"]:
				set_paused(true)
			request.emit(id.to_lower())
		"Camera":
			art.cycle_camera()
		"Controls", "Targets", "Drills":
			_select_tab(id)
		"Play":
			set_paused(not paused or pending_seconds > 0.0)
		"Jump", "Step", "Skip":
			if id == "Jump" and pending_seconds > 0.0:
				set_paused(true)
			else:
				var duration := _number("Seconds") if id == "Jump" else (1.0 if id == "Step" else 10.0)
				if not is_finite(duration) or duration <= 0.0 or duration - CHUNK_SECONDS == duration:
					set_notice("Enter a positive duration within the clock’s numerical range.")
					return
				paused = true
				pending_seconds = duration
		"Rate1", "Rate4", "Rate12", "Rate":
			var rate := _number("Rate") if id == "Rate" else id.substr(4).to_float()
			if rate <= 0 or not is_finite(rate) or rate / Engine.physics_ticks_per_second == 0:
				set_notice("Enter a positive playback rate.")
				return
			speed_scale = rate
			_entries.Rate.text = str(rate)
		"SetHold", "SetWind":
			_apply_fields(id == "SetWind")
		"DeckPrev", "DeckNext":
			var delta := 1 if id == "DeckNext" else -1
			_command("destination", posmod(s.destination + delta, s.decks.size()))
		"Full", "Cut":
			_command("throttle", 1.0 if id == "Full" else 0.0)
		"Less", "More":
			_command("throttle", clampf(s.throttle + (0.05 if id == "More" else -0.05), 0.0, 1.0))
		"TrimUp", "TrimDown":
			var base: float = _trim.get("elevator", s.elevator)
			_set_axis(clampf(base + (0.025 if id == "TrimUp" else -0.025), -1.0, 1.0), "elevator")
		"Center":
			_release_stick()
			for axis in STICK:
				aircraft.command(axis, 0.0)
			changed.emit()
		"Brake", "Gear", "Flaps":
			var value: float = {"Brake": s.brake, "Gear": s.gear_setting, "Flaps": s.flap_setting}[id]
			_command(id.to_lower(), 0.0 if value >= 0.5 else 1.0)
		"Secure":
			_release_stick()
			_command("release" if s.secured else "secure")
		"AutoSecure":
			_command("auto_secure", float(not s.auto_secure))
		"Stall":
			_command("stall_demo")
		"Power":
			_command("fail" if s.engine_ok else "restart")
		"Guide", "Manual", "Easy", "Return", "Divert", "Glide", "Water":
			_command(id.to_lower())
			if id == "Easy":
				_sync_fields()
				_select_tab("Targets")
			elif id == "Manual":
				_select_tab("Controls")
	refresh()


func _command(id: String, value := 0.0) -> void:
	if id in ["guide", "easy", "return", "divert", "glide", "water", "stall_demo"]:
		_release_stick()
	if aircraft.command(id, value):
		changed.emit()
	else:
		_notice = aircraft.reason


func _set_axis(value: float, axis: String) -> void:
	_notice = ""
	if _trim.has(axis):
		_trim[axis] = value
		_deflect(axis)
	else:
		_command(axis, value)
	refresh()


func _deflect(axis: String) -> void:
	var keys: Array = STICK[axis]
	var shift := int(_held.has(keys[1])) - int(_held.has(keys[0]))
	var base: float = _trim[axis]
	if not _held.has(keys[0]) and not _held.has(keys[1]):
		_trim.erase(axis)
	_command(axis, clampf(base + 0.35 * shift, -1.0, 1.0))


func _release_stick() -> void:
	_held.clear()
	if _trim.is_empty():
		return
	if _bound() and aircraft.state.mode == "manual":
		for axis in _trim:
			aircraft.command(axis, _trim[axis])
		_trim.clear()
		changed.emit()
	else:
		_trim.clear()


func _visibility() -> void:
	if not is_visible_in_tree():
		_release_stick()
		set_paused(true)
	else:
		refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and is_visible_in_tree():
		_release_stick()
		set_paused(true)


func _input(event: InputEvent) -> void:
	if not _bound() or not is_visible_in_tree() or not event is InputEventKey:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		if event.keycode == KEY_ESCAPE and event.pressed:
			focus.release_focus()
			get_viewport().set_input_as_handled()
		return
	var code: Key = event.keycode
	if event.pressed and (event.ctrl_pressed or event.meta_pressed or event.alt_pressed):
		return
	for axis in STICK:
		if code in STICK[axis]:
			get_viewport().set_input_as_handled()
			if event.echo or (not event.pressed and not _held.has(code)):
				return
			if event.pressed:
				if not _trim.has(axis):
					_trim[axis] = aircraft.state[axis]
				_held[code] = true
			else:
				_held.erase(code)
			_notice = ""
			_deflect(axis)
			refresh()
			return
	if BUTTON_KEYS.has(code):
		get_viewport().set_input_as_handled()
		if event.pressed and (not event.echo or code in [KEY_MINUS, KEY_EQUAL, KEY_PLUS, KEY_BRACKETLEFT, KEY_BRACKETRIGHT]):
			_act(BUTTON_KEYS[code])


func _on_event(event: String, elapsed_s: float) -> void:
	_event = "%s   ·   T+ %.2f s" % [event, elapsed_s]


func _physics_process(delta: float) -> void:
	if not is_visible_in_tree() or not _bound() or (paused and pending_seconds <= 0.0):
		return
	var duration := pending_seconds if pending_seconds > 0.0 else delta * speed_scale
	if not is_finite(duration) or duration - CHUNK_SECONDS == duration:
		set_paused(true)
		set_notice("This playback rate exceeds the clock’s numerical precision.")
		return
	var seconds := duration
	if duration > CHUNK_SECONDS:
		# Even when anchored, an inactive aircraft or an orbital event may
		# need the host to continue in small increments.
		if not aircraft.state.secured or not can_skip.is_valid() or not can_skip.call():
			seconds = CHUNK_SECONDS
	pending_seconds = duration - seconds
	aircraft.advance(seconds, _on_event)
	advanced.emit(seconds)
	refresh()


func _highlight(id: String, style: String) -> void:
	var b: Button = _buttons[id]
	if b.get_meta("tone", "") == style:
		return
	b.set_meta("tone", style)
	match style:
		"action": UI.paint(b, UI.SEA, UI.DARK)
		"active": UI.paint(b, CYAN, UI.SEA)
		"caution": UI.paint(b, Color("492a26"), UI.RED)
		"warm": UI.paint(b, UI.SUN, UI.DARK)
		_: UI.paint(b)


func _guidance(s: Dictionary, deck: String) -> String:
	if not _notice.is_empty():
		return _notice
	if s.stalled:
		return s.advisory
	if s.surface == "water" and s.payload_kg > 0.0:
		if _tab == "Drills":
			return "Choose Rescue cargo to hand over the supplies."
		return "Open Drills to rescue the supplies or moor the aircraft."
	if s.surface == "air" and (not s.engine_ok or s.fuel_kg == 0.0):
		return "Engine out. Protect glide speed or choose Glide in Drills."
	if s.surface != "air" and (not s.engine_ok or s.fuel_kg == 0.0):
		return "Fuel exhausted." if s.fuel_kg == 0.0 else "Engine off. Choose Restart in Drills to restore power."
	if s.surface == "air" and s.airspeed_mps < s.stall_speed_mps:
		return s.advisory
	if s.leg == "parked" and s.deck_id == s.decks[s.destination].id and s.payload_kg > 0.0:
		return "On %s. Choose Deliver to hand over the supplies." % deck
	if s.leg == "parked" and s.deck_id != s.decks[0].id and s.delivered_kg > 0:
		return "Supplies delivered. Choose Return to fly home to %s." % s.decks[0].name
	if paused and pending_seconds == 0 and s.leg == "departure":
		return "Ready for departure. Choose Play or advance time."
	if s.secured and s.surface == "water":
		return "Moored. Choose Guide to depart, or Release in Drills to drift."
	if s.mode == "manual" and s.surface == "deck" and s.brake > 0 and s.throttle == 0:
		return "Choose Guide, then Play to fly to %s. Use Drills for emergencies." % deck
	if s.mode == "easy":
		return "Hold   %.0f m   ·   %03d° track   ·   %.1f m/s" % [s.hold_height_m, roundi(s.hold_heading_deg) % 360, s.hold_speed_mps]
	if s.mode == "guide" and s.surface == "air":
		return "Flying to %s   ·   %.1f m/s airspeed   ·   %.1f m/s vertical" % [deck, s.airspeed_mps, s.vertical_mps]
	return s.advisory


func _show_controls(s: Dictionary) -> void:
	for axis in _levers:
		_levers[axis].present(s[axis])
	_buttons.Camera.text = art.mode.capitalize() + "   ·   C"
	_buttons.Power.text = "Engine off" if s.engine_ok else "Restart"
	_buttons.Secure.text = "Release" if s.secured else "Secure"
	_buttons.AutoSecure.text = "Secure at stop   " + ("On" if s.auto_secure else "Off")
	_buttons.Brake.text = "Brake %s" % ("on" if s.brake > 0 else "off")
	_buttons.Gear.text = "Gear " + ("down" if s.gear == 1 else "up" if s.gear == 0 else "%d%%" % roundi(s.gear * 100))
	_buttons.Flaps.text = "Flaps %d%%" % roundi(s.flaps * 100)
	_highlight("Brake", "active" if s.brake > 0 else "")
	_highlight("Gear", "active" if s.gear_setting > 0 else "")
	_highlight("Flaps", "active" if s.flap_setting > 0 else "")
	_highlight("Power", "caution" if s.engine_ok else "action")
	_highlight("Secure", "active" if s.secured else "")
	_highlight("AutoSecure", "active" if s.auto_secure else "")
	_highlight("Glide", "active" if s.mode == "glide" else "")
	_highlight("Water", "active" if s.mode == "water" else "")
	_highlight("Stall", "warm" if s.stall_demo or s.stalled else "")
	_highlight("Recover", "action" if s.surface == "water" and s.payload_kg > 0 else "")
	_highlight("Easy", "active" if s.mode == "easy" else "")
	_highlight("Manual", "active" if s.mode == "manual" else "")
	var handoff: bool = s.payload_kg > 0 and s.deck_id == s.decks[s.destination].id
	var outbound: bool = s.leg == "parked" and s.deck_id != s.decks[s.destination].id
	_highlight("Guide", "action" if outbound else "active" if s.mode == "guide" else "")
	_highlight("Deliver", "action" if handoff else "")
	_highlight("Return", "action" if s.leg == "parked" and s.delivered_kg > 0 and s.deck_id != s.decks[0].id else "")
	_labels.Rpm.text = "%d rpm" % roundi(s.rpm)
	_labels.Mass.text = "%.1f kg" % s.mass_kg
	_labels.Stalls.text = str(s.stall_count)
	_labels.Contact.text = "%.2f m/s" % s.touchdown_mps
	_labels.Peak.text = "%.2f g" % s.peak_load_g


func _show_timeline(s: Dictionary, deck: String) -> void:
	var jumping := pending_seconds > 0.0
	var status := "Jumping" if jumping else ("Paused" if paused else "%s×" % str(speed_scale))
	_labels.Clock.text = "%s   ·   %s" % [UI.clock(s.elapsed_s), status]
	_buttons.Play.text = "Stop" if jumping else ("Play" if paused else "Pause")
	_highlight("Play", "action" if paused and not jumping else "")
	_buttons.Jump.text = "Cancel  ·  %.1f s" % pending_seconds if jumping else "Advance time"
	_highlight("Jump", "warm" if jumping else "active")
	for rate in [1, 4, 12]:
		_highlight("Rate%d" % rate, "active" if rate == speed_scale else "")
	var mode: String = s.mode.capitalize()
	var phase: String = s.phase.capitalize()
	if s.secured:
		mode = "Moored" if s.surface == "water" else "Tied down"
		phase = s.surface.capitalize()
	elif s.stalled:
		phase = "Stall"
	_labels.Phase.text = "%s   /   %s" % [mode, phase]
	_labels.Notice.text = _guidance(s, deck)
	_labels.Event.text = _event if not _event.is_empty() else "Wind   %+.1f    %+.1f    %+.1f m/s" % s.wind_mps
	_labels.Phase.add_theme_color_override("font_color", UI.RED if s.stalled else UI.SEA)


static func _signed(value: float) -> String:
	# Round negative values close to zero without leaving a negative zero.
	return "%+.1f" % (0.0 if absf(value) < 0.05 else value)


func refresh() -> void:
	if not is_node_ready() or not _bound():
		return
	set_fleet(_fleet_index, _fleet_size)
	var s := aircraft.state
	art.present(s)
	_panel.present(s)
	_labels.HeadingValue.text = "%03d°" % (roundi(s.heading_deg) % 360)
	_labels.Pitch.text = _signed(s.pitch_deg) + "°"
	_labels.Bank.text = _signed(s.bank_deg) + "°"
	_labels.Load.text = "%.2f g" % s.load_g
	_labels.Air.text = "%.1f" % s.airspeed_mps
	_labels.Altitude.text = "%.1f" % s.altitude_m
	_labels.Ground.text = "Ground   %.1f" % s.ground_speed_mps
	_labels.Climb.text = "V/S   " + _signed(s.vertical_mps)
	_labels.StallSpeed.text = "Stall   %.1f" % s.stall_speed_mps
	_labels.Alpha.text = "AoA   " + _signed(s.alpha_deg) + "°"
	var dest: Dictionary = s.decks[s.destination]
	var angle := atan2(s.position_m[1] - dest.center_m[1], dest.center_m[0] - s.position_m[0])
	_labels.Destination.text = dest.name
	_labels.Bearing.text = "%03d°   ·   %s" % [posmod(roundi(rad_to_deg(angle)), 360), UI.distance(s.distance_m)]
	_labels.DeckName.text = "To " + dest.name
	var course: float = dest.heading_deg + (180 if s.approach_sign < 0 else 0)
	_labels.Course.text = "Runway   %03d°      ·      Deck   %.1f m" % [posmod(roundi(course), 360), dest.center_m[2]]
	_labels.Fuel.text = "%.1f kg" % s.fuel_kg
	_labels.Cargo.text = "%.0f kg" % s.payload_kg
	if s.delivered_kg > 0:
		_labels.Cargo.text = "%.0f kg delivered" % s.delivered_kg
	elif s.recovered_kg > 0:
		_labels.Cargo.text = "%.0f kg rescued" % s.recovered_kg
	_labels.Lab.text = "%.0f kg lost" % s.lost_hardware_kg if s.lost_hardware_kg > 0 else "%.0f kg" % s.equipment_kg
	_show_controls(s)
	_show_timeline(s, dest.name)
