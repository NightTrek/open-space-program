extends Control
## A common viewer for the static assembly and a measured flight.
## The host owns the vehicle. This viewer only retains a detached reading.
const Sources = preload("res://client/load_paths/sources.gd")
const Reading = preload("res://client/load_paths/readout.gd")
const Figure = preload("res://client/load_paths/figure.gd")
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const MODES := {"Total": "Whole joint", "Share": "Part share", "Impulse": "Separation"}
const ROWS := 4
signal back
var model := Reading.new()
var figure := Figure.new()
var _title: Label
var _source: Label
var _selected: Label
var _chain: Label
var _joint: Label
var _notice: Label
var _empty: Label
var _rows := []
var _metrics := []
var _order := []
var _sheet := 0
var _sources := Sources.new()
var _brush := {}
var _highlight := -1


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	var curtain := ColorRect.new()
	curtain.color = UI.DARK
	curtain.size = size
	curtain.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(curtain)
	UI.panel(self, Rect2(14, 8, 1252, 46))
	UI.button(self, "Back", Rect2(24, 15, 123, 32), "‹  Assembly", back.emit, false, 14)
	UI.text(self, Rect2(166, 11, 155, 40), "Load paths", 21)
	_title = UI.text(self, Rect2(326, 11, 388, 40), "", 16, UI.SEA)
	_source = UI.text(self, Rect2(923, 11, 321, 40), "", 15, UI.SUB, true)
	_optics()
	_tables()
	visibility_changed.connect(_restore_rows)
	UI.button(self, "Applied", Rect2(737, 15, 174, 32), "Applied forces", _external, false, 14)
	$Applied.tooltip_text = "Compare measured forces and moments by source, with the signed components of each vector."
	_sources.name = "Sources"
	_sources.position = Vector2(728, 149)
	_sources.size = Vector2(538, 451)
	_sources.hide()
	add_child(_sources)
	_sources.changed.connect(_refresh.bind(false))
	UI.panel(self, Rect2(14, 610, 1252, 100))
	_notice = UI.text(self, Rect2(30, 617, 1218, 31), "", 14, UI.SEA)
	UI.text(self, Rect2(30, 655, 1218, 40),
		"Select a part on the model. Drag to rotate, right-drag to pan and scroll to zoom. Double-click to fit.",
		15, UI.SUB).name = "Instructions"


func _optics() -> void:
	UI.panel(self, Rect2(14, 66, 704, 534))
	UI.text(self, Rect2(29, 73, 135, 32), "PART TRACE", 13, UI.SEA)
	UI.text(self, Rect2(153, 73, 178, 32), "ROUTE TO ROOT", 13, UI.SUN)
	UI.button(self, "Front", Rect2(353, 74, 73, 31), "Front", figure.profile.bind(false), false, 14)
	UI.button(self, "Side", Rect2(432, 74, 73, 31), "Side", figure.profile.bind(true), false, 14)
	UI.button(self, "Split", Rect2(511, 74, 108, 31), "Explode", _split, false, 14)
	UI.button(self, "Fit", Rect2(625, 74, 78, 31), "Fit", figure.fit, false, 14)
	figure.name = "Figure"
	figure.position = Vector2(16, 114)
	figure.size = Vector2(700, 482)
	figure.picked.connect(select_part)
	figure.tooltip_text = "Click to trace a part. Drag to orbit and right-drag to pan. Double-click to fit."
	add_child(figure)


