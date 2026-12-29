extends Control
## One clipped chart layer. The host supplies projected double-precision
## samples, including the hidden half of trajectories behind the globe.
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
const PALE := Color("bdcfe6")
const SIBLING := Color("b593e8")
const LABEL_SIZE := Vector2(136,41)
const CAPTION_SIZE := 12
const EVENT_RADIUS := 5.5
const PROBE_CORE := 8.0
const GUTTERS := 17.0 # 9 px before the text, 8 px after it.
# Keep the existing side gutters and leave room for the distance scale.
const LABEL_AREA := Rect2(285,113,710,302)
const MARKER_PAD := 12.0 # Pin radius plus two pixels.
const LABEL_GAP := 6.0
var chart
# Only the expanded sandbox provides its own selectable event captions.
var compact_events := false:
	set(value):
		if value != compact_events:
			compact_events = value
			queue_redraw()


func _draw() -> void:
	if not chart or not chart.coast:
		return
	draw_set_transform(-position)
	var clip: Rect2 = chart.PLOT
	var trace: Dictionary = chart.traces[0]
	var here: Vector2 = chart.project(chart.coast.initial)
	var launch := _launch_position()
	for i in range(chart.traces.size()-1,-1,-1):
		_route(chart.traces[i],i,launch)
	if launch.is_finite():
		_launch_mark(launch,here)
	for i in range(1,chart.traces.size()):
		var p: Vector2 = chart.project(chart.traces[i].coast.initial)
		if clip.grow(-8.0).has_point(p):
			_diamond(p,SIBLING,5.7)
	if not compact_events:
		_marks()
	if compact_events:
		_probe(clip,here)
	if clip.grow(-8.0).has_point(here):
		var direction := Vector2.UP
		if trace.screen.size()>1:
			var next: Vector2 = trace.screen[1]
			if chart.pass_index!=0.0:
				next = chart.project(chart.coast.at(trace.points[1].time_s-trace.points[0].time_s))
			var delta: Vector2 = next-here
			if chart.seam(here,next):
				delta.x += signf(here.x-next.x)*TAU*chart._scale*chart.zoom
			if not delta.is_zero_approx():
				direction = delta.normalized()
		if compact_events:
			draw_circle(here,12.5,Color("07131fdb"))
			draw_arc(here,12.5,0,TAU,48,UI.SEA,1.1,true)
		else:
			draw_circle(here,13,Color("65f6cd33"))
		_arrow(here,direction,UI.TEXT,8.3)
	if not compact_events:
		_probe(clip,here)
	_scale_bar()


func _launch_position() -> Vector2:
	if chart.tracking and chart.launch:
		var at: Vector2 = chart.project(chart.launch)
		if chart.PLOT.grow(-8.0).has_point(at):
			return at
	return Vector2.INF


func _launch_mark(at: Vector2, here: Vector2) -> void:
	if at.distance_to(here) >= 13.0:
		var box := Rect2(at-Vector2(4,4),Vector2(8,8))
		draw_rect(box,UI.DARK,false,3.6,true)
		draw_rect(box,UI.SUN,false,1.8,true)
		return
	# At the pad the ship covers the square. Show its corners around
	# the arrow while keeping the launch centred on the same point.
	for x in [-1,1]:
		for y in [-1,1]:
			var corner := at+Vector2(x,y)*12.0
			var edges := PackedVector2Array([corner-Vector2(4*x,0),corner,corner-Vector2(0,4*y)])
			draw_polyline(edges,UI.SUN,1.8,true)


func _probe(clip: Rect2, here: Vector2) -> void:
	if not chart.probe.is_empty():
		var marker: Vector2 = chart.project(chart.probe)
		if clip.grow(-6.0).has_point(marker):
			# A vertical trajectory may collapse onto the ship on Ground
			# track. Keep the arrow visible inside the selection.
			if compact_events and marker.distance_to(here) < 4.0:
				draw_arc(here,15.5,0.0,TAU,48,UI.SUN,1.6,true)
				return
			draw_circle(marker,10,Color("ffba6188"))
			draw_circle(marker,PROBE_CORE,UI.DARK)
			draw_arc(marker,7,0.0,TAU,32,UI.SUN,1.9,true)
			draw_circle(marker,3,UI.SUN)


