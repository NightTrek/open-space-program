extends Control
## Read-only catalog for the assembly floor. The host owns part placement,
## the selected design and the full specification sheet.
signal choose(part_id: String)
signal inspect_part(part_id: String)
const Catalog = preload("res://core/parts/catalog.gd")
const Inputs = preload("res://client/controls/inputs.gd")
const Tile = preload("res://client/sandbox/parts_tray/tile.gd")
const Group = preload("res://client/sandbox/parts_tray/category.gd")
const Models = preload("res://client/sandbox/parts_tray/models.gd")
const COLUMNS := 3
const PAGE := 24
const ACTION_FILL := Color("536477")
# A cross-section of both studios. Search, categories and the rest of the
# list keep catalog order. Each ID appears exactly once.
const FIRST := [
	"pod", "swift_cockpit", "radio",
	"kite", "drum", "sprit",
	"swift_wing", "swift_engine", "swift_gear",
	"haven_125", "spine_125", "hostel",
	"dawn", "cell", "sonar",
	"split_160", "veil_400", "bottle",
	"swift_intake", "swift_fuselage", "swift_fin",
	"foothold", "towline", "hatch"]
var results: Array[Dictionary] = []
var start := 0
var picked := ""
# The host can reserve the space below this tray-local coordinate.
var details_bottom := INF:
	set(value):
		if details_bottom == value:
			return
		details_bottom = value
		if _source:
			_position_details()

var _hint := ""
var _category := ""
var _starter_count := 0
var _tiles: Array[Tile] = []
var _groups: Array[Group] = []
var _models := Models.new()
var _details := RichTextLabel.new()
var _source: Button


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("444c59"))
	draw_rect(Rect2(0, 42, 39, size.y - 42), Color("303845"))
	draw_line(Vector2(0, 42), Vector2(size.x, 42), Color("232936"))
	draw_line(Vector2(size.x - 1, 0), size - Vector2(1, 0), Color("96a6ba77"))


func _ready() -> void:
	size = Vector2(270, 692)
	var search := Inputs.field(self, "Search", Rect2(7, 5, 256, 33), "Search parts    ·    Ctrl+F", "", 14)
	search.accessibility_name = "Search parts"
	search.accessibility_description = "Filter by name, fuel, part ID or type. Down moves to the results."
	search.clear_button_enabled = true
	search.text_changed.connect(func(_text): _filter(_category))
	search.gui_input.connect(_search_key)
	search.text_submitted.connect(func(_text): _first_result())
	for mode in ["normal", "focus"]:
		var style := Tile.focus_ring() if mode == "focus" else Tile.box(Color("222934"), Color("77808c"))
		style.content_margin_left = 9
		style.content_margin_right = 6
		search.add_theme_stylebox_override(mode, style)
	_label("Heading", Rect2(44, 44, 216, 29), "", 16, Tile.GOLD)
	var groups := [""] + Catalog.categories()
	var stride := floorf(640.0 / groups.size())
	for i in groups.size():
		var button := Group.new()
		button.category = groups[i]
		var title := "All parts" if not button.category else button.category
		_add(button, "Group" + (button.category if button.category else "All"), title,
			Rect2(4, 46 + stride * i, 31, stride - 3), Color.TRANSPARENT)
		button.accessibility_description = "Browse " + title.to_lower()
		button.pressed.connect(_filter.bind(button.category))
		_groups.append(button)
	for i in PAGE:
		var tile := Tile.new()
		_add(tile, "Part%d" % i, "", Rect2(43 + i % COLUMNS * 74, 76 + floori(i / 3.0) * 72, 69, 67),
			Color("555e69"))
		tile.pressed.connect(_choose.bind(tile))
		tile.gui_input.connect(_input_tile.bind(i))
		_tiles.append(tile)
	_models.position = Vector2(40.5, 73.5)
	_models.size = Vector2(222, 576)
	add_child(_models)
	var browse := Button.new()
	_add(browse, "BrowseAll", "Browse all %d parts" % Catalog.all().size(), Rect2(43, 0, 217, 36), ACTION_FILL)
	browse.text = browse.accessibility_name
	browse.pressed.connect(finish_start)
	var page := _label("Page", Rect2(77, 651, 149, 34), "", 14)
	page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for delta in [-1, 1]:
		var button := Button.new()
		var prev: bool = delta < 0
		_add(button, "Prev" if prev else "Next", "Previous page" if prev else "Next page",
			Rect2(43 if prev else 226, 651, 34, 34), ACTION_FILL)
		button.text = "‹" if prev else "›"
		button.add_theme_font_size_override("font_size", 22)
		button.tooltip_text = button.accessibility_name
		button.pressed.connect(_scroll.bind(delta * PAGE))
	var empty := _label("Empty", Rect2(45, 271, 214, 40), "No matching parts", 16)
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var clear := Button.new()
	_add(clear, "Clear", "Show all parts", Rect2(67, 319, 169, 37), ACTION_FILL)
	clear.text = clear.accessibility_name
	clear.pressed.connect(_clear)
	_details.name = "Details"
	_details.mouse_filter = MOUSE_FILTER_IGNORE
	_details.z_index = 10
	_details.bbcode_enabled = true
	_details.scroll_active = false
	_details.add_theme_font_size_override("normal_font_size", 14)
	var card := Tile.box(Color("222831fa"), Color("929ba8"))
	card.content_margin_left = 13
	card.content_margin_right = 11
	card.content_margin_top = 9
	card.content_margin_bottom = 8
	_details.add_theme_stylebox_override("normal", card)
	_details.hide()
	add_child(_details)
	_filter("")


