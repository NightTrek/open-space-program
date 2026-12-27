extends Control
## The inspector is a separate stage. It never sends commands to the aircraft.
const Gear := preload("res://tools/art/landing_gear/gear.gd")
const WHITE := Color("f2f5f2")
const MUTED := Color("bfced4")
const GREEN := Color("99ecd8")
const GOLD := Color("ffca72")
const LINE := Color("95bbcb69")
const VIEWS := ["deployed", "loaded", "sweep", "stowed", "port", "starboard", "close"]
const TITLES := ["Deployed", "Under load", "Folding aft", "Stowed", "Port turn", "Starboard turn", "Detail"]
var leg := Gear.new()
var camera := Camera3D.new()
var backdrop := MeshInstance3D.new()
var shade := MeshInstance3D.new()
var view := 0
var azimuth := 32.0
var elevation := 12.0
var zoom := 1.0
var time := 0.0
var playing := false
var captions := true
var guides := true
var stroke := 0.0
var steer := 0.0
var fold := 0.0


func _lamp(at: Vector3, tint: Color, energy: float, shadows := false) -> void:
	var light := DirectionalLight3D.new()
	add_child(light)
	light.look_at_from_position(at, Vector3.ZERO)
	light.light_color = tint
	light.light_energy = energy
	light.shadow_enabled = shadows
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 7.0
	light.shadow_bias = 0.07
	light.shadow_normal_bias = 0.6


func _wash(node: MeshInstance3D, colors: PackedColorArray, center: Vector2, extent: float) -> void:
	var map := GradientTexture2D.new()
	map.width = 1024
	map.height = 768
	map.gradient = Gradient.new()
	map.gradient.set_color(0, colors[0])
	map.gradient.set_color(1, colors[2])
	map.gradient.add_point(0.48, colors[1])
	map.fill = GradientTexture2D.FILL_RADIAL
	map.fill_from = center
	map.fill_to = center + Vector2(0,extent)
	var finish := StandardMaterial3D.new()
	finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish.albedo_texture = map
	if colors[-1].a < 1:
		finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	node.material_override = finish
	node.mesh = QuadMesh.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _ready() -> void:
	size = Vector2(1280,800)
	add_child(leg)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.02
	camera.far = 10.0
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("bbd1e3")
	camera.environment.ambient_light_energy = 0.45
	camera.add_child(backdrop)
	backdrop.position.z = -6
	_wash(backdrop, [Color("435867"), Color("2b404d"), Color("111c26")], Vector2(0.65,0.44), 0.64)
	add_child(shade)
	_wash(shade, [Color("071019f2"), Color("08152170"), Color("0a101800")], Vector2(0.5,0.5), 0.5)
	shade.rotation.x = -PI*0.5
	shade.scale = Vector3(0.42,0.61,1)
	_lamp(Vector3(3.3,4.0,2.0), Color("fff1de"), 0.86, true)
	_lamp(Vector3(0.9,0.3,-2.8), Color("bcdbef"), 0.35)
	_lamp(Vector3(-2.3,1.8,-0.1), Color("aadafd"), 1.05)
	preset(0)


func preset(index: int) -> void:
	view = index
	playing = false
	captions = view != 6
	guides = true
	zoom = 1.0
	azimuth = [33.0, 43.0, 8.0, 12.0, 90.0, 90.0, 36.0][view]
	elevation = [12.0, 13.0, 3.0, 25.0, 53.0, 53.0, 9.0][view]
	stroke = leg.travel*0.5 if view == 1 else 0.0
	steer = [0.0, 12.0, 0.0, 0.0, -Gear.THROW, Gear.THROW, 0.0][view]
	fold = 45.0 if view == 2 else (90.0 if view == 3 else 0.0)
	_refresh()


func _refresh() -> void:
	leg.pose(stroke, steer, fold)
	shade.visible = fold == 0.0 and elevation > 0.0
	shade.position.y = -(leg.length+leg.radius) + stroke - 0.003
	shade.rotation.y = -deg_to_rad(steer)
	var tuck := smoothstep(55.0,90.0,fold)
	var center := leg.swing.basis * Vector3(0,-0.485+stroke*0.5,0)
	center = center.lerp(Gear.BAY.get_center(), tuck)
	var span := lerpf(1.50, 1.38, tuck)
	if view == 6:
		span = 0.948
		center.y = -0.620
	var a := deg_to_rad(azimuth)
	var e := deg_to_rad(elevation)
	var eye := Vector3(cos(a)*cos(e),sin(e),sin(a)*cos(e))
	camera.size = span / zoom
	camera.look_at_from_position(center+eye*4, center)
	if captions:
		camera.position -= camera.basis.x * camera.size*0.183
	backdrop.scale = Vector3(camera.size*1.61,camera.size*1.01,1)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		azimuth += event.relative.x*0.38
		elevation = clampf(elevation+event.relative.y*0.38,-80,80)
		guides = false
	elif event is InputEventMouseButton and event.pressed:
		if event.double_click:
			preset(view)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom *= 1.09
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom /= 1.09
		else:
			return
		zoom = clampf(zoom,0.6,2.8)
		guides = false
	elif event is InputEventKey and event.pressed:
		if event.keycode >= KEY_1 and event.keycode <= KEY_7:
			preset(event.keycode-KEY_1)
			return
		match event.keycode:
			KEY_ESCAPE: get_tree().quit()
			KEY_SPACE:
				if event.echo:
					return
				if not playing:
					preset(0)
					time = 0.0
				playing = not playing
			KEY_H:
				if not event.echo:
					captions = not captions
			KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
				playing = false
				fold = 0.0
				view = 0
				if event.keycode in [KEY_UP, KEY_DOWN]:
					stroke = clampf(stroke+(0.01 if event.keycode == KEY_UP else -0.01),0,leg.travel)
				else:
					steer = clampf(steer+(2 if event.keycode == KEY_RIGHT else -2),-Gear.THROW,Gear.THROW)
			_: return
	else:
		return
	_refresh()


