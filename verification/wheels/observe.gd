extends SceneTree
## Record solved states from stock rigid craft. No reference dynamics here.
const Craft := preload("res://core/rigid/craft.gd")
const VACUUM := {"mu": 0.0, "density_kg_m3": 0.0, "pressure_pa": 0.0, "surface": false}
const NEAR := [47.88671875, 0.0, 0.0]
const CYCLE := [0.5, 0.5, 0.5, 0.5]
const RATES := [0.25, -0.5, 0.125]


func _part(id: int, key: String, parent: int, p: Vector3, basis := Basis.IDENTITY) -> Dictionary:
	return {"id": id, "parent": parent, "part_id": key, "transform": Transform3D(basis, p)}


func _start(kind: String, hz: int) -> Craft:
	var parts := [_part(1, "bobbinet", 0, Vector3.ZERO)]
	var initial := {"environment": VACUUM, "hz": hz, "position_m": [0.0, 1800000.0, 0.0]}
	match kind:
		"jets":
			# Mirrored tanks keep the centre fixed as mass is consumed.
			parts.append(_part(2, "droplet_65", 1, Vector3.DOWN))
			parts.append(_part(3, "droplet_65", 1, Vector3.UP))
			parts.append(_part(4, "darter", 1, Vector3.FORWARD))
			parts.append(_part(5, "darter", 1, Vector3.BACK,
				Basis(Vector3.LEFT, Vector3.DOWN, Vector3.BACK)))
		"disabled":
			parts[0].enabled = false
		"split":
			parts.append(_part(2, "split_160", 1, Vector3.DOWN))
			parts.append(_part(3, "bobbinet", 2, 2 * Vector3.DOWN))
			# Keep the separation on y, away from the large x coordinate.
			initial.position_m = [1800000.0, 0.0, 0.0]
			initial.angular_rps = RATES
		"mixed", "oblique":
			initial.attitude_q = CYCLE
			initial.angular_rps = RATES
	var c := Craft.new()
	if not c.configure({"parts": parts}, initial):
		return null
	if kind == "jets" and (not c.stage().is_empty() or not c.command("throttle", 1.0)):
		return null
	# Validated initial conditions, including steady jets with no startup transient.
	var seed := c.snapshot()
	if kind != "disabled":
		seed.parts[0].wheel_nms = [8.0, -6.0, 4.0] if kind == "mixed" else NEAR
	if kind == "split":
		seed.parts[2].wheel_nms = [0.0, 0.0, 4.0]
	if kind == "jets":
		for part in seed.parts:
			if part.lit:
				part.spool = 1.0
	return c if c.restore(seed) else null


func _sample(c: Craft) -> Dictionary:
	var s := c.state
	# Export exact binary64 values. JSON's display precision can hide drift.
	var vectors := {"q": s.attitude_q, "w": s.angular_rps, "tensor": s.inertia_kg_m2,
		"h": s.wheel_nms, "torque": s.torque_nm, "p": s.position_m, "v": s.velocity_mps,
		"mass": [s.mass_kg], "impulse": [s.impulse_ns]}
	for part in s.parts:
		vectors[str(part.id)] = part.wheel_nms
	for key in vectors:
		var data := PackedByteArray()
		var vector: Array = vectors[key]
		data.resize(8 * vector.size())
		for i in vector.size():
			data.encode_double(8 * i, vector[i])
		vectors[key] = data.hex_encode()
	return {"tick": s.tick, "hz": s.hz, "full": s.wheel_saturated, "vectors": vectors}


func _read(c: Craft, stick: Vector3) -> Dictionary:
	if not c.command("pitch", stick.x) or not c.command("roll", stick.y) or not c.command("yaw", stick.z):
		return {}
	var before := c.state.duplicate(true)
	if not c.advance(0.0) or c.state != before or before.density_kg_m3 != 0.0 or before.contact_count:
		return {}
	return _sample(c)


func _tick(c: Craft, stick: Vector3) -> Array:
	var before := _read(c, stick)
	var copy := Craft.new()
	if not before or not copy.restore(bytes_to_var(var_to_bytes(c.snapshot()))) or copy.state != c.state:
		return []
	var next: int = c.state.tick + 1
	if not c.advance_to_tick(next) or not copy.advance_to_tick(next) or c.state != copy.state:
		return []
	return [before, _sample(c)]


func _trial(kind: String, hz := 64) -> Array:
	var c := _start(kind, hz)
	if not c:
		return []
	match kind:
		"split":
			var before := _sample(c)
			var pieces := c.stage()
			if pieces.size() != 1:
				return []
			return [before, _tick(c, Vector3.RIGHT), _tick(pieces[0], Vector3.LEFT)]
		"oblique":
			return _tick(c, Vector3(-0.75, 0.5, 0.25))
		"mixed":
			var steps := []
			for i in range(int(hz / 16.0)):
				steps.append(_tick(c, Vector3(-1.0, 1.0, 0.5)))
			return steps
	var toward := _tick(c, Vector3.LEFT)
	var tangent := _read(c, Vector3(-0.5, 0.5, 0.25))
	var away := _tick(c, Vector3.RIGHT)
	return [toward, tangent, away, _tick(c, Vector3.ZERO)]


func _initialize() -> void:
	var results := {}
	for kind in ["free", "jets", "disabled", "oblique", "split"]:
		results[kind] = _trial(kind)
	for hz in [64, 128, 256]:
		results[str(hz)] = _trial("mixed", hz)
	for key in results:
		if results[key].is_empty() or results[key].has([]) or results[key].has({}):
			printerr("Failed to configure, read, advance or replay ", key)
			quit(1)
			return
	# Running the observer directly must leave an existing checkout untouched.
	print("WHEELS ", JSON.stringify(results))
	quit(0)
