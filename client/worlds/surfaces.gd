extends RefCounted
## Colors and sky projection are read-only views. The ephemeris supplies
## all translations before we convert the small final vectors to float32.
const System = preload("res://core/astrodynamics/system.gd")
const F = System.F
const ORDER := ["vela", "skein", "orra", "star"]
const WORK_LIGHT := Vector3(0.69, 0.59, 0.42)
static var _field: WeakRef


static func texture() -> ImageTexture:
	# The flight deck and all three charts share one seamless tile. Its
	# lifetime belongs to their materials and ends with the last viewport.
	if _field:
		var existing: ImageTexture = _field.get_ref()
		if existing:
			return existing
	var noise := FastNoiseLite.new()
	noise.seed = 368
	noise.frequency = 0.014
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.54
	var image := noise.get_seamless_image(512, 512)
	image.generate_mipmaps()
	var result := ImageTexture.create_from_image(image)
	_field = weakref(result)
	return result


static func at(craft) -> float:
	var launch: float = craft.reference.launch_epoch_s if craft.reference else 0.0
	return launch + craft.state.tick / float(craft.state.hz)


static func terrain(id: String) -> int:
	return maxi(0, ORDER.find(id))


static func light(id: String, clock_s: float, position_m: Array = []) -> Vector3:
	# The starter workshop has a permanent day key so the deck remains
	# readable. Away from Vela use the star's actual direction.
	if not id or id == "vela":
		return WORK_LIGHT.normalized()
	var offset: Array = System.state("star", clock_s, id).position_m
	if position_m:
		offset = F.add(offset, position_m, -1.0)
	return F.vector(offset).normalized() if F.norm(offset) > 0 else Vector3.UP


static func companion(material: ShaderMaterial, home: String, frame: Basis, eye_m: Array, epoch_s: float) -> void:
	var other := ""
	match home:
		"vela": other = "skein"
		"skein": other = "vela"
		_:
			material.set_shader_parameter("companion", Vector4.ZERO)
			return
	var offset := F.add(System.state(other, epoch_s, home).position_m, eye_m, -1.0)
	var distance := F.norm(offset)
	var ray := frame * F.vector(F.scale(offset, 1.0 / distance))
	var radius: float = System.BODIES[other].radius_m
	var spin := F.spin(F.IDENTITY, System.environment(other).rotation_rps, -epoch_s)
	material.set_shader_parameter("companion", Vector4(ray.x, ray.y, ray.z, radius / distance))
	material.set_shader_parameter("companion_world", terrain(other))
	material.set_shader_parameter("companion_fixed", F.basis(spin) * frame.transposed())
	material.set_shader_parameter("companion_sun", frame * F.vector(System.state("star", epoch_s, other).position_m).normalized())
