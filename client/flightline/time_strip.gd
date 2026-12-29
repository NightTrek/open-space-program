extends Control
## Keyboard holds are momentary. Sliders deliberately leave the pilot's trim set.
const UI = preload("res://client/program/palette.gd")
const Decimal = preload("res://client/controls/decimal.gd")
const Fields = preload("res://client/controls/inputs.gd")
const AXES := ["pitch","roll","yaw"]
signal request(command: String, value: float)
signal set_speed(rate: float)
signal jump(seconds: float)
signal message(text: String)
var pilot: Button
var _values := []
var _axes := []
var _rate_buttons := {}
var _status: Label
var _right: Label
var _sync := false


func _ready() -> void:
	UI.panel(self, Rect2(0, 0, 1252, 136))
	_status = UI.text(self, Rect2(15, 8, 820, 24), "", 15, UI.SEA)
	_right = UI.text(self, Rect2(876, 8, 360, 24), "", 14, UI.SUB, true)
	for i in AXES.size():
		var x := 16 + 204 * i
		var title: String = ["Pitch   W / S", "Roll   A / D", "Yaw   Q / E"][i]
		UI.text(self, Rect2(x, 41, 126, 24), title, 14, UI.SUB)
		_values.append(UI.text(self, Rect2(x + 124, 41, 61, 24), "", 15, UI.TEXT, true))
		var slider := HSlider.new()
		slider.name = AXES[i].capitalize()
		slider.position = Vector2(x, 72)
		slider.size = Vector2(185, 29)
		slider.min_value = -1.0
		slider.max_value = 1.0
		slider.step = 0.001
		slider.tick_count = 5
		slider.value_changed.connect(_input_value.bind(AXES[i]))
		add_child(slider)
		_axes.append(slider)
	UI.text(self, Rect2(16, 100, 490, 26), "Drag to trim    •    Hold keys to steer    •    Space pauses flight", 13, UI.SUB)
	UI.button(self, "Reset", Rect2(517, 98, 91, 28), "Centre", _neutral, false, 14)
	var x := 640
	for setting in [[0.0, "Pause", 78],[1.0, "1×", 51],[5.0, "5×", 51],[25.0, "25×", 58]]:
		var speed: float = setting[0]
		var button := UI.button(self, "Speed%d" % int(speed), Rect2(x, 44, setting[2], 39),
			setting[1], set_speed.emit.bind(speed), false, 15)
		_rate_buttons[speed] = button
		x += setting[2] + 8
	var interval := Fields.field(self, "Interval", Rect2(913, 44, 193, 39), "seconds", "10")
	interval.accessibility_name = "Advance interval in seconds"
	interval.text_changed.connect(_describe_interval)
	interval.focus_exited.connect(func(): interval.caret_column = 0)
	_describe_interval(interval.text)
	UI.button(self, "Jump", Rect2(1115, 44, 120, 39), "Advance", _advance, true, 15)
	var hint := UI.text(self, Rect2(641, 95, 587, 27), "Rate follows physical ticks    •    Enter an interval in seconds", 13, UI.SUB)
	hint.name = "Hint"


func offer_pilot(open: Callable) -> void:
	$Hint.size.x = 385
	survey("")
	pilot = UI.button(self, "Pilot", Rect2(1039, 91, 196, 36), "      Oriel   /   Track   I", open, false, 14)
	pilot.accessibility_name = "Oriel, ground track and bearing"
	pilot.tooltip_text = "Press I to pause and see ground speed and direction of travel.\nCheck the bearing to your launch point or a mark."
	pilot.accessibility_description = pilot.tooltip_text
	# Keep the clock buttons from showing through Oriel's hint.
	var hints := Theme.new()
	var surface := UI.box(UI.PANEL, 5, UI.RIM)
	surface.set_content_margin_all(9)
	hints.set_stylebox("panel", "TooltipPanel", surface)
	hints.set_color("font_color", "TooltipLabel", UI.TEXT)
	hints.set_font_size("font_size", "TooltipLabel", 15)
	pilot.theme = hints
	UI.paint(pilot, Color("173a47"), UI.SEA)
	pilot.draw.connect(_aperture)


func _aperture() -> void:
	var lens := Vector2(20, 18)
	pilot.draw_circle(lens, 10.0, UI.DARK, true, -1.0, true)
	pilot.draw_circle(lens, 9.0, Color("79acc2"), false, 1.25, true)
	pilot.draw_circle(lens, 6.0, Color("3275be"), false, 2.0, true)
	pilot.draw_circle(lens + Vector2(2, -3), 1.6, UI.TEXT, true, -1.0, true)
	pilot.draw_circle(lens + Vector2(7, 6), 2.2, UI.SUN, true, -1.0, true)


func survey(text: String) -> void:
	var active := not text.is_empty()
	$Hint.text = text if active else "Advance by a flight interval in seconds"
	$Hint.add_theme_color_override("font_color", UI.SUN if active else UI.SUB)
	$Hint.accessibility_name = $Hint.text


func _describe_interval(text: String) -> void:
	var hint := "Flight time in seconds"
	if not text.strip_edges().is_empty():
		hint += "   /   " + text.strip_edges()
	$Interval.tooltip_text = hint
	$Interval.accessibility_description = hint


func _advance() -> void:
	var seconds := Decimal.read($Interval.text)
	if not is_finite(seconds) or seconds < 0:
		message.emit("Enter a nonnegative flight time in seconds.")
	else:
		jump.emit(seconds)


func _neutral() -> void:
	for key in AXES:
		request.emit(key, 0.0)


func cancel_drag() -> void:
	# Invalidate the gesture without resetting the pilot's trim.
	for slider: Slider in _axes:
		if slider.editable:
			slider.editable = false
			slider.editable = true


func _input_value(value: float, key: String) -> void:
	if not _sync:
		request.emit(key, value)


func note(copy: String, color := UI.SEA) -> void:
	_status.text = copy
	_status.tooltip_text = copy
	_status.add_theme_color_override("font_color", color)


func present(craft, rate: float, goal: float, epoch: float) -> void:
	_sync = true
	var s: Dictionary = craft.state
	for i in AXES.size():
		var input: float = s.controls[AXES[i]]
		_axes[i].value = input
		_values[i].text = "%+.2f" % input
	for speed in _rate_buttons:
		var active: bool = goal < 0 and rate == speed
		var button: Button = _rate_buttons[speed]
		UI.paint(button, UI.SEA if active else UI.EDGE, UI.DARK if active else UI.TEXT)
	if goal >= 0:
		_right.text = "Advancing    /    %.2f s remaining" % maxf(0.0, goal - epoch)
	else:
		var air := "Mach %.2f" % s.mach if s.density_kg_m3 > 0 else "Vacuum"
		_right.text = "%.2f t   •   %s   •   %d Hz" % [s.mass_kg * 0.001, air, s.hz]
	_sync = false