func _process(delta: float) -> void:
	if not playing:
		return
	time = fmod(time+delta,12.0)
	stroke = leg.travel*0.5*(smoothstep(0,1,time)-smoothstep(5,6,time))
	steer = Gear.THROW*(smoothstep(1,2,time)-2*smoothstep(2,4,time)+smoothstep(4,5,time))
	fold = 90.0*(smoothstep(6,8,time)-smoothstep(9,11,time))
	view = 3 if fold == 90 else (2 if fold > 0 else (1 if stroke > 0 else 0))
	_refresh()


func _type(at: Vector2, words: String, points := 16, color := WHITE) -> void:
	draw_string(ThemeDB.fallback_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)


func _point(p: Vector3) -> Vector2:
	return camera.unproject_position(p)


func _tag(p: Vector3, y: float, text: String) -> void:
	var a := _point(p)
	var b := Vector2(1054,y)
	draw_polyline([a, b-Vector2(31,0), b], Color("deeef0bb"), 1.1, true)
	draw_circle(a,5, Color("163244"))
	draw_circle(a,3, GREEN)
	_type(b+Vector2(9,6),text,16)


func _arrow(a: Vector2, b: Vector2) -> void:
	var d := a.direction_to(b)
	var side := d.orthogonal()*5
	draw_line(a,b-d*8,GOLD,2.5,true)
	draw_colored_polygon([b,b-d*12+side,b-d*12-side],GOLD)


func _route() -> void:
	var axle := leg.axle.global_position
	if view == 3:
		var corners := PackedVector2Array()
		for i in 8:
			corners.append(_point(Gear.BAY.get_endpoint(i)))
		var hull := Geometry2D.convex_hull(corners)
		for i in range(1,hull.size()):
			draw_dashed_line(hull[i-1],hull[i],GOLD,1.4,8.0)
		_type(Vector2(62,559), "Proposed clear bay", 16, GOLD)
		_type(Vector2(62,584), "380 × 560 × 1360 mm", 15, MUTED)
	elif view == 2:
		var prior := Vector2.ZERO
		for i in 46:
			var angle := -deg_to_rad(2*i)
			var p := _point(Vector3.DOWN.rotated(Vector3.RIGHT,angle)*leg.length)
			if i and i%2 and maxf(prior.y,p.y) < 700:
				draw_line(prior,p,GOLD,1.7,true)
			prior = p
		draw_circle(_point(Vector3.ZERO), 5, GOLD)
		draw_circle(_point(axle), 6, GOLD)
		_type(Vector2(62,559), "Axle path   ·   790 mm radius", 16, GOLD)
	elif view in [4,5]:
		var foot := axle-Vector3.UP*leg.radius
		var a := _point(foot)
		draw_dashed_line(a, _point(foot+Vector3.FORWARD*0.6), MUTED, 1.5, 6)
		_arrow(a, _point(foot+leg.steering.global_basis*Vector3.FORWARD*0.60))
		_type(Vector2(62,559), "Rolling direction", 16, GOLD)
	elif view == 1:
		var path := [_point(axle-Vector3.UP*leg.radius), _point(axle+leg.axle.global_basis.y*0.14),
			_point(leg.fork.to_global(Vector3(0.121,0.210,0.040))), _point(leg.crown.global_position),
			_point(Vector3.ZERO)]
		draw_polyline(path, Color("0d212d"), 6, true)
		for i in range(1,path.size()):
			_arrow(path[i-1],path[i])
		_type(Vector2(62,559), "Contact to trunnion", 16, GOLD)
	elif view == 0:
		_tag(Vector3(0.17,0,0),134,"Trunnion")
		_tag(leg.gland.global_position,235,"Wiper seal")
		_tag(leg.knee.global_position,343,"Torque links")
		_tag(axle+Vector3.RIGHT*0.17,535,"Axle cartridge")


func _draw() -> void:
	if not captions:
		return
	draw_line(Vector2(62,79),Vector2(101,79),GREEN,4)
	_type(Vector2(117,84),"AIRFRAME   /   SWIFT",15,GREEN)
	_type(Vector2(60,153),"Nose gear",46)
	_type(Vector2(62,192),TITLES[view],24,MUTED)
	var rows := [["Compression","%.0f mm" % (stroke*1000)],["Steering","%+.0f°" % steer if steer else "0°"],
		["Retraction","%.0f°" % fold], ["Spring force","%.2f kN" % (stroke*Gear.STOCK.gear.spring_n_m/1000)]]
	for i in rows.size():
		var y := 276 + 54*i
		draw_line(Vector2(62,y-33),Vector2(344,y-33),LINE,1)
		_type(Vector2(62,y),rows[i][0],17,MUTED)
		_type(Vector2(245,y),rows[i][1],18)
	_type(Vector2(62,484),"500 mm wheel   ·   160 mm travel",16,MUTED)
	_type(Vector2(62,511),"Static spring estimate",15,MUTED)
	var end := 62 + 0.25*800/camera.size
	draw_line(Vector2(62,636),Vector2(end,636),WHITE,2)
	for x in [62,end]:
		draw_line(Vector2(x,630),Vector2(x,642),WHITE,2)
	_type(Vector2(62,622),"250 mm",14)
	if guides:
		_route()
	draw_line(Vector2(62,712),Vector2(1218,712),LINE,1)
	_type(Vector2(62,754),"1–7   Views       Space   Cycle       ← →   Steer       ↑ ↓   Stroke       Drag   Orbit       Wheel   Zoom       H   Labels",16,MUTED)
