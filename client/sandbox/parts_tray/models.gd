extends TextureRect
## A single transparent orthographic sheet for every visible tile. All
## models share the workshop meshes and paint. Only changed pages render.
const Assets = preload("res://client/studios/assets.gd")
var _sheet := SubViewport.new()
var _paint := ShaderMaterial.new()
var _actors: Array[MeshInstance3D] = []
var _meshes := {}
var _items := []
var _queued := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_sheet.own_world_3d = true
	_sheet.transparent_bg = true
	_sheet.gui_disable_input = true
	_sheet.size = Vector2i(size * 2.0)
	_sheet.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sheet)
	texture = _sheet.get_texture()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = size.y
	camera.position.z = size.y
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("e3edff")
	camera.environment.ambient_light_energy = 0.64
	_sheet.add_child(camera)
	camera.current = true
	_light(Vector3(-36, -34, 0), Color("fff4dc"), 1.55)
	_light(Vector3(-16, 138, 0), Color("c4e4ff"), 1.08)
	_paint.shader = Assets.FINISH
	_paint.set_shader_parameter("indoor", 1.0)


func _light(angles: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = energy
	_sheet.add_child(light)


func present(tiles: Array) -> void:
	_items = tiles
	if not _queued:
		_queued = true
		_refresh.call_deferred()


func _pose(actor: MeshInstance3D, tile: Button, shape: String) -> void:
	# Turn the open side of a nozzle, intake or collar towards the camera.
	var angles := Vector3(0.34, -0.54, -0.12)
	match shape:
		"engine", "thruster", "booster": angles = Vector3(-0.40, -0.55, -0.17)
		"jet", "intake": angles = Vector3(0.84, -0.46, -0.70)
		"ring", "port", "decoupler", "shield": angles = Vector3(0.77, -0.46, 0.24)
		"wing", "control", "panel": angles = Vector3(0.38, -0.34, 0.52)
		"fin": angles = Vector3(0.32, -1.33, 0.28)
	var view := Transform3D(Basis.from_euler(angles), Vector3.ZERO)
	var bounds := view * actor.get_aabb()
	var factor := minf((tile.size.x - 10) / bounds.size.x, (tile.size.y - 10) / bounds.size.y)
	var point := tile.get_rect().get_center() - position - size * 0.5
	view.basis = view.basis.scaled(Vector3.ONE * factor)
	view.origin = Vector3(point.x, -point.y, 0.0) - bounds.get_center() * factor
	actor.transform = view
	# During scene startup the one-shot render can precede the normal
	# transform flush, leaving every mesh at the origin.
	actor.force_update_transform()


func _refresh() -> void:
	_queued = false
	var library := Assets.new()
	var visible_meshes := {}
	for i in _items.size():
		if i >= _actors.size():
			var actor := MeshInstance3D.new()
			actor.material_override = _paint
			_sheet.add_child(actor)
			_actors.append(actor)
		var tile: Button = _items[i]
		var part: Dictionary = tile.part
		var model := _actors[i]
		model.visible = not part.is_empty()
		if not model.visible:
			model.mesh = null
			continue
		if not _meshes.has(part.id):
			_meshes[part.id] = library.mesh_for(part)
		model.mesh = _meshes[part.id]
		visible_meshes[part.id] = model.mesh
		_pose(model, tile, part.shape)
	_meshes = visible_meshes
	_sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
