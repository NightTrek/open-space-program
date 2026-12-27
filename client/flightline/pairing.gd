extends Control
## Both setup paths are paused previews. Confirm is the only signal that
## asks the flight desk to create vehicles or hand off existing controllers.
signal cancel
signal plan(a: Dictionary, b: Dictionary, setup: Dictionary)
signal confirm(practice: bool, a: Dictionary, b: Dictionary, setup: Dictionary)
const UI = preload("res://client/program/palette.gd")
const Inputs = preload("res://client/controls/inputs.gd")
const Partners = preload("res://client/flightline/partners.gd")
const Observer = preload("res://client/berthing/observer.gd")
const Workshop = Partners.Workshop
const Pair = Partners.Pair
const FIELDS := [
	["Altitude", "Orbit altitude · km", "200", "altitude_m", 1000.0],
	["Gap", "Axial gap · m", "40", "gap_m", 1.0],
	["Right", "Right offset · m", "1.6", "right_m", 1.0],
	["Up", "Up offset · m", "-0.8", "up_m", 1.0],
	["Closure", "Closing speed · m/s", "0.08", "closure_mps", 1.0]]
var preview: Pair
var _sources: Partners
var _workshop: Workshop
var _eye := Observer.new()
var _cards := []
var _fields := []
var _live := []
var _placeholder: Label
var _notice: Label
var _consent: Label
var _activate := false
var _settings := {}


func _ready() -> void:
	size = Vector2(1280, 724)
	UI.panel(self, Rect2(14, 8, 1252, 46))
	UI.button(self, "Cancel", Rect2(24, 15, 105, 32), "‹  Range", cancel.emit, false, 15)
	UI.text(self, Rect2(151, 9, 244, 44), "Docking setup", 22)
	UI.button(self, "Practice", Rect2(444, 15, 190, 32), "Practice docking", _load.bind(true), false, 15)
	UI.button(self, "Existing", Rect2(644, 15, 190, 32), "Pair flights", _load.bind(false), false, 15)
	UI.text(self, Rect2(855, 14, 173, 34), "RANGE PAUSED", 13, UI.SUB, true)
	UI.button(self, "Plan", Rect2(1050, 15, 196, 32), "Plan approach", _plan, false, 15)
	$Plan.tooltip_text = "Rehearse a transfer to the moving collar before taking control of both ships."
	UI.panel(self, Rect2(14, 66, 756, 450), UI.PANEL)
	_placeholder = UI.text(self, Rect2(97, 227, 588, 128), "", 21, UI.SUB)
	_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_eye.name = "Preview"
	_eye.position = Vector2(15, 67)
	_eye.size = Vector2(754, 448)
	add_child(_eye)
	_card(0, "Chaser", 66)
	_card(1, "Target", 296)
	UI.panel(self, Rect2(14, 527, 1252, 84))
	for i in FIELDS.size():
		var x := 33 + 194 * i
		var row: Array = FIELDS[i]
		_fields.append(UI.text(self, Rect2(x, 535, 181, 24), row[1], 14, UI.SUB))
		var field := Inputs.field(self, row[0], Rect2(x, 562, 177, 36), "", row[2])
		field.text_changed.connect(_input_value)
		_fields.append(field)
		_live.append(UI.text(self, Rect2(x, 536, 178, 64), "", 16, UI.TEXT))
	UI.button(self, "Jets", Rect2(1007, 550, 239, 39), "", _jets, false, 15)
	UI.panel(self, Rect2(14, 622, 1252, 88))
	_consent = UI.text(self, Rect2(33, 632, 910, 28), "", 17)
	_notice = UI.text(self, Rect2(33, 663, 910, 30), "", 15, UI.SEA)
	UI.button(self, "Confirm", Rect2(958, 643, 287, 46), "", _confirm, true, 17)