func _add(button: Button, id: String, label: String, box: Rect2, tint: Color) -> void:
	button.name = id
	button.accessibility_name = label
	button.position = box.position
	button.size = box.size
	Tile.finish(button, tint)
	if button is Tile or button is Group:
		button.focus_entered.connect(_describe.bind(button))
		button.mouse_entered.connect(_describe.bind(button))
		button.focus_exited.connect(_dismiss.bind(button))
		button.mouse_exited.connect(_leave.bind(button))
	add_child(button)


func _label(id: String, box: Rect2, title: String, points: int, color := Tile.PALE) -> Label:
	var label := Label.new()
	label.name = id
	label.text = title
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.position = box.position
	label.size = box.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label


func focus_search() -> void:
	$Search.grab_focus()
	$Search.select_all()


func _shortcut_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_F and event.is_command_or_control_pressed():
		focus_search()
		get_viewport().set_input_as_handled()


func _search_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_DOWN:
		_first_result()
		accept_event()


func _first_result() -> void:
	if results:
		_tiles[0].grab_focus()
	else:
		$Clear.grab_focus()


func cancel_presses() -> void:
	for tile in _tiles:
		tile.cancel_press()


func reset_filters(starting_bay := "") -> void:
	$Search.text = ""
	_filter("", starting_bay)


func finish_start() -> void:
	if not _starter_count:
		return
	var owner := get_viewport().gui_get_focus_owner()
	var id: String = owner.part.id if owner is Tile and owner.get_parent() == self else ""
	_filter("")
	if id:
		for tile in _tiles:
			if tile.visible and tile.part.id == id:
				tile.grab_focus()
				return
		_first_result()


func _clear() -> void:
	reset_filters()
	focus_search()


func _filter(category: String, starting_bay := "") -> void:
	_category = category
	_starter_count = 0
	start = 0
	var query: String = $Search.text.strip_edges()
	results = Catalog.search(query, category)
	if not query and not category:
		results = results.filter(func(part): return part.id not in FIRST)
		for i in range(FIRST.size() - 1, -1, -1):
			var part := Catalog.get_part(FIRST[i])
			if part:
				results.push_front(part)
		# The short page is a prefix of the full list, never a restriction
		# on search, categories or the allowed first part.
		if starting_bay in ["vertical", "horizontal"]:
			var shape := "capsule" if starting_bay == "vertical" else "cockpit"
			var starters := results.filter(func(part): return part.shape == shape)
			_starter_count = mini(PAGE, starters.size())
			results = starters + results.filter(func(part): return part.shape != shape)
	$Heading.text = category if category else "All parts"
	if _starter_count:
		$Heading.text = "Capsules" if starting_bay == "vertical" else "Cockpits"
	for group in _groups:
		group.active = not _starter_count and group.category == category
		group.queue_redraw()
	_refresh()


func set_part(part_id: String, hint: String = "") -> void:
	if picked == part_id and _hint == hint:
		return
	picked = part_id
	_hint = hint
	for tile in _tiles:
		if tile.chosen or (tile.visible and tile.part.id == picked):
			tile.bind(tile.part, picked, _hint)
			if _source == tile:
				_describe(tile)


func _choose(tile: Tile) -> void:
	if not tile.is_visible_in_tree() or tile.disabled:
		return
	set_part(tile.part.id)
	choose.emit(picked)


func _count() -> int:
	return _starter_count if _starter_count else results.size()


