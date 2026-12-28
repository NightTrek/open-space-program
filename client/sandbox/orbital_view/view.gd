extends Control
## Optional standalone layout for the live flight chart. The host owns the
## pilot bar and surrounding controls. Chart keeps its samples and camera.
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const HEADER := 56.0
const PANEL := Color("20252c")
const KEY := Color("39434e")
const PAPER := Color("f2f5f8")
const MUTED := Color("b6c3d0")
const MINT := Color("84e1cc")
const AMBER := Color("ffc778")

var active := false
var plot_rect: Rect2
var ruler_rect := Rect2(24, 706, 1232, 30)
var _deck
var _chart
var _atlas: Button
var _report: Control
var _model: Label
var _factor := 1.0
var _original: Rect2
var _button_rect: Rect2
var _stamp := []
var _parts := []
var _solids: Array[Dictionary] = []


func mount(deck: Control) -> void:
	if _deck:
		return
	_deck = deck
	_chart = deck.get_node("Chart")
	_atlas = _chart.get_node("System")
	_report = deck.get_node("Report")
	name = "OrbitalView"
	size = deck.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	_chart.add_child(self)
	# Keep Chart's own atlas button in front of the compact strip.
	_chart.move_child(self, _atlas.get_index())
	_factor = size.x / _chart.PLOT.size.x
	plot_rect = Rect2(Vector2(0, HEADER), _chart.PLOT.size * _factor)
	_surface("Plot", plot_rect, false)
	_surface("Ruler", ruler_rect, true)
	_model = UI.text(self, Rect2(242, 662, 353, 38), "", 15, MUTED)
	_model.name = "Model"
	UI.text(self, Rect2(844, 740, 414, 24), "", 13, MUTED).name = "MotionHelp"
	UI.text(self, Rect2(844, 764, 414, 24),
		"Click to pin     ·     Drag ruler     ·     Shift + wheel for forecast", 13, MUTED).name = "ForecastHelp"
	var frame := UI.button(self, "Frame", Rect2(844, 662, 160, 38), "", _deck._camera, false, 15)
	frame.tooltip_text = "Switch between inertial and ground track   C"
	var fit := UI.button(self, "Fit", Rect2(1012, 662, 76, 38), "Fit", _chart.frame_all, false, 15)
	fit.tooltip_text = "Show the whole path and clear the pin"
	for button in [frame, fit]:
		UI.paint(button, KEY, PAPER)
		button.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, 8, AMBER))
	_report.visibility_changed.connect(_guard)
	_chart.visibility_changed.connect(_guard)
	visibility_changed.connect(_guard)


func _surface(id: String, rect: Rect2, ruler: bool) -> void:
	var hit := Control.new()
	hit.name = id
	hit.position = rect.position
	hit.size = rect.size
	hit.mouse_filter = Control.MOUSE_FILTER_STOP
	hit.mouse_force_pass_scroll_events = false
	hit.mouse_default_cursor_shape = Control.CURSOR_HSIZE if ruler else Control.CURSOR_CROSS
	hit.gui_input.connect(_inspect.bind(ruler))
	hit.mouse_exited.connect(_leave)
	add_child(hit)


func activate() -> void:
	if active:
		return
	active = true
	_original = _chart.get_rect()
	_button_rect = _atlas.get_rect()
	_chart.position = Vector2.ZERO
	_chart.size = size
	_chart._legend.hide()
	# Both layers still use the inspector's original coordinate system. Keep
	# Plot.position unchanged because its draw transform subtracts that value.
	var corner: Vector2 = _chart.PLOT.position
	_chart._world.position = plot_rect.position - corner * _factor
	_chart._world.scale = Vector2.ONE * _factor
	_chart._plot.pivot_offset = (corner - plot_rect.position) / (_factor - 1.0)
	_chart._plot.scale = Vector2.ONE * _factor
	_atlas.position = Vector2(1096, 662)
	_atlas.size = Vector2(160, 38)
	show()
	_guard()
	_update()


func deactivate() -> void:
	if not active:
		return
	_cancel_drag()
	active = false
	hide()
	_chart._plot.scale = Vector2.ONE
	_chart._plot.pivot_offset = Vector2.ZERO
	_chart._world.scale = Vector2.ONE
	_chart._world.position = Vector2.ZERO
	_chart.position = _original.position
	_chart.size = _original.size
	_atlas.position = _button_rect.position
	_atlas.size = _button_rect.size
	_chart._legend.show()
	_chart.set_process_input(not _report.visible)
	_stamp.clear()


func _cancel_drag() -> void:
	_chart._drag = MOUSE_BUTTON_NONE
	_chart._scrubbing = false
	_leave()


func _guard() -> void:
	# Hiding a pressed button can fire it as Godot drops the mouse grab.
	# Atlas belongs to Chart and moves between the two map layouts.
	if _report.visible or not is_visible_in_tree():
		for button in [$Frame, $Fit, _atlas]:
			if not button.disabled and button.is_pressed():
				button.disabled = true
				button.disabled = false
	# Report restores the standard chart handler when it closes. Keep a
	# single gesture owner until the host asks for detailed instruments.
	if active:
		_chart.set_process_input(false)
		if _report.visible or not is_visible_in_tree():
			_cancel_drag()


func _leave() -> void:
	if active and _chart.coast and not _chart.pinned and _chart._drag == MOUSE_BUTTON_NONE:
		_chart._sample_cursor(Vector2.INF)


