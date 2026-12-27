extends Control
## A page of reusable buttons. Selection and filtering live in the shelf.
const UI = preload("res://client/program/palette.gd")
const Look = preload("res://client/drafting/assembly_style.gd")
const Entry = preload("res://client/drafting/assembly_entry.gd")
const STRIDE := 55.0
const PAGER := 37.0
signal picked(index: int)
var rows := []
var index := -1
var first := 0
var buttons := []
var _draw_row: Callable
var _empty: Label
var _range: Label


func _ready() -> void:
	var visible_rows := maxi(1, floori((size.y-PAGER)/STRIDE))
	for i in visible_rows:
		var button := Entry.new()
		button.name = "Row%d" % i
		button.position.y = STRIDE*i
		button.size = Vector2(size.x, 50)
		button.pressed.connect(_choose.bind(i))
		button.gui_input.connect(_scroll)
		add_child(button)
		buttons.append(button)
	var y := size.y-PAGER
	UI.button(self, "Previous", Rect2(0, y, 44, 35), "‹", _page.bind(-1), false, 21)
	UI.button(self, "Next", Rect2(size.x-44, y, 44, 35), "›", _page.bind(1), false, 21)
	Look.quiet($Previous)
	Look.quiet($Next)
	_range = UI.text(self, Rect2(49, y, size.x-98, 35), "", 14, UI.SUB)
	_range.name = "Range"
	_range.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty = UI.text(self, Rect2(12, 4, size.x-24, y-14), "", 15, UI.SUB)
	_empty.name = "Empty"
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func describe_pages(items: String) -> void:
	$Previous.accessibility_name = "Previous page of " + items
	$Next.accessibility_name = "Next page of " + items


func present(source: Array, selected: int, empty: String, draw_row: Callable) -> void:
	rows = source
	index = selected
	first = _start(maxi(index, 0))
	_empty.text = empty
	_draw_row = draw_row
	_refresh()


func _start(at: int) -> int:
	return at - at % buttons.size()


func _refresh() -> void:
	var count := rows.size()
	var end := mini(count, first + buttons.size())
	for i in buttons.size():
		var entry: Entry = buttons[i]
		var at := first+i
		entry.visible = at < count
		if entry.visible:
			entry.present(_draw_row.call(rows[at]), index == at)
	_empty.visible = count == 0
	$Previous.disabled = first == 0
	$Next.disabled = end == count
	$Previous.visible = count > buttons.size()
	$Next.visible = $Previous.visible
	_range.text = "%d – %d   of   %d" % [first+1, end, count] if $Previous.visible else ""


func _choose(offset: int) -> void:
	_pick(first + offset)


func _pick(at: int, focus := true) -> void:
	if rows.is_empty():
		return
	index = clampi(at, 0, rows.size()-1)
	first = _start(index)
	_refresh()
	if focus:
		current().grab_focus()
	picked.emit(index)


func current() -> Button:
	return buttons[maxi(0, index-first)] if rows else null


func _scroll(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_page(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			accept_event()


func _gui_input(event: InputEvent) -> void:
	_scroll(event)


func _page(direction: int) -> void:
	var next := first + buttons.size()*direction
	if next >= 0 and next < rows.size():
		_pick(next)


func navigate(key: Key, focus := true) -> bool:
	match key:
		KEY_UP: _pick(index-1, focus)
		KEY_DOWN: _pick(index+1, focus)
		KEY_HOME: _pick(0, focus)
		KEY_END: _pick(rows.size()-1, focus)
		KEY_PAGEUP: _pick(maxi(0, index)-buttons.size(), focus)
		KEY_PAGEDOWN: _pick(maxi(0, index)+buttons.size(), focus)
		_: return false
	return true
