extends Button
## Each menu entry represents one independently simulated body. Selection
## affects the preview. Activating Resume or Bearing transfers control.
const Caption = preload("res://client/controls/caption.gd")
const UI := preload("res://client/program/palette.gd")
const Nav = preload("res://client/sandbox/navigation.gd")
var _flag: Label
var _marker: Color


func describe(row: Dictionary) -> void:
	custom_minimum_size = Vector2(0, 57)
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var scope: Dictionary = row.scope
	var title := Caption.single_line(row.name)
	var num := "%02d" % scope.flight_id
	var piece := "Stage %d" % scope.piece if scope.piece else "Primary"
	var world: String = Caption.single_line(scope.primary_key.get("body_id", "").capitalize())
	var height := UI.distance(row.altitude_m)
	UI.text(self, Rect2(19, 0, 69, 57), num, 17, Nav.MUTED)
	UI.text(self, Rect2(91, 2, 255, 26), title, 17, Nav.TEXT)
	UI.text(self, Rect2(91, 30, 255, 22), piece, 14, Nav.MUTED)
	UI.text(self, Rect2(364, 2, 153, 26), world, 16, Nav.TEXT)
	UI.text(self, Rect2(364, 30, 153, 22), height, 14, Nav.MUTED)
	UI.text(self, Rect2(540, 2, 180, 26), row.phase.capitalize(), 16, Nav.TEXT)
	UI.text(self, Rect2(540, 30, 180, 22), "T+ " + UI.clock(row.age_s), 14, Nav.MUTED)
	_flag = UI.text(self, Rect2(732, 13, 94, 31), "Selected", 14, Nav.LIME, true)
	accessibility_name = "Flight %d, %s, %s, %s, %s, %s" % [
		scope.flight_id, title, piece, world, height, row.phase]
	tooltip_text = accessibility_name
	if row.active:
		tooltip_text += " (current flight view)"
	mark(false)


func mark(chosen: bool) -> void:
	_flag.visible = chosen
	_marker = Nav.LIME if chosen else Color.TRANSPARENT
	Nav.style(self, Color("32422f") if chosen else Color.TRANSPARENT)
	accessibility_description = "Selected for preview." if chosen else "Preview this vehicle."
	queue_redraw()


func _draw() -> void:
	draw_line(Vector2(5, 9), Vector2(5, 48), _marker, 3.0, true)
