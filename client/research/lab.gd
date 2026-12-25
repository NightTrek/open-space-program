extends Control
## Fleet-wide journal. Recording uses the selected ship. The host owns the
## shared clock, navigation, command validation, persistence and flight.

signal navigate(page: String)
signal message(text: String)
signal jump(seconds: float)

const UI = preload("res://client/program/palette.gd")
const Plot = preload("res://client/research/wind_plot.gd")
const Instruments = preload("res://core/research/instruments.gd")
const Papers = preload("res://core/research/papers.gd")
const ROWS := 4
const EVENTS := 8

var _world
var _source := {}
var _view := {}
var _buttons := {}
var _history := false
var _serial := 0
var _citation := 0
var _sensor := "wind"
var _project := "forecast"
var _selected := ""
var _notice := ""
var _error := false


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button("GoHome", "Program  →", Rect2(679, 97, 112, 42), navigate.emit.bind("Home"))
	_button("GoRelay", "Relay  →", Rect2(679, 97, 112, 42), navigate.emit.bind("Relay"))
	_button("GoFlight", "Flight  →", Rect2(801, 97, 103, 42), navigate.emit.bind("Flight"))
	_button("Jump1", "+ 1 s", Rect2(914, 97, 86, 42), _jump.bind(1.0))
	_button("Jump60", "+ 60 s", Rect2(1010, 97, 105, 42), _jump.bind(60.0))
	_button("History", "History", Rect2(1125, 97, 131, 42), _toggle_history)
	_arrows("Instrument", 44, 352, 211, _instrument)
	_arrows("Profile", 44, 352, 291, _profile)
	_button("Record", "Record wind", Rect2(44, 367, 346, 44), _record, true)
	_button("JumpLull", "Jump to next lull", Rect2(44, 649, 346, 43), _lull)
	_arrows("Evidence", 730, 776, 171, _evidence)
	for i in ROWS:
		var id := "Evidence%d" % i
		var b := _button(id, "", Rect2(442, 218 + i * 58, 372, 52), _select_row.bind(i))
		UI.text(b, Rect2(13, 3, 227, 24), "", 16).name = "Title"
		UI.text(b, Rect2(13, 25, 346, 23), "", 14, UI.SUB).name = "Meta"
		UI.text(b, Rect2(240, 3, 119, 24), "", 14, UI.SEA, true).name = "Status"
	_button("Curate", "Curate", Rect2(442, 649, 156, 43), _curate)
	_button("CurateAll", "Curate all", Rect2(608, 649, 206, 43), _study.bind("curate_all", []), true)
	var i := 0
	for key in Papers.TOPICS:
		var b := _button("Paper" + key.capitalize(), "", Rect2(866, 212 + i * 41, 370, 36), _project_choice.bind(key))
		UI.text(b, Rect2(11, 0, 26, 36), "%02d" % (i + 1), 13, UI.SUB).name = "Index"
		UI.text(b, Rect2(40, 0, 225, 36), Papers.TOPICS[key].title, 15).name = "Title"
		UI.text(b, Rect2(266, 0, 93, 36), "", 14, UI.SEA, true).name = "Status"
		i += 1
	_button("Publish", "Publish", Rect2(866, 649, 370, 43), _publish, true)
	_button("SeePaper", "View publication   →", Rect2(866, 649, 370, 43), _read_paper)
	for j in EVENTS:
		var b := _button("Entry%d" % j, "", Rect2(44, 213 + j * 53, 728, 48), _select_event.bind(j))
		UI.text(b, Rect2(13, 0, 53, 48), "", 14, UI.SUB).name = "Index"
		UI.text(b, Rect2(75, 0, 142, 48), "", 15, UI.SUB).name = "When"
		UI.text(b, Rect2(228, 0, 117, 48), "", 15, UI.SEA).name = "Kind"
		UI.text(b, Rect2(343, 0, 369, 48), "", 16).name = "Title"
	_arrows("History", 44, 734, 650, _event)
	_arrows("Citation", 824, 1198, 543, _cite)
	_button("ShowEvidence", "Inspect source  →", Rect2(824, 649, 412, 43), _follow)


