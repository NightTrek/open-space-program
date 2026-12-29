extends Control
## Burn handles, time tags, identity markers and occlusion on the planning globe.
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
const F = preload("res://core/rigid/frame.gd")
const PEER := Color("cb9aff")
const PALE := Color("9abfdb")
const ACTIVE := "Active vessel"
const COMPANION := "Companion now"
const CARD_PX := 13
const MIN_TEXT := 134.0
const DOT_RADIUS := 5.0
const CLEARANCE := 3.0
const SHADOW := Color("020812cb")
var plot
var _taken := []
var _dots: Array[Vector2] = []


func _label(at: Vector2, value: String, px: int, tint: Color, width := -1.0, right := false) -> void:
	var align := HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(ThemeDB.fallback_font,at,value,align,width,px,tint)


func _route(rows: Array, hue: Color, main := false) -> void:
	var last := Vector2.ZERO
	var passed := 0.0
	for i in rows.size():
		var p: Vector2 = plot.future[i] if main else plot.project(rows[i].position_m)
		if i>0:
			var hidden: bool = plot.behind(rows[i].position_m)
			var color := Color(hue,0.54) if hidden else hue
			var stroke := 2.45 if main else 1.65
			var gap := (hidden and i%2==0) or (not main and i%3==0)
			if not gap:
				draw_line(last,p,SHADOW,stroke+2.6,true)
				draw_line(last,p,color,stroke,true)
			if main:
				passed += p.distance_to(last)
				if passed>144.0 and last!=p:
					passed = 0.0
					var unit := (p-last).normalized()
					var wing := unit.orthogonal()*4.1
					draw_polyline([p-9*unit+wing,p,p-9*unit-wing],color,2.4,true)
		last = p


func _occupied(rect: Rect2) -> bool:
	var padded := rect.grow(CLEARANCE)
	if _taken.any(func(box): return box.intersects(padded)):
		return true
	# A label can clear a round marker at a corner even when their boxes overlap.
	var radius := DOT_RADIUS + CLEARANCE
	for point in _dots:
		if point.distance_squared_to(point.clamp(rect.position, rect.end)) < radius * radius:
			return true
	return false


func _slot(p: Vector2, dims: Vector2, gap: float) -> Rect2:
	var preferred := 1.0 if p.x>=plot.center.x else -1.0
	var bounds := Rect2(Vector2(9,43),size-Vector2(18,76))
	for offset: float in [0,-54,54,-108,108]:
		for side: float in [preferred,-preferred]:
			var corner := p+Vector2(gap if side>0.0 else -gap-dims.x,offset-22.0)
			var rect := Rect2(corner,dims)
			if bounds.encloses(rect) and not _occupied(rect):
				return rect
	return Rect2()


func _card(p: Vector2, title: String, detail: String, hue: Color) -> void:
	if not Rect2(Vector2.ZERO,size).has_point(p):
		return
	# User-named vessels keep their compact cards. Reserve the full time
	# and distance before checking an event against the other markers.
	var width := MIN_TEXT
	if detail != ACTIVE and detail != COMPANION:
		for text in [title, detail]:
			var advance := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, CARD_PX).x
			width = maxf(width, ceilf(advance))
	var dims := Vector2(width + 17, 44)
	var rect := _slot(p,dims,29.0)
	if not rect.has_area() and width > MIN_TEXT:
		# Panning can leave room for the text but not the usual connector.
		# Keep the node's 11 px radius and the same clearance on the retry.
		rect = _slot(p,dims,11.0 + CLEARANCE)
	if not rect.has_area():
		return
	_taken.append(rect)
	var corner := rect.position
	var side := 1.0 if corner.x > p.x else -1.0
	var tip := rect.get_center()-Vector2(dims.x*0.5*side,0)
	draw_line(p,tip,Color(hue,0.67),1.2,true)
	draw_style_box(UI.box(Color("081725eb"),6,UI.EDGE),rect)
	draw_line(corner+Vector2(2,7),corner+Vector2(2,37),hue,2.3,true)
	_label(corner+Vector2(10,17),title,CARD_PX,hue,width)
	_label(corner+Vector2(10,35),detail,CARD_PX,UI.TEXT,width)


func _events() -> void:
	# Each card must leave room for events that have not been painted yet.
	var events: Array = plot.result.get("events", [])
	_dots.clear()
	for event in events:
		_dots.append(plot.project(event.position_m))
	if plot.probe:
		var s: Dictionary = plot.probe
		_card(s.at,"T+%.2f s"%s.epoch_s,Titles.distance(s.altitude_m),UI.SUN)
	var captions := {}
	for i in events.size():
		var row: Dictionary = events[i]
		var hue: Color = Titles.COLORS.get(row.kind,UI.SEA)
		var p := _dots[i]
		draw_circle(p,DOT_RADIUS,UI.DARK)
		draw_circle(p,3.55,hue)
		var altitude: float = row.get("altitude_m", F.norm(row.position_m) - plot.coast.radius_m)
		var name: String = row.kind.split("/")[0].strip_edges().replace("Maneuver complete","Cutoff")
		var primary: String = row.get("primary", "")
		var local := (primary.capitalize() + "  " if primary and primary != row.get("frame") else "")
		var title := name+"   "+Titles.delay(row.time_s)
		var detail := local + Titles.distance(altitude)
		# Adjacent legs may report the same endpoint. Match the burn
		# boundary precision in core/maneuvers/estimate.gd (predict).
		var key := [row.kind, row.get("frame"), primary, p.floor(), title, detail]
		if captions.has(key) and absf(row.time_s - captions[key]) <= 1e-8:
			continue
		var before := _taken.size()
		_card(p,title,detail,hue)
		if _taken.size() > before:
			captions[key] = row.time_s
	var meet: Dictionary = plot.result.get("closest",{})
	if meet:
		var a: Vector2 = plot.project(meet.position_m)
		var b: Vector2 = plot.project(meet.target_m)
		draw_dashed_line(a,b,Color(PEER,0.66),1.2,5.0,true,true)
		draw_arc(a,6.0,0,TAU,22,PEER,1.3,true)
		draw_arc(b,6.0,0,TAU,22,PEER,1.3,true)
		_card(b,"Near  "+Titles.delay(meet.time_s),Titles.distance(meet.distance_m),PEER)


