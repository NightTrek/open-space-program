extends Control
## Read-only view of the installed hardware. The bay owns selection and editing.
const Catalog = preload("res://core/parts/catalog.gd")
const UI = preload("res://client/program/palette.gd")
const Tile = preload("res://client/sandbox/stage_strip/tile.gd")

signal selected(part_id: int)

var _scroll := ScrollContainer.new()
var _rows := Control.new()
var _detail := Label.new()
var _tiles: Array[Tile] = []
var _events := []
var _plan
var _choice := 0
var _focus: Tile
var _hover: Tile
var _tip: Tile


func _init() -> void:
	size = Vector2(66, 476)
	mouse_filter = MOUSE_FILTER_IGNORE
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_scroll)
	_rows.name = "Rows"
	_rows.mouse_filter = MOUSE_FILTER_IGNORE
	_scroll.add_child(_rows)
	var bar := _scroll.get_v_scroll_bar()
	bar.value_changed.connect(func(_value): _show_detail.call_deferred())
	for style in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var box := UI.box(Color("19212b") if style == "scroll" else Color("8998a1"), 2)
		box.content_margin_left = 3
		box.content_margin_right = 3
		bar.add_theme_stylebox_override(style, box)
	_detail.name = "Detail"
	_detail.mouse_filter = MOUSE_FILTER_IGNORE
	_detail.add_theme_font_size_override("font_size", 14)
	_detail.add_theme_color_override("font_color", UI.TEXT)
	var tip := UI.box(Color("101c27"), 4, Color("617687"))
	tip.content_margin_left = 8
	tip.content_margin_right = 8
	tip.content_margin_top = 6
	tip.content_margin_bottom = 6
	_detail.add_theme_stylebox_override("normal", tip)
	_detail.hide()
	add_child(_detail)


func present(bench) -> void:
	# Match the inspector's Fire / Drop filter, including isolated hardware.
	var events := []
	for item in bench.resolved().parts:
		var part := Catalog.get_part(item.part_id)
		var release: bool = part.specs.has("release_ns")
		if release or not part.engine.is_empty():
			events.append({"id":item.id, "stage":item.stage, "enabled":item.enabled, "release":release, "name":part.name})
	events.sort_custom(func(a, b): return a.stage < b.stage if a.stage != b.stage else a.id < b.id)
	var replace: bool = _plan != bench or _events != events
	if not replace and _choice == bench.selected:
		return
	var restore := _focus.part_id if _focus and _plan == bench else 0
	_choice = bench.selected
	if replace:
		_plan = bench
		_events = events
		_rebuild()
	for tile in _tiles:
		tile.mark(tile.part_id == _choice)
		if restore and tile.part_id == restore:
			tile.grab_focus()
			# The rebuilt list still has the previous scroll offset until layout.
			if replace:
				_reveal.call_deferred(tile)
		elif not restore and tile.part_id == _choice:
			_reveal.call_deferred(tile)


func _header(stage: int, y: float, first: bool) -> float:
	var label := Label.new()
	label.name = "Stage%d" % stage
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color("ffd08a"))
	var box := UI.box(Color("392f23"), 3, Color("88683e"))
	label.add_theme_stylebox_override("normal", box)
	var number := "%02d" % stage
	# Keep every digit of a large stage without making the strip wider.
	for i in range(number.length() - 6, 0, -6):
		number = number.insert(i, "\n")
	label.text = number
	label.accessibility_name = "Stage %02d" % stage
	if first:
		var cue := UI.text(label, Rect2(0, 1, Tile.EXTENT.x, 19), "First", 13)
		cue.name = "First"
		cue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.content_margin_top = cue.position.y + cue.size.y
		label.accessibility_name += ", First"
	_rows.add_child(label)
	label.position.y = y
	label.size = Vector2(Tile.EXTENT.x, maxf(22, label.get_combined_minimum_size().y))
	return label.size.y


func _rebuild() -> void:
	_focus = null
	_hover = null
	_tip = null
	_detail.hide()
	_tiles.clear()
	for item in _rows.get_children():
		_rows.remove_child(item)
		item.queue_free()
	# Off hardware stays editable but does not advance the firing order.
	var active := {}
	for event in _events:
		if event.enabled:
			active[event.stage] = active.get(event.stage, 0) + 1
	var y := 0.0
	var stage := -1
	var previous := -1
	var order := ""
	for data in _events:
		if stage != data.stage:
			stage = data.stage
			if y:
				y += 4
			var count: int = active.get(stage, 0)
			y += _header(stage, y, count > 0 and previous < 0) + 1
			if count > 0:
				order = "First" if previous < 0 else "After %02d" % previous
				if count > 1:
					order += "   ·   %d together" % count
				previous = stage
		var tile := Tile.new(data, order)
		tile.position.y = y
		_rows.add_child(tile)
		if _tiles:
			var prior: Tile = _tiles.back()
			prior.focus_neighbor_bottom = prior.get_path_to(tile)
			tile.focus_neighbor_top = tile.get_path_to(prior)
		_tiles.append(tile)
		tile.pressed.connect(selected.emit.bind(tile.part_id))
		tile.focus_entered.connect(_inspect.bind(tile, true, true))
		tile.focus_exited.connect(_inspect.bind(tile, false, true))
		tile.mouse_entered.connect(_inspect.bind(tile, true, false))
		tile.mouse_exited.connect(_inspect.bind(tile, false, false))
		tile.gui_input.connect(_travel)
		y += Tile.EXTENT.y + 2
	var height := maxf(0, y - 2)
	_rows.custom_minimum_size = Vector2(Tile.EXTENT.x, height)
	_scroll.visible = not _tiles.is_empty()
	var overflow := height > size.y
	_scroll.mouse_filter = MOUSE_FILTER_STOP if overflow else MOUSE_FILTER_IGNORE
	_scroll.size = Vector2(size.x if overflow else Tile.EXTENT.x, minf(size.y, height))
	_scroll.position = Vector2(0 if overflow else (size.x - Tile.EXTENT.x) / 2, size.y - _scroll.size.y)
	_scroll.scroll_vertical = 0


func _travel(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_HOME, KEY_END]:
		_tiles[0 if event.keycode == KEY_HOME else -1].grab_focus()
		accept_event()


func _reveal(tile: Tile) -> void:
	if not is_instance_valid(tile) or not tile.is_visible_in_tree() or (_focus and tile != _focus):
		return
	_scroll.ensure_control_visible(tile)
	if tile == _tiles[0]:
		_scroll.scroll_vertical = 0


func _inspect(tile: Tile, entered: bool, keyboard: bool) -> void:
	if keyboard:
		_focus = tile if entered else null
		if entered:
			_reveal(tile)
	else:
		_hover = tile if entered else null
	if entered:
		_tip = tile
	elif _tip == tile:
		_tip = _focus if _focus else _hover
	_show_detail()


func _show_detail() -> void:
	if not _tip or not _scroll.get_global_rect().intersects(_tip.get_global_rect()):
		_detail.hide()
		return
	_detail.text = _tip.hint
	_detail.reset_size()
	var y := _tip.global_position.y - global_position.y + (_tip.size.y - _detail.size.y) / 2
	_detail.position = Vector2(-_detail.size.x - 7, clampf(y, 0, size.y - _detail.size.y))
	_detail.show()