func _button(id: String, title: String, rect: Rect2, action: Callable, accent := false) -> Button:
	var b := UI.button(self, id, rect, title, action, accent, 15)
	_buttons[id] = b
	return b


func _arrows(id: String, left: int, right: int, top: int, action: Callable) -> void:
	var a := _button("Prev" + id, "‹", Rect2(left, top, 38, 38), action.bind(-1))
	var b := _button("Next" + id, "›", Rect2(right, top, 38, 38), action.bind(1))
	a.tooltip_text = "Previous " + id.to_lower()
	b.tooltip_text = "Next " + id.to_lower()


func present(world) -> void:
	if not is_same(_source, world.research.state):
		_history = false
		_selected = ""
		_notice = ""
		_source = world.research.state
	_world = world
	_refresh()


func _refresh() -> void:
	_view = _world.research.inspect(_world)
	for key in _buttons:
		_buttons[key].visible = false
	var station: bool = not _view.station.is_empty()
	_buttons.GoHome.visible = not station
	_buttons.GoRelay.visible = station
	_buttons.GoFlight.visible = station
	_buttons.History.visible = true
	_buttons.History.text = "Back to lab" if _history else "History"
	_buttons.Jump1.visible = true
	_buttons.Jump60.visible = true
	if _history:
		_entries()
	else:
		_lab()
	queue_redraw()


static func _chip(button: Button, active: bool, status: String, color: Color) -> void:
	if button.get_meta("active", not active) != active:
		button.set_meta("active", active)
		UI.paint(button, Color("194844") if active else Color("152f44"), UI.TEXT)
	if button.has_node("Status"):
		var label: Label = button.get_node("Status")
		label.text = status
		label.add_theme_color_override("font_color", color)
	button.get_node("Title").add_theme_color_override("font_color", UI.SEA if active else UI.TEXT)


func _show_arrows(id: String, visible_now: bool, count: int) -> void:
	for prefix in ["Prev", "Next"]:
		var b: Button = _buttons[prefix + id]
		b.visible = visible_now
		b.disabled = count < 2


func _lab() -> void:
	_show_arrows("Instrument", true, Instruments.SENSORS.size())
	_show_arrows("Profile", true, Instruments.PROFILES.size())
	var station: Dictionary = _view.station
	var available := not station.is_empty()
	for id in ["Record", "JumpLull", "Curate", "CurateAll", "Publish"]:
		_buttons[id].visible = true
	_buttons.Record.disabled = not available or not station.online or (_sensor == "wind" and station.body != "vela")
	_buttons.Record.text = "Record " + _sensor
	_buttons.Record.tooltip_text = "Queue this measurement on the ship. Use + 60 s to allow time for delivery."
	if not available:
		_buttons.Record.text = "Select a vessel in Program"
	elif not station.online:
		_buttons.Record.text = "Science needs power in Relay"
	elif _buttons.Record.disabled:
		_buttons.Record.text = "Vane available at Vela"
	_buttons.JumpLull.disabled = _view.lull.is_empty()
	_buttons.JumpLull.tooltip_text = "Advance the shared clock to the predicted lull. Flight controls stay manual."
	_buttons.CurateAll.text = "Curate all (%d)" % _view.fresh
	_buttons.CurateAll.disabled = _view.fresh == 0
	_evidence_buttons()
	for key in _view.projects:
		var paper: Dictionary = _view.projects[key]
		var status := "Published" if paper.published else ("Ready" if paper.ready else "Open")
		var tone := UI.SEA if paper.published else (UI.SUN if paper.ready else UI.SUB)
		var b: Button = _buttons["Paper" + key.capitalize()]
		b.visible = true
		b.tooltip_text = paper.claim if paper.ready else paper.reason
		b.accessibility_name = paper.title + ", " + status
		_chip(b, key == _project, status, tone)
	var selected: Dictionary = _view.projects[_project]
	_buttons.SeePaper.visible = selected.published
	_buttons.Publish.visible = not selected.published
	_buttons.Publish.disabled = not selected.ready or selected.published
	_buttons.Publish.text = "Publish findings"


