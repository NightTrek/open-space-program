extends Control
## Optical reticle and a metric, target-relative scope. Camera projections
## show actual sight lines. The scope instead shows the chaser's displacement.
const UI = preload("res://client/program/palette.gd")
# The two readouts start 12 px below the lens edge and are 58 px tall.
# Keep the hulls below them and above the footer when fitting a camera.
const TOP_INSET := 12.0 + 58.0 + 8.0
const BOTTOM_INSET := 44.0
const SHADE := Color("03101cca")
const GHOST := Color("abdcec4f")
const ICE := Color("80d0ff")
const LIGHT := Color("dcf6ff")
const GESTURES := "Drag to orbit   ·   Right-drag to pan   ·   Scroll to zoom   ·   Double-click to fit"
const GESTURE_SIZE := 13
var eye


static func motion_text(value: float) -> String:
	# Let the displayed precision decide whether a direction is visible.
	var text := "%+.3f" % value
	return "0.000" if text in ["+0.000", "-0.000"] else text


static func separating(s: Dictionary) -> bool:
	# Manual and Clear change the status without adding a new event.
	var last: String = s.events.back().kind if s.events else s.status
	return not s.locked and last == "Released" and s.gap_m < 0.0 and s.closure_mps < 0.0


static func length_text(m: float) -> String:
	if absf(m)>=1000.0 and is_finite(m):
		# The console and both camera labels share the same scale. Promote
		# again if rounding would print 1000 in the smaller unit.
		var value := m
		for unit in ["km","Mm","Gm","Tm"]:
			value /= 1000.0
			if absf(value)<999.9995:
				return "%.3f %s"%[value,unit]
		var exponent := 12
		while absf(value)>=9.9995:
			value /= 10.0
			exponent += 1
		return "%.3fe%d m"%[value,exponent]
	if absf(m)>=1.0:
		return "%.2f m"%m
	if absf(m)>=0.1:
		return "%.1f cm"%(m*100)
	return "%.1f mm"%(m*1000)


func _word(at: Vector2, text: String, ink := LIGHT, points := 14, align := 0) -> void:
	var type := get_theme_default_font()
	var width := type.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x
	var start := (at-Vector2(width*align*0.5,0)).round()
	draw_string_outline(type,start,text,HORIZONTAL_ALIGNMENT_LEFT,-1,points,3,SHADE)
	draw_string(type,start,text,HORIZONTAL_ALIGNMENT_LEFT,-1,points,ink)


func _line(a: Vector2, b: Vector2, ink: Color, width := 1.0) -> void:
	draw_line(a,b,Color("07112065"),width+2.2,true)
	draw_line(a,b,ink,width,true)


func _cross(p: Vector2, inner: float, outer: float, ink: Color, spin := 0.0) -> void:
	for i in 4:
		var ray := Vector2.from_angle(spin+i*PI*0.5)
		_line(p+ray*inner,p+ray*outer,ink,1.7)


func _brackets(p: Vector2, r: float, ink: Color) -> void:
	for i in 4:
		var ray := Vector2.from_angle(PI*i*0.5)
		var edge := p+(ray+ray.orthogonal())*r
		_line(edge,edge-ray*r*0.55,ink,2.0)
		_line(edge,edge-ray.orthogonal()*r*0.55,ink,2.0)


func _edge(p: Vector2) -> bool:
	return p.is_finite() and Rect2(Vector2(24,62),size-Vector2(48,106)).has_point(p)


func _readings(s: Dictionary) -> void:
	draw_style_box(UI.box(SHADE,8),Rect2(14,12,164,58))
	_word(Vector2(26,32),"FACE DISTANCE",UI.SUB,12)
	_word(Vector2(26,58),length_text(s.distance_m),LIGHT,22)
	draw_style_box(UI.box(SHADE,8),Rect2(size.x-188,12,174,58))
	_word(Vector2(size.x-26,32),"CLOSURE",UI.SUB,12,2)
	var closure := motion_text(s.closure_mps)
	var ink := LIGHT
	if closure.begins_with("+"):
		ink = UI.SEA
	elif closure.begins_with("-"):
		ink = UI.SUN
	_word(Vector2(size.x-26,58),closure + " m/s",ink,22,2)
	var center := Vector2(size.x*0.5,38)
	if s.locked:
		_word(center,"LOCKED",UI.SEA,16,1)
	elif separating(s):
		_word(center,"SEPARATING",UI.SEA,16,1)
	elif s.gap_m<0.0:
		_word(center,"BEHIND PORT",UI.SUN,16,1)


