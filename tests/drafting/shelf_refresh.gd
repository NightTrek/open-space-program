extends "res://tests/drafting/site.gd"
## Observe production filters and row styles, independent of frame duration.
const Bay = preload("res://client/sandbox/bay.gd")
const Parts = preload("res://client/drafting/shelf.gd")
const FIRST := ["flask", "drum", "cask", "cistern", "wren", "kite"]
const ALL := [0, 1, 2, 3, 4, 5]


class ObservedShelf extends Parts:
	var scans := []

	func filter_list(keep_page := false) -> void:
		super.filter_list(keep_page)
		scans.append([$Search.text, category, propellant, pinned, start, results.size()])


var shelf := ObservedShelf.new()
var notices := []
var search: LineEdit


func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _pick(menu: String, index: int) -> void:
	var picker := shelf.get_node(menu) as OptionButton
	await _tap(picker.get_global_rect().get_center())
	var popup := picker.get_popup()
	for i in popup.item_count:
		if popup.get_focused_item() == index:
			break
		await press(KEY_DOWN)
	await press(KEY_ENTER)


func _ids() -> Array:
	return shelf._rows.filter(func(row): return row.visible).map(func(row): return row.part.id)


func _preview(id: String) -> bool:
	var chosen := shelf._rows.filter(func(row): return row.visible and row.chosen)
	var meshes: Array = app.studio.rig.ghosts.map(func(node): return node.mesh.resource_name)
	return shelf.picked == id and app.inspector.choice == id and meshes == ([id] if id else []) \
		and chosen.map(func(row): return row.part.id) == ([id] if id in _ids() else [])


func _faces() -> Array:
	return shelf._rows.map(func(row): return row.get_theme_stylebox("normal").get_instance_id())


func _retained(before: Array) -> Array:
	var now := _faces()
	return ALL.filter(func(i): return before[i] == now[i])


func _clear(tag: String, keyboard: bool, has_text: bool) -> void:
	shelf.scans.clear()
	notices.clear()
	if keyboard:
		shelf.get_node("ClearFilters").grab_focus()
		await press(KEY_ENTER)
	else:
		await click("Browse/ClearFilters")
	check(tag + ".scans", shelf.scans, [["", "", "", false, 0, 504]])
	check(tag + ".notice", notices, [["", 504]] if has_text else [])
	check(tag + ".first", _ids(), FIRST)
	check(tag + ".filters", shelf.get_node("Category").selected == 0 and shelf.get_node("Fuel").selected == 0
		and not shelf.pinned and not shelf.get_node("ClearFilters").visible, true)
	if keyboard:
		check(tag + ".focus", shelf._rows[0].has_focus(), true)


func _page_two(tag: String, preview: String) -> void:
	await _pick("Category", Parts.Catalog.categories().find("Tanks") + 1)
	await text_in("Browse/Search", "tank")
	await click("Browse/Next")
	check(tag + ".page", [shelf.category, search.text, shelf.start, shelf.results.size()], ["Tanks", "tank", 6, 93])
	check(tag + ".rows", _ids(), ["mooring_long", "reef_short", "reef_long", "reef_extended", "jetty_short", "jetty_long"])
	check(tag + ".off_page", _preview(preview), true)
	await _clear(tag, not preview.is_empty(), true)
	check(tag + ".after", _preview(preview), true)


func _typing() -> void:
	var faces := _faces()
	await click("Browse/Part1")
	check("drum.selected", _preview("drum"), true)
	check("drum.retained", _retained(faces), [0, 2, 3, 4, 5])
	search.grab_focus()
	var prefix := ""
	for ch in "tank":
		prefix += ch
		faces = _faces()
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = ch.to_upper().unicode_at(0)
			event.unicode = ch.unicode_at(0)
			event.pressed = down
			root.push_input(event, true)
		await process_frame
		check(prefix + ".retained", _retained(faces), [0, 1, 2, 3] if prefix == "ta" else ALL)
		check(prefix + ".rows", _ids(), FIRST if prefix == "t" else ["flask", "drum", "cask", "cistern", "sprit", "manta"])
	check("tank.query", [search.text, shelf.results.size()], ["tank", 139])
	await _clear("tank", false, true)
	check("tank.preview", _preview("drum"), true)


