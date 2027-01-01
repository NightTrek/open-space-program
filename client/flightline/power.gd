extends Control
## Actuator requests belong here. Only the flight aggregate accepts them.
const Catalog = preload("res://core/parts/catalog.gd")
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Guidance = preload("res://client/controls/guidance.gd")
const HINT_WIDTH := 330.0
const SWITCHES := ["Gear", "Flap", "Damp", "Brake", "Chute", "Secure"]
const KEYS := {"Gear": "G", "Flap": "F", "Brake": "B"}
signal request(command: String, value: float)
signal runway
signal departure
signal guide(target_m: float)
signal message(text: String)
var _flight: Label
var _guide_rate: Label
var _percent: Label
var _thrust: Label
var _fuel: Label
var _throttle: HSlider
var _shown_throttle := 0.0
var _guiding := false
var _sync := false
var _state := {}
var _emphasis := ""
var _display := []
var _parts := []
# Shared with the compact controls, which have shorter action labels.
var takeover := ""
var power_note := ""


func _describe(control: Control, title: String, detail: String) -> void:
	control.accessibility_name = title
	control.accessibility_description = detail
	control.tooltip_text = detail


func _status_tooltip() -> void:
	var font := _flight.get_theme_font("font")
	var points := _flight.get_theme_font_size("font_size")
	var width := font.get_string_size(_flight.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	_flight.tooltip_text = _flight.text if width > _flight.size.x else ""


func _quiet(button: Button) -> void:
	for key in ["normal", "disabled"]:
		button.add_theme_stylebox_override(key, UI.box(Color.TRANSPARENT, 4))
	button.add_theme_stylebox_override("hover", UI.box(UI.EDGE, 4))
	button.add_theme_stylebox_override("pressed", UI.box(UI.DARK, 4))
	button.add_theme_stylebox_override("focus", UI.focus_ring())
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, UI.TEXT)


func _emphasize(mode: String) -> void:
	if mode == _emphasis:
		return
	_emphasis = mode
	var primary: Button = $Stage if mode == "stage" else $Guide
	_quiet($Guide if primary == $Stage else $Stage)
	_guide_rate.add_theme_color_override("font_color", UI.SUB if primary == $Stage else UI.DARK)
	UI.paint(primary, UI.SUN if mode == "manual" else UI.PRIMARY, UI.DARK)
	if mode != "manual":
		# Center the action and its clock cue together. Each face belongs
		# to this button. Disabled and takeover faces keep the full width.
		for state in ["normal", "hover", "pressed"]:
			$Guide.get_theme_stylebox(state).content_margin_right = 60
	# Separate the amber ring from the light face with a strip of graphite.
	var ring := UI.focus_ring()
	ring.set_expand_margin_all(3)
	primary.add_theme_stylebox_override("focus", ring)


func _button(id: String, x: int, y: int, w: int, label: String) -> void:
	UI.button(self, id, Rect2(x, y, w, 33), label, activate.bind(id), false, 14)


func _warning_theme() -> void:
	# A takeover warning can span both the white hull and dark water.
	# Keep native tooltip behavior and scope the opaque surface to this panel.
	var hints := Theme.new()
	var surface := UI.box(UI.PANEL, 5, UI.RIM)
	surface.set_content_margin_all(9)
	hints.set_stylebox("panel", "TooltipPanel", surface)
	hints.set_color("font_color", "TooltipLabel", UI.TEXT)
	hints.set_font_size("font_size", "TooltipLabel", 15)
	theme = hints