func _card(side: int, id: String, y: int) -> void:
	UI.panel(self, Rect2(782, y, 484, 220))
	UI.text(self, Rect2(800, y + 9, 182, 29), id.to_upper(), 14, UI.SEA)
	var metric := UI.text(self, Rect2(944, y + 9, 302, 29), "", 14, UI.SUB, true)
	var box := Inputs.picker(self, id, Rect2(851, y + 45, 344, 38), [], _choose.bind(side))
	box.accessibility_name = id + " vehicle"
	UI.text(self, Rect2(801, y + 91, 372, 23), "Exposed collar", 14, UI.SUB)
	var collar := UI.text(self, Rect2(852, y + 120, 342, 34), "", 17)
	collar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var arrows := []
	for delta in [-1, 1]:
		var x := 800 if delta < 0 else 1204
		var text := "‹" if delta < 0 else "›"
		var suffix := "Prev" if delta < 0 else "Next"
		var vehicle := UI.button(self, id + suffix, Rect2(x, y + 45, 43, 38),
			text, _move.bind(side, delta), false, 22)
		var port := UI.button(self, id + "Port" + suffix, Rect2(x, y + 120, 43, 34),
			text, _port.bind(side, delta), false, 22)
		var action := ("Previous " if delta < 0 else "Next ") + id.to_lower()
		vehicle.accessibility_name = action + " vehicle"
		port.accessibility_name = action + " collar"
		arrows.append({"step": delta, "vehicle": vehicle, "port": port})
	var detail := UI.text(self, Rect2(800, y + 166, 448, 42), "", 14, UI.SUB)
	_cards.append({"picker": box, "metric": metric, "collar": collar, "detail": detail, "arrows": arrows})


func present(workshop: Workshop, practice: bool) -> void:
	_workshop = workshop
	for row in FIELDS:
		get_node(row[0]).text = row[2]
	show()
	_load(practice)


func _load(practice: bool) -> void:
	_sources = Partners.new(_workshop, practice)
	_activate = practice
	$Plan.visible = not practice
	UI.paint($Practice, UI.SEA if practice else UI.EDGE, UI.DARK if practice else UI.TEXT)
	UI.paint($Existing, UI.EDGE if practice else UI.SEA, UI.TEXT if practice else UI.DARK)
	for item in _fields:
		item.visible = practice
	for item in _live:
		item.visible = not practice
	$Confirm.text = "Create two flights" if practice else "Take control of both"
	_consent.text = ("Create two new flights at the current range time. Existing launches keep their trajectories."
		if practice else "Hand over both live flights and cut controllable thrust. Both keep their current orbits.")
	for i in 2:
		var picker: OptionButton = _cards[i].picker
		picker.clear()
		for row in _sources.rows:
			picker.add_item(row.label)
			picker.set_item_tooltip(picker.item_count - 1, row.label)
		_select(i, _sources.selected[i])
	_eye.select(0)
	_refresh()


func _select(side: int, index: int) -> void:
	_sources.selected[side] = index
	var card: Dictionary = _cards[side]
	card.picker.select(index)
	card.picker.tooltip_text = _sources.rows[index].label
	card.report = _sources.report(side)
	card.ports = card.report.ports
	card.cursor = 0
	_collar(side)


func _move(side: int, step: int) -> void:
	_choose(posmod(_sources.selected[side] + step, _sources.rows.size()), side)


func _choose(index: int, side: int) -> void:
	_select(side, index)
	_eye.reset()
	_refresh()


func _port(side: int, step: int) -> void:
	var card: Dictionary = _cards[side]
	card.cursor = posmod(card.cursor + step, card.ports.size())
	_collar(side)
	_refresh()


func _face_help(ports: Array, index: int) -> String:
	if ports.is_empty():
		return "No exposed collar."
	var cursor := posmod(index, ports.size())
	var face: Dictionary = ports[cursor]
	var count := "Only exposed collar" if ports.size() == 1 else "%d of %d" % [cursor + 1, ports.size()]
	return "%s #%d, %s face. %s." % [face.name, face.id, face.side, count]


func _arrow(button: Button, choices: int, detail: String) -> void:
	button.disabled = choices < 2
	button.accessibility_description = detail
	button.tooltip_text = button.accessibility_name + "\n" + detail


func _collar(side: int) -> void:
	var card: Dictionary = _cards[side]
	card.picker.accessibility_description = card.picker.text + "\n" + _face_help(card.ports, card.cursor)
	var rows := _sources.rows
	for arrow in card.arrows:
		var index := posmod(_sources.selected[side] + arrow.step, rows.size())
		_arrow(arrow.vehicle, rows.size(), rows[index].label if rows.size() > 1 else "Only one flight is available.")
		_arrow(arrow.port, card.ports.size(), _face_help(card.ports, card.cursor + arrow.step))
	var report: Dictionary = card.report
	card.metric.text = "%d jets    ·    %.2f kg mono" % [report.installed_jets, report.loaded_kg] if report.ok else ""
	if not card.ports:
		card.collar.text = "No exposed collar"
		card.detail.text = "Fit and enable a Haven with one open face in the assembly bay."
		_sources.ports[side] = 0
		return
	var face: Dictionary = card.ports[card.cursor]
	_sources.ports[side] = face.id
	card.collar.text = "%s   /   #%d    ·    %d of %d" % [face.name, face.id, card.cursor + 1, card.ports.size()]
	card.detail.text = "Ø %.2f m     ·     %s face     ·     %.1f kN axial load" % [
		face.radius_m * 2.0, face.side, face.axial_n * 0.001]


