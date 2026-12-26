extends Button
## Live, non-interactive workshop miniature. A highlighted hall is a preview
## only. The main controller commits the bay switch when the button is used.
const Caption = preload("res://client/controls/caption.gd")
const UI = preload("res://client/program/palette.gd")
const Studio = preload("res://client/studios/view.gd")
const Plan = preload("res://core/drafting/plan.gd")

var model := Studio.new()
var _seed := {}
var _badge: Label
var _title: Label
var _design: Label


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UI.paint(self, Color("132c40"))
	model.position = Vector2(3, 3)
	model.size = Vector2(size.x - 6, 148)
	model.name = "Preview"
	add_child(model)
	model.mouse_filter = MOUSE_FILTER_IGNORE
	model.focus_mode = FOCUS_NONE
	model.guides.hide()
	_title = UI.text(self, Rect2(18, 156, size.x - 105, 29), "", 19)
	_design = UI.text(self, Rect2(19, 185, size.x - 73, 26), "", 15, UI.SUB)
	_badge = UI.text(self, Rect2(size.x - 124, 160, 76, 24), "AT BENCH", 12, UI.SEA, true)
	UI.text(self, Rect2(size.x - 37, 157, 30, 47), "→", 22, UI.SEA)


func show_design(name_tag: String, data: Dictionary, active: bool) -> void:
	_title.text = name_tag
	_badge.visible = active
	if _seed != data or (_seed.is_empty() and not model.room):
		var plan := Plan.new()
		# An editable snapshot stores connector records. Resolve their transforms
		# on a separate plan so drawing a hall never moves the player's bench.
		var loaded := not data.is_empty() and plan.restore(data)
		model.visible = loaded and plan.selected != 0
		if model.visible:
			model.present(plan.resolved(), 0)
		_seed = data.duplicate(true)
	var total: int = data.get("parts", []).size()
	var count := "1 part" if total == 1 else "%d parts" % total
	_design.text = "%s    ·    %s" % [Caption.single_line(data.get("name", "Empty bay")), count]
	accessibility_name = name_tag + ", " + _design.text + (", at bench" if active else "")
	tooltip_text = accessibility_name
	accessibility_description = "Return to this design." if active else "Switch bays and keep the current design in the library."
	queue_redraw()


func _draw() -> void:
	if model and not model.visible:
		var font := get_theme_default_font()
		var at := Vector2(size.x / 2.0, 60)
		for i in range(-4, 5):
			draw_line(at + Vector2(-86, 10 * i), at + Vector2(86, 10 * i), UI.EDGE)
		for i in range(-8, 9):
			draw_line(at + Vector2(i * 10, -44), at + Vector2(i * 10, 44), UI.EDGE)
		draw_circle(at, 24, Color("153b41"), true, -1.0, true)
		draw_line(at - Vector2(10, 0), at + Vector2(10, 0), UI.SEA, 2.0)
		draw_line(at - Vector2(0, 10), at + Vector2(0, 10), UI.SEA, 2.0)
		draw_string(font, Vector2(0, 134), "Start assembling", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, UI.TEXT)
