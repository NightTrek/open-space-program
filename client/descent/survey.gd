extends Control
## Body-fixed survey centred under the vehicle. Rings and markers use
## metres of surface arc, including across longitude zero and either pole.
const Labels = preload("res://client/descent/callouts.gd")
const UI = preload("res://client/program/palette.gd")
const Worlds = preload("res://client/worlds/surfaces.gd")
const Tangent = preload("res://client/descent/plane.gd")
const F = Tangent.F
const Ground = Tangent.Ground
const GRID := Color("bed9e564")
const INK := Color("061221e8")
const TRIAL := Color("d7c1ff")
signal targeted(site: Dictionary)
var plane := Tangent.new()
var track_up := false
var automatic := true
var _chart := ShaderMaterial.new()
var _reading := {}
var _trial := {}
var _scale := 1.0


func _ready() -> void:
	clip_contents = true
	mouse_default_cursor_shape = CURSOR_CROSS
	var terrain := ColorRect.new()
	terrain.mouse_filter = MOUSE_FILTER_IGNORE
	terrain.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	terrain.show_behind_parent = true
	_chart.shader = preload("res://client/descent/survey.gdshader")
	_chart.set_shader_parameter("weather", Worlds.texture())
	terrain.material = _chart
	add_child(terrain)


func _frame() -> void:
	if not _reading:
		return
	var here: Dictionary = _reading.track
	var extent := 0.4*minf(size.x, size.y)
	if automatic:
		# Start with a swath comparable to the flight altitude. Bring all
		# named marks into view and retain a readable pad-scale context.
		var metres := maxf(50.0, here.altitude_m)
		for site in [_reading.site, _trial, _reading.contact.get("track", {})]:
			if site:
				metres = maxf(metres, Ground.offset(here, site).distance_m)
		_scale = minf(metres, PI*here.radius_m)/extent
	plane.set_view(here, size, _scale, track_up)
	_chart.set_shader_parameter("canvas", size)
	_chart.set_shader_parameter("angle_per_pixel", _scale/here.radius_m)
	_chart.set_shader_parameter("up_axis", F.vector(here.up))
	_chart.set_shader_parameter("forward_axis", F.vector(plane.frame.forward))
	_chart.set_shader_parameter("right_axis", F.vector(plane.frame.right))
	queue_redraw()


func show_flight(reading: Dictionary, ship, trial_site: Dictionary) -> void:
	_reading = reading
	_trial = trial_site
	var id: String = reading.primary
	var epoch: float = ship.solved_epoch_s()
	var spin := F.spin(F.IDENTITY, ship.state.environment.rotation_rps, -epoch)
	var day := F.basis(spin) * Worlds.light(id, epoch)
	_chart.set_shader_parameter("world", Worlds.terrain(id) if id else -1)
	_chart.set_shader_parameter("sun_vec", day)
	_frame()


func fit() -> void:
	automatic = true
	_frame()


func turn() -> void:
	track_up = not track_up
	_frame()


func zoom(factor: float) -> void:
	if not _reading:
		return
	var proposed := _scale*factor
	# Stop at one full shortest-arc disc or at the last distinct
	# body-fixed direction the double precision projection can resolve.
	var maximum: float = PI*_reading.track.radius_m/(0.4*minf(size.x, size.y))
	var minimum: float = Ground.ROUND*_reading.track.radius_m
	if is_finite(proposed):
		_scale = clampf(proposed, minimum, maximum)
		automatic = false
		_frame()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: zoom(0.5)
			MOUSE_BUTTON_WHEEL_DOWN: zoom(2.0)
			MOUSE_BUTTON_RIGHT: targeted.emit({})
			MOUSE_BUTTON_LEFT:
				var chosen := plane.site(event.position)
				if chosen:
					targeted.emit(chosen)
			_: return
		accept_event()


func _tag(text: String, p: Vector2, shade: Color, points := 13) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var start := Vector2(clampf(p.x-width*0.5, 6, size.x-width-6), clampf(p.y-10, 4, size.y-24))
	draw_rect(Rect2(start - Vector2(4, 0), Vector2(width+8, 20)), INK)
	draw_string(font, start+Vector2(0, 15), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, shade)


func _line(a: Vector2, b: Vector2, color: Color, width := 1.6) -> void:
	draw_line(a, b, INK, width + 2.5, true)
	draw_line(a, b, color, width, true)


