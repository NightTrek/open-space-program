extends Control
## Trials are discrete observations. Interpolating between them would
## imply a usable trajectory through a contact or an unresolved region.
const UI = preload("res://client/program/palette.gd")
const Units = preload("res://client/atlas/perturbation_units.gd")
const Graph = preload("res://client/atlas/perturbation_graph.gd")
const PLOT := Rect2(100, 19, 597, 119)
const NO_PASS := 157.0
const HEADER := 198
const ROWS := 229
const ROW := 29
const COLUMNS := [10, 78, 260, 428, 580]
signal picked(index: int)
var records := []
var current := -1
var _request := {}
var _first := 0
var _peak := 0.0


func _ready() -> void:
	focus_mode = FOCUS_ALL
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_CROSS
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	accessibility_name = "Flyby trials"
	accessibility_description = "Choose a point or row. Use arrows, Home, End or Page Up and Page Down to inspect every trial."
	tooltip_text = accessibility_description


static func component(value: float) -> String:
	if value == 0:
		return "0"
	var prefix := "+" if value > 0 else ""
	if absf(value) < 1e-6 or absf(value) >= 1e6:
		return prefix + Units.scientific(value, 6)
	return prefix + String.num(value, 9)


static func signed_distance(value: Variant) -> String:
	return ("+" if value != null and value > 0.0 else "") + Units.length(value)


static func label(status: String) -> String:
	match status:
		"pass": return "First minimum"
		"contact": return "Contact"
		"endpoint": return "Endpoint"
		_: return "Unresolved"


static func ink(status: String) -> Color:
	match status:
		"pass": return UI.SEA
		"contact": return UI.RED
		_: return UI.SUN


func clear(request := {}) -> void:
	records = []
	current = -1
	_first = 0
	_request = request
	if request and (request.target_altitude_m < 0 or request.upper_mps < request.lower_mps or
			not is_finite(request.upper_mps - request.lower_mps)):
		_request = {}
	_peak = _request.get("target_altitude_m", 0.0)
	queue_redraw()


func append(trials: Array) -> void:
	for trial in trials:
		if trial.status == "pass":
			_peak = maxf(_peak, trial.altitude_m)
	records.append_array(trials)


func _capacity() -> int:
	return maxi(1, floori((size.y - ROWS) / ROW))


func select(index: int) -> void:
	current = index
	_first = clampi(_first, maxi(0, current - _capacity() + 1), maxi(0, current))
	queue_redraw()


func _text(at: Vector2, width: float, copy: String, color := UI.SUB, px := 14,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(get_theme_default_font(), at, copy, align, width, px, color)


func _y(m: float) -> float:
	return PLOT.end.y - PLOT.size.y * (m / _peak) if _peak else PLOT.end.y


func _point(trial: Dictionary) -> Vector2:
	var span: float = _request.upper_mps - _request.lower_mps
	var ratio: float = (trial.offset_mps - _request.lower_mps) / span if span > 0.0 else 0.5
	return Vector2(PLOT.position.x + ratio*PLOT.size.x, _y(trial.altitude_m) if trial.status == "pass" else NO_PASS)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Graph.PAPER)
	if _request:
		_grid()
		for trial in records:
			_mark(trial)
		if current >= 0:
			var p := _point(records[current])
			draw_arc(p, 8, 0, TAU, 30, UI.TEXT, 1.5, true)
			_mark(records[current])
	if not records:
		_text(Vector2(15, 98), size.x-30, "Run the search to compare first passes.", UI.SUB, 16, HORIZONTAL_ALIGNMENT_CENTER)
	_table()
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), UI.SEA if has_focus() else Graph.GRID, false)


