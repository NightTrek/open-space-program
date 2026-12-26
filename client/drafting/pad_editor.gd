extends Control
## A disposable draft. Only the Apply button can submit a request. The
## workshop supplies the next authoritative point after it handles one.
const Fields = preload("res://client/controls/inputs.gd")
const Sites = preload("res://client/drafting/sites.gd")
const UI = preload("res://client/program/palette.gd")
const Angles = preload("res://client/drafting/pad_angles.gd")
const Plot = preload("res://client/drafting/pad_plot.gd")
signal applied(pad: Dictionary)
signal cancelled
var _map := Plot.new()
var _dial := Plot.new(true)
var _fields: Array[LineEdit] = []
var _close: Button
var _original := {}
var _craft_hint := ""


func _ready() -> void:
	add_child(_map)
	add_child(_dial)
	_map.location_chosen.connect(_locate)
	_dial.bearing_chosen.connect(_turn)
	var titles := ["Latitude  (°)", "East longitude  (°)", "True bearing  (°)"]
	var hints := ["South is negative", "West is negative", "0° north, 90° east"]
	for i in 3:
		var x := i * 180
		UI.text(self, Rect2(x + 2, 240, 166, 25), titles[i], 15)
		var field := Fields.field(self, Angles.NAMES[i], Rect2(x, 270, 169, 41), "", "", 17)
		field.keep_editing_on_text_submit = true
		field.accessibility_name = titles[i] + ". " + hints[i]
		field.text_changed.connect(_refresh)
		field.text_submitted.connect(_advance.bind(i))
		_fields.append(field)
		UI.text(self, Rect2(x + 2, 314, 166, 25), hints[i], 13, UI.SUB)
	UI.panel(self, Rect2(0, 352, 529, 93), Color("102b3c"))
	UI.text(self, Rect2(15, 360, 498, 31), "", 18, UI.SEA).name = "Preview"
	var tip := UI.text(self, Rect2(15, 390, 498, 46), "", 14, UI.SUB)
	tip.name = "Feedback"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var home := UI.button(self, "Reference", Rect2(0, 466, 155, 43), "Reference pad", _reference)
	home.tooltip_text = "Preview 0° latitude, 0° longitude and 90° true bearing. Apply to confirm."
	UI.button(self, "Cancel", Rect2(232, 466, 118, 43), "Cancel", cancelled.emit)
	UI.button(self, "Apply", Rect2(361, 466, 168, 43), "Apply point", _apply, true)


func present(pad: Dictionary, horizontal: bool, close: Button) -> void:
	_close = close
	_original = pad.duplicate()
	_craft_hint = "Bearing points the aircraft’s nose along the runway." if horizontal else \
		"Bearing turns the upright rocket around its long axis."
	for i in 3:
		_fields[i].text = Angles.degrees(rad_to_deg(pad[Angles.KEYS[i]]))
	_refresh()
	_fields[0].grab_focus()


func _read() -> Dictionary:
	return Angles.read([$Latitude.text, $Longitude.text, $Bearing.text], _original)


func _refresh(_text := "") -> void:
	var reading := _read()
	var draft: Dictionary = reading.get("pad", {})
	_map.present(draft)
	_dial.present(draft)
	$Apply.disabled = draft.is_empty()
	for i in 3:
		_fields[i].add_theme_color_override("font_color", UI.RED if reading.get("index") == i else UI.TEXT)
	if draft.is_empty():
		$Preview.text = "Check your coordinates"
		$Feedback.text = reading.issue
	elif absf(draft.lat_rad) == PI / 2.0:
		$Preview.text = Angles.summary(draft)
		$Feedback.text = "At either pole, longitude resolves to 0°. Bearing uses the zero meridian."
	else:
		$Preview.text = Angles.summary(draft)
		$Feedback.text = _craft_hint + " Longitude and bearing wrap after a full turn."
	$Preview.add_theme_color_override("font_color", UI.SUN if draft.is_empty() else UI.SEA)
	$Feedback.add_theme_color_override("font_color", UI.RED if draft.is_empty() else UI.SUB)
	var controls := [_close, $Latitude, $Longitude, $Bearing, $Reference, $Cancel]
	if not $Apply.disabled:
		controls.append($Apply)
	Sites.focus_order(controls)
	var actions := [$Reference, $Cancel, $Apply]
	for i in 3:
		var action: Button = actions[i]
		_fields[i].focus_neighbor_top = _fields[i].get_path_to(_close)
		_fields[i].focus_neighbor_bottom = _fields[i].get_path_to($Cancel if action.disabled else action)
		action.focus_neighbor_top = action.get_path_to(_fields[i])
		action.focus_neighbor_bottom = action.get_path_to(_close)


func _advance(_text: String, i: int) -> void:
	if i < 2:
		_fields[i + 1].grab_focus()
	elif $Apply.disabled:
		_fields[_read().index].grab_focus()
	else:
		$Apply.grab_focus()


func _reference() -> void:
	_original = {}
	$Latitude.text = "0"
	$Longitude.text = "0"
	$Bearing.text = "90"
	_refresh()


func _locate(lat: float, lon: float) -> void:
	$Latitude.text = Angles.degrees(lat)
	$Longitude.text = Angles.degrees(lon)
	_refresh()


func _turn(bearing: float) -> void:
	$Bearing.text = Angles.degrees(bearing)
	_refresh()


func _apply() -> void:
	if not is_visible_in_tree():
		return
	var result := _read()
	if result.has("pad"):
		applied.emit(result.pad)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		cancelled.emit()
