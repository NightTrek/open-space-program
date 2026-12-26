extends Control
## Reference desk over the scene. The workbench stays put when inspecting parts.
const Inspection := preload("res://client/drafting/inspection.gd")
const BudgetCard := preload("res://client/drafting/budget_card.gd")
const Fields := preload("res://client/controls/inputs.gd")
const FeedCard = preload("res://client/drafting/feed_card.gd")
const Assets = preload("res://client/studios/assets.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const UI = preload("res://client/program/palette.gd")
const Row = preload("res://client/drafting/part_row.gd")
const PadEditor = preload("res://client/drafting/pad_editor.gd")
const Angles = preload("res://client/drafting/pad_angles.gd")
const Sites = preload("res://client/drafting/sites.gd")
signal action(id: String, key: Variant)
var mode := ""
var hardware: Assets
var library
var record := {}
var site := {}
var _first := 0
var _filter := {}
var _rating := 0
var _shade: ColorRect
var _panel: Panel
var _head: Label
var _subtitle: Label
var _items: Array[Control] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = Vector2(1280, 720)
	position = Vector2(0, 80)
	_shade = ColorRect.new()
	_shade.size = size
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_shade)
	_panel = UI.panel(self, Rect2(345, 74, 574, 614), Color("0d2032"))
	_head = UI.text(self, Rect2(367, 88, 444, 38), "", 23)
	_head.name = "Heading"
	_subtitle = UI.text(self, Rect2(367, 127, 521, 31), "", 15, UI.SEA)
	_subtitle.name = "Subtitle"
	UI.button(self, "Close", Rect2(821, 91, 77, 36), "Close", hide, false, 15)
	visibility_changed.connect(_visibility)
	hide()


func present(id: String, source, data := {}) -> void:
	mode = id
	library = source
	record = data
	_first = 0
	if id == "Sites":
		var index: int = record.options.find_custom(func(option): return option.key == site.key)
		_first = 3 * floori(maxi(0, index) / 3.0)
	show()
	if id == "Sets":
		_rating = 0
		_reset_sets()
	else:
		_refresh()


func _button(id: String, rect: Rect2, copy: String, fn: Callable, accent := false) -> Button:
	var b := UI.button(self, id, rect, copy, fn, accent, 15)
	b.clip_text = true
	_items.append(b)
	return b


func _line(copy: String, rect: Rect2, color := UI.TEXT, right := false, points := 16) -> Label:
	var label := UI.text(self, rect, copy, points, color, right)
	label.tooltip_text = copy
	_items.append(label)
	return label


func _value(index: int, title: String, result: String, color := UI.TEXT) -> void:
	var y := 208 + index * 30 if mode == "Analysis" else 167 + index * 36
	_line(title, Rect2(367, y, 246, 30), UI.SUB, false, 15)
	_line(result, Rect2(581, y, 313, 30), color, true, 15)


func _visibility() -> void:
	# A parent can be hidden for a visit to the fleet. Only an explicit
	# dismissal ends this dialog and its draft latitude or search.
	if not visible:
		_clear()
	elif is_visible_in_tree() and not _items.is_empty():
		$Close.grab_focus()


func _clear() -> void:
	for item in _items:
		remove_child(item)
		item.queue_free()
	_items.clear()


func _refresh() -> void:
	_clear()
	var wide := mode == "Model"
	_shade.color = Color("02091294") if wide else Color("02091233")
	_panel.position = Vector2(94, 44) if wide else Vector2(345, 74)
	_panel.size = Vector2(1092, 635) if wide else Vector2(574, 614)
	_head.position = _panel.position + Vector2(22, 14)
	_subtitle.position = _panel.position + Vector2(22, 53)
	$Close.position = _panel.position + Vector2(_panel.size.x - 98, 17)
	_head.size.x = 444
	_head.tooltip_text = ""
	_head.add_theme_font_size_override("font_size", 23)
	$Close.focus_next = NodePath()
	$Close.focus_previous = NodePath()
	$Close.focus_neighbor_bottom = NodePath()
	$Close.focus_neighbor_top = NodePath()
	$Close.focus_neighbor_left = NodePath()
	$Close.focus_neighbor_right = NodePath()
	match mode:
		"Model": _inspection()
		"Files": _files()
		"Sets": _sets()
		"Details": _details()
		"Analysis": _analysis()
		"Feeds": _feeds()
		"Vacuum": _vacuum()
		"Sites": _sites()
		"Pad": _pad()
	_subtitle.tooltip_text = _subtitle.text
	if mode not in ["Sites", "Pad"]:
		_focus_buttons($Close)