func _hull_bounds() -> Array:
	var result := []
	if not eye:
		return result
	for hull in eye.hulls:
		var start := Vector2.INF
		var end := -Vector2.INF
		for i in 8:
			var corner: Vector3 = hull.transform * hull.bounds.get_endpoint(i)
			if eye.camera.is_position_behind(corner):
				continue
			var pixel: Vector2 = eye.camera.unproject_position(corner)
			start = start.min(pixel)
			end = end.max(pixel)
		if start.is_finite():
			result.append(Rect2(start, end-start).grow(4))
	return result


func _tag_box(p: Vector2, extent: Vector2, offset: Vector2, reserved: Array, hulls: Array) -> Rect2:
	var low := Vector2(12, TOP_INSET)
	var high := size - Vector2(12, BOTTOM_INSET) - extent
	var fallback := Rect2()
	var stride := extent.y + 6
	# Try all four quadrants, then step outward one line at a time. When zoomed in,
	# the hull may fill the entire lens. Keep both faces and readouts clear.
	for row in ceili(size.y / stride):
		var step := offset + offset.sign() * row * stride
		for y in [step.y, -step.y]:
			for x in [step.x, -step.x]:
				var corner := p + Vector2(x - (extent.x if x < 0 else 0), y - extent.y*0.5)
				var box := Rect2(corner.round().clamp(low, high), extent)
				if reserved.any(func(other): return box.intersects(other)):
					continue
				if not hulls.any(func(other): return box.intersects(other)):
					return box
				if not fallback.has_area():
					fallback = box
	return fallback


func _gap_box(s: Dictionary, a: Vector2, b: Vector2) -> Rect2:
	if _edge(a) and _edge(b) and a.distance_to(b)>140 and s.gap_m>=0.0:
		return Rect2((a+b)*0.5-Vector2(60,26),Vector2(120,25))
	return Rect2()


func _port_tags(s: Dictionary, a: Vector2, b: Vector2) -> Array:
	var hulls := _hull_bounds()
	var reserved := []
	var gap := _gap_box(s, a, b)
	if gap.has_area():
		reserved.append(gap.grow(4))
	for p in [a, b]:
		if _edge(p):
			reserved.append(Rect2(p, Vector2.ZERO).grow(16))
	var near := _edge(a) and _edge(b) and a.distance_to(b)<290
	var font := get_theme_default_font()
	var ascent := ceilf(font.get_ascent(14))
	var height := ascent + ceilf(font.get_descent(14))
	var names := ["Chaser port %d" % s.a.id, "Target port %d" % s.b.id]
	var tags := []
	for i in 2:
		var p := b if i else a
		if not _edge(p) or (s.locked and not i):
			continue
		var text: String = " → ".join(names) if s.locked else names[i]
		var width := ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x)
		var offset := Vector2(35 if p.x < size.x*0.5 else -35, -53 if i else 53)
		if near:
			offset = Vector2(-35, -99) if i else Vector2(35, 99)
		var box := _tag_box(p, Vector2(width+16, height+8), offset, reserved, hulls)
		if box.has_area():
			reserved.append(box.grow(4))
			tags.append({"point": p, "rect": box, "at": box.position + Vector2(8, ascent+4),
				"text": text, "ink": UI.SEA if i else ICE})
	return tags


func _gesture_box(at: Vector2) -> Rect2:
	var font := get_theme_default_font()
	var width := ceilf(font.get_string_size(GESTURES, HORIZONTAL_ALIGNMENT_LEFT, -1, GESTURE_SIZE).x)
	var ascent := ceilf(font.get_ascent(GESTURE_SIZE))
	var height := ascent + ceilf(font.get_descent(GESTURE_SIZE))
	return Rect2(at - Vector2(8, ascent + 4), Vector2(width + 16, height + 8))


