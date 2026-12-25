extends RefCounted
## A second framing of one released assembly. Copy immutable mesh resources
## only. Tracking never changes a vehicle, active crew or selected vessel.

var id := 0
var _root: MeshInstance3D
var _canopy: MeshInstance3D
var _height := 0.0
var _r := 0.0
var _bearing := 0.0
var _base := 0.0


func clear() -> void:
	if _root:
		_root.free()
		_canopy.free()
	id = 0


func _build(host: Control, f: Dictionary) -> void:
	clear()
	id = int(f.id)
	_root = MeshInstance3D.new()
	_root.name = "TrackedHardware"
	_root.material_override = host._paint
	host._world.add_child(_root)
	_canopy = MeshInstance3D.new()
	_canopy.mesh = host.chute.mesh
	_canopy.material_override = host._paint
	host._world.add_child(_canopy)
	if f.kit_id:
		var kit: Dictionary = host.rig.kits[int(f.kit_id)]
		_root.mesh = kit.node.mesh
		_r = kit.part.radius_m
		_height = kit.part.height_m
		_bearing = kit.part.angle_rad
		_base = 0.0
	else:
		var i := int(f.stage_index)
		var stage: MeshInstance3D = host.stages[i]
		_root.mesh = stage.mesh
		_r = host._radii[i]
		_height = host._starts[i + 1] - host._starts[i]
		_bearing = 0.0
		_base = 0.5 * _height
		if host.assembled:
			host.rig.attach_visible(_root, i, host._state)


func present(host: Control, f: Dictionary) -> bool:
	if f.stage_index >= host.stages.size() or (f.kit_id and not host.rig.kits.has(int(f.kit_id))):
		return false
	if id != f.id:
		_build(host, f)
	host.rocket.hide()
	host.vapor.hide()
	host.deck.hide()
	for stage in host.stages:
		stage.hide()
	for kit in host.rig.kits.values():
		kit.node.hide()
	var contact: bool = f.phase in ["landed", "crashed"]
	var water: bool = contact and f.primary == "vela"
	var canopy := 0.0 if contact else sqrt(f.chute_area_m2 * f.chute_fraction / PI)
	var size := maxf(_height, 2.6 * _r)
	var span := size + 2.08 * canopy
	var yaw := Basis(Vector3.UP, _bearing)
	var lean := -deg_to_rad(f.pitch_deg) if not contact else (1.39 if f.phase == "crashed" else 0.41)
	if canopy > 0.0:
		lean *= 1.0 - sqrt(f.chute_fraction)
	_root.basis = Basis(Vector3.BACK, lean) * yaw
	_root.position = -_root.basis.y * _base - Vector3.UP * canopy * 1.04
	if not f.kit_id and not host.assembled:
		_root.scale = Vector3.ONE * _r
	_canopy.visible = canopy > 0.0
	if _canopy.visible:
		_canopy.scale = Vector3.ONE * canopy
		_canopy.position = Vector3.UP * (0.5 * size + 0.44 * canopy)
	host.wake.visible = water
	host._paint.set_shader_parameter("splash", water)
	if water:
		host.wake.position.y = -0.23 * _height if f.phase == "landed" else 0.0
		host.wake.scale = Vector3.ONE * maxf(_r, 0.36 * size)
		host.wake.material_override.set_shader_parameter("clock_s", host._state.fragment_epoch_s)
		host._paint.set_shader_parameter("waterline", host.wake.position.y)
	var epoch: float = host._state.fragment_epoch_s
	host._position_camera(span, f.altitude_m, epoch)
	var remote := 0 if f.primary == "vela" else (1 if f.primary == "skein" else 2)
	host._sky.set_shader_parameter("remote", remote)
	host._sky.set_shader_parameter("turn", f.angle_rad)
	host._scene.render_target_update_mode = SubViewport.UPDATE_ONCE
	return true
