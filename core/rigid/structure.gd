extends RefCounted
## Resolve each construction edge to the physical joint on the child end.
## Surface attachments and custom parts can lack a named socket.
const F = preload("res://core/rigid/frame.gd")


static func _socket(part: Dictionary, id: String, toward: Vector3) -> Dictionary:
	var best := {}
	var alignment := -INF
	for socket in part.d.get("mounts", []):
		if socket.id == id:
			return socket
		var amount: float = toward.dot(part.b * socket.normal)
		if amount > alignment:
			alignment = amount
			best = socket
	return best


static func prepare(rows: Dictionary) -> void:
	for a in rows.values():
		var parent: Dictionary = rows.get(a.r.parent, {})
		var r: float = a.d.radius_m
		var joint: Vector3 = a.p
		var normal := Vector3.UP
		if parent:
			var toward: Vector3 = (parent.p - a.p).normalized()
			if toward == Vector3.ZERO:
				toward = a.b.y
			var socket := _socket(a, a.r.get("mate", ""), toward)
			var anchor := _socket(parent, a.r.get("port", ""), -toward)
			r = minf(socket.get("radius_m", r), anchor.get("radius_m", parent.d.radius_m))
			normal = a.b * socket.normal if socket else toward
			joint += a.b * socket.position if socket else 0.5 * (parent.p - a.p)
		a.joint = {"radius": r, "area": PI * r * r, "at": joint, "normal": normal.normalized()}


static func begin(rows: Dictionary) -> Dictionary:
	var trace := {}
	for a in rows.values():
		trace[a.r.id] = {"mass": a.r.fuel_kg + a.d.dry_kg, "force": Vector3.ZERO,
			"moment": Vector3.ZERO, "impulse": Vector3.ZERO, "impact": 0.0,
			"weighted": Vector3.ZERO, "angular_impulse": Vector3.ZERO,
			"wheel": a.r.wheel_nms}
	return trace


static func contact(sample: Dictionary, a: Dictionary, point: Vector3, impulse: Vector3, dt: float) -> void:
	var force := impulse / dt
	sample.force += force
	sample.moment += (point - a.p).cross(force)
	sample.impulse += impulse
	# A resultant through a representative point can miss a contact
	# couple. Sum moments directly, then locate the pressure centroid.
	sample.impact += impulse.length()
	sample.weighted += point * impulse.length()
	if a.has("joint"):
		sample.angular_impulse += (point - a.joint.at).cross(impulse)


# Uniform gravity drops out of internal forces. Solve in an accelerating
# frame. The descendants still need their centripetal, angular and axial
# accelerations, including momentum exchange with local reaction wheels.
static func _rates(rows: Dictionary, trace: Dictionary, omega: Vector3, dt: float) -> Dictionary:
	var total := 0.0
	var first := Vector3.ZERO
	var net := Vector3.ZERO
	for a in rows.values():
		var t: Dictionary = trace[a.r.id]
		t.mass = 0.5 * (t.mass + a.r.fuel_kg + a.d.dry_kg)
		total += t.mass
		first += a.p * t.mass
		net += t.force
		if t.wheel != F.ZERO or a.r.wheel_nms != F.ZERO:
			var spin := F.vector(t.wheel)
			var next := F.vector(a.r.wheel_nms)
			t.moment -= (next - spin) / dt + omega.cross((spin + next) * 0.5)
	var center := first / total
	var torque := Vector3.ZERO
	var tensor := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for a in rows.values():
		var t: Dictionary = trace[a.r.id]
		var r: Vector3 = a.p - center
		torque += t.moment + r.cross(t.force)
		var rr := r.length_squared()
		for i in 3:
			tensor[i] += t.mass * (a.unit[i] + rr - r[i] * r[i])
		tensor[3] += t.mass * (a.unit[3] - r.x * r.y)
		tensor[4] += t.mass * (a.unit[4] - r.x * r.z)
		tensor[5] += t.mass * (a.unit[5] - r.y * r.z)
	var h := F.vector(F.apply(tensor, F.array(omega)))
	var alpha := F.vector(F.apply(F.inverse(tensor), F.array(torque - omega.cross(h))))
	return {"linear": net / total, "center": center, "angular": alpha}


static func _record(a: Dictionary, t: Dictionary, dst: Dictionary, epoch: float, arrived: bool) -> void:
	var joint: Dictionary = a.joint
	var link: Vector3 = t.demand if a.r.parent else Vector3.ZERO
	var torque: Vector3 = t.twist + (a.p - joint.at).cross(link) if a.r.parent else Vector3.ZERO
	var n: Vector3 = joint.normal
	var axial := n.dot(link)
	var twist := n.dot(torque)
	var shear := (link - n * axial).length()
	var bending := (torque - n * twist).length()
	var stress := 0.0
	if joint.area > 0.0:
		# Circular area, bending modulus πr³/4 and polar modulus πr³/2.
		var z: float = 0.25 * joint.area * joint.radius
		var axial_pa: float = absf(axial) / joint.area + bending / z
		var shear_pa: float = shear / joint.area + absf(twist) / (2.0 * z)
		stress = sqrt(axial_pa * axial_pa + 3.0 * shear_pa * shear_pa)
	dst.force_n = F.array(link)
	dst.moment_nm = F.array(torque)
	dst.applied_n = F.array(t.force)
	dst.load_n = link.length()
	dst.stress_pa = stress
	dst.axial_n = axial
	dst.shear_n = shear
	dst.bending_nm = bending
	dst.torsion_nm = twist
	if dst.load_n > dst.peak_load_n:
		dst.peak_load_n = dst.load_n
		dst.peak_load_s = epoch
	if stress > dst.peak_stress_pa:
		dst.peak_stress_pa = stress
		dst.peak_stress_s = epoch
	dst.peak_moment_nm = maxf(dst.peak_moment_nm, torque.length())
	if arrived and t.impulse.length() > dst.impact_ns:
		dst.impact_ns = t.impulse.length()
		dst.impact_s = epoch
		dst.impact_point_m = F.array(t.weighted / t.impact)
		dst.impact_vector_ns = F.array(t.impulse)
		dst.impact_moment_nms = F.array(t.angular_impulse)


static func solve(rows: Dictionary, trace: Dictionary, order: Array, records: Dictionary, w: Array,
		dt: float, epoch: float, arrived: bool) -> void:
	var omega := F.vector(w)
	var rates := _rates(rows, trace, omega, dt)
	var alpha: Vector3 = rates.angular
	for a in rows.values():
		var t: Dictionary = trace[a.r.id]
		var arm: Vector3 = a.p - rates.center
		var acceleration: Vector3 = rates.linear + alpha.cross(arm) + omega.cross(omega.cross(arm))
		var iw := F.vector(F.apply(a.unit, w))
		var ia := F.vector(F.apply(a.unit, F.array(alpha)))
		t.demand = acceleration * t.mass - t.force
		t.twist = (ia + omega.cross(iw)) * t.mass - t.moment
	# Leaves first. Shift each whole subtree's moment to its parent centre
	# once, even when the child branch has a large number of descendants.
	for id in order:
		var a: Dictionary = rows[int(id)]
		var t: Dictionary = trace[int(id)]
		_record(a, t, records[str(int(id))], epoch, arrived)
		if a.r.parent:
			var up: Dictionary = trace[a.r.parent]
			up.demand += t.demand
			up.twist += t.twist + (a.p - rows[a.r.parent].p).cross(t.demand)
