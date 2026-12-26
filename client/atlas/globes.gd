extends Control
## Body positions have already been projected in binary64. Sort their
## depths first, then render unit meshes in a compact camera-relative space.
const F = preload("res://core/rigid/frame.gd")
const Surfaces = preload("res://client/worlds/surfaces.gd")
const ORDER := Surfaces.ORDER
const COLORS := {"vela": Color("44bafd"), "skein": Color("ecd2af"),
	"orra": Color("f99660"), "star": Color("ffbf64")}
var _camera := Camera3D.new()
var _viewport := SubViewport.new()
var _spheres := {}
var _sky := ShaderMaterial.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var texture := Surfaces.texture()
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.size = size
	_sky.shader = preload("res://client/atlas/space.gdshader")
	_sky.set_shader_parameter("grain", texture)
	_sky.set_shader_parameter("canvas", size)
	bg.material = _sky
	add_child(bg)
	var mount := SubViewportContainer.new()
	mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mount.size = size
	add_child(mount)
	_viewport.size = Vector2i(size)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	mount.add_child(_viewport)
	_viewport.add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.current = true
	_camera.position.z = 10.0
	_camera.far = 20.0
	for i in ORDER.size():
		var body := MeshInstance3D.new()
		var shape := SphereMesh.new()
		shape.radius = 1.0
		shape.height = 2.0
		shape.radial_segments = 120
		shape.rings = 64
		body.mesh = shape
		var material := ShaderMaterial.new()
		material.shader = preload("res://client/worlds/globe.gdshader")
		material.set_shader_parameter("world", i)
		material.set_shader_parameter("weather", texture)
		body.material_override = material
		_viewport.add_child(body)
		_spheres[ORDER[i]] = body
	visibility_changed.connect(_refresh)


func _refresh() -> void:
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED


func project(bodies: Array, basis: Basis, spin: Vector2, center: Vector2) -> void:
	var scale_px := size.y
	var main := {}
	for sphere in _spheres.values():
		sphere.visible = false
	for body in bodies:
		if body.radius > 1.0 and body.inside:
			if not main or body.radius > main.radius:
				main = body
				scale_px = maxf(size.y, 2.0 * body.radius)
	_sky.set_shader_parameter("turn", spin * 91.0)
	_sky.set_shader_parameter("centre", center)
	_sky.set_shader_parameter("glow", Vector4.ZERO)
	if main:
		_sky.set_shader_parameter("glow", Vector4(main.at.x, main.at.y, main.radius, 1.0))
		var tint: Color = COLORS[main.id]
		_sky.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_camera.size = size.y / scale_px
	for i in bodies.size():
		var body: Dictionary = bodies[i]
		var mesh: MeshInstance3D = _spheres[body.id]
		if not body.inside or body.radius < 1.0:
			continue
		mesh.visible = true
		var offset: Vector2 = body.at - size * 0.5
		mesh.transform = Transform3D(basis.transposed().scaled(Vector3.ONE * (body.radius / scale_px)),
			Vector3(offset.x / scale_px, -offset.y / scale_px, i))
		var material: ShaderMaterial = mesh.material_override
		material.set_shader_parameter("sun", F.vector(body.sun))
		material.set_shader_parameter("to_fixed", body.fixed)
	_refresh()