func _exterior(s: Dictionary) -> void:
	var a: Vector2 = eye.project(0)
	var b: Vector2 = eye.project(1)
	if _edge(a) and _edge(b) and a.distance_to(b)>38:
		var t := a.direction_to(b)
		draw_dashed_line(a+t*16,b-t*16,GHOST,1.4,6.0)
		var gap := _gap_box(s, a, b)
		if gap.has_area():
			draw_style_box(UI.box(SHADE,6),gap)
			_word((a+b)*0.5-Vector2(0,8),length_text(s.gap_m),LIGHT,14,1)
	var joined: bool = _edge(a) and _edge(b) and a.distance_to(b)<54
	for i in 2:
		if s.locked and i==0:
			continue
		var p := b if i else a
		if not _edge(p):
			continue
		var ink := UI.SEA if i else ICE
		var part: Dictionary = s.b if i else s.a
		var toward: Vector2 = eye.project(i,Vector3.UP*part.radius_m)
		if toward.is_finite() and p.distance_to(toward)>0.1 and not joined:
			var ray := p.direction_to(toward)
			_line(p+ray*6,p+ray*24,ink)
		if i:
			_brackets(p,10,ink)
		elif not joined:
			draw_arc(p,7,0,TAU,32,ink,1.8,true)
	var tags := _port_tags(s, a, b)
	for tag in tags:
		var p: Vector2 = tag.point
		var edge := p.clamp(tag.rect.position, tag.rect.end)
		var ray := p.direction_to(edge)
		_line(p+ray*14, edge+ray*3, tag.ink)
	for tag in tags:
		draw_style_box(UI.box(SHADE,6), tag.rect)
		_word(tag.at, tag.text, tag.ink)
	# Keep bright clouds out of the small lettering, leaving the rest of the footer clear.
	var at := Vector2(18, size.y - 17)
	draw_style_box(UI.box(Color(SHADE, 1.0), 6), _gesture_box(at))
	_word(at, GESTURES, UI.SUB, GESTURE_SIZE)
	_word(Vector2(size.x-18,size.y-17),"%.1f°    /    %s"%[eye.camera.fov,"CHASE" if eye.mode==3 else "EXTERIOR"],LIGHT,13,2)


func _optic(s: Dictionary) -> void:
	var p: Vector2 = eye.project(1)
	var c := size*0.5
	var radius := size.y*0.408
	_optic_scales(s)
	for i in 72:
		var ray := Vector2.from_angle(TAU*i/72.0)
		var length := 12.0 if i%6==0 else (7.0 if i%3==0 else 3.0)
		_line(c+ray*(radius-length),c+ray*radius,LIGHT if i%18==0 else GHOST)
	_cross(c,4.0,21.0,UI.SUN)
	draw_arc(c,9.0,0,TAU,48,UI.SUN,1.0,true)
	if _edge(p):
		var top: Vector2 = eye.project(1,Vector3.BACK*s.b.radius_m)
		var arm: Vector2 = top-p if top.is_finite() else Vector2.UP
		var spin := arm.angle()-PI*0.5
		var r := arm.length()
		if r>18.0 and r<size.y*1.5:
			# Draw the true projected circumference, including its tilt.
			var ring := PackedVector2Array()
			for i in 97:
				var a := TAU*i/96.0
				var pixel: Vector2 = eye.project(1,Vector3(sin(a),0,cos(a))*s.b.radius_m)
				if not pixel.is_finite():
					break
				ring.append(pixel)
			if ring.size()==97:
				draw_polyline(ring,Color(UI.SEA,0.64),1.2,true)
			if _edge(top):
				_line(top+arm.normalized()*4,top+arm.normalized()*17,UI.SEA,2.6)
		_cross(p,13,26,UI.SEA,spin)
		_brackets(p,12,UI.SEA)
		if p.distance_to(c)>60:
			var direction := c.direction_to(p)
			draw_dashed_line(c+direction*28,p-direction*30,UI.SEA,1.3,4)
	else:
		var point: Vector3 = eye.camera.to_local(eye.faces[1].origin)
		var ray := Vector2(point.x,-point.y).normalized()
		if ray.is_zero_approx():
			ray = Vector2.DOWN
		var tip := c+ray*radius
		for side in [-1,1]:
			_line(tip,tip-ray*16+ray.orthogonal()*side*8,UI.SUN,2.0)
		_word(c+Vector2(0,64),"Target outside the optic",UI.SUN,15,1)
	_word(Vector2(18,size.y-17),"Amber   /   Chaser axis",UI.SUN,14)
	_word(Vector2(216,size.y-17),"Green   /   Target face",UI.SEA,14)
	_word(Vector2(size.x-18,size.y-17),"%.1f°    /    PORT OPTIC"%eye.camera.fov,LIGHT,13,2)


func _optic_scales(s: Dictionary) -> void:
	# Keep the central sight clear. The two rails are independent of
	# magnification and use the exact signed errors from the selected faces.
	var x := 26.0
	var y := 167.0
	var tint := UI.SEA if s.margin_m>0.0 else UI.SUN
	var omega := rad_to_deg(eye.F.norm(eye.F.add(s.a.angular_rps,s.b.angular_rps,-1.0)))
	for group in 2:
		var left := x-12 if group==0 else size.x-176
		var text_x := x if group==0 else size.x-x
		var align := 0 if group==0 else 2
		draw_style_box(UI.box(SHADE,8),Rect2(left,y-28,162,210))
		var values := ["%+.3f°"%s.pitch_deg,"%+.3f°"%s.yaw_deg,"%+.3f°"%s.roll_deg,"%.3f°/s"%omega]
		var names := ["PITCH","YAW","ROLL","RELATIVE RATE"]
		if group:
			names = ["CAPTURE MARGIN","BUFFER ENERGY","AXIAL RATING","CHASER RADIUS"]
			values = [length_text(s.margin_m),"%.2f J"%s.capacity_j,"%.2f kN"%(s.axial_n/1000),length_text(s.a.radius_m)]
		for i in 4:
			_word(Vector2(text_x,y+49*i),names[i],UI.SUB,11,align)
			_word(Vector2(text_x,y+49*i+22),values[i],tint if group and i==0 else LIGHT,16,align)


