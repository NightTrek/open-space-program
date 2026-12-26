extends Control
## Reference desk over the scene. The workbench stays put when inspecting parts.
const FeedCard = preload("res://client/drafting/feed_card.gd")
const Assets = preload("res://client/studios/assets.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const UI = preload("res://client/program/palette.gd")
const Row = preload("res://client/drafting/part_row.gd")
signal action(id: String, key: Variant)
var mode := ""
var library
var record := {}
var _first := 0
var _head: Label
var _subtitle: Label
var _items: Array[Control] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = Vector2(1280, 720)
	position = Vector2(0, 80)
	UI.panel(self, Rect2(345, 74, 574, 614), Color("0d2032"))
	_head = UI.text(self, Rect2(367, 88, 444, 38), "", 23)
	_subtitle = UI.text(self, Rect2(367, 127, 521, 31), "", 15, UI.SEA)
	UI.button(self, "Close", Rect2(821, 91, 77, 36), "Close", hide, false, 15)
	hide()


func present(id: String, source, data := {}) -> void:
	mode = id
	library = source
	record = data
	_first = 0
	_refresh()
	show()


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
	var y := 167 + index * 36
	_line(title, Rect2(367, y, 246, 30), UI.SUB, false, 15)
	_line(result, Rect2(581, y, 313, 30), color, true, 15)


func _refresh() -> void:
	for item in _items:
		remove_child(item)
		item.queue_free()
	_items.clear()
	match mode:
		"Files": _files()
		"Sets": _sets()
		"Details": _details()
		"Analysis": _analysis()
		"Feeds": _feeds()


func _turn(offset: int) -> void:
	_first = maxi(0, _first + offset)
	_refresh()


func _arrows(total: int, rows: int) -> void:
	_button("PrevPage", Rect2(366, 627, 107, 39), "‹   Previous", _turn.bind(-rows)).disabled = _first == 0
	_line("%d – %d   of   %d" % [_first + 1, mini(_first + rows, total), total] if total else "No files",
		Rect2(540, 627, 185, 39), UI.SUB).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("NextPage", Rect2(792, 627, 105, 39), "Next   ›", _turn.bind(rows)).disabled = _first + rows >= total


func _take(id: String, key: Variant) -> void:
	hide()
	action.emit(id, key)


func _files() -> void:
	_head.text = "Design library"
	_subtitle.text = "Create a blank vehicle or open a working example."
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


func _sets() -> void:
	_head.text = "Engine sets"
	_subtitle.text = "Pick a size to show its motor and both tanks in the catalog."
	var families := {}
	for p in Catalog.search("", "Engines"):
		if p.engine.has("feeds"):
			if not families.has(p.family):
				families[p.family] = []
			families[p.family].append(p)
	var rows := []
	for models in families.values():
		for start in range(0, models.size(), 3):
			rows.append(models.slice(start, start + 3))
	for i in mini(3, rows.size() - _first):
		var models: Array = rows[_first + i]
		var first: Dictionary = models[0]
		var blend: Dictionary = Catalog.PROPELLANTS[first.propellant]
		var inputs: Array = blend.mixture.keys()
		var y := 167 + i * 145
		_items.append(UI.panel(self, Rect2(367, y, 530, 135), UI.DARK))
		_line(first.family, Rect2(386, y + 8, 177, 32), UI.TEXT, false, 19)
		_line(first.specs.cycle.capitalize(), Rect2(567, y + 10, 308, 26), UI.SUB, true, 14)
		for j in inputs.size():
			var name := Catalog.species_name(inputs[j])
			_line(name, Rect2(386 + j * 135, y + 43, 134, 28), Catalog.species_color(inputs[j]), false, 16)
		_line(" + ", Rect2(484, y + 43, 33, 28), UI.SUB)
		_line("1  /  %s  by mass" % str(blend.mixture[inputs[1]]), Rect2(666, y + 43, 209, 28), UI.SUB, true, 14)
		for j in models.size():
			var p: Dictionary = models[j]
			var deck: float = Catalog.performance(p, Catalog.P0).thrust_n / 1000.0
			var label := "%.2f m   ·   %.1f kN" % [2.0 * p.radius_m, deck]
			var b := _button(p.id, Rect2(383 + j * 168, y + 81, 162, 40), label, _take.bind("set", p.id))
			b.tooltip_text = "Show %s and matching tanks. Thrust at deck pressure." % p.name
			b.accessibility_name = p.name + "   " + label
			UI.paint(b, Color("194842"), UI.SEA)
	if rows.size() > 3:
		_arrows(rows.size(), 3)
	else:
		_line("Thrust at deck pressure. Attach each part separately.", Rect2(373, 620, 517, 36), UI.SUB, false, 15)


func _motor_fields(p: Dictionary) -> Array:
	var lower := Catalog.performance(p, Catalog.P0)
	var upper := Catalog.performance(p, 0.0)
	var half := Catalog.performance(p, Catalog.P0, 0.5)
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
		var lower := Catalog.performance(p, 101325.0)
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
	for i in mini(12, fields.size() - _first):
		var row: Array = fields[_first + i]
		_value(i, row[0], row[1], row[2] if row.size() > 2 else UI.TEXT)
	_arrows(fields.size(), 12)


func _change(mode_name: String) -> void:
	mode = mode_name
	_first = 0
	_refresh()


func _feeds() -> void:
	_head.text = "Propellant forecast"
	_button("Back", Rect2(669, 91, 143, 36), "Flight estimates", _change.bind("Analysis"))
	var actors := []
	for stage in record.stages:
		var feeds: Dictionary = stage.propellants
		for id in feeds.engines:
			var motor: Dictionary = feeds.engines[id]
			if motor.lit:
				actors.append({"id": id, "stage": stage.index, "motor": motor, "forecast": feeds})
	if actors.is_empty():
		_subtitle.text = "No motors fire on this vehicle."
		_line("Add a motor or enable one in Adjust.", Rect2(367, 236, 531, 35), UI.SUB)
		return
	var current: Dictionary = actors[_first]
	_subtitle.text = "Event %d   /   Full throttle at deck pressure" % current.stage
	_items.append(UI.panel(self, Rect2(366, 170, 532, 436), UI.DARK))
	var card := FeedCard.new()
	card.name = "FeedCard"
	card.position = Vector2(380, 185)
	add_child(card)
	_items.append(card)
	card.present(current.id, current.motor, current.forecast)
	_arrows(actors.size(), 1)


func _analysis() -> void:
	_head.text = "Flight estimates"
	_button("Loads", Rect2(536, 91, 125, 36), "Load paths", _take.bind("loads", 0))
	_button("Feeds", Rect2(669, 91, 143, 36), "Propellants", _change.bind("Feeds"))
	_subtitle.text = "Full thrust at deck pressure   /   fixed geometry"
	_value(0, "Launch mass", "%.2f kg" % record.mass_kg)
	_value(1, "Dry mass", "%.2f kg" % record.dry_kg)
	_value(2, "Propellant on board", "%.2f kg" % record.fuel_kg)
	_value(3, "Centre of mass  ·  m", "%+.2f / %+.2f / %+.2f" % [record.com_m.x, record.com_m.y, record.com_m.z])
	_value(4, "Thrust moment", "%.2f N m" % record.torque_nm.length())
	_value(5, "Lifting area", "%.2f m²" % record.wing_m2)
	_line("Event       Start mass      Thrust          First cutoff     Ideal Δv", Rect2(367, 393, 531, 31), UI.SEA, false, 15)
	for i in mini(3, record.stages.size() - _first):
		var s: Dictionary = record.stages[_first + i]
		for k in 5:
			var value: String = [str(s.index), Row.kg(s.mass_kg), "%.1f kN" % (s.thrust_n / 1000.0),
				"%.1f s" % s.burn_s, "%.0f m/s" % s.dv_mps][k]
			_line(value, Rect2([370, 457, 572, 679, 801][k], 428 + i * 35, 101, 30), UI.TEXT, false, 14)
	var hint := "Ideal values stop at the first feed depletion in each event. Flight accounts for air, gravity and spool-up."
	if not record.problems.is_empty():
		hint = "\n".join(record.problems)
	var advice := _line(hint, Rect2(367, 534, 525, 78), UI.SUN, false, 15)
	advice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_arrows(record.stages.size(), 3)