func _focus_buttons(initial: Button) -> void:
	var buttons: Array[Control] = [$Close]
	for item in _items:
		if item is Button and not item.disabled and item.visible:
			buttons.append(item)
	Fields.focus_order(buttons)
	initial.grab_focus()


func _turn(offset: int) -> void:
	_first = maxi(0, _first + offset)
	_refresh()


func _arrows(total: int, rows: int, y := 627) -> void:
	_button("PrevPage", Rect2(366, y, 107, 39), "‹   Previous", _turn.bind(-rows)).disabled = _first == 0
	_line("%d – %d   of   %d" % [_first + 1, mini(_first + rows, total), total] if total else "No files",
		Rect2(540, y, 185, 39), UI.SUB).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("NextPage", Rect2(792, y, 105, 39), "Next   ›", _turn.bind(rows)).disabled = _first + rows >= total


func _take(id: String, key: Variant) -> void:
	hide()
	action.emit(id, key)


func _shared_label(item: Dictionary) -> bool:
	return record.options.any(func(other): return other.label == item.label and other.key != item.key)


func _sites() -> void:
	_head.text = "Choose a launch site"
	_subtitle.text = "Applies to new launches. Existing flights stay in place."
	var options: Array = record.options
	var design: Dictionary = library.bench.resolved()
	var focus: Button
	for i in mini(3, options.size() - _first):
		var index := _first + i
		var item: Dictionary = options[index]
		var selected: bool = item.key == site.key
		var button := _button("Site%d" % index, Rect2(367, 169 + i * 139, 529, 125), "",
			_take.bind("site", item.key))
		Sites.card(button, item, Sites.estimate(design, item), selected, _shared_label(item))
		if selected or not focus:
			focus = button
	if site.has("pad"):
		var origin: String = "%s   ·   %s" % [site.label, Sites.identity(site)] if _shared_label(site) else site.label
		_line("%s   /   Current point" % origin, Rect2(369, 584, 326, 24), UI.SUB, false, 14).name = "SiteOrigin"
		_line(Angles.summary(site.pad), Rect2(369, 607, 332, 26), UI.SEA, false, 15).name = "SitePoint"
		_button("EditPad", Rect2(711, 588, 185, 42), "Edit launch point", _edit_pad, true)
	if options.size() > 3:
		_arrows(options.size(), 3, 646 if site.has("pad") else 627)
	elif not site.has("pad"):
		_line("Estimates use local gravity and static air conditions.", Rect2(369, 610, 523, 36), UI.SUB, false, 15)
	_focus_buttons(focus if focus else $Close)


func _edit_pad() -> void:
	mode = "Pad"
	_refresh()


func _cancel_pad() -> void:
	mode = "Sites"
	_refresh()
	$EditPad.grab_focus()


func _pad() -> void:
	_head.text = "Launch point   /   " + site.label
	_head.tooltip_text = Sites.identity(site)
	_subtitle.text = "Applies to new launches. Existing flights stay in place."
	if _shared_label(site):
		_subtitle.text = "New launches only   ·   " + Sites.identity(site)
	var editor := PadEditor.new()
	editor.name = "Pad"
	editor.position = Vector2(367, 166)
	editor.size = Vector2(529, 514)
	add_child(editor)
	_items.append(editor)
	editor.cancelled.connect(_cancel_pad)
	var key: Dictionary = site.key.duplicate()
	editor.applied.connect(func(pad): _take("pad", {"key":key, "pad":pad}))
	editor.present(site.pad, library.bench.bay == "horizontal", $Close)