func _route(trace: Dictionary, index: int, launch: Vector2) -> void:
	var path: Array = trace.points
	var projected: PackedVector2Array = trace.screen
	var current := index==0
	var age := 0.0
	var pending := false
	var segment := PackedVector2Array()
	var arrows := []
	var spacing := 224.0 if compact_events else 138.0
	var paint := Color.TRANSPARENT
	for i in range(1,projected.size()):
		var a := projected[i-1]
		var b := projected[i]
		var hidden: bool = chart.hidden_side(path[i])
		var height: float = 0.5*(path[i-1].altitude_m+path[i].altitude_m)
		var tint := UI.SUN if chart.coast.atmosphere and height<chart.coast.ATMOSPHERE_M else UI.SEA
		if not current:
			tint = SIBLING
		if hidden:
			tint = Color(tint,0.48)
		var gap := (not current and i%3==0) or (hidden and i%2==0)
		var wrap: bool = chart.seam(a,b)
		if gap or wrap or tint!=paint:
			_stroke(segment,paint,current)
			segment.clear()
			paint = tint
		if gap:
			continue
		if wrap:
			var seam := Vector2(signf(a.x-b.x)*TAU*chart._scale*chart.zoom,0.0)
			_stroke(PackedVector2Array([a,b+seam]),tint,current)
			a -= seam
		if a.distance_squared_to(b)<0.00001:
			continue
		if segment.is_empty():
			segment.append(a)
		segment.append(b)
		age += a.distance_to(b)
		if current and not hidden and (age>spacing or pending) and chart.PLOT.grow(-7.0).has_point(b):
			# Defer only the arrow over the launch square. Measure the next
			# interval from its original sample so later arrows stay put.
			if age>spacing:
				age = 0.0
				pending = true
			if not launch.is_finite() or b.distance_to(launch)>=14.0:
				arrows.append([b,(b-a).normalized(),tint])
				pending = false
	_stroke(segment,paint,current)
	for arrow in arrows:
		if compact_events:
			_chevron(arrow[0],arrow[1],arrow[2])
		else:
			_arrow(arrow[0],arrow[1],arrow[2],5.0)


func _stroke(points: PackedVector2Array, tint: Color, primary: bool) -> void:
	if points.size()<2:
		return
	if compact_events:
		if primary:
			draw_polyline(points,Color("031020bb"),3.1,true)
		draw_polyline(points,tint,1.5 if primary else 1.0,true)
		return
	if primary:
		draw_polyline(points,Color("031020b0"),4.9,true)
	draw_polyline(points,tint,2.4 if primary else 1.65,true)


func _chevron(at: Vector2, dir: Vector2, tint: Color) -> void:
	var wing := dir.orthogonal()*3.3
	var rear := at-dir*2.8
	var mark := PackedVector2Array([rear+wing,at+dir*2.8,rear-wing])
	draw_polyline(mark,UI.DARK,3.0,true)
	draw_polyline(mark,tint,1.4,true)


func _arrow(at: Vector2, dir: Vector2, tint: Color, radius: float) -> void:
	var side := dir.orthogonal()
	var points := PackedVector2Array([at+dir*radius*1.35,
		at+(-dir+side)*radius,at-dir*radius*0.49,at-(dir+side)*radius])
	draw_colored_polygon(points,tint)
	points.append(points[0])
	draw_polyline(points,UI.DARK,1.1,true)


