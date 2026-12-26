extends Button
## Live, non-interactive workshop miniature. A highlighted hall is a preview
## only. The main controller commits the bay switch when the button is used.
const Caption = preload("res://client/controls/caption.gd")
const UI = preload("res://client/program/palette.gd")
const Nav = preload("res://client/sandbox/navigation.gd")
const Studio = preload("res://client/studios/view.gd")
const Plan = preload("res://core/drafting/plan.gd")

var model := Studio.new()
var _seed := {}
var _badge: Label
var _title: Label
var _design: Label
var _parts: Label
var _arrow: Label


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Nav.style(self, Nav.STEEL)
	model.position = Vector2(4, 4)
	model.size = Vector2(size.x - 8, size.y - 78)
	model.name = "Preview"
	add_child(model)
	model.mouse_filter = MOUSE_FILTER_IGNORE
	model.focus_mode = FOCUS_NONE
	model.guides.hide()
	model.set_anchors_preset(PRESET_FULL_RECT)
	_title = UI.text(self, Rect2(18, size.y - 69, size.x - 172, 30), "", 19, Nav.TEXT)
	_design = UI.text(self, Rect2(18, size.y - 37, size.x - 160, 26), "", 15, Nav.MUTED)
	_design.name = "Design"
	_parts = UI.text(self, Rect2(size.x - 136, size.y - 37, 118, 26), "", 15, Nav.MUTED, true)
	_parts.name = "Parts"
	_badge = UI.text(self, Rect2(size.x - 142, size.y - 69, 92, 30), "At bench", 14, Nav.LIME, true)
	_arrow = UI.text(self, Rect2(size.x - 42, size.y - 69, 24, 30), "→", 19, Nav.TEXT, true)
	for label in [_title, _design, _parts, _badge, _arrow]:
		label.set_anchors_preset(PRESET_BOTTOM_LEFT)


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
	_design.text = Caption.single_line(data.get("name", "Empty bay"))
	_parts.text = count
	accessibility_name = name_tag + ", " + _design.text + ", " + count + (", at bench" if active else "")
	tooltip_text = accessibility_name
	accessibility_description = "Return to this design." if active else "Switch bays and keep the current design in the library."
	queue_redraw()


func _draw() -> void:
	if model and not model.visible:
		var at := model.get_rect().get_center()
		for i in range(-4, 5):
			draw_line(at + Vector2(-86, 10 * i), at + Vector2(86, 10 * i), Nav.RULE)
		for i in range(-8, 9):
			draw_line(at + Vector2(i * 10, -44), at + Vector2(i * 10, 44), Nav.RULE)
		draw_circle(at, 24, Nav.BAR, true, -1.0, true)
		draw_line(at - Vector2(10, 0), at + Vector2(10, 0), Nav.LIME, 2.0)
		draw_line(at - Vector2(0, 10), at + Vector2(0, 10), Nav.LIME, 2.0)
