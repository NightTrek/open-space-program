extends RefCounted
## Body-centred inertial frames. The range has +Y at zero longitude, east
## along -Z and north along -X. Only the origin translates between frames.
const F = preload("res://core/rigid/frame.gd")
const Orbit = preload("res://core/rigid/orbit.gd")
const BODIES := preload("res://core/flight/bodies.gd").ALL
const EPS := preload("res://core/flight/escape.gd").EPS


static func environment(id: String) -> Dictionary:
	if not BODIES.has(id):
		return {}
	var b: Dictionary = BODIES[id]
	var values := {"mu": b.mu, "radius_m": b.radius_m}
	if id != "vela":
		values.density_kg_m3 = 0.0
		values.pressure_pa = 0.0
	return Orbit.environment(values)


static func primary(env: Dictionary) -> String:
	for id in BODIES:
		if env.get("mu") == BODIES[id].mu and env.get("radius_m") == BODIES[id].radius_m:
			return id
	return ""


static func sphere(id: String) -> float:
	var b: Dictionary = BODIES.get(id, {})
	if not b:
		return NAN
	return b.orbit_m * pow(b.mu / BODIES[b.parent].mu, 0.4) if b.parent else INF


static func rate(id: String) -> float:
	var b: Dictionary = BODIES[id]
	return sqrt(BODIES[b.parent].mu / b.orbit_m) / b.orbit_m if b.parent else 0.0


static func local(id: String, epoch_s: float) -> Dictionary:
	var b: Dictionary = BODIES[id]
	var n := rate(id)
	var phase: float = b.phase + n * fmod(epoch_s, TAU / n) if n else 0.0
	var y: float = b.orbit_m * cos(phase)
	var z: float = -b.orbit_m * sin(phase)
	return {"position_m": [0.0, y, z], "velocity_mps": [0.0, n * z, -n * y]}


static func state(id: String, epoch_s: float, frame := "star") -> Dictionary:
	if not BODIES.has(id) or not BODIES.has(frame) or not is_finite(epoch_s):
		return {}
	if id == frame:
		return {"position_m": F.ZERO.duplicate(), "velocity_mps": F.ZERO.duplicate()}
	if BODIES[id].parent == frame:
		return local(id, epoch_s)
	if BODIES[frame].parent == id:
		var inward := local(frame, epoch_s)
		return {"position_m": F.scale(inward.position_m, -1.0), "velocity_mps": F.scale(inward.velocity_mps, -1.0)}
	var p := F.ZERO.duplicate()
	var v := F.ZERO.duplicate()
	# Cancel common ancestors before summing. A sub-metre offset from a
	# moon should never travel through a heliocentric vector and back.
	var terms := {}
	var body := id
	while BODIES[body].parent:
		terms[body] = 1.0
		body = BODIES[body].parent
	body = frame
	while BODIES[body].parent:
		terms[body] = terms.get(body, 0.0) - 1.0
		body = BODIES[body].parent
	for key in terms:
		if terms[key] != 0.0:
			var d := local(key, epoch_s)
			p = F.add(p, d.position_m, terms[key])
			v = F.add(v, d.velocity_mps, terms[key])
	return {"position_m": p, "velocity_mps": v}


static func convert(p: Array, v: Array, source: String, destination_id: String, epoch_s: float) -> Dictionary:
	if not F.valid(p) or not F.valid(v):
		return {}
	var offset := state(source, epoch_s, destination_id)
	if not offset:
		return {}
	return {"position_m": F.add(p, offset.position_m), "velocity_mps": F.add(v, offset.velocity_mps)}


# The uncertainty is numerical, proportional to the scale of the translation.
# Resolve ties by the direction of relative motion to avoid edge chatter.
static func uncertainty(id: String) -> float:
	return 32.0 * EPS * BODIES[id].orbit_m


static func destination(p: Array, v: Array, source: String, epoch_s: float) -> String:
	if not BODIES.has(source) or not F.valid(p) or not F.valid(v) or not is_finite(epoch_s):
		return ""
	var r := F.norm(p)
	var parent: String = BODIES[source].parent
	if parent:
		var outer := sphere(source)
		var slack := uncertainty(source)
		if r > outer + slack or (r >= outer - slack and F.dot(p, v) > 0.0):
			return parent
	for id in BODIES:
		if BODIES[id].parent != source:
			continue
		var limit := sphere(id)
		var slack := uncertainty(id)
		if absf(r - BODIES[id].orbit_m) > limit + slack:
			continue
		var moon := local(id, epoch_s)
		var d := F.add(p, moon.position_m, -1.0)
		var distance := F.norm(d)
		if distance < limit - slack or (distance <= limit + slack and F.dot(d, F.add(v, moon.velocity_mps, -1.0)) < 0.0):
			return id
	return source