func _files() -> void:
	_head.text = "Design library"
	_head.size.x = 267
	_subtitle.text = "Start a design, open an example or reuse a branch."
	var assemblies := _button("Assemblies", Rect2(653, 91, 157, 36), "Assemblies", _take.bind("assemblies", 0))
	assemblies.tooltip_text = "Save the selected part and its descendants or place a saved assembly."
	UI.paint(assemblies, Color("194842"), UI.SEA)
	_button("BlankRocket", Rect2(367, 167, 259, 44), "+  Vertical rocket", _take.bind("blank", "vertical"))
	_button("BlankPlane", Rect2(636, 167, 260, 44), "+  Horizontal aircraft", _take.bind("blank", "horizontal"))
	var examples := {"dart": "Test rocket", "spire": "Two stages", "swift": "Research jet", "courier": "Skein return"}
	var column := 0
	for key: String in examples:
		_button(key.capitalize(), Rect2(367 + column * 134, 221, 126, 71),
			key.capitalize() + "\n" + examples[key], _take.bind("example", key))
		column += 1
	_line("My designs", Rect2(367, 304, 133, 44), UI.TEXT, false, 18)
	_button("Backup", Rect2(503, 305, 193, 41), "Load prior save", _take.bind("backup", 0))
	_button("Duplicate", Rect2(705, 305, 190, 41), "Save a new copy", _take.bind("copy", 0), true)
	var keys: Array = library.files.keys()
	if keys.is_empty():
		_line("Save a design to add it here.\nUse Save in the workshop to keep it between visits.",
			Rect2(367, 401, 525, 80), UI.SUB)
	for i in mini(5, keys.size() - _first):
		var id: int = keys[_first + i]
		var craft: Dictionary = library.files[id]
		var label := "%02d     %s    ·    %d parts    ·    %s" % [id, craft.name, craft.parts.size(), craft.bay.capitalize()]
		var button := _button("Open%d" % i, Rect2(367, 360 + i * 51, 529, 44), label, _take.bind("recall", id))
		button.tooltip_text = label
	_arrows(keys.size(), 5)


func _set_filter(index: int, key: String, choices: Array) -> void:
	_filter[key] = choices[index]
	_first = 0
	_refresh()


func _picker(key: String, rect: Rect2, choices: Array, empty: String) -> void:
	var labels := [empty]
	for value in choices.slice(1):
		labels.append(value if key == "Mount" else Catalog.species_name(value))
	var box := Fields.picker(self, "Set" + key, rect, labels, _set_filter.bind(key, choices))
	box.select(choices.find(_filter[key]))
	box.accessibility_name = key
	_items.append(box)


func _metric(index: int) -> void:
	_rating = index
	_refresh()


