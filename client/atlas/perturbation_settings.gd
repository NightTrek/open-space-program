extends Control
## Draft changes locally until the pilot requests a new comparison.
const Decimal = preload("res://client/controls/decimal.gd")
const UI = preload("res://client/program/palette.gd")
const Units = preload("res://client/atlas/perturbation_units.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Destinations = preload("res://core/astrodynamics/destinations.gd")
const KEYS := {"Samples": "samples", "Position": "position_tolerance_m",
	"Velocity": "velocity_tolerance_mps", "Bracket": "time_tolerance_s"}
signal confirmed(page: String, data: Dictionary)
signal cancelled
var page := ""
var focus_order := []
var _precision := {}
var _scientific := []
var _rows := VBoxContainer.new()


static func number(value: float) -> String:
	if value and (absf(value) < 1e-8 or absf(value) >= 1e10):
		return Units.scientific(value, 8)
	return String.num(value, 6 if absf(value) >= 1.0 else 10)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.size = size
	shade.color = Color("030c17d9")
	add_child(shade)
	UI.panel(self, Rect2(304, 121, 672, 482), UI.PANEL).mouse_filter = MOUSE_FILTER_STOP
	UI.text(self, Rect2(330, 138, 620, 40), "", 23).name = "Title"
	var hint := UI.text(self, Rect2(331, 181, 618, 57), "", 15, UI.SUB)
	hint.name = "Hint"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var list := ScrollContainer.new()
	list.name = "Sources"
	list.position = Vector2(329, 246)
	list.size = Vector2(622, 210)
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus = true
	add_child(list)
	_rows.name = "Rows"
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_child(_rows)
	_entry("Samples", "Uniform observations", 331, 248)
	_entry("Bracket", "Approach bracket   /   s", 652, 248)
	_entry("Position", "Local position tolerance   /   m", 331, 351)
	_entry("Velocity", "Local velocity tolerance   /   m/s", 652, 351)
	var note := UI.text(self, Rect2(331, 458, 617, 58), "", 14, UI.SUB)
	note.name = "Note"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.button(self, "Cancel", Rect2(330, 535, 158, 44), "Cancel", cancelled.emit)
	UI.button(self, "Apply", Rect2(729, 535, 220, 44), "Apply and compare", _apply, true)
	hide()


func _entry(id: String, title: String, x: int, y: int) -> void:
	_scientific.append(UI.text(self, Rect2(x, y, 296, 28), title, 15, UI.SUB))
	var field := Fields.field(self, id, Rect2(x, y+34, 296, 42), "")
	field.accessibility_name = title
	field.text_submitted.connect(func(_copy): _apply())
	_scientific.append(field)


func _open(tab: String) -> void:
	page = tab
	for row in _scientific:
		row.visible = page == "Accuracy"
	$Sources.visible = page == "Bodies"
	$Note.add_theme_color_override("font_color", UI.SUB)
	focus_order.append_array([$Cancel, $Apply])
	show()
	focus_order[0].grab_focus()


func bodies(menu: Destinations, primary: String, target: String, extras: Array) -> void:
	$Title.text = "Gravity sources"
	$Hint.text = "The primary at the coast start and the measured target are included. Add other bodies to compare their combined pull."
	$Note.text = "Only selected bodies contribute gravity and spherical surfaces. The Atlas forecast retains its original model."
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	focus_order.clear()
	for id in menu.ids():
		var box := CheckBox.new()
		box.name = "Body%d" % _rows.get_child_count()
		box.custom_minimum_size = Vector2(0, 42)
		box.set_meta("body_id", id)
		box.text = menu.label(id)
		if id == primary:
			box.text += "    /    Primary"
		if id == target:
			box.text += "    /    Target"
		box.disabled = id == primary or id == target
		box.button_pressed = box.disabled or id in extras
		box.clip_text = true
		box.tooltip_text = box.text + "   ·   " + id
		box.accessibility_name = box.text
		box.add_theme_font_size_override("font_size", 16)
		box.add_theme_color_override("font_color", UI.TEXT)
		box.add_theme_color_override("font_disabled_color", UI.SUB)
		box.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, 7, UI.SEA))
		_rows.add_child(box)
		if not box.disabled:
			focus_order.append(box)
	$Sources.scroll_vertical = 0
	_open("Bodies")


func accuracy(values: Dictionary) -> void:
	$Title.text = "Numerical controls"
	$Hint.text = "The solver adapts its own steps. The plot also includes endpoints, events and changes in the original forecast."
	$Note.text = "Local tolerances control individual steps. The two integration meshes estimate accumulated error. More samples use more memory."
	_precision = values.duplicate()
	for id in KEYS:
		var value = values[KEYS[id]]
		get_node(id).text = str(value) if id == "Samples" else number(value)
	focus_order = [$Samples, $Bracket, $Position, $Velocity]
	_open("Accuracy")


static func read_number(text: String, previous: float) -> float:
	if is_finite(previous) and number(previous) == text.strip_edges():
		return previous
	return Decimal.read(text)


func _apply() -> void:
	if page == "Bodies":
		var extras := []
		for box in _rows.get_children():
			if box.button_pressed and not box.disabled:
				extras.append(box.get_meta("body_id"))
		confirmed.emit(page, {"extras": extras})
		return
	var pending := {"samples": Decimal.nonnegative_integer($Samples.text.strip_edges())}
	for id in KEYS:
		if id != "Samples":
			pending[KEYS[id]] = read_number(get_node(id).text.strip_edges(), _precision[KEYS[id]])
		var value = pending[KEYS[id]]
		if not is_finite(value) or value < 0 or (id != "Samples" and value == 0):
			$Note.text = "Use a nonnegative whole sample count." if id == "Samples" else "Use finite, positive tolerances and approach timing."
			$Note.add_theme_color_override("font_color", UI.SUN)
			get_node(id).grab_focus()
			return
	confirmed.emit(page, pending)
