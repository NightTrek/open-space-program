extends Control
## The presentation and its camera are local to this disposable viewer.
const M := preload("res://tools/art/docking_collar/motion.gd")
const Hardware := preload("res://tools/art/docking_collar/hardware.gd")
const STAGE := Rect2(0, 86, 890, 594)
const STEPS := [0.0, 2.0, 3.5, 6.0, 8.22, 11.65]
const NAMES := ["Approach", "Contact", "Engage", "Locked", "Release", "Separate"]
const TEXT := Color("eaf3f3")
const MUTED := Color("aac1ca")
const MINT := Color("78ebcc")
const HONEY := Color("f8b464")
const INK := Color("0c171f")
const LINE := Color("30434f")
const RED := Color("ff9776")
var stage := SubViewport.new()
var camera := Camera3D.new()
var model := Hardware.new()
var font := ThemeDB.fallback_font
var bold := FontVariation.new()
var backdrop := GradientTexture2D.new()
var section: Button
var compare: Button
var play: Button
var steps: Array[Button] = []
var time := 6.0
var moving := false
var comparison := false
var cut := true
var bearing := 151.0
var angle := 35.0
var zoom := 1.0
var dragging := false
var scrubbing := false
var measuring := false
var dots := PackedVector2Array()


func _light(where: Vector3, color: Color, energy: float, shadows := false) -> void:
	var light := DirectionalLight3D.new()
	stage.add_child(light)
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = shadows
	light.directional_shadow_max_distance = 8.5
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.shadow_bias = 0.03
	light.shadow_normal_bias = 0.65
	light.position = where
	light.look_at(Vector3.ZERO, Vector3.BACK)


func _studio() -> void:
	stage.size = Vector2i(STAGE.size)
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_2X
	RenderingServer.directional_shadow_atlas_set_size(1024, true)
	add_child(stage)
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.05
	camera.far = 12.0
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c3d9ee")
	env.ambient_light_energy = 0.45
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.environment = env
	_light(Vector3(-3, 1.2, 4), Color("fff4df"), 0.72, true)
	_light(Vector3(1, -3, 0.9), Color("b5efff"), 0.54)
	_light(Vector3(-1, 3, -2), Color("c8e3ff"), 0.35)
	backdrop.gradient = Gradient.new()
	backdrop.gradient.colors = [Color("223847"), INK]
	backdrop.fill = GradientTexture2D.FILL_RADIAL
	backdrop.fill_from = Vector2(0.5, 0.5)
	backdrop.fill_to = Vector2(0.99, 0.71)
	backdrop.width = int(STAGE.size.x)
	backdrop.height = int(STAGE.size.y)
	for x in range(42,873,40):
		for y in range(105,670,40):
			dots.append(Vector2(x,y))
			dots.append(Vector2(x+2,y))


func _refresh() -> void:
	# Keep the cached texture when idle. Stills measure real 3D redraws.
	if comparison:
		stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	elif measuring:
		stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func _aim() -> void:
	var alpha := deg_to_rad(bearing)
	var beta := deg_to_rad(angle)
	# look_at preserves scale. Start from a unit basis so the bevel angle
	# and orbit cannot accumulate rounding drift across camera resets.
	camera.basis = Basis.IDENTITY
	camera.position = 4.0 * Vector3(cos(alpha) * cos(beta), sin(beta), sin(alpha) * cos(beta))
	camera.look_at(Vector3.ZERO, Vector3(sin(alpha), 0, -cos(alpha)))
	camera.rotate_object_local(Vector3.BACK, 0.22)
	camera.size = 1.63 / zoom
	_refresh()


func reset_view() -> void:
	bearing = 136
	angle = 29
	zoom = 1.0
	_aim()


