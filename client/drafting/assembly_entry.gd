extends "res://client/drafting/part_row.gd"
## Reuse the catalogue's silhouettes. This button selects an entry only.
var _title: Label
var _detail: Label
var _badge: Label


func _ready() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_title = UI.text(self, Rect2(55, 3, size.x-111, 23), "", 15)
	_title.name = "Title"
	_detail = UI.text(self, Rect2(55, 25, size.x-63, 21), "", 13, UI.SUB)
	_detail.name = "Detail"
	_badge = UI.text(self, Rect2(size.x-54, 4, 45, 22), "", 13, UI.SUB, true)
	_badge.name = "Badge"


func present(row: Dictionary, active: bool) -> void:
	part = Catalog.get_part(row.part_id) if row.part_id else {}
	chosen = active
	_title.text = row.name.replace("\n", " ").replace("\r", " ")
	_detail.text = row.detail
	_badge.text = row.badge
	_title.add_theme_color_override("font_color", UI.SEA if active else UI.TEXT)
	_badge.add_theme_color_override("font_color", UI.SEA if active else UI.SUB)
	tooltip_text = "%s   %s\n%s" % [row.badge, row.name, row.detail]
	accessibility_name = tooltip_text.replace("\n", ", ")
	UI.paint(self, Color("194343") if active else Color("142c40"))
	queue_redraw()


func _get_drag_data(_point: Vector2) -> Variant:
	return null


func _draw() -> void:
	if part:
		draw_style_box(UI.box(Color("081927"), 6), Rect2(7, 5, 40, 40))
		if chosen:
			draw_rect(Rect2(1, 8, 3, 34), UI.SEA)
		_profile(part.accent)