func _sets() -> void:
	_head.text = "Engine sets"
	_subtitle.text = "%s   /   %s   ·   Select a motor and its tanks." % [
		site.label, Sites.pressure(site)] if site else "Select a rating to browse the motor and its two matching tanks."
	var filters := {"Fuel": [""], "Oxidizer": [""], "Mount": [""]}
	var families := {}
	for p in Catalog.search("", "Engines"):
		if not p.engine.has("feeds"):
			continue
		var mount := "%.2f m" % (2.0 * p.radius_m)
		var values := {"Mount": mount}
		for feed in p.engine.feeds:
			values[Catalog.PROPELLANTS[feed].role.capitalize()] = feed
		var visible_model := true
		for key in filters:
			if values[key] not in filters[key]:
				filters[key].append(values[key])
			if _filter[key] and values[key] != _filter[key]:
				visible_model = false
		if visible_model:
			if not families.has(p.family):
				families[p.family] = {}
			families[p.family][mount] = p
	filters.Mount.sort_custom(func(a, b): return a.to_float() < b.to_float())
	_picker("Fuel", Rect2(367, 168, 138, 36), filters.Fuel, "All fuels")
	_picker("Oxidizer", Rect2(512, 168, 152, 36), filters.Oxidizer, "All oxidizers")
	_picker("Mount", Rect2(671, 168, 132, 36), filters.Mount, "All mounts")
	_button("ResetSets", Rect2(810, 168, 86, 36), "Reset", _reset_sets)
	var units := ["Deck thrust · kN", "Vacuum thrust · kN", "Vacuum Isp · s"]
	for i in units.size():
		var id: String = ["DeckThrust", "VacuumThrust", "VacuumIsp"][i]
		_button(id, Rect2(367 + i * 179, 214, 171, 37), units[i], _metric.bind(i), i == _rating)
	_line("Motor   /   tanks", Rect2(375, 260, 155, 28), UI.SUB, false, 14)
	var sizes: Array = [_filter.Mount] if _filter.Mount else filters.Mount.slice(1)
	var width := 350.0 / sizes.size()
	for i in sizes.size():
		var rect := Rect2(544 + width * i, 260, width - 5, 28)
		_line(sizes[i], rect, UI.SUB, false, 14).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if families.is_empty():
		_line("No motor uses this combination. Try another mount or fuel.", Rect2(372, 362, 520, 48), UI.SUB)
	for i in mini(5, families.size() - _first):
		var models: Dictionary = families.values()[i + _first]
		var first: Dictionary = models.values()[0]
		var blend: Dictionary = Catalog.PROPELLANTS[first.propellant]
		var feeds: Array = blend.mixture.keys()
		var y := 291 + i * 65
		_items.append(UI.panel(self, Rect2(367, y, 530, 60), UI.DARK))
		_line(first.family, Rect2(378, y + 3, 165, 27), UI.TEXT, false, 17)
		var mix := "%s + %s" % [Catalog.species_name(feeds[0]), Catalog.species_name(feeds[1])]
		_line(mix, Rect2(378, y + 29, 163, 24), Catalog.species_color(feeds[0]), false, 13)
		for j in sizes.size():
			var rect := Rect2(544 + j * width, y + 10, width - 5, 40)
			if not models.has(sizes[j]):
				_line("—", rect, UI.EDGE).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				continue
			var p: Dictionary = models[sizes[j]]
			var perf := Sites.engine(p, site) if _rating == 0 else Catalog.performance(p, 0.0)
			var value := "%.1f" % (perf.exhaust_mps / 9.80665 if _rating == 2 else perf.thrust_n * 0.001)
			var button := _button(p.id, rect, value, _take.bind("set", p.id))
			button.accessibility_name = "%s   %s   %s" % [p.name, units[_rating], value]
			button.tooltip_text = "%s   ·   %s\n%s    1 / %s by mass\nShow matching tanks" % [
				p.name, p.specs.cycle.capitalize(), mix, str(blend.mixture[feeds[1]])]
			UI.paint(button, Color("194842"), UI.SEA)
	if families.size() > 5:
		_arrows(families.size(), 5)
	else:
		var hint := "Specific impulse at full throttle. Higher Isp uses less mass per impulse." if _rating == 2 \
			else "Full throttle. Mount size suggests a set. Other tank sizes also feed it."
		_line(hint, Rect2(371, 626, 529, 36), UI.SUB, false, 14)


func _reset_sets() -> void:
	_filter = {"Fuel": "", "Oxidizer": "", "Mount": ""}
	_first = 0
	_refresh()


func _motor_fields(p: Dictionary) -> Array:
	var lower := Sites.engine(p, site)
	var upper := Catalog.performance(p, 0.0)
	var half := Sites.engine(p, site, 0.5)
	var blend: Dictionary = Catalog.PROPELLANTS[p.propellant]
	var fuel: String = blend.mixture.keys()[0]
	var oxidizer: String = blend.mixture.keys()[1]
	var rates := Catalog.Mixtures.components(p.propellant, lower.flow_kg_s)
	return [
		["Fuel tank", Catalog.species_name(fuel) + "   ·   " + Assets.feed_mark(fuel), Catalog.species_color(fuel)],
		["Oxidizer tank", Catalog.species_name(oxidizer) + "   ·   " + Assets.feed_mark(oxidizer), Catalog.species_color(oxidizer)],
		["Fuel to oxidizer by mass", "1  /  %s" % str(blend.mixture[oxidizer])],
		["Full flow  ·  fuel / oxidizer", "%.2f / %.2f kg/s" % [rates[fuel], rates[oxidizer]]],
		["Thrust  ·  deck / vacuum", "%.2f / %.2f kN" % [lower.thrust_n * 0.001, upper.thrust_n * 0.001]],
		["Isp  ·  deck / vacuum", "%.1f / %.1f s" % [lower.exhaust_mps / 9.80665, upper.exhaust_mps / 9.80665]],
		["Isp  ·  half throttle at deck", "%.1f s" % (half.exhaust_mps / 9.80665)],
		["Spool time constant", "%.3f s" % p.engine.spool_s],
		["Gimbal range", "%.1f°" % rad_to_deg(p.engine.gimbal_rad)],
		["Cycle", p.specs.cycle.capitalize()]]