func _input_value(_value: String) -> void:
	_refresh()


func _jets() -> void:
	_activate = not _activate
	_refresh()


func _refresh() -> void:
	var installed: int = _cards[0].report.get("installed_jets", 0)
	var active: int = _cards[0].report.get("jet_count", 0)
	$Jets.disabled = installed == 0 or active == installed
	var activated: bool = _activate and not $Jets.disabled
	$Jets.text = "✓  Activate jets" if activated else "Activate jets"
	if $Jets.disabled:
		$Jets.text = "Jets already active" if installed else "No chaser jets"
	UI.paint($Jets, Color("194842") if activated else UI.EDGE, UI.SEA if activated else UI.TEXT)
	_settings = {"activate": activated}
	if _sources.practice:
		for row in FIELDS:
			var text: String = get_node(row[0]).text.strip_edges()
			if not text.is_valid_float() or not is_finite(text.to_float() * row[4]):
				explain("Enter a finite number for " + row[1].to_lower() + ".")
				return
			_settings[row[3]] = text.to_float() * row[4]
	preview = _sources.preview(_settings)
	if not preview:
		explain(_sources.warning)
		return
	var s := preview.view()
	$Plan.disabled = false
	$Confirm.disabled = false
	_eye.show()
	_eye.sync(preview, s)
	_placeholder.hide()
	var values := ["Axial gap\n" + UI.distance(s.gap_m), "Side offset\n" + UI.distance(s.lateral_m),
		"Axis error\n%.1f°" % s.alignment_deg, "Relative speed\n%.3f m/s" % s.speed_mps,
		"Closing speed\n%+.3f m/s" % s.closure_mps]
	for i in _live.size():
		_live[i].text = values[i]
	_notice.add_theme_color_override("font_color", UI.SUN)
	if absf(s.a.radius_m - s.b.radius_m) >= s.capture_m:
		_notice.text = "Collar size mismatch exceeds the capture travel. Choose matching diameters to latch."
	elif not activated and active == 0:
		_notice.text = "Without active jets the chaser cannot translate on command."
	elif _cards[0].report.loaded_kg <= 0.0:
		_notice.text = "No monopropellant loaded. The chaser cannot translate on command."
	elif s.jet_count > 0 and s.fuel_kg <= 0.0:
		_notice.text = "Active jets have no connected monopropellant. Check the chaser's fuel path."
	elif s.jet_count > 0 and s.braking_mps2 <= 0.0:
		_notice.text = "No braking thrust on this axis. Check jet placement and orientation before approaching."
	else:
		_notice.text = "Start paused. Choose Guide in to approach automatically or steer with the docking controls."
		_notice.add_theme_color_override("font_color", UI.SEA)


func explain(message: String) -> void:
	preview = null
	_eye.hide()
	_placeholder.show()
	_placeholder.text = message
	$Plan.disabled = true
	$Confirm.disabled = true
	_notice.text = "Select two vehicles with exposed docking collars and review their starting conditions."
	_notice.add_theme_color_override("font_color", UI.SUN)
	for label in _live:
		label.text = "—"


func _confirm() -> void:
	if preview:
		confirm.emit(_sources.practice, _sources.choice(0), _sources.choice(1), _settings)


func _plan() -> void:
	if preview and not _sources.practice:
		plan.emit(_sources.choice(0), _sources.choice(1), _settings)


func resume() -> void:
	# Return from a flight or a rehearsal with the same pair and collar
	# choices. The two ships may now have different propellant loads.
	for i in 2:
		var card: Dictionary = _cards[i]
		card.report = _sources.report(i)
		card.ports = card.report.ports
		card.cursor = maxi(0, card.ports.find_custom(func(face): return face.id == _sources.ports[i]))
		_collar(i)
	show()
	_refresh()
