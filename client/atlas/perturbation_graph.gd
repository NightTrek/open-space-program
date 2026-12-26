extends Control
## Compare positions projected onto one common plane. Altitude and speed
## readings are always three-dimensional solver outputs.
const UI = preload("res://client/program/palette.gd")
const PlotPlane = preload("res://client/atlas/perturbation_projection.gd")
const Units = preload("res://client/atlas/perturbation_units.gd")
const BLUE := Color("78bdff")
const INK := {"combined": UI.SEA, "two_body": UI.SUN, "forecast": BLUE}
const PAPER := Color("061422")
const GRID := Color("193248")
signal picked(index: int)
var mode := "Encounter"
var plane: PlotPlane
var current := -1
var event_index := -1
var _closest := -1
var _points := []
var _target := ""
var _outcome := ""
var _empty := ""


func _ready() -> void:
	focus_mode = FOCUS_ALL
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_CROSS
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	accessibility_name = "Coast comparison. Use left and right to inspect the next observation."


func clear(message: String) -> void:
	plane = null
	_points = []
	_empty = message
	current = -1
	event_index = -1
	queue_redraw()


func show_data(data: Dictionary, target: String, outcome: String) -> void:
	_points = data.points
	_target = target
	_outcome = outcome
	_closest = _nearest(data.closest.get("elapsed_s", _points.back().elapsed_s))
	event_index = _nearest(data.contact.elapsed_s) if data.contact else _closest
	current = event_index
	redraw_as(mode)


func _nearest(seconds: float) -> int:
	var found := 0
	for i in range(1, _points.size()):
		if absf(_points[i].elapsed_s - seconds) < absf(_points[found].elapsed_s - seconds):
			found = i
	return found


func redraw_as(style: String) -> void:
	mode = style
	if _points:
		plane = PlotPlane.new(_points, _closest, size, mode)
	queue_redraw()


func select(index: int) -> void:
	current = index
	queue_redraw()


func _text(at: Vector2, width: float, copy: String, px := 14, color := UI.SUB, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(get_theme_default_font(), at, copy, align, width, px, color)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	if not plane:
		_text(Vector2(15, size.y/2 + 5), size.x-30, _empty, 17, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		if mode == "Height":
			_height_axes()
		else:
			_plan()
		_curve("combined", 3.2)
		_curve("two_body", 2.2, 9.0, 15.0)
		_curve("forecast", 2.4, 2.0, 7.0)
		_marks()
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), UI.SEA if has_focus() else GRID, false, 1.0)