func _details() -> void:
	var p := record
	_head.text = p.name
	_subtitle.text = "%s     /     %s     /     %s" % [p.category, p.family, p.id]
	if site and p.engine:
		_subtitle.text = "%s   /   %s   ·   %s   ·   %s" % [site.label, p.id, Sites.pressure(site), Sites.density(site)]
	var fields := [
		["Dry mass", Row.kg(p.dry_kg)], ["Loaded mass", Row.kg(p.wet_kg)],
		["Size  ·  X  /  Y  /  Z", "%.2f  /  %.2f  /  %.2f m" % [p.size_m.x, p.size_m.y, p.size_m.z]],
		["Material", p.material.capitalize()], ["Temperature rating", "%.0f K" % p.temperature_k],
		["Frontal area", "%.3f m²" % p.aero.area_m2], ["Drag coefficient", "%.3f" % p.aero.cd]]
	if p.engine.has("feeds"):
		fields = _motor_fields(p) + fields
	elif Assets.feed_mark(p.propellant):
		var species: Dictionary = Catalog.PROPELLANTS[p.propellant]
		var legend: String = species.name + "   ·   " + Assets.feed_mark(p.propellant)
		fields = [[species.role.capitalize() + "   /   tank mark", legend, Catalog.species_color(p.propellant)],
			["Capacity", "%.2f kg" % p.fuel_kg]] + fields
	elif p.propellant:
		fields.append(["Propellant", Catalog.PROPELLANTS[p.propellant].name])
	if not p.tank.is_empty():
		fields.append(["Internal volume", "%.3f m³" % p.tank.volume_m3])
	if not p.engine.is_empty() and not p.engine.has("feeds"):
		var lower := Sites.engine(p, site)
		var upper := Catalog.performance(p, 0.0, 1.0, 0.0, 0.0)
		fields.append(["Static thrust at deck", "%.2f kN" % (lower.thrust_n * 0.001)])
		fields.append(["Thrust in vacuum", "%.2f kN" % (upper.thrust_n * 0.001)])
		fields.append(["Specific impulse at deck", "%.1f s" % (lower.exhaust_mps / 9.80665)])
		fields.append(["Gimbal range", "%.1f°" % rad_to_deg(p.engine.gimbal_rad)])
	for surface in p.surfaces:
		fields.append(["Lifting area", "%.3f m²" % surface.area_m2])
		fields.append(["Aspect ratio", "%.2f" % surface.aspect])
		fields.append(["Peak lift coefficient", "%.3f" % surface.cl_max])
	for field in p.specs:
		if field == "cycle" and p.engine.has("feeds"):
			continue
		if p.specs[field] is Dictionary or p.specs[field] is Array:
			continue
		fields.append([str(field).capitalize(), str(p.specs[field])])
	fields.append(["Mounts", ", ".join(p.mounts.map(func(m): return m.id))])
	fields.append(["Materials estimate", "%.2f cr" % (p.cost_mcr * 0.001)])
	var inspectable: bool = p.shape in ["engine", "thruster", "tank", "sphere", "booster"]
	var matching: bool = p.propellant != "solid" and (p.fuel_kg > 0.0 or not p.engine.is_empty())
	var page := 11 if inspectable or matching else 12
	for i in mini(page, fields.size() - _first):
		var row: Array = fields[_first + i]
		_value(i, row[0], row[1], row[2] if row.size() > 2 else UI.TEXT)
	_arrows(fields.size(), page)
	var full := Rect2(367, 574, 529, 39)
	if inspectable:
		var rect := Rect2(367, 574, 258, 39) if matching else full
		_button("Inspect3D", rect, "Inspect in 3D", _change.bind("Model"), true)
	if matching:
		var rect := Rect2(634, 574, 262, 39) if inspectable else full
		if p.engine:
			_button("Matching", rect, "Matching tanks", _take.bind("set", p.id))
		else:
			_button("Matching", rect, "Compatible motors", _take.bind("motors", p.id))


