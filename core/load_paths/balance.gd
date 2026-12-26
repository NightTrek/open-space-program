extends RefCounted
## Newton–Euler balance in body axes. The input wrenches are at part
## centres. Uniform gravitational acceleration cancels from every cut.
const F = preload("res://core/rigid/frame.gd")
const Assembly = preload("res://core/rigid/assembly.gd")


static func _properties(rows: Dictionary, terms: Dictionary) -> Dictionary:
	var sample := {}
	for id in rows:
		var a: Dictionary = rows[id]
		# Use the solver's tensor convention, including products of inertia.
		# Never change a live tank to evaluate a midpoint or earlier event.
		sample[id] = {"d": a.d, "unit": a.unit,
			"r": {"p_m": a.r.p_m, "fuel_kg": terms[id].kg - a.d.dry_kg}}
	return Assembly.properties(sample)


static func _body(rows: Dictionary, terms: Dictionary, spin: Array) -> Dictionary:
	var m := _properties(rows, terms)
	var net := F.ZERO
	var torque := F.ZERO
	for id in rows:
		var t: Dictionary = terms[id]
		var r := F.add(rows[id].r.p_m, m.center, -1.0)
		net = F.add(net, t.force)
		torque = F.add(torque, F.add(t.moment, F.cross(r, t.force)))
	var gyro := F.cross(spin, F.apply(m.tensor, spin))
	var alpha := F.apply(m.inverse, F.add(torque, gyro, -1.0))
	return {"center": m.center, "kg": m.kg, "force": net, "moment": torque,
		"linear": F.scale(net, 1.0 / m.kg), "angular": alpha}


static func _part(a: Dictionary, t: Dictionary, body: Dictionary, spin: Array) -> void:
	var arm := F.add(a.r.p_m, body.center, -1.0)
	var rotation := F.add(F.cross(body.angular, arm), F.cross(spin, F.cross(spin, arm)))
	t.inertial = F.scale(F.add(body.linear, rotation), t.kg)
	var gyro := F.cross(spin, F.apply(a.unit, spin))
	t.inertial_moment = F.scale(F.add(F.apply(a.unit, body.angular), gyro), t.kg)
	t.demand = F.add(t.inertial, t.force, -1.0)
	t.twist = F.add(t.inertial_moment, t.moment, -1.0)
	t.branch = t.kg


## Input terms are private scratch dictionaries keyed by installation
## number. With zero spin, the same operator maps instantaneous impulses
## to momentum jumps without inventing a pulse duration.
static func solve(rows: Dictionary, order: Array, terms: Dictionary, spin: Array) -> Dictionary:
	var body := _body(rows, terms, spin)
	for id in rows:
		_part(rows[id], terms[id], body, spin)
	for id in order:
		var parent: int = rows[id].r.parent
		var t: Dictionary = terms[id]
		if not parent:
			body.residual = t.demand
			body.residual_moment = t.twist
			continue
		var receiver: Dictionary = terms[parent]
		var arm := F.add(rows[id].r.p_m, rows[parent].r.p_m, -1.0)
		receiver.demand = F.add(receiver.demand, t.demand)
		receiver.twist = F.add(receiver.twist, F.add(t.twist, F.cross(arm, t.demand)))
		receiver.branch += t.branch
	return body


## Parent-on-child wrench at the child face. If the mount is unknown
## the net force is still defined, but no arm or axis is fabricated.
static func cut(t: Dictionary, center: Array, joint: Dictionary) -> Dictionary:
	var out := {"force": t.demand, "moment": null, "axial": null, "shear": null, "bending": null,
		"torsion": null, "opposite": F.scale(t.demand, -1.0), "opposite_moment": null,
		"shear_vector": null, "bending_vector": null}
	if joint.normal == null or joint.point_m == null:
		return out
	var arm := F.add(center, joint.point_m, -1.0)
	out.moment = F.add(t.twist, F.cross(arm, t.demand))
	out.axial = F.dot(joint.normal, t.demand)
	out.torsion = F.dot(joint.normal, out.moment)
	out.shear_vector = F.add(t.demand, joint.normal, -out.axial)
	out.bending_vector = F.add(out.moment, joint.normal, -out.torsion)
	out.shear = F.norm(out.shear_vector)
	out.bending = F.norm(out.bending_vector)
	var support: Array = joint.parent_point_m if joint.parent_point_m != null else joint.point_m
	var bridge := F.add(joint.point_m, support, -1.0)
	out.opposite_moment = F.scale(F.add(out.moment, F.cross(bridge, t.demand)), -1.0)
	return out