func _ready() -> void:
	_warning_theme()
	UI.panel(self, Rect2(0, 0, 237, 506))
	_flight = UI.text(self, Rect2(14, 30, 210, 26), "", 16)
	_flight.mouse_filter = MOUSE_FILTER_PASS
	_flight.resized.connect(_status_tooltip)
	_flight.theme_changed.connect(_status_tooltip)
	UI.button(self, "Runway", Rect2(14, 5, 92, 27), "Runway   R", runway.emit, false, 13)
	_describe($Runway, "Runway", "Fly a circuit, cruise by heading or line up with the runway. Shortcut R.")
	UI.button(self, "Departure", Rect2(112, 5, 111, 27), "Departure   H", departure.emit, false, 13)
	_describe($Departure, "Departure", "Choose a launch bearing and altitude or depart from a moon. Shortcut H.")
	Fields.field(self, "Target", Rect2(14, 61, 107, 35), "km", "150")
	$Target.add_theme_color_override("font_uneditable_color", UI.SUB)
	_describe($Target, "Target orbit altitude", "Set the desired orbital altitude in kilometres.")
	UI.text(self, Rect2(129, 61, 94, 35), "km orbit", 14, UI.SUB)
	_button("Guide", 14, 103, 209, "Guide to orbit")
	# Guide on this deck starts time. Departure leaves Play to the player.
	_guide_rate = UI.text($Guide, Rect2(135, 2, 47, 29), "Play 1×", 13)
	_guide_rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.text(self, Rect2(14, 148, 135, 23), "THROTTLE", 13, UI.SUB)
	_percent = UI.text(self, Rect2(144, 148, 78, 23), "", 16, UI.TEXT, true)
	_throttle = HSlider.new()
	_throttle.name = "Throttle"
	_throttle.position = Vector2(16, 174)
	_throttle.size = Vector2(205, 24)
	_throttle.min_value = 0.0
	_throttle.max_value = 1.0
	_throttle.step = 0.001
	_throttle.add_theme_stylebox_override("focus", UI.focus_ring())
	_throttle.value_changed.connect(_request_throttle)
	add_child(_throttle)
	_button("Full", 14, 204, 101, "Full   Z")
	_button("Cut", 122, 204, 101, "Cut   X")
	for button in [$Runway, $Departure, $Full, $Cut]:
		_quiet(button)
	_thrust = UI.text(self, Rect2(14, 244, 209, 24), "", 15)
	_fuel = UI.text(self, Rect2(14, 268, 209, 24), "", 14, UI.SUB)
	UI.button(self, "Stage", Rect2(14, 300, 209, 43), "", activate.bind("Stage"), true, 16)
	for i in SWITCHES.size():
		var key: String = SWITCHES[i]
		var title := key + "   " + String(KEYS[key]) if KEYS.has(key) else key
		_button(key, 14 + i % 2 * 108, 359 + floori(i / 2.0) * 44, 101, title)
		_quiet(get_node(key))
		var mark := ColorRect.new()
		mark.name = "Active"
		mark.position = Vector2(34, 28)
		mark.size = Vector2(33, 2)
		mark.color = UI.LIME
		mark.mouse_filter = MOUSE_FILTER_IGNORE
		get_node(key).add_child(mark)
	# Watch only the controls that own these warnings. Godot retains the
	# hover timer, dismissal, input handling and accessible description.
	for item in get_children():
		if item is Button or item is LineEdit or item == _throttle or item == _flight:
			item.child_entered_tree.connect(_hint_added.bind(item))


func _hint_added(child: Node, item: Control) -> void:
	if child is PopupPanel and child.theme_type_variation == &"TooltipPanel" and not child.get_script():
		child.visibility_changed.connect(_prepare_hint.bind(child, item), CONNECT_ONE_SHOT)


func _place_hint(tip: PopupPanel, item: Control) -> bool:
	if not tip.visible or not tip.is_embedded() or tip.get_parent() != item or not item.is_visible_in_tree():
		return false
	# Embedded positions use viewport units even with a stretched window.
	var area := get_global_transform_with_canvas() * Rect2(Vector2.ZERO, size)
	var viewport := get_viewport().get_visible_rect()
	var ceiling := ceili(maxf(area.position.y, viewport.position.y))
	var floor_y := floori(minf(area.end.y, viewport.end.y)) - tip.size.y
	var left := floori(area.position.x) - 8 - tip.size.x
	if left < ceili(viewport.position.x) or floor_y < ceiling:
		return false
	var center := item.get_global_transform_with_canvas() * (item.size * 0.5)
	var top := clampi(roundi(center.y - tip.size.y * 0.5), ceiling, floor_y)
	tip.position = Vector2i(left, top)
	return true


func _prepare_hint(tip: PopupPanel, item: Control) -> void:
	# Leave custom tooltips and other windows alone. The stock tooltip
	# contains one label and may resize again after word wrapping.
	if tip.get_child_count() != 1:
		return
	var label := tip.get_child(0) as Label
	if not label or label.get_script() or label.theme_type_variation != &"TooltipLabel":
		return
	if label.text.is_empty() or label.text != item.get_tooltip() or not _place_hint(tip, item):
		return
	tip.size_changed.connect(_place_hint.bind(tip, item))
	if label.get_combined_minimum_size().x > HINT_WIDTH:
		label.custom_minimum_size.x = HINT_WIDTH
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.reset_size()
		_place_hint(tip, item)