func _inspection() -> void:
	var p := record
	_head.text = p.name
	_subtitle.text = "%s     /     %s" % [p.family, p.specs.get("cycle", p.material).capitalize()]
	_button("Back", Rect2(935, 64, 139, 38), "‹   Specifications", _change.bind("Details"))
	var model := Inspection.new()
	model.name = "Model"
	model.position = Vector2(118, 127)
	model.size = Vector2(674, 527)
	add_child(model)
	_items.append(model)
	model.present(p, hardware)
	var fields := [
		["Mount", "%.2f m" % (2.0 * p.radius_m)],
		["Length", "%.2f m" % p.length_m],
		["Dry mass", Row.kg(p.dry_kg)]]
	var blend: Dictionary = Catalog.PROPELLANTS[p.propellant]
	if p.engine:
		var vacuum := Catalog.performance(p, 0.0, 1.0, 0.0, 0.0)
		var deck := Catalog.performance(p, Catalog.P0)
		if p.engine.has("feeds"):
			fields.append(["Mixture by mass", "1  /  %s" % str(blend.mixture.values()[1])])
		elif p.fuel_kg > 0.0:
			fields.append(["Internal supply", Row.kg(p.fuel_kg)])
		fields.append_array([
			["Nozzle exit", "%.3f m" % (2.0 * Assets.nozzle_radius(p))],
			["Deck thrust", "%.3f kN" % (deck.thrust_n * 0.001)],
			["Vacuum thrust", "%.3f kN" % (vacuum.thrust_n * 0.001)],
			["Vacuum Isp", "%.1f s" % (vacuum.exhaust_mps / 9.80665)]])
	else:
		fields.append_array([["Capacity", "%.2f kg" % p.fuel_kg], ["Loaded volume", "%.3f m³" % p.tank.volume_m3],
			["Full mass", Row.kg(p.wet_kg)]])
		if p.tank.get("insulation_m", 0.0) > 0.0:
			fields.append(["Insulation", "%.0f mm" % (p.tank.insulation_m * 1000.0)])
	_line(blend.name, Rect2(817, 125, 337, 38), UI.SEA, false, 19)
	for i in fields.size():
		var pair: Array = fields[i]
		var y := 174 + i * 36
		_line(pair[0], Rect2(817, y, 167, 30), UI.SUB, false, 15)
		_line(pair[1], Rect2(979, y, 173, 30), UI.TEXT, true, 16)
	_button("Side", Rect2(817, 490, 164, 40), "Side", model.frame.bind(Vector2.ZERO))
	_button("Outlet", Rect2(990, 490, 164, 40), "Outlet", model.frame.bind(Vector2(0.2, -1.39)))
	_button("Mount", Rect2(817, 539, 164, 40), "Mount", model.frame.bind(Vector2(0.2, 1.35)))
	_button("Fit", Rect2(990, 539, 164, 40), "Fit", model.frame, true)
	_line("Drag to rotate. Right-drag to pan.\nUse the wheel to zoom.", Rect2(817, 595, 342, 58), UI.SUB, false, 15)


func _change(mode_name: String) -> void:
	mode = mode_name
	_first = 0
	_refresh()