func _inspect(event: InputEvent, ruler: bool) -> void:
	if not active or _report.visible or not _chart.coast or not event is InputEventMouse:
		return
	# GUI dispatch gives each surface local positions and owns the drag
	# through release. Forward one event to Chart without injecting it again.
	var mapped: InputEventMouse = event.duplicate()
	var point: Vector2 = _chart.PLOT.position + event.position / _factor
	if ruler:
		var strip: Rect2 = _chart.SCRUB
		point = strip.get_center()
		point.x = strip.position.x + event.position.x * strip.size.x / ruler_rect.size.x
	elif mapped is InputEventMouseMotion:
		mapped.relative /= _factor
	mapped.position = _chart.get_global_transform_with_canvas() * point
	_chart._input(mapped)


func _input(event: InputEvent) -> void:
	if not active or not is_visible_in_tree() or _report.visible or not event is InputEventKey:
		return
	# Deck handles staging before the ordinary GUI pass.
	var focus := get_viewport().gui_get_focus_owner()
	if focus is Button and focus in [$Frame, $Fit, _atlas] and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			focus.pressed.emit()


func _process(_delta: float) -> void:
	if active and is_visible_in_tree():
		_update()


func _solid_burning(parts: Array) -> bool:
	# Separation and restore replace the assembly. Keep live motor
	# references and check their ignition and remaining grain in place.
	if not is_same(_parts, parts):
		_parts = parts
		_solids.clear()
		for part in parts:
			if Catalog.get_part(part.part_id).get("engine", {}).get("propellant") == "solid":
				_solids.append(part)
	for motor in _solids:
		if motor.enabled and motor.lit and motor.fuel_kg > 0.0:
			return true
	return false


func _update() -> void:
	var burning: bool = _chart.coast != null and _chart.powered and _solid_burning(_chart._ship.state.parts)
	var stamp := [_chart.coast, _chart.probe, _chart.pinned, _chart.tracking, _chart.end_s, _chart.powered, burning]
	if stamp == _stamp:
		return
	_stamp = stamp
	$Frame.text = _chart.camera_name() + "    C"
	var forecast: bool = _chart.coast != null and _chart.end_s > 0.0
	$Ruler.visible = forecast
	$ForecastHelp.visible = forecast
	$Plot.mouse_default_cursor_shape = Control.CURSOR_CROSS if forecast else Control.CURSOR_DRAG
	$MotionHelp.visible = _chart.coast != null
	$MotionHelp.text = "Drag to pan     ·     Wheel to zoom"
	if not _chart.tracking:
		$MotionHelp.text += "     ·     Right-drag to rotate"
	if not _chart.coast:
		_model.text = "Trajectory unavailable"
	elif _chart.coast.kind == "Grounded":
		_model.text = "Ground support   ·   no free coast yet"
	elif burning:
		_model.text = "Solid burns on · plot omits thrust and drag"
	elif _chart.powered:
		_model.text = "If cut now   ·   no thrust or drag"
	else:
		_model.text = "Gravity only   ·   drag excluded" if _chart.coast.atmosphere else "Gravity only"
	queue_redraw()


func _text(x: float, y: float, copy: String, font_size: int, color: Color, width: float) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), copy, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, color)


func _value(x: float, caption: String, copy: String, width: float, tint := PAPER) -> void:
	_text(x, 756, caption, 12, MUTED, width)
	_text(x, 783, copy, 19, tint, width)


func _draw() -> void:
	draw_rect(Rect2(0, 650, size.x, size.y - 650), PANEL)
	draw_line(Vector2(0, 650), Vector2(size.x, 650), Color("586575"), 1)
	if not _chart.coast:
		return
	_text(24, 688, _chart.primary_name, 22, PAPER, 106)
	_text(136, 686, _chart._ship.state.phase.to_upper(), 13, MINT, 98)
	var now: bool = _chart.probe.is_empty()
	var sample: Dictionary = _chart.coast.initial if now else _chart.probe
	var label := "NOW" if now else ("PINNED" if _chart.pinned else "PREVIEW")
	var tint := AMBER if _chart.pinned else MINT
	if $Ruler.visible:
		_text(604, 686, "Forecast   " + Titles.delay(_chart.end_s), 15, PAPER, 232)
		_ruler(sample.time_s, tint)
	_value(24, label, Titles.delay(sample.time_s), 167, tint)
	_value(203, "ALTITUDE", Titles.distance(sample.altitude_m), 167)
	_value(376, "INERTIAL SPEED", "%.1f m/s" % sample.speed_mps, 196)
	var position_text := Titles.coordinate(sample.lat_rad, "NS") + "   " + Titles.coordinate(sample.lon_rad, "EW")
	_value(584, "GROUND POSITION", position_text, 242)


func _ruler(time: float, tint: Color) -> void:
	# Restore can replace the coast after the map is shown but before
	# _update hides the old ruler. A grounded forecast has no time axis.
	if _chart.end_s <= 0.0:
		return
	var left := Vector2(ruler_rect.position.x, ruler_rect.get_center().y)
	var right := left + Vector2.RIGHT * ruler_rect.size.x
	draw_line(left, right, Color("546171"), 3)
	for i in 41:
		var p := left.lerp(right, i / 40.0)
		var arm := Vector2.DOWN * (6 if i % 5 == 0 else 3)
		draw_line(p - arm, p + arm, MUTED, 1)
	var pin := left.lerp(right, time / _chart.end_s)
	draw_line(left, pin, MINT, 3)
	for key in _chart.markers:
		var event: Dictionary = _chart.markers[key]
		if event.time_s <= _chart.end_s:
			draw_circle(left.lerp(right, event.time_s / _chart.end_s), 5, Titles.COLORS[key])
	draw_circle(pin, 9, PANEL)
	draw_circle(pin, 6, tint)