func _ruler() -> void:
	var centre := plane.centre
	var estimate := 75.0*_scale
	var order := pow(10.0, floor(log(estimate)/log(10.0)))
	var step := order
	for multiple in [2, 5, 10]:
		if estimate/order > multiple*0.67:
			step = order*multiple
	var pixels := step/_scale
	for i in range(1, ceili(centre.length()/pixels)):
		if i*step < PI*plane.frame.radius_m:
			draw_arc(centre, pixels*i, 0, TAU, 128, GRID, 1.0, true)
	for i in 12:
		var ray := Vector2.RIGHT.rotated(i*TAU/12.0)
		var r := centre.length()
		draw_dashed_line(centre+ray*25.0, centre+ray*r, Color("d5edff53"), 1.0, 5.0)
	var base := Vector2(17, size.y-19)
	_line(base, base+Vector2(pixels, 0), UI.TEXT, 1.5)
	for x in [0.0, pixels]:
		_line(base+Vector2(x, -6), base+Vector2(x, 2), UI.TEXT)
	var unit := UI.distance(step) if step >= 1.0 else "%.1f cm" % (step*100.0)
	_tag(unit, base+Vector2(pixels*0.5, -19), UI.TEXT)
	var north := plane.frame.north as Array
	var needle := Vector2(F.dot(north, plane.frame.right), -F.dot(north, plane.frame.forward))
	var hub := Vector2(43, 43)
	draw_circle(hub, 34, Color("061221b8"), true, -1, true)
	draw_arc(hub, 34, 0, TAU, 72, GRID, 1.0, true)
	_line(hub-needle*18.0, hub+needle*14.0, UI.SUB)
	for v in [-1, 1]:
		_line(hub+needle*14.0, hub+needle*4.0+needle.orthogonal()*5.0*v, UI.TEXT)
	_tag("N", hub + needle * 23.0, UI.TEXT)


func _curve() -> void:
	var previous := Vector2.INF
	var centre := plane.centre
	var through: bool = _reading.status == "approach"
	var tint := UI.SUN if through else Color("8fd9ff")
	for dot in _reading.route:
		var p := plane.project(Ground.site(dot.lat_rad, dot.lon_rad))
		# Break the projected polyline at the antipode. Limit the
		# drawn line segment to a local viewport before submitting to GPU.
		if p.is_finite() and previous.is_finite() and (p-previous).length()*_scale < PI*plane.frame.radius_m:
			var delta := p - previous
			if delta.length_squared() > 0.0:
				var foot := Geometry2D.get_closest_point_to_segment(centre, previous, p)
				var extent := delta.normalized()*centre.length()*2.0
				if foot.distance_to(centre) < centre.length():
					var a := previous if previous.distance_to(foot) < extent.length() else foot-extent
					var b := p if p.distance_to(foot) < extent.length() else foot+extent
					_line(a, b, tint, 2.0)
		previous = p


func _add(marks: Array, place: Dictionary, kind: String, shade: Color) -> void:
	var p := plane.project(place)
	if not p.is_finite():
		return
	var delta := p - plane.centre
	var edge := maxf(absf(delta.x)/(plane.centre.x-25), absf(delta.y)/(plane.centre.y-25))
	if edge > 1.0:
		p = plane.centre + delta / edge
	marks.append({"name": kind, "point": p, "color": shade, "edge": edge > 1.0})


func _marker(mark: Dictionary) -> void:
	var p: Vector2 = mark.point
	var marker := (p-plane.centre).normalized()
	var kind: String = mark.name
	var shade: Color = mark.color
	if kind == "Site":
		draw_dashed_line(plane.centre, p, shade, 1.5, 6.0)
	if kind == "Coast":
		for sign_value in [-1.0, 1.0]:
			var v := Vector2(6.5, 6.5*sign_value)
			_line(p-v, p+v, shade, 2.4)
	else:
		var start := 0.0 if kind == "Site" else PI*0.25
		for i in 4:
			var v := Vector2.RIGHT.rotated(start + i*PI*0.5)*(17.0 if kind == "Site" else 13.0)
			_line(p+v, p+v.orthogonal(), shade, 2.0)
	if mark.edge:
		for i in [-1, 1]:
			_line(p+marker*19, p+marker*13+marker.orthogonal()*i*4.0, shade)


func _labels() -> void:
	var marks := []
	if _reading.contact:
		_add(marks, _reading.contact.track, "Coast", UI.SUN)
	if _trial:
		_add(marks, _trial, "Burns", TRIAL)
	if _reading.site:
		_add(marks, _reading.site, "Site", UI.SEA)
	Labels.arrange(size, marks)
	for mark in marks:
		if mark.box.has_area():
			var centre: Vector2 = mark.box.get_center()
			var ray := (centre - (mark.point as Vector2)).normalized()
			_line(mark.point + ray*12, centre, mark.color, 1.0)
	for mark in marks:
		_marker(mark)
		if mark.box.has_area():
			_tag(mark.name, mark.box.get_center(), mark.color)


func _draw() -> void:
	if not _reading or not plane.frame:
		return
	_ruler()
	_curve()
	_labels()
	var c := plane.centre
	draw_circle(c, 4, INK, true, -1, true)
	draw_circle(c, 3, UI.TEXT, true, -1, true)
	for i in 4:
		var axis := Vector2.RIGHT.rotated(i*PI*0.5)
		_line(c+axis*15, c+axis*22, UI.TEXT)
	if _reading.track.heading_rad != null:
		var h: float = 0.0 if track_up else _reading.track.heading_rad
		var forward := Vector2.UP.rotated(h)
		for sign_value in [-1, 1]:
			_line(c+forward*33, c+forward*20+forward.orthogonal()*sign_value*7.0, UI.TEXT, 2.3)