func _evidence_buttons() -> void:
	var ids: Array = _view.shelf.keys()
	_show_arrows("Evidence", true, ids.size())
	if _selected not in ids:
		_selected = ids.back() if ids else ""
	var place := ids.find(_selected)
	var first := maxi(0, place - posmod(place, ROWS))
	for i in ROWS:
		var b: Button = _buttons["Evidence%d" % i]
		if first + i >= ids.size():
			continue
		var id: String = ids[first + i]
		var row: Dictionary = _view.shelf[id]
		var item: Dictionary = row.source
		b.visible = true
		b.set_meta("id", id)
		b.get_node("Title").text = item.title
		b.get_node("Meta").text = "%s   •   %s   •   %s" % [
			item.tag.capitalize(), item.body.capitalize(), _value(item)]
		b.tooltip_text = item.title + "  /  " + id
		b.accessibility_name = item.title + ", " + row.status + ", " + item.tag
		_chip(b, id == _selected, row.status, UI.SEA if row.curated else (UI.TEXT if row.available else UI.SUN))
	var active: Dictionary = _view.shelf.get(_selected, {})
	_buttons.Curate.disabled = active.is_empty() or not active.available or active.curated
	_buttons.Curate.text = "Curated" if active.get("curated", false) else "Curate"


static func _value(item: Dictionary) -> String:
	if item.unit == "m":
		return UI.distance(item.value)
	return "%.3f %s" % [item.value, item.unit] if item.sensor == "wind" else "%.2f %s" % [item.value, item.unit]


static func _title(event: Dictionary) -> String:
	match event.kind:
		"record": return event.proof.kind + "  ·  " + event.proof.tag.capitalize()
		"curate": return event.proof.title + "  ·  " + event.proof.tag.capitalize()
		"publish": return Papers.TOPICS[event.id].title
	return event.id.capitalize() + " profile"


func _references() -> Array:
	if _view.journal.is_empty():
		return []
	var entry: Dictionary = _view.journal[_serial - 1]
	if entry.kind == "publish":
		return entry.proof.ids
	if entry.kind in ["record", "curate"]:
		return [entry.id]
	return []


func _entries() -> void:
	var events: Array = _view.journal
	_serial = clampi(_serial, 1, events.size()) if events else 0
	var offset := events.size() - _serial
	var first := events.size() - (offset - posmod(offset, EVENTS))
	for i in EVENTS:
		if first - i < 1:
			continue
		var entry: Dictionary = events[first - i - 1]
		var b: Button = _buttons["Entry%d" % i]
		b.set_meta("serial", entry.serial)
		b.visible = true
		b.get_node("Index").text = "#%d" % entry.serial
		b.get_node("When").text = UI.clock(entry.epoch_s)
		b.get_node("Kind").text = entry.kind.capitalize()
		b.get_node("Title").text = _title(entry)
		b.accessibility_name = entry.kind.capitalize() + " " + _title(entry)
		b.tooltip_text = _title(entry)
		_chip(b, entry.serial == _serial, "", UI.TEXT)
	_show_arrows("History", true, events.size())
	var refs := _references()
	_buttons.ShowEvidence.visible = not refs.is_empty()
	_show_arrows("Citation", not refs.is_empty(), refs.size())


func _study(kind: String, args: Array) -> void:
	var result: Dictionary = _world.study(kind, args)
	_error = not result.ok
	_notice = result.reason
	if result.ok and kind == "record":
		_selected = result.id
	_refresh()
	message.emit(_notice)


func _instrument(step: int) -> void:
	var ids := Instruments.SENSORS.keys()
	_sensor = ids[posmod(ids.find(_sensor) + step, ids.size())]
	_refresh()


func _profile(step: int) -> void:
	var ids := Instruments.PROFILES.keys()
	_study("profile", [ids[posmod(ids.find(_view.profile) + step, ids.size())]])


func _record() -> void:
	_study("record", [_sensor])


func _curate() -> void:
	_study("curate", [_selected])


