extends Control
## A persistent actuator setting. A keyboard deflection can be laid over it.
const UI = preload("res://client/program/palette.gd")
signal moved(value: float)

var caption := ""
var shortcut := ""
var centered := false
var setting := 0.0
var _dragging := false


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_HSIZE
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	visibility_changed.connect(func(): _dragging = false)


func present(value: float) -> void:
	if value != setting:
		setting = value
		queue_redraw()


func _move(point: Vector2) -> void:
	var position_x := clampf((point.x - 6) / (size.x - 12), 0.0, 1.0)
	moved.emit(2.0 * position_x - 1.0 if centered else position_x)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.double_click and event.pressed:
			_dragging = false
			moved.emit(0.0)
		elif _dragging:
			_move(event.position)
	elif event is InputEventMouseMotion and _dragging:
		_move(event.position)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_HOME]:
		var delta := 0.025 if event.keycode == KEY_RIGHT else -0.025
		moved.emit(0.0 if event.keycode == KEY_HOME else clampf(setting + delta, -1.0 if centered else 0.0, 1.0))
	else:
		return
	accept_event()


func _draw() -> void:
	var font := get_theme_default_font()
	var ink := UI.SUN if centered else UI.SEA
	var percent := ("%+d%%" if centered else "%d%%") % roundi(setting * 100.0)
	draw_string(font, Vector2(0, 17), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.TEXT)
	draw_string(font, Vector2(0, 17), shortcut, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, UI.SUB)
	draw_string(font, Vector2(0, 17), percent, HORIZONTAL_ALIGNMENT_RIGHT, size.x, 15, ink)
	var rail := size.x - 12.0
	var center := size.x * 0.5
	var mid := center if centered else 6.0
	var handle := mid + (0.5 if centered else 1.0) * rail * setting
	var y := size.y - 13.0
	draw_rect(Rect2(6, y - 2, rail, 4), UI.EDGE)
	for tick in 9:
		var x := 6.0 + tick * rail / 8.0
		draw_line(Vector2(x, y - 4), Vector2(x, y + 4), UI.SUB if tick % 4 == 0 else UI.EDGE, 1.0)
	draw_rect(Rect2(minf(mid, handle), y - 2, absf(handle - mid), 4), ink)
	draw_circle(Vector2(handle, y), 7, UI.DARK, true, -1.0, true)
	draw_circle(Vector2(handle, y), 5, ink, true, -1.0, true)
	if has_focus():
		draw_rect(Rect2(Vector2(-4, 0), size + Vector2(8, 0)), UI.SEA, false, 1.0)