func _diamond(at: Vector2, tint: Color, radius: float) -> void:
	var points := PackedVector2Array()
	for q in [Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
		points.append(at+q*radius)
	draw_colored_polygon(points.slice(0,4),UI.DARK)
	draw_polyline(points,tint,1.8,true)


func _marker_layout() -> Array[Dictionary]:
	var points := {}
	var details := {}
	for key in chart.markers:
		var at: Vector2 = chart.project(chart.markers[key])
		if chart.PLOT.grow(-1.0).has_point(at):
			points[key] = at
			var event: Dictionary = chart.markers[key]
			var detail := Titles.delay(event.time_s)
			if key in ["AP","PE"]:
				detail += "  ·  "+Titles.distance(event.altitude_m,false)
			details[key] = detail
	var primary := ""
	if not compact_events and not chart.tracking and points.has("PE") and chart.get("coast"):
		primary = _primary_heading(points.PE)
	# The ship and the probe are drawn over the captions. Leave room
	# for them when the heading is the only way to see the primary.
	var reserved: Array[Rect2] = []
	if chart.tracking or not primary.is_empty():
		var here: Vector2 = chart.project(chart.coast.initial)
		if chart.PLOT.grow(-8.0).has_point(here):
			reserved.append(Rect2(here,Vector2.ZERO).grow(17.0))
		var launch := _launch_position()
		if launch.is_finite():
			var pad := 14.0 if launch.distance_to(here)<13.0 else 9.0
			reserved.append(Rect2(launch,Vector2.ZERO).grow(pad))
	if not primary.is_empty() and not chart.probe.is_empty():
		var pin: Vector2 = chart.project(chart.probe)
		if chart.PLOT.grow(-6.0).has_point(pin):
			reserved.append(Rect2(pin,Vector2.ZERO).grow(MARKER_PAD))
	var route := PackedVector2Array()
	if not primary.is_empty():
		route = chart.traces[0].screen
	var labels := _place(points,details,reserved,route)
	if not primary.is_empty():
		for label in labels:
			if label.key=="PE":
				label.title = primary
	return labels


func _primary_heading(at: Vector2) -> String:
	var centre: Vector2 = chart.project({"position_m":[0.0,0.0,0.0]})
	if chart.primary_name=="Local" or not chart.PLOT.has_point(centre):
		return ""
	var radius: float = chart.coast.radius_m/chart.metres_per_pixel
	# A pin at periapsis hides more of the planet than the diamond.
	# Test its opaque core at the event so moving the pointer between
	# nearby samples cannot make the name appear and disappear.
	if at.distance_to(centre)+radius > PROBE_CORE:
		return ""
	var title: String = Titles.NAMES.PE+"  ·  "+chart.primary_name
	var width := ThemeDB.fallback_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,CAPTION_SIZE).x
	return title if ceilf(width)+GUTTERS<=LABEL_SIZE.x else ""


static func _place(points: Dictionary, details: Dictionary = {}, reserved: Array[Rect2] = [],
		primary_route := PackedVector2Array()) -> Array[Dictionary]:
	var labels: Array[Dictionary] = []
	for key in points:
		labels.append({"key":key, "at":points[key]})
	# A level ground track gives several events the same height.
	labels.sort_custom(func(a,b):
		if a.at.y != b.at.y:
			return a.at.y < b.at.y
		return a.at.x < b.at.x if a.at.x != b.at.x else a.key < b.key)
	var occupied := reserved.duplicate()
	for label in labels:
		occupied.append(Rect2(label.at,Vector2.ZERO).grow(MARKER_PAD))
	var middle := LABEL_AREA.get_center().x
	for label in labels:
		var point: Vector2 = label.at
		var right := point.x > middle
		if absf(point.x-middle)<34.0:
			right = label.key in ["PE","CONTACT","ENTRY"]
		# Measure before choosing a column so the final box clears every marker.
		var extent := LABEL_SIZE
		if details.has(label.key):
			label.detail = details[label.key]
			var font := ThemeDB.fallback_font
			var line := font.get_string_size(label.detail,HORIZONTAL_ALIGNMENT_LEFT,-1,CAPTION_SIZE)
			extent.x = maxf(extent.x,ceilf(line.x)+GUTTERS)
		var route := primary_route if label.key=="PE" else PackedVector2Array()
		var rect := _label_box(point.y,right,occupied,extent,route)
		label.rect = rect
		label.right = rect.position.x > middle
		occupied.append(rect.grow(LABEL_GAP))
	return labels


# In a column a pin can land anywhere along the projected track.
# Clip segments to that column, joining adjacent runs so gaps remain usable.
static func _pin_bands(path: PackedVector2Array, x: float, width: float) -> Array[Rect2]:
	var bands: Array[Rect2] = []
	var left := x-MARKER_PAD
	var right := x+width+MARKER_PAD
	for i in range(1,path.size()):
		var a := path[i-1]
		var b := path[i]
		if maxf(a.x,b.x)<=left or minf(a.x,b.x)>=right:
			continue
		if a.x!=b.x:
			var slope := (b.y-a.y)/(b.x-a.x)
			a.y += (clampf(a.x,left,right)-a.x)*slope
			b.y += (clampf(b.x,left,right)-b.x)*slope
		var band := Rect2(x,minf(a.y,b.y)-MARKER_PAD,width,absf(a.y-b.y)+2.0*MARKER_PAD)
		if not bands.is_empty() and bands[-1].intersects(band):
			bands[-1] = bands[-1].merge(band)
		else:
			bands.append(band)
	return bands