func _metric(s: Dictionary) -> void:
	draw_rect(Rect2(Vector2.ZERO,size),UI.DARK)
	var c := Vector2(266,281)
	var extent := 186.0
	var offset := Vector2(s.right_m,-s.up_m)
	var drift := Vector2(s.right_mps,-s.up_mps)
	var metres: float = maxf(s.capture_m*2.0,maxf(offset.length(),(offset+drift).length())*1.17)
	var scale_m := extent/metres
	var p := c+scale_m*offset
	var q := p+scale_m*drift
	for i in range(-4,5):
		for dir in [Vector2.RIGHT,Vector2.UP]:
			var line: Vector2 = c+dir*(extent*i/4.0)
			draw_line(line+dir.orthogonal()*extent,line-dir.orthogonal()*extent,UI.EDGE,0.8)
	for i in range(1,5):
		draw_arc(c,extent*i/4.0,0,TAU,96,GHOST,1.0,true)
	for i in 36:
		var d := Vector2.from_angle(i*TAU/36)
		draw_line(c+d*extent,c+d*(extent+5.0),UI.SUB,1.0,true)
	var window: float = s.capture_m*scale_m
	draw_circle(c,window,Color(UI.SEA,0.1))
	draw_arc(c,window,0,TAU,96,UI.SEA,1.6,true)
	_cross(c,2,14,UI.SEA)
	if p.distance_to(q)>3:
		_line(p,q,UI.SUN,2)
		for side in [-1,1]:
			_line(q,q+q.direction_to(p).rotated(side*0.59)*9,UI.SUN,2)
	_brackets(p,9,ICE)
	draw_circle(p,3.8,ICE)
	_word(c-Vector2(0,extent+14),"UP",UI.SUB,12,1)
	_word(c+Vector2(extent+17,4),"R",UI.SUB,12)
	_word(c+Vector2(-extent-17,4),"L",UI.SUB,12,2)
	_word(c+Vector2(0,extent+24),"DOWN",UI.SUB,12,1)
	_word(Vector2(20,512),"Chaser    /    Drift in 1 s",ICE,14)
	_word(Vector2(504,512),"Ring radius    "+length_text(metres),UI.SUB,14,2)
	draw_line(Vector2(531,85),Vector2(531,510),UI.EDGE)
	_word(Vector2(557,114),"PORT ATTITUDE",UI.SUB,13)
	var hub := Vector2(706,235)
	var r := 85.0
	for i in 24:
		var axis := Vector2.from_angle(i*TAU/24)
		draw_line(hub+axis*r,hub+axis*(r-(11.0 if i%6==0 else 5.0)),GHOST,1.4,true)
	draw_arc(hub,r,0,TAU,96,UI.EDGE,1.5,true)
	_cross(hub,7,24,UI.SEA)
	var tilt := Vector2(s.yaw_deg,-s.pitch_deg)
	var full: float = maxf(1.0,tilt.length()*1.28)
	var nose := hub+tilt*(r/full)
	var side := Vector2.from_angle(deg_to_rad(s.roll_deg))
	_line(nose-side*27,nose+side*27,ICE,2)
	_line(nose,nose+side.orthogonal()*12,ICE,2)
	draw_circle(nose,4,ICE)
	_word(Vector2(706,344),"Full scale   %.2f°"%full,UI.SUB,13,1)
	for i in 3:
		var y := 387+i*34
		var item: float = [s.pitch_deg,s.yaw_deg,s.roll_deg][i]
		_word(Vector2(557,y),["Pitch error","Yaw error","Roll error"][i],UI.SUB)
		_word(Vector2(849,y),"%+.3f°"%item,LIGHT,16,2)
	_word(Vector2(557,512),"Capture radius   "+length_text(s.capture_m),UI.SEA,14)


func _draw() -> void:
	if not eye or not eye.state:
		return
	var s: Dictionary = eye.state
	match eye.mode:
		0,3: _exterior(s)
		1: _optic(s)
		2: _metric(s)
	_readings(s)
	draw_rect(Rect2(Vector2.ZERO,size),UI.EDGE,false,1.5)
