extends Control
## Columns are launch delays. Rows are coast durations to sphere entry.
## The two transfer senses remain selectable in the same cell.
const UI = preload("res://client/program/palette.gd")
const Search = preload("res://core/astrodynamics/moving_transfer.gd")
const COLUMNS := 7
const ROWS := 5
const LEFT := 94
const TOP := 59
const PITCH := Vector2(108, 61)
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
var _fastest: Search.Candidate
var _budget := 0.0
var _minimum := 0.0
var _maximum := 0.0


func _ready() -> void:
	for y in ROWS:
		for x in COLUMNS:
			var id := y * COLUMNS + x
			var rect := Rect2(Vector2(LEFT, TOP) + Vector2(x, y) * PITCH, PITCH - Vector2(6, 6))
			var item := UI.button(self, "Cell%d" % id, rect, "—", _choose.bind(id), false, 16)
			item.focus_mode = Control.FOCUS_ALL
			_buttons.append(item)
	clear()


func clear() -> void:
	_cells.clear()
	_channels.clear()
	_selected = null
	_fastest = null
	_waits.clear()
	_spans.clear()
	for button in _buttons:
		button.text = "—"
		button.tooltip_text = ""
		button.disabled = true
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
	for button in _buttons:
		button.text = "…"


func report(cell: Dictionary) -> void:
	var button: Button = _buttons[cell.row * COLUMNS + cell.column]
	if cell.paths.is_empty():
		button.text = "—"
		button.tooltip_text = cell.reason
		return
	var cost := INF
	for path in cell.paths:
		cost = minf(cost, path.required_mps)
	button.text = _amount(cost, cell.paths.size())
	button.tooltip_text = "Preliminary estimate. Review after the grid finishes."


func _amount(cost: float, directions: int) -> String:
	var text := "%.0f" % cost
	if cost > _budget:
		text += " ↑"
	if directions > 1:
		text = "• " + text
	return text


func show_routes(outcome: Search.Result, waits: PackedFloat64Array, spans: PackedFloat64Array, budget: float) -> void:
	clear()
	_budget = budget
	_waits = waits.duplicate()
	_spans = spans.duplicate()
	if not outcome.selected:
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
	select(outcome.selected)


func _id(path: Search.Candidate) -> int:
	return _spans.find(path.duration_s) * COLUMNS + _waits.find(path.departure_s)


func _color(value: float) -> Color:
	# A log scale keeps similar, low-cost departures distinguishable when
	# the opposite sense demands a complete reversal.
	var spread := log(1.0 + _maximum - _minimum)
	var t := log(1.0 + value - _minimum) / spread if spread > 0 else 0.0
	return Color("166b68").lerp(INK, 2.0 * t) if t < 0.5 else INK.lerp(DEEP, 2.0 * t - 1.0)


func select(path: Search.Candidate) -> void:
	_selected = path
	_cells[_id(path)] = path
	for id in _cells:
		var option: Search.Candidate = _cells[id]
		var button: Button = _buttons[id]
		var current := option == path
		var text := _amount(option.required_mps, _channels[id].size())
		button.set_meta("candidate", option)
		button.disabled = false
		button.text = text
		var caption := "Coast from escape to entry" if from_escape else "Fly to sphere entry"
		button.tooltip_text = "Depart after %.6f s\n%s %.6f s\nΔv %.4f m/s\n%d viable path(s)" % [
			option.departure_s, caption, option.duration_s, option.required_mps, _channels[id].size()]
		var color := UI.SUN if option.required_mps > _budget else UI.TEXT
		UI.paint(button, UI.SEA if current else _color(option.required_mps), UI.DARK if current else color)
	queue_redraw()


func _choose(id: int) -> void:
	if _cells.has(id):
		chose.emit(_cells[id])


func earliest() -> Search.Candidate:
	return _fastest


func alternate() -> Search.Candidate:
	if _selected:
		for option in _channels.get(_id(_selected), []):
			if option != _selected:
				return option
	return null


func _label(text: String, origin: Vector2, width: float, color := UI.SUB, px := 14) -> void:
	draw_string(ThemeDB.fallback_font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)


func _draw() -> void:
	_label("COAST  /  s", Vector2(0, 40), LEFT - 6, UI.SUB, 13)
	_label("DEPARTURE DELAY  /  s", Vector2(LEFT, 15), COLUMNS * PITCH.x - 6, UI.SUB, 13)
	for col in _waits.size():
		var delay := _waits[col]
		var ink := UI.SEA if _selected and _selected.departure_s == delay else UI.TEXT
		_label("%.1f" % delay, Vector2(LEFT + col * PITCH.x, 44), PITCH.x - 6, ink)
	for row in _spans.size():
		var span := _spans[row]
		var ink := UI.SEA if _selected and _selected.duration_s == span else UI.TEXT
		_label("%.1f" % span, Vector2(0, TOP + row * PITCH.y + 32), LEFT - 6, ink)
