extends Control
## Body boresight in amber and velocity over rotating ground in cyan. Hide
## indications outside the glass instead of moving a cue to a false bearing.

const G = preload("res://client/flight_art/geometry.gd")
const F = preload("res://core/rigid/frame.gd")
const EDGE := Color("07192b")
const LIME := Color("73fff0")
const AMBER := Color("ffbf64")
const GLASS := Rect2(330,112,580,403)
var bezel: MeshInstance3D
var marker := Vector2.INF
var _nose := Vector2.INF


func build(camera: Camera3D) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var trim := G.new()
	# Glass bow, seal, overlapping riveted plates and fasteners.
	for side in [-1,1]:
		var points := [
			Vector3(side*408,-222,-822),Vector3(side*354,5,-840),Vector3(side*317,187,-853),
			Vector3(side*254,247,-863),Vector3(side*138,280,-869),Vector3(0,291,-873)]
		for i in range(1,points.size()):
			var a: Vector3 = points[i-1]
			var b: Vector3 = points[i]
			trim.strut(a,b,24.0,G.GASKET)
			trim.strut(a+Vector3.BACK*14,b+Vector3.BACK*14,13.4,G.DARK)
			trim.strut(a+Vector3.BACK*20,b+Vector3.BACK*20,3.8,G.STEEL)
			for j in 3:
				var pos := a.lerp(b,0.12+j*0.32)+Vector3.BACK*21
				trim.box(pos,Vector3(8,8,2),G.GASKET)
				trim.box(pos+Vector3.BACK*1.7,Vector3(4,4,2),G.METAL)
		trim.strut(points[2]+Vector3(0,-25,0),points[2]+Vector3(-side*20,32,0),19,G.DARK)
		trim.strut(points[2]+Vector3(0,-25,14),points[2]+Vector3(-side*20,32,14),3,G.ORANGE)
		trim.strut(points[1],Vector3(570,182,-714)*Vector3(side,1,1),20,G.GASKET)
		var lower := Vector3(199*side,-211,-835)
		trim.strut(lower,lower+Vector3(side*184,4,-18),35,G.GASKET)
		trim.strut(lower+Vector3(0,16,13),lower+Vector3(side*184,20,-5),6,G.STEEL)
		for j in 5:
			var p := lower+Vector3((19+16*j)*side,1,23)
			trim.box(p,Vector3(12,9,5),G.DARK)
			trim.box(p+Vector3.BACK*3.0,Vector3(9,4,2),G.AQUA if j<3 else G.GASKET)
	trim.box(Vector3(0,-352,-842),Vector3(1710,254,83),G.GASKET)
	trim.box(Vector3(0,-219,-819),Vector3(412,36,23),G.DARK)
	trim.box(Vector3(0,-196,-818),Vector3(407,10,26),G.GASKET)
	trim.box(Vector3(0,-192,-800),Vector3(140,12,25),G.GASKET)
	for side in [-1,1]:
		trim.box(Vector3(side*42,-189,-786),Vector3(14,3,4),G.GOLD)
		trim.box(Vector3(side*179,-212,-797),Vector3(10,11,6),G.STEEL)
	trim.box(Vector3(0,-189,-786),Vector3(5,3,4),G.LAMP)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.roughness = 0.59
	finish.metallic = 0.29
	bezel = trim.finish("Visor",finish)
	bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(bezel)
	set_active(false)


func set_active(on: bool) -> void:
	visible = on
	bezel.visible = on


func sync(camera: Camera3D, s: Dictionary, frame: Basis, nose: Vector3, offset: Vector2) -> void:
	var focal: float = camera.get_viewport().get_visible_rect().size.y*0.5/tan(deg_to_rad(camera.fov)*0.5)
	var k := 0.658 / focal
	bezel.scale = Vector3(k,k,0.658/850.0)
	var spin := F.cross(s.environment.rotation_rps,s.position_m)
	var velocity := frame*F.vector(F.add(s.velocity_mps,spin,-1.0))
	_nose = _project(camera,nose,offset)
	marker = _project(camera,velocity,offset)
	queue_redraw()


func _project(camera: Camera3D, direction: Vector3, offset: Vector2) -> Vector2:
	if direction.is_zero_approx() or camera.basis.z.dot(direction) >= 0.0:
		return Vector2.INF
	return camera.unproject_position(camera.position+direction.normalized()) - offset


func _draw() -> void:
	if GLASS.has_point(_nose):
		var cue := PackedVector2Array()
		for q in [Vector2(-27,0),Vector2(-13,0),Vector2(-7,6),Vector2.ZERO,Vector2(7,6),Vector2(13,0),Vector2(27,0)]:
			cue.append(_nose+q)
		draw_polyline(cue,EDGE,4.0,true)
		draw_polyline(cue,AMBER,1.8,true)
	if GLASS.has_point(marker):
		for color in [EDGE,LIME]:
			var stroke := 4.1 if color == EDGE else 1.85
			draw_arc(marker,9.0,0.0,TAU,32,color,stroke,true)
			for axis in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
				draw_line(marker+9.0*axis,marker+20*axis,color,stroke,true)
