extends Control
## Actuator requests belong here. Only the flight aggregate accepts them.
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Guidance = preload("res://client/controls/guidance.gd")
signal request(command: String, value: float)
signal runway
signal departure
signal guide(target_m: float)
signal message(text: String)
var _flight: Label
var _percent: Label
var _thrust: Label
var _fuel: Label
var _throttle: HSlider
var _guiding := false
var _sync := false
var _state := {}


func _button(id: String, x: int, y: int, w: int, label: String) -> void:
	UI.button(self, id, Rect2(x, y, w, 33), label, activate.bind(id), false, 14)


func _ready() -> void:
	UI.panel(self, Rect2(0, 0, 237, 506))
	UI.button(self, "Runway", Rect2(14, 5, 92, 27), "Runway   R", runway.emit, false, 13)
	$Runway.tooltip_text = "Fly a circuit, cruise by heading or line up with the runway."
	UI.button(self, "Departure", Rect2(112, 5, 111, 27), "Departure   H", departure.emit, false, 13)
	$Departure.tooltip_text = "Choose a launch bearing and altitude or fly a guided departure from a moon."
	_flight = UI.text(self, Rect2(14, 30, 210, 26), "", 16)
	Fields.field(self, "Target", Rect2(14, 61, 107, 35), "km", "150")
	UI.text(self, Rect2(129, 61, 94, 35), "km orbit", 14, UI.SUB)
	_button("Guide", 14, 103, 209, "Guide to orbit")
	UI.text(self, Rect2(14, 148, 135, 23), "THROTTLE", 13, UI.SEA)
	_percent = UI.text(self, Rect2(144, 148, 78, 23), "", 16, UI.TEXT, true)
	_throttle = HSlider.new()
	_throttle.name = "Throttle"
	_throttle.position = Vector2(16, 174)
	_throttle.size = Vector2(205, 24)
	_throttle.min_value = 0.0
	_throttle.max_value = 1.0
	_throttle.step = 0.001
	_throttle.value_changed.connect(func(value):
		if not _sync:
			request.emit("throttle", value))
	add_child(_throttle)
	_button("Full", 14, 204, 101, "Full   Z")
	_button("Cut", 122, 204, 101, "Cut   X")
	_thrust = UI.text(self, Rect2(14, 244, 209, 24), "", 15)
	_fuel = UI.text(self, Rect2(14, 268, 209, 24), "", 14, UI.SUB)
	UI.button(self, "Stage", Rect2(14, 300, 209, 43), "", activate.bind("Stage"), true, 16)
	for i in 6:
		var key: String = ["Gear", "Flap", "Damp", "Brake", "Chute", "Secure"][i]
		_button(key, 14 + i % 2 * 108, 359 + floori(i / 2.0) * 44, 101, key)
	$Secure.tooltip_text = "Tie down at rest when propulsion is off. In flight, arm capture on contact."
	$Damp.tooltip_text = "Use available torque to damp angular motion"
	$Stage.tooltip_text = "Activate the next group of enabled engines and release collars"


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
	_flight.text = station.label
	if station.id == "manual":
		_flight.text = pilot.status
		if burns and burns.status not in ["Manual", "Draft"]:
			_flight.text = burns.status
	_flight.tooltip_text = _flight.text
	$Target.editable = station.can_steer and not _guiding
	if pilot and pilot.active():
		$Target.text = String.num(pilot.state.target_m / 1000.0)
	$Guide.disabled = not station.can_steer
	$Guide.text = "Take manual control" if _guiding else "Guide to orbit"
	$Guide.tooltip_text = "Stop guidance and take manual control" if _guiding else \
		"Launch and attempt a circular orbit at the specified altitude using the fitted engines"
	if station.id == "locked":
		$Guide.tooltip_text = "Release the joint in Flights to resume independent steering."
	elif station.id == "berthing":
		$Guide.tooltip_text = "End the pair and give this vehicle manual control."
	UI.paint($Guide, UI.SUN if _guiding else UI.SEA, UI.DARK)
	_throttle.value = s.controls.throttle
	_percent.text = "%d %%" % roundi(_throttle.value * 100)
	_thrust.text = "%.2f kN   •   %.1f kg/s" % [s.thrust_n * 0.001, s.flow_kg_s]
	_fuel.text = "%.1f kg propellant" % s.fuel_kg
	$Stage.text = "Stage %d     ↵" % s.stage if s.stage >= 0 else "Staging complete"
	$Stage.disabled = s.stage < 0
	$Chute.text = "Cut chute" if s.controls.parachute else "Chute"
	$Secure.text = "Release" if s.secured else ("On contact" if s.secure_on_contact else "Secure")
	var active := [s.controls.gear, s.controls.flap, s.controls.damping, s.controls.brake,
		s.controls.parachute, s.secured or s.secure_on_contact]
	for i in active.size():
		var button := get_node(["Gear", "Flap", "Damp", "Brake", "Chute", "Secure"][i])
		UI.paint(button, Color("194842") if active[i] else UI.EDGE, UI.SEA if active[i] else UI.SUB)
	_sync = false
