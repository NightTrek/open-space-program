extends Control
## Compare the six measured sources before internal reactions are solved.
## Local moments refer to the selected part. Body totals refer to the
## sampled centre of mass, at the same epoch as the force record.
const UI = preload("res://client/program/palette.gd")
const Reading = preload("res://client/load_paths/readout.gd")
const F = Reading.F
const NAMES := {"engine": "Rocket engines", "jet": "Air-breathing jets",
	"rcs": "Control jets", "aero": "Aerodynamics", "ground": "Ground contact", "wheel": "Reaction wheels"}
const ACTIVE := Color("19494d")
signal changed
var _model: Reading
var _selected := "engine"
var _local := false
var _title: Label
var _rows := {}
var _components := []


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	var curtain := ColorRect.new()
	curtain.color = UI.DARK
	curtain.size = size
	curtain.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(curtain)
	UI.panel(self, Rect2(0, 0, 538, 302), UI.PANEL)
	UI.button(self, "Whole", Rect2(15, 11, 249, 35), "Whole vehicle", _scope.bind(false), false, 15)
	UI.button(self, "Local", Rect2(272, 11, 251, 35), "Selected part", _scope.bind(true), false, 15)
	UI.text(self, Rect2(26, 51, 190, 25), "Source", 13, UI.SUB)
	UI.text(self, Rect2(198, 51, 155, 25), "Force", 13, UI.SUB, true)
	UI.text(self, Rect2(363, 51, 147, 25), "Moment", 13, UI.SUB, true)
	var y := 79
	for key in Reading.Loads.CHANNELS:
		var b := UI.button(self, key, Rect2(15, y, 508, 32), "", _show_channel.bind(key))
		_rows[key] = [b, UI.text(self, Rect2(26, y, 179, 32), NAMES[key], 14),
			UI.text(self, Rect2(207, y, 146, 32), "", 14, UI.TEXT, true),
			UI.text(self, Rect2(363, y, 147, 32), "", 14, UI.TEXT, true)]
		y += 36
	UI.panel(self, Rect2(0, 311, 538, 140), UI.PANEL)
	_title = UI.text(self, Rect2(17, 319, 500, 28), "", 15, UI.SUN)
	for kind in 2:
		var line := 376 + kind * 30
		UI.text(self, Rect2(17, line, 84, 28), ["Force", "Moment"][kind], 14, UI.SUB)
		_components.append([])
		for k in 3:
			var x := 95 + k * 143
			if not kind:
				UI.text(self, Rect2(x, 347, 134, 27), ["X  starboard", "Y  noseward", "Z  dorsal"][k], 13, UI.SUB, true)
			_components[kind].append(UI.text(self, Rect2(x, line, 134, 28), "", 14, UI.TEXT, true))
	_paint()


func _paint() -> void:
	UI.paint($Whole, UI.EDGE if _local else ACTIVE, UI.TEXT if _local else UI.SEA)
	UI.paint($Local, ACTIVE if _local else UI.EDGE, UI.SEA if _local else UI.TEXT)
	for key in _rows:
		var row: Array = _rows[key]
		var chosen: bool = key == _selected
		UI.paint(row[0], Color("39414b") if chosen else Color("152d43"))
		for i in [1, 2, 3]:
			row[i].add_theme_color_override("font_color", UI.SUN if chosen else UI.TEXT)


func _scope(local: bool) -> void:
	_local = local
	_paint()
	changed.emit()


func _show_channel(key: String) -> void:
	_selected = key
	_paint()
	changed.emit()


func _owner() -> Dictionary:
	return _model.parts[_model.id] if _local else _model.report


func item() -> Dictionary:
	return _owner().channels[_selected]


func present(model: Reading) -> Dictionary:
	_model = model
	var owner := _owner()
	$Local.text = "Part   #%d" % model.id
	for key in _rows:
		var row: Array = _rows[key]
		var s: Dictionary = owner.channels[key]
		row[2].text = Reading.units(F.norm(s.force_n), "N")
		row[3].text = Reading.units(F.norm(s.moment_nm), "N·m")
	_title.text = NAMES[_selected] + ("    /    part centre" if _local else "    /    vehicle mass centre")
	var record := item()
	for j in 3:
		_components[0][j].text = Reading.units(record.force_n[j], "N")
		_components[1][j].text = Reading.units(record.moment_nm[j], "N·m")
	return {"part": model.id if _local else 0, "label": NAMES[_selected],
		"point": owner.position_m if _local else owner.sample_center_m, "vector": record.force_n}