func _tables() -> void:
	UI.panel(self, Rect2(728, 66, 538, 145))
	UI.button(self, "Prev", Rect2(742, 79, 45, 37), "‹", _cycle.bind(-1))
	Fields.picker(self, "Part", Rect2(795, 79, 404, 37), [], _choose)
	UI.button(self, "Next", Rect2(1207, 79, 45, 37), "›", _cycle.bind(1))
	$Prev.accessibility_name = "Previous part"
	$Next.accessibility_name = "Next part"
	_selected = UI.text(self, Rect2(745, 121, 504, 31), "", 14, UI.SUB)
	var x := 743
	for key in MODES:
		UI.button(self, key, Rect2(x, 159, 164, 38), MODES[key], _switch.bind(key.to_lower()), false, 15)
		x += 172
	$Total.tooltip_text = "Reaction on the child side of the connection, including the full branch below it."
	$Share.tooltip_text = "The selected part's contribution to each reaction at the measured acceleration."
	$Impulse.tooltip_text = "Impulse through the remaining joints at the latest release on this piece."
	UI.panel(self, Rect2(728, 221, 538, 196))
	_chain = UI.text(self, Rect2(744, 227, 355, 30), "", 14, UI.SUB)
	UI.button(self, "Less", Rect2(1112, 227, 64, 29), "Prev", _turn.bind(-1), false, 13)
	UI.button(self, "More", Rect2(1183, 227, 69, 29), "Next", _turn.bind(1), false, 13)
	$Less.accessibility_name = "Previous connection page"
	$More.accessibility_name = "Next connection page"
	_empty = UI.text(self, Rect2(746, 265, 481, 123), "Root part    /    No parent connection", 16, UI.SUB)
	for slot in ROWS:
		var y := 263 + slot * 37
		var b := Sources.row_button(self, "Row%d" % slot, Rect2(743, y, 508, 33), _row.bind(slot))
		_rows.append([b, UI.text(b, Rect2(12, 0, 104, 33), "", 14),
			UI.text(b, Rect2(120, 0, 219, 33), "", 14),
			UI.text(b, Rect2(345, 0, 151, 33), "", 14, UI.SEA, true)])
	UI.panel(self, Rect2(728, 427, 538, 173))
	_joint = UI.text(self, Rect2(745, 436, 500, 33), "", 16, UI.SUN)
	for k in 4:
		var x0 := 745 + (k % 2) * 257
		var y := 471 + floori(k / 2.0) * 58
		_metrics.append([UI.text(self, Rect2(x0, y, 236, 22), "", 13, UI.SUB),
			UI.text(self, Rect2(x0, y + 20, 236, 31), "", 18)])


func show_sample(sample: Dictionary, title: String, aircraft: bool, prefer := 0, reset := false) -> void:
	if reset:
		_sources.hide()
		figure.reset(aircraft)
		model = Reading.new()
	_title.text = title
	var changed := model.present(sample, prefer)
	if not model.report.ok:
		_sources.hide()
		for row in _rows:
			row[0].hide()
		_notice.text = model.report.reason
		return
	if changed or reset:
		_order = model.parts.keys()
		$Part.clear()
		for id in _order:
			$Part.add_item("#%d    %s" % [id, model.parts[id].name])
	_refresh(changed or reset)


func _split() -> void:
	figure.toggle_split()
	$Split.text = "Assemble" if figure.separated else "Explode"


func select_part(id: int) -> void:
	model.select(id)
	_refresh(false)


func _choose(n: int) -> void:
	select_part(_order[n])


func _cycle(by: int) -> void:
	_choose(posmod(_order.find(model.id) + by, _order.size()))


func _turn(step: int) -> void:
	model.index = _sheet + step * ROWS
	_refresh(false)


func _row(slot: int) -> void:
	model.index = _sheet + slot
	_refresh(false)


func _switch(key: String) -> void:
	model.compare(key)
	_refresh(false)


func _external() -> void:
	_sources.visible = not _sources.visible
	_refresh(false)


# Flight centre can cover the workshop and return without a new sample.
func _restore_rows() -> void:
	if is_visible_in_tree() and model.report.get("ok", false):
		if _sources.visible:
			_sources.present(model)
		else:
			_show_chain()


func _refresh(rebuilt: bool) -> void:
	$Applied.visible = model.report.source != "design"
	$Applied.disabled = not model.report.available
	if not model.report.available:
		_sources.hide()
	$Applied.text = "Joint reactions" if _sources.visible else "Applied forces"
	var overlay: Dictionary = _sources.present(model) if _sources.visible else {}
	figure.present(model, rebuilt, overlay)
	$Split.text = "Assemble" if figure.separated else "Explode"
	_source.text = model.origin()
	$Part.select(_order.find(model.id))
	var item: Dictionary = model.parts[model.id]
	_selected.text = "Part   %s       Branch   %s       All parts   %s" % [
		Reading.mass(item.mass_kg), Reading.mass(item.branch_kg), Reading.mass(model.report.mass_kg)]
	for key in MODES:
		var button := get_node(key)
		var focused: bool = model.mode == key.to_lower()
		button.visible = not _sources.visible
		if _brush.get(key) != focused:
			_brush[key] = focused
			UI.paint(button, Color("17494b") if focused else UI.EDGE, UI.SEA if focused else UI.TEXT)
	$Less.visible = not _sources.visible
	$More.visible = not _sources.visible
	if _sources.visible:
		for row in _rows:
			row[0].hide()
		_source.text = model.origin(false)
		_notice.text = "Arrow shows force direction. Read signed components in vehicle axes. Source totals exclude uniform gravity and internal joint reactions."
		_notice.add_theme_color_override("font_color", UI.SEA)
		return
	$Share.disabled = not model.report.available or model.chain.size() < 2
	$Impulse.disabled = not model.report.separation
	_show_chain()
	_show_cut()
	_note()


