extends Button
## Installed motor or joint. Off hardware can still be selected for editing.
const UI = preload("res://client/program/palette.gd")
const EXTENT := Vector2(54, 44)
const INK := Color("111c24")
const LIGHT := Color("e0e9e9")
const STEEL := Color("98aeb9")
const SHADE := Color("546b78")
const AMBER := Color("ffc56f")

var part_id: int
var hint: String
var _release: bool
var _active: bool
var _chosen := false


func _init(data: Dictionary, order: String) -> void:
	part_id = data.id
	_release = data.release
	_active = data.enabled
	name = "Part%d" % part_id
	size = EXTENT
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	focus_mode = FOCUS_ALL
	var operation := "Drop" if _release else "Fire"
	hint = "Stage %02d   ·   %s%s\n%s   #%d" % [data.stage, operation, "" if _active else "   ·   Off", data.name, part_id]
	if _active:
		hint += "\n" + order
	accessibility_name = hint.replace("\n", ", ")
	add_theme_stylebox_override("normal", UI.box(Color("2b3943"), 3, SHADE))
	add_theme_stylebox_override("hover", UI.box(Color("3c505e"), 3, STEEL))
	add_theme_stylebox_override("pressed", UI.box(Color("1a2a34"), 3, AMBER))
	var ring := UI.box(Color.TRANSPARENT, 3, Color.WHITE)
	ring.set_border_width_all(2)
	add_theme_stylebox_override("focus", ring)


func mark(chosen: bool) -> void:
	_chosen = chosen
	accessibility_description = ("Selected. " if chosen else "") + "Open Stages to edit this event."
	queue_redraw()


func _draw() -> void:
	draw_line(Vector2(4, 3), Vector2(50, 3), Color("ffffff21"))
	draw_line(Vector2(4, 41), Vector2(50, 41), INK)
	if _release:
		_collar()
	else:
		_nozzle()
	if not _active:
		draw_line(Vector2(12, 36), Vector2(42, 8), INK, 6.0, true)
		draw_line(Vector2(12, 36), Vector2(42, 8), Color("ff9c85"), 3.0, true)
	if _chosen:
		draw_rect(Rect2(3, 6, 3, 32), UI.SEA)
		draw_colored_polygon([Vector2(6, 16), Vector2(12, 22), Vector2(6, 28)], UI.SEA)


func _nozzle() -> void:
	# Feed line, throat, illuminated flare and the lip of the bell.
	var light := LIGHT if _active else STEEL
	draw_polyline([Vector2(22, 8), Vector2(15, 8), Vector2(15, 17), Vector2(21, 17)], STEEL, 2)
	draw_rect(Rect2(19, 5, 16, 4), light)
	draw_rect(Rect2(22, 9, 10, 6), SHADE)
	draw_rect(Rect2(23, 9, 3, 6), STEEL)
	draw_colored_polygon([Vector2(22, 14), Vector2(32, 14), Vector2(39, 26), Vector2(15, 26)], STEEL)
	draw_colored_polygon([Vector2(23, 14), Vector2(27, 14), Vector2(25, 26), Vector2(18, 26)], light)
	draw_colored_polygon([Vector2(30, 14), Vector2(32, 14), Vector2(39, 26), Vector2(34, 26)], SHADE)
	draw_rect(Rect2(21, 13, 12, 2), INK)
	draw_rect(Rect2(15, 25, 24, 3), INK)
	draw_rect(Rect2(15, 25, 24, 1), light)
	if _active:
		draw_colored_polygon([Vector2(19, 28), Vector2(35, 28), Vector2(27, 40)], Color("ff944e"))
		draw_colored_polygon([Vector2(23, 28), Vector2(31, 28), Vector2(27, 36)], Color("ffe8ac"))


func _collar() -> void:
	# Opposing flanges with a visible clear gap between the release faces.
	for y in [12, 24]:
		draw_rect(Rect2(13, y, 28, 8), SHADE)
		draw_rect(Rect2(15, y, 19, 7), STEEL)
		draw_rect(Rect2(19, y, 6, 7), LIGHT if _active else STEEL)
		draw_rect(Rect2(13, y, 28, 1), LIGHT)
		for x in [16, 32, 38]:
			draw_circle(Vector2(x, y + 4), 1.3, INK)
	if _active:
		draw_polyline([Vector2(21, 10), Vector2(27, 6), Vector2(33, 10)], AMBER, 2.3, true)
		draw_polyline([Vector2(21, 34), Vector2(27, 38), Vector2(33, 34)], AMBER, 2.3, true)