func _refresh() -> void:
	var owner := get_viewport().gui_get_focus_owner()
	var total := _count()
	for i in PAGE:
		_tiles[i].bind(results[start + i] if start + i < total else {}, picked, _hint)
	_models.present(_tiles)
	$Empty.visible = results.is_empty()
	$Clear.visible = results.is_empty()
	$BrowseAll.visible = _starter_count > 0
	if _starter_count:
		$BrowseAll.position.y = minf(651, _tiles[_starter_count - 1].get_rect().end.y + 11)
	$Page.visible = not _starter_count
	$Prev.visible = not _starter_count
	$Next.visible = not _starter_count
	$Prev.disabled = start == 0
	$Next.disabled = start + PAGE >= total
	$Page.text = "%d–%d of %d" % [start + 1, mini(start + PAGE, total), total] if total else "0 parts"
	if _source is Tile:
		_describe(_source)
	if owner and is_ancestor_of(owner) and not owner.is_visible_in_tree() and is_visible_in_tree():
		_first_result()


func _scroll(step: int) -> void:
	if _starter_count or (step > 0 and start + PAGE >= results.size()):
		return
	start = maxi(0, start + step)
	_refresh()


func _input_tile(event: InputEvent, index: int) -> void:
	if not _tiles[index].is_visible_in_tree() or _tiles[index].disabled:
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_RIGHT: inspect_part.emit(_tiles[index].part.id)
			MOUSE_BUTTON_WHEEL_UP: _scroll(-COLUMNS)
			MOUSE_BUTTON_WHEEL_DOWN: _scroll(COLUMNS)
			_: return
		accept_event()
	if not event is InputEventKey or not event.pressed:
		return
	var target := start + index
	var last := _count() - 1
	if event.keycode == KEY_MENU or (event.keycode == KEY_F10 and event.shift_pressed):
		if not event.echo:
			inspect_part.emit(_tiles[index].part.id)
		accept_event()
		return
	match event.keycode:
		KEY_UP: target -= COLUMNS
		KEY_DOWN: target += COLUMNS
		KEY_LEFT: target -= 1
		KEY_RIGHT: target += 1
		KEY_PAGEUP: target -= PAGE
		KEY_PAGEDOWN: target += PAGE
		KEY_HOME: target = 0
		KEY_END: target = last
		_: return
	target = clampi(target, 0, last)
	if target < start or target >= start + PAGE:
		start = target - target % PAGE
		_refresh()
	_tiles[target - start].grab_focus()
	accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN and _source:
		_dismiss(_source)


func _leave(button: Button) -> void:
	if button != _source:
		return
	_dismiss(button)
	# A click can give a button hidden focus. Restore only the card for a visible focus ring.
	var focused := get_viewport().gui_get_focus_owner() as Button
	if (focused is Tile or focused is Group) and focused.get_parent() == self and focused.has_focus(true):
		_describe(focused)


func _dismiss(button: Button) -> void:
	if button == _source:
		_details.hide()
		_source = null


func _describe(button: Button) -> void:
	if not button.is_visible_in_tree() or get_viewport().gui_is_dragging():
		_dismiss(button)
		return
	_source = button
	var heading := "[color=#ffce59][font_size=17]%s[/font_size][/color]"
	if button is Group:
		_details.text = heading % button.accessibility_name
		_details.size = Vector2(186, 42)
	elif button is Tile:
		var part: Dictionary = button.part
		# A click can give a tile keyboard focus without a visible ring. Hover alone cannot.
		var focused := button.has_focus()
		var placing: bool = button.chosen and not _hint.is_empty()
		var qualifier := "When this tile has focus" if placing and not focused else ""
		var action := "Enter to choose   ·   Drag to attach" if focused else "Click to choose   ·   Drag to attach"
		var details := Tile.DETAILS if focused else "Right-click for details"
		if placing:
			action = _hint.replace("[", "[lb]")
		_details.text = heading % part.name + "\n%s   ·   %s\n%s\n%s\n[color=#cbd6e2]%s\n%s\n%s[/color]" % [
			part.category, part.family, button.mass, button.capability, qualifier, action, details]
		_details.size = Vector2(322, 187)
		if placing:
			var padding := _details.get_theme_stylebox("normal").get_minimum_size()
			_details.size.y = maxf(_details.size.y, _details.get_content_height() + padding.y)
	else:
		return
	_position_details()
	_details.show()


func _position_details() -> void:
	var bottom := minf(size.y, details_bottom)
	_details.position = Vector2(276, clampf(_source.position.y, 0, maxf(0, bottom - _details.size.y)))
