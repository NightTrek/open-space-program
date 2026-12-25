extends Control
## Reference desk over the scene. The workbench stays put when inspecting parts.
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
		"Details": _details()
		"Analysis": _analysis()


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
	for i in 3:
		var key: String = ["dart", "spire", "swift"][i]
		_button(key.capitalize(), Rect2(367 + i * 179, 221, 171, 71),
			["Dart\nSounding rocket", "Spire\nTwo stages", "Swift\nResearch jet"][i], _take.bind("example", key))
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


func _details() -> void:
	var p := record
	_head.text = p.name
	_subtitle.text = "%s     /     %s     /     %s" % [p.category, p.family, p.id]
	var fields := [
		["Dry mass", Row.kg(p.dry_kg)], ["Loaded mass", Row.kg(p.wet_kg)],
		["Size  ·  X  /  Y  /  Z", "%.2f  /  %.2f  /  %.2f m" % [p.size_m.x, p.size_m.y, p.size_m.z]],
		["Material", p.material.capitalize()], ["Temperature rating", "%.0f K" % p.temperature_k],
		["Frontal area", "%.3f m²" % p.aero.area_m2], ["Drag coefficient", "%.3f" % p.aero.cd]]
	if p.propellant:
		fields.append(["Propellant", Catalog.PROPELLANTS[p.propellant].name])
	if not p.tank.is_empty():
		fields.append(["Internal volume", "%.3f m³" % p.tank.volume_m3])
	if not p.engine.is_empty():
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
		if p.specs[field] is Dictionary or p.specs[field] is Array:
			continue
		fields.append([str(field).capitalize(), str(p.specs[field])])
	fields.append(["Mounts", ", ".join(p.mounts.map(func(m): return m.id))])
	fields.append(["Materials estimate", "%.2f cr" % (p.cost_mcr * 0.001)])
	for i in mini(12, fields.size() - _first):
		var row: Array = fields[_first + i]
		_value(i, row[0], row[1])
	_arrows(fields.size(), 12)


func _analysis() -> void:
	_head.text = "Flight estimates"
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
