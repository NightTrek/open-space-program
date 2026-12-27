extends "res://client/drafting/part_row.gd"
## Reuse the catalogue's silhouettes. This button selects an entry only.
const Look = preload("res://client/drafting/assembly_style.gd")
var _title: Label
var _detail: Label
var _badge: Label


func _ready() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	Look.quiet(self)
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
	# A recycled row may have just displayed a very different ID.
	var font := _badge.get_theme_font("font")
	var points := _badge.get_theme_font_size("font_size")
	_badge.size.x = ceilf(font.get_string_size(row.badge, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x)
	_badge.position.x = size.x - 9 - _badge.size.x
	_title.size.x = _badge.position.x - _title.position.x - 6
	_title.add_theme_color_override("font_color", UI.LIME if active else UI.TEXT)
	_badge.add_theme_color_override("font_color", UI.LIME if active else UI.SUB)
	tooltip_text = "%s   %s\n%s" % [row.badge, row.name, row.detail]
	accessibility_name = tooltip_text.replace("\n", ", ")
	Look.mark(self, active, true)
	queue_redraw()


func _get_drag_data(_point: Vector2) -> Variant:
	return null


func _draw() -> void:
	if part:
		_profile(part.accent)
