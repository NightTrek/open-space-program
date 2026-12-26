extends RefCounted
## Translate a stable site identity into trusted runtime data. The range
## stores only the key. Neither a saved file nor the workshop UI supplies
## atmospheric parameters, surface gravity or starting position.
const System = preload("res://core/astrodynamics/system.gd")
const HOME := {"system_id": "vela", "version": 1, "body_id": "vela"}


## The primary can be a body without a launch surface, including the star.
static func frame_environment(key: Variant) -> Dictionary:
	if not key is Dictionary or key.size() != HOME.size() or key.get("system_id") != HOME.system_id \
			or not System.F.whole(key.get("version")) or key.version != HOME.version \
			or not key.get("body_id") is String:
		return {}
	return System.environment(key.body_id)


static func environment(key: Variant) -> Dictionary:
	var env := frame_environment(key)
	if not env or not System.BODIES[key.body_id].parent:
		return {}
	return env if env.get("surface", false) else {}


static func describe(key: Variant) -> Dictionary:
	var env := environment(key)
	if not env:
		return {}
	var g: float = env.mu / (env.radius_m * env.radius_m)
	return {"key": key.duplicate(true), "label": key.body_id.capitalize(),
		"gravity_mps2": g, "pressure_pa": env.pressure_pa, "density_kg_m3": env.density_kg_m3}


static func sites() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for id in System.BODIES:
		var key := HOME.duplicate()
		key.body_id = id
		var descriptor := describe(key)
		if descriptor:
			options.append(descriptor)
	return options