func _height_axes() -> void:
	var box := plane.bounds
	for i in 5:
		var ratio := i / 4.0
		var m := lerpf(plane.minimum_m, plane.maximum_m, ratio)
		var y := plane.height_y(m)
		if i == 0 or plane.maximum_m != plane.minimum_m:
			draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), GRID, 1.0)
			_text(Vector2(1, y+5), box.position.x-11, Units.length(m), 13, UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)
		var x := box.position.x + box.size.x * ratio
		draw_line(Vector2(x, box.position.y), Vector2(x, box.end.y), GRID, 1.0)
		if i == 0 or plane.last_s:
			_text(Vector2(minf(x-60, size.x-125), size.y-21), 120, Units.seconds(plane.last_s * ratio),
				13, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
	var y0 := plane.height_y(0.0)
	draw_line(Vector2(box.position.x, y0), Vector2(box.end.x, y0), Color("658595"), 1.5)


func _plan() -> void:
	var measure := plane.scale_m * 112.0
	if measure > 0.0 and is_finite(measure):
		var unit := pow(10.0, floorf(log(measure) / log(10.0)))
		if unit > 0.0:
			var width := unit * (5 if measure >= 5*unit else (2 if measure >= 2*unit else 1))
			var px := width / plane.scale_m
			var x := fposmod(plane.origin.x, px)
			while x < size.x:
				draw_line(Vector2(x, 0), Vector2(x, size.y), GRID)
				x += px
			var y := fposmod(plane.origin.y, px)
			while y < size.y:
				draw_line(Vector2(0, y), Vector2(size.x, y), GRID)
				y += px
			_scale_bar(px, width)
	_sphere()


func _scale_bar(px: float, m: float) -> void:
	var start := Vector2(20, size.y-19)
	draw_style_box(UI.box(PAPER, 6), Rect2(start-Vector2(7, 31), Vector2(maxf(px, 96)+14, 42)))
	_text(start - Vector2(0, 10), 155, Units.length(m), 13, UI.TEXT)
	for x in [0.0, px]:
		draw_line(start+Vector2(x, -5), start+Vector2(x, 3), UI.TEXT, 1.5)
	draw_line(start, start+Vector2(px, 0), UI.TEXT, 1.5)


func _sphere() -> void:
	var center := plane.origin
	var radius := plane.radius_px
	if radius < 1.0:
		draw_line(center - Vector2(6, 0), center + Vector2(6, 0), UI.SUB, 1.0)
		draw_line(center - Vector2(0, 6), center + Vector2(0, 6), UI.SUB, 1.0)
		return
	# An ideal reference sphere. No relief or surface map is implied.
	draw_circle(center, radius, Color("133047"), true, -1.0, true)
	for i in ceili(radius):
		var f := i / radius
		var point := center - Vector2(0.29, 0.52) * radius * f
		draw_circle(point, radius-i, Color("102538").lerp(Color("386580"), f))
	for direction in [-1, 1]:
		var meridian := PackedVector2Array()
		for i in 49:
			var angle := PI * i / 48.0
			meridian.append(center + Vector2(direction * 0.54 * sin(angle), cos(angle)) * radius)
		draw_polyline(meridian, Color("73b0cb44"), 1.0, true)
		var y: float = center.y + direction * radius * 0.5
		var half := radius * sqrt(0.75)
		draw_line(Vector2(center.x-half, y), Vector2(center.x+half, y), Color("73b0cb44"))
	draw_arc(center, radius, 0.0, TAU, 120, Color("86b2c9"), 1.6, true)
	draw_arc(center, radius-0.7, PI * 1.05, PI * 1.73, 72, Color("cbecff"), 2.0, true)
	if radius > 48:
		var offset := center - Vector2(radius*0.86, 0)
		_text(offset, 1.72*radius, _target.to_upper(), 15, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		_text(offset+Vector2(0, 21), 1.72*radius, "R  "+Units.length(plane.radius_m), 13, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)


func _curve(key: String, width: float, on := 0.0, period := 0.0) -> void:
	var phase := 0.0
	for i in range(1, _points.size()):
		var pair := plane.segment(i, key)
		if not pair:
			phase = 0.0
			continue
		var a: Vector2 = pair[0]
		var b: Vector2 = pair[1]
		if not period:
			draw_line(a, b, INK[key], width, true)
			continue
		# Preserve the stroke pattern across nonuniform sample intervals.
		var length := a.distance_to(b)
		var offset := 0.0
		var direction := a.direction_to(b)
		while offset < length:
			var edge := on if phase < on else period
			var span := minf(edge - phase, length - offset)
			if offset + span <= offset:
				break
			if phase < on:
				draw_line(a + direction*offset, a + direction*(offset+span), INK[key], width, true)
			offset += span
			phase = 0.0 if phase + span >= period else phase + span


func _marks() -> void:
	var event = plane.position(event_index)
	if event != null:
		var accent := UI.RED if _outcome == "Impact" else UI.SEA
		draw_arc(event, 10, 0, TAU, 36, accent, 1.6, true)
		var width := get_theme_default_font().get_string_size(_outcome, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 20
		var x: float = event.x + 43 if event.x < size.x-width-54 else event.x-43-width
		var y: float = event.y + 26 if event.y < 68 else event.y - 56
		var end := Vector2(x if x > event.x else x+width, y+14)
		draw_line(event, end, accent, 1.3, true)
		draw_style_box(UI.box(UI.DARK, 6, accent), Rect2(x, y, width, 28))
		_text(Vector2(x+10, y+19), width, _outcome, 14, accent)
	var selected = plane.position(current)
	if selected == null:
		draw_style_box(UI.box(UI.DARK, 6), Rect2(11, 12, 294, 28))
		_text(Vector2(22, 31), 282, "Sample outside view  ·  Try Full path", 14)
	elif mode == "Height":
		draw_line(Vector2(selected.x, plane.bounds.position.y), Vector2(selected.x, plane.bounds.end.y), UI.SUB, 1.0)
	for key in ["forecast", "two_body", "combined"]:
		var dot = plane.position(current, key)
		if dot == null:
			continue
		draw_circle(dot, 6.0, UI.DARK, true, -1, true)
		if key == "forecast":
			draw_rect(Rect2(dot-Vector2(4,4), Vector2(8,8)), BLUE, false, 2.0)
		elif key == "two_body":
			var diamond := PackedVector2Array()
			for delta in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
				diamond.append(dot + 5.0*delta)
			draw_polyline(diamond, UI.SUN, 2.0, true)
		else:
			draw_circle(dot, 4.0, UI.SEA, true, -1.0, true)


func _gui_input(event: InputEvent) -> void:
	if not plane:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var nearest := current
		var best := INF
		for i in _points.size():
			for key in PlotPlane.CHANNELS:
				var p = plane.position(i, key)
				if p != null:
					var d: float = p.distance_squared_to(event.position)
					if d < best:
						best = d
						nearest = i
		picked.emit(nearest)
		accept_event()
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_HOME: picked.emit(0)
			KEY_END: picked.emit(_points.size()-1)
			KEY_LEFT: picked.emit(maxi(0, current-1))
			KEY_RIGHT: picked.emit(mini(_points.size()-1, current+1))
			_: return
		accept_event()
