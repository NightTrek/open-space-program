extends RefCounted
## Read-only positions at the current solver instant. The consumer sees a
## signed angle or a direction and power, never the solver's motor records.
const Airframe = preload("res://core/rigid/airframe.gd")
const Propulsion = preload("res://core/rigid/propulsion.gd")
const Frame = preload("res://core/rigid/frame.gd")


static func angles_rad(rows: Dictionary, controls: Dictionary, angular_rps: Array) -> Dictionary:
	var axes := Airframe.axes(controls, angular_rps)
	var angles := {}
	for part in rows.values():
		if not part.r.enabled or part.d.surfaces.is_empty():
			continue
		var foil: Dictionary = part.d.surfaces[0]
		var normal: Vector3 = part.b * foil.normal
		var input := Airframe._deflect(foil.control, axes, controls.flap, normal, part.p.x)
		angles[part.r.id] = input * float(foil.deflect_rad)
	return angles


static func outlets(rows: Dictionary, state: Dictionary, air: Dictionary, library) -> Dictionary:
	var active := {}
	if state.thrust_n <= 0.0:
		return active
	var centre := Frame.vector(state.com_m)
	var axes := Airframe.axes(state.controls, state.angular_rps)
	for group in Propulsion.demand(rows, state.controls, air, library).values():
		if group.stock <= 0.0:
			continue
		for motor in group.motors:
			var spool_s: float = motor.a.d.engine.get("spool_s", 0.0)
			var power: float = motor.a.r.spool if spool_s > 0 else motor.target
			if power > 0.0:
				active[motor.a.r.id] = {
					"direction": Propulsion._vector(motor, centre, axes)[1],
					"power": power
				}
	return active