func _button(label: String, rect: Rect2, hint: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.accessibility_name = hint
	b.tooltip_text = hint
	b.position = rect.position
	b.size = rect.size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", MUTED)
	b.add_theme_color_override("font_hover_color", TEXT)
	for key in ["normal", "hover", "focus", "pressed"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(6)
		style.bg_color = Color("253843") if key in ["pressed", "hover"] else Color.TRANSPARENT
		if key == "focus":
			style.set_border_width_all(2)
			style.border_color = HONEY
		b.add_theme_stylebox_override(key, style)
	b.pressed.connect(action)
	add_child(b)
	return b


func _ready() -> void:
	size = Vector2(1280, 800)
	bold.base_font = font
	bold.variation_embolden = 0.55
	_studio()
	section = _button("Section  C", Rect2(744,23,122,40), "Toggle section or exterior · C", _toggle_cut)
	compare = _button("Compare  M", Rect2(889,23,155,40), "Compare face registration · M", _compare)
	_button("Reset view  R", Rect2(1067,23,175,40), "Reset the camera · R", reset_view)
	play = _button("Play  P", Rect2(28,710,122,52), "Play or pause · P", _play)
	for i in NAMES.size():
		var b := _button(NAMES[i], Rect2(165+i*181,736,176,42),
			"Show " + NAMES[i] + " · " + str(i+1), show_step.bind(i))
		steps.append(b)
	place(6.0, true, false)
	reset_view()


func place(seconds: float, sectioned: bool, compare_faces: bool) -> void:
	if cut != sectioned or not model.get_parent():
		if model.get_parent():
			model.free()
			model = Hardware.new()
		cut = sectioned
		model.build(cut)
		stage.add_child(model)
	time = clampf(seconds, 0, M.DURATION)
	comparison = compare_faces
	model.pose(M.at(time))
	section.text = "Section  C" if cut else "Exterior  C"
	section.add_theme_color_override("font_color", MINT if cut and not comparison else MUTED)
	compare.text = "Back to joint  M" if comparison else "Compare  M"
	compare.add_theme_color_override("font_color", MINT if comparison else MUTED)
	play.text = "Pause  P" if moving else "Play  P"
	play.add_theme_color_override("font_color", MINT)
	for i in steps.size():
		steps[i].add_theme_color_override("font_color", MINT if _phase() == i and not comparison else MUTED)
	_refresh()


func _phase() -> int:
	if time < 2:
		return 0
	if time < 2.12:
		return 1
	if time < 5:
		return 2
	if time <= 7:
		return 3
	return 4 if time <= 10 else 5


func _play() -> void:
	moving = not moving
	place(0 if time == M.DURATION else time, cut, false)


func _compare() -> void:
	moving = false
	place(time, cut, not comparison)


func _toggle_cut() -> void:
	place(time, not cut, false)


func show_step(index: int) -> void:
	moving = false
	place(STEPS[index], cut, false)


func _process(delta: float) -> void:
	if moving:
		if time + delta >= M.DURATION:
			moving = false
		place(time + delta, cut, false)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C: _toggle_cut()
			KEY_M: _compare()
			KEY_R: reset_view()
			KEY_P: _play()
			KEY_ESCAPE:
				if comparison:
					_compare()
				else:
					get_tree().quit()
			_:
				if event.keycode >= KEY_1 and event.keycode <= KEY_6:
					show_step(event.keycode - KEY_1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed and STAGE.has_point(event.position) and not comparison
			scrubbing = event.pressed and Rect2(170,693,1074,40).has_point(event.position)
		elif STAGE.has_point(event.position) and not comparison and event.pressed:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				zoom = clampf(zoom * (1.10 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.10), 0.72, 2.5)
				_aim()
	if event is InputEventMouseMotion and dragging:
		angle = clampf(angle - event.relative.x * 0.3, -82, 82)
		bearing += event.relative.y * 0.35
		_aim()
	if scrubbing and event is InputEventMouse:
		moving = false
		place(M.DURATION * (event.position.x - 180) / 1054, cut, false)


func _text(x: float, y: float, text: String, px := 16, color := TEXT, strong := false,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var face: Font = bold if strong else font
	var width := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	draw_string(face, Vector2(x,y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _line(x: float, y: float, u: float, v: float, color := LINE, width := 1.0) -> void:
	draw_line(Vector2(x,y), Vector2(u,v), color, width, true)


func _arrow(a: Vector2, b: Vector2, color: Color) -> void:
	var d := a.direction_to(b)
	var n := d.orthogonal()
	draw_line(a, b - 6*d, color, 2.4, true)
	draw_colored_polygon([b, b - 10*d + 5*n, b - 10*d - 5*n], color)


func _register() -> void:
	_text(39, 133, "Face registration", 28, TEXT, true)
	_text(39, 165, "Looking along the approach axis   ·   Receiver datum fixed   ·   Face gap 340 mm", 17, MUTED)
	_line(855,145,886,145,ALLOY_TINT,4)
	_text(898,151,"Receiver",16)
	_line(1023,145,1054,145,HONEY,4)
	_text(1066,151,"Plover",16)
	for i in M.REGISTER.size():
		var trial: Vector2 = M.REGISTER[i]
		var home := Vector2(221 + 419*i, 369)
		var center := home + Vector2(trial.x * 0.23, 0)
		var radius := M.OUTER * 0.23
		var margin := M.CAPTURE - trial.x
		var accent := MINT if i == 0 else RED if i == 1 else HONEY
		var roll := deg_to_rad(trial.y)
		draw_circle(home, radius, Color("213743"))
		draw_circle(home, M.BORE * 0.23, INK)
		_line(home.x-166,home.y,home.x+166,home.y,LINE)
		_line(home.x,home.y-166,home.x,home.y+166,LINE)
		draw_circle(home, radius, ALLOY_TINT, false, 2.0, true)
		draw_circle(home, M.BORE*0.23, ALLOY_TINT, false, 2.0, true)
		draw_circle(home, M.CAPTURE*0.23, MINT, false, 1.2, true)
		draw_circle(home, 3.0, MINT)
		draw_circle(center, radius-9, HONEY, false, 2.0, true)
		for k in 8:
			var a := (k-2)*TAU/8.0
			draw_arc(home, radius-1, a-0.064, a+0.064, 10, ALLOY_TINT, 9.0, true)
			draw_arc(center, radius-16, a+roll-0.06, a+roll+0.06, 10, HONEY, 11.0, true)
		var top := Vector2.UP.rotated(roll)
		_arrow(home + Vector2.UP*166, home + Vector2.UP*145, MINT)
		_arrow(center + top*95, center + top*117, HONEY)
		draw_circle(center, 6, HONEY, false, 2, true)
		if i == 1:
			_arrow(home + Vector2(-14,0), center, RED)
		if i == 2:
			draw_arc(home, 80, -PI/2, -PI/2 + roll, 20, HONEY, 2.5, true)
		_text(home.x,563,["Centred", "Right offset", "Roll mismatch"][i],23,TEXT,true,HORIZONTAL_ALIGNMENT_CENTER)
		_text(home.x,592,["Marks coincide", "100 mm to the right", "Index rotated 15°"][i],17,MUTED,false,HORIZONTAL_ALIGNMENT_CENTER)
		_text(home.x,626,"Margin  %+.2f mm" % margin,18,accent,true,HORIZONTAL_ALIGNMENT_CENTER)
	_text(640,665,"Roll shifts the witness marks. The flight model uses lateral error and tilt for this geometric margin.",
		16,MUTED,false,HORIZONTAL_ALIGNMENT_CENTER)


const ALLOY_TINT := Color("9fb8c6")
var diagram_scale := 1.0
var half_gap := 0.0


func _xy(radial: float, axial: float, first: bool) -> Vector2:
	var x := (maxf(-164, axial) - half_gap) * (1 if first else -1)
	return Vector2(1086 + diagram_scale*x, 343 - diagram_scale*(radial - 525))


func _profile(points: Array, first: bool, color: Color) -> void:
	var outline := PackedVector2Array()
	for p in points:
		outline.append(_xy(p[0], p[1], first))
	draw_colored_polygon(outline, color)
	outline.append(outline[0])
	draw_polyline(outline, INK, 1.2, true)


func _section(q: Dictionary) -> void:
	half_gap = q.gap * 0.5
	diagram_scale = 318.0 / (328.0 + q.gap)
	for first in [true, false]:
		_profile([[431,-164],[515,-164],[515,0],[467,0],[467,-10],[449,-10],
			[449,0],[431,0]], first, Color("48606d"))
		_profile([[449,-10],[467,-10],[467,-2],[463,q.seal],[453,q.seal],[449,-2]], first, RED)
		_profile([[515,-164],[550,-164],[550,-118],[515,-105]], first, STEEL_TINT)
		var face := _xy(445,0,first)
		draw_dashed_line(Vector2(face.x,230), Vector2(face.x,450), ALLOY_TINT, 1, 4)
	_profile([[515,-105],[548,-105],[548,-24],[535,-8],[515,-8]], true, STEEL_TINT)
	_profile([[515,-50],[552,-50],[552,-18],[542,-8],[515,-8]], false, ALLOY_TINT)
	# Near cheek removed. The draw pad backs the pin during take-up.
	_profile([[545,-164],[562,-164],[562,-68],[618,-68],[618,-54],[545,-54]],
		true, Color("546971"))
	_profile([[564,-72-q.take],[612,-72-q.take],[612,-68],[564,-68]],true, MINT)
	var top: float = 616 - q.drop
	var n: float = q.nose
	_profile([[top-25,n-200],[top,n-200],[top,n-8],[top-8,n],[top-46,n],
		[top-51,n-5],[top-51,n-28],[top-25,n-28]], true, HONEY)
	if n - 170 > -160:
		draw_circle(_xy(603-q.drop,n-170,true),6.0*diagram_scale,INK,true,-1,true)
	if _phase() == 3:
		# Axial load through the rail, bridge, bearing face and receiver.
		var path := PackedVector2Array([_xy(602-q.drop,n-170,true), _xy(602-q.drop,n-14,true),
			_xy(544,n-14,true), _xy(544,-29,false), _xy(500,-29,false), _xy(500,-125,false)])
		draw_polyline(path, INK, 2.5, true)
		_arrow(path[-1], _xy(500,-155,false), INK)
		_arrow(_xy(477,-147,true), _xy(477,-35,true), MINT)
		_arrow(_xy(477,-147,false), _xy(477,-35,false), MINT)
	else:
		var a := _xy(top-10, n-36, true)
		if time < 2 or time > 10:
			var direction := 1 if time < 2 else -1
			for side in [-1,1]:
				var p := _xy(475,-90,side == 1)
				_arrow(p-Vector2(20*side*direction,0),p+Vector2(20*side*direction,0), MINT)
		else:
			# Follow the actual shoe stroke, including the short axial
			# reversal for take-up and the first movement of release.
			var next := M.at(time + 0.001)
			var direction := Vector2(next.nose - n, next.drop - q.drop).normalized()
			if direction.y:
				_arrow(a - direction * 30, a + direction * 8, TEXT)
			elif direction.x:
				_arrow(a - direction * 14, a + direction * 14, INK)


const STEEL_TINT := Color("66838e")


func _notes(q: Dictionary) -> void:
	var i := _phase()
	var lines: Array = [
		["Align both rim marks.", "Bring the free faces together."],
		["The paired seals compress.", "The steel lands meet at zero gap."],
		["Extend the eight bridges.", "Lower each hook behind the rim."],
		["Hooks carry axial tension.", "Face stops carry compression."],
		["Ease the hooks forward.", "Raise them before retracting."],
		["All eight hooks are stowed.", "The faces can move apart."],
	][i]
	_text(925,136,NAMES[i],32,TEXT,true)
	_text(925,170,lines[0],18,MUTED)
	_text(925,196,lines[1],18,MUTED)
	_section(q)
	for item in [[HONEY,928,"Hook"],[ALLOY_TINT,1031,"Rim"],[RED,1121,"Seal"]]:
		draw_circle(Vector2(item[1]+5,469),5,item[0],true,-1.0,true)
		_text(item[1]+20,475,item[2],16,MUTED)
	_line(925,498,1244,498)
	for k in 3:
		var measure: float = [q.gap, q.drop, q.take][k]
		_text(925,535+k*39,["Plane gap", "Hook descent", "Axial take-up"][k],17,MUTED)
		_text(1242,535+k*39,"%.1f mm" % measure,18,TEXT,true,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(925,636,1244,636)
	_text(925,664,"Bore  Ø862.5 mm     ·     Body  330 mm",16,MUTED)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	for r in [13, 21]:
		draw_arc(Vector2(53,43),r,-PI*0.7,PI*0.9,56,MINT,2.6,true)
	_line(33,51,44,47,MINT,3)
	_line(39,25,45,33,MINT,3)
	_text(94,53,"Haven 125",30,TEXT,true)
	_text(303,51,"Docking collar    /    Ø1,250 mm",18,MUTED)
	_line(32,85,1248,85)
	if comparison:
		_register()
	else:
		draw_texture_rect(backdrop,STAGE,false)
		draw_multiline(dots, Color(0.75,0.9,1.0,0.11), 1.5)
		draw_texture(stage.get_texture(),STAGE.position)
		_text(37,133,"Plover",19,TEXT,true)
		_text(37,159,"Active collar",16,HONEY)
		_text(849,603,"Beacon House",19,TEXT,true,HORIZONTAL_ALIGNMENT_RIGHT)
		_text(849,629,"Receiver",16,MINT,false,HORIZONTAL_ALIGNMENT_RIGHT)
		_text(37,657,"Drag to orbit    ·    Scroll to zoom",15,MUTED)
		_line(889,108,889,662)
		_notes(M.at(time))
	_line(32,687,1248,687)
	_line(179,713,1235,713,LINE,3)
	var x := 180 + 1054*time/M.DURATION
	_line(180,713,x,713,MINT,3)
	draw_circle(Vector2(x,713),7,MINT,true,-1,true)
	_text(88,777,"%.2f s" % time,15,MUTED,false,HORIZONTAL_ALIGNMENT_CENTER)
