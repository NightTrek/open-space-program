extends Control
## Columns are launch delays. Rows are coast durations to sphere entry.
## The two transfer senses remain selectable in the same cell.
const UI = preload("res://client/program/palette.gd")
const Search = preload("res://core/astrodynamics/moving_transfer.gd")
const Units = preload("res://client/atlas/perturbation_units.gd")
const COLUMNS := 7
const ROWS := 5
const LEFT := 94
const TOP := 59
const PITCH := Vector2(108, 61)
const CELL := PITCH - Vector2(6, 6)
const INK := Color("123846")
const DEEP := Color("172c40")
signal chose(path: Search.Candidate)
var from_escape := false
var _buttons := []
var _waits := PackedFloat64Array()
var _spans := PackedFloat64Array()
var _cells := {}
var _channels := {}
var _selected: Search.Candidate
var _selection := ColorRect.new()
var _fastest: Search.Candidate
var _budget := 0.0
var _minimum := 0.0
var _maximum := 0.0


func _ready() -> void:
	for y in ROWS:
		for x in COLUMNS:
			var id := y * COLUMNS + x
			var rect := Rect2(Vector2(LEFT, TOP) + Vector2(x, y) * PITCH, CELL)
			var item := UI.button(self, "Cell%d" % id, rect, "—", _choose.bind(id), false, 16)
			_buttons.append(item)
	_selection.name = "Selection"
	_selection.color = UI.DARK
	_selection.size = Vector2(26, 3)
	_selection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_selection)
	clear()


func clear() -> void:
	_cells.clear()
	_channels.clear()
	_selected = null
	_selection.hide()
	_fastest = null
	_waits.clear()
	_spans.clear()
	for button in _buttons:
		button.text = "—"
		button.tooltip_text = ""
		button.accessibility_name = ""
		button.accessibility_description = ""
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		if button.has_meta("candidate"):
			button.remove_meta("candidate")
	queue_redraw()


# The grid can draw partial costs while the worker is running. They stay
# read-only until the full result and its observation identity arrive.
func begin(waits: PackedFloat64Array, spans: PackedFloat64Array, budget: float) -> void:
	clear()
	_waits = waits.duplicate()
	_spans = spans.duplicate()
	_budget = budget
	for id in _buttons.size():
		_buttons[id].text = "…"
		_buttons[id].accessibility_name = _location(id) + ". Searching."


func _location(id: int) -> String:
	return "Row %d, column %d" % [floori(id / float(COLUMNS)) + 1, id % COLUMNS + 1]


func _unavailable(id: int, reason: String) -> void:
	var button: Button = _buttons[id]
	button.text = "—"
	button.accessibility_name = _location(id) + ". Unavailable."
	button.accessibility_description = reason if reason else "No valid encounter for these times."
	button.tooltip_text = button.accessibility_description


func report(cell: Dictionary) -> void:
	var id: int = cell.row * COLUMNS + cell.column
	if cell.paths.is_empty():
		_unavailable(id, cell.reason)
		return
	var button: Button = _buttons[id]
	var cost := INF
	for path in cell.paths:
		cost = minf(cost, path.required_mps)
	button.text = _amount(button, cost, cell.paths.size())
	button.accessibility_name = "%s. Estimated delta-v %.4f m/s." % [_location(id), cost]
	button.accessibility_description = "Preliminary estimate. Review after the grid finishes."
	button.tooltip_text = button.accessibility_name + "\n" + button.accessibility_description


func _amount(button: Button, cost: float, directions: int) -> String:
	var prefix := "• " if directions > 1 else ""
	var suffix := " ↑" if cost > _budget else ""
	var text := prefix + ("%.0f" % cost) + suffix
	# A wide label expands the button's hit area into the next column.
	# Allow for the border while the worker's estimate is still disabled.
	var font := button.get_theme_font("font")
	var points := button.get_theme_font_size("font_size")
	var room := CELL.x - button.get_theme_stylebox("disabled").get_minimum_size().x
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > room:
		return prefix + Units.scientific(cost) + suffix
	return text


func show_routes(outcome: Search.Result, waits: PackedFloat64Array, spans: PackedFloat64Array, budget: float) -> void:
	clear()
	_budget = budget
	_waits = waits.duplicate()
	_spans = spans.duplicate()
	if not outcome.selected:
		for id in _buttons.size():
			_unavailable(id, outcome.reason)
		return
	_fastest = outcome.selected
	_minimum = outcome.selected.required_mps
	_maximum = _minimum
	for path in outcome.candidates:
		var id := _id(path)
		if not _cells.has(id):
			_cells[id] = path
			_channels[id] = []
		_channels[id].append(path)
		if path.capture_s < _fastest.capture_s:
			_fastest = path
		_minimum = minf(_minimum, path.required_mps)
		_maximum = maxf(_maximum, path.required_mps)
	for id in _buttons.size():
		if not _cells.has(id):
			_unavailable(id, "")
	select(outcome.selected)