# Keep the edge column when possible. A crowded edge can move inward
# without covering any diamond.
static func _label_box(y: float, right: bool, occupied: Array[Rect2], extent: Vector2,
		path := PackedVector2Array()) -> Rect2:
	var top_limit := LABEL_AREA.position.y
	var bottom_limit := LABEL_AREA.end.y-extent.y
	var target := clampf(y-extent.y*0.5,top_limit,bottom_limit)
	var left := LABEL_AREA.position.x
	var last := LABEL_AREA.end.x-extent.x
	var stride := extent.x+2.0*MARKER_PAD
	var columns: Array[float] = [left,left+stride,last-stride,last]
	if right:
		columns.reverse()
	var best := Rect2(Vector2(columns[0],target),extent)
	var distance := INF
	for x: float in columns:
		var blocks := occupied
		if not path.is_empty():
			blocks = occupied + _pin_bands(path,x,extent.x)
		# The nearest available position is either the target or flush
		# against the padded edge of an obstacle in this column.
		var tops: Array[float] = [target]
		for block in blocks:
			if block.end.x > x and block.position.x < x+extent.x:
				tops.append(floorf(block.position.y)-extent.y)
				tops.append(ceilf(block.end.y))
		for top: float in tops:
			if top < top_limit or top > bottom_limit or absf(top-target) >= distance:
				continue
			var rect := Rect2(Vector2(x,top),extent)
			if not blocks.any(func(block): return rect.intersects(block)):
				best = rect
				distance = absf(top-target)
		if is_finite(distance):
			break
	# A very crowded view can leave no track-free slot. The current
	# probe, ship and event diamonds still have their own reservations.
	if not is_finite(distance) and not path.is_empty():
		return _label_box(y,right,occupied,extent)
	return best


func _marks() -> void:
	var labels := _marker_layout()
	for label in labels:
		var tint: Color = Titles.COLORS[label.key]
		var rect: Rect2 = label.rect
		var pad := Vector2(rect.position.x if label.right else rect.end.x,rect.get_center().y)
		var bend := Vector2(pad.x+(-9 if label.right else 9),pad.y)
		draw_polyline(PackedVector2Array([label.at,bend,pad]),Color(tint,0.66),1.25,true)
	for label in labels:
		var key: String = label.key
		var tint: Color = Titles.COLORS[key]
		var rect: Rect2 = label.rect
		_diamond(label.at,tint,EVENT_RADIUS)
		draw_style_box(UI.box(Color("081927ed"),5,Color(tint,0.42)),rect)
		var dot := rect.position+Vector2(9,15)
		_caption(dot,label.get("title",Titles.NAMES[key]),rect.size.x-GUTTERS,tint)
		_caption(dot+Vector2(0,17),label.detail,rect.size.x-GUTTERS,UI.TEXT)


func _caption(at: Vector2, copy: String, width: float, tint: Color) -> void:
	# Match the plot's local enlargement. Keep automatic sampling on the ordinary chart.
	var sampling := scale.x if scale.x > 1.0 else 0.0
	draw_string(ThemeDB.fallback_font,at,copy,HORIZONTAL_ALIGNMENT_LEFT,width,CAPTION_SIZE,tint,
		TextServer.JUSTIFICATION_KASHIDA | TextServer.JUSTIFICATION_WORD_BOUND,
		TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,sampling)


func _scale_label(span: float) -> String:
	# Match the Atlas at planetary distances. Ground tracks retain local units.
	if not chart.tracking and span >= 1.0e9 and span < 1.0e13:
		return String.num(span / 1.0e9, 0) + " Gm"
	return Titles.distance(span, false)


func _scale_bar() -> void:
	var scale: float = chart.metres_per_pixel
	if chart.tracking:
		scale *= cos(chart._origin[1])
	if not is_finite(scale) or scale<=0:
		return
	var unit := pow(10.0,floorf(log(92.0*scale)/log(10.0)))
	var span := unit
	for mul in [2,5]:
		if unit*mul/scale <= 92.0:
			span = unit*mul
	var a := Vector2(287,431)
	var b := a + Vector2(span/scale,0)
	var label := _scale_label(span)
	var width := ThemeDB.fallback_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,CAPTION_SIZE).x
	draw_style_box(UI.box(Color("081927bb"),4),Rect2(a-Vector2(7,10),Vector2(b.x-a.x+width+22.0,19)))
	var points := PackedVector2Array([a+Vector2.UP*4,a,b,b+Vector2.UP*4])
	draw_polyline(points,UI.DARK,3.8,true)
	draw_polyline(points,PALE,1.3,true)
	_caption(b+Vector2(6,3),label,80,PALE)
