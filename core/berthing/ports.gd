extends RefCounted
## Double precision, planet-centred poses. A collar's local +Y points
## out of the free face, +X is right and +Z is dorsal.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const X := [1.0, 0.0, 0.0]
const Y := [0.0, 1.0, 0.0]
const Z := [0.0, 0.0, 1.0]
const FLIP := [0.0, 0.0, 1.0, 0.0]


static func compose(a: Array, b: Array) -> Array:
	var v := F.add(F.add(F.cross(a, b), a, b[3]), b, a[3])
	v.append(a[3] * b[3] - F.dot(a, b))
	return F.unit(v)


static func angle_vector(q: Array) -> Array:
	var length := F.norm(q)
	if length == 0.0:
		return F.ZERO.duplicate()
	var factor := 2.0 * atan2(length, absf(q[3])) / length
	return F.scale(q, -factor if q[3] < 0.0 else factor)


static func fittings(craft: Craft) -> Array:
	var mounted := {}
	for r in craft.state.parts:
		if r.parent:
			mounted[[r.parent, r.port]] = true
			mounted[[r.id, r.mate]] = true
	var out := []
	for a in craft._rows.values():
		var r: Dictionary = a.r
		var d: Dictionary = a.d
		if d.shape != "port" or not r.enabled:
			continue
		var reversed := mounted.has([r.id, "top"])
		if reversed and mounted.has([r.id, "bottom"]):
			continue
		var q: Array = compose(r.q, FLIP) if reversed else r.q.duplicate()
		var face := F.add(r.p_m, F.rotate(q, Y), 0.5 * d.length_m)
		out.append({"id": r.id, "name": d.name, "position_m": face, "rotation": q, "radius_m": d.radius_m,
			"capture_m": d.specs.capture_m, "axial_n": d.specs.axial_n, "side": "bottom" if reversed else "top"})
	return out


static func choose(craft: Craft, id: int) -> Dictionary:
	for part in fittings(craft):
		if id == 0 or part.id == id:
			return part
	return {}


static func face(s: Dictionary, local: Dictionary) -> Dictionary:
	var q := compose(s.attitude_q, local.rotation)
	var arm := F.add(local.position_m, s.com_m, -1.0)
	var out := local.duplicate(true)
	out.center_m = s.position_m.duplicate()
	out.arm = F.rotate(s.attitude_q, arm)
	out.position_m = F.add(s.position_m, out.arm)
	out.velocity_mps = F.add(s.velocity_mps, F.rotate(s.attitude_q, F.cross(s.angular_rps, arm)))
	out.angular_rps = F.rotate(s.attitude_q, s.angular_rps)
	out.rotation = q
	out.normal = F.rotate(q, Y)
	out.right = F.rotate(q, X)
	out.up = F.rotate(q, Z)
	return out


static func relative(a: Dictionary, b: Dictionary) -> Dictionary:
	var delta := F.add(a.position_m, b.position_m, -1.0)
	var velocity := F.add(a.velocity_mps, b.velocity_mps, -1.0)
	var local := F.add(velocity, F.cross(b.angular_rps, delta), -1.0)
	var x := -F.dot(delta, b.right)
	var z := F.dot(delta, b.up)
	var alignment := atan2(F.norm(F.cross(a.normal, b.normal)), -F.dot(a.normal, b.normal))
	var goal := compose(b.rotation, FLIP)
	var error := angle_vector(compose(F.conjugate(goal), a.rotation))
	return {"a": a, "b": b, "goal": goal, "distance_m": F.norm(delta), "gap_m": F.dot(delta, b.normal),
		"right_m": x, "up_m": z, "lateral_m": sqrt(x * x + z * z), "speed_mps": F.norm(velocity),
		"closure_mps": -F.dot(local, b.normal), "right_mps": -F.dot(local, b.right), "up_mps": F.dot(local, b.up),
		"alignment_deg": rad_to_deg(alignment), "pitch_deg": rad_to_deg(error[0]), "roll_deg": rad_to_deg(error[1]),
		"yaw_deg": -rad_to_deg(error[2]), "capture_m": minf(a.capture_m, b.capture_m),
		"axial_n": minf(a.axial_n, b.axial_n)}
