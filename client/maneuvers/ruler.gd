extends Control
## Absolute vessel epochs, with relative separations printed in the chart.
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
enum Tick { SAVED, CURRENT, RESTORE, OFFER }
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


func _in_span(epoch: float) -> bool:
	# Match the duration used to fit a proposal. Adding the start
	# back can round the endpoint just short of the last burn.
	if desk.solution:
		return epoch>=desk.reading.now_s and epoch-desk.reading.now_s<=desk.span_s
	return epoch>=desk.reading.now_s and epoch<=desk.reading.now_s+desk.span_s


func _tick(row: Dictionary, kind: Tick) -> Dictionary:
	return {"id":row.id,"epoch_s":row.epoch_s,"x":_pixel(row.epoch_s),"kind":kind}


func _ticks() -> Array:
	# Front to back. The closest tick wins, with the visible edit first
	# on ties. The schedule picker can still reach coincident saved burns.
	var ticks := []
	if desk.dirty and desk.selected_id and not desk.solution:
		for row in desk.reading.nodes:
			if row.id==desk.selected_id and row.epoch_s!=desk.editing.epoch_s and _in_span(row.epoch_s):
				ticks.append(_tick(row,Tick.RESTORE))
	for row in desk.proposed():
		if not _in_span(row.epoch_s):
			continue
		if desk.solution:
			ticks.append(_tick(row,Tick.OFFER))
		elif row.id==desk.selected_id or row.id=="draft":
			ticks.push_front(_tick(row,Tick.CURRENT))
		else:
			ticks.append(_tick(row,Tick.SAVED))
	return ticks


func _nearest(ticks: Array, x: float) -> Dictionary:
	var hit := {}
	var nearest := 10.0
	for tick in ticks:
		var distance := absf(tick.x-x)
		if distance<nearest:
			nearest = distance
			hit = tick
	return hit


func _gui_input(event: InputEvent) -> void:
	if not desk.reading:
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			_start = event.position.x
			var hit := _nearest(_ticks(),_start)
			if not hit:
				desk.new_burn(_at(_start))
			elif hit.kind==Tick.OFFER:
				_dragging = false
			elif hit.kind==Tick.CURRENT and desk.dirty:
				# Reloading from the queue here would erase the proposed burn.
				desk.ui.tab("Burn")
			else:
				desk.pick_node(hit.id)
		accept_event()
	if event is InputEventMouseMotion:
		_pointer = event.position.x
		if _dragging and not desk.solution and absf(event.position.x-_start)>2:
			desk.set_epoch(_at(event.position.x))
		queue_redraw()
		accept_event()


func _hover(hit: Dictionary) -> String:
	if not hit:
		return "T+%.2f s"%_at(_pointer)
	var label := "Scheduled"
	if hit.kind==Tick.RESTORE:
		label = "Restore saved burn"
	elif hit.kind==Tick.OFFER:
		label = "Transfer · View only"
	elif hit.kind==Tick.CURRENT and desk.dirty:
		label = "Edited burn" if desk.selected_id else "New burn"
	return "%s   ·   T+%.2f s"%[label,hit.epoch_s]


func _draw() -> void:
	if not desk.reading:
		return
	var ticks := _ticks()
	var font := ThemeDB.fallback_font
	var caption := ""
	var badge := Rect2()
	if _pointer>=0.0:
		caption = _hover(_nearest(ticks,_pointer))
		var width := clampf(font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+18,112,size.x)
		var x := clampf(_pointer-width/2,0.0,size.x-width)
		badge = Rect2(x,1,width,22)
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
		var anchor := 0.5
		var align := HORIZONTAL_ALIGNMENT_CENTER
		if i==0:
			anchor = 0.0
			align = HORIZONTAL_ALIGNMENT_LEFT
		if i==40:
			anchor = 1.0
			align = HORIZONTAL_ALIGNMENT_RIGHT
		if caption:
			# Only hide a label if the caption covers some of its text.
			var ink := minf(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x,110)
			var left := tick.x-anchor*ink
			if left<badge.end.x and left+ink>badge.position.x:
				continue
		draw_string(font,tick-Vector2(anchor*110,18),text,align,110,13,UI.SUB)
	if caption:
		var end := Vector2(_pointer,47)
		draw_line(end-Vector2(0,23),end,UI.TEXT,1.4,true)
		draw_style_box(UI.box(UI.EDGE,3),badge)
		draw_string(font,badge.position+Vector2(0,16),caption,HORIZONTAL_ALIGNMENT_CENTER,badge.size.x,13,UI.TEXT)
	ticks.reverse()
	for tick in ticks:
		var p := Vector2(tick.x,36)
		if tick.kind==Tick.RESTORE:
			var dx := Vector2(8,0)
			var dy := Vector2(0,9)
			draw_circle(p,8,UI.DARK)
			draw_polyline(PackedVector2Array([p-dy,p+dx,p+dy,p-dx,p-dy]),UI.SUN,2,true)
			continue
		var color := UI.SUN if tick.kind==Tick.CURRENT else UI.SEA
		draw_line(p-Vector2(0,11),p+Vector2(0,11),color,2.1,true)
		draw_circle(p,7,UI.DARK)
		draw_circle(p,5,color)