func _grid() -> void:
	for i in 3:
		var ratio := i * 0.5
		var m := ratio * _peak
		var y := _y(m)
		if i == 0 or _peak:
			draw_line(Vector2(PLOT.position.x, y), Vector2(PLOT.end.x, y), Graph.GRID)
			_text(Vector2(1, y+5), 92, Units.length(m), UI.SUB, 13, HORIZONTAL_ALIGNMENT_RIGHT)
		if _request.lower_mps == _request.upper_mps and i != 1:
			continue
		var x := PLOT.position.x + ratio*PLOT.size.x
		var speed := lerpf(_request.lower_mps, _request.upper_mps, ratio)
		draw_line(Vector2(x, PLOT.position.y), Vector2(x, NO_PASS+7), Graph.GRID)
		_text(Vector2(minf(size.x-153, x-75), 186), 150, component(speed)+" m/s", UI.SUB, 13, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(1, NO_PASS+4), 92, "No pass", UI.SUB, 13, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(PLOT.position.x, NO_PASS), Vector2(PLOT.end.x, NO_PASS), Graph.GRID)
	var target_y := _y(_request.target_altitude_m)
	draw_dashed_line(Vector2(PLOT.position.x, target_y), Vector2(PLOT.end.x, target_y), Graph.BLUE, 1.5, 6.0)
	_text(Vector2(PLOT.end.x + 7, target_y+4), 46, "Goal", Graph.BLUE, 13)


func _mark(trial: Dictionary) -> void:
	var p := _point(trial)
	var color := ink(trial.status)
	draw_circle(p, 5, Graph.PAPER)
	if trial.status == "pass":
		draw_circle(p, 3.5, color, true, -1.0, true)
	elif trial.status == "contact":
		for d in [Vector2(4,4), Vector2(4,-4)]:
			draw_line(p-d, p+d, color, 2.0, true)
	else:
		draw_rect(Rect2(p-Vector2(3,3), Vector2(6,6)), color, false, 1.5)


func _row(y: float, cells: Array, status := "") -> void:
	for i in cells.size():
		var right: int = COLUMNS[i+1] if i+1 < cells.size() else int(size.x)
		var color := UI.SUB if not status else ink(status) if i == 4 else UI.TEXT
		_text(Vector2(COLUMNS[i], y), right-COLUMNS[i]-8, cells[i], color)


func _table() -> void:
	draw_rect(Rect2(1, HEADER, size.x-2, ROWS-HEADER), UI.PANEL)
	_row(HEADER+20, ["Trial", "Component  /  m/s", "First altitude", "Signed miss", "Reading"])
	for i in range(_first, mini(records.size(), _first+_capacity())):
		var trial: Dictionary = records[i]
		var y := ROWS + (i-_first)*ROW
		if i == current:
			draw_rect(Rect2(1, y, size.x-2, ROW), UI.EDGE)
			draw_rect(Rect2(1, y, 3, ROW), UI.SEA)
		_row(y+20, [str(i+1), component(trial.offset_mps), Units.length(trial.get("altitude_m")),
			signed_distance(trial.get("residual_m")), "Match" if trial.get("matched", false) else label(trial.status)], trial.status)


func _choose(index: int) -> void:
	picked.emit(clampi(index, 0, records.size()-1))
	accept_event()


func _gui_input(event: InputEvent) -> void:
	if not records:
		return
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_HOME: _choose(0)
			KEY_END: _choose(records.size()-1)
			KEY_PAGEUP: _choose(current-_capacity())
			KEY_PAGEDOWN: _choose(current+_capacity())
			KEY_LEFT, KEY_UP: _choose(current-1)
			KEY_RIGHT, KEY_DOWN: _choose(current+1)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: _choose(current-1)
			MOUSE_BUTTON_WHEEL_DOWN: _choose(current+1)
			MOUSE_BUTTON_LEFT:
				if event.position.y >= ROWS:
					var index := _first + floori((event.position.y-ROWS) / ROW)
					if index < records.size():
						_choose(index)
				elif event.position.y < HEADER:
					var best := INF
					var chosen := current
					for i in records.size():
						var distance := _point(records[i]).distance_squared_to(event.position)
						if distance <= best:
							chosen = i
							best = distance
					_choose(chosen)