func cancel_drag() -> void:
	# Godot stops tracking pointer motion when a slider becomes read-only.
	# Keep its focus and value, including any saved throttle setting.
	if _throttle.editable:
		_throttle.editable = false
		_throttle.editable = true


func _request_throttle(value: float) -> void:
	# Pressing the current stop can emit value_changed. Compare slider stops,
	# since the pilot's actual command can lie between them.
	if _sync or _state.is_empty() or _throttle.value == _shown_throttle:
		return
	request.emit("throttle", value)
	# The deck refreshes synchronously on acceptance. On rejection (e.g. a
	# locked docking joint), the last displayed command remains authoritative.
	_throttle.set_value_no_signal(_state.controls.throttle)
	_shown_throttle = _throttle.value


func activate(key: String) -> void:
	if _state.is_empty():
		return
	var c: Dictionary = _state.controls
	match key:
		"Guide":
			if _guiding:
				request.emit("manual", 0.0)
			elif $Target.text.is_valid_float():
				guide.emit($Target.text.to_float() * 1000)
			else:
				message.emit("Enter the desired orbital altitude in kilometres.")
		"Full": request.emit("throttle", 1.0)
		"Cut": request.emit("cut", 0.0)
		"Stage": request.emit("stage", 0.0)
		"Damp": request.emit("damping", 0.0 if c.damping else 0.75)
		"Gear", "Brake", "Flap": request.emit(key.to_lower(), 0.0 if c[key.to_lower()] else 1.0)
		"Chute": request.emit("cut_chute" if c.parachute else "parachute", 0.0)
		"Secure":
			if _state.secured:
				request.emit("release", 0.0)
			elif _state.contact_count > 0 or _state.phase in ["pad", "runway"]:
				request.emit("secure", 1.0)
			else:
				request.emit("secure_on_contact", 0.0 if _state.secure_on_contact else 1.0)


func _chute_hint(parts: Array, requested: bool) -> void:
	var fitted := false
	for part in parts:
		if Catalog.get_part(part.part_id).get("shape") != "chute":
			continue
		fitted = true
		if part.enabled:
			$Chute.text = "Cut chute   P" if requested else "Chute   P"
			var detail := "Parachute command on. Shortcut P to cut." if requested else \
				"Parachute command off. Shortcut P to deploy."
			_describe($Chute, "Cut chute" if requested else "Chute", detail + takeover)
			return
	var title := "Chute off" if fitted else "No chute"
	var reason := "All parachutes disabled on this piece." if fitted else "No parachute fitted to this piece."
	$Chute.text = title + "   P"
	_describe($Chute, title, reason + "\nCommand %s. Shortcut P to toggle." % ("on" if requested else "off") + takeover)