func _pins() -> void:
	var faces := _faces()
	await click("Browse/Pin")
	check("pin.star", shelf._rows[1].pinned and _preview("drum"), true)
	check("pin.retained", _retained(faces), [0, 2, 3, 4, 5])
	await click("Browse/Pinned")
	check("pin.filtered", _ids() == ["drum"] and shelf._rows[0].pinned and _preview("drum"), true)
	await click("Browse/Pin")
	check("pin.empty", _ids().is_empty() and _preview("drum") and store.favourites.is_empty(), true)
	await _clear("pin", true, false)
	check("pin.restored", _preview("drum") and not shelf._rows[1].pinned, true)
	await press(KEY_ESCAPE)
	check("pin.cancel", _preview("") and shelf._rows[1].has_focus(), true)


func _field_clear() -> void:
	await _pick("Fuel", Parts.Catalog.PROPELLANTS.keys().find("kerolox") + 1)
	var total := shelf.results.size()
	check("fuel.active", shelf.propellant == "kerolox" and total > 0 and total < 504, true)
	await text_in("Browse/Search", "zzzz")
	check("fuel.empty", _ids().is_empty() and shelf._empty.visible, true)
	shelf.scans.clear()
	notices.clear()
	var icon := search.get_theme_icon("clear")
	var inset := search.get_theme_stylebox("focus").get_margin(SIDE_RIGHT) + icon.get_width() * 0.5
	await _tap(search.get_global_rect().end - Vector2(inset, search.size.y * 0.5))
	check("fuel.native", notices, [["", total]])
	check("fuel.native_scans", shelf.scans, [["", "", "kerolox", false, 0, total]])
	check("fuel.rows", _ids(), FIRST)
	await _clear("fuel", false, false)


func _site_change() -> void:
	options = [_site("first", "Harbor", 9.375, 101325.0, 1.225), _site("second", "Basin", 1.5, 0.0, 0.0)]
	app.site_requested.connect(_request)
	app.set_sites(options, options[0])
	await click("Browse/Part4")
	var motor = shelf._rows[4]
	var original: String = motor.subtitle
	var faces := _faces()
	await click("Site")
	await click("Overlay/Site1")
	check("site.preview", _preview("wren"), true)
	check("site.motor", original != motor.subtitle and motor.subtitle.contains(
		"%.1f kN at deck" % (motor.part.engine.thrust_n * 0.001)), true)
	check("site.description", motor.accessibility_name.contains(motor.subtitle) and motor.tooltip_text.contains(motor.subtitle), true)
	check("site.tanks", _retained(faces), [0, 1, 2, 3])


func run() -> void:
	app = Bay.new()
	# Install the observer before the real builder wires its controls.
	app.shelf.free()
	app.shelf = shelf
	root.add_child(app)
	await process_frame
	app.present(store)
	await process_frame
	search = shelf.get_node("Search")
	search.text_changed.connect(func(value): notices.append([value, shelf.results.size()]))
	var original: Dictionary = store.bench.snapshot()
	await _page_two("empty", "")
	await click("Browse/Part0")
	await _page_two("flask", "flask")
	await press(KEY_ESCAPE)
	check("flask.cancel", _preview("") and shelf._rows[0].has_focus(), true)
	await _typing()
	await _pins()
	await _field_clear()
	await _site_change()
	check("draft.unchanged", store.bench.snapshot() == original, true)
	await text_in("Browse/Search", "tank")
	shelf.scans.clear()
	await click("Horizontal")
	check("bay.scans", shelf.scans, [["", "", "", false, 0, 504]])
	check("bay.swift", store.bench.bay == "horizontal" and _ids() == FIRST and _preview(""), true)
	await click("Browse/Part0")
	check("bay.preview", _preview("flask"), true)
	await click("Vertical")
	check("bay.spire", store.bench.bay == "vertical" and _ids() == FIRST and _preview(""), true)
	print("DONE ", count)
	quit(1 if failed else 0)
