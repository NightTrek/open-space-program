extends Button
## Each menu entry represents one independently simulated body. Selection
## affects the preview. Activating Resume or Bearing transfers control.
const Caption = preload("res://client/controls/caption.gd")
const UI := preload("res://client/program/palette.gd")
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
	UI.text(self, Rect2(19, 0, 69, 57), num, 18, UI.SEA)
	UI.text(self, Rect2(91, 4, 226, 27), title, 17)
	UI.text(self, Rect2(91, 28, 220, 22), piece, 13, UI.SUB)
	UI.text(self, Rect2(330, 4, 147, 27), world, 16)
	UI.text(self, Rect2(330, 28, 153, 22), height, 13, UI.SUB)
	UI.text(self, Rect2(494, 4, 182, 27), row.phase.capitalize(), 16)
	UI.text(self, Rect2(494, 28, 180, 22), "T+ " + UI.clock(row.age_s), 13, UI.SUB)
	_flag = UI.text(self, Rect2(685, 13, 84, 31), "Selected", 13, UI.SEA, true)
	accessibility_name = "Flight %d, %s, %s, %s, %s, %s" % [
		scope.flight_id, title, piece, world, height, row.phase]
	tooltip_text = accessibility_name
	if row.active:
		tooltip_text += " (current flight view)"
	mark(false)


func mark(chosen: bool) -> void:
	_flag.visible = chosen
	_marker = UI.SEA if chosen else UI.EDGE
	UI.paint(self, Color("144045") if chosen else Color("102538"))
	accessibility_description = "Selected for preview." if chosen else "Preview this vehicle."
	queue_redraw()


func _draw() -> void:
	draw_line(Vector2(5, 9), Vector2(5, 48), _marker, 3.0, true)