func _publish() -> void:
	_study("publish", [_project])


func _read_paper() -> void:
	_serial = _world.research.state.publications[_project].serial
	_history = true
	_citation = 0
	_refresh()


func _jump(seconds: float) -> void:
	_notice = ""
	jump.emit(seconds)
	_refresh()


func _lull() -> void:
	if not _view.lull.is_empty():
		_jump(_view.lull.wait_s)


func _evidence(step: int) -> void:
	var ids: Array = _view.shelf.keys()
	_selected = ids[posmod(ids.find(_selected) + step, ids.size())]
	_refresh()


func _select_row(index: int) -> void:
	_selected = _buttons["Evidence%d" % index].get_meta("id")
	_refresh()


func _project_choice(id: String) -> void:
	_project = id
	_refresh()


func _toggle_history() -> void:
	_history = not _history
	_serial = _view.journal.size()
	_citation = 0
	_refresh()


func _select_event(index: int) -> void:
	_serial = _buttons["Entry%d" % index].get_meta("serial")
	_citation = 0
	_refresh()


func _event(step: int) -> void:
	_serial = posmod(_serial - 1 + step, _view.journal.size()) + 1
	_citation = 0
	_refresh()


func _cite(step: int) -> void:
	_citation = posmod(_citation + step, _references().size())
	queue_redraw()


func _follow() -> void:
	_selected = _references()[_citation]
	_history = false
	_refresh()