func _buttons(s: Dictionary, station: Dictionary) -> void:
	var c: Dictionary = s.controls
	var grounded: bool = s.contact_count > 0 or s.phase in ["pad", "runway"]
	var current := [station.id, s.bay, s.stage, c.gear, c.flap, c.damping, c.brake,
		c.parachute, s.secured, s.secure_on_contact, grounded]
	# Different pieces can have identical commands but carry different hardware.
	if current == _display and is_same(_parts, s.parts):
		return
	_parts = s.parts
	_display = current
	_emphasize("manual" if _guiding else ("stage" if s.bay == "horizontal" else "orbit"))
	# Manual takeover from ascent resets throttle before the accepted command
	# runs. A throttle request then applies its own setting.
	takeover = ""
	power_note = ""
	if station.id == "ascent":
		takeover = "\nIf accepted, this cancels ascent guidance and cuts throttle.\nLit solid motors keep burning."
		power_note = "\nIf accepted, this cancels ascent guidance."
	elif station.id == "aircraft":
		# Releasing the runway pilot neutralizes steering, leaving power
		# to the player. A throttle command still applies its own value.
		takeover = "\nIf accepted, this releases the aircraft pilot."
		power_note = takeover
	elif station.id == "burn":
		power_note = "\nIf accepted, this stops the scheduled maneuver."
		takeover = "\nIf accepted, this stops the scheduled maneuver\nand cuts throttle. Lit solid motors keep burning."
	elif station.id == "berthing":
		takeover = "\nIf accepted, this ends the docking pair\nand cuts throttle on both vehicles."
		power_note = "\nIf accepted, this ends the docking pair.\nOnly this vehicle receives the new setting."
	elif station.id == "locked":
		takeover = "\nDocked. Release the joint in Flights first."
		power_note = takeover
	_describe(_throttle, "Throttle", "Adjust throttle. Shortcut Z for full, X to cut." + power_note)
	_describe($Full, "Full throttle", "Set throttle to full. Shortcut Z." + power_note)
	_describe($Cut, "Cut throttle", "Cut throttle. Lit solid motors keep burning. Shortcut X." + power_note)
	$Guide.disabled = not station.can_steer
	$Guide.text = "Take manual control" if _guiding else "Guide to orbit"
	_guide_rate.visible = station.can_steer and not _guiding
	var detail := "Stop guidance and take manual control." if _guiding else \
		"If accepted, the flight clock runs at 1×.\nAim for a circular orbit at this altitude."
	if station.id == "locked":
		detail = "Release the joint in Flights to resume independent steering."
	elif station.id == "detached":
		detail = "Detached stage. Select a primary vehicle in Flights for guidance."
	elif station.id in ["ascent", "aircraft", "burn", "berthing"]:
		detail = "Take manual control." + takeover
	_describe($Guide, $Guide.text, detail)
	$Stage.text = "Stage %d     ↵" % s.stage if s.stage >= 0 else "Staging complete"
	$Stage.disabled = s.stage < 0
	if $Stage.disabled:
		_describe($Stage, $Stage.text, "No remaining stage actions.")
	else:
		_describe($Stage, "Stage %d" % s.stage, "Activate the next engines and release collars. Shortcut Enter." + takeover)

	# These are command settings. A vehicle may have no corresponding hardware.
	for key in KEYS:
		var amount := roundi(c[key.to_lower()] * 100)
		detail = "%s command %d%%. Shortcut %s to toggle." % [key, amount, KEYS[key]]
		detail += takeover
		if station.id == "aircraft":
			detail += "\nThe handoff keeps the throttle setting."
		_describe(get_node(key), key, detail)
	detail = "Damping command %d%%. Toggle angular damping." % roundi(c.damping * 100)
	_describe($Damp, "Damp rotation", detail + takeover)
	_chute_hint(s.parts, c.parachute)
	$Secure.text = "Release" if s.secured else ("On contact" if s.secure_on_contact else "Secure")
	detail = "Capture on contact armed. Select to disarm." if s.secure_on_contact else "Arm capture on contact."
	if s.secured:
		detail = "Secured. Release this vehicle."
	elif grounded:
		detail = "Tie down at rest when propulsion is off."
	else:
		detail += " Capture requires propulsion off."
	_describe($Secure, $Secure.text, detail + takeover)
	var active := [c.gear, c.flap, c.damping, c.brake, c.parachute, s.secured or s.secure_on_contact]
	for i in SWITCHES.size():
		get_node(SWITCHES[i] + "/Active").visible = bool(active[i])


func present(line) -> void:
	_sync = true
	var craft = line.active()
	var s: Dictionary = craft.state
	_state = {"controls": s.controls.duplicate(), "secured": s.secured,
		"contact_count": s.contact_count, "phase": s.phase, "secure_on_contact": s.secure_on_contact}
	var pilot = line.computer()
	var burns = line.burns()
	var station := Guidance.read(line)
	_guiding = station.assisted
	var status: String = station.label
	if station.id == "manual":
		status = pilot.status
		if burns and burns.status not in ["Manual", "Draft"]:
			status = burns.status
	if status != _flight.text:
		_flight.text = status
		_flight.accessibility_name = status
		_status_tooltip()
	$Target.editable = station.can_steer and not _guiding
	if pilot and pilot.active():
		$Target.text = String.num(pilot.state.target_m / 1000.0)
	_buttons(s, station)
	_throttle.value = s.controls.throttle
	_shown_throttle = _throttle.value
	_percent.text = "%d %%" % roundi(_throttle.value * 100)
	_thrust.text = "%.2f kN   •   %.1f kg/s" % [s.thrust_n * 0.001, s.flow_kg_s]
	_fuel.text = "%.1f kg propellant" % s.fuel_kg
	_sync = false
