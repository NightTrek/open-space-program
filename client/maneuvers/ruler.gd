extends Control
## Absolute vessel epochs, with relative separations printed in the chart.
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
var desk
var _pointer := -1.0
var _dragging := false
var _start := 0.0


func _ready() -> void:
	mouse_default_cursor_shape = CURSOR_HSIZE
	mouse_exited.connect(func():
		_pointer = -1.0
		queue_redraw())
	visibility_changed.connect(func(): _dragging = false)


func _at(x: float) -> float:
	var u := clampf((x-13.0)/(size.x-26.0),0.0,1.0)
	return desk.reading.now_s+u*desk.span_s


func _pixel(epoch: float) -> float:
	if desk.span_s==0.0:
		return 13.0
	return 13.0+(size.x-26.0)*(epoch-desk.reading.now_s)/desk.span_s


func _gui_input(event: InputEvent) -> void:
	if not desk.reading:
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			_start = event.position.x
			var chosen := ""
			var nearest := 10.0
			for node in desk.reading.nodes:
				var distance := absf(_pixel(node.epoch_s)-_start)
				if distance<nearest:
					nearest = distance
					chosen = node.id
			if chosen:
				desk.pick_node(chosen)
			else:
				desk.new_burn(_at(_start))
		accept_event()
	if event is InputEventMouseMotion:
		_pointer = event.position.x
		if _dragging and absf(event.position.x-_start)>2:
			desk.set_epoch(_at(event.position.x))
		queue_redraw()
		accept_event()


func _draw() -> void:
	if not desk.reading:
		return
	var a := Vector2(13,36)
	var b := Vector2(size.x-13,36)
	draw_line(a,b,UI.EDGE,4)
	for i in 41:
		var tick := a.lerp(b,i/40.0)
		var dy := Vector2.UP*(7 if i%10==0 else (4 if i%5==0 else 2))
		draw_line(tick-dy,tick+dy,UI.SUB,1.3,true)
		if i%10!=0:
			continue
		var text := "T+%.1f s"%_at(tick.x)
		var offset := 0 if i==0 else (110 if i==40 else 55)
		var align := HORIZONTAL_ALIGNMENT_CENTER
		if i==0:
			align = HORIZONTAL_ALIGNMENT_LEFT
		if i==40:
			align = HORIZONTAL_ALIGNMENT_RIGHT
		draw_string(ThemeDB.fallback_font,tick-Vector2(offset,18),text,align,110,13,UI.SUB)
	for row in desk.proposed():
		if row.epoch_s<desk.reading.now_s or row.epoch_s>desk.reading.now_s+desk.span_s:
			continue
		var p := Vector2(_pixel(row.epoch_s),36)
		var selected: bool = row.id==desk.selected_id or row.id=="draft"
		var color := UI.SUN if selected else UI.SEA
		draw_line(p-Vector2(0,11),p+Vector2(0,11),color,2.1,true)
		draw_circle(p,7,UI.DARK)
		draw_circle(p,5,color)
	if _pointer>=0.0:
		var end := Vector2(_pointer,47)
		draw_line(end-Vector2(0,23),end,UI.TEXT,1.4,true)
		var x := clampf(_pointer-56,0.0,size.x-112)
		draw_style_box(UI.box(UI.EDGE,3),Rect2(x,1,112,22))
		draw_string(ThemeDB.fallback_font,Vector2(x,17),"T+%.2f s"%_at(_pointer),
			HORIZONTAL_ALIGNMENT_CENTER,112,13,UI.TEXT)
