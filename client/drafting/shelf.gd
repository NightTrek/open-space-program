extends Control
## Filterable catalog shared between both assembly halls.
const Fields = preload("res://client/controls/inputs.gd")
const UI = preload("res://client/program/palette.gd")
const Style = preload("res://client/drafting/workshop_style.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Row = preload("res://client/drafting/part_row.gd")
const Sites = preload("res://client/drafting/sites.gd")
signal choose(id: String)
signal inspect_part(id: String)
signal engine_sets
var library
var picked := ""
var results: Array[Dictionary] = []
var start := 0
var pinned := false
var category := ""
var propellant := ""
var _count: Label
var _detail: Label
var _set_hint: Label
var _name: Label
var _empty: Label
var _pages: Label
var _rows := []
var _site := {}
var _defer_filter := false


func _ready() -> void:
	Style.surface(self, Rect2(Vector2.ZERO, size))
	UI.text(self, Rect2(15, 9, 160, 29), "Parts", 20).name = "PartsHeading"
	_count = UI.text(self, Rect2(176, 10, 121, 27), "", 14, UI.SUB, true)
	var search := Fields.field(self, "Search", Rect2(14, 45, 237, 36), "Search name, fuel, type…")
	search.clear_button_enabled = true
	search.text_changed.connect(_search_changed)
	UI.button(self, "Pinned", Rect2(257, 45, 41, 36), "★", toggle_filter, false, 18).tooltip_text = "Show pinned parts"
	var fuels := ["All fuels"]
	for prop in Catalog.PROPELLANTS:
		var blend: Dictionary = Catalog.PROPELLANTS[prop]
		fuels.append(blend.get("short", Catalog.species_name(prop)))
	Fields.picker(self, "Category", Rect2(14, 88, 144, 34), ["All categories"] + Catalog.categories(), _filter_category)
	Fields.picker(self, "Fuel", Rect2(164, 88, 134, 34), fuels, _filter_propellant)
	for i in 6:
		var row := Row.new()
		row.name = "Part%d" % i
		row.position = Vector2(14, 132 + 54 * i)
		row.size = Vector2(284, 50)
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.pressed.connect(_pick.bind(i))
		add_child(row)
		_rows.append(row)
	_set_hint = UI.text(self, Rect2(18, 301, 276, 95), "", 14, UI.SUB)
	_set_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.button(self, "ClearFilters", Rect2(14, 404, 284, 36), "Browse all parts", _clear_filters, false, 14)
	_empty = UI.text(self, Rect2(19, 215, 274, 141), "No matches\n\nTry a different search or clear the fuel and category filters.", 16, UI.SUB)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.button(self, "Prev", Rect2(14, 461, 47, 33), "‹", _page.bind(-1), false, 20)
	UI.button(self, "Next", Rect2(251, 461, 47, 33), "›", _page.bind(1), false, 20)
	_pages = UI.text(self, Rect2(61, 460, 190, 33), "", 14, UI.SUB)
	_pages.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name = UI.text(self, Rect2(16, 503, 280, 28), "", 16, UI.LIME)
	_name.mouse_filter = MOUSE_FILTER_PASS
	var hint := UI.text(self, Rect2(192, 503, 104, 28), "Esc   Cancel", 14, UI.SUB, true)
	hint.name = "CancelHint"
	hint.accessibility_name = "Press Escape to cancel the placement preview."
	hint.hide()
	_detail = UI.text(self, Rect2(16, 534, 280, 49), "", 14, UI.SUB)
	UI.button(self, "Details", Rect2(14, 588, 81, 36), "Specs", _details, false, 15)
	var sets := UI.button(self, "Sets", Rect2(101, 588, 124, 36), "Engine sets", engine_sets.emit, false, 15)
	Style.action(sets, false, UI.FOCUS)
	sets.tooltip_text = "Find a rocket motor, a matching fuel tank and a separate oxidizer tank."
	UI.button(self, "Pin", Rect2(231, 588, 67, 36), "Pin", _pin, false, 15)
	for button in [$Prev, $Next, $Details, $Pin, $ClearFilters]:
		Style.action(button)
	$Prev.accessibility_name = "Previous parts"
	$Next.accessibility_name = "Next parts"
	$Pinned.accessibility_name = "Show pinned parts"
	visibility_changed.connect(_cancel_hidden_presses)


func _cancel_hidden_presses() -> void:
	# A hidden row can receive a release while the pointer is still down.
	if not is_visible_in_tree():
		for row in _rows:
			row.cancel_press()


func present(store) -> void:
	library = store
	filter_list(true)


func placement_hint(empty: bool, cancel: bool) -> void:
	var title := "Choose first part" if empty else "Parts"
	if $PartsHeading.text != title:
		$PartsHeading.text = title
		$PartsHeading.add_theme_font_size_override("font_size", 17 if empty else 20)
	$CancelHint.visible = cancel
	_name.size.x = 170 if cancel else 280


func set_site(site: Dictionary) -> void:
	var changed := _site != site
	_site = site
	if library:
		_render(changed)


func _search_changed(_value: String) -> void:
	if not _defer_filter:
		filter_list()


func reset_filters(refresh := false) -> void:
	$Category.select(0)
	$Fuel.select(0)
	category = ""
	propellant = ""
	pinned = false
	start = 0
	# Clear emits text_changed synchronously only for nonempty text.
	# Bay changes and matching parts supply their own final filter.
	var had_text: bool = not $Search.text.is_empty()
	_defer_filter = not refresh
	$Search.clear()
	_defer_filter = false
	if refresh and not had_text:
		filter_list()


func _clear_filters() -> void:
	var browsing: bool = $ClearFilters.has_focus()
	reset_filters(true)
	if browsing:
		_rows[0].grab_focus()


func show_set(id: String) -> void:
	var model := Catalog.get_part(id)
	reset_filters()
	if model.engine.has("feeds"):
		$Search.text = "%.2fm" % (2.0 * model.radius_m)
	elif model.propellant == "jet":
		# The tank tag includes airframe reservoirs as well as drop tanks.
		$Search.text = "tank"
	else:
		category = "Tanks"
		$Category.select(Catalog.categories().find(category) + 1)
	$Fuel.select(Catalog.PROPELLANTS.keys().find(model.propellant) + 1)
	picked = ""
	_filter_propellant($Fuel.selected)


func show_motors(id: String) -> void:
	reset_filters()
	var profile: String = Catalog.get_part(id).propellant
	# All powerplants have this catalogue tag. Liquid boosters can draw
	# from the same line as a main engine despite their separate category.
	$Search.text = "motor"
	$Fuel.select(Catalog.PROPELLANTS.keys().find(profile) + 1)
	picked = ""
	_filter_propellant($Fuel.selected)


static func _rank(p: Dictionary) -> int:
	if p.engine:
		return 2
	return 1 if Catalog.PROPELLANTS[p.propellant].get("role") == "oxidizer" else 0


func filter_list(keep_page := false) -> void:
	if not library:
		return
	results = Catalog.search($Search.text, category, propellant)
	if Catalog.PROPELLANTS.get(propellant, {}).get("separate", false):
		results.sort_custom(func(a, b): return _rank(a) < _rank(b))
	if pinned:
		results = results.filter(func(p): return p.id in library.favourites)
	if not keep_page:
		start = 0
	if start >= results.size():
		start = int(maxi(0, results.size() - 1) / _rows.size()) * _rows.size()
	_render()


func _render(site_changed := false) -> void:
	var total := results.size()
	_count.text = "%d / %d" % [total, Catalog.all().size()] if total != Catalog.all().size() else "%d parts" % total
	for i in _rows.size():
		var entry: Dictionary = results[start + i] if start + i < total else {}
		var row = _rows[i]
		var active: bool = not entry.is_empty() and picked == entry.id
		var favourite: bool = entry.get("id", "") in library.favourites
		# Catalog entries are immutable. Only motor subtitles depend on the site.
		if not entry.is_empty() and is_same(row.part, entry) and row.chosen == active \
				and row.pinned == favourite and (not site_changed or entry.engine.is_empty()):
			continue
		row.bind(entry, active, favourite, _site)
	_empty.visible = total == 0
	$ClearFilters.visible = total < Catalog.all().size() or pinned
	_pages.visible = not $ClearFilters.visible or total <= 3
	$ClearFilters.position = Vector2(14, 404) if total <= 3 else Vector2(68, 461)
	$ClearFilters.size = Vector2(284, 36) if total <= 3 else Vector2(176, 33)
	$ClearFilters.text = "Browse all parts" if total <= 3 else "Clear   ·   %d–%d of %d" % [
		start + 1, mini(total, start + _rows.size()), total]
	_set_hint.visible = total == 3 and Catalog.PROPELLANTS.get(propellant, {}).get("separate", false) \
		and results[0].fuel_kg > 0 and results[1].fuel_kg > 0 and results[2].engine.has("feeds")
	_set_hint.text = "Connect both tanks on the same side of the release collar. Open Flight estimates to check usable fuel and vacuum Δv."
	$Prev.disabled = start == 0
	$Next.disabled = start + _rows.size() >= total
	_pages.text = "%d – %d   of   %d" % [start + 1, mini(total, start + _rows.size()), total] if total else "0 parts"
	Style.action($Pinned, pinned, UI.SUN)
	var selected := Catalog.get_part(picked)
	$Pin.disabled = selected.is_empty()
	$Details.disabled = selected.is_empty()
	$Pin.text = "Unpin" if picked in library.favourites else "Pin"
	$Pin.visible = not selected.is_empty()
	$Details.visible = not selected.is_empty()
	_name.text = selected.name if selected else ""
	_name.tooltip_text = _name.text
	if selected and selected.engine.has("feeds"):
		_detail.text = "%s\n%.1f kN at deck   ·   %.1f kN in vacuum" % [
			Catalog.PROPELLANTS[selected.propellant].name, Sites.engine(selected, _site).thrust_n / 1000.0,
			selected.engine.thrust_n / 1000.0]
	elif selected and Catalog.PROPELLANTS.get(selected.propellant, {}).has("role"):
		var blend: Dictionary = Catalog.PROPELLANTS[selected.propellant]
		_detail.text = "%s   ·   %s\n%s dry   ·   %s full" % [blend.role.capitalize(), blend.name,
			Row.kg(selected.dry_kg), Row.kg(selected.wet_kg)]
	elif selected:
		_detail.text = "%s   ·   %.2f m long\n%s dry   ·   %s loaded" % [selected.material.capitalize(),
			selected.length_m, Row.kg(selected.dry_kg), Row.kg(selected.wet_kg)]
	else:
		_detail.text = ""


func _filter_category(index: int) -> void:
	category = "" if index == 0 else $Category.get_item_text(index)
	filter_list()


func _filter_propellant(index: int) -> void:
	propellant = "" if index == 0 else Catalog.PROPELLANTS.keys()[index - 1]
	filter_list()


func _page(direction: int) -> void:
	var dest := start + _rows.size() * direction
	if dest >= 0 and dest < results.size():
		# Binding a new part cancels its button's press. Check for idle keyboard
		# focus before that happens, then follow only a row lost on a short page.
		var viewport := get_viewport()
		var focused := viewport.gui_get_focus_owner() as Button
		var follow := focused in _rows and focused.has_focus(true) and not focused.is_pressed() \
			and picked.is_empty() and not Input.is_action_pressed("ui_accept") \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not viewport.gui_is_dragging()
		start = dest
		_render()
		if follow and not focused.visible and is_visible_in_tree() and not viewport.gui_get_focus_owner():
			_rows[0].grab_focus()


func _pick(row: int) -> void:
	if start + row >= results.size():
		return
	set_part(results[start + row].id)
	choose.emit(picked)


func set_part(id: String) -> void:
	picked = id
	_render()


## Return keyboard users to the item they previewed. Filtering or paging
## can move it off screen while the inspector remains open.
func dismiss_preview() -> void:
	var target: Control = $Search
	for row in _rows:
		if row.visible and row.chosen:
			target = row
			break
	set_part("")
	target.grab_focus()


func _details() -> void:
	inspect_part.emit(picked)


func toggle_filter() -> void:
	pinned = not pinned
	filter_list()


func _pin() -> void:
	library.toggle_pin(picked)
	filter_list(true)


# Receive wheel events through actual GUI hit testing. An overlay or
# its own scroll list can occupy exactly the same part of the window.
func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_page(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		accept_event()