func _feeds() -> void:
	_head.text = "Propellant forecast"
	_head.size.x = 292
	_button("Back", Rect2(669, 91, 143, 36), "Flight estimates", _change.bind("Analysis"))
	var actors := []
	for stage in record.stages:
		var feeds: Dictionary = stage.propellants
		for id in feeds.engines:
			var motor: Dictionary = feeds.engines[id]
			if motor.lit:
				actors.append({"id": id, "stage": stage.index, "motor": motor, "forecast": feeds})
	var installed: Dictionary = record.propellants.get("engines", {})
	for id in installed:
		var motor: Dictionary = installed[id]
		if not motor.enabled:
			actors.append({"id": id, "stage": motor.stage, "motor": motor, "forecast": {}})
	if actors.is_empty():
		_subtitle.text = ("%s   /   " % site.label if site else "") + "No motors fire on this vehicle."
		_line("Add a motor or enable one in Adjust.", Rect2(367, 236, 531, 35), UI.SUB)
		return
	var current: Dictionary = actors[_first]
	_subtitle.text = "%s   /   Event %d   ·   Full throttle at %s" % [
		site.label, current.stage, Sites.pressure(site)] if site else "Event %d   /   Full throttle at deck pressure" % current.stage
	if not current.motor.enabled:
		_subtitle.text = ("%s   /   " % site.label if site else "") + "Before launch   /   excluded from burn estimates"
	_items.append(UI.panel(self, Rect2(366, 170, 532, 436), UI.DARK))
	var card := FeedCard.new()
	card.name = "FeedCard"
	card.position = Vector2(380, 185)
	add_child(card)
	_items.append(card)
	card.present(current.id, current.motor, current.forecast)
	_arrows(actors.size(), 1)


func _vacuum() -> void:
	_head.text = "Stage performance"
	_subtitle.text = "Installed hardware   /   ideal vacuum estimate"
	_button("Back", Rect2(669, 91, 143, 36), "Flight estimates", _change.bind("Analysis"))
	_items.append(UI.panel(self, Rect2(366, 170, 532, 436), UI.DARK))
	var card := BudgetCard.new()
	card.name = "Budget"
	card.position = Vector2(380, 185)
	add_child(card)
	_items.append(card)
	card.present(record.vacuum)
	_button("Feeds", Rect2(367, 624, 530, 41), "Inspect motors and feeds", _change.bind("Feeds"))


func _analysis() -> void:
	_head.text = "Flight estimates"
	_subtitle.text = "%s   /   %s   ·   %s   ·   %s" % [site.label, Sites.gravity(site),
		Sites.pressure(site), Sites.density(site)] if site else "Full thrust at deck pressure   /   fixed geometry"
	_button("Feeds", Rect2(367, 164, 188, 36), "Propellants", _change.bind("Feeds"))
	_button("Vacuum", Rect2(565, 164, 162, 36), "Vacuum Δv", _change.bind("Vacuum"), true)
	_button("Loads", Rect2(737, 164, 161, 36), "Load paths", _take.bind("loads", 0))
	_value(0, "Launch mass", "%.2f kg" % record.mass_kg)
	_value(1, "Dry mass", "%.2f kg" % record.dry_kg)
	_value(2, "Propellant on board", "%.2f kg" % record.fuel_kg)
	_value(3, "Centre of mass  ·  m", "%+.2f / %+.2f / %+.2f" % [record.com_m.x, record.com_m.y, record.com_m.z])
	_value(4, "Thrust moment", "%.2f N m" % record.torque_nm.length())
	_value(5, "Lifting area", "%.2f m²" % record.wing_m2)
	var headings := ["Event", "Start mass", "Thrust", "First cutoff", "Deck Δv"]
	var columns := [367, 427, 553, 666, 786]
	var widths := [57, 110, 97, 104, 108]
	for k in headings.size():
		_line(headings[k], Rect2(columns[k], 393, widths[k], 31), UI.SEA, k > 0, 15)
	for i in mini(3, record.stages.size() - _first):
		var s: Dictionary = record.stages[_first + i]
		for k in 5:
			var value: String = [str(s.index), Row.kg(s.mass_kg), "%.1f kN" % (s.thrust_n / 1000.0),
				"%.1f s" % s.burn_s, "%.0f m/s" % s.dv_mps][k]
			_line(value, Rect2(columns[k], 428 + i * 35, widths[k], 30), UI.TEXT, k > 0, 14)
	var hint := "Ideal values stop at the first feed depletion in each event. Flight accounts for air, gravity and spool-up."
	if not record.problems.is_empty():
		hint = "\n".join(record.problems)
	var advice := _line(hint, Rect2(367, 534, 525, 78), UI.SUN, false, 15)
	advice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_arrows(record.stages.size(), 3)