func _fit(copy: String, width: float, px: int) -> String:
	var font := get_theme_default_font()
	if font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return copy
	var left := 0
	var right := copy.length()
	while right - left > 1:
		var middle := floori((left + right) * 0.5)
		var short := copy.left(middle) + "…"
		if font.get_string_size(short, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
			left = middle
		else:
			right = middle
	return copy.left(left) + "…"


func _text(x: float, y: float, width: float, copy: String, px := 16,
		color := UI.TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(get_theme_default_font(), Vector2(x, y), _fit(copy, width, px),
		align, width, px, color)


func _paragraph(x: float, y: float, width: float, copy: String, lines: int, color: Color) -> void:
	var line := ""
	for word in copy.split(" "):
		var next := word if not line else line + " " + word
		if lines > 1 and _fit(next, width, 16) != next:
			_text(x, y, width, line, 16, color)
			line = word
			y += 22
			lines -= 1
		else:
			line = next
	_text(x, y, width, line, 16, color)


func _panel(x: int, width: int) -> void:
	draw_style_box(UI.box(UI.PANEL, 12, UI.EDGE), Rect2(x, 156, width, 556))


func _rule(x: int, y: int, width: int) -> void:
	draw_line(Vector2(x, y), Vector2(x + width, y), UI.EDGE)


func _draw() -> void:
	if _view.is_empty():
		return
	draw_rect(Rect2(0, 72, 1280, 728), UI.DARK)
	_text(24, 112, 642, "Research history" if _history else "Cairn research lab", 29)
	var tag := "Choose a vessel in Program to record its measurements."
	var station: Dictionary = _view.station
	if station:
		tag = "%s   /   %s   •   %s   •   T+ %s" % [station.tag.capitalize(),
			station.body.capitalize(), UI.distance(station.altitude_m), UI.clock(_world.clock_s)]
	_text(25, 138, 632, tag, 16, UI.SUB)
	if _history:
		_draw_history()
	else:
		_draw_instruments()
		_draw_shelf()
		_draw_projects()
	_draw_footer()


func _draw_instruments() -> void:
	_panel(24, 386)
	var station: Dictionary = _view.station
	var status := "No ship" if not station else ("Linked" if station.link else "No link")
	_text(44, 192, 220, "Instruments", 21)
	_text(270, 191, 120, "●   " + status, 15, UI.SEA if station and station.link else UI.SUN, HORIZONTAL_ALIGNMENT_RIGHT)
	var spec := Instruments.specification(_sensor, _view.profile)
	var device: Dictionary = Instruments.SENSORS[_sensor]
	_text(85, 237, 264, device.title, 20, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(44, 267, 346, "%s   •   ± %s %s" % [device.method, str(spec.sigma), spec.unit], 15, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
	_text(85, 317, 264, _view.profile.capitalize() + " profile", 19, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(44, 348, 346, "%d samples   •   %d KiB" % [Instruments.PROFILES[_view.profile].samples,
		spec.size_bytes / 1024.0], 15, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
	_rule(44, 431, 346)
	var subtitle := "Received"
	if _view.model:
		subtitle = "Flight tested" if _view.projects.trial.published else "Forecast"
	_text(44, 461, 225, "Wind at Cairn", 18)
	_text(246, 461, 144, subtitle, 14, UI.SEA, HORIZONTAL_ALIGNMENT_RIGHT)
	Plot.render(self, _view, _world.clock_s)
	var forecast: bool = not _view.model.is_empty()
	_text(44, 605, 120, "Now" if forecast else "−12 min", 13, UI.SUB)
	var scale := maxf(6.0, _view.model.amplitude_mps * 1.15) if forecast else 6.0
	_text(132, 605, 170, "± %.1f m/s" % scale, 13, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
	_text(269, 605, 121, "+12 min" if forecast else "Now", 13, UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)
	if forecast:
		_text(44, 631, 346, "Next lull in %.1f s   ± %.2f s" % [_view.lull.wait_s, _view.lull.uncertainty_s],
			16, UI.SUN, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_text(44, 631, 346, "Publish the wind clock for a forecast.", 15, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_shelf() -> void:
	_panel(422, 412)
	var ids: Array = _view.shelf.keys()
	_text(442, 192, 180, "Collection", 21)
	_text(602, 191, 112, "%d / %d" % [ids.find(_selected) + 1, ids.size()], 15, UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)
	if not ids:
		# A schematic of a signal crossing a planetary limb.
		var center := Vector2(628, 368)
		for i in 3:
			draw_arc(center, 43 + i * 18, -2.35, -0.79, 45, UI.EDGE if i else UI.SEA, 2.5, true)
		draw_circle(center, 24.0, Color(UI.SEA, 0.09), true, -1.0, true)
		draw_circle(center, 7.0, UI.SEA, true, -1.0, true)
		draw_arc(Vector2(628, 604), 184, -2.18, -0.96, 60, UI.EDGE, 2.0, true)
		_text(442, 472, 372, "Awaiting first signal", 22, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		_text(442, 508, 372, "Take a reading and advance time.", 16, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
		_text(442, 533, 372, "Curate it after the downlink completes.", 16, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
		_text(442, 590, 372, "Cores arrive by ship after landing.", 15, UI.SUN, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var row: Dictionary = _view.shelf[_selected]
	var source: Dictionary = row.source
	_rule(442, 463, 372)
	_text(442, 492, 371, _selected, 15, UI.SEA)
	_text(442, 526, 371, source.title, 21)
	var label := "%s   •   %s" % [_value(source), source.tag.capitalize()]
	if source.sigma > 0.0:
		label = "%s   ± %s %s" % [_value(source), str(source.sigma), source.unit]
	_text(442, 552, 371, label, 17)
	if source.type == "core":
		_text(442, 579, 371, "Brine Cut   •   Skein", 15, UI.SUB)
		_text(442, 604, 371, "Physical return   /   " + row.status, 15, UI.SEA if row.curated else UI.SUN)
		return
	var via: String = source.details.get("method", "Radio") if source.details.get("method") is String else "Radio"
	_text(442, 579, 371, "%s   •   %s" % [via, UI.clock(source.epoch_s)], 15, UI.SUB)
	if row.available:
		var path := "  →  ".join(source.path)
		_text(442, 604, 371, path, 15, UI.SEA)
		_text(442, 628, 371, "Received   T+ %s" % UI.clock(source.received_s), 14, UI.SUB)
	else:
		_text(442, 604, 371, row.status + "   •   Check Relay for the signal path.", 15, UI.SUN)


func _draw_projects() -> void:
	_panel(846, 410)
	_text(866, 192, 219, "Research questions", 21)
	_text(1085, 191, 151, "%d published" % _view.published, 15, UI.SEA, HORIZONTAL_ALIGNMENT_RIGHT)
	var paper: Dictionary = _view.projects[_project]
	_rule(866, 510, 370)
	_paragraph(866, 539, 369, paper.impact, 2, UI.TEXT)
	if paper.ready:
		_paragraph(866, 591, 369, paper.claim, 3, UI.SEA if paper.published else UI.SUN)
	else:
		_paragraph(866, 591, 369, paper.reason, 3, UI.SUB)


func _draw_history() -> void:
	_panel(24, 768)
	_panel(804, 452)
	_text(44, 192, 456, "Lab journal", 21)
	_text(512, 191, 260, "Newest first   •   Mission time", 15, UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(824, 192, 412, "Source record", 21)
	if not _serial:
		_text(44, 404, 728, "Measurements and publications appear here.", 18, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
		return
	_text(93, 675, 631, "Event %d of %d" % [_serial, _view.journal.size()], 16, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
	var event: Dictionary = _view.journal[_serial - 1]
	var proof: Dictionary = event.proof
	_text(824, 241, 411, _title(event), 22)
	_text(824, 270, 411, "%s   •   T+ %s" % [event.kind.capitalize(), UI.clock(event.epoch_s)], 16, UI.SEA)
	_rule(824, 293, 412)
	match event.kind:
		"profile":
			var samples: int = Instruments.PROFILES[event.id].samples
			_paragraph(824, 333, 411, "Future readings use %d samples and transmit %d KiB each." % [
				samples, samples * 16.0 / 1024.0], 3, UI.TEXT)
		"record":
			_text(824, 333, 411, "%s   •   %s profile" % [proof.details.method,
				proof.details.profile.capitalize()], 17)
			_text(824, 371, 411, "%s ± %s %s" % [str(proof.details.value), str(proof.details.sigma),
				proof.details.unit], 18, UI.SUN)
			_text(824, 407, 411, "%s   •   %s" % [proof.body.capitalize(), UI.distance(proof.altitude_m)], 16, UI.SUB)
		"curate":
			_text(824, 333, 411, "%s   •   %s" % [_value(proof), proof.body.capitalize()], 17)
			if proof.type == "radio":
				_text(824, 371, 411, "Received at T+ " + UI.clock(proof.received_s), 16, UI.SUB)
				_text(824, 402, 411, "  →  ".join(proof.path), 16, UI.SEA)
			else:
				_text(824, 371, 411, "Returned from Brine Cut", 16, UI.SUB)
				_text(824, 402, 411, "Touchdown at %.2f m/s" % proof.recovery.impact_mps, 16, UI.SEA)
		"publish":
			_paragraph(824, 333, 411, Papers.TOPICS[event.id].impact, 3, UI.SUB)
			_paragraph(824, 417, 411, proof.claim, 3, UI.TEXT)
	var refs := _references()
	if refs:
		_rule(824, 491, 412)
		_text(824, 525, 411, "Source %d of %d" % [_citation + 1, refs.size()], 16, UI.SUB)
		_text(864, 568, 330, refs[_citation], 17, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		var item: Dictionary = _view.shelf[refs[_citation]].source
		_text(824, 619, 411, "%s   •   %s" % [item.tag.capitalize(), _value(item)], 16, UI.SEA, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_footer() -> void:
	draw_style_box(UI.box(Color("102539"), 9, UI.EDGE), Rect2(24, 728, 1232, 50))
	var hint := "Profile changes trade measurement precision against downlink time."
	if _view.model:
		hint = "The wind forecast is advisory. Its synthetic wind does not steer your ship."
	elif _view.waiting:
		hint = "Radio measurements need time to reach Cairn. Physical specimens travel with the ship."
	_text(44, 759, 813, _notice if _notice else hint, 15, (UI.RED if _error else UI.SEA) if _notice else UI.SUB)
	_text(875, 759, 360, "%d pending   •   %d ready   •   %d curated" % [_view.waiting, _view.fresh,
		_view.curated], 15, UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)
