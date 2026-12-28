extends "res://tests/astrodynamics/survey_ui.gd"
## Exercise real completed searches and Godot's built-in button navigation.
const Decimal = preload("res://client/controls/decimal.gd")
const Grid = preload("res://client/atlas/route_grid.gd")
const Search = preload("res://core/astrodynamics/moving_transfer.gd")
const CLOCK := 10782000.003125


# Replay the actual draw calls on a hidden grid so the same heading and
# text-width checks run with or without a display.
class Headings extends Grid:
	var columns := []
	var rows := []
	var clipped := []

	func _label(text: String, origin: Vector2, width: float, _color := UI.SUB, px := 14) -> void:
		if origin.y >= TOP:
			rows.append(text)
		elif width == CELL.x:
			columns.append(text)
		else:
			return
		if ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			clipped.append(text)

	func read(waits: PackedFloat64Array, spans: PackedFloat64Array) -> void:
		columns.clear()
		rows.clear()
		begin(waits, spans, 0.0)
		_draw()


func _key(code: Key, character := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.unicode = character
		event.pressed = down
		root.push_input(event, true)


func _cell(id: int) -> Button:
	return routes.get_node("Grid/Cell%d" % id)


func _marked(cell: Button) -> bool:
	var mark := routes.get_node_or_null("Grid/Selection") as ColorRect
	return mark != null and mark.is_visible_in_tree() and mark.mouse_filter == Control.MOUSE_FILTER_IGNORE \
		and cell.get_global_rect().encloses(mark.get_global_rect()) and mark.size.x > 0 and mark.size.y > 0


func _direction(path: Search.Candidate, parking: bool) -> String:
	var near := path.branch == Search.Branch.NEAREST
	if parking:
		return "Prograde" if near else "Retrograde"
	return "Nearer velocity" if near else "Opposite"


func _check_grid(tag: String, parking: bool, available: float) -> void:
	var faults := {"position":[], "direction":[], "cost":[], "departure":[], "coast":[],
		"budget":[], "paths":[], "selected":[], "tooltip":[], "compact":[]}
	var single := 0
	var dual := 0
	for id in 35:
		var cell := _cell(id)
		if cell.disabled or not cell.has_meta("candidate"):
			continue
		var path: Search.Candidate = cell.get_meta("candidate")
		var title := cell.accessibility_name
		var detail := cell.accessibility_description
		var direction := _direction(path, parking)
		var start: float = path.get("escape_s") if parking else path.departure_s
		var origin := "escape" if parking else "departure"
		var coast := "Coast from %s to sphere entry %.6f s" % [origin, path.encounter_s - start]
		var delay := "Depart after %.6f s" % path.departure_s
		var cost := "%.4f m/s" % path.required_mps
		var margin := "%.4f m/s %s" % [absf(available - path.required_mps),
			"short" if path.required_mps > available else "remaining"]
		var other: Search.Candidate
		for candidate in routes.result.candidates:
			if candidate != path and candidate.departure_s == path.departure_s and candidate.duration_s == path.duration_s:
				other = candidate
		if not title.contains("Row %d, column %d" % [floori(id / 7.0) + 1, id % 7 + 1]):
			faults.position.append(id)
		if not title.contains(direction):
			faults.direction.append(id)
		if not title.contains("delta-v " + cost):
			faults.cost.append(id)
		if not detail.contains(delay):
			faults.departure.append(id)
		if not detail.contains(coast):
			faults.coast.append(id)
		if not detail.contains("%.4f m/s available" % available) or not detail.contains(margin):
			faults.budget.append(id)
		if other:
			dual += 1
			if not detail.contains("Two viable paths") or not detail.contains("Other path") \
					or not detail.contains(_direction(other, parking)) or not detail.contains("%.4f m/s" % other.required_mps):
				faults.paths.append(id)
		else:
			single += 1
			if not detail.contains("One viable path") or detail.contains("Other path"):
				faults.paths.append(id)
		if title.begins_with("Selected") != (path == routes.selection):
			faults.selected.append(id)
		if not cell.tooltip_text.contains(direction) or not cell.tooltip_text.contains(coast) or not cell.tooltip_text.contains(cost):
			faults.tooltip.append(id)
		var amount := "%.0f" % path.required_mps
		if path.required_mps > available:
			amount += " ↑"
		if other:
			amount = "• " + amount
		if cell.text != amount or cell.size != Vector2(102, 55) or cell.focus_mode != Control.FOCUS_ALL:
			faults.compact.append(id)
	for field in faults:
		check("route." + tag + "." + field, faults[field], [])
	check("route." + tag + ".coverage", single + dual == 35 and single > 0 and dual > 0, true)


func _keyboard() -> void:
	var picked := []
	routes.grid.chose.connect(func(path): picked.append(path))
	var original = routes.selection
	for i in 9:
		_key(KEY_TAB)
	check("route.tab", _cell(0).has_focus(true), true)
	_key(KEY_RIGHT)
	_key(KEY_DOWN)
	check("route.arrows", _cell(8).has_focus(true) and routes.selection == original and picked.is_empty(), true)
	_key(KEY_ENTER)
	var first = _cell(8).get_meta("candidate")
	check("route.enter", picked == [first] and routes.selection == first and _cell(8).has_focus(true), true)
	_key(KEY_TAB)
	_key(KEY_SPACE)
	var next = _cell(9).get_meta("candidate")
	check("route.space", picked == [first, next] and routes.selection == next, true)
	_key(KEY_RIGHT)
	check("route.independent", _cell(10).has_focus(true) and _marked(_cell(9)) and not _marked(_cell(10)), true)
	check("route.announced", _cell(9).accessibility_name.begins_with("Selected") \
		and not _cell(8).accessibility_name.begins_with("Selected"), true)
	# Other path belongs to the selected cell even after focus moves.
	check("route.other_order", _cell(10).accessibility_description.contains("Select this cell first") \
		and not _cell(9).accessibility_description.contains("Select this cell first"), true)
	await capture("route_focus")
	for i in 25:
		_key(KEY_TAB)
	check("route.exit", routes.get_node("Alternate").has_focus(true), true)
	var other = routes.grid.alternate()
	_key(KEY_ENTER)
	check("route.reverse", other != null and routes.selection == other and routes.selection.branch != next.branch, true)
	check("route.reverse_label", _cell(9).accessibility_name.contains("Retrograde") \
		and _cell(9).accessibility_description.contains("Prograde") and _marked(_cell(9)), true)
	check("route.inspect_excess", not _cell(9).disabled and _cell(9).text.contains("↑") \
		and _cell(9).accessibility_description.contains("short") and not routes.get_node("Preview").disabled, true)
	_key(KEY_ENTER)
	check("route.return", routes.selection == next and _cell(9).accessibility_name.contains("Prograde") \
		and _cell(9).accessibility_description.contains("remaining"), true)


func _budget_and_progress() -> void:
	# Replay an actual completed grid and a worker report on a separate
	# control. The live comparison and the craft keep their original budget.
	var grid := Grid.new()
	grid.hide()
	grid.from_escape = true
	root.add_child(grid)
	var waits: PackedFloat64Array = routes.grid._waits
	var spans: PackedFloat64Array = routes.grid._spans
	var budget: float = routes.result.selected.required_mps
	var button: Button = grid.get_node("Cell24")
	grid.show_routes(routes.result, waits, spans, budget)
	check("route.equal", not button.text.contains("↑") and button.accessibility_description.contains("0.0000 m/s remaining"), true)
	grid.show_routes(routes.result, waits, spans, budget - 1.0)
	check("route.lower", button.text.contains("↑") and button.accessibility_description.contains("1.0000 m/s short"), true)
	grid.show_routes(routes.result, waits, spans, budget - 0.00001)
	check("route.small_deficit", button.text.contains("↑") and button.accessibility_description.to_lower().contains("less than 0.0001 m/s short"), true)
	grid.show_routes(routes.result, waits, spans, budget + 1.0)
	check("route.higher", not button.text.contains("↑") and button.accessibility_description.contains("1.0000 m/s remaining"), true)
	grid.begin(waits, spans, budget)
	check("route.searching", button.disabled and not button.has_meta("candidate") \
		and button.accessibility_name.contains("Searching") and button.accessibility_description.is_empty(), true)
	for report in routes.result.cells:
		if report.row * 7 + report.column == 24:
			grid.report(report)
	check("route.preliminary", button.disabled and button.focus_mode == Control.FOCUS_NONE \
		and not button.has_meta("candidate") and button.accessibility_description.contains("Preliminary"), true)
	grid.clear()
	check("route.reset", button.disabled and button.text == "—" and button.tooltip_text.is_empty() \
		and button.accessibility_description.is_empty() and not button.accessibility_name.contains("Selected"), true)
	grid.show_routes(routes.result, waits, spans, budget)
	var empty := Search.Result.new()
	grid.show_routes(empty, waits, spans, budget)
	check("route.replaced", button.disabled and not button.has_meta("candidate") \
		and button.accessibility_name.contains("Unavailable") and button.accessibility_description == empty.reason \
		and grid.alternate() == null and grid.earliest() == null, true)
	grid.queue_free()


func _timing(id: String, value: String) -> void:
	var field: LineEdit = routes.get_node(id)
	field.grab_focus()
	field.select_all()
	for symbol in value:
		var code := symbol.unicode_at(0)
		_key(code, code)
	_key(KEY_ENTER)
	await process_frame


func _first_coast(value: String) -> void:
	await _timing("Duration", value)
	await _choose("Search")
	await _rest()


func _axes() -> void:
	await _timing("First", "0.001")
	await _first_coast("0.001")
	check("route.axis.search", [routes.result.attempted, routes.grid._waits[0], routes.grid._spans[0]], [70, 0.001, 0.001])
	var headings := Headings.new()
	headings.hide()
	root.add_child(headings)
	headings.read(routes.grid._waits, routes.grid._spans)
	check("route.axis.departure", headings.columns.front(), "0.001")
	check("route.axis.coast", headings.rows.front(), "0.001")
	# A GDScript literal this small becomes zero. Use the timing fields’ parser.
	var tiny := Decimal.read("9.87e-311")
	headings.read(PackedFloat64Array([0.0, 0.05, 74.68, 1200.0]),
		PackedFloat64Array([tiny, 1.23e-12, 0.000001, 0.049999, 123.4]))
	check("route.axis.ordinary", headings.columns, ["0.0", "0.1", "74.7", "1200.0"])
	check("route.axis.small", headings.rows, ["9.87e-311", "1.23e-12", "0.000001", "0.049999", "123.4"])
	check("route.axis.fit", headings.clipped, [])
	headings.queue_free()


func _grid_fits() -> bool:
	for id in 35:
		var cell := _cell(id)
		var font := cell.get_theme_font("font")
		var width := font.get_string_size(cell.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cell.get_theme_font_size("font_size")).x
		if width > 102 or cell.size != Vector2(102, 55):
			return false
	return true


func _wide_cost() -> void:
	# At one millisecond the first viable Skein paths have eleven-digit
	# costs. An expanding button can put its budget arrow inside the next hit.
	var first := _cell(4)
	var next := _cell(5)
	var ordinary := first.text
	await _first_coast("0.001")
	check("route.wide.search", routes.result.attempted == 70 and not first.disabled and not next.disabled, true)
	check("route.wide.fit", _grid_fits() and not first.get_rect().intersects(next.get_rect()), true)
	var path: Search.Candidate = first.get_meta("candidate")
	var cost := "%.4f m/s" % path.required_mps
	check("route.wide.label", first.text, "1.27e10 ↑")
	check("route.wide.detail", first.accessibility_name.contains(cost) and first.tooltip_text.contains(cost) \
		and first.accessibility_description.contains("short"), true)
	await _choose("Grid/Cell4")
	check("route.wide.selected", routes.selection == path and _marked(first) and first.accessibility_name.begins_with("Selected") \
		and first.text == "1.27e10 ↑" and _grid_fits(), true)
	# The adjacent cell must own its left edge, with space between the two.
	var edge := next.get_global_rect().position + Vector2(4, 27)
	button(edge, MOUSE_BUTTON_LEFT, true)
	button(edge, MOUSE_BUTTON_LEFT, false)
	await process_frame
	check("route.wide.adjacent", not first.get_global_rect().has_point(edge) and _marked(next) \
		and routes.selection == next.get_meta("candidate"), true)
	await _first_coast("1")
	_key(KEY_TAB)
	_key(KEY_TAB)
	_key(KEY_ENTER)
	check("route.wide.return", first.has_focus(true) and first.text == ordinary and _marked(first) and _grid_fits() \
		and routes.selection == first.get_meta("candidate") and not first.tooltip_text.contains(cost), true)


func _withdraw() -> void:
	var field: LineEdit = routes.get_node("Duration")
	field.grab_focus()
	field.select_all()
	_key(KEY_1, "1".unicode_at(0))
	_key(KEY_ENTER)
	await process_frame
	var clear: bool = not routes.result and not routes.selection
	for id in 35:
		var cell := _cell(id)
		clear = clear and cell.disabled and cell.focus_mode == Control.FOCUS_NONE and not cell.has_meta("candidate") \
			and cell.accessibility_description.is_empty() and cell.tooltip_text.is_empty() \
			and not cell.accessibility_name.contains("Selected") and not _marked(cell)
	check("route.withdrawn", clear, true)
	await _choose("Search")
	await _rest()
	check("route.sparse", routes.result.attempted == 70 and _cell(0).disabled and not _cell(4).disabled, true)
	check("route.unavailable", not _cell(0).has_meta("candidate") and _cell(0).accessibility_name.contains("Unavailable") \
		and _cell(0).accessibility_description.contains("No valid encounter"), true)
	_key(KEY_TAB)
	_key(KEY_TAB)
	check("route.skip", _cell(4).has_focus(true), true)
	_key(KEY_ENTER)
	check("route.after_skip", routes.selection == _cell(4).get_meta("candidate"), true)
	await capture("route_sparse")
	await _wide_cost()
	await _axes()
	await _choose("Back")
	check("route.closed", not routes.visible and not routes.result and not routes.selection \
		and _cell(4).accessibility_description.is_empty() and not _cell(4).has_meta("candidate"), true)


func _run() -> void:
	var actor := vehicle(1750000.0, -0.12)
	var queue := Queue.new()
	assert(actor.advance(0.003125))
	var original := [actor.snapshot(), queue.snapshot()]
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.present(actor, [actor], CLOCK, queue, false)
	await process_frame
	atlas.choose_target("orra")
	await click("Transfer")
	await click("Compare")
	routes = atlas.get_node("Routes")
	await _rest()
	check("route.orra.trials", routes.result.attempted, 70)
	check("route.orra.first", routes.selection == _cell(24).get_meta("candidate"), true)
	_check_grid("orra", true, atlas.reading.available_mps)
	_budget_and_progress()
	await _keyboard()
	await _choose("Back")
	atlas.choose_target("skein")
	await click("Compare")
	await _rest()
	check("route.skein.trials", routes.result.attempted, 70)
	_check_grid("skein", false, atlas.reading.available_mps)
	await _choose("Alternate")
	check("route.skein.other", _cell(14).accessibility_name.contains("Opposite") \
		and _cell(14).accessibility_description.contains("Nearer velocity"), true)
	await _withdraw()
	check("route.passive", [actor.snapshot(), queue.snapshot()] == original and not atlas.solution and atlas.clock_s == CLOCK, true)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
