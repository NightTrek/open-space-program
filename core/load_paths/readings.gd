extends RefCounted
## Reduce the transient integration trace only when an inspector requests
## a report. Part moments refer to their centres, totals to the sampled COM.
const F = preload("res://core/rigid/frame.gd")
const Balance = preload("res://core/load_paths/balance.gd")
const Topology = preload("res://core/load_paths/topology.gd")
const CHANNELS := ["engine", "jet", "rcs", "aero", "ground", "wheel"]


static func _channels() -> Dictionary:
	var result := {}
	for key in CHANNELS:
		result[key] = {"force_n": F.ZERO.duplicate(), "moment_nm": F.ZERO.duplicate()}
	return result


static func _read(a: Dictionary, p: Dictionary, sample: Dictionary, spin: Array) -> Dictionary:
	var channels := _channels()
	var t: Dictionary = sample.trace.get(p.id, {})
	var rotor: Array = a.r.wheel_nms
	var rate := F.ZERO
	if t:
		if t.has("engine_n"):
			var key := "engine"
			if a.d.propellant == "mono":
				key = "rcs"
			elif a.d.engine.get("kind") == "jet":
				key = "jet"
			channels[key].force_n = F.array(t.engine_n)
			channels[key].moment_nm = F.array(t.engine_nm)
		channels.aero.force_n = F.array(t.air_n)
		channels.ground.force_n = F.scale(F.array(t.impulse), 1.0 / sample.dt_s)
		channels.ground.moment_nm = F.array(t.contact_nm)
		if t.impact > 0.0:
			channels.ground.centroid_m = F.scale(F.array(t.weighted), 1.0 / t.impact)
		rate = F.scale(F.add(t.rotor, t.wheel, -1.0), 1.0 / sample.dt_s)
		rotor = F.scale(F.add(t.wheel, t.rotor), 0.5)
	channels.wheel.moment_nm = F.scale(F.add(rate, F.cross(spin, rotor)), -1.0)
	p.channels = channels
	p.sample_kg = t.get("kg", p.mass_kg)
	p.applied_n = F.ZERO
	p.moment_nm = F.ZERO
	for c in channels.values():
		p.applied_n = F.add(p.applied_n, c.force_n)
		p.moment_nm = F.add(p.moment_nm, c.moment_nm)
	return {"force": p.applied_n, "moment": p.moment_nm, "kg": p.sample_kg}


static func _totals(graph: Topology, terms: Dictionary, center: Array) -> Dictionary:
	var totals := _channels()
	for id in graph.parts:
		var part: Dictionary = graph.parts[id]
		var arm := F.add(part.position_m, center, -1.0)
		part.inertial_n = terms[id].inertial
		part.inertial_nm = terms[id].inertial_moment
		for key in CHANNELS:
			var local: Dictionary = part.channels[key]
			var sum: Dictionary = totals[key]
			sum.force_n = F.add(sum.force_n, local.force_n)
			sum.moment_nm = F.add(sum.moment_nm, F.add(local.moment_nm, F.cross(arm, local.force_n)))
	return totals


static func projection(term: Dictionary, origin: Array, joint: Dictionary) -> Dictionary:
	var cut := Balance.cut(term, origin, joint)
	return {"child_id": joint.child_id, "parent_id": joint.parent_id,
		"force_n": cut.force, "moment_nm": cut.moment, "load_n": F.norm(cut.force),
		"axial_n": cut.axial, "shear_n": cut.shear, "bending_nm": cut.bending, "torsion_nm": cut.torsion,
		"parent_force_n": cut.opposite, "parent_moment_nm": cut.opposite_moment,
		"shear_vector_n": cut.shear_vector, "bending_vector_nm": cut.bending_vector}


static func forces(graph: Topology, rows: Dictionary, sample: Dictionary) -> void:
	var spin := F.scale(F.add(sample.before_rps, sample.after_rps), 0.5)
	var terms := {}
	for id in graph.parts:
		terms[id] = _read(rows[id], graph.parts[id], sample, spin)
	var body := Balance.solve(rows, graph.order, terms, spin)
	var measured: bool = not sample.trace.is_empty()
	graph.report.merge({"available": true, "measured": measured, "sample_s": sample.at_s,
		"sample_tick": sample.tick, "dt_s": sample.dt_s,
		"sample_mass_kg": body.kg, "sample_center_m": body.center, "angular_rps": spin,
		"channels": _totals(graph, terms, body.center), "applied_n": body.force, "moment_nm": body.moment,
		"linear_mps2": body.linear, "angular_rps2": body.angular, "residual_n": F.norm(body.residual),
		"residual_nm": F.norm(body.residual_moment)}, true)
	for id in graph.joints:
		var joint: Dictionary = graph.joints[id]
		joint.available = true
		joint.measured = measured
		joint.sample_branch_kg = terms[id].branch
		joint.merge(projection(terms[id], graph.parts[id].position_m, joint), true)


static func separation(graph: Topology, rows: Dictionary, record: Dictionary) -> void:
	var receiver: int = record.child_id if record.detached else record.parent_id
	var terms := {}
	for id in rows:
		var impulse: Array = record.impulse_ns if id == receiver else F.ZERO
		var arm := F.add(record.point_m, rows[id].r.p_m, -1.0)
		terms[id] = {"kg": record.fuel[id] + rows[id].d.dry_kg,
			"force": impulse, "moment": F.cross(arm, impulse)}
	var event := record.duplicate(true)
	event.erase("fuel")
	var body := Balance.solve(rows, graph.order, terms, F.ZERO)
	event.merge({"mass_kg": body.kg, "center_m": body.center, "angular_impulse_nms": body.moment,
		"delta_mps": body.linear, "delta_rps": body.angular, "residual_ns": F.norm(body.residual),
		"residual_nms": F.norm(body.residual_moment), "joints": []})
	for id in graph.joints:
		var joint: Dictionary = graph.joints[id]
		var cut := Balance.cut(terms[id], graph.parts[id].position_m, joint)
		event.joints.append({"child_id": id, "parent_id": joint.parent_id,
			"impulse_ns": cut.force, "angular_impulse_nms": cut.moment, "axial_ns": cut.axial,
			"shear_ns": cut.shear, "bending_nms": cut.bending, "torsion_nms": cut.torsion})
	graph.report.separation = event