func _id(path: Search.Candidate) -> int:
	return _spans.find(path.duration_s) * COLUMNS + _waits.find(path.departure_s)


func _color(value: float) -> Color:
	# A log scale keeps similar, low-cost departures distinguishable when
	# the opposite sense demands a complete reversal.
	var spread := log(1.0 + _maximum - _minimum)
	var t := log(1.0 + value - _minimum) / spread if spread > 0 else 0.0
	return Color("166b68").lerp(INK, 2.0 * t) if t < 0.5 else INK.lerp(DEEP, 2.0 * t - 1.0)


func _direction(path: Search.Candidate) -> String:
	var near := path.branch == Search.Branch.NEAREST
	if from_escape:
		return "Prograde" if near else "Retrograde"
	return "Nearer velocity" if near else "Opposite"


func _describe(id: int, button: Button, path: Search.Candidate, current: bool) -> void:
	var state := "Selected. " if current else ""
	button.accessibility_name = "%s%s. %s. Total delta-v %.4f m/s." % [
		state, _location(id), _direction(path), path.required_mps]
	# The row holds the requested duration. The solved encounter can differ,
	# and a departure from parking must first leave the planet's sphere.
	var start: float = path.get("escape_s") if from_escape else path.departure_s
	var origin := "escape" if from_escape else "departure"
	var balance := _budget - path.required_mps
	var amount := "%.4f" % absf(balance)
	if balance != 0.0 and amount == "0.0000":
		amount = "Less than 0.0001"
	var paths := "One viable path."
	var other := _other(path)
	if other:
		var action := "" if current else " Select this cell first."
		paths = "Two viable paths.%s\nUse Other path for %s at %.4f m/s." % [
			action, _direction(other), other.required_mps]
	var detail := [
		"Depart after %.6f s." % path.departure_s,
		"Coast from %s to sphere entry %.6f s." % [origin, path.encounter_s - start],
		"%.4f m/s available. %s m/s %s." % [_budget, amount, "short" if balance < 0.0 else "remaining"],
		paths,
	]
	button.accessibility_description = " ".join(detail).replace("\n", " ")
	button.tooltip_text = button.accessibility_name + "\n" + "\n".join(detail)


func select(path: Search.Candidate) -> void:
	_selected = path
	_cells[_id(path)] = path
	for id in _cells:
		var option: Search.Candidate = _cells[id]
		var button: Button = _buttons[id]
		var current := option == path
		var text := _amount(button, option.required_mps, _channels[id].size())
		button.set_meta("candidate", option)
		button.disabled = false
		button.focus_mode = Control.FOCUS_ALL
		button.text = text
		_describe(id, button, option, current)
		if current:
			_selection.position = button.position + Vector2((button.size.x - _selection.size.x) * 0.5, button.size.y - 10)
			_selection.show()
		var color := UI.SUN if option.required_mps > _budget else UI.TEXT
		UI.paint(button, UI.SEA if current else _color(option.required_mps), UI.DARK if current else color)
	queue_redraw()


func _choose(id: int) -> void:
	if _cells.has(id):
		chose.emit(_cells[id])


func earliest() -> Search.Candidate:
	return _fastest


func alternate() -> Search.Candidate:
	return _other(_selected)


func _other(path: Search.Candidate) -> Search.Candidate:
	if path:
		for option in _channels.get(_id(path), []):
			if option != path:
				return option
	return null


func _label(text: String, origin: Vector2, width: float, color := UI.SUB, px := 14) -> void:
	draw_string(ThemeDB.fallback_font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)


func _axis_seconds(seconds: float) -> String:
	var text := "%.1f" % seconds
	if seconds > 0.0 and text == "0.0":
		# Keep both axes in seconds, even below the six-decimal readout.
		return String.num(seconds, 6) if seconds >= 1e-6 else Units.scientific(seconds)
	return text


func _draw() -> void:
	_label("COAST  /  s", Vector2(0, 40), LEFT - 6, UI.SUB, 13)
	_label("DEPARTURE DELAY  /  s", Vector2(LEFT, 15), COLUMNS * PITCH.x - 6, UI.SUB, 13)
	for col in _waits.size():
		var delay := _waits[col]
		var ink := UI.SEA if _selected and _selected.departure_s == delay else UI.TEXT
		_label(_axis_seconds(delay), Vector2(LEFT + col * PITCH.x, 44), PITCH.x - 6, ink)
	for row in _spans.size():
		var span := _spans[row]
		var ink := UI.SEA if _selected and _selected.duration_s == span else UI.TEXT
		_label(_axis_seconds(span), Vector2(0, TOP + row * PITCH.y + 32), LEFT - 6, ink)