func _nodes() -> void:
	var rows: Array = plot.result.get("nodes",[])
	for i in rows.size():
		var row: Dictionary = rows[i]
		var point: Vector2 = plot.project(row.position_m)
		var tint := UI.SUN if row==plot.marker else UI.TEXT
		var diamond := PackedVector2Array([point+Vector2.UP*10,point+Vector2.RIGHT*10,
			point+Vector2.DOWN*10,point+Vector2.LEFT*10,point+Vector2.UP*10])
		draw_colored_polygon(diamond.slice(0,4),UI.DARK)
		draw_polyline(diamond,tint,2.0,true)
		if row==plot.marker:
			draw_circle(point,4,UI.SUN)
		else:
			_label(point+Vector2(-12,5),str(i+1),12,tint,16,true)
	if plot.marker:
		var center: Vector2 = plot.project(plot.marker.position_m)
		for knob in plot.handles:
			var tint: Color = plot.TINT[knob.axis]
			var delta: Vector2 = (knob.at-center).normalized()
			draw_line(center+delta*10,knob.at,SHADOW,4.0,true)
			draw_line(center+delta*10,knob.at,tint,1.7,true)
			var end: Vector2 = knob.at-delta*18.0
			var wing: Vector2 = delta.orthogonal()*3.5
			draw_polyline([end-delta*7+wing,end,end-delta*7-wing],tint,1.9,true)
		for knob in plot.handles:
			var tint: Color = plot.TINT[knob.axis]
			draw_circle(knob.at,15,UI.DARK)
			draw_arc(knob.at,13.2,0,TAU,32,tint,1.9,true)
			_label(knob.at-Vector2(9,-4.3),knob.tag,12,tint)


func _ships() -> void:
	if plot.peer_pos:
		var location: Vector2 = plot.project(plot.peer_pos)
		draw_circle(location,8.0,UI.DARK)
		draw_arc(location,7.0,0,TAU,32,PEER,2.2,true)
		draw_circle(location,3.3,PEER)
		_card(location,plot.desk.target.state.name,COMPANION,PEER)
	if plot.present_pos:
		var here: Vector2 = plot.project(plot.present_pos)
		var forward: Vector2 = plot.project_axis(plot.desk.ship.state.velocity_mps).normalized()
		if forward.is_zero_approx():
			forward = Vector2.UP
		var wing := forward.orthogonal()*6.5
		draw_circle(here,14.0,Color("65efc746"))
		var arrow := PackedVector2Array([here+forward*11,here-forward*8+wing,
			here-forward*4,here-forward*8-wing])
		draw_colored_polygon(arrow,UI.TEXT)
		arrow.append(arrow[0])
		draw_polyline(arrow,UI.DARK,1.4,true)
		_card(here,plot.desk.ship.state.name,ACTIVE,UI.TEXT)


func _key(at: Vector2, tint: Color, label: String, dashed := false) -> void:
	var p := at-Vector2(0,4)
	if dashed:
		draw_dashed_line(p,p+Vector2(22,0),tint,1.8,4.0,true,true)
	else:
		draw_line(p,p+Vector2(22,0),tint,2.3,true)
	_label(at+Vector2(29,0),label,13,UI.SUB)


func _draw() -> void:
	if not plot or not plot.coast.initial or plot.present_pos.is_empty():
		return
	_taken.clear()
	for p in [plot.present_pos,plot.peer_pos]:
		if p:
			_taken.append(Rect2(plot.project(p)-Vector2(16,16),Vector2(32,32)))
	for knob in plot.handles:
		_taken.append(Rect2(knob.at-Vector2(16,16),Vector2(32,32)))
	for row in plot.result.get("nodes",[]):
		_taken.append(Rect2(plot.project(row.position_m)-Vector2(11,11),Vector2(22,22)))
	_route(plot.base,PALE)
	_route(plot.result.get("companion",[]),PEER)
	_route(plot.result.get("points",[]),UI.SEA,true)
	_events()
	_ships()
	_nodes()
	if plot.probe:
		draw_arc(plot.probe.at,8,0,TAU,24,UI.SUN,2.3,true)
		draw_circle(plot.probe.at,3,UI.SUN)
	var dim := Color("07131fc7")
	draw_rect(Rect2(0,0,size.x,36),dim)
	draw_rect(Rect2(0,size.y-32,size.x,32),dim)
	_label(Vector2(16,23),plot.tag,14,UI.TEXT,424)
	_key(Vector2(463,23),PALE,"Coast",true)
	_key(Vector2(571,23),UI.SEA,"Forecast")
	if plot.peer_pos:
		_key(Vector2(699,23),PEER,"Companion",true)
	_label(Vector2(16,size.y-11),"Pick path to add    ·    Drag to orbit    ·    Right-drag to pan    ·    Wheel to zoom",13,UI.SUB)
	_label(Vector2(size.x-276,size.y-11),plot.primary_name+"    /    "+plot.camera_name()+" view",13,UI.TEXT,260,true)
	draw_rect(Rect2(Vector2.ZERO,size),UI.EDGE,false,1)