func _show_chain() -> void:
	var count := model.chain.size() - 1
	_sheet = model.index - model.index % ROWS
	_empty.visible = count == 0
	$Less.disabled = _sheet == 0
	$More.disabled = _sheet + ROWS >= count
	_chain.text = "Connections to root"
	if count > 0:
		_chain.text += "     %d–%d of %d" % [_sheet + 1, mini(_sheet + ROWS, count), count]
	for slot in ROWS:
		var n := _sheet + slot
		var cells: Array = _rows[slot]
		cells[0].visible = n < count
		if n >= count:
			continue
		var id: int = model.chain[n]
		var row := model.joint(n)
		var focus := n == model.index
		if _highlight != model.index or not _brush.has(slot) or _brush[slot] != focus:
			UI.paint(cells[0], Color("39414b") if focus else Color("12273a"))
			_brush[slot] = focus
			for j in [1, 2, 3]:
				cells[j].add_theme_color_override("font_color", UI.SUN if focus else UI.TEXT if j == 2 else UI.SUB)
		cells[1].text = "#%d  →  #%d" % [id, model.chain[n + 1]]
		cells[2].text = model.parts[id].name
		var kind := "branch mass"
		if model.mode == "impulse":
			kind = "separation impulse"
			cells[3].text = Reading.units(Reading.F.norm(row.impulse_ns), "N·s") if row else Reading.EMPTY
		elif model.report.available:
			kind = "share from part #%d" % model.id if model.mode == "share" else "whole joint"
			cells[3].text = Reading.units(row.load_n, "N")
		else:
			cells[3].text = Reading.mass(row.branch_kg)
		Sources.describe(cells[0], "Inspect connection #%d to #%d, %s, %s %s" % [
			id, model.chain[n + 1], cells[2].text, kind, cells[3].text], focus)
	_highlight = model.index


func _show_cut() -> void:
	var face: Dictionary = model.cuts.get(model.cut_id(), {})
	_joint.text = "Root     /     #" + str(model.id)
	if model.mode == "impulse" and not face:
		var event: Dictionary = model.report.separation
		_joint.text = "Release at #%d  →  #%d" % [event.child_id, event.parent_id]
	if face:
		var title: String = "Child face" if face.attachment == "socket" else face.attachment.capitalize() + " face"
		_joint.text = "#%d  →  #%d     /     %s" % [face.child_id, face.parent_id, title]
	var values := model.metrics()
	for j in values.size():
		var pair: Array = _metrics[j]
		pair[0].text = values[j][0]
		pair[1].text = values[j][1]
		pair[1].tooltip_text = values[j][1]


func _note() -> void:
	var text := "Each row shows the mass supported at that connection. Open Sensors in flight to measure forces."
	if model.mode == "impulse":
		text = "Impulse at separation through the joints retained on this piece. The arrow shows direction on the child."
		if not model.cut_id():
			text = "The release changed the motion of the entire piece. Select a connected part to trace an impulse through its supports."
	elif model.mode == "share":
		text = "Contribution from part #%d to each reaction. Sum vectors across the branch to recover the whole joint." % model.id
	elif model.report.available:
		text = "The arrow shows force direction on the child. Positive axial load pulls the joint apart. A negative load compresses it."
	elif model.report.source == "off":
		text = "Choose Record loads and advance the clock to measure forces. Each row currently shows the mass on its branch."
	elif model.report.source != "design":
		text = "Waiting for a physical step. Mass and attachment geometry are available now."
	_notice.text = text
	_notice.add_theme_color_override("font_color", UI.SEA)
